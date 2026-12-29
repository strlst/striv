# Deviations of rtl/core from the miriv reference

Every change to the code in `rtl/core` gets an entry here (newest last): why, what changed, its scope, and how it was
verified, with the numbers (those of D1 to D4 are in `status.md`, entry of the same date). Code is quoted where the text needs
it; the exact diff is in the commit, e.g. `git log -p --grep='deviation D5)' -- rtl/core`. Formatting-only changes are not listed
(`code-style.md`). Each deviation is planned first, reviewed by the owner, and committed on its own.

## D1 (2026-11-15): `mscratch` becomes readable and writable (fixes B7)

**Why.** The privileged specification (machine-level ISA 1.13, section "Machine Scratch
Register") defines `mscratch` (CSR 0x340) as an MXLEN-bit read/write register for machine
mode, with no fields and no side effects. In miriv the register existed (signal, reset,
clocked update) but the address decoder ignored it: writes were dropped, reads gave 0.
riscv-tests `rv32mi-csr` failed at test 22.

**Change.** `rtl/core/osext/csr.vhd`, process `async`, one branch of the address decoder,
using the same two statements as `mtvec` (a plain register without mask and without
write-back forwarding, because only software writes it):

```vhdl
-        when MSCRATCH_ADR => null;
+        when MSCRATCH_ADR =>
+          readdata <= read_csr(mscratch.reg, csrread);
+          mscratch.regnext <= write_csr(op, mscratch.reg, writedata, csrwrite);
```

Reset value stays zero (the spec leaves it open). `mtval` is not touched: it stays
read-only zero, which the spec allows for a platform that never sets it.

**Scope.** The statements act only for CSR address 0x340. `mscratch` is read nowhere else
in the core. `readdata` for all other addresses, the trap logic and the pipeline timing
of CSR instructions are unchanged.

**Verification.** See `status.md`, entry of the same date, for the numbers.
- riscv-tests: `rv32mi-csr` passes; removed from `sim/riscv_tests.list`.
- Directed test (not in the repo): reset value, all 32 bits, back-to-back write/read,
  `csrrw` swap idiom, set/clear in register and immediate form, no write for
  `csrrs`/`csrrc` with x0, value kept across a trap and `mret`. Passes on the fixed core,
  fails on the previous one.
- Program regressions (direct and through the JTAG loader) with unchanged cycle counts,
  unit benches unchanged, loader bitstream rebuilt and timing met, board regressions.

## D2 (2026-11-18): spec-compliant trap entry and mret, `trapped_reg` removed (fixes B10, B13)

**Why.** Privileged spec 1.13: on a trap into M-mode "xPIE is set to the value of xIE; xIE is
set to 0"; `mret` sets MIE from MPIE and MPIE to 1; MPP is WARL and can only hold M on an
M-only hart. MIE masks interrupts, never exceptions. miriv instead kept a `trapped_reg` in
`osext_mem.vhd` (set by any trap, cleared by `mret`) that disabled exceptions **and**
interrupts in a handler (`enable => not (cooldown or trapped_reg)`; B10: an `ecall` or `ebreak` inside a handler did nothing), and
`mstatus` had only MIE, which `mret` always set to 1 (B13). The owner asked for the
spec's design instead of a workaround on top of `trapped_reg`: a second enable input on `trap.vhd` for exceptions only had
passed the tests and was rejected.

**Change** (4 files):
- `osext_core_pkg.vhd`: constant `MS_MPIE = 7`.
- `csr.vhd`: MPIE is a real bit (`MSTATUS_MASK`); MPP (12:11) reads 11, writes are
  ignored; the trap unit's write-back now carries MPIE as well as MIE.
- `trap.vhd`: trap entry writes MPIE <= MIE, MIE <= 0; `mret` writes MIE <= MPIE,
  MPIE <= 1 (replaces the old "MIE <= not raise_trap / MIE <= mret").
- `osext_mem.vhd`: `trapped_reg` removed. The trap unit is enabled whenever the pipeline
  is not in its post-flush cooldown, except on an `mret` (so that an interrupt cannot land
  on the `mret` itself, where the pc mux would take the `mret` while the trap unit wrote
  `mepc`/`mcause`; such an interrupt becomes pending and is taken right after the `mret`).
  Interrupts are masked by `mstatus.MIE` alone, which trap entry clears.

Software consequence (as the spec intends): a handler that may cause an exception or
re-enable interrupts must first save `mepc` and `mstatus` (and anything else it needs) and
restore them before `mret`; the hardware does not stack them. The FreeRTOS port already
does this (it saves `mstatus` "for the MPIE bit" and builds task contexts with MPIE|MPP).

**Visible changes.** `csrr mstatus` returns MPP = 11 (0x1800) and MPIE. A trap taken with
MIE = 0 returns with MIE = 0 (before: always 1). The miriv unit-bench references for `csr`
(5 vectors: MPP and MPIE on reads) and `trap` (15 vectors: MPIE on trap entry, MIE <= MPIE
on `mret`) were updated; the `trap` values were computed from the spec rule and the inputs,
not copied from the new RTL.

**Verification.** `status.md`, entry of the same date.

## D3 (2026-11-30): reserved OP-IMM shift encodings raise illegal instruction (fixes B8)

**Why.** Unprivileged spec, RV32I "Integer Register-Immediate Instructions": on RV32,
SLLI/SRLI/SRAI encode a 5-bit shamt, and an encoding with imm[5] set is reserved (an
illegal instruction). Bits 31:25 must be 0000000 for SLLI/SRLI and 0100000 for SRAI. miriv
looked only at bit 30, so every other funct7 executed as a shift; `slli a0, a0, 32`
(0x02051513) shifted instead of trapping. riscv-tests `rv32mi-shamt` failed at test 3.

**Change.** `rtl/core/decode.vhd`, process `dec`, `OPC_OP_IMM`, the two shift branches of
the funct3 `case` (6 added lines, nothing else touched):

```vhdl
           when "001" =>
             aluop <= ALU_SLL; --SLLI
             imm <= (5 to 31 => '0')&instr_reg(rs2_range_t);
+            if funct7 /= "0000000" then
+              exc_illegal <= '1';
+            end if;
           when "101" =>
             if instr_reg(30)='0' then
               ...
             end if;
+            if funct7 /= "0000000" and funct7 /= "0100000" then
+              exc_illegal <= '1';
+            end if;
```

**Scope.** Only OP-IMM with funct3 001/101 and a funct7 that the spec reserves. Legal
shifts decode exactly as before (same `aluop`, `imm`, write-back), so compiled code and
cycle counts are unchanged. Known limitation, not part of this change: like every other
illegal encoding, a reserved shift still writes its `rd` (B11). B12 (funct7 of
register-register instructions) is the same class of bug and stays open.

**Verification.** `status.md`, entry of the same date.
- riscv-tests: `rv32mi-shamt` passes; removed from `sim/riscv_tests.list`.
- Directed test (scratch, not in the repo): 8 reserved encodings (slli funct7 0000001,
  0100000, 1000000; srli 0000001, 0000010, 1000000; srai 0100001, 0110000) each trap with
  mcause 2 and mepc = the instruction; 5 legal shifts (shamt 0, 1, 31) give the right
  result without a trap. Passes on D3, fails at the first reserved encoding on the previous core.
- Program regressions (direct and through the JTAG loader) with unchanged cycle counts,
  unit benches unchanged, loader bitstream rebuilt, board regressions.

## D4 (2026-11-30): instruction-address-misaligned exception, JALR clears target bit 0 (fixes B9, B16)

**Why.** Unprivileged spec, "Control Transfer Instructions": without the C extension, a taken
branch or an unconditional jump to a target that is not four-byte aligned raises an
instruction-address-misaligned exception (mcause 0), "reported on the branch or jump
instruction, not on the target instruction"; the jump retires nothing, so its `rd` is not
written. JALR sets bit 0 of its target to zero before that check. miriv had neither: a
misaligned target was fetched from the word below it (B9), and a JALR target kept bit 0, so
`pc`, link values and `auipc` results stayed odd from then on (B16, found while prototyping
B9). riscv-tests `rv32mi-ma_fetch` failed at test 2 (test 4 once B9 alone was fixed).

**Design.** The exception is raised in MEM, where the jump/branch is resolved: `osext_mem`
sees the final target (`pc_new_reg`), the branch type and the zero flag, just as it sees the
load/store-misaligned flags. It feeds `exc_vec(0)` into the trap unit, which reports it like
the other exceptions (`mepc` = the jump = `pc_old_reg`, trap to the `mtvec` base, MIE/MPIE as
in D2). Fetch was considered (owner's first idea) and rejected: it would report the target,
and a branch outcome and a JALR target are not known there. Exec was rejected as more wiring
for the same timing. `mtval` stays read-only zero (allowed; the test accepts it).

**Change** (6 files):
- `osext_core_pkg.vhd`: constant `EXC_CODE_INSTR_MISALIGNED = 0` (bit 0 of `exc_vec`, unused before).
- `trap.vhd`: cause 0 handled like the other exceptions (alias, `raise_` signal gated by
  `enable`, term of `raise_trap`, a branch in the priority chain after illegal instruction
  that writes mcause 0 and mepc).
- `osext_mem.vhd`:
  ```vhdl
  exc_instr_misaligned <= os_out.pc_new_reg(1) when os_out.branch_reg = BR_BR else
    os_out.pc_new_reg(1) and os_out.zero_reg when os_out.branch_reg = BR_CND else
    os_out.pc_new_reg(1) and not os_out.zero_reg when os_out.branch_reg = BR_CNDI else
    '0';
  os_in.kill_wb <= raise_trap and exc_instr_misaligned;
  ```
  and `exc_vec(EXC_CODE_INSTR_MISALIGNED) => exc_instr_misaligned`.
- `osext_op_pkg.vhd`: new field `kill_wb` in `osext_mem_in_type`.
- `mem.vhd`: `wbop_out <= wbop_reg` becomes three field assignments, with
  `wbop_out.write <= wbop_reg.write and not os_in.kill_wb` (the jump's link write is cancelled).
- `exec.vhd`, JALR target: `... + signed(readdata1_act)) and not X"00000001")`.

**Scope.** The new exception needs a taken jump/branch with target bit 1 set, which compiled
code never produces; the JALR change only acts on an odd target. `kill_wb` is limited to
cause 0: for every other trap the instruction in MEM still writes back, which is the mechanism
behind B11 (and probably B14); widening it is a separate decision (done in D5). Cycle counts of all
programs are unchanged.

**Verification.** `status.md`, entry of the same date.
- riscv-tests: `rv32mi-ma_fetch` passes; removed from `sim/riscv_tests.list`. Every built
  test now passes except the two the spec allows to fail (`ma_data`, `pmpaddr`).
- Directed test (scratch, not in the repo): jal, jalr (+2, +3, misaligned base), jal with
  rd = x0 and taken beq/bne/bge/blt/bgeu/bltu to a target with bit 1 set trap with mcause 0,
  mepc = the jump, `rd` unchanged and nothing behind the jump executed; not-taken branches to
  such a target do not trap; `jalr` with offset 1 does not trap and leaves link and `auipc`
  results even; aligned jumps still link. Passes on D4, fails at its first case on the previous core.
- Program regressions (direct and through the JTAG loader), unit benches, loader bitstream,
  board regressions.

## D5 (2026-12-11): every trap cancels the instruction in MEM; flushed instructions leave no trace (fixes B11, B14, B17, B18)

**Why.** A trap is taken on the instruction in MEM and `mepc` points at it, so that
instruction must have no architectural effect: it either runs again after `mret`
(interrupt) or never completes (exception). miriv let it write back (B11: an illegal
instruction writes `rd`; B14: an interrupted instruction completes and then runs again
after `mret`, so increments, stores and UART reads happen twice). D4 had cancelled the
write-back for cause 0 only. While planning the general fix two related flush bugs
turned up, and the interrupt sweep below only comes out clean with all four fixed:
a flushed instruction's trap operation still reached MEM (B17: a wrong-path `mret`
jumped to address 0), and a flushed instruction's CSR write still landed (B18). The
owner chose one deviation for all four, since they share the cause (traps and flushes
passing through the pipeline).

**Design.**
- Write-back, memory access and the load stall of the instruction in MEM are cancelled
  whenever the trap unit raises a trap. D4's `kill_wb` becomes `cancel` and is driven by
  `raise_trap` alone. A trap on a load is taken in its first MEM cycle, before the read is
  issued, so a UART read does not pop the RX FIFO; a trapped store does not write.
- CSR writes commit at the end of EX, before the instruction reaches MEM, so a CSR
  instruction cannot be cancelled there. Instead no trap is taken while a CSR-writing
  instruction is in MEM (new flag `trap_op_type.csrw`, gating `enable` like `mret` does
  since D2); an interrupt arriving then becomes pending in `mip` and is taken on the next
  instruction. A CSR instruction raising illegal-instruction does not set `csrw` (its
  `csrop` is `CSR_NOP`) and still traps.
- On a flush, the CSR unit drops the trap operation it holds for the flushed instruction
  (`mret`, `csrw`, `exc_vec`; `int_vec` is kept so that interrupt timing is unchanged,
  that is B15) and the flushed instruction's CSR write is suppressed. When `flush_exec`
  comes from a load-use stall the instruction in EX is the load, so no real write is lost.

**Change** (6 core files, plus the `csr` unit bench):
- `osext_op_pkg.vhd`: `trap_op_type` gets `csrw : std_logic` (`'0'` in `TRAP_NOP`);
  `osext_mem_in_type.kill_wb` renamed to `cancel`.
- `osext_decode.vhd`: `trapop.csrw <= csrwrite when csrop /= CSR_NOP else '0';`
- `osext_exec.vhd`: `flush => flush` to the `csr` instance and
  `csrwrite => osext_op_reg.csrwrite and not flush`.
- `csr.vhd`: new input `flush`; `trapop_out.csrw <= trapop_reg.csrw`; at the end of the
  clocked process:
  ```vhdl
  if flush = '1' then
    trapop_reg.mret <= '0';
    trapop_reg.csrw <= '0';
    trapop_reg.exc_vec <= (others => '0');
  end if;
  ```
- `osext_mem.vhd`: `enable => not (cooldown or osext_memop_reg.trapop.mret or
  osext_memop_reg.trapop.csrw)`, `trapop.csrw` passed on, `os_in.cancel <= raise_trap;`
- `mem.vhd`: `memu` drives a new signal `memu_out`; `mem_out` copies it with
  `rd` and `wr` gated by `not os_in.cancel`; `mem_busy <= busy and not os_in.cancel`;
  `wbop_out.write <= wbop_reg.write and not os_in.cancel` (from D4).
- `sim/unit/csr/tb.vhd`: `flush => '0'`; the expected `trapop_out.csrw` is `'0'` (not
  in the reference file).

**Scope.** Compiled code is affected only when a trap is taken: cycle counts of all
programs (including FreeRTOS, which takes timer interrupts) are unchanged. An interrupt
that lands on a CSR-writing instruction is taken one instruction later than before.
Not changed: interrupt pulses lost during stalls and flushes (B15).

**Verification.**
- riscv-tests 63 passed, 2 expected failures (direct, `JTAG=1`, board); unit benches 13
  passed, 4 XFAIL; program regressions 10/10 with unchanged cycle counts (direct, `JTAG=1`,
  board).
- Interrupt sweep (`sim/irq_sweep.sh`, SKILLS.md S3c; 8 instruction classes, one external interrupt pulse at
  every cycle of each class's body, about 2600 runs): 0 wrong signatures, 0 hangs. The
  previous core (every 8th cycle) gives wrong signatures in ALU 9, load 7, store+UART 11, CSR 11, mul/div 11, jal/jalr 14 and
  branch 1, and hangs in the ecall class (B17). ok/not taken for classes 1 to 8: 79/6, 106/59, 304/6, 159/6, 127/1173, 239/106,
  273/52, 224/76; the pulses not taken are mostly B15.
- B18 experiment (`jalr x0` followed by `csrw mscratch`): mscratch unchanged.
- Loader bitstream: timing met at 75 MHz (WNS +0.801 ns, WHS +0.037 ns), 2572 LUT, 1299 FF, 32 known latches.
- The `JTAG=1` runs were made on the candidate, which differs from the commit only by a rename (`kill_wb` to `cancel`) and a
  comment.

## D6 (2026-12-13): ALU result `case` without `others`, no latch (fixes B1)

**Why.** In `alu.vhd` the result process ended its `case op is` with `when others => null`.
Every value of `alu_op_type` has a branch, so in VHDL that branch is unreachable, but
synthesis encodes the 11 values in 4 bits and maps the 5 unused codes to `others`, where `R`
is not assigned. To hold `R` there, Vivado built all 32 bits of `R` as transparent-high
latches (`LDCE`, `alu_inst/R_reg[*]`, `[Synth 8-327]`). Their common gate was decoded from
`execute_inst/op_reg.aluop` and placed on a global clock buffer; D was the ALU result, Q fed
MEM's `aluresult_reg` and `zero_reg`. Since `op_reg.aluop` always holds a valid code, the
latches were transparent and the logic was correct. But a latch gate is not a clock, so
`check_timing` reported the 32 gates as having no clock and the 32 D pins as unconstrained:
**the ALU path from EX into MEM was never timing-checked**, and the WNS of every earlier
build only covered the other paths. (The board passing did not prove the path; silicon is
faster than the slow-corner model at room temperature.)

**Change** (`alu.vhd`, 2 lines removed, a comment added):
```diff
   process(all) is
   begin
+    -- no 'others' on purpose: every alu_op_type value has a branch, and a new
+    -- value without one must fail to compile here instead of inferring a latch
     case op is
@@
       when ALU_XOR =>
         R <= A xor B;
-      when others =>
-        null;
     end case;
```
Without `others` the `case` is full by enumeration and nothing needs to be held. The owner
asked what happens if `alu_op_type` is later extended and the ALU is not: checked in
scratch, GHDL then fails analysis (`no choice for ...`) and Vivado fails synthesis
(`[Synth 8-426] missing choice(s)`). An `others` branch with `'-'` and an
`assert ... severity failure` was considered and rejected: it compiles without a warning,
Vivado drops the assertion silently, and only a simulation that runs the new op would stop.
Any `others` turns the missing-choice check off, so the two cannot be combined.

Outside the core, `fpga/basys3/build.tcl` no longer allow-lists the ALU latches: any latch
fails the build.

**Scope.** No register is added or removed and simulation never took the `others` branch,
so outputs and cycle counts of every program are unchanged. Only the netlist changes: the 32
latches and their clock buffer disappear and the ALU path becomes a timed path.

**Verification.**
- Loader bitstream: 0 latches; WNS +0.581 ns, WHS +0.065 ns (the worst path is still the
  multiplier; WNS has moved between +0.284 and +0.801 ns with placement in earlier builds);
  the ALU path to `aluresult_reg` now meets timing with +2.744 ns (10.42 ns, 16 logic levels), to
  `zero_reg` with +3.742 ns; `check_timing`: no_clock 0, unconstrained internal endpoints 0
  (before: 32 and 32); 2567 LUT, 1267 FF (before 1299 including the 32 latches), 3 BUFG (before 4).
- Two variants were built in scratch: no `others`, and `others => R <= (others => '-')`.
  Both gave the same netlist.
- riscv-tests, unit benches and program regressions in GHDL (direct and through the JTAG
  loader) and on the board: 63 + 2 allowed, 13 + 4 XFAIL, 10/10 with identical cycle counts; no interrupt sweep (the
  ALU cannot trap or stall, SKILLS.md S3c).

## D7 (2026-12-13): MEM takes bubbles while mul/div is busy (fixes B19)

**Why.** While the mul/div unit is busy, `ctrl` stalls fetch, decode and EX, but not MEM:
`stall_mem` is only the memory-busy stall and `flush_mem` only `do_branch`. So MEM captured a
copy of the busy instruction in every busy cycle, and each copy passed an intermediate result on
to WB, which wrote it to `rd`. Only the last copy carried the real result, and it overwrote the
earlier writes, so programs never noticed. A trap taken on the last copy breaks this: D5
cancels that copy's write-back, the garbage from an earlier copy stays in `rd`, and when `rd`
is also a source (`mul s5, s5, s6`) the instruction re-runs after `mret` on a corrupted
operand. Today interrupts travel with the instruction and arrive on the first copy, before
any garbage write, so the bug is latent. It showed up while prototyping the B15 fix, which
takes interrupts on whatever is in MEM: the interrupt sweep's mul/div class gave 7 wrong
signatures.

**Change** (`ctrl.vhd`, `pipeline.vhd`):
```vhdl
-- ctrl.vhd
do_mem_alu_busy_stall <= (not stall) and do_alu_busy_stall;
flush_mem   <= do_branch or do_mem_alu_busy_stall;   -- was: do_branch
flush_osext_mem <= do_branch;                        -- new output
```
`pipeline.vhd` gets the signal `flush_osext_mem` from `ctrl_inst` to the `flush` of
`osext_memory_inst`; `memory_inst` stays on `flush_mem`. The split keeps the bubbles from
restarting the trap `cooldown` in `osext_mem`, which is keyed on its `flush`: with one shared
signal no interrupt was taken in a mul/div loop at all (0 of 260 in a prototype).
`do_mem_alu_busy_stall` is named after the existing `do_alu_busy_stall`/`do_read_stall`; it is
active for as long as the busy stall lasts.

**Scope.** `mem.vhd` keeps capturing `pc_old_reg` on a flush (only `memop` and `wbop` become
NOP), so a trap taken on such a bubble writes mepc = the busy instruction, which is then
flushed from EX and re-runs after `mret`. Outputs and cycle counts of all programs are
unchanged: the bubbles replace copies whose write-backs were overwritten anyway. Interrupts
are still lost as before (B15, D8).

**Verification.**
- Unit benches 13 + 4 XFAIL; riscv-tests 63 + 2 allowed (direct, `JTAG=1`, board); program
  regressions 10/10 with identical cycle counts (direct, `JTAG=1`, board).
- Interrupt sweep (`sim/irq_sweep.sh`): passes every class at every cycle, with ok/not-taken counts
  identical to D5 (interrupt behaviour unchanged); prototype B15 fix
  (interrupts from `mip`) with D7: mul/div class 0 wrong, 260 of 260 taken (without D7: 7 wrong).
- Loader bitstream: WNS +0.626 ns, WHS +0.039 ns, 0 latches, 0 critical warnings; 2580 LUT (+13), 1267 FF;
  critical path still the multiplier.

## D8 (2026-12-13): privileged-spec interrupt model, `mip` read-only (fixes B15, B20)

**Why.** miriv delivered interrupts as events: `clint.vhd` turned a rising edge of `ext_irq` or
`tim_irq` into a one-cycle `int_vec` pulse that travelled with the instruction in decode, EX and
MEM, and only became pending in `mip` once the trap unit in MEM saw it. The pulse was lost when
decode was stalled, when decode was flushed, or when MEM was flushed while the pulse was in EX
(B15). A lost timer pulse stopped the tick for good, because the timer line stays high until
`mtimecmp` is rewritten and the clint never saw another edge. On the board, with a tick every 40
mtime ticks during a mul/div loop, the old core took 0 ticks and D8 takes 82. The owner chose the
model of the privileged spec (Volume II, version 20250508) over repairing the pulse path. The
spec text each part rests on is quoted below. Two repairs had been tried in scratch: closing the holes in the pulse path took
interrupts twice (load 6, mul/div 10 runs of the sweep); latching the pulse into `mip` lost and duplicated nothing, but
exposed B19. The pulse was lost at `osext_decode.vhd:69-71` (stall), `:73-74` (flush) and `osext_mem.vhd:65-66` (flush of MEM),
line numbers before D8.

**Core** (`pipeline.vhd`, `osext/osext_exec.vhd`, `osext/csr.vhd`; `osext/clint.vhd` removed from
the repo and from `rtl/core.f`):
- `ext_irq` and `tim_irq` go straight to `csr` through `osext_exec`. `osext_decode` gets
  `int_vec => (others => '0')`.
- `mip.regnext <= (INT_CODE_M_EXTERNAL => ext_irq, INT_CODE_M_TIMER => tim_irq, others => '0')`;
  `trapop_out.mip <= mip.reg`. CSR writes to `mip` and the trap unit's `wbtrapop.mip` no longer
  change it; a `mip` read returns `mip.reg`.
- `trap.vhd` is unchanged except for two comments. With `int_vec` always zero it raises an
  interrupt when `mstatus.MIE`, `mie[i]` and `mip[i]` are set; its writes to `wbtrapop.mip` are
  now dead logic, left in place to keep the diff confined.

| Part of D8 | Privileged spec (Volume II 20250508) |
|---|---|
| `mip.MEIP` read-only, follows the external interrupt controller | 3.1.9: "MEIP is read-only in mip, and is set and cleared by a platform-specific interrupt controller." |
| `mip.MTIP` read-only, follows the timer line | 3.1.9: "MTIP is read-only in the mip register, and is cleared by writing to the memory-mapped machine-mode timer compare register." |
| `mip.MSIP` read-only zero (`mie.MSIE` stays writable, unchanged) | 3.1.9: "If a system has only one hart [...] then mip.MSIP and mie.MSIE may both be read-only zeros." Writable MSIE is also allowed: "A bit in mie must be writable if the corresponding interrupt can ever become pending. Bits of mie that are not writable must be read-only zero." |
| Writes to `mip` are ignored and do not trap | 2.1: "A read/write register might also contain some bits that are read-only, in which case writes to the read-only bits are ignored." `mip` (0x344) is a read/write CSR. |
| Taking the trap does not clear `mip`; the handler clears the source | 3.1.9: "If interrupt i can become pending but bit i in mip is read-only, the implementation must provide some other mechanism for clearing the pending interrupt." |
| Timer pending while `mtime >= mtimecmp` (B20, `counter.vhd`) | 3.2.1: "A machine timer interrupt becomes pending whenever mtime contains a value greater than or equal to mtimecmp [...]. The interrupt remains posted until mtimecmp becomes greater than mtime." |
| MTIP follows the compare one cycle later | 3.2.1: "If the result of the comparison between mtime and mtimecmp changes, it is guaranteed to be reflected in MTIP eventually, but not necessarily immediately." |
| No pending interrupt is lost (B15) | 3.1.9: "These conditions for an interrupt trap to occur must be evaluated in a bounded amount of time from when an interrupt becomes, or ceases to be, pending in mip". The trap unit now sees the level every cycle; the delay is bounded by the 3-cycle cooldown after a flush or by a stall. |
| Re-evaluated right after `mret` or a write to `mie`/`mstatus` | 3.1.9: "and must also be evaluated immediately following the execution of an xRET instruction or an explicit write to a CSR on which these interrupt trap conditions expressly depend". Unchanged since D5: the next instruction is checked, with the new `mie`/`mstatus`. |
| mepc = the instruction cancelled in MEM (for a mul/div bubble: the busy instruction, D7) | 3.1.14: "mepc is written with the virtual address of the instruction that was interrupted". |

**SoC** (`rtl/soc`):
- `counter.vhd`: `irq <= '1' when val >= cmp` (was `>`, B20).
- New `irqctl.vhd`, the external interrupt controller, in the free data region `01` (byte address
  0xFFFF4000; `devices.vhd` maps it). A rising edge of the external line sets `pending`; any write
  clears it (an edge in the same cycle wins); a read returns `pending` in bit 0. `pending` drives
  the core's `ext_irq`. `tb_cpu.vhd` (`EXT_IRQ_AT`) and `top_basys3.vhd` (`btnU`, synchronized) feed
  the line into it.

**Software.** Handlers clear their source: `sim/irq_sweep/sweep.S` writes 0xFFFF4000 before `mret`;
`inttest.c`, `vecinttest.c`, `intsim.c` and `asm/mtvec.S` no longer raise interrupts by writing
`mip`, but through `mtimecmp`, and their timer handlers move `mtimecmp` out of reach. The FreeRTOS
port already rewrites `mtimecmp` in its tick handler and never writes `mip`: unchanged.

**Scope.** Here striv stops matching miriv's cycle counts. In the GHDL regression every output is
unchanged and only FreeRTOS moves by one cycle. On the board two goldens change:
- `inttest.hw.txt`: no software interrupt from a `mip` write (`new mip: 0`), one timer interrupt
  through `mtimecmp`.
- FreeRTOS `main.hw.txt`: tasks are now preempted in the middle of a line, and the demo's stack
  overflow hook fires 18 times (B6, until now only seen in GHDL). The old golden was recorded with a
  timer that had already stopped (B15), so the demo ran without preemption. Three board runs gave
  identical output.

Open from the spec review: the interrupt priority in `trap.vhd` is software, external, timer; the spec
asks for MEI, MSI, MTI (B21, fixed in D10). With MSIP read-only zero the effective order is MEI before
MTI, as required.

**Verification.**
- New regression entry `asm/mip_ro` (`EXT_IRQ_AT=300`): every CSR write form (`csrw`, `csrs`,
  `csrc`, `csrwi`, `csrsi`, `csrci`, all ones and all zeros) on `mip`, first with nothing pending
  (reads 0), then with MEIP and MTIP pending (reads 0x880). No write traps, `mie` stays writable for
  MEIE and MTIE, and `mip` reads 0 once the controller and `mtimecmp` are cleared. It fails at its
  first check on the core before D8 (`mip` was writable) and when the external pulse is left out.
  The `csr` unit bench now expects `mip` to read 0 after its writes.
- Unit benches 13 + 4 XFAIL; riscv-tests 63 + 2 allowed (direct, `JTAG=1`, board); program
  regressions 11/11 (direct, `JTAG=1`): outputs unchanged, FreeRTOS 104555 -> 104556 cycles to the
  last UART byte, `mip_ro` 887 cycles. Board regression 10/10 with the two new goldens.
- Interrupt sweep, every cycle: all classes pass, 0 wrong, 0 hang; ok/not taken 80/5, 165/0, 305/5,
  160/5, 1300/0, 336/9, 316/9, 291/9 for classes 1 to 8 (D5/D7: mul/div 127/1173). Every pulse that
  is not taken lies after the body, where the program has switched interrupts off.
- Timer impact test (tick every 40 mtime ticks): in a mul/div loop the old core takes 0 ticks
  (GHDL and board) and D8 takes 2349 (GHDL) and 82 (board); in an ALU loop both take 198 (GHDL).
- The `JTAG=1` runs and the full sweep were made on the scratch copy, which differs from the commit only by two comments in
  `trap.vhd`.
- Loader bitstream: WNS +0.588 ns, WHS +0.058 ns, 0 latches, 0 critical warnings, 8 BRAM; 2534 LUT
  (-46), 1252 FF (-15).

## D9 (2026-12-27): reserved OP encodings raise illegal instruction (fixes B12)

**Why.** Of the 1024 funct7/funct3 combinations of the register-register opcode `OP` (0x33), RV32IM defines 18:
funct7 0000000 (RV32I) and 0000001 (M) with every funct3, and 0100000 with funct3 000 (SUB) and 101 (SRA). miriv
executed the other 1006 as one of the RV32I operations, so code built for an extension striv lacks (Zba, Zbb)
computed wrong results silently. The unprivileged spec leaves the behaviour of reserved encodings open; an
illegal-instruction exception is the choice already made for the shifts in D3.

**Change.** `rtl/core/decode.vhd`, process `dec`, `OPC_OP`, after the funct3 `case` and inside
`if funct7 /= "0000001"` (4 added lines, nothing else touched):

```vhdl
           end case;
+          -- funct7 0100000 exists only for SUB and SRA, every other value is reserved
+          if funct7 /= "0000000" and not (funct7 = "0100000" and (funct3 = "000" or funct3 = "101")) then
+            exc_illegal <= '1';
+          end if;
         end if;
```

**Scope.** Only OP with a reserved funct7/funct3 combination. Defined encodings decode exactly as before, and the M
operations (decoded in `osext_decode.vhd`) do not reach the new check. A reserved encoding still gets an `aluop`, but
the trap cancels the instruction in MEM (D5), so `rd` is not written.

**Verification.**
- New regression entry `asm/illegal_op` (GHDL and board), all 1024 encodings: a reserved one traps once with mcause 2
  and mepc = the instruction and leaves `rd` alone; a defined one writes `rd` and does not trap; 1006 traps in total;
  a reserved word behind a taken branch or jump does not trap. On the core before D9 it fails at the first reserved
  encoding (funct7 0000010, funct3 000).
- GHDL: unit benches 14 + 4 XFAIL; riscv-tests 63 + 2 allowed; program regression 12/12, the 11 older programs with
  unchanged cycle counts; `asm/illegal_op` and FreeRTOS also with `JTAG=1`; interrupt sweep `STRIDE=5` 0 wrong, 0 hang,
  same counts as before.
- Board: `hw_regress.sh` 11/11, no golden changed; riscv-tests 63 + 2 allowed.
- Loader bitstream: WNS +0.465 ns, WHS +0.059 ns, 0 latches, 0 critical warnings, 8 BRAM; 2534 LUT, 1252 FF. The
  critical path is still inside the multiplier.

## D10 (2026-12-27): interrupt priority external, software, timer (fixes B21)

**Why.** The privileged spec (3.1.9) handles simultaneous M-mode interrupts in the order MEI, MSI, MTI. miriv chose
software before external.

**Change.** `rtl/core/osext/trap.vhd`, process `async`: the `raise_int_m_external` branch now comes before the
`raise_int_m_software` branch. The branches themselves are unchanged; the comment about clearing the pending bit moved
to the branch that is now first, and one comment line names the order.

**Scope.** Only the case where an external and a software interrupt are raised together without an exception. striv
cannot reach it today: `mip.MSIP` is read-only zero (D8) and `int_vec` is tied to zero in `pipeline.vhd`. The change
matters once a software interrupt source exists (a CLINT `msip` register), and only then can it be tested end to end.

**Verification.**
- `trap` unit bench: one miriv vector expected the wrong order and was corrected; five vectors were added for
  interrupts pending in `mip` with vectored `mtvec`. On the old `trap.vhd` exactly the three vectors with external and
  software together fail; now all 27 pass.
- Old and new `trap` side by side (scratch bench) over all 524288 combinations of `mstatus.MIE`, the implemented `mie`,
  `mip`, `int_vec` and `exc_vec` bits, both `mtvec` modes, `mret` and `enable`: identical except in the 288 cases with
  external and software together, where the new one reports external.
- GHDL: unit benches 14 + 4 XFAIL; riscv-tests 63 + 2 allowed; program regression 12/12 and FreeRTOS with `JTAG=1`,
  cycle counts unchanged.
- Interrupt sweep, every cycle: all classes pass, 0 wrong, 0 hang, the same counts as D8.
- Board: `hw_regress.sh` 11/11, no golden changed; riscv-tests 63 + 2 allowed.
- Loader bitstream: WNS +0.549 ns (post-synthesis 0.814 ns, as before), WHS +0.037 ns, 0 latches, 0 critical warnings,
  8 BRAM; 2538 LUT, 1252 FF. The critical path is still inside the multiplier.

## D11 (2026-12-28): absent CSRs and writes to read-only CSRs are illegal (fixes B22)

**Why.** miriv never checked CSR addresses: reading a CSR it does not have gave 0, and writes to such a CSR or to a
read-only one were ignored. The privileged spec (CSR address mapping conventions) requires an illegal-instruction
exception for a write to a read-only CSR. It leaves accesses to a nonexistent CSR reserved; trapping there too is the
choice already made for reserved encodings in D3 and D9, and it lets software probe for a CSR by catching the trap.

**Change.** `rtl/core/osext/osext_decode.vhd`: a function `csr_exists`, and a check in the `OPC_CSR` branch after `csrop`
is chosen (below). The CSR address constants moved unchanged from `csr.vhd` to `osext_core_pkg.vhd`, so that both files
use one list; the missing ones (`cycle`, `instret`, their high halves, `tselect`, `tdata1`, `tdata2`, first and last
`mhpm*`) were added, and the MRET decoding uses `MEPC_ADR` instead of a literal. All 42 were compared with the privileged spec (20240411), `riscv-opcodes` and `encoding.h`.

```vhdl
+        -- a CSR that does not exist, or a write to a read-only one (address bits 11:10 = 11)
+        if os_out.funct3 /= "000" and (not csr_exists(os_out.instr_reg(csr_range_t))
+          or (csrwrite = '1' and os_out.instr_reg(31 downto 30) = "11")) then
+          -- no CSR operation: a CSR write in MEM would hold off its own trap
+          csrop <= CSR_NOP;
+          exc_illegal_instr <= '1';
+        end if;
```

`csrop <= CSR_NOP` matters: since D5 no trap is taken while a CSR write is in MEM, so without it an illegal write would
block its own trap.

**The 114 CSRs that exist:**

| CSRs | Addresses | Remark |
|---|---|---|
| mvendorid, marchid, mimpid, mhartid, mconfigptr | F11-F15 | read-only |
| mstatus, misa, mie, mtvec, mstatush | 300, 301, 304, 305, 310 | |
| mscratch, mepc, mcause, mtval, mip | 340-344 | |
| mcycle, minstret, high halves | B00, B02, B80, B82 | count since D12 |
| mhpmcounter3-31, high halves, mhpmevent3-31 | B03-B1F, B83-B9F, 323-33F | read 0 |
| mcountinhibit | 320 | reads 0: nothing inhibited |
| cycle, instret, high halves | C00, C02, C80, C82 | read-only copies of the counters (D12); `rv32mi-zicntr` reads them |
| tselect, tdata1, tdata2 | 7A0-7A2 | read 0 (type 0: no trigger); `rv32mi-breakpoint` writes `tselect` without catching a trap |

**Visible changes.** Everything else traps, also CSRs that `csr.vhd` names without implementing them: medeleg, mideleg,
mcounteren, menvcfg, mseccfg, mtinst, mtval2, the PMP registers. `time` (C01) traps as well. Start-up code that writes
medeleg or PMP registers has to set `mtvec` first. `unimp` (`csrrw x0, cycle, x0`) now traps, as it is meant to.
`rv32mi-pmpaddr` stays an expected failure: its own handler now reports the trap.

**Verification.**
- New unit bench `osext_decode`: all 4096 addresses with all six CSR instructions, rs1 and rd zero and nonzero, plus
  ECALL, EBREAK, MRET, WFI (98308 cases) against its own CSR list. On the old decoder exactly the 95712 accesses that
  must trap fail; now 0.
- New regression entry `asm/illegal_csr`: every existing CSR read and written, 46 absent ones, `unimp`, and illegal
  accesses behind a taken branch and jump; one trap, mcause 2, mepc, rd unchanged. Fails on the old core.
- GHDL: unit benches 15 + 4 XFAIL; riscv-tests 63 + 2 allowed; program regression 13/13, the 12 older programs with
  unchanged cycle counts; FreeRTOS and `asm/illegal_csr` also with `JTAG=1`.
- Interrupt sweep, every cycle: all classes pass, 0 wrong, 0 hang, the same counts as D8 (earlier passes were disturbed
  by GHDL crashes, `status.md`).
- Loader bitstream: WNS +0.788 ns (post-synthesis 0.814 ns, as before), WHS +0.035 ns, 0 latches, 0 critical warnings,
  8 BRAM; 2564 LUT, 1252 FF. Critical path inside the multiplier; the new check has more than 4.9 ns of slack.
- Board: `hw_regress.sh` 12/12, no older golden changed; riscv-tests 63 + 2 allowed.

## D12 (2026-12-28): mcycle and minstret count (implements B23)

**Why.** miriv accepts the addresses of `mcycle`, `minstret` and their high halves but does nothing with them: they read 0
and ignore writes. The privileged spec (Hardware Performance Monitor) wants two 64-bit counters: clock cycles and retired
instructions.

**Rules from the spec.** An instruction that raises a synchronous exception, ECALL and EBREAK included, does not
retire. A CSR write takes effect after the writing instruction has completed, so an instruction that writes `minstret` or
`minstreth` does not count itself, and the next instruction reads the value written (`rv32mi-instret_overflow`).

**Change.** Six files, no change to the stall, flush or trap logic:
- `osext_op_pkg.vhd`: a bit `instret` in `osext_mem_op_type`: this instruction counts when it retires. Until now a bubble
  could not be told from a real `nop`.
- `osext_decode.vhd`: sets the bit for every instruction that enters the stage; reset and flush clear it, and so does a
  write to `minstret` or `minstreth`.
- `osext_exec.vhd`: clears it on the way to MEM while mul/div is busy. MEM takes bubbles then (D7), but
  `osext_mem` is not flushed for them, so it would count the busy instruction once per cycle.
- `osext_mem.vhd`: two outputs, `instret_mem` (the instruction in MEM counts) and `instret_retire` (it leaves MEM in this
  cycle without a trap).
- `csr.vhd`: a process `counters`. `mcycle` advances every clock cycle, outside the stall gate of the other CSRs. A write to
  a counter therefore waits for the stall to end, or `csrrs` would set its bits early and read them back.
- `pipeline.vhd`: the two wires.

A CSR instruction reads in EX, one behind the instruction in MEM, so the value read is `minstret` plus `instret_mem`. If the
instruction in MEM traps, the reader is flushed.

**Scope.** `mcountinhibit` still reads 0 (nothing is inhibited), `mhpmcounter3-31` and `mhpmevent3-31` still read 0, `time`
(C01) still traps. The spec leaves the reset value open: after reset `minstret` counts one `nop` that fetch inserts.

**Verification.**
- New regression entry `asm/counters`: 25 sequences with instruction counts worked out by hand (stalls, load-use, mul/div,
  jumps, branches, exceptions), then writes, carries, the read-only copies and `mcycle` during stalls. Fails on the
  old core. Eight deliberate mistakes in scratch copies of the new core (reader misses the instruction in MEM; a trapping,
  stalled, busy, flushed or writing instruction counts wrongly; write during a stall; `mcycle` stops in a stall) all
  fail, each at the step meant for it.
- `osext_decode` unit bench: the new bit in all 98308 cases, and after a flush.
- Interrupt sweep: the signature now contains `minstret` minus the handler's six instructions per interrupt, so every
  run also checks that an interrupted instruction counts exactly once. Every cycle, 0 wrong, same counts as D8.
  12 of the 2995 runs (classes 2, 3, 5) died without output, all within 20 minutes while other simulations ran; repeated
  five times each, all 60 gave the right result (most likely the random GHDL crash of the D11 entry in `status.md`).
- GHDL: unit benches 15 + 4 XFAIL; riscv-tests 63 + 2 allowed; program regression 14/14, the 13 older programs with
  unchanged cycle counts; FreeRTOS and `asm/counters` also with `JTAG=1`.
- Board: `hw_regress.sh` 13/13, no older golden changed; riscv-tests 63 + 2 allowed.
- Loader bitstream: WNS +0.219 ns, WHS +0.027 ns, 0 latches, 0 critical warnings, 8 BRAM; 2845 LUT, 1383 FF.

**Timing margin.** The post-synthesis WNS fell from 0.814 ns to 0.588 ns, which is not placement noise. The worst path is
still inside the multiplier, with the same 17 logic levels and unchanged source; synthesis maps it slightly differently.
The new paths have 1.9 ns (into the counters) and 6.3 ns (out of them).
