# illegal_op: every register-register encoding (opcode OP, 0x33), all 128 funct7 x 8 funct3 values.
# RV32IM defines 18 of them: funct7 0000000 (RV32I) and 0000001 (M) with every funct3, and 0100000 with
# funct3 000 (SUB) and 101 (SRA). The other 1006 are reserved and must raise an illegal-instruction
# exception: one trap, mcause 2, mepc = the instruction, rd not written. A defined one must write rd and
# not trap (riscv-tests check the results). A reserved word behind a taken branch or jump must not trap.
# Prints "illegal op: ok", or "illegal op: FAIL xxxx": the first bad encoding as hex funct7 * 8 + funct3,
# 1000 for the branch case, 2000 for a wrong number of traps in total.
	.text
	.align  2
	.globl  _start
_start:
	la t0, trap
	csrw mtvec, t0
	li s0, 0                       # encoding under test: funct7 * 8 + funct3
	li s3, 0                       # traps since the last check
	li s5, 0x5a5a5a5a              # marker in rd, not a result of any defined operation below
	li s7, 0                       # traps in total
	li a1, 0x12345678
	li a2, 3

	.set f7, 0
	.rept 128
	.set f3, 0
	.rept 8
	mv a0, s5
	.word (f7 << 25) | (12 << 20) | (11 << 15) | (f3 << 12) | (10 << 7) | 0x33   # op a0, a1, a2
	jal check
	.set f3, f3 + 1
	.endr
	.set f7, f7 + 1
	.endr

	# wrong path: a reserved encoding (funct7 0000010) is fetched, but never executed
	li s0, 0x1000
	beq x0, x0, 1f
	.word 0x04c58533
1:	nop
	j 2f
	.word 0x04c58533
2:	nop
	nop
	nop
	nop
	bnez s3, fail

	li s0, 0x2000
	li t0, 1006
	bne s7, t0, fail

	jal prefix
	li a0, 'o'
	jal putc
	li a0, 'k'
	jal putc
	j newline

# check encoding s0; the instruction is two words before the return address
check:
	srli t0, s0, 3                 # funct7
	andi t1, s0, 7                 # funct3
	li t2, 1
	bleu t0, t2, defined
	li t2, 0x20
	bne t0, t2, reserved
	beqz t1, defined
	li t2, 5
	beq t1, t2, defined
reserved:
	li t2, 1
	bne s3, t2, fail               # one trap
	li t2, 2
	bne s4, t2, fail               # mcause: illegal instruction
	addi t2, ra, -8
	bne s6, t2, fail               # mepc
	bne a0, s5, fail               # rd not written
	j next
defined:
	bnez s3, fail                  # no trap
	beq a0, s5, fail               # rd written
next:
	li s3, 0
	addi s0, s0, 1
	ret

# record the trap and continue behind the instruction
	.align  2
trap:
	csrr s4, mcause
	csrr s6, mepc
	addi s3, s3, 1
	addi s7, s7, 1
	addi t6, s6, 4
	csrw mepc, t6
	mret

fail:
	jal prefix
	.irp c, 'F', 'A', 'I', 'L', ' '
	li a0, \c
	jal putc
	.endr
	.irp shift, 12, 8, 4, 0
	srli a0, s0, \shift
	jal puthex
	.endr
newline:
	li a0, '\n'
	jal putc
done:
	j done

# print "illegal op: " (characters from immediates: asm programs have no data section)
prefix:
	mv t3, ra
	.irp c, 'i', 'l', 'l', 'e', 'g', 'a', 'l', ' ', 'o', 'p', ':', ' '
	li a0, \c
	jal putc
	.endr
	mv ra, t3
	ret

# print the low four bits of a0 as a hex digit
puthex:
	andi a0, a0, 15
	li t0, 10
	blt a0, t0, 1f
	addi a0, a0, 'a' - '0' - 10
1:	addi a0, a0, '0'
# print the character in a0
putc:
1:	lbu t0, -8(x0)
	andi t0, t0, 1
	beqz t0, 1b
	sb a0, -4(x0)
	ret
	.end
