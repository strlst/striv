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
Goals 1 to 4 are reached: port to the Basys 3 (1), loading programs over JTAG without re-synthesis (2), fast loads through
an open Vivado session (3), the full `riscv-tests` suite (4). `fence_i` stays skipped until Zifencei gets implemented some
time later.

5. **FreeRTOS game on an OLED** (owner, 2026-12-29): a falling-blocks game on a Digilent PmodOLEDrgb, played with the push
   buttons; framebuffer and display control in hardware, debug output over the UART. Decisions, pinout, steps and their
   state: `docs/notes/game-demo.md`. Read its power sequence before touching anything that drives the display.
6. CI on GitHub where it fits (GHDL sim and sw builds; no Vivado in CI).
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
- **Log every bug** in `docs/notes/miriv-bugs.md` with evidence, report it to the owner, and fix it as a separate,
  documented change.
- Simulation-driven verification and real hardware tests both matter. Keep both moving.
- **Keep the memory up to date** (`AGENTS.md`, `SKILLS.md`, `docs/notes/`) as part of every
  piece of work. This is a standing rule, not a goal. Write each fact down **once** and link to it from elsewhere:
  - a core change, its reason, scope, verification and numbers: `core-deviations.md`;
  - any other change, incidents and open problems: its `status.md` entry. A core change gets only a few lines there: outcome,
    pointer, and what is not specific to the change. A planning entry shrinks to its outcome once the change is in;
  - a bug's symptom, evidence and impact: `miriv-bugs.md`, with date and pointer as its status;
  - figures of the current bitstream: `hardware.md`; commands: `SKILLS.md`; test lists and counts: the lists themselves.
- `miriv/`, `thesis/`, `prompt`, `misc/` are **read-only reference material**
  (gitignored). Never edit them. Only material from `miriv/` may be copied into the repo
  when striv needs it (CI won't have the reference copies). Do **not** copy anything from
  `thesis/` or the other reference material (diagrams, text, figures); the thesis is a
  separate work, and the owner will explicitly ask if something should be taken over.
- Software is built only with `-march=rv32im_zicsr -mabi=ilp32` (32-bit
  toolchain; no riscv64 toolchains, no clang).
- Commits end with the `Co-Authored-By` trailer the session asks for. Commit only
  when the owner asked for it or it is part of an approved plan.

## Status (only what is true now; history is in `docs/notes/status.md`)
- Goals 1 to 4 are reached. **Now: Goal 5** (game: all steps done on the branch `game`, owner's review and merge open), then Goal 6 (CI). One item at a time, each committed on its own.
- `rtl/core` started as a copy of `miriv/vhdl`; every code change since is a reviewed deviation, D1 to D12
  (`docs/notes/core-deviations.md`). Since D8 the cycle counts no longer match miriv's.
- One known bug is open, B24: `auipc` results lack the upper address bits (`docs/notes/miriv-bugs.md`). Use `lui`
  (`%hi`/`%lo`) in assembly for addresses that get compared.
- All regressions pass in GHDL and on the board, except 2 riscv-tests that the spec allows to fail (`sim/riscv_tests.list`) and
  4 unit benches with stale miriv references (XFAIL, `docs/notes/unit-tests.md`).
- Timing is met at 75 MHz with a thin margin: read `docs/notes/hardware.md` before adding logic.
- Open problem outside the design: GHDL sometimes crashes at random (SKILLS.md S3c, `status.md` 2026-12-28).
- The old riscv-bt history is in `.git-riscv-bt/` (`git --git-dir=.git-riscv-bt log`).

## Layout
```
rtl/core/        the processor core, from miriv (log code changes in docs/notes/core-deviations.md)
rtl/soc/         devices: ram (BRAM, textio init), uart, counter (mtime), irqctl (external interrupt, buttons), oled + oled_spi (PmodOLEDrgb), debounce, toggle_reset, delay, sync, fifo, jtag_mem (loader)
rtl/{core,soc,sim}.f   source lists in analysis order, used by GHDL and by Vivado
sim/             GHDL: Makefile, tb/tb_cpu.vhd, tb/jtag_bfm_pkg.vhd, tb/ssd1331.vhd (display model), regress.sh, regress.list, golden/ (*.hw.txt = board), unit/,
                 riscv_tests.sh, riscv_tests.list (expected failures), irq_sweep.sh + irq_sweep/ (interrupt sweep)
fpga/basys3/     top_basys3.vhd, basys3.xdc, build.tcl, program.tcl, project.tcl, Makefile,
                 jtag_lib.tcl + server.tcl + striv-session (loader session), load.tcl, peek.tcl (one-shot)
sw/              asm/, c/, freertos/ (from miriv/software; demo/blocks/ = the game, new in striv), toolchain.mk,
                 c/host/ (host reference builds),
                 riscv-tests/ (Makefile, env/, upstream/ = git submodule; clone with --recursive)
scripts/         uart_capture.py, format_vhdl.sh + vhdl_tokens.py (code style)
docs/notes/      memory files, one topic each; README.md lists them
README.md        public introduction: origin, quick start, layout, guide to the documentation (keep in step with this file)
```

## Key facts (things that are easy to get wrong)
- Memory map, CPU side (word addresses, 14 bits): data bits [13:12] `00`=DMEM, `01`=interrupt controller
  with the buttons and switches (byte 0xFFFF4000, `irqctl.vhd`) and display with framebuffer (0xFFFF4020, 0xFFFF6000,
  `oled.vhd`; registers in the file headers), `10`=mtime/mtimecmp, `11`=UART (status at byte -8, data at byte -4). IMEM is a separate port; `.text` links at 0x40000000.
  Each memory has 4096 words (16 KiB).
- The `.mif` files are **not** Altera MIF. They hold one 32-bit hex word per line, in memory byte
  order (no byte swap; `hex2mif.pl`). The core swaps bytes internally, which is why the
  UART uses `wrdata(31:24)` and the counter swaps bytes.
- `rtl/core/core.vhd` instantiates `cache(bypass)`: the data cache is **not** used in the reference build.
- The UART is `/dev/ttyUSB1` (FT2232 interface 1); ttyUSB0 is the JTAG side.
- Reset is SW15: every move, up or down, resets; the position has no meaning. btnC is an ordinary input.
- The OLED must be powered down before the board is switched off: `make -C fpga/basys3 oled-off`. Never raise the contrast and
  current values in `oled.vhd`.
- Sim timer: `TICK_CYCLES=3`, the exact number of cycles per `mtime` tick since the B2 fix (miriv's 2 also gave
  3 cycles). Hardware uses CLK_FREQ/1e6 = 75, so `mtime` counts microseconds.
- JTAG loader: host address 0x0000 = DMEM, 0x1000 = IMEM, 0x3FFF = control (bit 0 = run). The address
  scan must carry the key (0x2A5C3 << 14); Vivado scans the USER registers on its own, and without
  the key those scans corrupted memory. End host scripts with disarm + BYPASS.
- CSR addresses are constants in `osext_core_pkg.vhd`. The CSRs that exist are listed in `osext_decode.vhd` (`csr_exists`,
  D11); any other address traps. A new CSR has to be added there and in the `osext_decode` unit bench, not only in `csr.vhd`.
- `minstret` counts through the bit `instret` in `osext_mem_op_type` (D12): anything that puts bubbles or copies into
  MEM must clear it.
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
- Regression: `sim/regress.sh`. It loads existing `.mif` files, as `make load` and `make run` do: rebuild changed programs first (S1)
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
