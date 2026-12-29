GHDL      ?= ghdl
YOSYS     ?= yosys
WORK      := work
GHDLFLAGS := --std=93 --workdir=$(WORK)
TOP       ?= spi_port

RTL_SRCS  := rtl/spi_pkg.vhd rtl/spi_sync.vhd rtl/spi_edge.vhd rtl/spi_trx.vhd rtl/spi_ctrl.vhd rtl/spi_port.vhd
TB_SRCS   := tbs/spi_port_tb_pkg.vhd tbs/spi_port_tb.vhd
TB        ?= spi_port_tb
GENERICS  ?=

.PHONY: all check sim test wave synth clean

all: check

$(WORK):
	mkdir -p $@

check: | $(WORK)
	$(GHDL) -a $(GHDLFLAGS) $(RTL_SRCS)
	$(GHDL) -e $(GHDLFLAGS) -o $(WORK)/$(TOP) $(TOP)

sim: | $(WORK)
	$(GHDL) -a $(GHDLFLAGS) $(RTL_SRCS) $(TB_SRCS)
	$(GHDL) -e $(GHDLFLAGS) -o $(WORK)/$(TB) $(TB)
	$(WORK)/$(TB) --assert-level=error $(GENERICS) $(SIMFLAGS)

test:
	@for w in 16 32 64; do $(MAKE) --no-print-directory sim GENERICS="-gWIDTH=$$w $(GENERICS)" || exit 1; done

wave: SIMFLAGS += --wave=$(WORK)/$(TB).ghw
wave: sim

synth: $(RTL_SRCS) | $(WORK)
	$(YOSYS) -m ghdl -q -l $(WORK)/synth_$(TOP).log \
	  -p "ghdl --std=93 $(RTL_SRCS) -e $(TOP); \
	      synth -top $(TOP); \
	      write_verilog -noattr $(WORK)/$(TOP).v; \
	      tee -q -o $(WORK)/synth_$(TOP).stat stat"
	@sed -n '/=== $(TOP) ===/,$$p' $(WORK)/synth_$(TOP).stat

clean:
	rm -rf $(WORK) spi_sync spi_edge spi_trx spi_ctrl spi_port spi_port_tb *.o
