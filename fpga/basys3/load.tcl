# striv: load a program into the running FPGA over JTAG, no re-synthesis.
# The counterpart of miriv/quartus/bootloader.tcl.
#
#   vivado -mode batch -source load.tcl -tclargs <dmem.mif> <imem.mif> [options]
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
# Sequence, as in miriv: control = 0 (CPU in reset), DMEM, IMEM, control = 1.
# The protocol is described in rtl/soc/jtag_mem.vhd and docs/notes/jtag-loader.md.
set t_start [clock milliseconds]

set dmem ""; set imem ""; set bit ""
set force 0; set zero 1; set verify 0; set hold 0; set held_file ""; set done_file ""
for {set i 0} {$i < [llength $argv]} {incr i} {
    set a [lindex $argv $i]
    switch -- $a {
        --bit           { set bit [lindex $argv [incr i]] }
        --force-program { set force 1 }
        --no-zero       { set zero 0 }
        --verify        { set verify 1 }
        --hold          { set hold 1 }
        --held-file     { set held_file [lindex $argv [incr i]] }
        --done-file     { set done_file [lindex $argv [incr i]] }
        default {
            if {$dmem eq ""} { set dmem $a } elseif {$imem eq ""} { set imem $a } else {
                puts "STRIV: ERROR unexpected argument $a"; exit 2
            }
        }
    }
}
if {$imem eq ""} {
    puts "usage: load.tcl <dmem.mif> <imem.mif> \[--bit f\] \[--force-program\] \[--no-zero\] \[--verify\] \[--hold\]"
    exit 2
}

# 7-series TAP: 6-bit IR
set IR_LEN  6
set IR_ADR  03 ;# USER2
set IR_WR   22 ;# USER3
set IR_RD   23 ;# USER4
set IR_BYPASS 3f
set KEY      0x2a5c3 ;# arms the loader: address scan word = KEY << 14 | address
set ADR_DMEM 0x0000
set ADR_IMEM 0x1000
set ADR_CTRL 0x3fff
set MEM_WORDS 4096  ;# words per memory (miriv: dmem_limit / imem_limit)
set CHUNK 256       ;# words per scan

proc fail {msg} { puts "STRIV: ERROR $msg"; catch {close_hw_target}; exit 1 }

# one 32-bit hex word per line, in memory byte order
proc read_mif {fname limit} {
    set fh [open $fname r]
    set words {}
    foreach line [split [read $fh] "\n"] {
        set line [string trim $line]
        if {$line eq ""} continue
        if {![regexp {^[0-9a-fA-F]{1,8}$} $line]} { fail "$fname: bad line '$line'" }
        lappend words [format %08s [string tolower $line]]
    }
    close $fh
    if {[llength $words] > $limit} { fail "$fname: [llength $words] words, the memory holds $limit" }
    return $words
}

# Scans. The first bit shifted is the least significant one, so the first
# word of a scan is the rightmost in the hex string.
# Set the address and arm the loader. Returns what the register held:
# (KEY << 14 | previous address) as 8 hex digits, if a loader is there.
proc set_adr {adr} {
    scan_ir_hw_jtag $::IR_LEN -tdi $::IR_ADR
    set tdo [scan_dr_hw_jtag 32 -tdi [format %08x [expr {($::KEY << 14) | $adr}]]]
    return [format %08s [string tolower $tdo]]
}

proc write_words {adr words} {
    set_adr $adr
    scan_ir_hw_jtag $::IR_LEN -tdi $::IR_WR
    set n [llength $words]
    for {set i 0} {$i < $n} {incr i $::CHUNK} {
        set part [lrange $words $i [expr {$i + $::CHUNK - 1}]]
        scan_dr_hw_jtag [expr {32 * [llength $part]}] -tdi [join [lreverse $part] ""]
    }
}

proc read_words {adr n} {
    set_adr $adr
    scan_ir_hw_jtag $::IR_LEN -tdi $::IR_RD
    set words {}
    for {set i 0} {$i < $n} {incr i $::CHUNK} {
        set c [expr {min($::CHUNK, $n - $i)}]
        set tdo [string tolower [scan_dr_hw_jtag [expr {32 * $c}] -tdi 0]]
        set tdo [format %0[expr {8 * $c}]s $tdo]
        for {set k [expr {$c - 1}]} {$k >= 0} {incr k -1} {
            lappend words [string range $tdo [expr {8 * $k}] [expr {8 * $k + 7}]]
        }
    }
    return $words
}

