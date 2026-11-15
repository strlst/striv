#!/usr/bin/env bash
# striv: put the VHDL sources into the project's code style (docs/notes/code-style.md).
#
#   scripts/format_vhdl.sh            format rtl/core and rtl/soc in place
#   scripts/format_vhdl.sh --check    change nothing; exit 1 if a file is not formatted
#
# Indentation comes from GHDL's formatter (ghdl fmt, 2 spaces per level); the
# rest (reserved words in lower case, "if cond then" without parentheses, no
# tabs, no trailing blanks) from scripts/vhdl_tokens.py. Every rewritten file is compared with its original
# token by token, so formatting cannot change the design; a file that fails
# that comparison is left untouched and reported.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2
GHDL="${GHDL:-ghdl}"
FLAGS="--std=08 -frelaxed"     # -frelaxed: the shared variable in rtl/soc/ram.vhd
CHECK=0; [ "${1:-}" = "--check" ] && CHECK=1
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

strip_f() { grep -hv '^#' "$@" | grep .; }
ALL=$(strip_f rtl/core.f rtl/sim.f rtl/soc.f)
FILES=$(echo "$ALL" | grep '^rtl/')

# ghdl fmt resolves names, so it needs the analysed library
mkdir "$TMP/work"
# shellcheck disable=SC2086
"$GHDL" -a $FLAGS -Wno-hide -Wno-shared --workdir="$TMP/work" $ALL || { echo "analysis failed"; exit 2; }

# format everything first, write afterwards: GHDL refuses a library whose sources changed
rc=0; n=0
for f in $FILES; do
    n=$((n + 1)); new="$TMP/$n.vhd"
    # shellcheck disable=SC2086
    fmt() { "$GHDL" fmt $FLAGS -Wno-hide -Wno-shared -Wno-library --workdir="$TMP/work" "$1" > "$new" 2> "$TMP/err"; }
    cp "$f" "$TMP/src.vhd"; python3 scripts/vhdl_tokens.py tidy "$TMP/src.vhd"
    if ! fmt "$TMP/src.vhd"; then
        # GHDL formatter bug with constant arrays as case choices: retry on a masked copy
        if python3 scripts/vhdl_tokens.py mask "$TMP/src.vhd" "$TMP/masked.vhd" "$TMP/map" && fmt "$TMP/masked.vhd"; then
            python3 scripts/vhdl_tokens.py unmask "$new" "$TMP/map"
        else
            echo "FAIL $f: ghdl fmt"; head -3 "$TMP/err"; rm -f "$new"; rc=1; continue
        fi
    fi
    python3 scripts/vhdl_tokens.py tidy "$new"
    if ! python3 scripts/vhdl_tokens.py same "$f" "$new"; then
        echo "FAIL $f: formatting would change the code, file left as it is"; rm -f "$new"; rc=1
    fi
done
n=0
for f in $FILES; do
    n=$((n + 1)); new="$TMP/$n.vhd"
    [ -f "$new" ] || continue
    cmp -s "$f" "$new" && continue
    if [ $CHECK = 1 ]; then echo "not formatted: $f"; rc=1; else cp "$new" "$f"; echo "formatted $f"; fi
done
exit $rc
