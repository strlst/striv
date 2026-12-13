#include "util.h"

#define MCAUSE_INT_MASK  0x80000000
#define MCAUSE_CODE_MASK 0x7FFFFFFF

#define MCAUSE_INT_CODE_SOFTWARE 0x3
#define MCAUSE_INT_CODE_TIMER 0x7
#define MCAUSE_INT_CODE_EXTERNAL 0xB

#define MCAUSE_EXC_CODE_BREAK 0x3
#define MCAUSE_EXC_CODE_ECALL 0xB

#define MSTATUS 0x300
#define MISA 0x301
#define MIE 0x304
#define MTVEC 0x305
#define MSTATUSH 0x310
#define MEPC 0x341
#define MCAUSE 0x342
#define MIP 0x344

#define read_csr(result, csr_num) __asm__ volatile ("csrr %0, %1" : "=r"(result) : "i"(csr_num));
#define write_csr(value, csr_num) __asm__ volatile ("csrw %1, %0" :: "r"(value), "i"(csr_num));

__asm__ (
    ".global __mtvec_vector_table\n"
    "__mtvec_vector_table:\n"
    "IRQ_0:\n"
    "   j default_exception_handler\n"
    "IRQ_1:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_2:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_3:\n"
    "   j software_interrupt\n"
    "IRQ_4:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_5:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_6:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_7:\n"
    "   j timer_interrupt\n"
    "IRQ_8:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_9:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_10:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_11:\n"
    "   j external_interrupt\n"
    "IRQ_12:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_13:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_14:\n"
    "   j unimplemented_interrupt\n"
    "IRQ_15:\n"
    "   j unimplemented_interrupt\n"
);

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

__attribute__((interrupt)) void software_interrupt() {
    puttime(timestamp());
    putstring(" handling software interrupt\r\n");
}

__attribute__((interrupt)) void timer_interrupt() {
    setnexttime(10000000);
    puttime(timestamp());
    putstring(" handling timer interrupt\r\n");
}

__attribute__((interrupt)) void external_interrupt() {
    // clear the pending bit in the external interrupt controller (mip is read-only)
    *((volatile unsigned int*)0xFFFF4000) = 0;
    puttime(timestamp());
    putstring(" handling external interrupt\r\n");
}

void (*sync_handlers[16])();
__attribute__((interrupt)) void default_exception_handler() {
    puttime(timestamp());
    putstring(" handling exception\r\n");
    unsigned int mcause;
    read_csr(mcause, MCAUSE);
    sync_handlers[(mcause & MCAUSE_CODE_MASK)]();
}

__attribute__((interrupt)) void unimplemented_interrupt() {
    puttime(timestamp());
    putstring(" interrupt handler unimplemented\r\n");
}

void breakpoint_exception() {
    puttime(timestamp());
    putstring(" breakpoint\r\n");
    // skip ECALL instruction
    unsigned int mepc;
    read_csr(mepc, MEPC);
    write_csr(mepc + 4, MEPC);
}

void env_call_exception() {
    puttime(timestamp());
    putstring(" env call from M-mode\r\n");
    // skip ECALL instruction
    unsigned int mepc;
    read_csr(mepc, MEPC);
    write_csr(mepc + 4, MEPC);
}

void unimplemented_exception() {
    puttime(timestamp());
    putstring(" exception handler unimplemented\r\n");
    // trap execution on unresolvable exception
    for (;;) {}
}

int main(int argc, char* argv[]) {
    // disable interrupts early on
    write_csr(0, MIE);
    write_csr(0, MIP);
    for (int i = 0; i < 16; i++)
        sync_handlers[i] = (&unimplemented_exception);
    sync_handlers[MCAUSE_EXC_CODE_ECALL] = (&env_call_exception);
    sync_handlers[MCAUSE_EXC_CODE_BREAK] = (&breakpoint_exception);

    putstring("hello world!\r\n");

    int misa;
    read_csr(misa, MISA);
    check_misa(misa);

    int mtvec;
    putstring("old mtvec: ");
    putnumber(mtvec);
    putstring("\r\n");
    // register trap vector table
    // by loading the address of label __mtvec_vector_table into a register,
    // enabling the lowest bit (vectored mode),
    // and finally writing the rsult to the mtvec CSR
    int mtvec_value;
    __asm__ volatile (
        "lui %0, %%hi(__mtvec_vector_table)\n"
        "addi %0, %1, %%lo(__mtvec_vector_table)\n"
        "addi %0, %1, 0x1\n"
        "csrw %2, %1\n" : "=r"(mtvec_value) : "r"(mtvec_value), "i"(MTVEC)
    );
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

    // cause env call
    __asm__ volatile ("ecall");

    // cause breakpoint
    __asm__ volatile ("ebreak");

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

    // cause timer interrupt in another t+3s
    setnexttime(3000000);

    putstring("program is finished, returning\r\n");

    return 0;
}
