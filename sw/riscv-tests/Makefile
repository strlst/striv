# striv: build the upstream riscv-tests (isa/) for striv.
#
#   make                 all tests of rv32ui, rv32um, rv32mi -> build/<suite>-<test>.{elf,imem.mif,dmem.mif}
#   make list            print the test names
#   make build/rv32ui-add.imem.mif
#
# upstream/ is a git submodule (riscv-software-src/riscv-tests, with its own
# submodule env/ for encoding.h):  git submodule update --init --recursive
# Our environment (env/riscv_test.h, env/link.ld) replaces upstream's env/p.
# Run them: sim/riscv_tests.sh (GHDL), fpga/basys3/hw_riscv_tests.sh (board).
include ../toolchain.mk
PREFIX  = $(RISCV_PREFIX:%-=%)
CC      = $(PREFIX)-gcc $(ARCH_FLAGS)
OBJCOPY = $(PREFIX)-objcopy
UP      = upstream
SUITES  = rv32ui rv32um rv32mi
# fence_i needs Zifencei (not in rv32im_zicsr) and writes code as data
SKIP    = rv32ui-fence_i

ifeq ($(wildcard $(UP)/env/encoding.h),)
$(error $(UP) is empty: run "git submodule update --init --recursive")
endif

include $(foreach s,$(SUITES),$(UP)/isa/$(s)/Makefrag)
TESTS := $(filter-out $(SKIP),$(foreach s,$(SUITES),$(addprefix $(s)-,$($(s)_sc_tests))))

all: $(TESTS:%=build/%.imem.mif) $(TESTS:%=build/%.dmem.mif)

list:
	@for t in $(TESTS); do echo $$t; done

# build/rv32ui-add.elf <- upstream/isa/rv32ui/add.S
.SECONDEXPANSION:
suite = $(firstword $(subst -, ,$(1)))
build/%.elf: $(UP)/isa/$$(call suite,$$*)/$$(subst $$(call suite,$$*)-,,$$*).S env/riscv_test.h env/link.ld
	@mkdir -p build
	$(CC) -static -mcmodel=medany -fvisibility=hidden -nostdlib -nostartfiles \
		-Ienv -I$(UP)/env -I$(UP)/isa/macros/scalar -Tenv/link.ld $< -o $@

build/%.imem.hex: build/%.elf
	$(OBJCOPY) -j .text -O ihex $< $@

build/%.dmem.hex: build/%.elf
	$(OBJCOPY) -R .text -O ihex $< $@

build/%.mif: build/%.hex
	../asm/hex2mif.pl < $< > $@

clean:
	$(RM) -r build

.PRECIOUS: build/%.elf
.PHONY: all list clean
