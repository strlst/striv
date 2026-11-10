# Suspected bugs in the original miriv code

Policy: get the reference running as it is first. Record suspected bugs here
with evidence and report them to the owner. Fix one only when it blocks bring-up;
any fix goes into `core-deviations.md` and gets its own commit.

| ID | Where | Symptom | Evidence | Impact | Status |
|----|-------|---------|----------|--------|--------|
| B1 | `rtl/core/alu.vhd` (`when others => null`) | Vivado infers 32 latches on `R` (`[Synth 8-327]`) | All 11 enum values are covered; `others` only covers the 5 unused encodings of the 4-bit state, where `R` keeps its value | Functionally harmless for valid ops; a latch in a combinational path is a timing/glitch hazard. 75 MHz still met (WNS +0.63 ns) | open; allow-listed in `fpga/basys3/build.tcl` |
| B2 | `miriv/bootloader/counter.vhd` (now `rtl/soc/counter.vhd`) | mtime ticks every `CYCLE_PER_TICK+1` cycles, not every `CYCLE_PER_TICK` | `if cnt = CYCLE_PER_TICK then cnt <= 0` counts 0..N, i.e. N+1 states | At 75 MHz, mtime runs at 75/76 MHz, about 1.3 % slow. **Measured on the board: 0.98691 MHz** (predicted 0.98684). In sim (N=2) a tick is 3 cycles | open, kept for cycle parity |
| B3 | `miriv/bootloader_sim/src/ram.vhd` vs `miriv/bootloader/devices.vhd` | Sim RAM default is 2^13 words, hardware has 2^12 | `MEM_ADR_WIDTH := 13` (sim) vs `IRAM_SIZE_LD => 12` (hw) | A program over 16 KiB of IMEM would pass in miriv sim and fail on hw. striv uses 12 in both | resolved in the striv SoC (both use 12) |
| B4 | `miriv/test/*` bench references | Several unit benches no longer match the RTL | see `unit-tests.md` | Test debt, not RTL bugs | documented, XFAIL |
| B5 | `sw/c/util.c` `putnumberhex` | 8-digit hex values write `s[-1]` | `char s[8]; int cnt = 7; s[cnt]='\0'; do s[--cnt]=...` leaves room for only 7 digits | Stack corruption when printing any value ≥ 0x10000000 in hex | open (software) |
| B6 | FreeRTOS demo `FreeRTOSConfig.h` (`configMINIMAL_STACK_SIZE` 128 words) | `application stack overflow hook` fires twice in GHDL; never seen on the board | Task stacks are 512 B. `task_matmul` has a 336 B frame, plus print helpers (~80 B), plus a 120 B interrupt context, about 540 B. Sim's fast ticks (one every 30k cycles) land inside matmul's prints; the board's (one every 760k cycles) happened not to. The task stacks are adjacent static arrays, so an overflow corrupts the neighbouring task | Latent memory corruption in the demo; the port is not involved | open (software); the sim golden records the reference behaviour |
