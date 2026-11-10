#!/usr/bin/env bash
# striv: build a sw/c program natively (64-bit host; the programs are free of int/pointer-size assumptions) on the host and print its output, which serves as an
# independent reference for sim/golden. Only for programs that don't touch
# hardware (no mtime, CSRs or interrupts).
#   sw/c/host/run_host.sh sort [more...]
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"; C="$HERE/.."
B="${TMPDIR:-/tmp}/striv-host"; mkdir -p "$B"
# util.c minus the UART-polling getchar/putchar
sed -e '/^int getchar() {/,/^}/d' -e '/^int putchar(int c) {/,/^}/d' "$C/util.c" > "$B/util_host.c"
for p in "$@"; do
    extra=(); [ "$p" = md5 ] && p=md5main && extra=("$C/md5.c")
    cc -std=gnu17 -O0 -fno-builtin -w -I"$C" -o "$B/$p" "$C/$p.c" "${extra[@]}" "$B/util_host.c" "$HERE/host_putchar.c"
    "$B/$p"
done
