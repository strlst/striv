# Status log (newest first)

## 2026-12-28: B23, mcycle and minstret count (core deviation D12)
- Owner-approved plan; a valid bit from decode to MEM and two 64-bit counters in `csr.vhd`. New program `asm/counters`
  (fails on the old core); the interrupt sweep now also checks the number of retired instructions.
- GHDL: unit benches 15 + 4 XFAIL; riscv-tests 63 + 2 allowed; program regression 14/14, older cycle counts unchanged;
  FreeRTOS and `asm/counters` also with `JTAG=1`.
- Interrupt sweep: every cycle, 0 wrong, same counts as D8. 12 of the 2995 runs died without output and were
  reported as `hang`, most likely the random GHDL crash described in the entry below. Each was repeated five times, all 60 passed. The
  crashes fell into 20 minutes in which other simulations ran as well; none in the 15 minutes after. Cause still open.
- Loader bitstream: WNS +0.219 ns, WHS +0.027 ns, 0 latches, 2845 LUT, 1383 FF. Post-synthesis WNS 0.588 ns (before:
  0.814 ns), worst path still in the multiplier. The margin is getting thin; a register stage in the multiplier would be the cure.
- Board: `hw_regress.sh` 13/13, no older golden changed; riscv-tests 63 + 2 allowed.
- No bug from `miriv-bugs.md` is open now. Next: Goal 5, the game demo.

## 2026-12-28: B22 fixed, absent CSRs and writes to read-only CSRs trap (core deviation D11)
- Owner-approved plan; `osext_decode.vhd`, with the CSR address constants moved from `csr.vhd` to
  `osext_core_pkg.vhd`. New unit bench `osext_decode` (exhaustive) and new program `asm/illegal_csr`; both fail on the old core.
- GHDL: unit benches 15 + 4 XFAIL; riscv-tests 63 + 2 allowed; program regression 13/13, older cycle counts unchanged;
  interrupt sweep every cycle 0 wrong, 0 hang, same counts as D8.
- **GHDL crashes at random since the restart on 2026-12-28.** 17 of about 5100 sweep runs died with changing errors
  (SIGBUS, null access, failed checks in `grt-signals`), partly during elaboration. `irq_sweep.sh` hides the message and
  reports such a run as `hang`. Crashed pulses pass when repeated, and every pulse has a valid result from one of two
  passes. The core before D11 crashes as well (1 of 2781 short runs, D11 1 of 2782), so the change is not the cause.
  Hashing 171 GiB under load found no memory error. The full sweep on 2026-12-27 and the last one on
  2026-12-28 had no crash with the same GHDL and kernel. Cause open.
- Loader bitstream: WNS +0.788 ns (post-synthesis 0.814 ns), WHS +0.035 ns, 0 latches, 2564 LUT, 1252 FF.
- Board: `hw_regress.sh` 12/12, no older golden changed; riscv-tests 63 + 2 allowed.
- Before that, opening `/dev/ttyUSB0` and `/dev/ttyUSB1` gave an I/O error for some hours although `lsusb` listed the board;
  cause not known. `make run` then waits forever, because the capture script exits before it creates its ready file
  (not fixed).
- `mcycle`/`minstret` logged as B23 (not implemented); owner: before CI.

## 2026-12-27: roadmap, interactive FreeRTOS game demo before CI
- Owner: a game demo with switches, buttons, LEDs and seven-segment display becomes Goal 5; CI moves to Goal 6 (older
  entries call CI goal 5). Only planned, see `game-demo.md`.

## 2026-12-27: B21 fixed, interrupt priority external, software, timer (core deviation D10)
- Owner-approved plan; two branches swapped in `trap.vhd`. No program can see the difference yet, because striv has no
  software interrupt source.
- The `trap` unit bench expected the wrong order: one vector corrected, five added (27 in total). An exhaustive
  comparison of the old and new unit (524288 cases) differs only where external and software come together.
- GHDL: unit benches 14 + 4 XFAIL; riscv-tests 63 + 2 allowed; program regression 12/12 and FreeRTOS with `JTAG=1`,
  cycle counts unchanged; full interrupt sweep 0 wrong, 0 hang, same counts as D8.
- Board: `hw_regress.sh` 11/11, no golden changed; riscv-tests 63 + 2 allowed.
- Loader bitstream: WNS +0.549 ns (post-synthesis 0.814 ns, unchanged), WHS +0.037 ns, 0 latches, 0 critical warnings,
  8 BRAM, 2538 LUT, 1252 FF.
- Only B22 is open now.

## 2026-12-27: B12 fixed, reserved OP encodings are illegal (core deviation D9)
- Owner-approved plan; `decode.vhd` +4 lines. New self-checking test `asm/illegal_op` covers all 1024 funct7/funct3
  combinations, in `regress.list` and `hw_regress.sh`. It fails on the old core at the first reserved encoding.
- GHDL: unit benches 14 + 4 XFAIL; riscv-tests 63 + 2 allowed; program regression 12/12, the 11 older programs with
  unchanged cycle counts; `asm/illegal_op` and FreeRTOS also with `JTAG=1`; interrupt sweep `STRIDE=5` 0 wrong, 0 hang,
  same counts as before.
