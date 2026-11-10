include ../../../toolchain.mk
PREFIX=$(RISCV_PREFIX:%-=%)

AS=$(PREFIX)-as
CC=$(PREFIX)-gcc $(ARCH_FLAGS) $(CSTD)
LD=$(PREFIX)-gcc $(ARCH_FLAGS) -nostartfiles -Wl,--omagic,--entry,_start,-Ttext=0x40000000,--section-start,.rodata=4
AR=$(PREFIX)-ar
OBJCOPY=$(PREFIX)-objcopy
OBJDUMP=$(PREFIX)-objdump -d
HEX2MIF=../../../c/hex2mif.pl

# some object files are automatically compiled as needed using an implicit target rule:
# $(CC) $(CPPFLAGS) $(CFLAGS) -c
# https://www.gnu.org/software/make/manual/html_node/Catalogue-of-Rules.html#Catalogue-of-Rules
# in this case util.o
#CFLAGS=-O0 -save-temps
CFLAGS=-Os -save-temps
CPPFLAGS=$(INCLUDE_DIRS)

FREERTOS_DIR        := ../../../freertos
FREERTOS_SOURCE_DIR := $(FREERTOS_DIR)/source
PORTABLE_DIR        := $(FREERTOS_SOURCE_DIR)/portable/riscv32-unknown-elf-gcc/miriv
MEMMANG_DIR         := $(FREERTOS_SOURCE_DIR)/portable/memmang
INCLUDE_DIRS        := -I.
INCLUDE_DIRS        += -I$(FREERTOS_DIR)/source/include
INCLUDE_DIRS        += -I$(FREERTOS_DIR)/source/portable/riscv32-unknown-elf-gcc/miriv

# list of files to compile at $(FREERTOS_SOURCE_DIR)
FREERTOS_C_TARGETS = list.o tasks.o

all: main main.elf.s size

main: main.imem.mif main.dmem.mif

main.elf: libc.a crt0.o main.o
	$(LD) $^ -L. -lc -o $@

lib: libc.a

libc.a: util.o $(FREERTOS_C_TARGETS) port.o portASM.o
	$(AR) rc $@ $^

$(FREERTOS_C_TARGETS): %.o: $(FREERTOS_SOURCE_DIR)/%.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $^ -o $@

port.o: $(PORTABLE_DIR)/port.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $^ -o $@

portASM.o: $(PORTABLE_DIR)/portASM.S
	$(CC) $(CPPFLAGS) $(CFLAGS) -DportasmHANDLE_INTERRUPT=external_interrupt_handler -c $^ -o $@

heap_%.o: $(MEMMANG_DIR)/heap_%.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $^ -o $@

%.imem.hex: %.elf
	$(OBJCOPY) -j .text -O ihex $< $@

%.dmem.hex: %.elf
	$(OBJCOPY) -R .text -O ihex $< $@

%.mif: %.hex
	$(HEX2MIF) < $< > $@

# targets used for analysis

main.elf.s: main.elf
	$(OBJDUMP) $^ > $@

%.instr: %.s
	tail -n +7 $^ | awk 'NF=3 { print $$3 }' | sort | uniq -c | sort -h > $@

%.csr: %.s
	grep csr $^ | awk '{ $$1=""; $$2=""; print; }' > main.elf.csr

freq: main.elf.instr main.elf.csr

size: main
	@echo "total memory consumption:"
	@echo "	IMEM: $$(wc -l $^.imem.mif) words"
	@echo "	DMEM: $$(wc -l $^.dmem.mif) words"

# target used for clean up

clean:
	rm -rf libc.a *.s *.o *.i *.elf *.hex *.mif *.instr *.csr

.PRECIOUS: %.o
.PHONY: all lib main size
