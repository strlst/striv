		.text
		.align  2
		.globl  _start

_start:
		addi x5, x0, 42
		addi x6, x0, 21
		addi x8, x0, 16
		sw x5,0(x8)
		sw x6,4(x8)
		nop
		nop
		nop
		addi x15,x0,1
		nop
		nop
		nop
		nop
		nop
		lw x15,0(x8)
		lw x14,4(x8)
		add x15,x15,x14
		nop
        nop
        nop
        nop
        sw x15,4(x0)
		nop
		nop
		nop
		nop
		addi x19,x0,7
		lw x18,4(x8)
		add x19,x19,x18
		nop
		nop
		nop
		nop
        sw x19,4(x0)
        nop
		nop
		nop
		nop
		addi x21,x0,11
		addi x22,x0,29
		add x23,x21,x22
		nop
		nop
		nop
		nop
        sw x23,4(x0)
        nop
		nop
		nop
		nop
        addi x26,x0, 2
        lw x24,0(x8)
        lw x25,4(x8)
        bge x24,x25, 1f
        addi x26,x26, 3
1:
		nop
		nop
		nop
		nop
        sw x26,4(x0)
        nop
		nop
		nop
		nop
		lw x27,0(x8)
		sw x27,8(x0)
		nop
		nop
		nop
		nop
		lw x28,4(x8)
        nop
		sw x28,8(x0)
        nop
        nop
        nop
        nop
        nop

		.end _start
		.size _start, .-_start
