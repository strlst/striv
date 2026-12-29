# striv: Basys 3 flow
#
# Normal flow: one loader bitstream, programs are loaded over JTAG (no Vivado build).
#   make loader-bit                 build the loader bitstream (empty memories), once
#   make load PROG=c/helloworld     load sw/<PROG>.{imem,dmem}.mif and start it
#                                   (programs the loader bitstream first when needed)
#   make run PROG=c/helloworld      load + capture the UART, compare with sim/golden/<PROG>[.hw].txt
#   make peek ADR=0 N=8             read memory words while the program runs (hex word address)
#   make oled-off                   hold the CPU and power the OLED display down; before switching the board off
#   make uart                       just watch the UART
#   LOADFLAGS: --verify (read back), --no-zero (don't clear the rest of DMEM), --hold
#
# Loads go through the loader session (./striv-session, server.tcl): a Vivado process that is
# started by the first load (about 10 s) and stays open, so later loads take about 0.1 s.
#   make session-start | session-stop | session-status
#   SESSION=0           this call starts its own Vivado instead (about 13 s per load)
#   SERVER_IDLE=<s>     the session ends itself after this long without a request (default 3600)
#
# Baked flow: the program is part of the bitstream (BRAM init) and starts at configuration.
#   make bit-baked PROG=...         build build/<PROG>/striv.bit (a Vivado run per program)
#   make program-baked PROG=...     program it (JTAG, volatile)
#   make run-baked PROG=...         program + capture + compare
#
#   make project PROG=...           write a Vivado GUI project to project/striv.xpr

SHELL    := /bin/bash
ROOT     := $(abspath ../..)
VIVADO   ?= vivado
VFLAGS   := -mode batch -nojournal
PROG     ?= c/helloworld
CLK_FREQ ?= 75000000
UART     ?= /dev/ttyUSB1
TIMEOUT  ?= 40
IDLE     ?= 8
LOADFLAGS ?=
SESSION  ?= 1
ADR      ?= 0
N        ?= 8

IMEM   := $(ROOT)/sw/$(PROG).imem.mif
DMEM   := $(ROOT)/sw/$(PROG).dmem.mif
BDIR   := $(CURDIR)/build/$(PROG)
BIT    := $(BDIR)/striv.bit
LDIR   := $(CURDIR)/build/loader
LOADER_BIT := $(LDIR)/striv.bit
# newer than the loader bitstream = that bitstream has been programmed
STAMP  := $(LDIR)/.programmed
GOLDEN := $(firstword $(wildcard $(ROOT)/sim/golden/$(PROG).hw.txt) $(ROOT)/sim/golden/$(PROG).txt)
HASH   := \#
HDL    := $(shell grep -h -v -e '^[[:space:]]*$(HASH)' -e '^[[:space:]]*$$' $(ROOT)/rtl/core.f $(ROOT)/rtl/soc.f | sed 's|^|$(ROOT)/|')
BITDEPS := $(HDL) top_basys3.vhd basys3.xdc build.tcl

CAPTURE = python3 $(ROOT)/scripts/uart_capture.py -q -d $(UART) -t $(TIMEOUT) --idle $(IDLE) \
	--ready-file $(BDIR)/uart.ready --arm-file $(BDIR)/uart.armed -o $(BDIR)/uart.txt \
	$(if $(wildcard $(GOLDEN)),--golden $(GOLDEN))
ifeq ($(SESSION),0)
JTAG = $(VIVADO) $(VFLAGS) -nolog -notrace -source $(CURDIR)/$(1).tcl -tclargs
else
JTAG = VIVADO=$(VIVADO) $(CURDIR)/striv-session $(1)
endif
LOAD = force=; [ $(STAMP) -nt $(LOADER_BIT) ] || force=--force-program; \
	$(call JTAG,load) $(DMEM) $(IMEM) --bit $(LOADER_BIT) $$force $(LOADFLAGS)

all: loader-bit

# ---- loader flow ----
loader-bit: $(LOADER_BIT)