- Board: `hw_regress.sh` 11/11, no golden changed; riscv-tests 63 + 2 allowed.
- Loader bitstream: WNS +0.465 ns, WHS +0.059 ns, 0 latches, 0 critical warnings, 8 BRAM, 2534 LUT, 1252 FF. Critical
  path still the multiplier.
- Found while planning, checked with a scratch program: CSR accesses that should trap do not (logged as **B22**, open).
  The FENCE opcode does not check funct3 either (`fence.i` runs as a no-op); not logged as a bug, the owner will
  research the FENCE implementation later.

## 2026-12-27: B2 fixed, mtime ticks every N cycles instead of N + 1
- `rtl/soc/counter.vhd` (owner-approved plan): `cnt` runs 0..N-1. Rate on the board, `c/mtime` against the host clock,
  line fit over 38 s: 0.98679 MHz before (predicted 0.98684), 0.99995 MHz after.
- Sim: `TICK_CYCLES` 2 -> 3 in `tb_cpu`, `sim/Makefile` and `cache_mem`, so a sim tick is still 3 cycles and the
  goldens and cycle counts had to stay the same. They did.
- New unit bench `counter` (N = 1, 2, 3, 75; `mtime` and `irq` checked in every cycle). It fails for every N on the
  old counter.
- Verification in GHDL: unit 14 + 4 XFAIL; riscv-tests 63 + 2; regression 11/11 and FreeRTOS with `JTAG=1`, cycle counts
  identical; interrupt sweep `STRIDE=5` 0 wrong, 0 hang.
- Loader bitstream: WNS +0.778 ns, WHS +0.070 ns, 0 latches, 0 critical warnings, 8 BRAM, 2536 LUT, 1252 FF.
- Board: riscv-tests 63 + 2; `hw_regress.sh` 9/10 at first, FreeRTOS differed from its golden as expected: the tick is
  750k cycles instead of 760k, so the tasks are preempted elsewhere. Three runs were identical, without the overflow
  hook (B6), and the output is an exact interleaving of the two tasks' texts. `main.hw.txt` re-recorded, then PASS.

## 2026-12-13: B6 fixed, FreeRTOS demo task stacks 256 words
- Owner: every open bug gets fixed before CI (B6, B2, B12, B21), one at a time.
- Measured in a scratch build with 512-word stacks, from the fill patterns (0xa5 tasks, 0xee ISR stack), peaks in bytes:
  task 2 (matmul) 520 in GHDL and on the board, task 1 456 (GHDL) / 488 (board), idle 136, ISR 16. The 512 B stacks
  overflowed (task 2) or came within 24 B of the end (task 1; check method 2 looks at the last 16 B).
- Fix: `TASK_STACK_SIZE` 256 words in `FreeRTOSConfig.h` (DMEM `.bss` +1536 B, `_end` 0x1660 of 0x4000).
- GHDL: output = old golden minus its 2 hook lines; last UART byte at cycle 108992 (was 104556: bigger stacks to fill,
  different preemption points). Board: three identical runs, no hook; the bytes equal the D8 board golden minus its 18
  hook lines, only the interleaving moved. Both goldens updated.
- The demo Makefile does not track `FreeRTOSConfig.h`: after changing it, `make clean` first (the first rebuild kept
  the old stacks). Same family as the stale-program issue logged with D8.

## 2026-12-13: B15 fixed, privileged-spec interrupt model (core deviation D8; also B20)
- D8 (owner-approved, built and verified in a scratch copy first): `mip.MEIP`/`mip.MTIP` are read-only levels
  from the new external interrupt controller (`rtl/soc/irqctl.vhd`, byte 0xFFFF4000) and the timer;
  `clint.vhd` removed; counter `val >= cmp` (B20); `mip` writes are ignored. Software and the sweep handler
  clear their source. Spec basis (Volume II 20250508, 2.1, 3.1.9, 3.1.14, 3.2.1) quoted in the D8 entry.
- Spec review before applying: two stale comments in `trap.vhd` fixed; logged **B21** (interrupt priority
  software > external > timer, spec MEI > MSI > MTI; harmless while MSIP is read-only zero). `mie.MSIE`
  stays writable (allowed).
- New `asm/mip_ro` regression (read-only `mip`, all CSR write forms); `regress.list` takes optional
  `tb_cpu` generics.
- Board goldens re-recorded: `inttest.hw.txt` (timer interrupt through `mtimecmp`, no `mip` write) and FreeRTOS
  `main.hw.txt` (real preemption, B6 stack overflow hook 18 times). The old FreeRTOS golden came from a stopped
  timer: a tick lost to B15 is never raised again (board tick test: old core 0 ticks, D8 82).
- Verification: unit 13 + 4 XFAIL; riscv-tests 63 + 2 (direct, `JTAG=1`, board); regressions 11/11 (direct,
  `JTAG=1`), outputs unchanged, FreeRTOS +1 cycle; board 10/10; full sweep 0 wrong/0 hang, every pulse inside a
  body taken; loader bitstream WNS +0.588 ns, 0 latches, 2534 LUT. The JTAG runs and the full sweep ran on the
  scratch copy; the repo differs from it only by the two `trap.vhd` comments (same bitstream numbers).
