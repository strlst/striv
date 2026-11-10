#include "FreeRTOS.h"
#include "task.h"
#include "util.h"

static StaticTask_t task_idle_buffer;
static StaticTask_t task1_buffer;
static StaticTask_t task2_buffer;

//static __attribute__ ((aligned(16))) StackType_t task_idle_stack[TASK_STACK_SIZE] = { [0 ... TASK_STACK_SIZE - 1] = 0xBAADF00D };
//static __attribute__ ((aligned(16))) StackType_t task1_stack[TASK_STACK_SIZE] = { [0 ... TASK_STACK_SIZE - 1] = 0xDEADBEEF };
//static __attribute__ ((aligned(16))) StackType_t task2_stack[TASK_STACK_SIZE] = { [0 ... TASK_STACK_SIZE - 1] = 0xFEEDCAFE };
static __attribute__ ((aligned(16))) StackType_t task_idle_stack[TASK_STACK_SIZE] = { [0 ... TASK_STACK_SIZE - 1] = 0 };
static __attribute__ ((aligned(16))) StackType_t task1_stack[TASK_STACK_SIZE] = { [0 ... TASK_STACK_SIZE - 1] = 0 };
static __attribute__ ((aligned(16))) StackType_t task2_stack[TASK_STACK_SIZE] = { [0 ... TASK_STACK_SIZE - 1] = 0 };

static int tick_count = 0;

void external_interrupt_handler(uint32_t cause) {
    TRACE(putstring("external interrupt handler called\r\n"));
}

void vAssertCalled(char *file, int line)  {
    TRACE(putstring(file));
    TRACE(putstring(" caused the error at line "));
    TRACE(putnumber(line));
    TRACE(putstring("\r\n"));
    for (;;) {}
}

void vApplicationTickHook(void) {
    TRACE(putchar('.'));
}

void vApplicationStackOverflowHook(TaskHandle_t xTask, char *pcTaskName) {
    TRACE(putstring("application stack overflow hook\r\n"));
}

// needed for configSUPPORT_STATIC_ALLOCATION to provide memory that is used by the idle task
void vApplicationGetIdleTaskMemory(StaticTask_t **ppxIdleTaskTCBBuffer,
                                   StackType_t **ppxIdleTaskStackBuffer,
                                   uint32_t *pulIdleTaskStackSize) {
    // pass out a pointer to StaticTask_t struct in which the idle task's state will be stored
    *ppxIdleTaskTCBBuffer = &task_idle_buffer;

    // pass out the array that will be used as the idle task's stack
    *ppxIdleTaskStackBuffer = task_idle_stack;

    // pass out the size of the array pointed to by *ppxIdleTaskStackBuffer
    // NOTE: as the array is necessarily of type StackType_t,
    // configMINIMAL_STACK_SIZE is specified in words, not bytes
    *pulIdleTaskStackSize = TASK_STACK_SIZE;
}

void task1(void * parameters) {
    // x ticks (delay) = y ms / portTICK_PERIOD_MS ms
    const TickType_t delay = 1000 / portTICK_PERIOD_MS;
    //const TickType_t delay = 1; // useful value for simulation
    unsigned int counter = 0;

    for (;;) {
        TRACE(putstring("task1 counter: "));
        TRACE(putnumber(counter));
        TRACE(putstring("\r\n"));
        counter++;
        vTaskDelay(delay);
    }
}

void task2(void * parameters) {
    // x ticks (delay) = y ms / portTICK_PERIOD_MS ms
    const TickType_t delay = 2000 / portTICK_PERIOD_MS;
    //const TickType_t delay = 2; // useful value for simulation
    unsigned int counter = 0;

    for (;;) {
        TRACE(putstring("task2 counter: "));
        TRACE(putnumber(counter));
        TRACE(putstring("\r\n"));
        counter++;
        vTaskDelay(delay);
    }
}

void task_primesieve(void * parameters) {
    int limit = 64;
    int array[limit];

    putstring("primesieve: hello world, this is primesieve\r\n");
    putstring("primesieve: calculating all prime number up to ");
    putnumbersigned(limit);
    putstring("\r\n");

    /* generate array with numbers */
    for (int i = 0; i < limit; i++)
        array[i] = i + 1;

    /* filter non primes */
    for (int i = 0; i < limit; i++) {
        /* skip 0 / 1 */
        if (array[i] == 0 || array[i] == 1)
            continue;
        /* skip already replaced instances */
        if (array[i] == -1 ? 1 : 0)
            continue;
        /* check rest of array for coprimeness */
        for (int p = i + 1; p < limit - i + 1; p++) {
            /* skip already replaces instances */
            if (array[p] == -1 ? 1 : 0)
                continue;
            /* check coprimeness of values in current iteration */
            if (array[p] % array[i] == 0)
                array[p] = -1;
        }

        /* print number if it turns out to be prime */
        if (!(array[i] == -1 ? 1 : 0)) {
            putstring("primesieve: new primenumber found: ");
            putnumber(array[i]);
            putstring("\r\n");
        }

        vTaskDelay(0);
    }

    putstring("primesieve: task completed\r\n");

    vTaskSuspend(NULL);
}

