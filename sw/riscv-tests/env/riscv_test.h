// striv: test environment for the upstream riscv-tests (isa/), in place of
// their env/p. Differences from env/p:
//   - machine mode only (striv has no other mode): no mret into the test,
//     no PMP / satp / delegation setup
//   - no tohost: the result goes to the UART, "OK\n" or "FAIL xxxxxxxx\n"
//     (xxxxxxxx = a0 in hex: test number * 2 + 1, or 00000539 = 1337 for a
//     trap the test did not expect), then the program loops forever
//   - .text at 0x40000000 (IMEM), data at 0x10 (DMEM); see link.ld
// The pass/fail protocol inside the tests (ecall with a0) is the upstream one.
#ifndef _ENV_STRIV_H
#define _ENV_STRIV_H

#include "encoding.h"

#define RVTEST_RV32U  .macro init; .endm
#define RVTEST_RV32M  .macro init; .endm
#define RVTEST_RV64U  RVTEST_RV32U
#define RVTEST_RV64M  RVTEST_RV32M

#define TESTNUM gp

// UART: status at byte -8 (bit 0 = ready to send), data at byte -4
#define UART_PUT(reg)                                                   \
9:      lbu t6, -8(x0); andi t6, t6, 1; beqz t6, 9b;                    \
        sb reg, -4(x0)
#define UART_CHAR(c) li t5, c; UART_PUT(t5)

#define RVTEST_CODE_BEGIN                                               \
        .section .text.init;                                            \
        .align 2;                                                       \
        .weak mtvec_handler;                                            \
        .weak stvec_handler;                                            \
        .globl _start;                                                  \
_start:                                                                 \
        j reset_vector;                                                 \
        .align 2;                                                       \
trap_vector:                                                            \
        /* pass/fail arrives as an ecall */                             \
        csrr t5, mcause;                                                \
        li t6, CAUSE_MACHINE_ECALL;                                     \
        beq t5, t6, report;                                             \
        /* the test's own handler, if it has one */                     \
        la t5, mtvec_handler;                                           \
        beqz t5, 1f;                                                    \
        jr t5;                                                          \
1:      li a0, 1337;                                                    \
report:                                                                 \
        bnez a0, 2f;                                                    \
        UART_CHAR('O'); UART_CHAR('K'); UART_CHAR('\n');                \
3:      j 3b;                                                           \
2:      UART_CHAR('F'); UART_CHAR('A'); UART_CHAR('I'); UART_CHAR('L'); \
        UART_CHAR(' ');                                                 \
        li t4, 28;                                                      \
4:      srl t5, a0, t4; andi t5, t5, 15; addi t5, t5, -10;              \
        bltz t5, 5f; addi t5, t5, 39;                                   \
5:      addi t5, t5, 58; UART_PUT(t5);                                  \
        addi t4, t4, -4; bgez t4, 4b;                                   \
        UART_CHAR('\n');                                                \
        j 3b;                                                           \
reset_vector:                                                           \
        li x1,0; li x2,0; li x3,0; li x4,0; li x5,0; li x6,0; li x7,0;  \
        li x8,0; li x9,0; li x10,0; li x11,0; li x12,0; li x13,0;       \
        li x14,0; li x15,0; li x16,0; li x17,0; li x18,0; li x19,0;     \
        li x20,0; li x21,0; li x22,0; li x23,0; li x24,0; li x25,0;     \
        li x26,0; li x27,0; li x28,0; li x29,0; li x30,0; li x31,0;     \
        li TESTNUM, 0;                                                  \
        la t0, trap_vector;                                             \
        csrw mtvec, t0;                                                 \
        csrwi mstatus, 0;                                               \
        init;                                                           \
1:

#define RVTEST_CODE_END unimp

#define RVTEST_PASS                                                     \
        li TESTNUM, 1; li a7, 93; li a0, 0; ecall

#define RVTEST_FAIL                                                     \
1:      beqz TESTNUM, 1b;                                               \
        sll TESTNUM, TESTNUM, 1; or TESTNUM, TESTNUM, 1;                \
        li a7, 93; addi a0, TESTNUM, 0; ecall

#define EXTRA_DATA
#define RVTEST_DATA_BEGIN EXTRA_DATA .align 4; .global begin_signature; begin_signature:
#define RVTEST_DATA_END .align 4; .global end_signature; end_signature:

#endif