- Found on the way: neither `fpga/basys3/Makefile` (`$(ROOT)/sw/%.mif:` has no prerequisites) nor
  `sim/regress.sh` rebuilds a program when its source changes. The first board run loaded a stale `inttest` from
  2026-11-12 and failed; after `make -C sw/c inttest` it passed. Not fixed here; rebuild by hand after
  changing software.

## 2026-12-13: B15 investigated; B19 fixed, MEM takes bubbles while mul/div is busy (core deviation D7)
- B15 root cause (GHDL waveforms via `ghwdump`): the clint's one-cycle pulse is lost when decode is stalled
  (`osext_decode.vhd:69-71`), when decode is flushed (`:73-74`) or when MEM is flushed while the pulse is in EX
  (`osext_mem.vhd:65-66`). Details in `miriv-bugs.md` B15.
- Prototypes (scratch, `STRIDE=5` sweep): "plug the holes" took interrupts twice (load 6, mul/div 10 runs);
  "latch the pulse into mip" lost and duplicated nothing, but exposed **B19** (mul/div copies in MEM write back
  garbage; a trap on the last copy leaves it in `rd`): 7 wrong in mul/div. Its regression moved FreeRTOS by one cycle.
- Privileged spec checked (Volume II 20250508, 3.1.9, 3.1.14, 3.2.1): MEIP/MTIP read-only, set and cleared by the
  controller/timer, trap condition evaluated in bounded time. Owner chose the **spec model** for B15 (D8, next), with
  B19 fixed first as D7. Plan: two commits (D7 cycle-identical, D8 spec model incl. counter `>=` = B20, an external
  interrupt controller at 0xFFFF4000, read-only mip test).
- D7 (owner-approved diff, `ctrl.vhd` + `pipeline.vhd`): `flush_mem <= do_branch or do_mem_alu_busy_stall`, new
  `flush_osext_mem <= do_branch` so the trap cooldown is not restarted by the bubbles.
- D7 verification: unit benches 13 + 4 XFAIL; riscv-tests 63 + 2 allowed (direct, `JTAG=1`, board); regressions
  10/10, identical cycle counts (direct, `JTAG=1`, board); full interrupt sweep passes, every count identical to D5
  (B15 unchanged, as expected); prototype "mip latch" + D7: mul/div
  260/260 taken, 0 wrong. Loader bitstream WNS +0.626 ns, 0 latches, 2580 LUT.

## 2026-12-13: B1 fixed, ALU result `case` without `others` (core deviation D6)
- Investigation: the 32 latches are `R(31:0)` of `alu.vhd` (`when others => null` covers the 5 unused codes of
  the 4-bit enum encoding). Gate = "op is valid", decoded from `execute_inst/op_reg.aluop`, on a BUFG; Q feeds MEM's
  `aluresult_reg`/`zero_reg`. Functionally a wire (op always valid), but `check_timing` showed no_clock on the 32
  gates and 32 unconstrained D pins: the EX -> MEM ALU path had never been timed.
- Owner chose to delete `others` (a new `alu_op_type` value then fails to compile in GHDL and Vivado, checked in
  scratch) over an `others` branch with a simulation assertion (compiles silently, Vivado drops the assert).
- `build.tcl`: the latch allow-list is gone; any latch fails the build.
- Loader bitstream: 0 latches, WNS +0.581 ns, WHS +0.065 ns, 0 critical warnings, 8 BRAM; 2567 LUT, 1267 FF,
  3 BUFG; ALU path +2.744 ns (to `aluresult_reg`), +3.742 ns (to `zero_reg`); check_timing no_clock 0,
  unconstrained 0. Critical path still the multiplier.
- GHDL: unit benches 13 + 4 XFAIL; riscv-tests 63 + 2 allowed, also with `JTAG=1`; `sim/regress.sh` 10/10 with
  identical cycle counts, `JTAG=1 sim/regress.sh` the same.
- Board: `hw_riscv_tests.sh` 63 + 2 allowed, 0 unexpected; `hw_regress.sh` 10/10.

## 2026-12-12: interrupt sweep added to the repo (`sim/irq_sweep.sh`, SKILLS.md S3c)
- The harness used to verify D5 (`sim/build/b11-plan/sweep/`, scratch) becomes `sim/irq_sweep/sweep.S` plus
  `sim/irq_sweep.sh`: it builds the 8 class images, runs one pulse per cycle (`STRIDE` to thin out, `JOBS` for
  parallelism), and fails on any wrong or hanging run, or a class that never takes the interrupt.
- Owner's condition: a skill that says when it is worth running (compute is limited), see S3c.
- Checked: on the current core (D5) `STRIDE=10` passes in all 8 classes in 3 min (16 CPUs, 8 jobs); on the core
  before D5 (36ec8ae) `STRIDE=8` fails class ALU (9 wrong) and CSR (11 wrong), and class ecall hangs already in the
  reference run (B17).