#define ROWCOL_SIZE 6
void task_matmul(void * parameters) {
    int A[ROWCOL_SIZE][ROWCOL_SIZE] = 
    {
        0, 0, 0, 0, 0, 0,
        1, 1, 1, 1, 1, 1,
        2, 2, 2, 2, 2, 2,
        3, 3, 3, 3, 3, 3,
        4, 4, 4, 4, 4, 4,
        5, 5, 5, 5, 5, 5,
    };

    int B[ROWCOL_SIZE][ROWCOL_SIZE] = 
    {
        0, 1, 2, 3, 4, 5,
        0, 1, 2, 3, 4, 5,
        0, 1, 2, 3, 4, 5,
        0, 1, 2, 3, 4, 5,
        0, 1, 2, 3, 4, 5,
        0, 1, 2, 3, 4, 5,
    };

    int C[ROWCOL_SIZE][ROWCOL_SIZE];

    int row, col, k;

    putstring("matmul: hello world, this is matmul\r\n");
    putstring("matmul: calculating a ");
    putnumbersigned(ROWCOL_SIZE);
    putstring("x");
    putnumbersigned(ROWCOL_SIZE);
    putstring(" matrix\r\n");

    for (row = 0; row < ROWCOL_SIZE; row++) {
        for (col = 0; col < ROWCOL_SIZE; col++) {
            int sum = 0;
            for (k = 0; k < ROWCOL_SIZE; k++) {
                sum += A[row][k] * B[k][col];
            }
            C[row][col] = sum;
            putstring("matmul: C[");
            putnumbersigned(row);
            putstring("][");
            putnumbersigned(col);
            putstring("]: ");
            putnumbersigned(C[row][col]);
            putstring("\r\n");

            vTaskDelay(0);
        }
    }

    putstring("matmul: task completed\r\n");

    vTaskSuspend(NULL);
}

__attribute__((interrupt)) void startup_trap_handler() {
    unsigned int mstatus, mepc, mcause, mie, mip, mtvec;
    read_csr(mstatus, MSTATUS);
    read_csr(mepc, MEPC);
    read_csr(mcause, MCAUSE);
    read_csr(mie, MIE);
    read_csr(mip, MIP);
    read_csr(mtvec, MTVEC);

    TRACE(putstring("\r\n"));
    if (mcause & MCAUSE_INT_MASK) {
        TRACE(putstring("an early interrupt has occurred\r\n"));
    } else {
        TRACE(putstring("an early exception has occurred\r\n"));
    }

    // dump CSRs
    TRACE(putstring("\r\ncsr dump:\r\nmstatus="));
    TRACE(putnumber(mstatus));
    TRACE(putstring(" mepc="));
    TRACE(putnumber(mepc));
    TRACE(putstring(" mcause="));
    TRACE(putnumber(mcause));
    TRACE(putstring(" mie="));
    TRACE(putnumber(mie));
    TRACE(putstring(" mip="));
    TRACE(putnumber(mip));
    TRACE(putstring(" mtvec="));
    TRACE(putnumber(mtvec));
    TRACE(putstring("\r\n"));

    // dump data mem
    TRACE(putmemdump(0x000, 0x3fff));

    // trap execution forever
    for (;;) {}
}

int main(void) {
    TaskHandle_t task1_handle, task2_handle;

    TRACE(putstring("creating task 1\r\n"));
    task1_handle = xTaskCreateStatic(
        task_primesieve, // function name
        //task1, // function name
        "task 1", // task name
        TASK_STACK_SIZE, // stack size
        NULL, // task parameters
        2, // priority (high number = high priority)
        task1_stack, // stack array
        &task1_buffer // task buffer
    );
    if (task1_handle) {
        TRACE(putstring("task 1 created successfully\r\n"));
    } else {
        TRACE(putstring("error creating task 1\r\n"));
        return 1;
    }

    TRACE(putstring("creating task 2\r\n"));
    task2_handle = xTaskCreateStatic(
        task_matmul, // function name
        //task2, // function name
        "task 2", // task name
        TASK_STACK_SIZE, // stack size
        NULL, // task parameters
        2, // priority (high number = high priority)
        task2_stack, // stack array
        &task2_buffer // task buffer
    );
    if (task2_handle) {
        TRACE(putstring("task 2 created successfully\r\n"));
    } else {
        TRACE(putstring("error creating task 2\r\n"));
        return 1;
    }

    TRACE(putstring("starting scheduler\r\n"));
    vTaskStartScheduler();

    // this segment shouldn't be reached!
    TRACE(putstring("this line should never be printed\r\n"));
    return 0;
}
