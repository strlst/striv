# Porting notes: miriv (Altera) to striv (Basys 3)

## Mapping of miriv files
| miriv | striv | change |
|-------|-------|--------|
| `vhdl/**` | `rtl/core/**` | formatting only (see `code-style.md`; `*.bak` dropped) |
| `quartus/top.vhd`, `pll_altera.vhd` | `fpga/basys3/top_basys3.vhd` | MMCME2_BASE 100->75 MHz (VCO 900 MHz /12); reset sync (btnC or !locked); btnU through `sync` -> external interrupt controller (`rtl/soc/irqctl.vhd`, since D8) -> ext_irq; LEDs |
| `bootloader.qxp` (netlist), `bootloader/{top,devices}.vhd` | `rtl/soc/devices.vhd` | merged sim/hw devices; JTAG loader optional (`JTAG_LOADER`); generics `MEM_ADR_WIDTH`, `TICK_CYCLES`, `UART_SIM`; rx/tx ports |
| `bootloader/ram.vhd` (altsyncram), `bootloader_sim/src/ram.vhd` | `rtl/soc/ram.vhd` | one model for sim and synth; BRAM inference (byte-write template); textio init. Read register no longer reset to 'X' |
| `bootloader/jtag*.vhd`, `memory.vhd`, `bootloader.tcl` | `rtl/soc/jtag_mem.vhd`, `devices.vhd`/`ram.vhd` (second port), `fpga/basys3/load.tcl` | same protocol and address map on three BSCANE2 user registers; see `jtag-loader.md` for the differences (bit counting, key). `cpu_reset_n` is control bit 0 again, as `sys_res_n` |
| `bootloader/serial_port/fifo_1c1r1w.vhd` (scfifo) | `rtl/soc/fifo_1c1r1w.vhd` | inferred; legacy (non-showahead) read timing, over/underflow protection, as configured in miriv |
| `bootloader/serial_port/*`, `serial_port_wrapper.vhd`, `sync.vhd`, `delay.vhd` | `rtl/soc/` | wrapper gains generic `SIM` (selects `serial_port_sim`) |
| `bootloader_sim/src/serial_port.vhd` | `rtl/soc/serial_port_sim.vhd` | entity renamed `serial_port_sim` |
| `bootloader/counter.vhd` | `rtl/soc/counter.vhd` | generic `TICK_CYCLES` = cycles per tick (0 = CLK_FREQ/1e6; sim uses 3, the same tick length as miriv's 2, see miriv-bugs B2) |
| `sim/tb/tb.vhd` + ModelSim scripts | `sim/tb/tb_cpu.vhd` + `sim/Makefile` (GHDL) | cycle/idle stop condition, reports cycle statistics |
| `test/*` | `sim/unit/*` + `sim/unit/run.sh` | see `unit-tests.md` |
| `software/{asm,c,freertos}` | `sw/` | `sw/toolchain.mk` (`RISCV_PREFIX`, `ARCH_FLAGS=-march=rv32im_zicsr -mabi=ilp32`); `ld -m elf32lriscv` for asm |

## Timing parity with miriv
- Core: same RTL.
- Memories: address registered, data the next cycle, `busy='0'`. Same as altsyncram
  (`outdata_reg_b=UNREGISTERED`, address registered) and as the miriv sim model.
- UART TX in sim: `serial_port_sim` reports `tx_free='1'` all the time, as in miriv
  (so sim never waits for the UART; hardware does).
- Timer: no parity on the board since 2026-12-27: a tick is 75 cycles, miriv's was 76 (miriv-bugs B2). In sim a
  tick is still 3 cycles.

## Vivado specifics
- All HDL is read with `read_vhdl -vhdl2008`. Vivado 2023.2 handles the
  untaken `if SIM generate` branch that references `serial_port_sim`, which
  is not part of the synthesis sources, without complaint.
- `alu.vhd` latch: see miriv-bugs B1 (removed in D6, 2026-12-13).
- Empty-memory build: 2365 LUT, 1144 FF, 8 BRAM tiles (4 IMEM + 4 DMEM), WNS +0.633 ns @ 75 MHz.
