#!/usr/bin/env bash
# striv: hardware regression. For each program below: build the bitstream
# (cached), program the Basys 3, capture the UART and compare it with the golden.
#   fpga/basys3/hw_regress.sh [prog...]
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
PROGS=("$@")
[ ${#PROGS[@]} -eq 0 ] && PROGS=(c/helloworld c/md5 c/sort c/multiply c/towers c/powers c/matmul
                               c/primesieve c/inttest freertos/demo/rv32izicsr-miriv-gcc/main)
pass=0; fail=0; failed=()
for p in "${PROGS[@]}"; do
    make -s -C "$HERE" bit PROG="$p" >/dev/null 2>&1 || { echo "FAIL  $p (bitstream)"; fail=$((fail+1)); failed+=("$p"); continue; }
    if res=$(make -s -C "$HERE" run PROG="$p" 2>&1 | grep -o 'golden .*'); [[ "$res" == *MATCH && "$res" != *MISMATCH ]]; then
        echo "PASS  $p"; pass=$((pass+1))
    else
        echo "FAIL  $p (${res:-no golden/capture}; see $HERE/build/$p/uart.txt)"; fail=$((fail+1)); failed+=("$p")
    fi
done
echo "hw: $pass passed, $fail failed"
[ $fail -eq 0 ] || { echo "failed: ${failed[*]}"; exit 1; }
