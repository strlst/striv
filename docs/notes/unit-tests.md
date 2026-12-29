# Unit benches under GHDL

## Benches from miriv
Ported from `miriv/test/*` to `sim/unit/<test>/` (tb + testdata, so CI does
not need `miriv/`). Run with `sim/unit/run.sh [test...]`.

| Test | Result | Notes |
|------|--------|-------|
| alu, csr, memu, muldiv, regfile_passthrough | PASS | unchanged benches, except that `csr` ties the ports added since to '0' |
| trap | PASS | One miriv vector expected software before external interrupts, against the privileged spec; corrected with D10. Five vectors added for interrupts pending in `mip` with vectored `mtvec` |
| cache_mem | PASS (80/80) | bench changed: uses `work.devices` instead of `library bootloader` / `dev`; the in/out reference is a generic (default `*_2w`, which matches `cache_pkg` WAYS_LD=1; miriv symlinked one of three). Covers `rtl/soc` ram + delay (DMEM_DELAY=2) |
| pipeline: minimal arith memory fwd startup | PASS | bench changed: ties the newer `ext_irq`/`tim_irq` ports to '0' |
| pipeline: jump, mem_fwd | XFAIL | The stores are the same (same addresses, same data, same order, no wrong-path stores) but arrive 3 cycles **earlier**. The reference traces predate the osext branch predictor (`osext/bp.vhd`), which removes the taken-branch penalty |
| regfile | XFAIL (2 vectors) | The bench expects writes to be suppressed during `stall`. The RTL writes regardless (the stall-gated version is left commented out in `regfile.vhd`), so this is a deliberate RTL change |
| wb | XFAIL (3 vectors) | The bench expects `WBS_OPC` to produce old_pc+4 in wb. The RTL no longer handles `WBS_OPC` in wb (the link value comes through `aluresult`; `WBS_OPC` is never used) |

The four XFAIL benches still need new references, generated from the current RTL after review.

## Benches written for striv (all PASS)
| Test | Covers |
|------|--------|
| jtag_mem | the JTAG loader inside `devices`, driven by `sim/tb/jtag_bfm_pkg.vhd` |
| counter | the timer `rtl/soc/counter.vhd` in every cycle, for ticks of 1, 2, 3 and 75 cycles (tick length, B2; `irq` exactly while `mtime >= mtimecmp`, B20). Fails on the counter before the B2 fix |
| irqctl | the interrupt controller `rtl/soc/irqctl.vhd`: each register rule, then 20000 random cycles against a model |
| inputs | `debounce.vhd` and `toggle_reset.vhd`: bounces are ignored, one reset pulse per move of the switch, none at the start |
| oled | the display controller `rtl/soc/oled.vhd` against `sim/tb/ssd1331.vhd`, a model of the module that checks SPI timing, commands and the power sequence. Four parts in parallel (generic `PART`), with program resets at many points |
| osext_decode | every CSR address with every CSR instruction (98304 cases) plus ECALL, EBREAK, MRET, WFI, against its own list of existing CSRs (D11); also the bit that says whether an instruction counts in `minstret` (D12) |
