		.text
		.align  2
		.globl  _start

_start:
		nop

		# Test loading constants to registers
		lui x1, 0x12345
		nop
		nop
		sw x1, 4(x0)
		nop
		nop
		
		ori x1, x1, 0x678
		nop
		nop
		sw x1, 4(x0)
		nop
		nop

		lui x2, 0xfedcc
		nop
		nop
		sw x2, 8(x0)
		nop
		nop
		
		addi x2, x2, -0x568 # 0xa98
		nop
		nop
		sw x2, 8(x0)
		nop
		nop

		# Test basic stores
		sw x1, 0(x2)
		sw x1, 4(x2)
		sw x2, 8(x1)
		sw x2, 12(x1)

		# Test sub-word stores
		sh x1, 0(x2)
		sh x1, 2(x2)
		sh x2, 8(x1)
		sh x2, 10(x1)

		sb x1, 0(x2)
		sb x1, 1(x2)
		sb x1, 2(x2)
		sb x1, 3(x2)
		sb x2, 8(x1)
		sb x2, 9(x1)
		sb x2, 10(x1)
		sb x2, 11(x1)

		# Test loads
		lw x3, 4(x0)
		
		lh x4, 4(x0)
		lh x5, 6(x0)
		lhu x6, 8(x0)
		lhu x7, 10(x0)

		lb x8, 4(x0)
		lb x9, 5(x0)
		lb x10, 6(x0)
		lb x11, 7(x0)
		lbu x12, 8(x0)
		lbu x13, 9(x0)
		lbu x14, 10(x0)
		lbu x15, 11(x0)

		sw x3, 4(x0)
		sw x4, 4(x0)
		sw x5, 4(x0)
		sw x6, 4(x0)
		sw x7, 4(x0)
		sw x8, 4(x0)
		sw x9, 4(x0)
		sw x10, 4(x0)
		sw x11, 4(x0)
		sw x12, 4(x0)
		sw x13, 4(x0)
		sw x14, 4(x0)
		sw x15, 4(x0)

		# Test loads, with stalling
		lw x16, 4(x0)
		
		lh x17, 4(x0)
		lh x18, 6(x0)
		lhu x19, 8(x0)
		lhu x20, 10(x0)

		lb x21, 4(x0)
		lb x22, 5(x0)
		lb x23, 6(x0)
		lb x24, 7(x0)
		lbu x25, 8(x0)
		lbu x26, 9(x0)
		lbu x27, 10(x0)
		lbu x28, 11(x0)

		sw x16, 4(x0)
		sw x17, 4(x0)
		sw x18, 4(x0)
		sw x19, 4(x0)
		sw x20, 4(x0)
		sw x21, 4(x0)
		sw x22, 4(x0)
		sw x23, 4(x0)
		sw x24, 4(x0)
		sw x25, 4(x0)
		sw x26, 4(x0)
		sw x27, 4(x0)
		sw x28, 4(x0)

		nop
		nop
		
		.end _start
		.size _start, .-_start
