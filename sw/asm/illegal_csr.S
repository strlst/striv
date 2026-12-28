# illegal_csr: accesses to CSRs that do not exist, and writes to read-only CSRs, must raise an
# illegal-instruction exception: one trap, mcause 2, mepc = the instruction, rd not written. Reading a CSR that
# exists, and writing one that is not read-only, must not trap and must write rd.
# Each CSR below is read (csrrs a0, csr, x0) and written (csrrc a0, csr, a1 with a1 = 0: this counts as a write,
# but changes nothing). The unit bench osext_decode covers all addresses and instruction forms.
# Prints "illegal csr: ok", or "illegal csr: FAIL xxxx": the first bad access as hex address, plus 1000 for the
# write, 2000 for unimp, 3000 for the branch case, 4000 for a wrong number of traps in total.
	.text
	.align  2
	.globl  _start

	.set traps, 0                  # expected number of traps

# one instruction word, followed by the check; \id names it in the output
	.macro access word, id, check
	li s0, \id
	mv a0, s5
	.word \word
	jal \check
	.endm
	.macro read csr, check
	access ((\csr << 20) | (2 << 12) | (10 << 7) | 0x73), \csr, \check
	.endm
	.macro write csr, check
	access ((\csr << 20) | (11 << 15) | (3 << 12) | (10 << 7) | 0x73), (0x1000 + \csr), \check
	.endm
	.macro readwrite csr
	read \csr, legal
	write \csr, legal
	.endm
	.macro readonly csr
	read \csr, legal
	write \csr, illegal
	.set traps, traps + 1
	.endm
	.macro absent csr
	read \csr, illegal
	write \csr, illegal
	.set traps, traps + 2
	.endm

_start:
	la t0, trap
	csrw mtvec, t0
	li s3, 0                       # traps since the last check
	li s5, 0x5a5a5a5a              # marker in rd, not the value of any CSR
	li s7, 0                       # traps in total
	li a1, 0

	# mstatus misa mie mtvec mstatush mcountinhibit, mscratch mepc mcause mtval mip, tselect tdata1 tdata2,
	# mcycle minstret mcycleh minstreth
	.irp csr, 0x300, 0x301, 0x304, 0x305, 0x310, 0x320, 0x340, 0x341, 0x342, 0x343, 0x344, 0x7a0, 0x7a1, 0x7a2, 0xb00, 0xb02, 0xb80, 0xb82
	readwrite \csr
	.endr
	# mhpmevent3-31, mhpmcounter3-31, mhpmcounter3h-31h
	.irp base, 0x320, 0xb00, 0xb80
	.set n, 3
	.rept 29
	readwrite (\base + n)
	.set n, n + 1
	.endr
	.endr
	# mvendorid marchid mimpid mhartid mconfigptr, cycle instret cycleh instreth
	.irp csr, 0xf11, 0xf12, 0xf13, 0xf14, 0xf15, 0xc00, 0xc02, 0xc80, 0xc82
	readonly \csr
	.endr

	# the neighbours of every range above
	.irp csr, 0x2ff, 0x302, 0x303, 0x306, 0x30f, 0x311, 0x31f, 0x321, 0x322, 0x345, 0x79f, 0x7a3, 0xaff, 0xb01, 0xb20, 0xb7f, 0xb81, 0xba0, 0xbff, 0xc01, 0xc03, 0xc7f, 0xc81, 0xc83, 0xf10, 0xf16
	absent \csr
	.endr
	# CSRs of extensions and modes striv does not have: fflags fcsr, sstatus sie stvec sscratch satp, menvcfg mtinst
	# pmpcfg0 pmpaddr0 pmpaddr63 mseccfg, hstatus, tcontrol dcsr, custom, first and last address
	.irp csr, 0x001, 0x003, 0x100, 0x104, 0x105, 0x140, 0x180, 0x30a, 0x34a, 0x3a0, 0x3b0, 0x3ef, 0x747, 0x600, 0x7a5, 0x7b0, 0x7c0, 0x5c0, 0x000, 0xfff
	absent \csr
	.endr

	# unimp is csrrw x0, cycle, x0: a write
	access 0xc0001073, 0x2000, illegal
	.set traps, traps + 1

	# wrong path: illegal accesses (csrw mhartid, x0 and csrr a0, satp) are fetched, but never executed
	li s0, 0x3000
	beq x0, x0, 1f
	.word 0xf1401073
1:	nop
	j 2f
	.word 0x18002573
2:	nop
	nop
	nop
	nop
	bnez s3, fail

	li s0, 0x4000
	li t0, traps
	bne s7, t0, fail

	jal prefix
	li a0, 'o'
	jal putc
	li a0, 'k'
	jal putc
	j newline

# the checked instruction is two words before the return address
illegal:
	li t2, 1
	bne s3, t2, fail               # one trap
	li t2, 2
	bne s4, t2, fail               # mcause: illegal instruction
	addi t2, ra, -8
	bne s6, t2, fail               # mepc
	bne a0, s5, fail               # rd not written
	li s3, 0
	ret
legal:
	bnez s3, fail                  # no trap
	beq a0, s5, fail               # rd written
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

# print "illegal csr: " (characters from immediates: asm programs have no data section)
prefix:
	mv t3, ra
	.irp c, 'i', 'l', 'l', 'e', 'g', 'a', 'l', ' ', 'c', 's', 'r', ':', ' '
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
