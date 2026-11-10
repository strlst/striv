# striv: Basys 3 flow
#
#   make bit PROG=c/helloworld      build a bitstream with sw/<PROG>.{imem,dmem}.mif baked in
#   make program PROG=c/helloworld  program the board (JTAG, volatile)
#   make run PROG=c/helloworld      program + capture the UART, compare with sim/golden/<PROG>.txt
#   make project PROG=...           write a Vivado GUI project to project/striv.xpr
#   make uart                       just watch the UART
#
# Each program gets its own build dir: build/<PROG>/

ROOT     := $(abspath ../..)
VIVADO   ?= vivado
VFLAGS   := -mode batch -nojournal
PROG     ?= c/helloworld
CLK_FREQ ?= 75000000
UART     ?= /dev/ttyUSB1
TIMEOUT  ?= 40
IDLE     ?= 8

IMEM   := $(ROOT)/sw/$(PROG).imem.mif
DMEM   := $(ROOT)/sw/$(PROG).dmem.mif
BDIR   := $(CURDIR)/build/$(PROG)
BIT    := $(BDIR)/striv.bit
GOLDEN := $(firstword $(wildcard $(ROOT)/sim/golden/$(PROG).hw.txt) $(ROOT)/sim/golden/$(PROG).txt)
HASH   := \#
HDL    := $(shell grep -h -v -e '^[[:space:]]*$(HASH)' -e '^[[:space:]]*$$' $(ROOT)/rtl/core.f $(ROOT)/rtl/soc.f | sed 's|^|$(ROOT)/|')

all: bit

bit: $(BIT)

$(BIT): $(IMEM) $(DMEM) $(HDL) top_basys3.vhd basys3.xdc build.tcl
	@mkdir -p $(BDIR)
	cd $(BDIR) && $(VIVADO) $(VFLAGS) -log vivado.log -source $(CURDIR)/build.tcl \
		-tclargs $(BDIR) $(IMEM) $(DMEM) $(CLK_FREQ) > /dev/null || \
		{ grep -E 'STRIV:|^ERROR' $(BDIR)/vivado.log; exit 1; }
	@grep -E '^STRIV:' $(BDIR)/vivado.log

$(ROOT)/sw/%.mif:
	$(MAKE) -C $(ROOT)/sw/$(dir $*) $(notdir $*).mif

program: $(BIT)
	$(VIVADO) $(VFLAGS) -nolog -source $(CURDIR)/program.tcl -tclargs $(BIT) | grep -E 'STRIV:|ERROR'

# start the capture first (it flushes the port), then program; programming
# releases reset, so the program's output comes right after configuration
run: $(BIT)
	@rm -f $(BDIR)/uart.ready $(BDIR)/uart.armed
	@( python3 $(ROOT)/scripts/uart_capture.py -q -d $(UART) -t $(TIMEOUT) --idle $(IDLE) \
		--ready-file $(BDIR)/uart.ready --arm-file $(BDIR)/uart.armed -o $(BDIR)/uart.txt \
		$(if $(wildcard $(GOLDEN)),--golden $(GOLDEN)) ; echo $$? > $(BDIR)/uart.rc ) & \
	while [ ! -f $(BDIR)/uart.ready ]; do sleep 0.1; done; \
	$(VIVADO) $(VFLAGS) -nolog -source $(CURDIR)/program.tcl -tclargs $(BIT) | grep -E 'STRIV:|ERROR'; \
	touch $(BDIR)/uart.armed; wait; cat $(BDIR)/uart.txt; exit $$(cat $(BDIR)/uart.rc)

uart:
	python3 $(ROOT)/scripts/uart_capture.py -d $(UART) -t 3600 --idle 3600

project: $(IMEM) $(DMEM)
	$(VIVADO) $(VFLAGS) -nolog -source $(CURDIR)/project.tcl -tclargs $(CURDIR)/project $(IMEM) $(DMEM)

clean:
	rm -rf build project .Xil *.jou *.log

.PHONY: all bit program run uart project clean
