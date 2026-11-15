# striv: load a program into the running FPGA over JTAG, no re-synthesis.
# One Vivado run per load (about 13 s, nearly all of it Vivado starting).
# The normal way is the session, which keeps Vivado open: ./striv-session load ...
# (same arguments), used by "make load" / "make run".
#
#   vivado -mode batch -notrace -source load.tcl -tclargs <dmem.mif> <imem.mif> [options]
#
#   --bit <file>      loader bitstream: programmed first when the FPGA does not
#                     answer as a loader (after power-up, or another design)
#   --force-program   program --bit in any case (e.g. the bitstream was rebuilt)
#   --no-zero         write only the words of dmem.mif; by default the rest of
#                     DMEM is cleared (miriv's reset.mif), so .bss and the
#                     stacks start clean
#   --verify          read both memories back and compare
#   --hold            leave the CPU in reset afterwards (don't start the program)
#   --held-file <f>   create <f> once the CPU is held in reset (the UART is quiet from
#                     here on), then wait until <f>.ack exists (scripts/uart_capture.py
#                     creates it when it has dropped the old output; 5 s at most)
#   --done-file <f>   create <f> once the program has been started
#
# The work is done by striv_load in jtag_lib.tcl.
source [file join [file dirname [file normalize [info script]]] jtag_lib.tcl]

set rc [catch { striv_connect; striv_load $argv } msg]
foreach l $striv_out { puts $l }
if {$rc} { puts "STRIV: ERROR $msg" }
striv_disconnect
exit $rc
