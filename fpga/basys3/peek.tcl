# striv: read memory words over JTAG while the design runs (debug aid).
#
#   vivado -mode batch -notrace -source peek.tcl -tclargs <hex word address> [count]
#
# Loader address map: 0000.. DMEM, 1000.. IMEM, 3fff control register.
# The CPU is not stopped. Protocol: rtl/soc/jtag_mem.vhd, docs/notes/jtag-loader.md.
lassign $argv adr count
if {$adr eq ""} { puts "usage: peek.tcl <hex word address> \[count\]"; exit 2 }
if {$count eq ""} { set count 1 }
open_hw_manager
connect_hw_server -allow_non_jtag
current_hw_target [lindex [get_hw_targets] 0]
open_hw_target -jtag_mode on
run_state_hw_jtag IDLE
scan_ir_hw_jtag 6 -tdi 03
scan_dr_hw_jtag 32 -tdi [format %08x [expr {(0x2a5c3 << 14) | "0x$adr"}]]   ;# key: arms the loader
scan_ir_hw_jtag 6 -tdi 23
for {set i 0} {$i < $count} {incr i} {
    set w [format %08s [string tolower [scan_dr_hw_jtag 32 -tdi 0]]]
    puts [format "STRIV: %04x: %s" [expr {"0x$adr" + $i}] $w]
}
scan_ir_hw_jtag 6 -tdi 03
scan_dr_hw_jtag 32 -tdi 00000000   ;# no key: disarms the loader
scan_ir_hw_jtag 6 -tdi 3f
close_hw_target
disconnect_hw_server
close_hw_manager
