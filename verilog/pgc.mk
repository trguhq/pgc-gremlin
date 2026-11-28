# Graphics Gremlin - IBM Professional Graphics Controller (PGC) bitstream
#
# Separate makefile so the original Makefile and sources stay untouched.
# Run from this directory:
#
#   make -f pgc.mk            # synthesize pgc_top -> pgc_build/pgc_top.bin
#   make -f pgc.mk sim        # build the Verilator simulation
#   make -f pgc.mk run-sim    # run it (needs the IBM ROMs, see below)
#   make -f pgc.mk multiboot  # 4-image flash file: MDA70, MDA, CGA, PGC
#   make -f pgc.mk prog       # program the multiboot image (iceprog)
#   make -f pgc.mk prog-fw    # program the IBM PGC firmware into the flash
#   make -f pgc.mk diag DIAG_IMG=DIAG208.IMG
#                             # run the IBM diagnostics' PGC test on the RTL
#
# Boards (BOARD=...):
#   vga   (default) the original Graphics Gremlin: pgc.pcf -> pgc_top.bin
#   hdmi  the Graphics Gremlin HDMI board (github.com/yeokm1/graphics-gremlin-hdmi):
#         pgc_hdmi.pcf, -DPGC_HDMI -> pgc_top_hdmi.bin. Its multiboot image
#         takes the other three bitstreams (MDA 70Hz, CGA 70Hz, CGA 60Hz) from a
#         checkout of that project: HDMI_GG=/path/to/graphics-gremlin-hdmi/verilog
#         HDMI_DITHER=0 turns off the ordered dithering of the HDMI output
#         (nearest of the board's 32 colours instead)
#
# The PGC firmware ROMs are IBM copyright and are NOT in this repository.
# Put 6137323.u44 and 6137322.u43 (1984 firmware) in $(PGC_ROMS), and
# optionally the CGA emulator character ROM 6137560.u25.
#
# The CPU is the z8086 core by nand2mario (Apache-2.0), fetched at build time
# at a pinned revision and patched with pgc_z8086.patch (Yosys
# compatibility + TEST# pin). Its microcode file (ucode.hex) is Intel's 8086
# microcode; it is fetched, not stored here.
#
# Synthesis needs a recent Yosys (tested with 0.71; Ubuntu's 0.33 cannot
# parse z8086). The OSS CAD Suite or YoWASP packages work.
#
# This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
# International License, like the rest of the Graphics Gremlin.

PGC_ODIR   ?= pgc_build
PGC_ROMS   ?= pgc_roms
FW_OFFSET  ?= 0xF0000
SIM_ARGS   ?=

Z8086_REPO ?= https://github.com/nand2mario/z8086
Z8086_REV  ?= 596d9a6616b90c31f35b0d0947d4c1b11aa7a674
Z8086_DIR   = $(PGC_ODIR)/z8086
Z8086_SRC   = z8086/src/z8086/alu.sv z8086/src/z8086/z8086.sv

YOSYS      ?= yosys
NEXTPNR    ?= nextpnr-ice40
ICEPACK    ?= icepack
ICETIME    ?= icetime
ICEMULTI   ?= icemulti
ICEPROG    ?= iceprog
VERILATOR  ?= verilator

DEVICE      = hx8k
PACKAGE     = tq144:4k

BOARD      ?= vga
HDMI_DITHER ?= 1
# Overclocked 8088 (DIP switch 2 closed): clock in MHz (8-25) and minimum bus
# cycle in CPU clocks (4 = 8088 timing, 0 = as fast as the memory answers).
# Default: 25 MHz, 0 = about 2.2x the original. Switch 2 open is always the
# original 8 MHz.
CPU_TURBO_MHZ ?= 25
CPU_TURBO_T   ?= 0
# Communication area at C6400 instead of C6000 (the card's jumper W2)
COMM_ALT      ?= 0
PGC_PARAMS = chparam -set TURBO_MHZ $(CPU_TURBO_MHZ) -set TURBO_T $(CPU_TURBO_T) -set COMM_ALT $(COMM_ALT) pgc_top;
ifeq ($(BOARD),hdmi)
PGC_IMG     = pgc_top_hdmi
PGC_PCF     = pgc_hdmi.pcf
PGC_DEFS    = -DPGC_HDMI $(if $(filter 0,$(HDMI_DITHER)),-DPGC_HDMI_NODITHER,)
HDMI_GG    ?= ../../graphics-gremlin-hdmi/verilog
MULTI_IMAGES = $(addprefix $(HDMI_GG)/build/,mda70_top.bin cga70_top.bin cga_top.bin)
MULTI_OUT   = isavideo_pgc_hdmi.binm
else ifeq ($(BOARD),vga)
PGC_IMG     = pgc_top
PGC_PCF     = pgc.pcf
PGC_DEFS    =
MULTI_IMAGES = $(addprefix build/,$(addsuffix .bin,$(ORIG_IMAGES)))
MULTI_OUT   = isavideo_pgc.binm
else
$(error BOARD must be vga or hdmi)
endif

