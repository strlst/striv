#!/usr/bin/env bash
# striv: put all VHDL sources into the project's code style (docs/notes/code-style.md).
#
#   scripts/format_vhdl.sh            format rtl/, sim/ and fpga/ in place
#   scripts/format_vhdl.sh --check    change nothing; exit 1 if a file is not formatted
#
# Indentation comes from GHDL's formatter (ghdl fmt, 2 spaces per level); the
# rest (reserved words in lower case, "if cond then" without parentheses, no
# tabs, no trailing blanks) from scripts/vhdl_tokens.py. Every rewritten file
# is compared with its original token by token, so formatting cannot change
# the design; a file that fails that comparison is left untouched and reported.
#
# fpga/basys3/top_basys3.vhd uses Xilinx primitives; their component package
# is taken from the Vivado installation (vivado on PATH, or XILINX_VIVADO).
# Without Vivado that one file is skipped.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2
GHDL="${GHDL:-ghdl}"
# -frelaxed: the shared variable in rtl/soc/ram.vhd
FLAGS=(--std=08 -frelaxed -Wno-hide -Wno-shared -Wno-library)
CHECK=0; [ "${1:-}" = "--check" ] && CHECK=1
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
TOK="python3 scripts/vhdl_tokens.py"

strip_f() { grep -hv '^#' "$@" | grep .; }
mapfile -t CORE < <(strip_f rtl/core.f)
mapfile -t SIM  < <(strip_f rtl/sim.f)
mapfile -t SOC  < <(strip_f rtl/soc.f)

rc=0; n=0; seen=" "
PAIRS=()   # "<file> <formatted copy>", written at the end: GHDL refuses a library whose sources changed

# group <name> [-P<dir>] <file>...: analyse the files into one library (ghdl fmt
# resolves names), then format those not handled by an earlier group
group() {
    local name="$1" wd="$TMP/$1" extra=() f new; shift
    while [[ "${1:-}" == -P* ]]; do extra+=("$1"); shift; done
    mkdir -p "$wd"
    if ! "$GHDL" -a "${FLAGS[@]}" "${extra[@]}" --workdir="$wd" "$@" > "$TMP/err" 2>&1; then
        echo "FAIL $name: analysis"; grep -m3 error "$TMP/err"; rc=1; return
    fi
    for f in "$@"; do
        case "$seen" in *" $f "*) continue ;; esac
        seen+="$f "
        n=$((n + 1)); new="$TMP/$n.vhd"
        fmt() { "$GHDL" fmt "${FLAGS[@]}" "${extra[@]}" --workdir="$wd" "$1" > "$new" 2> "$TMP/err"; }
        cp "$f" "$TMP/src.vhd"; $TOK tidy "$TMP/src.vhd"
        if ! fmt "$TMP/src.vhd"; then
            # GHDL formatter bug with constant arrays as case choices: retry on a masked copy
            if $TOK mask "$TMP/src.vhd" "$TMP/masked.vhd" "$TMP/map" && fmt "$TMP/masked.vhd"; then
                $TOK unmask "$new" "$TMP/map"
            else
                echo "FAIL $f: ghdl fmt"; head -3 "$TMP/err"; rc=1; continue
            fi
        fi
        $TOK tidy "$new"
        if ! $TOK same "$f" "$new"; then
            echo "FAIL $f: formatting would change the code, file left as it is"; rc=1; continue
        fi
        PAIRS+=("$f $new")
    done
}

# design, program testbench, bench utilities
group main "${CORE[@]}" "${SIM[@]}" "${SOC[@]}" sim/tb/tb_cpu.vhd sim/unit/tb_util_pkg.vhd

# unit benches: one library each (every bench is an entity "tb"), set up as in sim/unit/run.sh
for d in sim/unit/*/; do
    t="$(basename "$d")"
    files=("${CORE[@]}" sim/unit/tb_util_pkg.vhd)
    { [ "$t" = cache_mem ] || [ "$t" = jtag_mem ] || [ "$t" = counter ]; } && files+=("${SIM[@]}" "${SOC[@]}")
    [ -f "$d/ram.vhd" ] && files+=("sim/unit/$t/ram.vhd")
    for f in "$d"tb*.vhd; do files+=("sim/unit/$t/$(basename "$f")"); done
    group "unit_$t" "${files[@]}"
done

# board top level: needs the unisim component package
VIV="${XILINX_VIVADO:-}"
[ -z "$VIV" ] && command -v vivado > /dev/null && VIV="$(dirname "$(dirname "$(readlink -f "$(command -v vivado)")")")"
VCOMP="$VIV/data/vhdl/src/unisims/unisim_VCOMP.vhd"
if [ -f "$VCOMP" ]; then
    mkdir -p "$TMP/unisim"
    if "$GHDL" -a "${FLAGS[@]}" --work=unisim --workdir="$TMP/unisim" "$VCOMP" > "$TMP/err" 2>&1; then
        group top "-P$TMP/unisim" "${CORE[@]}" "${SIM[@]}" "${SOC[@]}" fpga/basys3/top_basys3.vhd
    else
        echo "FAIL unisim: analysis of $VCOMP"; grep -m3 error "$TMP/err"; rc=1
    fi
else
    echo "skipped fpga/basys3/top_basys3.vhd (no Vivado found for unisim_VCOMP.vhd)"
fi

# every tracked VHDL file must have been handled
for f in $(git ls-files '*.vhd'); do
    case "$seen" in *" $f "*) ;; *)
        [ "$f" = fpga/basys3/top_basys3.vhd ] && [ ! -f "$VCOMP" ] && continue
        echo "FAIL $f: not covered by this script"; rc=1 ;;
    esac
done

for p in "${PAIRS[@]}"; do
    f="${p% *}"; new="${p#* }"
    cmp -s "$f" "$new" && continue
    if [ $CHECK = 1 ]; then echo "not formatted: $f"; rc=1; else cp "$new" "$f"; echo "formatted $f"; fi
done
exit $rc
