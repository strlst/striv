# striv: Vivado non-project build for the Basys 3.
#
#   vivado -mode batch -source build.tcl -tclargs <outdir> <imem.mif> <dmem.mif> [clk_freq]
#
# With "-" for both memory files this is the loader bitstream: empty memories,
# CPU held in reset until fpga/basys3/load.tcl has loaded a program. With
# files, the program is baked in and starts right after configuration.
#
# Writes <outdir>/striv.bit and reports. Exits non-zero when timing fails,
# a latch is inferred, or a critical warning shows up.
set script_dir [file dirname [file normalize [info script]]]
set root       [file normalize "$script_dir/../.."]

lassign $argv outdir imem dmem clk_freq
if {$imem eq "-"} { set imem "" }
if {$dmem eq "-"} { set dmem "" }
if {$outdir eq ""} { set outdir "$script_dir/build" }
if {$clk_freq eq ""} { set clk_freq 75000000 }
set outdir [file normalize $outdir]
file mkdir $outdir

set part xc7a35tcpg236-1
set_part $part
set_param general.maxThreads 8

proc read_list {root f} {
    set fh [open "$root/$f"]
    set files {}
    foreach line [split [read $fh] "\n"] {
        set line [string trim $line]
        if {$line eq "" || [string index $line 0] eq "#"} continue
        lappend files "$root/$line"
    }
    close $fh
    return $files
}

set srcs [concat [read_list $root rtl/core.f] [read_list $root rtl/soc.f] \
                 [list "$script_dir/top_basys3.vhd"]]
read_vhdl -vhdl2008 $srcs
read_xdc "$script_dir/basys3.xdc"

set generics [list CLK_FREQ=$clk_freq]
if {$imem ne ""} { lappend generics "IMEM_FILE=\"[file normalize $imem]\"" }
if {$dmem ne ""} { lappend generics "DMEM_FILE=\"[file normalize $dmem]\"" }
if {$imem eq ""} { lappend generics "RUN_AT_POWERUP=1'b0" }

synth_design -top top_basys3 -part $part -generic $generics
write_checkpoint -force "$outdir/post_synth.dcp"
report_utilization -file "$outdir/utilization_synth.rpt"

opt_design
place_design
phys_opt_design
route_design
write_checkpoint -force "$outdir/post_route.dcp"

report_timing_summary -max_paths 10 -file "$outdir/timing_summary.rpt"
report_utilization -hierarchical -file "$outdir/utilization.rpt"
report_utilization -file "$outdir/utilization_flat.rpt"
report_drc -file "$outdir/drc.rpt"
report_methodology -file "$outdir/methodology.rpt"

write_bitstream -force "$outdir/striv.bit"

# ---- checks (the equivalent of miriv/quartus/check-warnings.sh) ----
set ok 1
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "STRIV: WNS=$wns ns WHS=$whs ns @ $clk_freq Hz"
if {$wns < 0 || $whs < 0} { puts "STRIV: ERROR timing not met"; set ok 0 }

# Known latch from the unmodified miriv core: alu.vhd 'when others => null'
# covers unused enum encodings (docs/notes/miriv-bugs.md, B1). It is allowed
# until the core is changed on purpose; any other latch fails the build.
set known_latch_pat {*/execute_inst/alu_inst/R_reg*}
set all_l   [all_latches]
set known_l [filter $all_l "NAME =~ $known_latch_pat"]
set new_l   [llength $all_l]
set new_l   [expr {$new_l - [llength $known_l]}]
puts "STRIV: latches=[llength $all_l] (known miriv alu latches=[llength $known_l], new=$new_l)"
if {$new_l > 0} { puts "STRIV: ERROR new latches inferred"; set ok 0 }

set cw [get_msg_config -count -severity {CRITICAL WARNING}]
puts "STRIV: critical_warnings=$cw"
if {$cw > 0} { puts "STRIV: ERROR critical warnings present"; set ok 0 }

set brams [llength [get_cells -hier -filter {PRIMITIVE_TYPE =~ BMEM.*.*}]]
puts "STRIV: bram_primitives=$brams"

if {!$ok} { exit 1 }
puts "STRIV: build OK -> $outdir/striv.bit"
