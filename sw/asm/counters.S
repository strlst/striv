# counters: mcycle and minstret (miriv-bugs B23), their high halves and the read-only copies cycle and instret.
# minstret counts retired instructions: each sequence between "begin" and "expect" has a count worked out by hand
# from the source. The csrw in "begin" does not count itself, the csrr in "expect" sees everything before it. An
# instruction that traps does not retire, but the handler's five instructions do.
# mcycle counts clock cycles, also while the pipeline stalls.
# Prints "counters: ok", or "counters: FAIL xx" with the number (hex) of the failed step.
	.text
	.align  2
	.globl  _start

	.macro begin id
	li s0, \id
	csrw minstret, x0
	.endm
	.macro expect n
	csrr a0, minstret
	li a1, \n
	bne a0, a1, fail
	.endm
	.macro equal reg, value
	li t0, \value
	bne \reg, t0, fail
	.endm

_start:
	la t0, trap
	csrw mtvec, t0
	li s1, 0x100                   # scratch words in DMEM
	li s2, 100
	li s3, 7

	# straight-line code
	begin 0x01
	expect 0
	begin 0x02
	nop
	expect 1
	begin 0x03
	.rept 5
	addi t1, t1, 1
	.endr
	expect 5

	# loads and stores: memory stalls and the load-use bubble
	begin 0x04
	sw s2, 0(s1)
	lw t1, 0(s1)
	add t1, t1, t1
	expect 3
	begin 0x05
	lw t1, 0(s1)
	lw t2, 0(s1)
	sw t2, 4(s1)
	expect 3
	begin 0x06
	lw t1, 0(s1)
	expect 1

	# mul/div: bubbles while the unit is busy
	begin 0x07
	mul t1, s2, s3
	expect 1
	begin 0x08
	div t1, s2, s3
	expect 1
	begin 0x09
	div t1, s2, s3
	rem t2, s2, t1
	mulhu t3, t2, s2
	nop
	expect 4
	begin 0x0a
	lw t1, 0(s1)
	div t1, s2, t1
	expect 2

	# jumps and branches: the wrong path (illegal words here) does not count
	begin 0x0b
	j 1f
	.word 0, 0
1:	expect 1
	begin 0x0c
	la t0, 1f                      # two instructions
	jr t0
	.word 0, 0, 0
1:	expect 3
	begin 0x0d
	beq x0, x0, 1f
	.word 0, 0, 0
1:	expect 1
	begin 0x0e
	bne x0, x0, 1f
	nop
	nop
1:	expect 3
	begin 0x0f                     # 1 + 10 * 3
	li t0, 10
1:	addi t0, t0, -1
	nop
	bnez t0, 1b
	expect 31
	begin 0x10                     # 1 + 10 * 4, and the nop in 5 of 10 rounds
	li t0, 10
1:	addi t0, t0, -1
	andi t1, t0, 1
	beqz t1, 2f
	nop
2:	bnez t0, 1b
	expect 46

	# exceptions: only the handler counts
	begin 0x11
	ecall
	expect 5
	begin 0x12
	ebreak
	expect 5
	begin 0x13
	.word 0
	expect 5
	begin 0x14
	lw t1, 1(s1)
	expect 5
	begin 0x15
	sw t1, 1(s1)
	expect 5
	begin 0x16
	nop
	csrw cycle, x0                 # read-only
	expect 6

	# system instructions
	begin 0x17
	wfi
	fence
	csrr t0, mscratch
	expect 3
	begin 0x18
	csrw mscratch, s2
	csrw mcycle, x0
	expect 2
	begin 0x19
	csrs minstret, x0              # not a write: counts
	expect 1

	# writes to minstret: the next instruction reads the value written
	li s0, 0x20
	csrwi minstret, 9
	csrrwi a0, minstret, 20
	csrr a1, minstret
	csrr a2, minstret
	equal a0, 9
	equal a1, 20
	equal a2, 21
	li s0, 0x21                    # carry into the high half
	li t0, -1
	csrwi minstreth, 5
	csrw minstret, t0
	nop
	csrr a0, minstret
	csrr a1, minstreth
	equal a0, 0
	equal a1, 6
	li s0, 0x22                    # set and clear bits, read through the copies
	csrwi minstret, 8
	csrsi minstret, 3
	csrr a0, instret
	csrr a1, instreth
	equal a0, 11
	equal a1, 6
	csrwi minstret, 15
	csrci minstret, 3
	csrr a0, instret
	equal a0, 12
	li s0, 0x23                    # both halves all ones: one instruction later 0
	li t0, -1
	csrw minstret, t0
	csrw minstreth, t0
	nop
	csrr a0, minstret
	csrr a1, minstreth
	equal a0, 0
	equal a1, 0

	# mcycle: one cycle per instruction without stalls
	li s0, 0x30
	csrr a0, mcycle
	csrr a1, mcycle
	sub a1, a1, a0
	equal a1, 1
	li s0, 0x31
	csrr a0, cycle
	.rept 10
	nop
	.endr
	csrr a1, cycle
	sub a1, a1, a0
	equal a1, 11
	li s0, 0x32                    # a division takes more than 20 cycles
	csrr a0, mcycle
	div t1, s2, s3
	csrr a1, mcycle
	sub a1, a1, a0
	li t0, 20
	blt a1, t0, fail
	li s0, 0x33                    # write, carry into the high half
	csrwi mcycleh, 7
	li t0, -4
	csrw mcycle, t0
	csrr a0, mcycle
	.rept 4
	nop
	.endr
	csrr a1, mcycleh
	csrr a2, cycleh
	equal a0, -4
	equal a1, 8
	equal a2, 8
	li s0, 0x34                    # a write that waits for a stalled load happens once
	csrwi mcycle, 0
	lw t1, 0(s1)
	csrrsi a0, mcycle, 16
	csrr a1, mcycle
	li t0, 16
	bgeu a0, t0, fail              # the old value, without the bit just set
	sub a1, a1, a0
	equal a1, 16

	jal prefix
	li a0, 'o'
	jal putc
	li a0, 'k'
	jal putc
	j newline

# skip the instruction that trapped (five instructions)
	.align  2
trap:
	csrr t6, mepc
	addi t6, t6, 4
	csrw mepc, t6
	nop
	mret

fail:
	jal prefix
	.irp c, 'F', 'A', 'I', 'L', ' '
	li a0, \c
	jal putc
	.endr
	srli a0, s0, 4
	jal puthex
	mv a0, s0
	jal puthex
newline:
	li a0, '\n'
	jal putc
done:
	j done

# print "counters: " (characters from immediates: asm programs have no data section)
prefix:
	mv t3, ra
	.irp c, 'c', 'o', 'u', 'n', 't', 'e', 'r', 's', ':', ' '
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
