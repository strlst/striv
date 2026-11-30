# Deviations of rtl/core from the miriv reference

Every change to the code in `rtl/core` gets an entry here (newest last): what, why, the
exact diff, and how it was verified. Formatting-only changes are not listed
(`code-style.md`). Each deviation is planned first, reviewed by the owner, and committed
on its own.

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
interrupts in a handler (B10: an `ecall` or `ebreak` inside a handler did nothing), and
`mstatus` had only MIE, which `mret` always set to 1 (B13). The owner asked for the
spec's design instead of a workaround on top of `trapped_reg`.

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
behind B11 (and probably B14); widening it is a separate decision. Cycle counts of all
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
