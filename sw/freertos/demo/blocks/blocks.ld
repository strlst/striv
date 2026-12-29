/* Memory of striv: 16 KiB of instructions, 16 KiB of data. The linker stops if the program does not fit. */
MEMORY {
    imem (rx) : ORIGIN = 0x40000000, LENGTH = 16K
    dmem (rw) : ORIGIN = 0x00000000, LENGTH = 16K
}
ENTRY(_start)

boot_stack_size = 512;  /* for main() until the scheduler starts */

SECTIONS {
    .text : {
        KEEP(*(.text.crt0))
        *(.text .text.*)
    } > imem

    /* not at address 0, so that no object has the address NULL */
    .rodata 4 : {
        *(.rodata .rodata.* .srodata .srodata.*)
        *(.sdata.pullNextTime)  /* port.c: not declared const, but never written */
        . = ALIGN(4);           /* hex2mif.pl takes whole words */
    } > dmem
    __global_pointer$ = 0x800;

    /* A reset does not load the data memory again, so a variable with an initial value would keep the
       last one. crt0.S clears .bss; everything else has to be set by the program. */
    .data : {
        *(.data .data.* .sdata .sdata.*)
    } > dmem
    ASSERT(SIZEOF(.data) == 0, "initialised writable data is not restored by a reset")

    .bss (NOLOAD) : ALIGN(4) {
        __bss_start = .;
        *(.sbss .sbss.* .bss .bss.* COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > dmem

    boot_stack_top = ORIGIN(dmem) + LENGTH(dmem);
    ASSERT(__bss_end <= boot_stack_top - boot_stack_size, "no room for the stack of main()")

    /DISCARD/ : { *(.eh_frame .comment .note.*) }
}
