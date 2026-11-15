#!/usr/bin/env bash
# striv: run the upstream riscv-tests (sw/riscv-tests) on the board. Each test
# is loaded over JTAG into the loader bitstream and reports on the UART.
#
#   fpga/basys3/hw_riscv_tests.sh                  all tests (rv32ui, rv32um, rv32mi)
#   fpga/basys3/hw_riscv_tests.sh rv32ui-add ...   only the named tests
#
# Same pass criterion ("OK") and the same list of expected failures as in
# simulation (sim/riscv_tests.sh, sim/riscv_tests.list). /dev/ttyUSB1 must be
# free (no terminal program open on it). About one second per test.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SW="$ROOT/sw/riscv-tests"
WAIT="${WAIT:-3}"    # s to wait for a result; only tests that hang take this long

make -s -C "$SW" -j"$(nproc)" > /dev/null || { echo "building sw/riscv-tests failed"; exit 1; }
make -s -C "$HERE" loader-bit > /dev/null 2>&1 || { echo "loader bitstream failed"; exit 1; }
make -s -C "$HERE" session-start > /dev/null 2>&1 || { echo "loader session did not start"; exit 1; }

if [ $# -gt 0 ]; then tests=("$@"); else mapfile -t tests < <(make -s -C "$SW" list); fi

pass=0; xfail=0; bad=0; badlist=()
for t in "${tests[@]}"; do
    [ -f "$SW/build/$t.imem.mif" ] || { echo "unknown test $t (see: make -C sw/riscv-tests list)"; exit 1; }
    make -s -C "$HERE" run PROG="riscv-tests/build/$t" IDLE=0.3 TIMEOUT="$WAIT" > /dev/null 2>&1
    out="$(tr -d '\r' < "$HERE/build/riscv-tests/build/$t/uart.txt" 2> /dev/null | head -1)"
    reason="$(awk -v t="$t" '$1 == t && $2 == "xfail" { $1 = $2 = ""; sub(/^ +/, ""); print }' "$ROOT/sim/riscv_tests.list")"
    case "$out" in
        OK)      res=pass ;;
        FAIL\ *) v=$((16#${out#FAIL }))
                 if [ $v = 1337 ]; then res="unexpected trap"; else res="test $((v >> 1)) failed"; fi ;;
        *)       res="no result (hang)" ;;
    esac
    if [ "$res" = pass ] && [ -z "$reason" ]; then
        pass=$((pass + 1)); echo "PASS  $t"
    elif [ "$res" != pass ] && [ -n "$reason" ]; then
        xfail=$((xfail + 1)); echo "XFAIL $t ($res; $reason)"
    elif [ "$res" = pass ]; then
        bad=$((bad + 1)); badlist+=("$t"); echo "XPASS $t (passes, but sim/riscv_tests.list expects: $reason)"
    else
        bad=$((bad + 1)); badlist+=("$t"); echo "FAIL  $t ($res; see $HERE/build/riscv-tests/build/$t/uart.txt)"
    fi
done
echo "hw riscv-tests: $pass passed, $xfail expected failures, $bad unexpected"
[ $bad -eq 0 ] || { echo "unexpected: ${badlist[*]}"; exit 1; }
