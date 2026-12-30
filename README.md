# striv

A 32-bit RISC-V processor in VHDL, running on a Digilent Basys 3 FPGA board.

striv is the revival of **miriv**, a processor that started in an undergraduate lab course
at TU Wien. The course framework, a skeleton of the processor together with the Altera
environment around it, was prepared by the
[Embedded Computing Systems group](https://informatics.tuwien.ac.at/orgs/e191-02/) (E191-02).
Within that framework I implemented the RV32I CPU together with my lab partner, YungCaritas.
I later extended it to RV32IM + Zicsr with traps, interrupts and a FreeRTOS port as my
bachelor thesis project.

miriv targeted Altera Cyclone IV boards (DE2-115, DE0-Nano) with Quartus and ModelSim.
striv moves the processor to a Xilinx Artix-7 (Basys 3, XC7A35T) with Vivado. The Altera
framework is replaced by a new one written for this project, and simulation runs on the
open-source GHDL.

| | |
|---|---|
| ISA | RV32IM + Zicsr, machine mode only |
| Pipeline | 5 stages (fetch, decode, execute, memory, write-back) with forwarding |
| Traps | M-mode exceptions and interrupts, CLINT-style timer (`mtime` / `mtimecmp`), one external interrupt |
| Memory | 16 KiB instruction + 16 KiB data in block RAM, separate ports |
| Peripherals | UART (115200 8N1), timer, JTAG program loader |
| Clock | 75 MHz on the Basys 3 (about 3200 LUTs, 10 block RAMs) |
| Software | bare-metal C and assembly, FreeRTOS 10.4.6 demo |

## Where it stands

The port followed one rule: reproduce miriv exactly first, improve afterwards. The first part
is done, and the core in `rtl/core` has since moved on from the original: a series of reviewed
changes fixes bugs in trap handling, interrupt delivery, CSRs and instruction decoding. Each
change is documented with its reason, scope and verification in `docs/notes/core-deviations.md`.
Everything Altera-specific around the core (memories, FIFO, PLL, JTAG access) was rewritten
portably or for Xilinx.

- **Runs on the board.** The test programs, including a preemptive FreeRTOS demo, pass on
  real hardware. Nearly all of them also run in simulation, as a regression against golden outputs.
- **Programs load over JTAG.** One fixed bitstream; a new program is written into the
  memories over the board's own USB cable in about 0.1 s, without re-synthesis.
- **Passes the upstream ISA tests.** 63 of the 65 applicable
  [riscv-tests](https://github.com/riscv-software-src/riscv-tests) (rv32ui, rv32um, rv32mi) pass
  in simulation and on the board; the other two fail in ways the specification allows (listed in
  `docs/notes/riscv-tests.md`).
- **Bugs from the original are fixed, one at a time.** All of those found so far but one (B24) are
  fixed, in the core and in the software. `docs/notes/miriv-bugs.md` lists every bug with
  its evidence and its fix.
- **Runs a game.** A falling-blocks game on FreeRTOS, shown on a small OLED display (PmodOLEDrgb) and played with the
  board's buttons (`docs/notes/game-demo.md`).
- **Next:** CI, then a look at whether Linux is feasible on this board.

## Quick start

You need [GHDL](https://github.com/ghdl/ghdl) 6.0 or newer, a 32-bit RISC-V GCC
(`riscv-none-elf-*`, see `docs/notes/toolchain.md`), perl and python3. Clone with
`--recursive` (or run `git submodule update --init --recursive`) to get the riscv-tests. The board flow
also needs Vivado 2023.2 and a Basys 3.

Simulation only:

```sh
make -C sw/c helloworld                  # build a program
make -C sim run PROG=c/helloworld        # run it in GHDL, UART output on the terminal
sim/regress.sh                           # all programs against their golden outputs
sim/unit/run.sh                          # unit benches of the core
sim/riscv_tests.sh                       # upstream riscv-tests
STRIDE=5 sim/irq_sweep.sh                # interrupt sweep (after trap/interrupt changes)
```

On the board:

```sh
make -C fpga/basys3 loader-bit           # build the bitstream, once (3 to 5 minutes)
make -C fpga/basys3 run PROG=c/helloworld   # load over JTAG and show the UART output
fpga/basys3/hw_regress.sh                # all programs on the board
```

The first load starts a Vivado session in the background that later loads reuse;
`make -C fpga/basys3 session-stop` ends it. To watch the UART yourself, keep
`minicom -D /dev/ttyUSB1 -b 115200` open in a second terminal and use `load` in place
of `run`.

`SKILLS.md` has the full procedures and how to check each result; S7c covers interactive use,
what each program prints, and troubleshooting.

## Repository layout

```
rtl/core/      the processor core: miriv's, with documented fixes
rtl/soc/       devices around it: block RAM, UART, timer, interrupt controller, JTAG loader
rtl/*.f        source lists, shared by GHDL and Vivado
sim/           GHDL testbench, program regression with golden outputs, unit benches, interrupt sweep
fpga/basys3/   top level, constraints, Vivado Tcl scripts, JTAG loading tools
sw/            test programs: asm/, c/, freertos/, riscv-tests/
scripts/       UART capture, VHDL formatter
docs/notes/    working notes (see below)
```

## Documentation

The documentation is written as working memory for whoever picks the project up next,
human or AI assistant. Much of the port was done together with an AI coding assistant,
and these files are what keeps that work consistent from one session to the next.

| File | Content |
|---|---|
| `AGENTS.md` | Start here. Goals and their order, project rules, current status, facts that are easy to get wrong |
| `SKILLS.md` | Step-by-step procedures: build software, simulate, run the regressions, build a bitstream, run on the board |
| `docs/notes/status.md` | Log of what was done and measured, newest first |
| `docs/notes/porting.md` | Which miriv file became which striv file, and what changed |
| `docs/notes/jtag-loader.md` | The JTAG program loader: protocol, host tools, loader session |
| `docs/notes/hardware.md` | Basys 3 specifics: pins, clocking, UART, timing results |
| `docs/notes/toolchain.md` | The RISC-V GCC used and how to install it |
| `docs/notes/code-style.md` | The VHDL code style and the script that applies it |
| `docs/notes/riscv-tests.md` | The upstream riscv-tests on striv: environment, results, expected failures |
| `docs/notes/unit-tests.md` | State of the unit benches, those taken over from miriv and striv's own |
| `docs/notes/core-deviations.md` | Every code change to the core since miriv, with reason and verification |
| `docs/notes/miriv-bugs.md` | Bugs found in the original design and software, with evidence and state (fixed or open) |
| `docs/notes/ext-irq-pmod.md` | Future target: external interrupt lines on Pmod JA, driven by an MCU board |
| `docs/notes/game-demo.md` | The FreeRTOS game on a PmodOLEDrgb display, played with the push buttons |

## Origin and credits

The original RV32I CPU was developed together with YungCaritas, within the course framework of
the Embedded Computing Systems group at TU Wien (see the introduction). The predecessor
repository is [riscv-bt](https://codeberg.org/strlst/riscv-bt).

The original Altera framework and the thesis are not part of this repository.

Third-party code keeps its own notices:

- `sw/freertos/source/`: FreeRTOS kernel V10.4.6 (MIT licence), with a port for this processor.
- `sw/c/md5*`: MD5 implementation by L. Peter Deutsch (Aladdin Enterprises, zlib-style licence).
- `sw/c/multiply*`, `towers.c`, `sort.c`, `matmul.c`: based on or inspired by the
  [riscv-tests](https://github.com/riscv-software-src/riscv-tests) benchmarks.
