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
make -C sim run PROG=c/helloworld [MAX_CYCLES=n] [IDLE_CYCLES=n] [WAVE=1] [JTAG=1]
```
This prints the UART output (`sim/build/output.txt`) and a line
`striv-sim: cycles=.. uart_bytes=.. last_uart_cycle=..`. `WAVE=1` writes
`sim/build/wave.ghw` (view it with gtkwave). Only complete lines reach output.txt:
the sim UART writes a line when it sees '\n'. `JTAG=1` loads the program through the JTAG
loader model instead of preloading the memories (slower; cycle counts are the same).

## S3 Program regression
```
sim/regress.sh                 # everything in sim/regress.list
sim/regress.sh c/md5           # selected programs
UPDATE=1 sim/regress.sh c/x    # create/refresh golden; ALWAYS review the diff with git diff
JTAG=1 sim/regress.sh          # the same list, loaded through the JTAG loader (same goldens and cycle counts)
```
`sim/regress.list` columns: `prog max_cycles idle_cycles [generic=value ...]`; the optional
columns are passed to `tb_cpu` as generics (`asm/mip_ro` uses `EXT_IRQ_AT=300`). A golden file is only
trusted once its content has been checked independently (self-checking
program, host computation, or the board).

## S3b riscv-tests
```
git submodule update --init --recursive      # once, fetches sw/riscv-tests/upstream
sim/riscv_tests.sh [test...]                 # GHDL, in parallel, about 30 s; JTAG=1 for the loader path
fpga/basys3/hw_riscv_tests.sh [test...]      # on the board, about 50 s; /dev/ttyUSB1 must be free
```
**Check:** the last line says `0 unexpected`. Expected failures and their reasons are in
`sim/riscv_tests.list`; when a fix makes one pass, the run reports XPASS and fails until the entry
is removed. Details: `docs/notes/riscv-tests.md`.

## S3c Interrupt sweep
```
STRIDE=5 sim/irq_sweep.sh        # every 5th cycle, about 6 min (STRIDE=10: about 3 min)
sim/irq_sweep.sh                 # every cycle, about 30 min (16 CPUs; JOBS=n to change the parallelism)
sim/irq_sweep.sh 4 8             # only some classes
```
Builds `sim/irq_sweep/sweep.S` once per instruction class (1 ALU, 2 load, 3 store + UART, 4 CSR,
5 mul/div, 6 jal/jalr, 7 branch, 8 ecall) and runs it with one external-interrupt pulse at each
cycle of the class's body. The handler only counts, so with a correct core every run prints
the reference signature. It catches what riscv-tests and the regressions do not: an interrupted
instruction that runs twice or is lost (B14), wrong-path trap operations and CSR writes (B17, B18). The
signature includes `minstret` minus six per interrupt: change the 6 in `sweep.S` when the handler's interrupt path changes.

**When to run it.** It is too slow for every change; run it when a change can affect how a trap,
an interrupt, a flush or a stall moves through the pipeline:
- any change to `trap.vhd`, `csr.vhd`, `osext_*.vhd`, `ctrl.vhd`, the branch
  predictor (`bp.vhd`), the multi-cycle units (`muldiv*.vhd`, `intdiv.vhd`), the stall/busy or
  write-back logic in `mem.vhd`/`memu.vhd`, the flush handling in any stage, or the decoding of
  SYSTEM instructions: `STRIDE=5` while working on it, the full sweep once before the change
  is committed (quote its result in `core-deviations.md`);
- a change to the timer device (`rtl/soc/counter.vhd`) or the external interrupt controller
  (`rtl/soc/irqctl.vhd`): `STRIDE=5`;
- not needed for software, the SoC memories/UART/loader, the build flow, or core changes that
  cannot trap or stall (an ALU operation, an immediate format): riscv-tests and the
  regressions cover those.

**Check:** the last line says `all classes pass`. Every class must take the interrupt at least
once and show no `wrong` or `hang` runs. `not_taken` counts are informative, not failures:
since D8 these are only pulses after the body ends, when the program has already switched
interrupts off (before D8, B15 also lost pulses during stalls and flushes). If a core change makes a body
slower, raise its `WINDOW` in the script. Reference results (D8, every cycle): ok/not taken 80/5,
165/0, 305/5, 160/5, 1300/0, 336/9, 316/9, 291/9 for classes 1 to 8 (D5: 79/6, 106/59, 304/6,
159/6, 127/1173, 239/106, 273/52, 224/76).

## S4 Unit benches
```
sim/unit/run.sh [alu csr ...]
```
XFAIL entries are known stale references (`docs/notes/unit-tests.md`). Anything
marked FAIL is a regression.

## S5 Format VHDL (code style)
```
scripts/format_vhdl.sh            # all VHDL in rtl/, sim/ and fpga/, in place
scripts/format_vhdl.sh --check    # exit 1 if a file is not formatted
```
Run it before committing VHDL. It cannot change the design: each file is compared with its
original token by token and left alone if they differ. Style and gotchas: `docs/notes/code-style.md`.
**Check:** `--check` exits 0, then `sim/unit/run.sh`. The next `make load` rebuilds the
loader bitstream because the file dates changed.

## S6 Build a bitstream
```
make -C fpga/basys3 loader-bit [CLK_FREQ=75000000]     # the normal one: empty memories + JTAG loader
make -C fpga/basys3 bit-baked PROG=c/helloworld        # program baked in (BRAM init), starts at configuration
```
The loader bitstream is needed once, and again after RTL changes. Takes about 3-5 minutes. The output ends with `STRIV:` lines: WNS/WHS, latches (must be 0;
a latch gate is not a clock, so its paths go untimed), critical warnings, BRAM count. A non-zero exit
means timing failed, a latch appeared, or there was a critical warning. Reports are in
`fpga/basys3/build/loader/` or `build/<PROG>/` (`timing_summary.rpt`, `utilization*.rpt`, `vivado.log`).

## S7 Run on the board
```
make -C fpga/basys3 run PROG=c/helloworld [TIMEOUT=40] [IDLE=8]
```
This starts `scripts/uart_capture.py` on `/dev/ttyUSB1`, loads the program over JTAG into the
loader bitstream (programming that first when the FPGA doesn't hold it), captures the output
into `build/<PROG>/uart.txt` and compares it with `sim/golden/<PROG>.hw.txt` if that exists,
otherwise `sim/golden/<PROG>.txt` (substring match). Takes the program's run time plus the capture's idle wait.
```
make -C fpga/basys3 load PROG=c/helloworld [LOADFLAGS="--verify"]   # load and start, no capture (about 0.1 s)
make -C fpga/basys3 peek ADR=0 N=8                                  # read memory while running (hex word address)
make -C fpga/basys3 run-baked PROG=c/helloworld                    # old flow: one bitstream per program
make -C fpga/basys3 session-status | session-stop | session-start
```
Loads go through the **loader session**: the first load starts a Vivado process in the background
(about 10 s) which then stays open; it ends itself after an hour without requests
(`SERVER_IDLE=<seconds>`, 0 = never) or with `session-stop`. `SESSION=0` on the make command line
uses a fresh Vivado for that call instead (about 13 s). The session does not hold the cable
between loads. If something looks stuck: `fpga/basys3/build/session/server.log`, then `session-stop`.
`LOADFLAGS`: `--verify` (read back), `--no-zero` (keep the rest of DMEM), `--hold` (don't start).
**Check:** the `STRIV: loaded ...` line and `golden ...: MATCH`. Protocol and gotchas: `docs/notes/jtag-loader.md`.
Press btnC to restart the program (on the memory as it is now); `make -C fpga/basys3 uart` just watches.
If ttyUSB1 is missing: replug the board, or check `ls /dev/serial/by-id/`.

## S7c Interactive: keep a terminal open, load programs next to it
The workflow from miriv: one terminal stays connected to the UART, programs are loaded from another.
```
# terminal 1: UART, 115200 8N1, no flow control (leave it open)
minicom -D /dev/ttyUSB1 -b 115200
# terminal 2: load as often as you like; each load restarts the CPU from a clean state
make -C fpga/basys3 load PROG=c/helloworld
```
- `/dev/ttyUSB1` can change when other USB serial devices are plugged in; the stable name is
  `/dev/serial/by-id/usb-Digilent_Digilent_USB_Device_210183B462A3-if01-port0`.
- Flow control must be off: the board has no RTS/CTS, and with hardware flow control on minicom
  does not send what you type. Either `Ctrl-A O` > "Serial port setup" > F (Hardware Flow
  Control: No) and "Save setup as dfl", or run `minicom -s` once and do the same.
- The programs end lines with `\r\n` or with `\n` only. If the output staircases, switch on
  "add carriage return" with `Ctrl-A U`. `Ctrl-A C` clears the screen, `Ctrl-A L` logs to a
  file, `Ctrl-A X` exits.
- Use `make load` here, **not** `make run` or `hw_regress.sh`: those open the port themselves, and
  two readers on one tty each get part of the bytes. Close minicom before running them.
- `ttyUSB0` is the JTAG side of the same chip; don't open it.
- btnC restarts the loaded program without reloading it (on the memory as it is now).
- Not tested here: minicom is not installed on the development machine at the time of writing
  (the UART settings are the ones `scripts/uart_capture.py` uses). `picocom -b 115200 /dev/ttyUSB1`
  or `screen /dev/ttyUSB1 115200` work the same way.

## S7b Hardware regression
```
fpga/basys3/hw_regress.sh [prog...]
```
Loads and checks every program that has a board golden, all on the one loader bitstream.
About 1.5 minutes for the thirteen programs. `BAKED=1` uses one bitstream per program instead
(about 5 minutes of Vivado each; several builds run fine in parallel: 16 cores, 30 GB).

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
4. Optionally add `sim/golden/<prog>.hw.txt` for the full hardware output
   (`make -C fpga/basys3 run PROG=<prog>` writes `build/<prog>/uart.txt`).
