#!/usr/bin/env bash
# striv: run the miriv unit test benches (ported from miriv/test/*) under GHDL.
#
#   sim/unit/run.sh            run all tests
#   sim/unit/run.sh alu csr    run selected tests
#
# Each bench runs with cwd = sim/unit/<test>, because the benches open
# testdata/ by relative path. Build products go to sim/build/unit/<test>.
# Pass/fail comes from the bench's own reports: any "(report error)",
# "(assertion error)" or "(report failure)", or a non-zero exit, counts as a failure.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
BUILD="$ROOT/sim/build/unit"
GHDL="${GHDL:-ghdl}"
FLAGS=(--std=08 -frelaxed -Wno-hide -Wno-shared -Wno-library)

mapfile -t SIM  < <(grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$ROOT/rtl/sim.f" | sed "s|^|$ROOT/|")
mapfile -t SOC  < <(grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$ROOT/rtl/soc.f" | sed "s|^|$ROOT/|")
mapfile -t CORE < <(grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$ROOT/rtl/core.f" | sed "s|^|$ROOT/|")

# test -> "stop-time" (from the miriv Makefiles; run -all -> empty)
declare -A STOP=(
    [alu]=5us [cache_mem]=5us [csr]=5us [memu]= [muldiv]=100us
    [regfile]= [regfile_passthrough]= [trap]=5us [wb]=5us [pipeline]=5us [jtag_mem]= [counter]= [osext_decode]= [irqctl]= [inputs]=
)
# tests whose reference data is known to be stale (see docs/notes/unit-tests.md)
declare -A XFAIL=( [pipeline:jump]=1 [pipeline:mem_fwd]=1 [regfile]=1 [wb]=1 )

TESTS=("$@")
[ ${#TESTS[@]} -eq 0 ] && TESTS=(alu csr memu muldiv regfile regfile_passthrough trap wb cache_mem pipeline jtag_mem counter osext_decode irqctl inputs)

pass=0; fail=0; xfail=0; failed=()

run_one() { # name workdir cwd [ghdl -r args...]
    local name="$1" wd="$2" cwd="$3"; shift 3
    local log="$wd/$name.log"
    ( cd "$cwd" && "$GHDL" -r "${FLAGS[@]}" --workdir="$wd" tb "$@" ) >"$log" 2>&1
    local rc=$?
    if [ $rc -ne 0 ] || grep -qE '\((report|assertion) (error|failure)\)' "$log"; then
        if [ -n "${XFAIL[$name]:-}" ]; then
            xfail=$((xfail+1)); echo "XFAIL $name ($(grep -c 'FAILED' "$log") mismatches, known stale reference)"
        else
            fail=$((fail+1)); failed+=("$name"); echo "FAIL  $name (log: $log)"
            grep -E '\((report|assertion) (error|failure)\)' "$log" | head -5 | sed 's/^/      /'
        fi
    else
        pass=$((pass+1)); echo "PASS  $name"
    fi
}

for t in "${TESTS[@]}"; do
    wd="$BUILD/$t"; mkdir -p "$wd"
    tbs=("$HERE/tb_util_pkg.vhd")
    # cache_mem needs the SoC devices (miriv: library bootloader); the others are striv benches for them
    [[ " cache_mem jtag_mem counter irqctl inputs " == *" $t "* ]] && tbs+=("${SIM[@]}" "${SOC[@]}")
    [ -f "$HERE/$t/ram.vhd" ] && tbs+=("$HERE/$t/ram.vhd")
    tbs+=("$HERE/$t"/tb*.vhd)
    if ! "$GHDL" -i "${FLAGS[@]}" --workdir="$wd" "${CORE[@]}" "${tbs[@]}" >"$wd/analyze.log" 2>&1 \
       || ! "$GHDL" -m "${FLAGS[@]}" --workdir="$wd" tb >>"$wd/analyze.log" 2>&1; then
        fail=$((fail+1)); failed+=("$t"); echo "FAIL  $t (build, log: $wd/analyze.log)"
        grep -i error "$wd/analyze.log" | head -5 | sed 's/^/      /'
        continue
    fi
    stop=()
    [ -n "${STOP[$t]}" ] && stop=(--stop-time="${STOP[$t]}")
    if [ "$t" = pipeline ]; then
        for f in "$HERE/pipeline/testdata/bin/"*.mif; do
            n=$(basename "$f" .mif)
            run_one "pipeline:$n" "$wd" "$HERE/$t" "${stop[@]}" \
                -gTEST_FILE="testdata/data/$n.txt" -gMEM_FILE="testdata/bin/$n.mif"
        done
    else
        run_one "$t" "$wd" "$HERE/$t" "${stop[@]}"
    fi
done

echo "unit: $pass passed, $fail failed, $xfail expected failures"
[ $fail -eq 0 ] || { echo "failed: ${failed[*]}"; exit 1; }
