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
