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
        csrsi mip, 0x8 # toggle interrupt via pending bit
        li a4, 0xFFF
        j loop
interrupt_handler:
        li a3, 42
        mret
loop:
	j loop
	.end _start
	.size _start, .-_start