## 2026-12-11: B11, B14, B17, B18 fixed, every trap cancels the instruction in MEM (core deviation D5)
- Owner approved the candidate planned below as one deviation (the four bugs share the cause) and renamed D4's
  `kill_wb` to `cancel`; see `core-deviations.md` D5 (6 core files plus the `csr` unit bench).
- GHDL on the committed tree: riscv-tests 63 passed, 2 expected failures, 0 unexpected; unit benches 13 passed,
  4 XFAIL; `sim/regress.sh` 10/10, every cycle count unchanged (helloworld 729 ... FreeRTOS 104555). The candidate
  (identical apart from the `kill_wb` -> `cancel` rename and one comment) also passed `JTAG=1 sim/riscv_tests.sh`
  and `JTAG=1 sim/regress.sh` with the same results.
- Interrupt sweep (harness `sim/build/b11-plan/sweep/`, scratch; now `sim/irq_sweep.sh`, entry above): one external-interrupt pulse at every cycle of
  the body of each of 8 instruction classes (ALU, load, store+UART, CSR, mul/div, jal/jalr, branch, ecall), about
  2600 runs: 0 wrong signatures, 0 hangs. The previous core (every 8th cycle): wrong signatures in ALU 9, load 7,
  store+UART 11, CSR 11, mul/div 11, jal/jalr 14, branch 1; the ecall class hangs (B17). Pulses that are never
  taken (most in mul/div, jal/jalr, ecall: stalls and flushes) are B15, unchanged.
- Loader bitstream: WNS +0.801 ns, WHS +0.037 ns, 32 known latches, 0 critical warnings, 8 BRAM; 2572 LUT,
  1299 FF; critical path still the multiplier.
- Board (loader bitstream): `hw_riscv_tests.sh` 63 passed, 2 expected failures, 0 unexpected; `hw_regress.sh` 10/10.

## 2026-11-30 (night): planning B11 + B14 (nothing changed in the core yet; done in D5, entry above)
- Owner's goal: every trap cancels the instruction in MEM (write-back and memory access), built on D4's `kill_wb`.
- Findings while planning (details in `miriv-bugs.md`): **B17** a flushed instruction's trap op (mret, exceptions)
  leaks into MEM; **B18** wrong-path CSR writes land. Side effects before WB that a cancel must cover: stores (MEM),
  loads (UART RX FIFO pops on read; a load stalls one cycle in MEM, `busy = D.busy or M.rd`), CSR writes (end of EX).
- Candidate (scratch, saved as `sim/build/b11-plan/candidate.diff`; gitignored, not in the repo):
  1. B17: `csr.vhd` gets a `flush` input; on flush `trapop_reg.mret`, `.csrw`, `.exc_vec` are cleared
     (`int_vec` kept, so interrupt timing is unchanged; that belongs to B15).
  2. B18: `osext_exec.vhd` maps `csrwrite => osext_op_reg.csrwrite and not flush`.
  3. B11/B14: `osext_mem` drives `kill_wb <= raise_trap` (every trap). `mem.vhd` gates WB write, `mem_out.rd/wr`
     and `mem_busy` with it (a trap on a load is taken in its first MEM cycle, before the read is issued).
  4. B14 for CSR instructions: new `trap_op_type.csrw` (set in `osext_decode` when a CSR is written); no trap is
     taken while one is in MEM (`enable`, like `mret` in D2); an interrupt there becomes pending and is taken next.
  5. Unit bench `csr`: connect `flush`, expect `csrw = 0`.
- Result so far in GHDL: riscv-tests 63 + 2 allowed; unit benches 13 + 4 XFAIL; B17 and B18 experiments pass.
- Evidence harness: `sim/build/b11-plan/sweep/` (`sweep.S`: 8 instruction classes ALU, load, store+UART, CSR,
  mul/div, jal/jalr, branch, ecall; a handler that only counts; hashed signature; `sweep.sh`: one ext-irq pulse at
  every cycle). Unattended run started 23:31 (`run_all.sh`, results in `results.txt`): candidate every 5th cycle,
  the current core every 8th, plus the candidate's program regression. Partial result on the current core, class
  ALU: pulses at cycles 1-79 give a wrong signature, 81-142 are never taken; to be analysed.
- Open questions for the owner: rename `kill_wb` (it now also cancels the memory access); whether to fold B17/B18
  into the same deviation (they are trap/flush passing) or commit them first, separately.

## 2026-11-30: B5 fixed (software, `sw/c/util.c` `putnumberhex`)
- The buffer held 7 hex digits plus the terminator; an 8-digit value wrote `s[-1]`. Now `char s[9]`, `cnt = 8`.
- Reproduced on the host with `-fsanitize=bounds -fsanitize-trap=bounds` (no ASan runtime here): traps at
  0x10000000 before, prints all 9 test values (0 ... 0xFFFFFFFF) after. The same test program prints them
  correctly on striv in GHDL.
- No program calls `putnumberhex`, and the FreeRTOS demo has its own `util.c`: `sim/regress.sh` 10/10 with
  unchanged cycle counts, `hw_regress.sh` 10/10.

