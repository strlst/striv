	.text
	.align  2
	.globl  _start
_start:
        csrr a1, misa # make readout of processor information
        lui a2, %hi(interrupt_handler)
        addi a2, a2, %lo(interrupt_handler)
        csrw mtvec, a2 # register trap handler
        csrwi mstatus, 0x8 # toggle MS_MIE bit
        li t1, 0x888 # load value to toggle mie
        csrw mie, t1 # toggle all available mie interrupt bits
        ecall
        li a4, 0xFFF
        li t2, 0xFFFF8008 # mtimecmp: mip is read-only, so raise a timer interrupt instead
        sw x0, 4(t2)
        sw x0, 0(t2)
        li a4, 0xFFF
        j loop
interrupt_handler:
        li a3, 42
        li t2, 0xFFFF8008 # clear a timer interrupt: mtimecmp far ahead
        li t3, -1
        sw t3, 4(t2)
        mret
loop:
	j loop
	.end _start
	.size _start, .-_start

