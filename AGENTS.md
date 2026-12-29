# AGENTS.md: striv project memory

Read this file first. It is the shared memory for anyone working on this repo,
human or AI. Keep it short, current and true. Details go in `docs/notes/*.md`;
recurring procedures go in `SKILLS.md`.

## What striv is
striv revives **miriv**, a RISC-V (RV32IM + Zicsr, M-mode traps, CLINT-style
timer) 5-stage pipelined VHDL processor. Provenance (get this right in anything public): the
lab-course framework (processor skeleton + Altera environment) is by TU Wien's Embedded Computing
Systems group (E191-02); the owner implemented the RV32I CPU in that course and extended it to
RV32IM + Zicsr in the bachelor thesis (see `thesis/`); the Xilinx/GHDL framework is new in striv.
The original targeted Altera Cyclone IV (DE2-115 / DE0-Nano) with
Quartus and ModelSim. striv targets a **Digilent Basys 3 (Xilinx Artix-7
XC7A35T-1CPG236C)** with **Vivado 2023.2**, and simulates with **GHDL**.

## Goals (owner's order; work on exactly one at a time)
1. **Port miriv to the Basys 3 in Vivado**, with simulation and real-hardware tests.  (reached, see Status)
2. **Load programs without re-synthesis.** Changing the program must not require a new
   bitstream.  (reached: JTAG loader, see Status)
3. **Faster program loading.** Keep a Vivado session open across loads, so a load costs about as
   much as the JTAG scans instead of about 13 s of Vivado start-up.  (reached, see Status)
4. Widen verification to the full `riscv-tests` suite.  (reached: B7-B10 fixed one at a time, every built test
   passes except the two the spec allows, see Status). `fence_i` stays skipped until Zifencei gets implemented some time later.
5. **Interactive FreeRTOS game demo** (owner, 2026-12-27): a multitasking game on the board; switches, LEDs and the
   seven-segment display as memory-mapped devices, push buttons as interrupts, debug output over the UART. Working
   choice: "Reactor" (not final). Candidates, dependencies, open decisions: `docs/notes/game-demo.md`.
6. CI on GitHub where it fits (GHDL sim and sw builds; no Vivado in CI). Waits until every open bug below is fixed.
7. Evaluate whether Linux is feasible on striv on a Basys 3.
8. Maybe move to SystemVerilog once the port is mature.

Future targets (not ranked, not scheduled; picked up only when the owner says so):
- **MCU interop over Pmod JA**: the 8 JA pins become external interrupt lines, driven by a Zephyr demo on a
  Renesas RA4E1 prototyping board; a striv program reports each interrupt over the UART. Dependencies on the striv
  side: `docs/notes/ext-irq-pmod.md`.

Rules from the owner:
- **Work on one goal at a time.** Combine goals only when there is a real
  opportunity and it adds no needless complexity.
- **Core changes (VHDL in `rtl/core`) are reviewed strictly by the owner.** Plan each fix first, keep the
  diff minimal and confined to the feature (no effect on unrelated parts of the core, no drive-by
  clean-ups), and show the exact diff for review.
- Aim for **cycle-identical** behaviour with miriv first. Fix bugs and improve
  performance afterwards, as separate, documented changes.
- **Get the reference running before fixing anything.** Log suspected miriv bugs in
  `docs/notes/miriv-bugs.md` and report them; fix only what blocks bring-up.
- Simulation-driven verification and real hardware tests both matter. Keep both moving.
- **Keep the memory up to date** (`AGENTS.md`, `SKILLS.md`, `docs/notes/`) as part of every
  piece of work. This is a standing rule, not a goal.
