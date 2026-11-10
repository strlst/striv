# striv: program the Basys 3 over JTAG (volatile, SRAM configuration).
#
#   vivado -mode batch -source program.tcl -tclargs <bitfile>
lassign $argv bit
if {$bit eq ""} { set bit [file dirname [info script]]/build/striv.bit }
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a35t*] 0]
current_hw_device $dev
set_property PROGRAM.FILE [file normalize $bit] $dev
program_hw_devices $dev
refresh_hw_device $dev
puts "STRIV: programmed $dev with $bit"
close_hw_target
disconnect_hw_server
close_hw_manager
