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

		addi x3, x0, 1
		nop
		nop
		sw x3, 12(x0)
		nop
		nop

		# Test basic stores
		sw x1, 0(x2)
		sw x1, 4(x2)
		sw x2, 8(x1)
		sw x2, 12(x1)
		sw x3, -4(x1)
		sw x3, -8(x1)

		# Test arithmetic
		add x4, x1, x2
		sub x5, x1, x2
		sll x6, x1, x3
		and x7, x1, x2
		or x8, x1, x2
		xor x9, x1, x2
		srl x10, x1, x3
		slt x11, x1, x2
		sltu x12, x1, x2
		slli x13, x2, 4
		srli x14, x2, 4
		srai x15, x2, 4
		sra x16, x2, x3
		sra x17, x1, x3
		addi x18, x1, 1
		addi x19, x1, -1
		slti x20, x1, -1
		sltiu x21, x1, -1
		slti x22, x2, -1
		sltiu x23, x2, -1
		andi x24, x1, -1
		ori x25, x1, -4
		xori x26, x1, -1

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

		nop
		nop

		.end _start
		.size _start, .-_start