## 2026-11-30: B9 and B16 fixed, instruction-address-misaligned exception (core deviation D4); goal 4 reached
- Owner chose option B (raise cause 0 in MEM, where the jump is resolved) and approved the diff planned below;
  see `core-deviations.md` D4 (6 files, about 30 lines; includes B16, JALR clears target bit 0).
- riscv-tests: `rv32mi-ma_fetch` passes. **63 passed, 2 expected failures** (`ma_data`, `pmpaddr`, both allowed by
  the spec), 0 unexpected, in GHDL, with `JTAG=1`, and on the board. Every built test passes: **goal 4 reached.**
- Directed test (scratch, not in the repo): 10 trapping jumps/taken branches (jal, jal x0, jalr +2/+3/misaligned
  base, beq/bne/bge/blt/bgeu/bltu) give mcause 0, mepc = the jump, `rd` unchanged; 4 not-taken branches to a
  misaligned target do not trap; `jalr` offset 1 leaves link and `auipc` even. Passes on D4 in GHDL and on the
  board; the previous core fails at its first case. The B8 directed test passes on the board too.
- Program regressions direct and with `JTAG=1`: 10/10, cycle counts unchanged. Unit benches 13 + 4 XFAIL.
  `hw_regress.sh` 10/10.
- Loader bitstream: WNS +0.462 ns, WHS +0.060 ns, 32 known latches, 0 critical warnings, 8 BRAM; 2584 LUT (+42),
  1333 FF (+36).
- Owner's order for what follows: B5, then B11 + B14 (every trap cancels the MEM instruction's write-back, built
  on D4's `kill_wb`), then investigate B1, then B15; B12 stays open; CI (goal 5) after that. Recorded in `AGENTS.md`.

## 2026-11-30: planning B9 (nothing changed in the core yet)
- Owner's suggestion: carry a cause-0 exception through the core in the osext types. Checked against the spec
  and `rv32mi-ma_fetch`: the exception belongs to the jump/branch (mepc = the jump, its `rd` not written), not
  to the fetched target, and only MEM knows both the final target and whether a branch is taken. Fetch can
  see the target only for a predicted JAL.
- Candidate (scratch only, 6 files, about 30 lines): `osext_mem` derives `exc_instr_misaligned` from
  `pc_new_reg(1)` and the branch outcome and feeds `exc_vec(0)` into `trap.vhd` (new cause-0 branch, mepc = the
  jump); new `osext_mem_in_type.kill_wb` lets `mem.vhd` cancel the jump's link write; `exec.vhd` clears bit 0
  of the JALR target (B16, needed by `ma_fetch` test 4). Result in GHDL: all riscv-tests pass (63 + 2 allowed
  failures).
- Found: `mem.vhd` passes `wbop_reg` to WB even when the instruction in MEM traps, which is the mechanism behind
  B11 (and probably B14). The candidate cancels the write for cause 0 only; widening it is a separate decision.
- New: B16 (JALR does not clear target bit 0) in `miriv-bugs.md`.

## 2026-11-30: B8 fixed, reserved OP-IMM shift encodings are illegal (core deviation D3)
- Candidate from 2026-11-16 re-checked on a scratch copy, reviewed and approved by the owner; 6 added lines
  in `rtl/core/decode.vhd`, see `core-deviations.md` D3.
- riscv-tests: `rv32mi-shamt` passes. 62 passed, 3 expected failures (`ma_data`, `pmpaddr` allowed by the
  spec; `ma_fetch` = B9), 0 unexpected: in GHDL, with `JTAG=1`, and on the board (`hw_riscv_tests.sh`).
- Directed test (scratch, not in the repo): 8 reserved shift encodings trap with mcause 2 and the right mepc,
  5 legal shifts run without a trap. Passes on D3; the previous core fails at the first reserved encoding.
- Program regressions direct and with `JTAG=1`: 10/10, cycle counts unchanged. Unit benches 13 + 4 XFAIL.
  `hw_regress.sh` 10/10.
- Loader bitstream: WNS +0.423 ns, WHS +0.065 ns, 32 known latches, 0 critical warnings, 8 BRAM;
  2542 LUT (-15), 1297 FF (-37; placement variation in the multiplier `_replica` copies, as before).
- Gotcha: `rsync --exclude=miriv` also skips `sw/freertos/.../portable/.../miriv/`; anchor it (`--exclude=/miriv`)
  when copying the repo to a scratch directory.

## 2026-11-18: B10 and B13 fixed, spec-compliant trap entry / mret (core deviation D2)
- Diff (4 files in `rtl/core/osext`) reviewed and approved by the owner before it went in; see `core-deviations.md` D2.
- riscv-tests: `rv32mi-sbreak` passes; `rv32mi-ma_fetch` now fails test 2 instead of hanging (B9). 61 passed,
  4 expected failures, 0 unexpected, in GHDL and on the board. `rv32mi-scall` takes 4 cycles more (MPP reads M,
  so the test takes its M-mode branch).
