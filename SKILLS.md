# SKILLS.md: recurring procedures

Each skill: when to use it, the commands, and how to tell it worked. Paths are relative
to the repo root. Prerequisites: `ghdl` (6.0+), `riscv-none-elf-*` on PATH
(see `docs/notes/toolchain.md`), Vivado 2023.2 on PATH, perl, python3.

---
## S1 Build software
```
make -C sw/c helloworld md5          # or: make -C sw/c all additional
make -C sw/asm                       # all asm tests
make -C sw/freertos/demo/rv32izicsr-miriv-gcc
```
Output: `sw/<dir>/<name>.imem.mif` and `.dmem.mif` (hex words, one per line, memory byte order).
**Check:** each file is ≤ 4096 lines (16 KiB per memory), e.g. `wc -l sw/c/md5.*.mif`.
Use another toolchain with `make RISCV_PREFIX=/path/to/riscv32-unknown-elf- ...`.

## S2 Simulate one program (GHDL)
```
make -C sim run PROG=c/helloworld [MAX_CYCLES=n] [IDLE_CYCLES=n] [WAVE=1]
```
This prints the UART output (`sim/build/output.txt`) and a line
`striv-sim: cycles=.. uart_bytes=.. last_uart_cycle=..`. `WAVE=1` writes
`sim/build/wave.ghw` (view it with gtkwave). Only complete lines reach output.txt:
the sim UART writes a line when it sees '\n'.

## S3 Program regression
```
sim/regress.sh                 # everything in sim/regress.list
sim/regress.sh c/md5           # selected programs
UPDATE=1 sim/regress.sh c/x    # create/refresh golden; ALWAYS review the diff with git diff
```
`sim/regress.list` columns: `prog max_cycles idle_cycles`. A golden file is only
trusted once its content has been checked independently (self-checking
program, host computation, or the board).

## S4 Unit benches
```
sim/unit/run.sh [alu csr ...]
```
XFAIL entries are known stale references (`docs/notes/unit-tests.md`). Anything
marked FAIL is a regression.

## S5 Core identity check
```
scripts/check_core_identical.sh
```
Run it after touching anything under `rtl/`. Changes to the core are allowed only
as documented deviations (`docs/notes/core-deviations.md`).

## S6 Build a bitstream
```
make -C fpga/basys3 bit PROG=c/helloworld [CLK_FREQ=75000000]
```
Takes about 3-5 minutes. The output ends with `STRIV:` lines: WNS/WHS, latches (the
known miriv ALU latches are allowed), critical warnings, BRAM count. A non-zero exit
means timing failed, a new latch appeared, or there was a critical warning. Reports are in
`fpga/basys3/build/<PROG>/` (`timing_summary.rpt`, `utilization*.rpt`, `vivado.log`).
Changing the program means re-synthesizing (BRAM init is a generic).

## S7 Run on the board
```
make -C fpga/basys3 run PROG=c/helloworld [TIMEOUT=40] [IDLE=8]
```
This starts `scripts/uart_capture.py` on `/dev/ttyUSB1`, programs the FPGA over JTAG,
captures the output into `build/<PROG>/uart.txt` and compares it with
`sim/golden/<PROG>.hw.txt` if that exists, otherwise `sim/golden/<PROG>.txt`
(substring match; the capture starts before programming). Press btnC to reset and rerun the program; `make -C fpga/basys3 uart` just watches.
If ttyUSB1 is missing: replug the board, or check `ls /dev/serial/by-id/`.

## S7b Hardware regression
```
fpga/basys3/hw_regress.sh [prog...]
```
Builds (cached per program), programs and checks every program that has a board golden.
Takes about 2 minutes per program once bitstreams exist, about 5 minutes per program to build one
(several Vivado builds run fine in parallel: 16 cores, 30 GB).

## S8 Open in the Vivado GUI
```
make -C fpga/basys3 project PROG=c/helloworld && vivado fpga/basys3/project/striv.xpr
```
The project is generated from the same source lists, so it is never the source of truth.

## S9 Add a new test program
1. Put the source in `sw/c` (C, linked with `crt0.o` + `libc.a`) or `sw/asm`.
2. Build it (S1) and check the size.
3. Add a line to `sim/regress.list`, run `UPDATE=1 sim/regress.sh <prog>`, and
   verify the golden content independently before committing it. For deterministic C programs
   `sw/c/host/run_host.sh <prog>` gives an independent reference (native host build).
4. Optionally add `sim/golden/<prog>.hw.txt` for the full hardware output.
