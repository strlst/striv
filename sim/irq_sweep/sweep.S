// striv interrupt sweep program (sim/irq_sweep.sh). One instruction class per build
// (-DCLASS=n). The body runs with interrupts enabled; the handler only counts. The
// program prints a signature of everything the body computes; with a correct core it is
// the same whether or not (and wherever) one interrupt is taken. Handler-only registers:
// s10, s11, t6. Output: signature, ecall count, then "#" and the interrupt count.
#define UART_PUT(reg) 9: lbu t6, -8(x0); andi t6, t6, 1; beqz t6, 9b; sb reg, -4(x0)
#define REP4(...) __VA_ARGS__; __VA_ARGS__; __VA_ARGS__; __VA_ARGS__
#define REP16(...) REP4(__VA_ARGS__); REP4(__VA_ARGS__); REP4(__VA_ARGS__); REP4(__VA_ARGS__)
  .section .text.init
  .globl _start
_start:
  j reset
  .align 2
handler:
  csrr t6, mcause
  bltz t6, 1f
  addi s10, s10, 1          // ecall: skip it
  csrr t6, mepc
  addi t6, t6, 4
  csrw mepc, t6
  mret
1:addi s11, s11, 1          // interrupt: count
  lui t6, 0xffff4            // clear the external interrupt (controller at 0xffff4000)
  sw x0, 0(t6)
  mret
reset:
  li s10, 0; li s11, 0
  la t0, handler; csrw mtvec, t0
  li t0, 0x800; csrw mie, t0          // MEIE
  la a0, data
  li s2, 0; li s3, 0; li s4, 0; li s5, 1; li s6, 3; li s7, 0; li s8, 0; li s9, 0
  li t3, 0; li t4, 0; li t5, 0; csrw mscratch, x0
  csrw minstret, x0; nop; nop; nop; nop; nop; nop; nop
  csrsi mstatus, 8                    // MIE on
body:
#if CLASS == 1   // ALU
  REP16(addi s2, s2, 1); REP16(xor s3, s3, s2); REP16(addi s2, s2, 3)
#elif CLASS == 2 // load (read-modify-write of a memory counter, plus accumulate)
  REP16(lw t0, 0(a0); addi t0, t0, 1; sw t0, 0(a0); lw t1, 4(a0); add s3, s3, t1)
#elif CLASS == 3 // store: running pointer, stores to DMEM, and characters to the UART
  REP16(addi s2, s2, 1; sw s2, 8(a0); addi a0, a0, 4)
  li t2, 'a'
  REP16(sb t2, -4(x0); addi t2, t2, 1; nop; nop; nop; nop; nop; nop; nop; nop; nop; nop; nop; nop)
#elif CLASS == 4 // CSR: swap chain through mscratch, set/clear
  REP16(addi s4, s4, 1; csrrw s4, mscratch, s4; csrrs s3, mscratch, x0; add s2, s2, s3)
  REP16(csrrsi s5, mscratch, 4; csrrci s6, mscratch, 4; add s2, s2, s5; add s2, s2, s6)
#elif CLASS == 5 // mul/div
  REP16(mul s5, s5, s6; addi s5, s5, 1; divu s7, s5, s6; add s2, s2, s7; rem s8, s5, s6; add s2, s2, s8)
#elif CLASS == 6 // jal / jalr
  REP16(jal ra, func; add s2, s2, ra; la t0, func; jalr ra, 0(t0); add s3, s3, ra)
#elif CLASS == 7 // branches: counted loop, taken and not-taken
  li t0, 40
1:addi s2, s2, 1
  andi t1, s2, 1
  beqz t1, 2f
  addi s3, s3, 1
2:addi t0, t0, -1
  bnez t0, 1b
#elif CLASS == 8 // ecall (handler skips it and counts in s10)
  REP16(addi s2, s2, 1; ecall; addi s3, s3, 2)
#endif
  csrci mstatus, 8                    // MIE off
  nop; nop; nop; nop
  csrr s0, minstret; li t0, 6; mul t0, t0, s11; sub s0, s0, t0   // the handler's interrupt path is 6 instructions
  // signature hash over s2..s9, mscratch, memory words 0..20; printed with s10 (ecalls), then s11 (irqs)
  li a2, 0
  mv a1, s2; jal mix; mv a1, s3; jal mix; mv a1, s4; jal mix; mv a1, s5; jal mix
  mv a1, s6; jal mix; mv a1, s7; jal mix; mv a1, s8; jal mix; mv a1, s9; jal mix
  csrr a1, mscratch; jal mix
  la a0, data; li s2, 0
3:lw a1, 0(a0); jal mix; addi a0, a0, 4; addi s2, s2, 1; li t0, 21; bne s2, t0, 3b
  mv a1, a2; jal put
  mv a1, s10; jal put
  mv a1, s0; jal put
  li t2, '#'; UART_PUT(t2)
  mv a1, s11; jal put
  li t2, '\n'; UART_PUT(t2)
4:j 4b
mix:                                  // a2 = rotl(a2, 5) ^ a1 + a1
  slli t0, a2, 5; srli t1, a2, 27; or a2, t0, t1; xor a2, a2, a1; add a2, a2, a1
  ret
func:
  addi s9, s9, 1
  ret
put:                                  // a1 as 8 hex digits and a space
  li t4, 28
5:srl t5, a1, t4; andi t5, t5, 15; addi t5, t5, -10
  bltz t5, 6f; addi t5, t5, 39
6:addi t5, t5, 58; UART_PUT(t5)
  addi t4, t4, -4; bgez t4, 5b
  li t5, ' '; UART_PUT(t5)
  ret
  .data
data: .word 0, 7
  .fill 30, 4, 0
