// Start-up. The trap vector is set by the kernel's port; until then no trap can happen (interrupts are off).
//
// Addresses are built with lui: "la" uses auipc, and as striv's program counter has 16 bits, the result would
// have wrong upper bits. The memory ignores those, but comparisons of addresses do not.
.macro  address reg, symbol
    lui     \reg, %hi(\symbol)
    addi    \reg, \reg, %lo(\symbol)
.endm

.section .text.crt0, "ax"
.globl  _start
.extern freertos_risc_v_trap_handler

_start:
.option push
.option norelax
    address gp, __global_pointer$
.option pop
    address sp, boot_stack_top
    csrw    mstatus, zero
    csrw    mie, zero
    address t0, freertos_risc_v_trap_handler
    csrw    mtvec, t0

    // the memory still holds the last run after a reset
    address t0, __bss_start
    address t1, __bss_end
1:  bgeu    t0, t1, 2f
    sw      zero, 0(t0)
    addi    t0, t0, 4
    j       1b
2:
    jal     main
3:  j       3b
