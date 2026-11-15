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
