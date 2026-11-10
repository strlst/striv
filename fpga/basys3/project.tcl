# striv: generate a Vivado GUI project (.xpr) for the Basys 3 from the same sources.
#
#   vivado -mode batch -source project.tcl -tclargs <projdir> <imem.mif> <dmem.mif>
#   vivado <projdir>/striv.xpr
set script_dir [file dirname [file normalize [info script]]]
set root       [file normalize "$script_dir/../.."]
lassign $argv projdir imem dmem
if {$projdir eq ""} { set projdir "$script_dir/project" }

create_project -force striv $projdir -part xc7a35tcpg236-1
catch { set_property board_part digilentinc.com:basys3:part0:1.2 [current_project] }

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
add_files -norecurse $srcs
set_property file_type {VHDL 2008} [get_files $srcs]
add_files -fileset constrs_1 -norecurse "$script_dir/basys3.xdc"

set simsrcs [concat [read_list $root rtl/sim.f] [list "$root/sim/tb/tb_cpu.vhd"]]
add_files -fileset sim_1 -norecurse $simsrcs
set_property file_type {VHDL 2008} [get_files $simsrcs]
set_property top tb_cpu [get_filesets sim_1]

set_property top top_basys3 [current_fileset]
set generics {}
if {$imem ne ""} { lappend generics "IMEM_FILE=\"[file normalize $imem]\"" }
if {$dmem ne ""} { lappend generics "DMEM_FILE=\"[file normalize $dmem]\"" }
if {[llength $generics]} { set_property generic $generics [current_fileset] }
puts "STRIV: project written to $projdir/striv.xpr"