- Directed tests (scratch, not in the repo): MIE/MPIE/MPP on reset, trap entry and mret, a pending timer
  interrupt held back by MIE = 0 and taken on the first instruction after mret, ebreak nested in an ecall
  handler with software save/restore of mepc/mstatus. Pass on D2, fail on the previous core.
- Interrupt sweep (one external-interrupt pulse at each of 801 cycles around an ecall loop): D2 classifies every
  position exactly like the previous core, so removing `trapped_reg` opened no window. The sweep uncovered
  B14 and B15 (pre-existing, logged).
- Program regressions direct and with `JTAG=1`: 10/10, cycle counts unchanged. Unit benches 13 + 4 XFAIL after
  updating the `csr` (5 vectors) and `trap` (15 vectors) references to spec behaviour; the trap values were
  computed from the spec rule.
- Board: `hw_riscv_tests.sh` 61/4; `hw_regress.sh` 10/10 after the expected golden change of `c/inttest`
  (`old mstatus: 0 -> 6144`, `new mstatus: 8 -> 6152`, i.e. MPP = 11; nothing else in the output changed).
- Loader bitstream: WNS +0.284 ns (critical path still the multiplier, as before: placement variation),
  WHS +0.057 ns, 32 known latches, 0 critical warnings, 8 BRAM; 2557 LUT (+49), 1334 FF (-30). Register-level
  comparison against a baseline built from the commit before: +`mstatus[7]` in csr, +`trapop.mstatus[7]` in the
  MEM pipeline register, -`trapped_reg`; the rest is Vivado's `_replica` copies of the multiplier operands
  (68 before, 37 now).

## 2026-11-18: B10 redirected by the owner
- The "second enable" candidate for B10 is rejected: the owner wants a spec-compliant implementation, with
  B13 (MPIE) in the same change and `trapped_reg` removed; interrupts masked by `mstatus.MIE` alone.
- The FreeRTOS port already expects spec behaviour: it saves `mstatus` "for the MPIE bit" and builds each
  task's initial `mstatus` with MPIE|MPP (0x1880). Today those bits are dropped by `MSTATUS_MASK`.

## 2026-11-16: planning B10 and B8 (nothing changed in the core yet)
- Owner's order: B10 before B8, because with a B8 fix `rv32mi-shamt` traps correctly and then hangs in the
  handler's `ecall` (B10).
- **B10 root cause:** `osext_mem.vhd` passes `enable => not (cooldown or trapped_reg)` to the trap unit, and
  `trap.vhd` gates exceptions and interrupts alike with it. `trapped_reg` stays set from a trap until `mret`,
  so no exception is taken inside a handler.
- **B10 candidate (tried on scratch copies only):** second enable input on `trap.vhd`; exceptions use
  `not cooldown`, interrupts keep `not (cooldown or trapped_reg)`. 5 changed lines in `trap.vhd`, 2 in
  `osext_mem.vhd`. Result in GHDL: `rv32mi-sbreak` passes, `rv32mi-ma_fetch` fails test 2 instead of hanging,
  all other riscv-tests as before, FreeRTOS demo output and cycle count unchanged (104555).
- **B8 candidate (scratch only):** in `decode.vhd` `OPC_OP_IMM`, funct3 001 requires funct7 = 0000000, funct3 101
  requires 0000000 (SRLI) or 0100000 (SRAI), everything else sets `exc_illegal`. With both candidates
  `rv32mi-shamt` passes. Directed test (8 reserved encodings, 5 legal shifts) passes.
- New findings logged in `miriv-bugs.md`: B11 (illegal instructions still write rd), B12 (OP funct7), B13
  (mstatus without MPIE/MPP; mret always sets MIE).
- Note on the test environment: it decides pass/fail from `a0`, upstream's env/p from TESTNUM (gp). The
  PASS/FAIL macros set both, so results agree; `rv32mi-scall` passes through the environment's ecall path in
  both, as its source says.

## 2026-11-15 (night): B7 fixed, mscratch is a read/write register (core deviation D1)
- `rtl/core/osext/csr.vhd`: the `MSCRATCH_ADR` branch reads and writes `mscratch` like `mtvec` (2 statements
  in place of `null`). Planned and approved by the owner first. Diff and scope: `core-deviations.md` D1.
- riscv-tests: `rv32mi-csr` passes. Now 60 passed, 5 expected failures, 0 unexpected, in `sim/riscv_tests.sh`
  and on the board (`hw_riscv_tests.sh`).
- Directed mscratch test (scratch, not in the repo): passes on the fixed core, fails on the previous one.
- Nothing else moved: `sim/regress.sh` and `JTAG=1 sim/regress.sh` 10/10 with the same cycle counts as before
  (helloworld 729, md5 64492, sort 4473, multiply 94291, towers 31357, powers 576713, matmul 250065,
  primesieve 88657, send_uart 32, FreeRTOS 104555); unit benches 13 pass + 4 XFAIL; `hw_regress.sh` 10/10.
- Loader bitstream: WNS +0.539 ns, WHS +0.066 ns, 32 known latches, 0 critical warnings, 8 BRAM.
  2508 LUT (+24), 1364 FF (+100). The 100 are the 32 mscratch bits plus 68 `_replica` copies that Vivado's
  physical optimisation made of the existing `muldiv2` operand registers `A_reg`/`B_reg` (checked by listing
  the registers of both routed checkpoints; a baseline built from the commit before reproduces 2484 / 1264).