PGC_CORE_SOURCES = pgc_core.v pgc_cpu.v pgc_host.v pgc_sram.v pgc_video.v \
                   pgc_flash.v pgc_ram.v
PGC_SOURCES = pgc_top.v pgc_hdmiport.v $(PGC_CORE_SOURCES)

ORIG_IMAGES = mda70_top mda_top cga_top

.PHONY: all z8086 sim run-sim diag multiboot prog prog-fw test-hdmi clean-pgc FORCE

all: $(PGC_ODIR)/$(PGC_IMG).bin $(PGC_ODIR)/$(PGC_IMG).rpt

# ---------------------------------------------------------------------------
# z8086: fetch, pin, patch
# ---------------------------------------------------------------------------
z8086: $(Z8086_DIR)/.patched

$(Z8086_DIR)/.patched: pgc_z8086.patch
	mkdir -p $(PGC_ODIR)
	rm -rf $(Z8086_DIR)
	git clone -q $(Z8086_REPO) $(Z8086_DIR)
	git -C $(Z8086_DIR) checkout -q $(Z8086_REV)
	git -C $(Z8086_DIR) apply $(CURDIR)/pgc_z8086.patch
	cp $(Z8086_DIR)/src/z8086/ucode.hex $(PGC_ODIR)/ucode.hex
	touch $@

# ---------------------------------------------------------------------------
# CGA emulator character generator: IBM U25 (6137560) from $(PGC_ROMS) if
# present, otherwise the original Gremlin's 8x8 CGA font with doubled lines.
# ---------------------------------------------------------------------------
PGC_FONT = $(PGC_ODIR)/pgc_font.hex

$(PGC_FONT): pgc_mkfont.py cga.hex $(wildcard $(PGC_ROMS)/6137560.u25)
	mkdir -p $(PGC_ODIR)
	python3 pgc_mkfont.py --u25 $(PGC_ROMS)/6137560.u25 --cga cga.hex -o $@

# ---------------------------------------------------------------------------
# Synthesis (tools run inside $(PGC_ODIR) so $readmemh finds ucode.hex and
# pgc_font.hex)
# ---------------------------------------------------------------------------
# Rebuild when the build options change (the stamp only changes when they do)
$(PGC_ODIR)/$(PGC_IMG).opts: FORCE
	mkdir -p $(PGC_ODIR)
	echo '$(PGC_PARAMS) $(PGC_DEFS)' | cmp -s - $@ || echo '$(PGC_PARAMS) $(PGC_DEFS)' > $@

$(PGC_ODIR)/sim.opts: FORCE
	mkdir -p $(PGC_ODIR)
	echo '$(CPU_TURBO_MHZ) $(CPU_TURBO_T)' | cmp -s - $@ || echo '$(CPU_TURBO_MHZ) $(CPU_TURBO_T)' > $@

FORCE:

$(PGC_ODIR)/$(PGC_IMG).json: $(PGC_SOURCES) $(Z8086_DIR)/.patched $(PGC_FONT) $(PGC_ODIR)/$(PGC_IMG).opts
	cd $(PGC_ODIR) && $(YOSYS) -q -l $(PGC_IMG).yosys.log -p \
	  'read_verilog -sv $(Z8086_SRC); read_verilog $(PGC_DEFS) $(addprefix ../,$(PGC_SOURCES)); $(PGC_PARAMS) synth_ice40 -top pgc_top -json $(PGC_IMG).json; stat'

$(PGC_ODIR)/$(PGC_IMG).asc: $(PGC_ODIR)/$(PGC_IMG).json $(PGC_PCF)
	$(NEXTPNR) -q -l $(PGC_ODIR)/$(PGC_IMG).pnr.log --$(DEVICE) --package $(PACKAGE) \
	  --pcf $(PGC_PCF) --json $< --asc $@ --freq 25

$(PGC_ODIR)/$(PGC_IMG).bin: $(PGC_ODIR)/$(PGC_IMG).asc
	$(ICEPACK) $< $@

