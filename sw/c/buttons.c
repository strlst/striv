// Board check for the push buttons, switch SW0 and the reset by switch SW15: prints a line for every
// press and release. The inputs raise the external interrupt; the handler only collects the events.
#include "util.h"

#define IRQ_ENABLE (*((volatile unsigned int*)0xFFFF4004))
#define IN_LEVEL   (*((volatile unsigned int*)0xFFFF4008))
#define IN_EVENT   (*((volatile unsigned int*)0xFFFF400C))
#define ENABLE_INPUTS 0x2
#define INPUTS 6

static const char *names[INPUTS] = { "btnU", "btnL", "btnR", "btnD", "btnC", "SW0" };

static volatile unsigned int events;
static volatile unsigned int interrupts;

__attribute__((interrupt, aligned(4))) void handler() {
    unsigned int e = IN_EVENT;
    IN_EVENT = e;
    events |= e;
    interrupts++;
}

int main() {
    // a reset does not restore .data and .bss
    events = 0;
    interrupts = 0;

    putstring("buttons: started, move SW15 to restart\r\n");
    putstring((IN_LEVEL & 0x20) ? "SW0 is up\r\n" : "SW0 is down\r\n");

    IRQ_ENABLE = ENABLE_INPUTS;
    __asm__ volatile ("csrw mtvec, %0" :: "r"(&handler));
    __asm__ volatile ("csrw mie, %0" :: "r"(0x800));
    __asm__ volatile ("csrsi mstatus, 8");

    for (;;) {
        __asm__ volatile ("csrci mstatus, 8");
        unsigned int e = events;
        unsigned int n = interrupts;
        events = 0;
        __asm__ volatile ("csrsi mstatus, 8");
        for (int i = 0; i < INPUTS; i++) {
            if (e & (1u << i)) {
                putstring(names[i]);
                putstring(" pressed/up, interrupts: ");
                putnumber(n);
                putstring("\r\n");
            }
            if (e & (0x100u << i)) {
                putstring(names[i]);
                putstring(" released/down, interrupts: ");
                putnumber(n);
                putstring("\r\n");
            }
        }
    }
}