- Seen on the side, with and without the fix: an `ecall` whose `mtvec` points right behind it, followed by a
  second `ecall` without `mret`, hangs. Added to B10 as possibly related.
- Gotcha: `( a ) & ( b ) & ( c ) & wait` as one background command ran only the first job here. Start
  parallel jobs as separate background commands.

## 2026-11-15 (night): goal 4, upstream riscv-tests run in sim and on the board
- `sw/riscv-tests`: upstream as a git submodule pinned to 3df703c, striv environment (`env/riscv_test.h`,
  `link.ld`: machine mode only, result on the UART), Makefile building 65 tests (rv32ui 41, rv32um 8, rv32mi 16;
  `fence_i` not built).
- `sim/riscv_tests.sh`: 59 passed, 6 expected failures, 0 unexpected (28 s, parallel); the same with `JTAG=1`.
  `fpga/basys3/hw_riscv_tests.sh` on the board: the same 59 / 6, in 48 s.
- The six failures were triaged with small experiments: 2 are allowed by the spec (misaligned data access
  traps; no PMP), 4 are core bugs, logged as B7-B10 in `miriv-bugs.md` (mscratch/mtval not writable, slli
  shamt[5], no misaligned-fetch exception, ecall lost after ebreak).
- Owner's decision: goal 4 counts as reached only when B7-B10 are fixed, one at a time, starting with B7;
  core changes are reviewed strictly by the owner. `fence_i` stays skipped until Zifencei is implemented.
- `sim/riscv_tests.list` holds the expected failures; an unexpected pass fails the run too.

## 2026-11-15 (late): board regression on the reformatted design; core identity check retired
- `fpga/basys3/hw_regress.sh` 10/10 on the loader bitstream built from the reformatted sources
  (minicom closed this time).
- `scripts/check_core_identical.sh` removed on the owner's decision: goals 1 to 3 are reached and the
  owner verified the functionality. Entries below that mention the check describe the state at that time.
- `rtl/soc/ram.vhd` keeps its shared variable (owner: leave it alone).

