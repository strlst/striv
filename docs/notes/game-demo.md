# Goal 5: interactive FreeRTOS game demo

Status: on the roadmap (owner, 2026-12-27), before CI. Nothing is implemented. The owner leans towards "Reactor"
(2026-12-28), not final. The work gets its own plan. Sizes and timings marked "est." are design estimates.

## What the owner wants
- A FreeRTOS multitasking program that shows FreeRTOS running on the Basys 3 with physical interaction: board controls
  in, immediate feedback on the seven-segment display (SSD) and the LEDs.
- The program reads the switches and controls the SSD and the LEDs.
- Push buttons raise interrupts that handle input state changes. The main loop inside a task is a small game loop.
- Debug output over the UART if possible.

## Device access
The request says "DMA". The working assumption is memory-mapped registers, like the UART and the timer: a few bytes of
I/O gain nothing from real DMA, which would need a second master on DMEM, and the second BRAM port already belongs to
the JTAG loader (`rtl/soc/devices.vhd`). To be confirmed by the owner.

## Game candidates (comparison of 2026-12-27)
**Recommended: "Reactor"**, whack-a-mole on the switches. Every LED sits directly above a switch.
- A lit LED is a leak; toggling the switch below it repairs it. A fast blink means it is about to expire.
- An expired leak costs a life, a wrong toggle costs points. The game speeds up and ends at 0 lives.
- SSD: two digits score, one digit lives, one digit shows a direction prompt that is answered with btnU/L/R/D.
- UART: event log.
- Tasks (est.): button ISR feeding a queue; one game task (priority 4, 20 ms frame) that alone owns the state; three
  leak tasks and a prompt task (priority 3) with their own deadlines; a log task (priority 1) for the blocking UART.
- A single loop could also run this game, and one 80-character log line (about 7 ms) would not visibly disturb a 20 ms
  frame. The benefit of FreeRTOS has to be shown on purpose, see the first proposal below.

**Runner-up: LED Pong** for two players: the LED row is the court, btnL and btnR are the paddles, the SSD shows the score.
Easiest to understand and to build, but the switches are decoration and one loop would do. Possible first milestone on
the same peripherals.

**Second opinion (2026-12-28).** A second comparison ranked twelve games before reading this one. Its first place, tied
with a Pong variant, was the core of Reactor (leaks with deadlines, repaired by the switch below). It would keep that
core and change the rest. Proposals, most valuable first, none decided:
1. **"Break it" mode.** A setting makes the game task print about 2000 characters itself (about 170 ms at 115200 baud), so
   the LEDs and the input freeze. In normal mode the low-priority log task prints the same text and the game stays smooth.
2. **Replace the direction prompt.** It draws eyes and hands away from the switches and feels bolted on. Instead the
   player chooses when to use the buttons: btnL and btnR send a coolant dot along the LEDs that extends the fuses it
   passes, btnU freezes all fuses for a moment (earned by repairs, charge shown on the decimal points), btnD starts and
   pauses.
3. **Fair difficulty.** Start with one leak of about 2.5 s and go up to four of about 1 s; never two neighbours at once or
   the switch just used; rounds of 60 to 90 s (est.).
4. **Forgive slips.** A wrong toggle costs points, never a life; ignore further edges of a switch for about 100 ms.
5. **One spawner task with a table of deadlines** instead of three leak tasks, unless they are kept for teaching.

The moving dot of Pong can be built first: it tests the new devices and becomes the coolant dot.

**Try by hand before planning:** flip the switches quickly for some minutes. If that is slow or painful, or the finger
hides the LED, Pong is the better choice. The rating of the switches is unknown.

Rejected: snake on the SSD segments (hard to read, no use for the switches), Simon (sequential, no multitasking),
reaction timer (trivial), hex number to switches race (not obvious to a bystander), bomb defusal (rules need a manual),
SSD tunnel dodger (four columns are too few).

## Dependencies
1. **Address space.** All four device slots are taken (`devices.vhd`, `iomux`). Slot `01` holds only `irqctl`, which
   ignores the rest of the address, so any write there clears the pending bit. Decode the slot further and keep
   0xFFFF4000 as it is, because existing programs use it.
2. **Interrupts.** `irqctl` has one line (btnU). It needs one pending and one enable bit per button, combined into the
   existing `ext_irq`, so no core change is expected. The Pmod JA idea (`ext-irq-pmod.md`) needs the same controller.
3. **Board I/O.** The top level and the XDC have no switches, SSD, LEDs 4 to 15, btnL, btnR or btnD. LEDs 0 to 3 show
   board status and have to be freed or moved. btnC is the reset.
4. **Debounce and SSD multiplexing.** Suggested in hardware: bouncing buttons would cause interrupt bursts, and
   multiplexing in software would need a tick of about 1 kHz (now 100 Hz).
5. **FreeRTOS configuration.** Task notifications are off, and `queue.c` is not in the build. `memcpy` in the demo's
   `util.c` returns the advanced pointer instead of `dest`; fix that before anything relies on it.
6. **Interrupt handler.** The present demo's `external_interrupt_handler` does not clear the pending bit. From reading
   the code, a btnU press should therefore re-enter it forever since D8 (not tested).
7. **Memory.** The present demo uses 10960 of 16384 bytes of IMEM and 5728 of DMEM (`_end`), without the boot stack.
   The game needs about 13 to 14 KB of IMEM (est.). `puttime` has no callers and pulls in the 64-bit division routines.
8. **Reset.** btnC does not restore `.data` and `.bss` (the BRAM keeps its contents), so the program must
   initialise its state itself.

## Testing
- GHDL: `tb_cpu` can only pulse one interrupt line once. It needs a stimulus file (cycle, buttons, switches) and a log of
  LED and SSD writes. With a fixed random seed the UART log can be compared with a golden. Simulation is slow, so use a
  faster tick and a short game.
- Board: a build that plays by itself lets `hw_regress.sh` cover the program; real play is checked by hand.

## Open decisions (owner)
1. Reactor for good? With which of the proposals above, mainly the button actions instead of the prompt?
2. Memory-mapped registers instead of real DMA?
3. Does btnC stay the reset?
4. Debounce and SSD multiplexing in hardware?
5. Where do the status signals on LEDs 0 to 3 go?
6. Design the interrupt controller for the Pmod JA lines at the same time?
7. A new program beside the present FreeRTOS demo, which keeps its goldens?
