# Goal 5: falling-blocks game on FreeRTOS with the PmodOLEDrgb

Status: plan approved by the owner on 2026-12-29, implementation in steps (table at the end). Values marked "est." are
estimates. This replaces the earlier plan for a game on the switches, LEDs and seven-segment display ("Reactor"), which
the owner cancelled; it is in the git history of this file.

## Purpose and scope
A small game on a Digilent PmodOLEDrgb (96x64 RGB OLED, SSD1331 controller, SPI), played with the five push buttons. It
shows FreeRTOS running with physical input and immediate visible feedback. No change in `rtl/core`. No IP core: Digilent's
PmodOLEDrgb IP needs an AXI bus (two slaves), and the block needed here is smaller.

| Topic | Decision (owner, 2026-12-29) |
|---|---|
| Game | falling blocks: 7 pieces in shuffled sets of 7, next piece, soft and hard drop, rotation with a one-cell wall nudge, score, lines, level, restart |
| System | FreeRTOS, a new program beside the present demo, which keeps its goldens |
| Drawing | framebuffer in FPGA block RAM, 8-bit colour, sent over SPI by hardware |
| Layout | portrait, 64x96, the board is turned by 90 degrees; field of 10x20 cells of 4 pixels |
| Port | JB; JA stays free for `ext-irq-pmod.md` |
| Input | the 5 buttons raise interrupts; SW0 up is pause. The LEDs and the seven-segment display are not used by the game |
| Reset | btnC becomes a game button. Any edge of SW15 resets; its position does not matter |
| Power-off | before the load script programs a new bitstream it holds the CPU and waits until the display has powered down |
| Test | a second build plays itself with a fixed seed and logs to the UART; checked in GHDL and on the board |

The board is turned counter-clockwise: display on top, buttons below. btnR = rotate, btnU = left, btnD = right, btnL = soft
drop, btnC = hard drop.

## Module: pinout
Valid for **rev B** of the module. Digilent's manual, schematic and HDL agree on the signals; the Basys 3 manual, the master
XDC and Vivado's board files agree on the FPGA pins. All are LVCMOS33 with 200 ohm in series on the Basys 3.