- `miriv/`, `thesis/`, `prompt`, `misc/` are **read-only reference material**
  (gitignored). Never edit them. Only material from `miriv/` may be copied into the repo
  when striv needs it (CI won't have the reference copies). Do **not** copy anything from
  `thesis/` or the other reference material (diagrams, text, figures); the thesis is a
  separate work, and the owner will explicitly ask if something should be taken over.
- Software is built only with `-march=rv32im_zicsr -mabi=ilp32` (32-bit
  toolchain; no riscv64 toolchains, no clang).
- Commits end with the `Co-Authored-By` trailer the session asks for. Commit only
  when the owner asked for it or it is part of an approved plan.

## Status (update this when it changes)
See `docs/notes/status.md` for the detailed log. Short version:
- [x] Fresh git history; old riscv-bt history kept in `.git-riscv-bt/` (`git --git-dir=.git-riscv-bt log`).
- [x] `rtl/core` started as a copy of `miriv/vhdl` and has only been reformatted since
      (`docs/notes/code-style.md`). The identity check against miriv was retired on 2026-11-15 (owner's decision).
- [x] Portable SoC devices in `rtl/soc` (no Altera IP).
- [x] miriv unit benches run in GHDL (`sim/unit/run.sh`); stale references are marked XFAIL.
- [x] Vivado non-project flow; timing met at 75 MHz (WNS +0.633 ns, 2365 LUT, 8 BRAM tiles).
- [x] Toolchain: xPack riscv-none-elf-gcc 15.2.0-1 installed at /opt/xpack-riscv-none-elf-gcc-15.2.0-1, symlink /opt/riscv (on PATH); docs/notes/toolchain.md.
- [x] GHDL program regression (`sim/regress.sh`): 14 programs incl. FreeRTOS, `asm/illegal_op`, `asm/illegal_csr`, `asm/counters` and `asm/mip_ro` (sim only), goldens independently checked.
- [x] **Hardware (`fpga/basys3/hw_regress.sh`): 13/13 on the Basys 3**, incl. the FreeRTOS demo; interrupts,
      timer and preemptive FreeRTOS were also checked by hand. **Goal 1 reached.**
- [x] **JTAG program loader** (`docs/notes/jtag-loader.md`): one loader bitstream, `make load|run PROG=x`
      without a Vivado build; `hw_regress.sh` 10/10 through it; `JTAG=1 sim/regress.sh` cycle-identical. **Goal 2 reached.**
- [x] **Loader session** (`fpga/basys3/striv-session`, `server.tcl`): Vivado stays open, a load takes about
      0.1 s (first one about 10 s); `hw_regress.sh` 10/10 in 1.5 min. **Goal 3 reached.**
- [x] **riscv-tests** (`docs/notes/riscv-tests.md`): upstream rv32ui, rv32um, rv32mi as a pinned submodule with a striv
      environment; 63 pass, 2 expected failures (both allowed by the spec; B7-B10 and B16 fixed), identical in
      `sim/riscv_tests.sh`, with `JTAG=1`, and on the board (`fpga/basys3/hw_riscv_tests.sh`). **Goal 4 reached.**
- Fixed outside the core (miriv-bugs.md): B5 2026-11-30, B6 2026-12-13, B2 timer off-by-one 2026-12-27.
- Core deviations from miriv so far: D1 mscratch read/write, D2 spec trap entry/mret with MPIE, no `trapped_reg`,
  D3 reserved OP-IMM shift encodings are illegal, D4 instruction-address-misaligned exception (raised in MEM) and
  JALR clears target bit 0, D5 every trap cancels the instruction in MEM and flushed instructions leave no trace,
  D6 ALU result case without `others` (no latch), D7 MEM takes bubbles while mul/div is busy,
  D8 privileged-spec interrupt model: read-only `mip` levels, `clint.vhd` removed,
  D9 reserved OP encodings (funct7) are illegal, D10 interrupt priority external, software, timer,
  D11 absent CSRs and writes to read-only CSRs are illegal, D12 `mcycle` and `minstret` count
  (`docs/notes/core-deviations.md`).
- Open: no known bug
  (B11, B14, B17, B18 fixed 2026-12-11 in D5; B19 2026-12-13 in D7; B15, B20 2026-12-13 in D8).
- Next (owner's order, 2026-11-30; one at a time, each committed on its own; core changes reviewed as usual):
  1. ~~B5~~ (fixed 2026-11-30).
  2. ~~B11 + B14~~ (fixed 2026-12-11 with B17, B18 in D5: every trap cancels the instruction in MEM).
  3. ~~B1~~ (fixed 2026-12-13 in D6: the latch hid the ALU path from timing analysis).
  4. ~~B15~~ (fixed 2026-12-13 with B19 in D7 and B20 in D8: privileged-spec interrupt model). Here striv
     stopped matching miriv's cycle baselines.
  5. All remaining open bugs before CI (owner, 2026-12-13: CI is for finding regressions, the known bugs get
     fixed first): ~~B6~~ (fixed 2026-12-13, demo task stacks), ~~B2~~ (fixed 2026-12-27, `mtime` runs at 1 MHz),
     ~~B12~~ (fixed 2026-12-27 in D9), ~~B21~~ (fixed 2026-12-27 in D10), ~~B22~~ (fixed
     2026-12-28 in D11), ~~B23~~ (`mcycle`/`minstret`, implemented 2026-12-28 in D12).
  Now Goal 5 (game demo), then Goal 6 (CI).

## Layout
```
rtl/core/        the processor core, from miriv (log code changes in docs/notes/core-deviations.md)
rtl/soc/         devices: ram (BRAM, textio init), uart, counter (mtime), delay, sync, fifo, jtag_mem (loader)
rtl/{core,soc,sim}.f   source lists in analysis order, used by GHDL and by Vivado
sim/             GHDL: Makefile, tb/tb_cpu.vhd, tb/jtag_bfm_pkg.vhd, regress.sh, regress.list, golden/ (*.hw.txt = board), unit/,
                 riscv_tests.sh, riscv_tests.list (expected failures), irq_sweep.sh + irq_sweep/ (interrupt sweep)
fpga/basys3/     top_basys3.vhd, basys3.xdc, build.tcl, program.tcl, project.tcl, Makefile,
                 jtag_lib.tcl + server.tcl + striv-session (loader session), load.tcl, peek.tcl (one-shot)
sw/              asm/, c/, freertos/ (from miriv/software), toolchain.mk, c/host/ (host reference builds),
                 riscv-tests/ (Makefile, env/, upstream/ = git submodule; clone with --recursive)
scripts/         uart_capture.py, format_vhdl.sh + vhdl_tokens.py (code style)
docs/notes/      memory files: status, toolchain, hardware, porting, jtag-loader, miriv-bugs, unit-tests, code-style, riscv-tests, core-deviations, ext-irq-pmod,
                 game-demo
README.md        public introduction: origin, quick start, layout, guide to the documentation (keep in step with this file)
```

## Key facts (things that are easy to get wrong)
- Memory map, CPU side (word addresses, 14 bits): data bits [13:12] `00`=DMEM, `01`=external interrupt
  controller (byte 0xFFFF4000: bit 0 = pending, any write clears it), `10`=mtime/mtimecmp, `11`=UART (status at byte -8, data at byte -4). IMEM is a separate port; `.text` links at 0x40000000.
  Each memory has 4096 words (16 KiB).
- The `.mif` files are **not** Altera MIF. They hold one 32-bit hex word per line, in memory byte
  order (no byte swap; `hex2mif.pl`). The core swaps bytes internally, which is why the
  UART uses `wrdata(31:24)` and the counter swaps bytes.
- `rtl/core/core.vhd` instantiates `cache(bypass)`: the data cache is **not** used in the reference build.
- The UART is `/dev/ttyUSB1` (FT2232 interface 1); ttyUSB0 is the JTAG side.
- Sim timer: `TICK_CYCLES=3`, the exact number of cycles per `mtime` tick since the B2 fix (miriv's 2 also gave
  3 cycles). Hardware uses CLK_FREQ/1e6 = 75, so `mtime` counts microseconds.
- JTAG loader: host address 0x0000 = DMEM, 0x1000 = IMEM, 0x3FFF = control (bit 0 = run). The address
  scan must carry the key (0x2A5C3 << 14); Vivado scans the USER registers on its own, and without
  the key those scans corrupted memory. End host scripts with disarm + BYPASS.
- CSR addresses are constants in `osext_core_pkg.vhd`. The CSRs that exist are listed in `osext_decode.vhd` (`csr_exists`,
  D11); any other address traps. A new CSR has to be added there and in the `osext_decode` unit bench, not only in `csr.vhd`.
- `minstret` counts through the bit `instret` in `osext_mem_op_type` (D12): anything that puts bubbles or copies into
  MEM must clear it. Timing margin is thin since D12 (WNS +0.219 ns, worst path in the multiplier).
- `mtval` is read-only zero (allowed by the spec; striv never sets it). `mstatus`: MIE, MPIE writable, MPP reads 11.
  Trap handlers must save `mepc`/`mstatus` before anything that can trap (spec behaviour since D2).
- `mip` is read-only since D8 (privileged spec): MEIP follows the external interrupt controller, MTIP is
  `mtime >= mtimecmp`, MSIP is zero. A handler clears its source (write 0xFFFF4000, move `mtimecmp`);
  writing `mip` does nothing, and taking the trap does not clear it.
- `build.tcl` fails on any latch: a latch gate is not a clock, so Vivado leaves its paths untimed (that hid the ALU
  path until D6). `alu.vhd`'s result `case` has no `others` on purpose, so a new `alu_op_type` value fails to compile.

## How to run (details in SKILLS.md)
- After editing any VHDL: `scripts/format_vhdl.sh` (code style, all of `rtl/`, `sim/`, `fpga/`)
- Unit benches: `sim/unit/run.sh`
- Program sim: `make -C sw/c helloworld && make -C sim run PROG=c/helloworld`
- Regression: `sim/regress.sh`
- riscv-tests: `sim/riscv_tests.sh` (30 s), on the board `fpga/basys3/hw_riscv_tests.sh` (50 s)
- Interrupt sweep: `STRIDE=5 sim/irq_sweep.sh` (6 min; full sweep 30 min). Only for changes to the trap,
  interrupt, flush or stall paths (SKILLS.md S3c says when)
- Loader bitstream (once): `make -C fpga/basys3 loader-bit`
- `hw_regress.sh` and `make run` need /dev/ttyUSB1 free: an open minicom takes the bytes and every capture is empty
- Board run: `make -C fpga/basys3 run PROG=c/helloworld` (loads over JTAG; `load` = without capture).
  The first load starts a background Vivado session; `make -C fpga/basys3 session-stop` ends it
- Interactive: `minicom -D /dev/ttyUSB1 -b 115200` in one terminal, `make -C fpga/basys3 load PROG=...`
  in another (SKILLS.md S7c)
- Sim through the loader: `JTAG=1 sim/regress.sh`
- Board regression: `fpga/basys3/hw_regress.sh`
