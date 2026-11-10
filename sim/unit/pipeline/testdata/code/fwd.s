		.text
		.align  2
		.globl  _start

_start:
		nop

		# ALU forwarding, operand A
		addi x1, x0, 0x55
		addi x1, x0, 0xAA
		sub x2, x1, x0
		sub x3, x1, x0
		sub x4, x1, x0
		sub x5, x1, x0
		sw x2, 4(x0)
		sw x3, 8(x0)
		sw x4, 12(x0)
		sw x5, 16(x0)

		# ALU forwarding, operand B
		addi x6, x0, 0x33
		addi x6, x0, 0xCC
		sub x7, x0, x6
		sub x8, x0, x6
		sub x9, x0, x6
		sub x10, x0, x6
		sw x7, 4(x0)
		sw x8, 8(x0)
		sw x9, 12(x0)
		sw x10, 16(x0)

		# Forward load addresses
		addi x19, x0, 0x80
		lw x31, 4(x19)
		lw x31, 8(x19)
		lw x31, 12(x19)

		# Forward store data
		addi x20, x0, 0x234
		sw x20, 4(x0)
		sw x20, 8(x0)
		sw x20, 12(x0)

		# Forward store addresses
		addi x21, x0, 0x80
		sw x0, 4(x21)
		sw x0, 8(x21)
		sw x0, 12(x21)

		# No forwarding of register x0
		ori x0, x0, 0x99
		add x1, x0, x0
		add x2, x0, x0
		add x3, x0, x0
		sw x1, 4(x0)
		sw x2, 8(x0)
		sw x3, 12(x0)

		# Check if only registers are forwarded
		addi x4, x0, -4
		addi x5, x0, 4
		addi x6, x0, 4
		addi x7, x0, 4
		sw x5, 4(x0)
		sw x6, 8(x0)
		sw x7, 12(x0)

		addi x4, x0, -4
		addi x5, x0, 4
		addi x6, x0, 4
		addi x7, x0, 4
		sw x5, 4(x0)
		sw x6, 8(x0)
		sw x7, 12(x0)

		addi x31, x0, -1
		addi x4, x0, -4
		andi x5, x31, 4
		andi x6, x31, 4
		andi x7, x31, 4
		sw x5, 4(x0)
		sw x6, 8(x0)
		sw x7, 12(x0)

		addi x4, x0, -4
		ori x5, x0, 4
		ori x6, x0, 4
		ori x7, x0, 4
		sw x5, 4(x0)
		sw x6, 8(x0)
		sw x7, 12(x0)

		addi x4, x0, -4
		xori x5, x0, 4
		xori x6, x0, 4
		xori x7, x0, 4
		sw x5, 4(x0)
		sw x6, 8(x0)
		sw x7, 12(x0)

		addi x4, x0, -4
		lui x5, 4
		lui x6, 4
		lui x7, 4
		sw x5, 4(x0)
		sw x6, 8(x0)
		sw x7, 12(x0)

		addi x4, x0, -4
		slti x5, x0, 4
		slti x6, x0, 4
		slti x7, x0, 4
		sw x5, 4(x0)
		sw x6, 8(x0)
		sw x7, 12(x0)

		# Forward loaded data
		lw x11, 4(x0)
		sub x12, x11, x0
		sub x13, x11, x0
		sub x14, x11, x0
		sw x12, 4(x0)
		sw x13, 8(x0)
		sw x14, 12(x0)

		lw x15, 4(x0)
		sub x16, x0, x15
		sub x17, x0, x15
		sub x18, x0, x15
		sw x16, 4(x0)
		sw x17, 8(x0)
		sw x18, 12(x0)

		.end _start
		.size _start, .-_start
