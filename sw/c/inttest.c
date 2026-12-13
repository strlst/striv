#include "util.h"

#define MCAUSE_INT_MASK  0x80000000
#define MCAUSE_CODE_MASK 0x7FFFFFFF

#define MCAUSE_INT_CODE_SOFTWARE 0x3
#define MCAUSE_INT_CODE_TIMER 0x7
#define MCAUSE_INT_CODE_EXTERNAL 0xB
#define MCAUSE_EXC_CODE_ENVCALL 0xB

#define MSTATUS 0x300
#define MISA 0x301
#define MIE 0x304
#define MTVEC 0x305
#define MSTATUSH 0x310
#define MEPC 0x341
#define MCAUSE 0x342
#define MIP 0x344

// mip is read-only: the timer interrupt is cleared by moving mtimecmp ahead, the external one by
// a write to the external interrupt controller
#define MTIMECMPHI (*((volatile unsigned int*)0xFFFF800C))
#define EXTIRQ     (*((volatile unsigned int*)0xFFFF4000))

#define read_csr(result, csr_num) __asm__ volatile ("csrr %0, %1" : "=r"(result) : "i"(csr_num));
#define write_csr(value, csr_num) __asm__ volatile ("csrw %1, %0" :: "r"(value), "i"(csr_num));

void check_misa(int misa) {
    if (misa & 0x1)
        putstring("atomic extension enabled\r\n");
    if ((misa >> 2) & 0x1)
        putstring("compressed extension enabled\r\n");
    if ((misa >> 3) & 0x1)
        putstring("double-precision floating-point extension enabled\r\n");
    if ((misa >> 5) & 0x1)
        putstring("single-precision floating-point extension enabled\r\n");
    if ((misa >> 8) & 0x1)
        putstring("RV32I base ISA enabled\r\n");
    if ((misa >> 12) & 0x1)
        putstring("integer multiply/divide extension enabled\r\n");

    switch (misa >> 30) {
        case 0:
            putstring("XLEN=invalid\r\n");
            break;
        case 1:
            putstring("XLEN=32\r\n");
            break;
        case 2:
            putstring("XLEN=64\r\n");
            break;
        case 3:
            putstring("XLEN=128\r\n");
            break;
    }
}

void wait(const int wait_time) {
    // busy wait wait_time ms
    int next_time = time() + wait_time;
    while (time() < next_time);
}

void (*sync_handlers[16])();
void (*async_handlers[16])();
__attribute__((interrupt)) void interrupt_handler() {
    unsigned int mcause;
    read_csr(mcause, MCAUSE);
    if (mcause & MCAUSE_INT_MASK) {
        putstring("an interrupt has occurred\r\n");
        async_handlers[(mcause & MCAUSE_CODE_MASK)]();
    } else {
        putstring("an exception has occurred\r\n");
        sync_handlers[(mcause & MCAUSE_CODE_MASK)]();
    }
}

void software_interrupt() {
    putstring("handling software interrupt\r\n");
}

void timer_interrupt() {
    MTIMECMPHI = 0xFFFFFFFF;
    putstring("handling timer interrupt\r\n");
}

void external_interrupt() {
    EXTIRQ = 0;
    putstring("handling external interrupt\r\n");
}

void unregistered_handler() {
    putstring("handler for interrupt/exception unregistered\r\n");
    // ignore exception by setting MEPC to the next instruction and returning
    // necessary in the case of an ECALL for example
    unsigned int mepc;
    read_csr(mepc, MEPC);
    write_csr(mepc + 4, MEPC);
}

int main(int argc, char* argv[]) {
    // disable interrupts early on
    write_csr(0, MIE);
    write_csr(0, MIP);
    for (int i = 0; i < 16; i++) {
        async_handlers[i] = (&unregistered_handler);
        sync_handlers[i] = (&unregistered_handler);
    }
    async_handlers[MCAUSE_INT_CODE_SOFTWARE] = (&software_interrupt);
    async_handlers[MCAUSE_INT_CODE_TIMER]    = (&timer_interrupt);
    async_handlers[MCAUSE_INT_CODE_EXTERNAL] = (&external_interrupt);

    putstring("hello world!\r\n");

    int misa;
    read_csr(misa, MISA);
    check_misa(misa);

    int mtvec;
    putstring("old mtvec: ");
    putnumber(mtvec);
    putstring("\r\n");
    int mtvec_value = (int)(&interrupt_handler);
    write_csr(mtvec_value, MTVEC);
    read_csr(mtvec, MTVEC);
    putstring("new mtvec: ");
    putnumber(mtvec);
    putstring("\r\n");

    int mstatus;
    // enable mstatus mie bit
    read_csr(mstatus, MSTATUS);
    putstring("old mstatus: ");
    putnumber(mstatus);
    putstring("\r\n");
    write_csr(0x8, MSTATUS);
    read_csr(mstatus, MSTATUS);
    putstring("new mstatus: ");
    putnumber(mstatus);
    putstring("\r\n");

    // cause software interrupt
    __asm__ volatile ("ecall");

    // busy wait 3 seconds
    wait(3000000);

    int mie;
    // enable interrupts
    read_csr(mie, MIE);
    putstring("old mie: ");
    putnumber(mie);
    putstring("\r\n");
    write_csr(0x888, MIE);
    read_csr(mie, MIE);
    putstring("new mie: ");
    putnumber(mie);
    putstring("\r\n");

    // busy wait 3 seconds
    wait(3000000);

    int mip;
    read_csr(mip, MIP);
    putstring("old mip: ");
    putnumber(mip);
    putstring("\r\n");
    write_csr(0x888, MIP);
    read_csr(mip, MIP);
    putstring("new mip: ");
    putnumber(mip);
    putstring("\r\n");

    // writing mip has no effect (read-only); cause a timer interrupt through mtimecmp instead
    setnexttime(1000);
    wait(2000);

    putstring("program is finished, returning \r\n");

    return 0;
}
