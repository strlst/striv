/* striv: memory layout for the riscv-tests. Code goes to IMEM (0x40000000),
   everything else to DMEM. Data starts at 0x10 so that no object has address 0. */
OUTPUT_ARCH("riscv")
ENTRY(_start)
SECTIONS
{
  . = 0x40000000;
  .text : { *(.text.init) *(.text) *(.text.*) }
  . = 0x00000010;
  .data : { *(.data) *(.data.*) *(.rodata*) *(.sdata*) *(.bss) *(.sbss*) }
  _end = .;
}
