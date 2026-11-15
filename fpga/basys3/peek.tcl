# striv: read memory words over JTAG while the design runs (debug aid).
# One Vivado run per call; with the session: ./striv-session peek <adr> [count]
# (or "make peek ADR=.. N=..").
#
#   vivado -mode batch -notrace -source peek.tcl -tclargs <hex word address> [count]
#
# Loader address map: 0000.. DMEM, 1000.. IMEM, 3fff control register.
# The CPU is not stopped. The work is done by striv_peek in jtag_lib.tcl.
source [file join [file dirname [file normalize [info script]]] jtag_lib.tcl]

set rc [catch { striv_connect; striv_peek $argv } msg]
foreach l $striv_out { puts $l }
if {$rc} { puts "STRIV: ERROR $msg" }
striv_disconnect
exit $rc
