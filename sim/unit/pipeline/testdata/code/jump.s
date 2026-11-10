		.text
		.align  2
		.globl  _start

_start:
		nop
		addi x1, x0, -1
		addi x2, x0, 1
		addi x3, x0, 0x55
		addi x4, x0, %lo(_func)
		addi x5, x0, %lo(jr_test)

		# Test J
		j j_okay
		nop
		nop
		nop
		sw x3, 4(x0)			# not executed if correct
j_okay:
		sw x0, 4(x0)

		# Test BNE
		bne x0, x0, bne_false_fail
		nop
		nop
		nop
bne_false_okay:
		sw x0, 8(x0)
		bne x0, x1, bne_true_okay
		nop
		nop
		nop
		sw x3, 12(x0)			# not executed if correct
bne_true_okay:
		sw x0, 12(x0)
		j bne_end
		nop
		nop
		nop
bne_false_fail:
		sw x3, 8(x0)
bne_end:

		# Test BEQ
		beq x0, x1, beq_false_fail
		nop
		nop
		nop
beq_false_okay:
		sw x0, 16(x0)
		beq x0, x0, beq_true_okay
		nop
		nop
		nop
		sw x3, 20(x0)			# not executed if correct
beq_true_okay:
		sw x0, 20(x0)
		j beq_end
		nop
		nop
		nop
beq_false_fail:
		sw x3, 16(x0)
beq_end:

		# Test BLT
		blt x0, x0, blt_false1_fail
		nop
		nop
		nop
blt_false1_okay:
		sw x0, 24(x0)
		blt x0, x1, blt_false2_fail
		nop
		nop
		nop
blt_false2_okay:
		sw x0, 28(x0)
		blt x0, x2, blt_true_okay
		nop
		nop
		nop
		sw x3, 32(x0)			# not executed if correct
blt_true_okay:
		sw x0, 32(x0)
		j blt_end
		nop
		nop
		nop
blt_false1_fail:
		sw x3, 24(x0)
blt_false2_fail:
		sw x3, 28(x0)
blt_end:

		# Test BGE
		bge x0, x2, bge_false_fail
		nop
		nop
		nop
bge_false_okay:
		sw x0, 24(x0)
		bge x0, x0, bge_true1_okay
		nop
		nop
		nop
		sw x3, 28(x0)			# not executed if correct
bge_true1_okay:
		sw x0, 28(x0)
		bge x2, x1, bge_true2_okay
		nop
		nop
		nop
		sw x3, 32(x0)			# not executed if correct
bge_true2_okay:
		sw x0, 32(x0)
		j bge_end
		nop
		nop
		nop
bge_false_fail:
		sw x3, 24(x0)
bge_end:

		# Test BLTU
		bltu x0, x0, bltu_false1_fail
		nop
		nop
		nop
bltu_false1_okay:
		sw x0, 24(x0)
		bltu x1, x2, bltu_false2_fail
		nop
		nop
		nop
bltu_false2_okay:
		sw x0, 28(x0)
		bltu x0, x1, bltu_true_okay
		nop
		nop
		nop
		sw x3, 32(x0)			# not executed if correct
bltu_true_okay:
		sw x0, 32(x0)
		j bltu_end
		nop
		nop
		nop
bltu_false1_fail:
		sw x3, 24(x0)
bltu_false2_fail:
		sw x3, 28(x0)
bltu_end:

		# Test BGEU
		bgeu x2, x1, bgeu_false_fail
		nop
		nop
		nop
bgeu_false_okay:
		sw x0, 24(x0)
		bgeu x0, x0, bgeu_true1_okay
		nop
		nop
		nop
		sw x3, 28(x0)			# not executed if correct
bgeu_true1_okay:
		sw x0, 28(x0)
		bgeu x1, x0, bgeu_true2_okay
		nop
		nop
		nop
		sw x3, 32(x0)			# not executed if correct
bgeu_true2_okay:
		sw x0, 32(x0)
		j bgeu_end
		nop
		nop
		nop
bgeu_false_fail:
		sw x3, 24(x0)
bgeu_end:

		# Test JR
		jalr x0, x5       # x5 contains the address of jr_test, instr=0x00028067
		nop
		nop
		nop
		sw x3, 36(x0)           # not executed if correct
jr_test:
		sw x0, 36(x0)

		# Test JAL
		jalr x31, x4
		nop                     # should return here, these three NOPs are executed twice
		nop
		nop
		sw x0, 44(x0)

		jalr x31, 4(x4)
		nop                     # should return here, these three NOPs are executed twice
		nop
		nop
		sw x0, 44(x0)

pc_val:	auipc x31, 1
		lui x30, 1
		addi x29, x0, %lo(pc_val)
		nop
		nop
		or x30, x30, x29
		nop
		nop
		beq x30, x31, auipc_test
		nop
		nop
		nop
		sw x3, 48(x0)			# not executed if correct
auipc_test:
		sw x0, 48(x0)


# Endless loop
loop:	sw x0, 52(x0)
		j loop
		nop
		nop
		nop

_func:
		sw x0, 40(x0)           # shall be executed at first call only
		sw x0, 40(x0)
		jr x31
		nop
		nop
		nop

		.end _start
		.size _start, .-_start

# somehow two functions in one file do not work in gcc
#		.text
#		.align  2
#		.globl  _func
#
#_func:
#		sw x0, 40(x0)
#		jr x31
#		nop
#		nop
#		nop
#
#		.end _func
#		.size _func, .-_func
