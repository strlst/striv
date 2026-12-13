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
- Pins used: clk100 W5, btnC U18 (reset), btnU T18 (external interrupt line, into `rtl/soc/irqctl.vhd`), RsRx B18,
  RsTx A18, led[3:0] U16 E19 U19 V19.
- Programming: the loader bitstream once (`fpga/basys3/load.tcl` does it when needed), then
  programs over JTAG (`jtag-loader.md`). `fpga/basys3/program.tcl` programs any bitstream
  (Vivado hw_server, volatile). There is no flash programming yet.
- pyserial is not installed. `scripts/uart_capture.py` uses termios only.
