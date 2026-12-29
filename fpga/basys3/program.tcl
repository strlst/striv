# striv: program the Basys 3 over JTAG (volatile, SRAM configuration).
#
#   vivado -mode batch -source program.tcl -tclargs <bitfile>
lassign $argv bit
if {$bit eq ""} { set bit [file dirname [info script]]/build/striv.bit }
source [file join [file dirname [file normalize [info script]]] jtag_lib.tcl]

set rc [catch { striv_connect; program_bit $bit } msg]
foreach l $striv_out { puts $l }
if {$rc} { puts "STRIV: ERROR $msg" }
striv_disconnect
exit $rc
