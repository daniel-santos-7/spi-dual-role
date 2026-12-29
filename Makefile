GHDL      ?= ghdl
YOSYS     ?= yosys
WORK      := work
GHDLFLAGS := --std=93 --workdir=$(WORK)
TOP       ?= spi_port

RTL_SRCS  := $(wildcard rtl/*.vhd)
TB_SRCS   := $(wildcard tbs/*.vhd)
TB        ?= spi_port_tb
GENERICS  ?=

.PHONY: all import check sim test wave synth clean

all: check

$(WORK):
	mkdir -p $@

import: | $(WORK)
	$(GHDL) -i $(GHDLFLAGS) $(RTL_SRCS) $(TB_SRCS)

$(WORK)/%: import
	$(GHDL) -m $(GHDLFLAGS) -o $@ $*

check: $(WORK)/$(TOP)

sim: $(WORK)/$(TB)
	$(WORK)/$(TB) --assert-level=error $(GENERICS) $(SIMFLAGS)

test:
	@for w in 16 32 64; do $(MAKE) --no-print-directory sim GENERICS="-gWIDTH=$$w $(GENERICS)" || exit 1; done

wave: SIMFLAGS += --wave=$(WORK)/$(TB).ghw
wave: sim

synth: check
	$(YOSYS) -m ghdl -q -l $(WORK)/synth_$(TOP).log \
	  -p "ghdl $(GHDLFLAGS) $(TOP); \
	      synth -top $(TOP); \
	      write_verilog -noattr $(WORK)/$(TOP).v; \
	      tee -q -o $(WORK)/synth_$(TOP).stat stat"
	@sed -n '/=== $(TOP) ===/,$$p' $(WORK)/synth_$(TOP).stat

clean:
	rm -rf $(WORK) spi_sync spi_edge spi_trx spi_ctrl spi_port spi_port_tb *.o
