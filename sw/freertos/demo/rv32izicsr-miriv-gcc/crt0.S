.section .text.startup
.org 0x00
.align  2
.globl  _start
.extern startup_trap_handler

_start:
    nop
.option push
.option norelax
1:auipc gp, %pcrel_hi(__global_pointer$)
  addi  gp, gp, %pcrel_lo(1b)
.option pop
    #la     sp, 0x1000
    // initialize stack pointer
    la      sp, 0x4000
    // disable interrupts for early boot flow
    csrw    mstatus, zero
    csrw    mie, zero
    csrw    mip, zero
    // load startup trap handler in case early exceptions happen
    la      t0, startup_trap_handler
    // enable mtvec vectored mode
    //addi  t0, t0, 0x1 // enable vectored mode
    csrw    mtvec, t0
    // enable mstatus again after completing early boot flow
    csrsi   mstatus, 0x8
    jal     main
    nop

loop:
    j       loop
    nop
    nop
    nop

    .end    _start
    .size   _start, .-_start
