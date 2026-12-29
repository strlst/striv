# striv: falling-blocks game for the PmodOLEDrgb (docs/notes/game-demo.md)
#
#   make                        main: the game; selfplay: plays itself, the same in simulation and on the board
#   make host-test              test the game logic and the drawing on the host
#   make host-test PICTURES=d/  the same, and write pictures of the screens to d/*.ppm
#   make goldens                write the golden files of selfplay from a native run
include ../../../toolchain.mk

SOURCE   := ../../source
PORT     := $(SOURCE)/portable/riscv32-unknown-elf-gcc/miriv
HEX2MIF  := ../../../c/hex2mif.pl
GOLDEN   := ../../../../sim/golden/freertos/demo/blocks/selfplay

CC       := $(RISCV_PREFIX)gcc
CPPFLAGS := -I. -I$(SOURCE)/include -I$(PORT) $(DEFINES)
# the loops in memcpy and memset must not become calls of themselves
CFLAGS   := $(ARCH_FLAGS) $(CSTD) -Os -Wall -Wextra -ffunction-sections -fdata-sections -fno-tree-loop-distribute-patterns
LDFLAGS  := -nostdlib -Wl,--gc-sections,-T,blocks.ld

KERNEL   := tasks.o list.o queue.o port.o portASM.o
COMMON   := crt0.o game.o draw.o log.o util.o $(KERNEL)
HEADERS  := $(wildcard *.h)
vpath %.c $(SOURCE) $(PORT)
vpath %.S $(PORT)

all: main.imem.mif main.dmem.mif selfplay.imem.mif selfplay.dmem.mif
main: main.imem.mif main.dmem.mif
selfplay: selfplay.imem.mif selfplay.dmem.mif

%.o: %.c $(HEADERS) Makefile
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@

selfplay.o: main.c $(HEADERS) Makefile
	$(CC) $(CPPFLAGS) $(CFLAGS) -DSELFPLAY -c $< -o $@

$(KERNEL): CFLAGS += -Wno-unused-parameter

%.o: %.S Makefile
	$(CC) $(CPPFLAGS) $(ARCH_FLAGS) -DportasmHANDLE_INTERRUPT=external_interrupt_handler -c $< -o $@

%.elf: %.o $(COMMON) blocks.ld
	$(CC) $(ARCH_FLAGS) $(LDFLAGS) $< $(COMMON) -lgcc -o $@
	@$(RISCV_PREFIX)size -A $@ | awk -v name=$* '/^\.text/ {t=$$2} /^\.(rodata|bss)/ {d+=$$2} \
		END {printf "%s: IMEM %d of 16384 bytes, DMEM %d\n", name, t, d}'

%.imem.hex: %.elf
	$(RISCV_PREFIX)objcopy -j .text -O ihex $< $@

%.dmem.hex: %.elf
	$(RISCV_PREFIX)objcopy -j .rodata -O ihex $< $@

%.mif: %.hex
	$(HEX2MIF) < $< > $@

HOST_CC     ?= cc
HOST_CFLAGS := -std=gnu17 -O1 -g -Wall -Wextra -Wno-sign-compare -fsanitize=undefined,bounds-strict -fsanitize-trap=all
HOST_DIR    := host/build

$(HOST_DIR)/test_game: host/test_game.c game.c draw.c $(HEADERS)
	@mkdir -p $(HOST_DIR)
	$(HOST_CC) $(HOST_CFLAGS) -o $@ host/test_game.c game.c draw.c

$(HOST_DIR)/selfplay: host/selfplay.c game.c draw.c log.c $(HEADERS)
	@mkdir -p $(HOST_DIR)
	$(HOST_CC) $(HOST_CFLAGS) -o $@ host/selfplay.c game.c draw.c log.c

host-test: $(HOST_DIR)/test_game $(HOST_DIR)/selfplay
	$(HOST_DIR)/test_game $(PICTURES)
	$(HOST_DIR)/selfplay $(HOST_DIR)/selfplay.ppm > $(HOST_DIR)/selfplay.txt
	cmp $(HOST_DIR)/selfplay.txt $(GOLDEN).txt
	cmp $(HOST_DIR)/selfplay.ppm $(GOLDEN).ppm

goldens: $(HOST_DIR)/selfplay
	@mkdir -p $(dir $(GOLDEN))
	$(HOST_DIR)/selfplay $(GOLDEN).ppm > $(GOLDEN).txt

clean:
	rm -rf $(HOST_DIR) *.o *.elf *.hex *.mif

.PRECIOUS: %.o %.elf
.PHONY: all main selfplay host-test goldens clean
