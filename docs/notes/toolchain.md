# Toolchain

## RISC-V GCC
- **xPack GNU RISC-V Embedded GCC 15.2.0-1** (`riscv-none-elf-*`), linux-x64, from
  https://github.com/xpack-dev-tools/riscv-none-elf-gcc-xpack/releases/tag/v15.2.0-1
  - tarball sha256 `aaaa8060c914851a3e5ee1ba82cc3d6f80972f90638a05c6e823a37557a33758`, 413 MiB
  - installed (2026-11-11) at `/opt/xpack-riscv-none-elf-gcc-15.2.0-1`, `/opt/riscv` -> it. Reinstall: `sudo tar xzf xpack-...-linux-x64.tar.gz -C /opt && sudo ln -sfn /opt/xpack-riscv-none-elf-gcc-15.2.0-1 /opt/riscv`;
    the owner's PATH already contains `/opt/riscv/bin`
  - `-march=rv32im_zicsr -mabi=ilp32` selects the `rv32im/ilp32` multilib (newlib)
- The thesis used riscv-collab `riscv-gnu-toolchain` built as `riscv32-unknown-elf` in
  `/opt/ddca/riscv` (rv32i) and `/opt/ddca/riscvm` (rv32im). That still works:
  `make RISCV_PREFIX=/opt/ddca/riscvm/bin/riscv32-unknown-elf-`.
- Gotchas with GCC 15:
  - It defaults to C23, so `int f();` means `f(void)`. `sw/toolchain.mk` sets `CSTD=-std=gnu17`.
  - `-march` must name `_zicsr` explicitly for the csr instructions.
  - Linking with `-N` warns `LOAD segment with RWX permissions`; this is expected.
  - asm is linked with plain `ld`, so it needs `-m elf32lriscv`.
- CI: fetch the same pinned tarball and check the sha256. No riscv64 toolchains, no clang.

## Simulator
- GHDL 6.0.0 (Void package `ghdl`, mcode backend), `--std=08 -frelaxed`.
- Speed: about 4k cycles/s for core + devices.

## Vivado
- 2023.2 at `/media/programs/xilinx/Vivado/2023.2` (on PATH). Batch, non-project flow.
