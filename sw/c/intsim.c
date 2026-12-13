#include "util.h"

#define MCAUSE_INT_MASK  0x80000000
#define MCAUSE_CODE_MASK 0x7FFFFFFF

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

__attribute__((interrupt)) void interrupt_handler() {
    unsigned int mcause;
    read_csr(mcause, MCAUSE);
    if (mcause & MCAUSE_INT_MASK) {
        // clear the timer interrupt: mtimecmp far ahead (mip is read-only)
        *((volatile unsigned int*)0xFFFF800C) = 0xFFFFFFFF;
        // simulate some IRQ work
        int res = 0;
        for (int i = 0; i < 8; i++) {
            res += i;
        }
    } else {
        // ignore exception by setting MEPC to the next instruction and returning
        // necessary in the case of an ECALL for example
        unsigned int mepc;
        read_csr(mepc, MEPC);
        write_csr(mepc + 4, MEPC);
    }
}

int main(int argc, char* argv[]) {
    // disable interrupts early on
    write_csr(0, MIE);

    int misa;
    read_csr(misa, MISA);

    int mtvec;
    int mtvec_value = (int)(&interrupt_handler);
    write_csr(mtvec_value, MTVEC);
    read_csr(mtvec, MTVEC);

    int mstatus;
    read_csr(mstatus, MSTATUS);
    write_csr(0x8, MSTATUS);
    read_csr(mstatus, MSTATUS);

    // cause m-mode exception
    __asm__ volatile ("ecall");

    int mie;
    read_csr(mie, MIE);
    write_csr(0x888, MIE);
    read_csr(mie, MIE);

    int mip;
    read_csr(mip, MIP);
    write_csr(0x888, MIP);
    read_csr(mip, MIP);

    // mip is read-only: cause a timer interrupt through mtimecmp
    setnexttime(1);
    for (volatile int i = 0; i < 100; i++);

    return 0;
}
