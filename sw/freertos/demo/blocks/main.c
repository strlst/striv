// Falling-blocks game on FreeRTOS, shown on a PmodOLEDrgb (docs/notes/game-demo.md).
//
// Interrupt handler: takes the button events out of the hardware and puts them in a queue.
// Game task (high priority): one frame every 20 ms. It alone owns the game and the framebuffer.
// Log task (low priority): prints what happened to the UART, which is far slower than a frame.
//
// With SELFPLAY defined the program ignores the buttons and plays the script in selfplay.h.
#include "FreeRTOS.h"
#include "task.h"
#include "queue.h"

#include "draw.h"
#include "log.h"
#include "util.h"
#ifdef SELFPLAY
#include "selfplay.h"
#define SEED SELFPLAY_SEED
#else
#define SEED MTIME  // depends on when the player starts the game
#endif

#define REG(address) (*(volatile uint32_t *)(address))
#define MTIME       REG(0xFFFF8000)
// rtl/soc/irqctl.vhd
#define IRQ_ENABLE  REG(0xFFFF4004)
#define IN_LEVEL    REG(0xFFFF4008)
#define IN_EVENT    REG(0xFFFF400C)
#define IRQ_INPUTS  0x2
#define IN_SWITCH   0x20  // SW0, in all input registers
// rtl/soc/oled.vhd
#define OLED_CTRL   REG(0xFFFF4020)
#define OLED_STATUS REG(0xFFFF4024)
#define OLED_ON     0x1
#define OLED_FRAME  0x2  // control: send a frame
#define OLED_BUSY   0x2  // status
#define FRAMEBUFFER ((volatile uint8_t *)0xFFFF6000)

#ifdef SELFPLAY
#define LOG_WAIT    portMAX_DELAY  // the output has to be complete
#define LOGS        1              // print soon: the game task never sleeps, so it has to wait for the queue
#else
#define LOG_WAIT    0              // never delay the game for the output
#define LOGS        8
#endif

// The display goes off after this time without input unless a game is running, against burn-in.
#ifndef BLANK_TICKS
#define BLANK_TICKS (3 * 60 * configTICK_RATE_HZ)
#endif

#define GAME_STACK 256  // words
#define LOG_STACK  192
#define INPUTS     16   // entries of the queue

static StaticTask_t game_tcb, log_tcb, idle_tcb;
static __attribute__((aligned(16))) StackType_t game_stack[GAME_STACK], log_stack[LOG_STACK],
    idle_stack[configMINIMAL_STACK_SIZE];
static StaticQueue_t input_queue_state, log_queue_state;
static uint8_t input_queue_memory[INPUTS * sizeof(uint32_t)], log_queue_memory[LOGS * sizeof(log_t)];
static QueueHandle_t input_queue, log_queue;

// called by the kernel's trap handler
void external_interrupt_handler(void) {
    uint32_t events = IN_EVENT;
    IN_EVENT = events;
    // Nobody waits for the queue (the game task looks once per frame), so there is no task to wake. The
    // debouncing allows two events per input and frame at most, so it does not fill up either.
    xQueueSendFromISR(input_queue, &events, NULL);
}

static void stop(void) {
    taskDISABLE_INTERRUPTS();
    OLED_CTRL = 0;
    for (;;) {}
}

void assert_failed(const char *file, int line) {
    taskDISABLE_INTERRUPTS();
    put_string("FAIL assert ");
    put_string(file);
    put_char(':');
    put_number(line);
    put_string("\r\n");
    stop();
}

void vApplicationStackOverflowHook(TaskHandle_t task, char *name) {
    (void)task;
    taskDISABLE_INTERRUPTS();
    put_string("FAIL stack overflow ");
    put_string(name);
    put_string("\r\n");
    stop();
}

void vApplicationGetIdleTaskMemory(StaticTask_t **tcb, StackType_t **stack, uint32_t *size) {
    *tcb = &idle_tcb;
    *stack = idle_stack;
    *size = configMINIMAL_STACK_SIZE;
}