$(LOADER_BIT): $(BITDEPS)
	@mkdir -p $(LDIR)
	cd $(LDIR) && $(VIVADO) $(VFLAGS) -log vivado.log -source $(CURDIR)/build.tcl \
		-tclargs $(LDIR) - - $(CLK_FREQ) > /dev/null || \
		{ grep -E 'STRIV:|^ERROR' $(LDIR)/vivado.log; exit 1; }
	@grep -E '^STRIV:' $(LDIR)/vivado.log

load: $(LOADER_BIT) $(IMEM) $(DMEM)
	@set -o pipefail; $(LOAD) | grep -E '^STRIV:|^ERROR' && touch $(STAMP)

peek:
	@$(call JTAG,peek) $(ADR) $(N) | grep -E '^STRIV:|^ERROR'

oled-off:
	@$(CURDIR)/striv-session off

session-start session-stop session-status:
	@$(CURDIR)/striv-session $(subst session-,,$@)

# start the capture first (it flushes the port). load.tcl creates uart.held
# once the CPU is in reset; the capture drops what came before and answers
# with uart.held.ack. uart.armed follows once the program has been started.
run: $(LOADER_BIT) $(IMEM) $(DMEM)
	@mkdir -p $(BDIR); rm -f $(BDIR)/uart.ready $(BDIR)/uart.armed $(BDIR)/uart.held
	@( $(CAPTURE) --clear-file $(BDIR)/uart.held ; echo $$? > $(BDIR)/uart.rc ) & \
	while [ ! -f $(BDIR)/uart.ready ]; do sleep 0.1; done; \
	set -o pipefail; $(LOAD) --held-file $(BDIR)/uart.held --done-file $(BDIR)/uart.armed \
		| grep -E '^STRIV:|^ERROR' && touch $(STAMP); lrc=$$?; \
	touch $(BDIR)/uart.held $(BDIR)/uart.armed; wait; rm -f $(BDIR)/uart.held.ack; cat $(BDIR)/uart.txt; \
	[ $$lrc -eq 0 ] && exit $$(cat $(BDIR)/uart.rc)

# ---- baked flow ----
bit-baked: $(BIT)

$(BIT): $(IMEM) $(DMEM) $(BITDEPS)
	@mkdir -p $(BDIR)
	cd $(BDIR) && $(VIVADO) $(VFLAGS) -log vivado.log -source $(CURDIR)/build.tcl \
		-tclargs $(BDIR) $(IMEM) $(DMEM) $(CLK_FREQ) > /dev/null || \
		{ grep -E 'STRIV:|^ERROR' $(BDIR)/vivado.log; exit 1; }
	@grep -E '^STRIV:' $(BDIR)/vivado.log

program-baked: $(BIT)
	@rm -f $(STAMP)
	$(VIVADO) $(VFLAGS) -nolog -source $(CURDIR)/program.tcl -tclargs $(BIT) | grep -E 'STRIV:|ERROR'

# programming releases reset, so the program's output comes right after configuration
run-baked: $(BIT)
	@rm -f $(BDIR)/uart.ready $(BDIR)/uart.armed $(STAMP)
	@( $(CAPTURE) ; echo $$? > $(BDIR)/uart.rc ) & \
	while [ ! -f $(BDIR)/uart.ready ]; do sleep 0.1; done; \
	$(VIVADO) $(VFLAGS) -nolog -source $(CURDIR)/program.tcl -tclargs $(BIT) | grep -E 'STRIV:|ERROR'; \
	touch $(BDIR)/uart.armed; wait; cat $(BDIR)/uart.txt; exit $$(cat $(BDIR)/uart.rc)

$(ROOT)/sw/%.mif:
	$(MAKE) -C $(ROOT)/sw/$(dir $*) $(notdir $*).mif

uart:
	python3 $(ROOT)/scripts/uart_capture.py -d $(UART) -t 3600 --idle 3600

project: $(IMEM) $(DMEM)
	$(VIVADO) $(VFLAGS) -nolog -source $(CURDIR)/project.tcl -tclargs $(CURDIR)/project $(IMEM) $(DMEM)

clean:
	-@[ ! -d build/session ] || $(CURDIR)/striv-session stop
	rm -rf build project .Xil *.jou *.log

.PHONY: all loader-bit load run peek oled-off session-start session-stop session-status bit-baked program-baked run-baked uart project clean
