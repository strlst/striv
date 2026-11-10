#!/usr/bin/env bash
# striv: check that rtl/core is still byte-identical to the miriv reference
# (miriv/vhdl at riscv-bt commit 714cc1a, *.bak files left out).
#
# Exit 0: identical. Exit 1: differences (listed). Exit 2: miriv/ is missing
# (for example in CI, where the reference copy isn't checked out).
#
# Once striv deliberately changes the core, record each change in
# docs/notes/core-deviations.md and retire or adapt this check.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REF="$ROOT/miriv/vhdl"
[ -d "$REF" ] || { echo "reference $REF not present, skipping"; exit 2; }
if diff -r -q -x '*.bak' "$REF" "$ROOT/rtl/core"; then
    echo "rtl/core identical to miriv/vhdl"
else
    exit 1
fi