proc write_ctrl {val} { write_words $::ADR_CTRL [list $val] }

# Leave the loader inert: Vivado scans the USER registers itself around
# opening or closing a target (seen on the board: DMEM words overwritten).
# An address scan without the key disarms the loader; as in miriv's script,
# end with BYPASS.
proc park {} {
    scan_ir_hw_jtag $::IR_LEN -tdi $::IR_ADR
    scan_dr_hw_jtag 32 -tdi 00000000
    scan_ir_hw_jtag $::IR_LEN -tdi $::IR_BYPASS
}

# The address register answers with the key and the address set before.
# Any other design (or none) does not.
proc loader_present {} {
    set_adr 0x2a5c
    set a [set_adr 0x1593]
    set b [set_adr 0x0000]
    return [expr {$a eq [format %08x [expr {($::KEY << 14) | 0x2a5c}]]
               && $b eq [format %08x [expr {($::KEY << 14) | 0x1593}]]}]
}

proc verify_mem {name adr words} {
    set got [read_words $adr [llength $words]]
    set i 0
    foreach w $words g $got {
        if {$w ne $g} { fail "$name read-back mismatch at word $i: wrote $w, read $g" }
        incr i
    }
    puts "STRIV: $name verified ([llength $words] words)"
}

proc touch {f} { if {$f ne ""} { close [open $f w] } }

set dwords [read_mif $dmem $MEM_WORDS]
set iwords [read_mif $imem $MEM_WORDS]
set dfile_words [llength $dwords]
if {$zero} {
    while {[llength $dwords] < $MEM_WORDS} { lappend dwords 00000000 }
}

open_hw_manager
connect_hw_server -allow_non_jtag
set tgt [lindex [get_hw_targets] 0]
if {$tgt eq ""} { fail "no JTAG target found (board connected and powered?)" }
current_hw_target $tgt

proc program_bit {bit} {
    open_hw_target
    set dev [lindex [get_hw_devices xc7a35t*] 0]
    current_hw_device $dev
    set_property PROGRAM.FILE [file normalize $bit] $dev
    program_hw_devices $dev
    close_hw_target
    puts "STRIV: programmed $dev with $bit"
}

if {$force} {
    if {$bit eq ""} { fail "--force-program needs --bit" }
    program_bit $bit
}
open_hw_target -jtag_mode on
run_state_hw_jtag IDLE
if {![loader_present]} {
    if {$bit eq "" || $force} { fail "the FPGA does not answer as a striv loader (program the loader bitstream: make loader-bit program-loader)" }
    close_hw_target
    program_bit $bit
    open_hw_target -jtag_mode on
    run_state_hw_jtag IDLE
    if {![loader_present]} { fail "the FPGA does not answer as a striv loader after programming $bit" }
}

set t_load [clock milliseconds]
write_ctrl 00000000
after 100   ;# let the USB-UART bridge deliver what the old program still sent
if {$held_file ne ""} {
    file delete "$held_file.ack"
    touch $held_file
    for {set i 0} {$i < 100 && ![file exists "$held_file.ack"]} {incr i} { after 50 }
    if {$i == 100} { puts "STRIV: WARNING no answer from the UART capture ($held_file.ack)" }
}
write_words $ADR_DMEM $dwords
write_words $ADR_IMEM $iwords
if {$verify} {
    verify_mem dmem $ADR_DMEM $dwords
    verify_mem imem $ADR_IMEM $iwords
}
if {!$hold} { write_ctrl 00000001 }
park
touch $done_file
set t_end [clock milliseconds]
close_hw_target
disconnect_hw_server
close_hw_manager

puts [format "STRIV: loaded dmem %d words%s, imem %d words in %.1f s (%.1f s with Vivado startup)%s" \
    $dfile_words [expr {$zero ? " (+ cleared to $MEM_WORDS)" : ""}] [llength $iwords] \
    [expr {($t_end - $t_load) / 1000.0}] [expr {($t_end - $t_start) / 1000.0}] \
    [expr {$hold ? ", CPU held in reset" : ", CPU started"}]]
