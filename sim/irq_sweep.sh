#!/usr/bin/env bash
# striv: interrupt sweep in GHDL (SKILLS.md S3c).
#
#   sim/irq_sweep.sh               every class, a pulse at every cycle of its body (about 30 min)
#   STRIDE=5 sim/irq_sweep.sh      every 5th cycle (about 6 min)
#   sim/irq_sweep.sh 4 8           only the named classes
#   JOBS=n                         parallel simulations (default: half the CPUs)
#
# sim/irq_sweep/sweep.S is built once per instruction class (1 ALU, 2 load, 3 store + UART,
# 4 CSR, 5 mul/div, 6 jal/jalr, 7 branch, 8 ecall). Each run pulses the external interrupt
# for one cycle (tb_cpu EXT_IRQ_AT) at cycle k; k = 0 is the reference run without an
# interrupt. A run is
#   ok         taken once, signature equal to the reference
#   not taken  no interrupt taken, signature equal (pulse after MIE was cleared, or lost: B15)
#   WRONG      signature differs, or taken more than once
#   HANG       no complete output line
# The script fails if any run is WRONG or HANG, or if a class takes no interrupt at all.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
BUILD="$HERE/build"
OUT="$BUILD/irq_sweep"
STRIDE="${STRIDE:-1}"
JOBS="${JOBS:-$(( $(nproc) / 2 > 0 ? $(nproc) / 2 : 1 ))}"

# body window of each class: the last cycle at which a pulse can still be taken, plus margin
declare -A WINDOW=([1]=85 [2]=165 [3]=310 [4]=165 [5]=1300 [6]=345 [7]=325 [8]=300)
classes=("$@"); [ ${#classes[@]} -eq 0 ] && classes=(1 2 3 4 5 6 7 8)

make -s -C "$HERE" compile >/dev/null || exit 1
mkdir -p "$OUT"
P=riscv-none-elf
for c in "${classes[@]}"; do
    [ -n "${WINDOW[$c]:-}" ] || { echo "unknown class $c"; exit 1; }
    e="$OUT/c$c.elf"
    $P-gcc -march=rv32im_zicsr -mabi=ilp32 -static -nostdlib -nostartfiles -DCLASS="$c" \
        -T"$ROOT/sw/riscv-tests/env/link.ld" "$HERE/irq_sweep/sweep.S" -o "$e" 2>&1 | grep -v RWX
    $P-objcopy -j .text -O ihex "$e" "$OUT/c$c.imem.hex" || exit 1
    $P-objcopy -R .text -O ihex "$e" "$OUT/c$c.dmem.hex" || exit 1
    for m in imem dmem; do "$ROOT/sw/asm/hex2mif.pl" < "$OUT/c$c.$m.hex" > "$OUT/c$c.$m.mif"; done
done

one() { # <class> <k>: run once, leave the output line in $OUT/runs/c<class>/<k>
    d="$OUT/runs/c$1/$2.d"; mkdir -p "$d"; cd "$d" || exit 1; rm -f output.txt
    ghdl -r --std=08 --workdir="$BUILD" -frelaxed tb_cpu -gIMEM="$OUT/c$1.imem.mif" \
        -gDMEM="$OUT/c$1.dmem.mif" -gMAX_CYCLES=30000 -gIDLE_CYCLES=1000 -gEXT_IRQ_AT="$2" > /dev/null 2>&1
    tr -d '\n' < output.txt > "../$2" 2>/dev/null || : > "../$2"
    cd .. && rm -rf "$d"
}
export -f one; export OUT BUILD

bad=0
for c in "${classes[@]}"; do
    rm -rf "$OUT/runs/c$c"; mkdir -p "$OUT/runs/c$c"
    { echo 0; seq "$STRIDE" "$STRIDE" "${WINDOW[$c]}"; } | xargs -P "$JOBS" -I{} bash -c "one $c {}"
    ref="$(cat "$OUT/runs/c$c/0")"; base="${ref%%#*}"
    ok=0; nt=0; wrong=(); hang=()
    if [ -z "$ref" ] || [ "$ref" = "$base" ] || [ "${ref##*#}" != "00000000 " ]; then
        echo "FAIL  class $c: reference run without an interrupt gave '$ref'"; bad=1; continue
    fi
    for k in $(seq "$STRIDE" "$STRIDE" "${WINDOW[$c]}"); do
        o="$(cat "$OUT/runs/c$c/$k")"; sig="${o%%#*}"; cnt="${o##*#}"; cnt="${cnt// /}"
        if [ -z "$o" ] || [ "$o" = "$sig" ]; then hang+=("$k")
        elif [ "$sig" != "$base" ]; then wrong+=("$k")
        elif [ "$cnt" = 00000001 ]; then ok=$((ok + 1))
        elif [ "$cnt" = 00000000 ]; then nt=$((nt + 1))
        else wrong+=("$k"); fi
    done
    st=PASS
    if [ ${#wrong[@]} -gt 0 ] || [ ${#hang[@]} -gt 0 ] || [ "$ok" -eq 0 ]; then st=FAIL; bad=1; fi
    echo "$st  class $c: ok=$ok not_taken=$nt wrong=${#wrong[@]} hang=${#hang[@]}" \
        "${wrong[*]:+ wrong@ ${wrong[*]:0:12}}${hang[*]:+ hang@ ${hang[*]:0:12}}"
done
[ $bad -eq 0 ] && echo "irq-sweep: all classes pass (stride $STRIDE)" || echo "irq-sweep: FAILED (stride $STRIDE)"
exit $bad
