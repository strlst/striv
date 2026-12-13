# mip_ro: every bit of mip is read-only (privileged spec, mip and mie registers).
# MEIP follows the external interrupt controller, MTIP the timer (mtime >= mtimecmp), MSIP and
# all other bits are zero. Every CSR write form must leave mip unchanged, with nothing pending
# and with MEIP and MTIP pending, and must not trap. mie stays writable for MEIE and MTIE.
# Needs one pulse on the external interrupt line (tb_cpu EXT_IRQ_AT, see sim/regress.list).
# Prints "mip read-only: ok", or "mip read-only: FAIL x" where x names the failed step (T: a trap).
# Interrupts stay disabled (mstatus.MIE = 0) throughout.
	.text
	.align  2
	.globl  _start
_start:
	la t0, trap
	csrw mtvec, t0
	li s1, -1                      # all ones
	li s2, 0x880                   # MEIP | MTIP
	li s3, 0xffff8008              # mtimecmp (lo at +0, hi at +4)
	lui s4, 0xffff4                # external interrupt controller (0xffff4000)

	# nothing pending: every write form leaves mip at 0
	li s0, 'A'
	csrrw a0, mip, s1
	csrr a1, mip
	or a0, a0, a1
	bnez a0, fail
	li s0, 'B'
	csrrs a0, mip, s1
	csrr a1, mip
	or a0, a0, a1
	bnez a0, fail
	li s0, 'C'
	csrrc a0, mip, s1
	csrr a1, mip
	or a0, a0, a1
	bnez a0, fail
	li s0, 'D'
	csrrwi a0, mip, 31
	csrr a1, mip
	or a0, a0, a1
	bnez a0, fail
	li s0, 'E'
	csrrsi a0, mip, 31
	csrr a1, mip
	or a0, a0, a1
	bnez a0, fail
	li s0, 'F'
	csrrci a0, mip, 31
	csrr a1, mip
	or a0, a0, a1
	bnez a0, fail

	# mie stays writable for MEIE and MTIE
	li s0, 'G'
	csrw mie, s2
	csrr a1, mie
	bne a1, s2, fail
	csrw mie, x0

	# make MTIP pending: mtimecmp = 0 (hi first, so the compare never passes through a smaller value)
	li s0, 'H'
	sw x0, 4(s3)
	sw x0, 0(s3)
	li a2, 0x80
	jal wait_mip
	# MEIP: wait for the controller to latch the pulse, then for mip
	li s0, 'I'
	li t1, 5000
1:	lw a0, 0(s4)
	andi a0, a0, 1
	bnez a0, 2f
	addi t1, t1, -1
	bnez t1, 1b
	j fail
2:	mv a2, s2
	jal wait_mip

	# both pending: every write form leaves mip at MEIP | MTIP
	li s0, 'J'
	csrrw a0, mip, x0
	csrr a1, mip
	bne a0, s2, fail
	bne a1, s2, fail
	li s0, 'K'
	csrrc a0, mip, s1
	csrr a1, mip
	bne a0, s2, fail
	bne a1, s2, fail
	li s0, 'L'
	csrrs a0, mip, s1
	csrr a1, mip
	bne a0, s2, fail
	bne a1, s2, fail
	li s0, 'M'
	csrrwi a0, mip, 0
	csrr a1, mip
	bne a0, s2, fail
	bne a1, s2, fail
	li s0, 'N'
	csrrci a0, mip, 31
	csrr a1, mip
	bne a0, s2, fail
	bne a1, s2, fail
	li s0, 'O'
	csrrsi a0, mip, 31
	csrr a1, mip
	bne a0, s2, fail
	bne a1, s2, fail

	# clear the sources: the controller by a write, the timer by moving mtimecmp ahead
	li s0, 'P'
	sw x0, 0(s4)
	sw s1, 4(s3)
	li a2, 0
	jal wait_mip

	jal prefix
	li a0, 'o'
	jal putc
	li a0, 'k'
	jal putc
	j newline

# wait until mip == a2 (bounded); fail otherwise
wait_mip:
	li t1, 1000
1:	csrr a0, mip
	beq a0, a2, 2f
	addi t1, t1, -1
	bnez t1, 1b
	j fail
2:	ret

trap:
	li s0, 'T'
fail:
	jal prefix
	.irp c, 'F', 'A', 'I', 'L', ' '
	li a0, \c
	jal putc
	.endr
	mv a0, s0
	jal putc
newline:
	li a0, '\n'
	jal putc
done:
	j done

# print "mip read-only: " (characters from immediates: asm programs have no data section)
prefix:
	mv t3, ra
	.irp c, 'm', 'i', 'p', ' ', 'r', 'e', 'a', 'd', '-', 'o', 'n', 'l', 'y', ':', ' '
	li a0, \c
	jal putc
	.endr
	mv ra, t3
	ret

# print the character in a0
putc:
1:	lbu t0, -8(x0)
	andi t0, t0, 1
	beqz t0, 1b
	sb a0, -4(x0)
	ret
	.end
