# Hardware: Digilent Basys 3

- FPGA: XC7A35T-1CPG236C. Vivado part `xc7a35tcpg236-1`; board files at
  `/media/programs/xilinx/Vivado/2023.2/data/boards/board_files/basys3/C.0`.
- USB: one FT2232 (0403:6010, "Digilent USB Device", serial 210183B462A3).
  - interface 0 is JTAG (`/dev/ttyUSB0` when ftdi_sio is bound; hw_server uses it)
  - interface 1 is the UART: `/dev/ttyUSB1`, or by id:
    `/dev/serial/by-id/usb-Digilent_Digilent_USB_Device_210183B462A3-if01-port0`
  - the ttys are `crw-rw-rw-`; the udev rules are installed
  - UART settings: 115200 8N1, no flow control. Manual terminal: `minicom -D /dev/ttyUSB1 -b 115200`
    (SKILLS.md S7c); only one program may read the port at a time
- Pins used: clk100 W5, RsRx B18, RsTx A18, led[3:0] U16 E19 U19 V19, buttons btnU T18, btnL W19, btnR T17, btnD U17,
  btnC U18, switches SW0 V17 and SW15 R2; Pmod JB for the PmodOLEDrgb (`game-demo.md`).
- Buttons and SW0 are debounced (10 ms) and go to `rtl/soc/irqctl.vhd`, whose header lists the registers. btnU is also its
  external interrupt line. Every move of SW15, up or down, resets CPU and devices; the memories keep their contents.
- Programming: the loader bitstream once (`fpga/basys3/load.tcl` does it when needed), then
  programs over JTAG (`jtag-loader.md`). `fpga/basys3/program.tcl` programs any bitstream
  (Vivado hw_server, volatile). There is no flash programming yet.
- pyserial is not installed. `scripts/uart_capture.py` uses termios only.

## Current loader bitstream (update after every RTL change)
2026-12-29 (with the display), 75 MHz: WNS +0.532 ns, WHS +0.036 ns, 0 latches; 3208 LUT, 1747 FF, 10 BRAM tiles. The worst path is in the multiplier. The margin is thin.

## Reading the timing slack (WNS)
- The worst path is inside the multiplier array (`muldiv2`), which has to settle within one clock cycle, so the routed WNS
  mostly reflects how well that block happened to be placed. Any netlist change, however unrelated, moves it. (A multiplication
  as a whole spends 3 cycles in EX, 2 of them stalls: operand registers, array, result.)
- Measured 2026-12-27 with 24 default-flow builds each, before and after D9, with small neutral changes to the placer
  input: before, mean 0.565 ns (0.219 to 0.778); after, mean 0.548 ns (0.108 to 0.850). The difference is within the
  noise, and the worst path was in the multiplier in every build.
- A single routed WNS therefore cannot show a change smaller than about 0.3 to 0.4 ns. Compare the post-synthesis WNS
  (0.814 ns both before and after D9; 0.588 ns since D12) or several builds.
- A build that misses timing stops with an error in `build.tcl`. If margin becomes a problem, try another place
  directive first; a register stage (extra wait state) in the multiplier would be a core change with its own plan.
