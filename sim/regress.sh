#!/usr/bin/env bash
# striv: program-level regression in GHDL (core + devices, tb_cpu).
#
#   sim/regress.sh                 all entries in sim/regress.list
#   sim/regress.sh c/helloworld    only the named programs
#   UPDATE=1 sim/regress.sh ...    (re)write golden files from the current output (review the diff!)
#
# For each program: run tb_cpu, compare output.txt with sim/golden/<prog>.txt,
# and print the cycle statistics tb_cpu reports, which serve as the timing baseline.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
BUILD="$HERE/build"
FLAGS=(--std=08 --workdir="$BUILD" -frelaxed)

make -s -C "$HERE" compile >/dev/null || exit 1

sel=("$@")
pass=0; fail=0; failed=()
while read -r prog max idle rest; do
    [[ -z "${prog:-}" || "$prog" == \#* ]] && continue
    if [ ${#sel[@]} -gt 0 ] && [[ ! " ${sel[*]} " == *" $prog "* ]]; then continue; fi
    imem="$ROOT/sw/$prog.imem.mif"; dmem="$ROOT/sw/$prog.dmem.mif"
    if [ ! -f "$imem" ] || [ ! -f "$dmem" ]; then
        echo "FAIL  $prog (missing $imem / $dmem; build sw first)"; fail=$((fail+1)); failed+=("$prog"); continue
    fi
    rdir="$BUILD/run/$prog"; mkdir -p "$rdir"
    ( cd "$rdir" && rm -f output.txt && ghdl -r "${FLAGS[@]}" tb_cpu \
        -gIMEM="$imem" -gDMEM="$dmem" -gMAX_CYCLES="$max" -gIDLE_CYCLES="$idle" ) > "$rdir/sim.log" 2>&1
    stats=$(grep -o 'striv-sim: .*' "$rdir/sim.log" | sed 's/striv-sim: //')
    gold="$HERE/golden/$prog.txt"
    if [ -n "${UPDATE:-}" ]; then
        mkdir -p "$(dirname "$gold")"; cp "$rdir/output.txt" "$gold"
        echo "UPD   $prog ($stats)"; continue
    fi
    if [ ! -f "$gold" ]; then
        echo "FAIL  $prog (no golden file $gold)"; fail=$((fail+1)); failed+=("$prog")
    elif cmp -s "$rdir/output.txt" "$gold"; then
        echo "PASS  $prog ($stats)"; pass=$((pass+1))
    else
        echo "FAIL  $prog ($stats)"; fail=$((fail+1)); failed+=("$prog")
        diff "$gold" "$rdir/output.txt" | head -10 | sed 's/^/      /'
    fi
done < "$HERE/regress.list"

echo "regress: $pass passed, $fail failed"
[ $fail -eq 0 ] || { echo "failed: ${failed[*]}"; exit 1; }
