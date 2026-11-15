# striv GHDL simulation flow
#
#   make compile                                   analyze + elaborate tb_cpu
#   make sim IMEM=x.imem.mif DMEM=x.dmem.mif       run one program, prints output.txt
#   make run PROG=c/helloworld                     same, picks sw/<PROG>.{imem,dmem}.mif
#   make regress                                   run all programs in regress.list against golden/
#
# Options: MAX_CYCLES=n IDLE_CYCLES=n TICK_CYCLES=n WAVE=1 (writes build/wave.ghw)
#          JTAG=1 (load the program through the JTAG loader; JTAG_ZERO=1 also clears DMEM first)
#          REAL_UART=1 (synthesizable UART + bit-level RX decoder instead of the sim UART)

ROOT       := $(abspath ..)
BUILD      := $(ROOT)/sim/build
GHDL       ?= ghdl
GHDLFLAGS  := --std=08 --workdir=$(BUILD) -frelaxed -Wno-hide -Wno-shared
TOP        ?= tb_cpu

MAX_CYCLES  ?= 2000000
IDLE_CYCLES ?= 0
TICK_CYCLES ?= 2

HASH := \#
strip_f = $(addprefix $(ROOT)/,$(shell grep -v -e '^[[:space:]]*$(HASH)' -e '^[[:space:]]*$$' $(1)))
SRCS := $(call strip_f,$(ROOT)/rtl/core.f) \
        $(call strip_f,$(ROOT)/rtl/sim.f) \
        $(call strip_f,$(ROOT)/rtl/soc.f) \
        $(ROOT)/sim/tb/tb_cpu.vhd

ifdef PROG
IMEM := $(ROOT)/sw/$(PROG).imem.mif
DMEM := $(ROOT)/sw/$(PROG).dmem.mif
endif

RUNFLAGS := -gMAX_CYCLES=$(MAX_CYCLES) -gIDLE_CYCLES=$(IDLE_CYCLES) -gTICK_CYCLES=$(TICK_CYCLES)
ifdef IMEM
RUNFLAGS += -gIMEM=$(abspath $(IMEM))
endif
ifdef DMEM
RUNFLAGS += -gDMEM=$(abspath $(DMEM))
endif
ifdef REAL_UART
RUNFLAGS += -gREAL_UART=true
endif
ifdef JTAG
RUNFLAGS += -gLOAD_VIA_JTAG=true
endif
ifdef JTAG_ZERO
RUNFLAGS += -gJTAG_ZERO=true
endif
ifdef WAVE
RUNFLAGS += --wave=$(BUILD)/wave.ghw
endif

all: compile

$(BUILD)/.compiled: $(SRCS) Makefile
	@mkdir -p $(BUILD)
	$(GHDL) -i $(GHDLFLAGS) $(SRCS)
	$(GHDL) -m $(GHDLFLAGS) $(TOP)
	@touch $@

compile: $(BUILD)/.compiled

sim run: compile
	@cd $(BUILD) && rm -f output.txt && $(GHDL) -r $(GHDLFLAGS) $(TOP) $(RUNFLAGS)
	@cat $(BUILD)/output.txt

regress: compile
	@$(ROOT)/sim/regress.sh

clean:
	rm -rf $(BUILD)

.PHONY: all compile sim run regress clean
