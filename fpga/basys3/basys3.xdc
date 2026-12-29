## striv: Basys 3 constraints (pins from the Digilent basys3 board files / master XDC)

## 100 MHz oscillator
set_property -dict { PACKAGE_PIN W5  IOSTANDARD LVCMOS33 } [get_ports clk100]
create_clock -name clk100 -period 10.000 [get_ports clk100]
# the MMCM output clock is derived automatically

## Buttons
set_property -dict { PACKAGE_PIN T18 IOSTANDARD LVCMOS33 } [get_ports btnU]
set_property -dict { PACKAGE_PIN W19 IOSTANDARD LVCMOS33 } [get_ports btnL]
set_property -dict { PACKAGE_PIN T17 IOSTANDARD LVCMOS33 } [get_ports btnR]
set_property -dict { PACKAGE_PIN U17 IOSTANDARD LVCMOS33 } [get_ports btnD]
set_property -dict { PACKAGE_PIN U18 IOSTANDARD LVCMOS33 } [get_ports btnC]

## Switches
set_property -dict { PACKAGE_PIN V17 IOSTANDARD LVCMOS33 } [get_ports sw0]
set_property -dict { PACKAGE_PIN R2  IOSTANDARD LVCMOS33 } [get_ports sw15]

## USB-UART (FT2232 channel B)
set_property -dict { PACKAGE_PIN B18 IOSTANDARD LVCMOS33 } [get_ports RsRx]
set_property -dict { PACKAGE_PIN A18 IOSTANDARD LVCMOS33 } [get_ports RsTx]

## Pmod JB: PmodOLEDrgb (Pmod pins 1, 2, 4, 7, 8, 9, 10; pin 3 is not connected on the module)
set_property -dict { PACKAGE_PIN A14 IOSTANDARD LVCMOS33 } [get_ports oled_cs_n]
set_property -dict { PACKAGE_PIN A16 IOSTANDARD LVCMOS33 } [get_ports oled_sdin]
set_property -dict { PACKAGE_PIN B16 IOSTANDARD LVCMOS33 } [get_ports oled_sclk]
set_property -dict { PACKAGE_PIN A15 IOSTANDARD LVCMOS33 } [get_ports oled_dc]
set_property -dict { PACKAGE_PIN A17 IOSTANDARD LVCMOS33 } [get_ports oled_res_n]
set_property -dict { PACKAGE_PIN C15 IOSTANDARD LVCMOS33 } [get_ports oled_vccen]
set_property -dict { PACKAGE_PIN C16 IOSTANDARD LVCMOS33 } [get_ports oled_pmoden]

## LEDs
set_property -dict { PACKAGE_PIN U16 IOSTANDARD LVCMOS33 } [get_ports {led[0]}]
set_property -dict { PACKAGE_PIN E19 IOSTANDARD LVCMOS33 } [get_ports {led[1]}]
set_property -dict { PACKAGE_PIN U19 IOSTANDARD LVCMOS33 } [get_ports {led[2]}]
set_property -dict { PACKAGE_PIN V19 IOSTANDARD LVCMOS33 } [get_ports {led[3]}]

## Asynchronous inputs: buttons, switches and UART RX pass through synchronizers.
set_false_path -from [get_ports {btnU btnL btnR btnD btnC sw0 sw15 RsRx}]
# the display's setup and hold times are 80 ns, six clock periods (rtl/soc/oled_spi.vhd)
set_false_path -to   [get_ports {RsTx led[*] oled_*}]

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
