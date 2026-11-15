#!/usr/bin/env bash
# striv: run the upstream riscv-tests (sw/riscv-tests) in GHDL.
#
#   sim/riscv_tests.sh                    all tests (rv32ui, rv32um, rv32mi)
#   sim/riscv_tests.sh rv32ui-add ...     only the named tests
#   JTAG=1 sim/riscv_tests.sh ...         load each test through the JTAG loader
#   JOBS=n sim/riscv_tests.sh ...         parallel simulations (default: all cores)
#
# A test passes when it prints "OK" on the UART (sw/riscv-tests/env/riscv_test.h).
# Expected failures are listed with their reason in sim/riscv_tests.list; an
# unexpected failure or an unexpected pass (XPASS) makes this script exit 1.
# Logs and output: sim/build/riscv-tests[-jtag]/<test>/.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
BUILD="$HERE/build"
SW="$ROOT/sw/riscv-tests"
RUN="$BUILD/riscv-tests${JTAG:+-jtag}"
MAX_CYCLES="${MAX_CYCLES:-20000}"    # the longest test needs about 1600 cycles
JOBS="${JOBS:-$(nproc)}"

make -s -C "$HERE" compile > /dev/null || exit 1
make -s -C "$SW" -j"$JOBS" > /dev/null || { echo "building sw/riscv-tests failed"; exit 1; }

if [ $# -gt 0 ]; then tests=("$@"); else mapfile -t tests < <(make -s -C "$SW" list); fi

run_one() {
    local t="$1" d="$RUN/$1" extra=()
    [ -n "${JTAG:-}" ] && extra+=(-gLOAD_VIA_JTAG=true)
    mkdir -p "$d"; cd "$d" || return
    rm -f output.txt
    ghdl -r --std=08 --workdir="$BUILD" -frelaxed tb_cpu \
        -gIMEM="$SW/build/$t.imem.mif" -gDMEM="$SW/build/$t.dmem.mif" \
        -gMAX_CYCLES="$MAX_CYCLES" -gIDLE_CYCLES=300 "${extra[@]}" > sim.log 2>&1
}
export -f run_one; export RUN BUILD SW MAX_CYCLES JTAG

for t in "${tests[@]}"; do
    [ -f "$SW/build/$t.imem.mif" ] || { echo "unknown test $t (see: make -C sw/riscv-tests list)"; exit 1; }
done
printf '%s\n' "${tests[@]}" | xargs -P "$JOBS" -I{} bash -c 'run_one {}'

pass=0; xfail=0; bad=0; badlist=()
for t in "${tests[@]}"; do
    out="$(tr -d '\r' < "$RUN/$t/output.txt" 2> /dev/null | head -1)"
    cyc="$(grep -o 'last_uart_cycle=[0-9]*' "$RUN/$t/sim.log" | head -1)"
    reason="$(awk -v t="$t" '$1 == t && $2 == "xfail" { $1 = $2 = ""; sub(/^ +/, ""); print }' "$HERE/riscv_tests.list")"
    case "$out" in
        OK)      res=pass ;;
        FAIL\ *) v=$((16#${out#FAIL }))
                 if [ $v = 1337 ]; then res="unexpected trap"; else res="test $((v >> 1)) failed"; fi ;;
        *)       res="no result (hang)" ;;
    esac
    if [ "$res" = pass ] && [ -z "$reason" ]; then
        pass=$((pass + 1)); echo "PASS  $t ($cyc)"
    elif [ "$res" != pass ] && [ -n "$reason" ]; then
        xfail=$((xfail + 1)); echo "XFAIL $t ($res; $reason)"
    elif [ "$res" = pass ]; then
        bad=$((bad + 1)); badlist+=("$t"); echo "XPASS $t (passes, but sim/riscv_tests.list expects: $reason)"
    else
        bad=$((bad + 1)); badlist+=("$t"); echo "FAIL  $t ($res; log: $RUN/$t/sim.log)"
    fi
done
echo "riscv-tests: $pass passed, $xfail expected failures, $bad unexpected"
[ $bad -eq 0 ] || { echo "unexpected: ${badlist[*]}"; exit 1; }
