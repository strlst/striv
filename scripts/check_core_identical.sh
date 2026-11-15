#!/usr/bin/env bash
# striv: check that rtl/core is still the miriv reference (miriv/vhdl at
# riscv-bt commit 714cc1a, *.bak files left out).
#
# rtl/core was reformatted (docs/notes/code-style.md), so the files are no
# longer byte-identical. They must still be the same VHDL: equal token
# streams, ignoring layout, comments, letter case and parentheses around a
# whole if/elsif condition (scripts/vhdl_tokens.py same).
#
# Exit 0: identical. Exit 1: differences (listed). Exit 2: miriv/ is missing
# (for example in CI, where the reference copy isn't checked out).
#
# Once striv deliberately changes the core, record each change in
# docs/notes/core-deviations.md and retire or adapt this check.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REF="$ROOT/miriv/vhdl"
[ -d "$REF" ] || { echo "reference $REF not present, skipping"; exit 2; }
rc=0
a=$(cd "$REF" && find . -type f ! -name '*.bak' | sort)
b=$(cd "$ROOT/rtl/core" && find . -type f | sort)
[ "$a" = "$b" ] || { echo "file lists differ:"; diff <(echo "$a") <(echo "$b"); rc=1; }
for f in $b; do
    [ -f "$REF/$f" ] || continue
    python3 "$ROOT/scripts/vhdl_tokens.py" same "$REF/$f" "$ROOT/rtl/core/$f" || rc=1
done
[ $rc = 0 ] && echo "rtl/core identical to miriv/vhdl (apart from formatting)"
exit $rc
