# Status log (newest first)

## 2026-11-10: goal 1 bring-up (session 1)
- Fresh repo; the old riscv-bt history is kept at `.git-riscv-bt/`. `.gitignore`
  reference entries are anchored (`/miriv`), because the FreeRTOS port directory is also called `miriv`.
- rtl/core imported verbatim. GHDL 6.0.0 analyzes and elaborates it (only `-Whide` warnings).
- rtl/soc written (see porting.md). Hand-assembled UART smoke test ("Hi") passes in GHDL with
  both the sim UART and the synthesizable UART (`REAL_UART=1`).
- Unit benches: 11 pass, 4 XFAIL with stale references (unit-tests.md).
- Vivado 2023.2 empty-memory build: timing met at 75 MHz (WNS +0.633 ns), 2365 LUT /
  1144 FF / 8 BRAM tiles. ALU latch logged as miriv-bugs B1. JTAG programming works.
- Toolchain: xPack riscv-none-elf-gcc 15.2.0-1 (see toolchain.md).