#ifdef SELFPLAY
// One character of the script per frame, while the display is on. Returns 0 at its end.
static int read_inputs(int ready, uint32_t *events, uint32_t *level) {
    static unsigned position;
    static uint32_t paused;
    *events = 0;
    *level = paused;
    if (!ready)
        return 1;
    char c = selfplay_script[position];
    if (!c)
        return 0;
    position++;
    selfplay_input(c, events, level);
    paused = *level & IN_SWITCH;
    return 1;
}
#else
static int read_inputs(int ready, uint32_t *events, uint32_t *level) {
    (void)ready;
    uint32_t e;
    *events = 0;
    while (xQueueReceive(input_queue, &e, 0) == pdTRUE)
        *events |= e;
    *level = IN_LEVEL;
    return 1;
}
#endif

static void game_task(void *unused) {
    (void)unused;
    static game_t game;
    static view_t view;
    static log_t entry;

    game_init(&game);
    view_init(&view);
    // after a reset the display may still be powering down, but the framebuffer is free by then
    while (OLED_STATUS & OLED_BUSY)
        vTaskDelay(1);
    draw_game(&view, FRAMEBUFFER, &game);
    OLED_CTRL = OLED_ON;

    int on = 1, done = 0;
    TickType_t last_active = xTaskGetTickCount();
#ifndef SELFPLAY
    TickType_t wake = xTaskGetTickCount();
#endif
    for (;;) {
#ifdef SELFPLAY
        // as fast as possible: a simulation in real time would take many minutes
        if (done || !(OLED_STATUS & OLED_ON))
            vTaskDelay(1);
#else
        vTaskDelayUntil(&wake, FRAME_MS / portTICK_PERIOD_MS);
#endif

        // The game stands still while the display is off or on its way. A button that wakes it does nothing else.
        int ready = on && (OLED_STATUS & OLED_ON);
        uint32_t events, level;
        int more = read_inputs(ready, &events, &level);

        int running = (game.mode == GAME_PLAY || game.mode == GAME_CLEAR) && !game.paused;
        if (events || (running && ready))
            last_active = xTaskGetTickCount();
        int want_on = xTaskGetTickCount() - last_active < BLANK_TICKS;
        if (on != want_on) {
            on = want_on;
            OLED_CTRL = on ? OLED_ON : 0;
        }
        if (!ready || !on)
            continue;

        if (more) {
            unsigned piece = game.piece;
            uint32_t seed = SEED;
            unsigned happened = game_step(&game, events & IN_BUTTONS, level & IN_BUTTONS, (level & IN_SWITCH) != 0, seed);
            if (happened) {
                log_fill(&entry, &game, happened, piece, seed);
                xQueueSend(log_queue, &entry, LOG_WAIT);
            }
        }

        // While the last frame is still being sent, the changes wait for the next one.
        if (OLED_STATUS & OLED_BUSY)
            continue;
        if (draw_game(&view, FRAMEBUFFER, &game)) {
            OLED_CTRL = OLED_ON | OLED_FRAME;
        } else if (!more && !done) {
            done = 1;
            entry.events = LOG_DONE;
            xQueueSend(log_queue, &entry, LOG_WAIT);
        }
    }
}

static void log_task(void *unused) {
    (void)unused;
    static log_t entry;
    for (;;) {
        xQueueReceive(log_queue, &entry, portMAX_DELAY);
        log_print(&entry);
    }
}

int main(void) {
    put_string(LOG_BANNER);

    input_queue = xQueueCreateStatic(INPUTS, sizeof(uint32_t), input_queue_memory, &input_queue_state);
    log_queue = xQueueCreateStatic(LOGS, sizeof(log_t), log_queue_memory, &log_queue_state);
    xTaskCreateStatic(game_task, "game", GAME_STACK, NULL, 2, game_stack, &game_tcb);
    xTaskCreateStatic(log_task, "log", LOG_STACK, NULL, 1, log_stack, &log_tcb);

#ifndef SELFPLAY
    IN_EVENT = ~0u;
    IRQ_ENABLE = IRQ_INPUTS;
#else
    IRQ_ENABLE = 0;
#endif
    vTaskStartScheduler();
    return 0;
}
