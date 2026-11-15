# JTAG program loader (goal 2)

One fixed bitstream; programs are written into IMEM/DMEM over the board's own
USB-JTAG and started from a clean reset. The counterpart of miriv's
`bootloader/{jtag,jtag_mem,memory}.vhd` + `quartus/bootloader.tcl`.

## Pieces
| Piece | File |
|-------|------|
| Loader logic (vendor neutral, tck domain) | `rtl/soc/jtag_mem.vhd` |
| Second RAM port, region mux, control register, run-bit synchronizer | `rtl/soc/ram.vhd` (`EXT_PORT`), `rtl/soc/devices.vhd` (`JTAG_LOADER`) |
| TAP access: three `BSCANE2` + BUFG on TCK | `fpga/basys3/top_basys3.vhd` |
| TCK clock, asynchronous to the CPU clock | `fpga/basys3/basys3.xdc` |
| Host: load / read memory | `fpga/basys3/load.tcl`, `fpga/basys3/peek.tcl` |
| Simulation host model | `sim/tb/jtag_bfm_pkg.vhd` (used by `tb_cpu` and `sim/unit/jtag_mem`) |

## Protocol
miriv's three virtual-JTAG instructions are three user data registers on the FPGA's TAP (6-bit IR).
USER1 is left free for a Vivado debug hub.

| miriv | striv | IR | Data register |
|-------|-------|----|---------------|
| `SET_ADR` (01) | USER2 | 0x03 | 32 bits: `KEY` (18 bits, 0x2A5C3) & word address (14 bits). Update-DR: key matches -> address taken over, loader **armed**; otherwise **disarmed**. Capture-DR: `KEY` & current address |
| `SET_DTA` (10) | USER3 | 0x22 | data words, LSB first; every 32 bits one word is written and the address incremented |
| `GET_DTA` (11) | USER4 | 0x23 | Capture-DR loads the word at the address; every 32 bits shifted out the address is incremented and the next word follows |

Address map (bits 13:12), as miriv's `memory.vhd`: `00` DMEM, `01` IMEM, `11` control register
(bit 0: 1 = run, 0 = core and devices in reset; memories keep their contents), `10` unmapped.
The host address of IMEM is 0x1000 and of the control register 0x3FFF (miriv's Tcl wrote "400"/"FFF"
into a 12-bit scan of the same 14-bit register, which is the same thing).

Load sequence (`load.tcl`, same as miriv): control = 0, DMEM, IMEM, [read back], control = 1,
then disarm (address scan without the key) and select BYPASS.

## Differences from miriv, and why
- **Bit counting instead of Update-DR** for data: one scan carries many words (256 per scan in
  `load.tcl`). A scan of exactly 32 bits behaves as in miriv.
- **Key / arming.** Vivado's hardware manager scans the USER registers itself around opening or
  closing a target (presumably its search for a debug hub; which step does it was not pinned
  down). Without protection these scans moved the address and
  wrote words: on the board DMEM words 0..3 were overwritten after the load (found because
  `powers`/`matmul`/`multiply`/`primesieve` keep strings there; `load.tcl --verify` passed, a later
  `peek.tcl` showed the damage even with the CPU held in reset). Unarmed data scans have no effect
  at all (no write, no address change), and a foreign address scan disarms.
- **DMEM is cleared by default** (the image is padded with zeros to 4096 words), where miriv had the
  optional `reset.mif`. `.bss` and stacks start clean on every load. `--no-zero` turns it off.
- **Reset on load.** Control bit 0 is synchronized into the CPU clock domain and resets the core
  and all devices (UART, timer). The regfile (RAM) and the memories are not reset; programs must not
  rely on register contents, as on miriv.
- `RUN_AT_POWERUP` (control bit 0 after configuration): '0' in the loader bitstream (nothing to run),
  '1' when a program is baked in (`make bit-baked`); the loader works on baked bitstreams too.
- With `JTAG_LOADER => false` (default of `devices`, used by the plain simulation) nothing changes:
  `ram` keeps its single-port description and `sys_res_n` is `res_n`.

## Numbers (Basys 3, Vivado 2023.2)
- Loader bitstream: timing met at 75 MHz, WNS +0.376 ns (was +0.633 ns without the loader), 8 BRAM
  tiles (true dual port), no new latches, no critical warnings. TCK constrained at 15 MHz.
- Loading: 0.1 to 0.3 s for the scans (4096 DMEM words + the program, with `--verify` about twice
  that); about 13 s wall-clock per `make load` (8 to 11 s inside the script), nearly all of it
  Vivado starting, connecting to hw_server and exiting. The plan aimed at 10 s; a Vivado session
  kept open across loads would get there, not done. A Vivado build per program took about 5 minutes.
- `fpga/basys3/hw_regress.sh`: 10/10 on one bitstream, about 4 minutes for all ten.

## Verification
- `sim/unit/jtag_mem`: address read-back, single- and multi-word writes and reads, regions, control
  bit, CPU view, foreign scans.
- `JTAG=1 sim/regress.sh`: every program loaded through the BFM with read-back; cycle counts from
  reset release are identical to the preloaded runs.
- Board: `hw_regress.sh` 10/10; reload FreeRTOS -> helloworld -> FreeRTOS with `--verify`; a baked
  bitstream (`run-baked`, md5) still starts on its own.

## Gotchas
- Any new host script must send the key with the address and should end with disarm + BYPASS.
- `make run` clears the capture when the CPU is held and waits for the capture's acknowledge
  (`uart.held.ack`) before starting the program; a fixed delay lost the first bytes under load.
- The Makefile reprograms the loader bitstream when it is newer than `build/loader/.programmed`,
  or when the FPGA does not answer with the key (power cycle, other design).
