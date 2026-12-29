# inputs: self-checking test of the external interrupt controller (rtl/soc/irqctl.vhd) from the CPU's side:
# enable register, levels and events of the buttons and switches, the interrupt they raise, and that
# the external line's pending bit at 0xffff4000 is not affected by any of it.
# Needs the stimulus given in sim/regress.list: EXT_IRQ_AT and INPUT_SCRIPT of tb_cpu.
# Prints "inputs: ok", or "inputs: FAIL x" where x names the failed step (T: an unexpected trap).
	.text
	.align  2
	.globl  _start
_start:
	la t0, trap
	csrw mtvec, t0
	lui s4, 0xffff4                # external interrupt controller (0xffff4000)
	li s5, 0x800                   # MEIP, MEIE
	li s6, 0                       # the trap handler expects no interrupt yet
	li s7, 0                       # events seen by the handler
	li s8, 0                       # interrupts taken

	# after reset: only the external line is enabled, no level, no event
	li s0, 'A'
	lw a0, 4(s4)
	li a1, 1
	bne a0, a1, fail
	lw a0, 8(s4)
	bnez a0, fail
	lw a0, 12(s4)
	bnez a0, fail

	# external line pulse: pending, and still pending after writes to all other addresses
	li s0, 'B'
	mv a1, s4
	li a2, 1
	jal wait_reg
	mv a3, s5
	jal wait_mip
	li s0, 'C'
	li a0, -1
	sw a0, 8(s4)
	sw a0, 12(s4)
	sw a0, 16(s4)
	lui a1, 0xffff6
	sw a0, 0(a1)
	lw a0, 0(s4)
	li a1, 1
	bne a0, a1, fail
	# disabled: pending, but no interrupt
	li s0, 'D'
	sw x0, 4(s4)
	li a3, 0
	jal wait_mip
	lw a0, 0(s4)
	beqz a0, fail
	sw x0, 0(s4)
	lw a0, 0(s4)
	bnez a0, fail

	# input 1 goes high: level and event, no interrupt while disabled
	li s0, 'E'
	addi a1, s4, 12
	li a2, 0x0002
	jal wait_reg
	lw a0, 8(s4)
	bne a0, a2, fail
	li a3, 0
	jal wait_mip
	li s0, 'F'
	li a0, 2
	sw a0, 4(s4)
	mv a3, s5
	jal wait_mip
	lw a0, 0(s4)                   # the external line has nothing to do with it
	bnez a0, fail

	# input 1 goes low: a second event; events are cleared one by one
	li s0, 'G'
	li a2, 0x0202
	jal wait_reg
	lw a0, 8(s4)
	bnez a0, fail
	li s0, 'H'
	li a0, 0x0002
	sw a0, 12(s4)
	lw a0, 12(s4)
	li a2, 0x0200
	bne a0, a2, fail
	mv a3, s5
	jal wait_mip
	li s0, 'I'
	li a0, 0x02
	sb a0, 13(s4)                  # byte access
	lw a0, 12(s4)
	bnez a0, fail
	li a3, 0
	jal wait_mip

	# inputs 4 and 5 at once, as an interrupt; the handler clears the events
	li s0, 'J'
	li s6, 1
	csrw mie, s5
	csrsi mstatus, 8
	li t1, 5000
1:	bnez s7, 2f
	addi t1, t1, -1
	bnez t1, 1b
	j fail
2:	csrci mstatus, 8
	li s6, 0
	li s0, 'K'
	li a0, 0x0030
	bne s7, a0, fail
	li a0, 1                       # taken exactly once
	bne s8, a0, fail
	lw a0, 12(s4)
	bnez a0, fail
	lw a0, 8(s4)
	li a1, 0x30
	bne a0, a1, fail

	jal prefix
	li a0, 'o'
	jal putc
	li a0, 'k'
	jal putc
	j newline

# wait until the word at a1 equals a2 (bounded); fail otherwise
wait_reg:
	li t1, 5000
1:	lw a0, 0(a1)
	beq a0, a2, 2f
	addi t1, t1, -1
	bnez t1, 1b
	j fail
2:	ret

# wait until mip == a3 (bounded: it follows a write to the controller a few cycles later); fail otherwise
wait_mip:
	li t1, 20
1:	csrr a0, mip
	beq a0, a3, 2f
	addi t1, t1, -1
	bnez t1, 1b
	j fail
2:	ret

	.align 2
trap:
	beqz s6, trap_fail
	csrr t0, mcause
	li t2, 0x8000000b
	bne t0, t2, trap_fail
	lw s7, 12(s4)
	sw s7, 12(s4)
	addi s8, s8, 1
	mret
trap_fail:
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

# print "inputs: " (characters from immediates: asm programs have no data section)
prefix:
	mv t3, ra
	.irp c, 'i', 'n', 'p', 'u', 't', 's', ':', ' '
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