| Pmod pin | Signal | FPGA pin (JB) | Notes |
|---|---|---|---|
| 1 | CS# | A14 | pull-up on the module |
| 2 | SDIN | A16 | |
| 3 | not connected | B15 | there is no data line back, the display is write-only |
| 4 | SCLK | B16 | |
| 5, 11 | GND | | |
| 6, 12 | VCC 3.3 V | | never 5 V: the controller's absolute maximum is 4 V |
| 7 | D/C# | A15 | low for commands **and their parameters**, high for pixel data |
| 8 | RES# | A17 | pull-up on the module |
| 9 | VCCEN | C15 | enables the 14 V panel supply; pull-down on the module |
| 10 | PMODEN | C16 | logic power (switches the display's ground); pull-down on the module |

Looking into the socket, the upper row is pins 6 to 1 from left to right, the lower row 12 to 7. Inserting the module one
column off can reverse its supply. The Basys 3 disables the FPGA's pull-ups during configuration (schematic rev D.1), so
the module's own resistors keep the display off while the FPGA is not configured.

## Module: protocol
- SPI mode 3, MSB first, clock period at least 150 ns. 75 MHz / 12 = 6.25 MHz (160 ns); a divider of 11 is too fast.
  A frame in 8-bit colour (6144 bytes) takes 7.9 ms.
- CS# setup 75 ns and hold 60 ns; data and D/C# setup and hold 40 ns. D/C# is sampled with the last bit of a byte.
- Power on: PMODEN = 1, wait 20 ms; RES# low for 1 ms, then high for 2 ms; initialization; first picture; VCCEN = 1, wait
  100 ms; command AF; wait 100 ms. The Digilent code waits only 25 ms after VCCEN, the panel datasheet asks for 100 ms.
- Power off: command AE; VCCEN = 0; wait 400 ms; PMODEN = 0. The panel maker does not guarantee the display after a
  sudden power loss in operation. Digilent's `OLEDrgb_end()` stops the SPI before it sends AE; do not copy it.
- Initialization, Digilent's list with the format byte 32 (256 colours, RRRGGGBB) instead of 72 (65536 colours):
  `FD 12, AE, A0 32, A1 00, A2 00, A4, A8 3F, AD 8E, B0 0B, B1 31, B3 F0, 8A 64 8B 78 8C 64, BB 3A, BE 3E, 87 06, 81 91,
  82 50, 83 7D, 2E`, then the window `15 00 5F, 75 00 3F`. Keep contrast and current at these values: no source states a
  safe maximum. After the last pixel the write position returns to the start, so further frames need no address command.
- Orientation and colour order are right on the owner's module (test pattern `c/oledtest`).
- The panel refreshes at about 107 Hz. There is no tearing signal.
- Burn-in: static bright pictures can leave an after-image. Dark background, and the display goes off after 3 minutes
  without input on the title, pause and game-over screens.

## Registers (data address slot `01`)
Buttons and switches: header of `rtl/soc/irqctl.vhd` (from 0xFFFF4000). Display and framebuffer: header of
`rtl/soc/oled.vhd` (0xFFFF4020, 0xFFFF4024, from 0xFFFF6000).

## Design rules
- Hardware runs the power and initialization sequences, so a program error cannot break their order. Only the loss of the
  clock resets the sequencer. A reset or a program load clears the "on" bit, and the display powers down in order. Each
  reset therefore blanks it for about 0.7 s (est.).
- The load scripts hold the CPU and wait 0.6 s before they program a bitstream over a running striv. Hardware cannot protect
  the display when the board is switched off or programmed with another tool: run `make -C fpga/basys3 oled-off` first.
- The program changes the framebuffer only while no frame is being sent.
- The interrupt handler clears its events and puts them in a queue. The game task (20 ms frame) alone owns the game state; a
  low-priority log task prints to the slow UART, so the output never delays the game.
- The game logic is plain C without hardware or OS calls, so it can also be tested on the host.
- `memcpy` in the present demo's `util.c` returns the advanced pointer instead of `dest`; the new program needs a correct one.
- A reset does not restore `.data` and `.bss` (the BRAM keeps its contents), so the program sets up its state itself.
- The self-playing build does not wait between frames: GHDL runs about 4000 cycles per second, and a 20 ms frame has 60000.
- Memory: IMEM 12.4 of 16 KB, DMEM 4.7 KB with the stacks (`make` prints it). `blocks.ld` stops the build on an overflow,
  and on initialised writable data, which a reset would not restore.

## Before the module is plugged in for the first time (board off while plugging)
1. The module is rev B; its pin 1, VCC and GND labels match the table; VCC and GND are not shorted.
2. With the new bitstream and without the module, JB pins 9 and 10 stay low during configuration and until a program turns
   the display on.
3. Both pin rows are fully seated, not shifted by one column.

## Steps (one commit each, after the owner's OK)
All steps go to the branch `game`; the owner reviews the branch before it is merged into `master`.

| Step | Content | State |
|---|---|---|
| 1 | debounced buttons, input events, reset by SW15 | done, `status.md` 2026-12-29 |
| 2 | display hardware, simulation model of the SSD1331, load script, test pattern | done, `status.md` 2026-12-29 |
| 3 | game logic and drawing, with a host test | done, `status.md` 2026-12-29 |
| 4 | FreeRTOS program, self-playing build, regressions | done, `status.md` 2026-12-29 |

## Sources
- PmodOLEDrgb: Digilent reference manual and schematic rev B.0 (`digilent.com/reference/pmod/pmodoledrgb`), code in
  `github.com/Digilent/vivado-library`, `ip/Pmods/pmodOLEDrgb_v1_0` (MIT)
- Solomon Systech SSD1331 datasheet rev 1.2; panel datasheet UG-9664HDDAG01
- Basys 3 reference manual and schematic rev D.1; `Basys-3-Master.xdc` in `github.com/Digilent/digilent-xdc`
