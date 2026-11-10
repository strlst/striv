# striv: shared RISC-V toolchain settings for all software builds.
#
# Default: xPack riscv-none-elf-gcc on PATH (see docs/notes/toolchain.md).
# A riscv-gnu-toolchain build works too:  make RISCV_PREFIX=/opt/.../riscv32-unknown-elf-
RISCV_PREFIX ?= riscv-none-elf-
ARCH_FLAGS   ?= -march=rv32im_zicsr -mabi=ilp32