## 2026-11-15 (late): VHDL code style applied to all VHDL (not a goal)
- `scripts/format_vhdl.sh` (GHDL's `ghdl fmt` + `scripts/vhdl_tokens.py`): 2-space indentation, reserved
  words in lower case, no parentheses around if/elsif conditions, no tabs. See `code-style.md`.
- First `rtl/core` and `rtl/soc` (49 files), then on request also `sim/` and `fpga/` (16 files; all 65
  tracked VHDL files are covered, and the script fails on a file it does not know). `rtl/core` is no longer byte-identical to `miriv/vhdl` but token-identical;
  `scripts/check_core_identical.sh` now checks that.
- No behaviour change, checked four ways: token comparison of every file with its original;
  `sim/regress.sh` and `JTAG=1 sim/regress.sh` 10/10 with the same cycle counts as before; unit benches
  13 pass + 4 XFAIL; loader bitstream rebuilt with identical figures (2484 LUT, 1264 FF, 8 BRAM,
  WNS +0.376 ns, WHS +0.059 ns, 32 known latches).
- Board: verified loads (read-back) of FreeRTOS and helloworld on the new bitstream pass. `hw_regress.sh`
  could not judge the UART output: the owner's minicom was open on /dev/ttyUSB1 and took the bytes
  (all ten captures empty). Rerun it with the port free.
- Strict VHDL-2008 (GHDL without `-frelaxed`): everything passes except the shared variable in
  `rtl/soc/ram.vhd` (Vivado's dual-port block RAM template). Left as it is; changing it is a design change.
- GHDL gotcha: `ghdl fmt` 6.0.0 fails on `when <constant array> =>`; worked around in the script.

## 2026-11-15 (night): README, repository goes public
- `README.md` written (origin, state, quick start, layout, guide to the docs, third-party code).
- Remote: https://github.com/strlst/striv (`origin`, over SSH). No licence file chosen yet (owner's decision).

## 2026-11-15 (evening): goal 3 reached, loads take about 0.1 s
- Loader session: a Vivado process kept open (`fpga/basys3/server.tcl`, client `striv-session`),
  used by `make load|run|peek`. Warm load about 0.1 s wall-clock (was about 13 s); the first load
  starts the session in about 10 s. `hw_regress.sh` 10/10 in 1 min 35 s (was 4 min).
- The session holds only Vivado + hw_server; the JTAG target is opened per request, so other tools
  can use the cable. Details, protocol and tests in `jtag-loader.md`.
- Host scripts share `fpga/basys3/jtag_lib.tcl`; `load.tcl`/`peek.tcl` remain as one-shot wrappers
  (`SESSION=0`). No RTL change, no new bitstream.

## 2026-11-15 (later): new goal 3 inserted by the owner
- Faster program loading (keep a Vivado session open across loads) comes before riscv-tests;
  the later goals move back by one. helloworld now prints "Hello, StRiV" (goldens refreshed).

## 2026-11-15: goal 2 reached, programs load over JTAG without re-synthesis
- Loader as in miriv (hold, write DMEM/IMEM, run) on three BSCANE2 user registers; details and
  numbers in `jtag-loader.md`. `make -C fpga/basys3 load|run PROG=x` takes about 13 s (0.1-0.3 s of
  it is the load; the rest is Vivado starting and exiting) instead of a 5-minute build.
- Board: `hw_regress.sh` 10/10 on one loader bitstream (WNS +0.376 ns); reload test and read-back
  verify pass; baked bitstreams (`bit-baked`/`run-baked`) still work.
- Sim: `sim/regress.sh` and `JTAG=1 sim/regress.sh` 10/10 with identical cycle counts; unit 13 pass
  + 4 XFAIL (new bench `jtag_mem`); core still identical to miriv.
- Two problems found on the board, neither visible in simulation:
  - Vivado's hardware manager scans the USER registers itself; this overwrote DMEM words 0..3.
    Fixed with a key in the address scan (unarmed scans do nothing).
  - `make run` lost the first UART bytes now and then (race between "CPU held" marker and the
    capture). Fixed with an acknowledge file.
- This also removes the old limitation that a reset did not restore `.data`/`.bss`: a reload does.
  btnC alone still restarts on the modified memory.

## 2026-11-12: goal 1 re-verified from scratch; goals restructured
- Clean rebuild of all software with /opt/riscv, all 10 bitstreams rebuilt (WNS +0.633 ns each).
- sim/regress.sh 10/10 (cycle counts unchanged), sim/unit/run.sh 12 pass + 4 XFAIL,
  check_core_identical OK, **fpga/basys3/hw_regress.sh 10/10 on the board**.
- AGENTS.md: memory upkeep is now a standing rule, not a goal. New goal 2 = program loading
  without re-synthesis (owner's direction: JTAG loader as in miriv, hold the CPU in reset, write
  IMEM/DMEM, release). Only miriv/ material may be copied into the repo.

## 2026-11-11: toolchain installed at /opt/riscv (owner); builds verified from PATH

## 2026-11-10: goal 1 reached (session 1, later)
- Toolchain: xPack riscv-none-elf-gcc 15.2.0-1 (sha256 aaaa8060...3758). Builds need `-std=gnu17`
  (GCC 15 defaults to C23).
- **Board (Basys 3 @ 75 MHz), `fpga/basys3/hw_regress.sh`: 10/10 PASS**: helloworld, md5
  (RFC 1321 self-test), sort, multiply, towers, powers, matmul, primesieve (byte-exact against a host
  build), inttest, FreeRTOS demo (primesieve + matmul tasks; results checked by hand).
- Also verified on the board, not in hw_regress (timing-dependent output):
  - mtime: polled timer, one line per 2 s; measured rate 0.98691 MHz (miriv-bugs B2)
  - vecinttest: vectored mtvec, ecall/ebreak, software, external and timer interrupts (timer every 10 s as programmed)
  - FreeRTOS **preemptive** variant (scratch build, not committed): the demo's commented-out
    task1/task2 (vTaskDelay 1 s / 2 s) with the tick hook enabled. Correct 2:1 cadence and ~100 ticks/s
- GHDL regression (`sim/regress.sh`) covers 10 programs; FreeRTOS in sim shows miriv-bugs B6.
- Timing baselines (sim, cycles to the last UART write): md5 64492, sort 4473, multiply 94291, towers 31357,
  powers 576713, matmul 250065, primesieve 88657.
- GHDL speed is about 4k cycles/s (mcode). That is fine for these programs; riscv-tests may need optimization (GHDL llvm/gcc backend, -O2).
- Known limitations: no program reload without re-synthesis (`updatemem` or a UART loader would fix that).
  The btnC reset doesn't restore .data/.bss (BRAM keeps the modified contents; miriv reloaded over JTAG). Not tested by hand yet.

## 2026-11-10: goal 1 bring-up (session 1)
- Fresh repo; the old riscv-bt history is kept at `.git-riscv-bt/`. `.gitignore`
  reference entries are anchored (`/miriv`), because the FreeRTOS port directory is also called `miriv`.
- rtl/core imported verbatim. GHDL 6.0.0 analyzes and elaborates it (only `-Whide` warnings).
- rtl/soc written (see porting.md). Hand-assembled UART smoke test ("Hi") passes in GHDL with
  both the sim UART and the synthesizable UART (`REAL_UART=1`).
- Unit benches: 11 pass, 4 XFAIL with stale references (unit-tests.md).
- Vivado 2023.2 empty-memory build: timing met at 75 MHz (WNS +0.633 ns), 2365 LUT /
  1144 FF / 8 BRAM tiles. ALU latch logged as miriv-bugs B1. JTAG programming works.
- Toolchain: xPack riscv-none-elf-gcc 15.2.0-1 (see toolchain.md).
- Gotcha: `while pgrep -f "pattern"` wait loops match their own command line and never end; use `pgrep -x`/PIDs or the tool's background notifications instead.