$(PGC_ODIR)/$(PGC_IMG).rpt: $(PGC_ODIR)/$(PGC_IMG).asc
	$(ICETIME) -d $(DEVICE) -mtr $@ $<

# ---------------------------------------------------------------------------
# Multiboot flash image: three other images plus the PGC as image 3
# (switches 3 and 4 closed).
#   vga : the original MDA 70Hz, MDA and CGA images from the original
#         Makefile (build/*.bin).
#   hdmi: MDA 70Hz, CGA 70Hz and CGA 60Hz from the HDMI project (its slot 3,
#         the CGA overscan debug mode, is replaced by the PGC).
# ---------------------------------------------------------------------------
build/%.bin:
	$(MAKE) -f Makefile $@

$(HDMI_GG)/build/%.bin:
	$(MAKE) -C $(HDMI_GG) build/$*.bin

multiboot: $(PGC_ODIR)/$(MULTI_OUT)

$(PGC_ODIR)/$(MULTI_OUT): $(MULTI_IMAGES) $(PGC_ODIR)/$(PGC_IMG).bin
	$(ICEMULTI) -c -o $@ $^

prog: $(PGC_ODIR)/$(MULTI_OUT)
	$(ICEPROG) -p $<

# IBM firmware: U44 (low 32KB) then U43 (high 32KB), stored at FW_OFFSET.
$(PGC_ODIR)/pgc_fw.bin: $(PGC_ROMS)/6137323.u44 $(PGC_ROMS)/6137322.u43
	mkdir -p $(PGC_ODIR)
	cat $^ > $@

prog-fw: $(PGC_ODIR)/pgc_fw.bin
	$(ICEPROG) -p -o $(FW_OFFSET) $<

# ---------------------------------------------------------------------------
# Verilator simulation of pgc_core with SRAM, SPI flash and ISA host models
# ---------------------------------------------------------------------------
sim: $(PGC_ODIR)/obj_dir/Vpgc_core

$(PGC_ODIR)/obj_dir/Vpgc_core: $(PGC_CORE_SOURCES) pgc_sim.cpp $(Z8086_DIR)/.patched $(PGC_FONT) $(PGC_ODIR)/sim.opts
	cd $(PGC_ODIR) && $(VERILATOR) --cc --exe --build -j 0 -O3 \
	  -Wno-fatal -Wno-WIDTH -Wno-UNUSED -Wno-PINCONNECTEMPTY -Wno-CASEINCOMPLETE \
	  --top-module pgc_core -GFW_FLASH_ADDR=24\'h0F0000 \
  -GTURBO_MHZ=$(CPU_TURBO_MHZ) -GTURBO_T=$(CPU_TURBO_T) \
	  $(Z8086_SRC) $(addprefix ../,$(PGC_CORE_SOURCES)) ../pgc_sim.cpp \
	  -o Vpgc_core > verilator.log 2>&1 || (tail -40 verilator.log; false)

run-sim: sim $(PGC_ODIR)/pgc_fw.bin
	cd $(PGC_ODIR) && ./obj_dir/Vpgc_core --fw pgc_fw.bin $(SIM_ARGS)

# IBM PC/XT diagnostics (2.08) PGC test, run against the RTL: the host side on
# the unicorn CPU emulator (pip install unicorn), the PGC side on the Verilator
# model. Give the diagnostics disk image (DIAG_IMG) or the module US1PGC.DGS
# (DIAG_DGS); neither is in this repository (IBM copyright).
PYTHON     ?= python3
DIAG_IMG   ?=
DIAG_DGS   ?=
DIAG_ARGS  ?=

diag: sim $(PGC_ODIR)/pgc_fw.bin
	$(PYTHON) pgc_diag.py $(if $(DIAG_DGS),--dgs $(DIAG_DGS),--img $(DIAG_IMG)) $(DIAG_ARGS)

# HDMI board output stage: dithering / colour checks and a 4096-colour chart
# (pgc_build/pgc_hdmi_chart.ppm), with Icarus Verilog
IVERILOG   ?= iverilog
VVP        ?= vvp

test-hdmi: pgc_hdmiport.v pgc_hdmiport_tb.v
	mkdir -p $(PGC_ODIR)
	cd $(PGC_ODIR) && $(IVERILOG) -g2012 -o hdmiport_tb ../pgc_hdmiport_tb.v ../pgc_hdmiport.v && $(VVP) -n hdmiport_tb

clean-pgc:
	rm -rf $(PGC_ODIR)
