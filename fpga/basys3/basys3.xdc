## striv: Basys 3 constraints (pins from the Digilent basys3 board files / master XDC)

## 100 MHz oscillator
set_property -dict { PACKAGE_PIN W5  IOSTANDARD LVCMOS33 } [get_ports clk100]
create_clock -name clk100 -period 10.000 [get_ports clk100]
# the MMCM output clock is derived automatically

## Buttons
set_property -dict { PACKAGE_PIN U18 IOSTANDARD LVCMOS33 } [get_ports btnC]
set_property -dict { PACKAGE_PIN T18 IOSTANDARD LVCMOS33 } [get_ports btnU]

## USB-UART (FT2232 channel B)
set_property -dict { PACKAGE_PIN B18 IOSTANDARD LVCMOS33 } [get_ports RsRx]
set_property -dict { PACKAGE_PIN A18 IOSTANDARD LVCMOS33 } [get_ports RsTx]

## LEDs
set_property -dict { PACKAGE_PIN U16 IOSTANDARD LVCMOS33 } [get_ports {led[0]}]
set_property -dict { PACKAGE_PIN E19 IOSTANDARD LVCMOS33 } [get_ports {led[1]}]
set_property -dict { PACKAGE_PIN U19 IOSTANDARD LVCMOS33 } [get_ports {led[2]}]
set_property -dict { PACKAGE_PIN V19 IOSTANDARD LVCMOS33 } [get_ports {led[3]}]

## Asynchronous inputs: buttons and UART RX pass through synchronizers;
## btnC drives the asynchronous reset assertion of the reset synchronizer.
set_false_path -from [get_ports {btnC btnU RsRx}]
set_false_path -to   [get_ports {RsTx led[*]}]

## JTAG loader: TCK comes from the FPGA's TAP (BSCANE2). The cable runs at
## 15 MHz at most. The loader logic and the second RAM ports are in this clock
## domain; the only signal that crosses into the CPU clock domain is the run
## bit, through a two-stage synchronizer (rtl/soc/devices.vhd).
create_clock -name jtag_tck -period 66.667 [get_pins bscan_adr/TCK]
set_clock_groups -asynchronous -group [get_clocks jtag_tck] \
    -group [get_clocks -include_generated_clocks clk100]

## Bitstream / configuration
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
