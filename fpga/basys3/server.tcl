# striv: loader session. A Vivado process that stays open and serves load /
# peek requests, so a load costs the JTAG scans (a fraction of a second)
# and not a Vivado start (about 13 s). Started and talked to by ./striv-session.
#
#   vivado -mode batch -notrace -source server.tcl -tclargs <session dir> [idle seconds]
#
# Session dir:
#   cmd.fifo     named pipe, one request per line: a Tcl list
#                  <reply file> <command> <args...>
#                commands: load <args as load.tcl>, peek <adr> [n], off, ping, quit
#   server.pid   pid of this process, present while it serves
# Reply file: the "STRIV:" lines of the command, then "STRIV-RC: <0|1>".
# It is written under a temporary name and renamed, so it is complete when it appears.
#
# Only Vivado and the hw_server connection are kept; the JTAG target is opened
# for each request and closed again, so other tools can use the cable in between.
# The session ends on "quit" or after <idle seconds> without a request
# (default 3600; 0 = never).
source [file join [file dirname [file normalize [info script]]] jtag_lib.tcl]

lassign $argv dir idle
if {$dir eq ""} { puts "usage: server.tcl <session dir> \[idle seconds\]"; exit 2 }
if {$idle eq ""} { set idle 3600 }
set fifo [file join $dir cmd.fifo]
set pidfile [file join $dir server.pid]

proc log {msg} { puts "[clock format [clock seconds] -format %H:%M:%S] $msg"; flush stdout }

proc reply {file rc} {
    set fh [open "$file.tmp" w]
    foreach l $::striv_out { puts $fh $l }
    puts $fh "STRIV-RC: $rc"
    close $fh
    file rename -force "$file.tmp" $file
}

# run one command; on failure reconnect to hw_server and try once more
# (covers a board that was unplugged or power-cycled since the last request)
proc run_cmd {cmd args} {
    for {set attempt 1} {1} {incr attempt} {
        set ::striv_out {}
        if {![catch { striv_$cmd $args } msg]} { return 0 }
        catch {close_hw_target}
        # a second try makes no sense for errors in the request itself
        if {$attempt == 2 || [regexp {^(usage|unexpected argument|.*: bad line|.*words, the memory holds|.*read-back mismatch|--force-program needs)} $msg]
            || [string match "couldn't open*" $msg]} {
            lappend ::striv_out "STRIV: ERROR $msg"
            return 1
        }
        log "error ($msg), reconnecting"
        if {[catch { striv_reconnect } msg2]} {
            lappend ::striv_out "STRIV: ERROR $msg" "STRIV: ERROR reconnect failed: $msg2"
            return 1
        }
    }
}

striv_connect
set ch [open $fifo {RDWR NONBLOCK}]
fconfigure $ch -blocking 0 -buffering line
set fh [open $pidfile w]; puts $fh [pid]; close $fh
log "striv loader session ready (pid [pid], idle limit $idle s)"

set last [clock seconds]
set running 1
while {$running} {
    if {[gets $ch line] < 0} {
        if {$idle > 0 && [clock seconds] - $last >= $idle} { log "idle for $idle s, ending"; break }
        after 20
        continue
    }
    set last [clock seconds]
    if {[catch { set rfile [lindex $line 0]; set cmd [lindex $line 1]; set cargs [lrange $line 2 end] }] || $rfile eq ""} {
        log "bad request: $line"
        continue
    }
    set t0 [clock milliseconds]
    set striv_out {}
    switch -- $cmd {
        load - peek - off { set rc [run_cmd $cmd {*}$cargs] }
        ping        { set rc 0; lappend striv_out "STRIV: session alive (pid [pid])" }
        quit        { set rc 0; lappend striv_out "STRIV: session ended"; set running 0 }
        default     { set rc 1; lappend striv_out "STRIV: ERROR unknown command '$cmd'" }
    }
    catch { reply $rfile $rc }
    log "$cmd rc=$rc [expr {[clock milliseconds] - $t0}] ms"
}

close $ch
file delete $pidfile
striv_disconnect
exit 0
