# Future target: external interrupt lines on Pmod JA

Status: idea, not ranked or scheduled (added 2026-12-13). Nothing is implemented yet.

## Idea
A Renesas RA4E1 prototyping board runs a Zephyr demo that raises interrupts on demand. Its GPIOs drive
the 8 signal pins of Basys 3 Pmod JA. striv takes them as external interrupt lines, and a program
on striv reports over the UART (/dev/ttyUSB1) which line fired.

## Dependencies (striv side)
1. **More than one external line.** The core has a single `ext_irq` (MEIP, mcause 0x8000000b). Keep
   the core as it is and add a small interrupt controller in `rtl/soc` that combines N lines into `ext_irq`.
   It needs per-line pending (latched), enable, and a claim/acknowledge register so the handler can tell
   which line fired. It goes in the free CPU data slot `01` (address bits [13:12]).
2. **Edge vs. level semantics.** `clint.vhd` only reacts to a rising edge of `ext_irq` and makes a one-cycle
   pulse out of it. While the controller keeps `ext_irq` high because more lines are pending, the next interrupt is
   lost. So the controller must drop `ext_irq` after a claim and raise it again. Alternatively, the core
   could take MEIP as a level, but that is a core change and needs owner review.
3. **B15** (an interrupt pulse is lost during a flush or stall) must be resolved first. Otherwise MCU
   interrupts get dropped now and then, and the demo can't be told apart from a bug.
4. **Pins.** Constraints for JA1-4, 7-10 (J1 L2 J2 G2 H1 K2 H2 G3; check against the Basys 3 master XDC),
   LVCMOS33, plus a PULLDOWN so open pins stay inactive. Each line goes through `sync`. A short glitch
   filter may be needed for flying wires. Decide what happens to `btnU`: keep it as an extra line, or OR it in.
   The MCU must use 3.3 V I/O, and the boards must share ground.
5. **Bitstream.** The loader bitstream gets rebuilt once with the new device. Programs still load over JTAG, and
   the timing and latch checks of `build.tcl` still apply.
6. **Software.** Add device addresses and a small driver (enable mask, claim, complete) in `sw/c`. The demo program
   prints the line number and a count per interrupt over the UART. Keep the handler short, because UART output
   is slow compared with an MCU burst.
7. **Simulation.** Extend `tb_cpu.vhd` beyond `EXT_IRQ_AT` to drive N lines with a schedule (several
   lines, simultaneous and back-to-back). Add a GHDL regression program with a golden output. The interrupt sweep
   (S3c) also has to run if the core's interrupt path changes.
8. **Hardware test without the MCU.** Optional: a loopback (e.g. Pmod JB outputs from a striv GPIO
   wired to JA) or a JTAG-driven test register, so `hw_regress.sh` can cover the lines without the RA4E1.
