# VHDL code style

Applies to every VHDL file in the repo (`rtl/`, `sim/`, `fpga/`). One command puts a file into this style, so
write code however is convenient and run it before committing:

```
scripts/format_vhdl.sh            # format in place
scripts/format_vhdl.sh --check    # exit 1 if something is not formatted
```

## The style
- **VHDL-2008** (`--std=08`; Vivado `read_vhdl -vhdl2008`).
- **Indentation: 2 spaces per level, no tabs.** It is exactly what `ghdl fmt` produces, so
  there is nothing to align by hand. A continuation line gets one extra level.
- **Reserved words in lower case** (`and`, `downto`, `library`). Identifiers keep the case
  they were written with (constants and enum values in upper case, as in miriv).
- **No parentheses around a whole condition:** `if a = b then`, `elsif x then`,
  `lbl : if COND generate`. Parentheses inside a condition stay.
- A blank between a reserved word and `(` (`when (`, `and (`), except after
  `process`, `port`, `generic`, `map`, `all`, `others`, `open`, `range`, `array`. A blank after a comma.
- No trailing blanks; one newline at the end of the file.
- Left alone on purpose: spacing inside a line (so hand-made column alignment of ports
  and signals survives), comments, the choice of `end entity` or `end <name>`.

## How it works
1. `scripts/vhdl_tokens.py tidy`: lower-case reserved words, condition parentheses, blanks.
2. `ghdl fmt` (GHDL's own formatter): indentation. It resolves names, so the script
   analyses the sources into temporary libraries first: one for the design and `tb_cpu`, one
   per unit bench (as `sim/unit/run.sh` does), one for the board top level. A tracked `.vhd`
   file that no group covers is an error, so new files cannot be forgotten.
3. `scripts/vhdl_tokens.py same <original> <formatted>`: both files must give the same
   token stream, ignoring layout, comments, letter case (VHDL is case-insensitive outside
   character and string literals) and parentheses around a whole if/elsif condition.
   A file that fails is left untouched and reported. So formatting cannot change the design.

`scripts/check_core_identical.sh` uses the same comparison against `miriv/vhdl`: the core
is no longer byte-identical to the reference, but it is still the same VHDL token for token.

## Gotchas
- **`ghdl fmt` bug (GHDL 6.0.0):** it aborts with "token mismatch ... need to print: (" on a
  case choice that names a constant array (`when ZERO =>` in `intdiv.vhd`, `muldiv.vhd`).
  The script retries on a copy where such choices are replaced by unique literals and puts
  the names back (`vhdl_tokens.py mask` / `unmask`). It only knows constants declared in the
  same file as `std_logic_vector(31 downto 0)`; extend `mask` if another shape shows up.
- GHDL refuses a library whose source files changed, which is why the script formats
  everything into temporary files first and writes afterwards.
- Formatting changes file dates, so the next `make load` rebuilds the loader bitstream.
- Not strict VHDL-2008 in one place: the shared variable in `rtl/soc/ram.vhd` (`dual_port`)
  is not of a protected type. It is the template Vivado needs to infer a true dual-port
  block RAM; GHDL takes it with `-frelaxed`, Vivado warns (Synth 8-4747). Everything else
  analyses as strict VHDL-2008 without `-frelaxed` (design, testbenches and unit benches).
- `fpga/basys3/top_basys3.vhd` uses Xilinx primitives. The script analyses Vivado's
  `data/vhdl/src/unisims/unisim_VCOMP.vhd` into a temporary `unisim` library for it (found through
  `vivado` on PATH or `XILINX_VIVADO`). Without Vivado, e.g. in CI, that one file is skipped with a note.
- A new unit bench directory under `sim/unit/` is picked up by itself if it follows the pattern
  (`tb*.vhd`, optional `ram.vhd`); if it needs the SoC devices, add it next to `cache_mem` / `jtag_mem`
  in the script, as in `sim/unit/run.sh`.
