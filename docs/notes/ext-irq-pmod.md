# Future target: external interrupt lines on Pmod JA

Status: idea, not ranked or scheduled (added 2026-12-13). Nothing is implemented yet.

## Idea
A Renesas RA4E1 prototyping board runs a Zephyr demo that raises interrupts on demand. Its GPIOs drive
the 8 signal pins of Basys 3 Pmod JA. striv takes them as external interrupt lines, and a program
on striv reports over the UART (/dev/ttyUSB1) which line fired.

## Dependencies (striv side)
1. **More than one external line.** `rtl/soc/irqctl.vhd` latches one line and drives the core's level input `ext_irq`
   (MEIP, mcause 0x8000000b; `core-deviations.md` D8). Extend it to N lines with per-line pending and enable, and a
   claim/acknowledge register so the handler can tell which line fired. No core change is expected. The game demo adds
   the address decoding in slot `01`, an enable register and events for the buttons (`game-demo.md`); build on those.
2. **Pins.** Constraints for JA1-4, 7-10 (J1 L2 J2 G2 H1 K2 H2 G3; check against the Basys 3 master XDC),
   LVCMOS33, plus a PULLDOWN so open pins stay inactive. Each line goes through `sync`. A short glitch
   filter may be needed for flying wires. Decide what happens to `btnU`: keep it as an extra line, or OR it in.
   The MCU must use 3.3 V I/O, and the boards must share ground.
3. **Bitstream.** The loader bitstream gets rebuilt once with the new device. Programs still load over JTAG, and
   the timing and latch checks of `build.tcl` still apply.
4. **Software.** Add device addresses and a small driver (enable mask, claim, complete) in `sw/c`. The demo program
   prints the line number and a count per interrupt over the UART. Keep the handler short, because UART output
   is slow compared with an MCU burst.
5. **Simulation.** Extend `tb_cpu.vhd` beyond `EXT_IRQ_AT` to drive N lines with a schedule (several
   lines, simultaneous and back-to-back). Add a GHDL regression program with a golden output. The interrupt sweep
   (S3c) also has to run if the core's interrupt path changes.
6. **Hardware test without the MCU.** Optional: a loopback (e.g. Pmod JB outputs from a striv GPIO
   wired to JA) or a JTAG-driven test register, so `hw_regress.sh` can cover the lines without the RA4E1.
