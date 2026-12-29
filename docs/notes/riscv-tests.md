# riscv-tests (goal 4)

The upstream ISA tests (`riscv-software-src/riscv-tests`, directory `isa/`) run on striv
in GHDL and on the board. Result on 2026-11-15, identical in simulation, in simulation
through the JTAG loader, and on the Basys 3: **59 pass, 6 expected failures, 1 not built**
(since the B7 fix of the same day: 60 pass, 5 expected failures; since D2 on 2026-11-18: 61 pass, 4; since D3 on 2026-11-30: 62 pass, 3; since D4 the same day: **63 pass, 2**, goal 4 reached).

## What runs
| Suite | Tests | Pass | Notes |
|-------|-------|------|-------|
| rv32ui | 41 of 42 | 40 | `fence_i` not built (needs Zifencei); `ma_data` expected failure |
| rv32um | 8 | 8 | |
| rv32mi | 16 | 15 | `pmpaddr` expected failure |

Not applicable to striv (RV32IM + Zicsr, machine mode only): rv32si (supervisor), rv32ua
(atomics), rv32uc (compressed), rv32uf/ud (floating point), the Zb*/Zfh/... suites.

## Layout
- `sw/riscv-tests/upstream/`: git submodule, pinned to commit `3df703c`. It has its own
  submodule `env/` (needed for `encoding.h`), so: `git submodule update --init --recursive`.
  Nothing from upstream is copied into this repo.
- `sw/riscv-tests/env/riscv_test.h`, `link.ld`: striv's environment, in place of upstream's `env/p`.
- `sw/riscv-tests/Makefile`: builds `build/<suite>-<test>.{elf,imem.mif,dmem.mif}`. The test
  list comes from upstream's `Makefrag` files, so a new upstream test appears by itself
  after moving the submodule.
- `sim/riscv_tests.sh`, `fpga/basys3/hw_riscv_tests.sh`: runners. `sim/riscv_tests.list`:
  expected failures with reasons, shared by both.

## The environment (differences from upstream env/p)
- Machine mode only: the reset code clears the registers, sets `mtvec`, clears `mstatus`
  and falls into the test. No `mret` into the test, no PMP/satp/delegation setup.
- No `tohost`. The tests' own pass/fail protocol is kept (ecall with `a0` = 0 for pass,
  else test number * 2 + 1); the trap handler prints the result on the UART:
  `OK` or `FAIL xxxxxxxx` (`a0` in hex; `00000539` = 1337 = a trap the test did not expect),
  then loops forever. The runners decode this into "test N failed" / "unexpected trap";
  no output at all is reported as a hang.
- Code at 0x40000000 (IMEM), data from 0x10 (DMEM). All tests are small: at most 941
  words of code and 100 words of data, against 4096 each.

## Running
```
sim/riscv_tests.sh                 # all, in parallel; about 30 s
sim/riscv_tests.sh rv32ui-add      # selected tests
JTAG=1 sim/riscv_tests.sh          # through the JTAG loader model
fpga/basys3/hw_riscv_tests.sh      # on the board; about 50 s; /dev/ttyUSB1 must be free
make -C fpga/basys3 run PROG=riscv-tests/build/rv32ui-add    # one test by hand
```
Exit status 1 on an unexpected failure **or an unexpected pass** (XPASS), so
`sim/riscv_tests.list` has to be updated when a bug gets fixed.

## Expected failures
| Test | Symptom | Cause | Bug? |
|------|---------|-------|------|
| rv32ui-ma_data | unexpected trap | striv raises load/store-address-misaligned; the test needs misaligned accesses to work | no, allowed by the spec |
| rv32mi-pmpaddr | test 1 | PMP not implemented. Since D11 its CSRs trap, and the test's own handler reports that as test 1 (before: `pmpaddr0` read 0) | no, PMP is optional |

B7 to B10 are in `miriv-bugs.md` with the experiments behind them. All four are fixed
(D1-D4; `rv32mi-csr`, `rv32mi-sbreak`, `rv32mi-shamt`, `rv32mi-ma_fetch` pass); fixing B9 also needed B16. The owner decided to fix
them one at a time (B7 first), each as a reviewed, documented deviation; goal 4 is reached when
all built tests pass. `fence_i` stays skipped until Zifencei is implemented.

## Gotchas
- The tests share a testbench run directory layout of their own
  (`sim/build/riscv-tests[-jtag]/<test>/`), so they run in parallel without touching
  `sim/build/output.txt`.
- `rv32mi-breakpoint` passes only because striv has no debug triggers, which
  the test detects and skips. It writes `tselect` without catching a trap, so `tselect`, `tdata1` and `tdata2` must exist
  (they read 0, D11). `rv32mi-zicntr` and `instret_overflow` passed even while `mcycle` and `minstret`
  always read 0; they count since D12, and `asm/counters` checks the values.
- The assembler accepts `.option rvc` inside `ma_fetch.S` although the build is
  `rv32im_zicsr`; that is intended by the test.
- GCC flags are the project's (`-march=rv32im_zicsr -mabi=ilp32`), plus
  `-static -mcmodel=medany -nostdlib -nostartfiles` as upstream uses.
