# PGC Gremlin - the IBM Professional Graphics Controller on the Graphics Gremlin

This is a fork of Eric Schlaepfer's [Graphics Gremlin](https://github.com/schlae/graphics-gremlin),
an FPGA-based ISA video card that emulates the IBM MDA and CGA. This fork adds a
fourth bitstream that recreates the **IBM Personal Computer Professional Graphics
Controller (PGC, 1984)** on the same, unmodified board: 640x480 at 256 colours
from a 4096-colour palette, the PGC's command processor, and its CGA emulation
interface. It can also be built for the
[Graphics Gremlin HDMI](https://github.com/yeokm1/graphics-gremlin-hdmi) board. This
code is *only* for VGA and HDMI output, do not attempt to run PGC video signals through
the composite or TTL (CGA/MDA) ports! **THIS IS AI GENERATED CODE USE AT YOUR OWN RISK.**

The original Graphics Gremlin documentation (hardware, assembly, programming,
switches, MDA/CGA) is unchanged and lives in **[READORIG.md](READORIG.md)** and
[verilog/README.md](verilog/README.md). The original MDA/CGA sources are not
modified; everything PGC-related is in new `pgc_*` files with its own makefile
(`verilog/pgc.mk`) and pin files (`verilog/pgc.pcf`, `verilog/pgc_hdmi.pcf`).
Transcriptions of the PGC logic diagrams are in [pgc_docs/](pgc_docs/README.md).

![IBM PGC firmware output, captured from the simulated VGA pins](images/pgc_sim_scene.png)

*The image above is the real IBM PGC firmware running on the FPGA design (in
simulation), drawing `CLEARS`, `CIRCLE`, `RECT`, a filled circle and `TEXT`
sent through the PGC's command FIFO, captured from the simulated VGA output
pins after the PGC look-up table.*

![CGA emulation: 40x25 and 80x25 text, 320x200 and 640x200 graphics](images/pgc_sim_cga.png)

*CGA emulation, also captured from the simulated VGA pins: the host programs
the emulated CGA exactly as the PC BIOS does (6845 registers, 3D8/3D9) and
writes B8000; the IBM firmware picks that up and programs the emulator, which
renders through IBM's 8x16 character ROM and the firmware's own palette.
Clockwise from top left: modes 1 (40x25), 3 (80x25), 6 (640x200), 4 (320x200).*

## Status

Work in progress. As of this commit:

| Area | State |
|---|---|
| IBM firmware boots on the FPGA design | **Yes (simulation).** The unmodified 1984 IBM firmware is copied from SPI flash into SRAM, boots on a soft 8088, and its own power-on self test reports pass (`C63FB-C63FE = A5 5A 55 AA`). |
| High-function graphics (640x480x8) | **Works in simulation.** ASCII commands sent through the documented FIFO protocol draw correctly; palette (`LUT`) changes appear on the VGA pins. |
| Hardware model | Follows the processor/memory/emulator card **logic diagrams**, not MAME (see [Findings](#findings-from-the-logic-diagrams-and-firmware)). |
| Vertical-retrace interrupt, TEST pin | Implemented, and checked by IBM's timing test. Required fixing an interrupt bug in the z8086 CPU core (see below). |
| CPU speed | **8 MHz 8088 timing**: z8086 on a clock enable at 8.000 MHz with 4-clock byte bus cycles. IBM's diagnostic measures it: 2560 passes of its empty loop per frame (accepted range 2432-2736). **Switch 2 overclocks it** (default about 2.2x, adjustable at build time). |
| CGA emulation, host side | B8000-BFFFF emulator RAM, 3D0-3DF register capture into PGC RAM, 3DA status: **implemented and tested in simulation**. |
| CGA emulation, display side | **Works in simulation** for 40x25 and 80x25 text and 320x200 and 640x200 graphics: colours, blink, cursor, both CGA graphics palettes, the 400-line window. The firmware switches between CGA emulation and high-function display on request. |
| Video timing from the PGC "state length memory" | Vertical timing follows the registers state by state, like the PGC's sequencer (480 active lines in high-function mode, 400 centred lines in CGA emulation); horizontal timing is fixed (the firmware's values give the same 640/820 pels in both modes). |
| FPGA build, original board | **Fits and meets timing**: 5,618 / 7,680 logic cells (73%), 22 / 32 block RAMs, 105 / 107 I/O, 32.7 MHz achieved (nextpnr; icetime 31.4 MHz) vs 25 MHz required. |
| FPGA build, HDMI board | **Fits and meets timing**: 5,710 / 7,680 logic cells (74%), 22 / 32 block RAMs, 105 / 107 I/O, 34.4 MHz achieved (icetime 33.0 MHz). |
| TTL (RGBI) connector | Held idle (all low, no sync): the PGC's 30 kHz timing is unsafe for 15 kHz CGA monitors. See [Video outputs and monitor safety](#video-outputs-and-monitor-safety). |
| Real hardware | **Not yet tested on a board.** |
| IBM diagnostics | **Pass (co-simulation).** The PGC test module of the IBM PC/XT diagnostics 2.08 runs on an emulated PC against the RTL and reports no error, with the CGA emulator jumper on and off. That covers all of its automatic tests, including the three 8088 programs it loads into the PGC (interrupt and video timing, LUT, display memory with write modes and nibble enables) and the emulator RAM bank test. See [IBM diagnostics](#ibm-diagnostics). MAME's PGC emulation fails this test. |

## Quick start

All commands are run in `verilog/`.

### Tools

* Synthesis: a **recent Yosys** (tested with 0.71) plus nextpnr-ice40 and the
  IceStorm tools. Ubuntu 24.04's Yosys 0.33 cannot parse the CPU core. The
  [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) works, as do
  the YoWASP Python packages (`pip install yowasp-yosys yowasp-nextpnr-ice40`,
  then pass `YOSYS=yowasp-yosys NEXTPNR=yowasp-nextpnr-ice40`).
* Simulation: Verilator 5 (tested with 5.020) and a C++ compiler; Icarus
  Verilog for `test-hdmi`.
* `git` and network access the first time (the CPU core is fetched, see below).
* Optional: Python 3 with `unicorn` for the firmware tracer (`pgc_trace.py`).

### The IBM firmware

The PGC's 8088 firmware is IBM copyright and is **not** in this repository.
You need the two 1984 ROMs, and optionally the emulator character ROM:

| File | Chip | Size | CRC32 | Contents |
|---|---|---|---|---|
| `6137323.u44` | U44 | 32KB | `f564f342` | firmware, 8088 addresses 00000-07FFF |
| `6137322.u43` | U43 | 32KB | `5e6cc82f` | firmware, 8088 addresses 08000-0FFFF |
| `6137560.u25` | U25 | 4KB | `1e908603` | 8x16 character generator for the CGA emulator (optional: without it the build uses the original Gremlin's 8x8 CGA font with doubled lines) |

The two firmware CRCs match MAME's `ibm_6137323_pgc_card_27256.bin` and
`ibm_6137322_pgc_card_27256.bin` (the "1984" BIOS of MAME's `pgc` device).
Put them in `verilog/pgc_roms/` (ignored by git).

### Build, simulate, program

```bash
make -f pgc.mk                  # pgc_build/pgc_top.bin (+ timing report)
                                # options: COMM_ALT=1, CPU_TURBO_MHZ=n, CPU_TURBO_T=n
make -f pgc.mk sim              # pgc_build/obj_dir/Vpgc_core
make -f pgc.mk run-sim SIM_ARGS="--cmd 'CA ' --cmd 'CLEARS 1 COLOR 14 CIRCLE 150 ' --settle-frames 40"
make -f pgc.mk multiboot        # pgc_build/isavideo_pgc.binm: MDA70, MDA, CGA, PGC
make -f pgc.mk prog             # write the multiboot image (iceprog)
make -f pgc.mk prog-fw          # write the IBM firmware to flash offset 0xF0000
make -f pgc.mk diag DIAG_IMG=/path/to/DIAG208.IMG   # IBM diagnostic, see below
```

`multiboot` uses the original `Makefile` to build the three original images
into `build/`, then appends the PGC as **image 3**, which the board selects
with **switches 3 and 4 both closed** (the slot the original README lists as
"not used"). `prog-fw` only erases and writes the last 64KB of the 1MB flash,
so it does not disturb the bitstreams (and vice versa).

The PGC using most of the FPGA does not get in the way of multiboot. An
iCE40 bitstream always configures the whole array, so its size depends only
on the device, not on how much logic is used: the original MDA and CGA
images are built for the same `hx8k` array (the original Makefile already
does this) and are 135,100 bytes each, exactly like the PGC's. At power-up
the FPGA loads one complete image, chosen by switches 3 and 4 (`icemulti
-c`, cold boot), so only one design is ever in the chip. The four-image
file is 540,560 bytes (images at 0x0000A0, 0x02105C, 0x042018 and 0x062FD4),
which leaves 0x084090-0x0EFFFF free below the PGC firmware at 0x0F0000.

The simulation writes `pgc_sim_video.ppm` (a frame grabbed from the RGB/sync
outputs) and `pgc_sim_fb.pgm` (the raw framebuffer) into `pgc_build/`.

### Graphics Gremlin HDMI board

```bash
make -f pgc.mk BOARD=hdmi                       # pgc_build/pgc_top_hdmi.bin
make -f pgc.mk BOARD=hdmi multiboot HDMI_GG=/path/to/graphics-gremlin-hdmi/verilog
make -f pgc.mk BOARD=hdmi prog HDMI_GG=...      # then prog-fw as above
make -f pgc.mk BOARD=hdmi HDMI_DITHER=0         # optional: no dithering on HDMI
make -f pgc.mk test-hdmi                        # check the HDMI colour output
```

The [HDMI board](https://github.com/yeokm1/graphics-gremlin-hdmi) replaces the
RGBI connector with a TI TFP410 DVI transmitter; everything else (ISA, SRAM,
VGA DAC, switches, SPI flash) is wired like the original, so the same core is
used with a different top-level option (`-DPGC_HDMI`) and pin file
(`pgc_hdmi.pcf`, video pins taken from that project's `gremlin.pcf`).

* The **VGA connector** shows the full PGC palette, as on the original board.
* The **HDMI connector** gets the same 640x480 picture at the PGC's native
  timing with a 25 MHz pixel clock. Colour is limited by the board, not the
  logic or the transmitter (the TFP410 itself takes 24-bit colour). The HDMI
  board was designed for the CGA and MDA bitstreams, so the FPGA reaches the
  TFP410 only through the five colour lines that drive the original board's
  RGBI connector: red, green, blue, a shared intensity and a second green
  intensity. Per the board's schematic (rev 2.4) they are wired to the
  transmitter's 8-bit channel inputs as

  ```
  red   DATA23..16 = RED, INT,     RED, RED, 0, 0, 0, 0
  green DATA15..8  = GRN, GRN_INT, GRN, GRN, 0, 0, 0, 0
  blue  DATA7..0   = BLU, INT,     BLU, BLU, 0, 0, 0, 0
  ```

  and the other 19 of its 24 data inputs are tied to ground (its
  configuration pins are strapped too). So each pixel can only be one of 32
  colours: four levels per channel (00, 40, B0, F0) with red and blue sharing
  one intensity bit. That covers CGA's 16 colours and MDA, which is what the
  board is for, but the PGC's palette has 4 bits per channel (4096 colours)
  and most of its entries have no exact match. **True 12-bit colour per pixel
  is not possible on this board's HDMI port.**
* To show the PGC's full range anyway, `pgc_hdmiport.v` uses **ordered
  dithering**. The native levels stand for the 4-bit values 0, 5, 10 and 15,
  exactly the CGA levels, so every CGA colour stays solid. Every other value
  is drawn as a fixed 4x4 Bayer mix of its two neighbouring levels (3, 6, 10
  or 13 pixels in 16 at the upper level), which averages to all 16 levels per
  channel, i.e. all 4096 colours, with no frame-to-frame flicker. Where red
  and blue need different intensity bits, the two channels take turns in a
  checkerboard. `make -f pgc.mk test-hdmi` checks this (CGA colours solid and
  exact, every level within 1/32 of its target) and renders a chart of all
  4096 colours:

  ![All 4096 PGC colours: exact (VGA, left) and as sent to the HDMI port with dithering (right)](images/pgc_hdmi_chart.png)

  The remaining limits are physical: the brightest level is F0 rather than FF
  (the low four bits are grounded), the steps between native levels are
  uneven, and some colours cannot be made at all because of the shared
  intensity bit. For example, a dark blue needs blue at 40, which also turns
  red's 40 on. Build with `HDMI_DITHER=0` for plain rounding to the nearest
  of the 32 colours instead (no patterns, but visible banding).
* **For exact colour**, use the VGA connector, which this board also has.
  Exact colour over HDMI would need hardware changes: at least 12 of the
  TFP410's data inputs (4 per channel) driven by the FPGA instead of tied to
  ground. The FPGA has only 2 spare I/O pins in this design (105 of 107 used),
  so a revised board would have to share the VGA DAC's top bits with the
  transmitter or give up the VGA output.
* Multiboot: the HDMI project's images 0-2 (MDA 70Hz, CGA 70Hz, CGA 60Hz) are
  built from a checkout of that project (`HDMI_GG`) and the PGC replaces its
  image 3 (the CGA overscan debug mode), again selected with switches 3 and 4
  closed.
* As the HDMI project notes for CGA, some HDMI monitors are pickier about
  nonstandard timing; the PGC's 30.49 kHz / 60 Hz, 820x508 raster is close to,
  but not exactly, VGA 640x480.

### First test on real hardware (DOS DEBUG)

1. `make -f pgc.mk prog` and `make -f pgc.mk prog-fw` with the programming
   cable attached (see READORIG.md for the cable), then close switches 3 and 4
   and leave switch 1 open (CGA emulator off).
2. Boot DOS and check the PGC's self test and firmware version:
   ```
   -d c600:3f8 l8
   ```
   Expect `03 01 xx A5 5A 55 AA`. `A5` means the soft 8088 ran the self test;
   `5A 55` are good checksums of the two ROM halves (so the flash copy worked);
   `AA` is the RAM test.
3. Send a command through the output FIFO (pointers start at 0 after power
   up) and fill the screen with colour 3 of the default palette (dark grey):
   ```
   -e c600:0 "CA CLEARS 3 "
   -e c600:300 0c
   -d c600:300 l2
   ```
   The two bytes at C6300/C6301 should both read `0C` once the PGC has
   consumed the command, and the VGA monitor should change colour.

### Setting up the PC

These apply to the real IBM card as much as to this one (PGCIMG's
[hardware notes](https://github.com/trguhq/pgcimg/blob/main/hardware.md)
describe them for the original):

* **Turn off BIOS shadowing and caching** of C0000-C7FFF ("video BIOS shadow"
  / "video BIOS cacheable"), and keep memory managers off the board's
  addresses: C6000-C67FF for the communication area (EMM386 `X=C600-C67F`,
  which covers both C6000 and C6400), and B8000-BFFFF when the CGA emulator
  is on. Otherwise the PC reads a stale copy of the communication area or its
  writes miss the board. A quick check in DEBUG: `-e c600:308 1` then
  `-d c600:308 l1` must read back `01` (308h is the error enable flag, which
  the PGC only reads); write `0` back afterwards.
* **A PC reset does not reset the PGC** (on the real card, or here: the
  ISA reset line is not used). Only a power cycle does, or the cold restart
  flag: `-e c600:306 1` in DEBUG, or `pgcimg -r`. A board left showing a
  picture then comes back on its text display.
* **Leave the PGC time to start** after power-up: its self test and start-up
  take about 0.3 s, which the PC's own POST normally covers.
* [PGCIMG](https://github.com/trguhq/pgcimg) shows BMP, PNG and JPEG pictures
  on a PGC from DOS and is a good first test once DEBUG works; it runs on
  this design in simulation (see [Running DOS programs](#running-dos-programs-pgcimg)).

### Switches (PGC bitstream)

| Switch | Open | Closed |
|---|---|---|
| 1 | CGA emulator off: no B8000 / 3Dx decode, and the firmware stays in high-function mode. Use this when another CGA/EGA/VGA card is installed | CGA emulator on: the firmware boots into CGA emulation (like the real card) until the host requests high-function display (C630C = 0) |
| 2 | 8088 at the original 8 MHz (exact timing; IBM's diagnostic passes) | 8088 overclocked: by default about 2.2x (see below). Can be flipped while running |
| 3, 4 | (bitstream select) | both closed = PGC |

Switch 1 is the real card's jumper W1, which the firmware reads (bit 7 of 38001).

There are only two switches for the PGC (3 and 4 must both be closed to
select its bitstream), so the card's other jumper, W2 (communication area at
C6400 instead of C6000, for a second PGC or a conflicting ROM), is a build
option instead: `make -f pgc.mk COMM_ALT=1`.

**CPU speed.** With switch 2 open the soft 8088 runs at 8.000 MHz with
8088 bus timing, like the real card. Closed, it uses the build options
`CPU_TURBO_MHZ` (CPU clock, 8-25, default 25) and `CPU_TURBO_T` (minimum bus
cycle in CPU clocks: 4 = 8088 timing, 0 = as fast as the memory answers, the
default). Measured with IBM's timing loop:

| Switch 2 | Build options | Loop passes per frame | Speed |
|---|---|---|---|
| open | (any) | 2560 | 1.0x (real PGC: 2432-2736) |
| closed | `CPU_TURBO_MHZ=12 CPU_TURBO_T=4` (a 12 MHz 8088) | 3841 | 1.5x |
| closed | `CPU_TURBO_MHZ=16 CPU_TURBO_T=4` (a 16 MHz 8088) | 4756 | 1.9x |
| closed | `CPU_TURBO_MHZ=25 CPU_TURBO_T=0` (default, maximum) | 5703 | 2.2x |

How much drawing speeds up depends on the command: four circles and three
lines take 92 ms at 8 MHz and 48 ms at maximum (1.9x), but a full-screen
`CLEARS` hardly changes (it is limited by the fill hardware and SRAM, about
113 ms). The firmware's start-up also gets shorter (self test done after
0.18 s instead of 0.30 s). IBM's diagnostic fails its timing test when
overclocked (error 0Eh, CPU too fast); everything else in it passes at full
speed. Software that times the PGC itself could also behave differently.

### Video outputs and monitor safety

The PGC is a 30.49 kHz / 60 Hz, 640x480 analog-RGB display (IBM 5175
monitor), and so is everything this bitstream generates, **including its CGA
emulation**: the real PGC showed CGA software at 30 kHz on the 5175, and so
does this one (400 lines centred in the 480-line raster). There is no 15 kHz
mode. What each connector carries with the PGC bitstream selected:

| Connector | Original Graphics Gremlin | Graphics Gremlin HDMI |
|---|---|---|
| VGA (DE15) | PGC picture, full 4096-colour palette, 30.49 kHz / 60 Hz, negative syncs | same |
| HDMI | (none) | PGC picture through the TFP410: the board's 32 colours, dithered to approximate all 4096 |
| TTL RGBI (DE9, J4) | **idle: every pin held low, no sync, black** | (connector removed on this board) |
| Composite RCA (J3) and J6 (5155 internal monitor header) | the VGA **green** channel, no sync: **do not connect a composite monitor** | same |

**How the TTL connector works.** On the original board the FPGA drives J4
through the second half of U3, a 74ALVC164245 3.3V-to-5V level shifter whose
active-low output enable (2OE) is the FPGA's `vid_en_l` pin. The pinout is the
usual IBM one: 1 ground, 2 secondary red through R12 (100 ohm; ground on a CGA
monitor), 3/4/5 red/green/blue, 6 intensity (or secondary green), 7 MDA video
(or secondary blue), 8 HSYNC, 9 VSYNC. The original CGA bitstream drives RGBI
and 15.7 kHz syncs there for an IBM 5153 (or compatible), and the MDA bitstream
18.4 kHz signals for an IBM 5151.

**Why the PGC bitstream does not use it.** Those monitors are fixed-frequency
CRTs. Feeding a 15.7 kHz CGA monitor (or an 18.4 kHz MDA monitor) a 30.49 kHz
horizontal sync is far out of specification and can overstress its horizontal
deflection / output stage, so the PGC timing must never reach J4. `pgc_top.v`
therefore keeps U3's buffer enabled and drives all eight J4 outputs low: the
monitor sees well-defined levels, no sync pulses and black, the same as an
idle card, and its own oscillators free-run at their native frequency. (Early
versions of this port drove the PGC sync onto J4; that is fixed.) Producing a
real 15 kHz CGA picture on J4 would need a separate CGA-timed renderer; for a
CGA monitor use the original CGA bitstream (switch 3 closed, switch 4 open)
instead of the PGC.

**Composite jack and J6.** On this board the composite RCA jack and pin 3 of
J6 are driven by the same op-amp (U6C) as the VGA green output, through their
own 75 ohm resistors, so they cannot be switched off separately from VGA
green. With the PGC selected they carry the green channel of a 30.49 kHz
picture with no sync; its black level sits at 0 V, where a composite monitor
expects sync tips, so a composite monitor (or the IBM 5155's internal monitor
on J6) could take the 30 kHz blanking intervals for sync. Leave nothing
connected to the RCA jack or J6 while the PGC bitstream is selected. The
original Graphics Gremlin's VGA modes behave the same way (its README: VGA
and composite cannot be used at the same time).

## How it works

### The original PGC

The PGC (IBM 5175 monitor, 1984) is a three-board ISA card designed for IBM by
Vermont Microsystems. It is really a small computer:

* an **8088** at 8 MHz with 64KB of ROM (U44/U43) and 2KB of static RAM;
* **320KB of display memory** organised as five 32-bit banks (40 16Kx4
  DRAMs), scanned by a high-function graphics scanner and an address-translator
  PROM, for a 640x480, 8-bit-per-pel display plus 32 off-screen lines;
* a **256 x 12-bit look-up table** (three 256x4 RAMs) and a triple 4-bit DAC;
* a video timing generator driven by a 16 x 8 **state length memory**; a
  50 MHz oscillator gives a 25 MHz pel clock, 820 x 508 total, 30.49 kHz /
  60.0 Hz;
* a **CGA emulator** board: 16K x 16 emulator RAM, an 8x16 character ROM and
  pel processing, programmed by the firmware.

The host never touches display memory. It talks to the PGC through a 1KB
**communication area** at C6000 (three 256-byte FIFOs plus pointers and flags)
using ASCII (`CIRCLE 50`) or hexadecimal command streams, and the 8088 firmware
draws. For CGA emulation the host's writes to B8000 and 3D0-3DF are captured by
hardware and the firmware reprograms the emulator from them.

### The FPGA version

```
            ISA bus                                     VGA connector (and HDMI)
               |                                              ^
          pgc_host.v -------- comm RAM 2KB (EBR) ----+        |
    C6000 comm area, B8000 emulator RAM, 3Dx         |   pgc_video.v
               |                                     |   timing, line buffer,
               |   +-------- pgc_core.v -------------+   256x12 LUT, DAC
               |   |  8088 memory map, registers,         ^   (pgc_hdmiport.v)
               |   |  multi-pel fill engine, IRQ          |
               |   |        ^                             |
               |   |   pgc_cpu.v (z8086 soft 8088)        |
               v   v                                      |
             pgc_sram.v  <---- arbiter ------------------+
       IS61WV5128 512KB SRAM: display memory, emulator RAM, firmware
               ^
          pgc_flash.v: copies the firmware from SPI flash at power-up
```

* **One 25 MHz clock** from the 10 MHz oscillator (PLL: 10 x 80 / 32). This is
  the PGC's own pel clock, and the CPU, SRAM and video all run on it.
* **CPU**: [z8086](https://github.com/nand2mario/z8086) (an 8086 core that runs
  Intel's original microcode), wrapped so that each 16-bit access becomes one
  or two 8-bit transfers like the real 8088. It runs at the original's speed:
  a clock enable gives it 8 CPU clocks per 25 system clocks (8.000 MHz, the
  PGC's CPUCLK), and every byte transferred takes at least 4 CPU clocks
  (T1-T4), so instruction timing follows an 8 MHz 8088. IBM's diagnostic
  checks this (unthrottled, the core ran its timing loop 2.2x too fast).
  DIP switch 2 selects the overclocked setting instead (see
  [Switches](#switches-pgc-bitstream)).
* **SRAM** (single 8-bit, 10 ns): one-cycle reads, two-cycle writes, shared by
  the boot loader, the host, video refresh and the CPU, in that priority order
  (video jumps ahead of the CPU when its line fetch falls behind schedule).
* **Display memory** is stored compacted as `line * 640 + x`; the 8088 still
  sees the PGC's 1KB-per-line window at 80000-FFFFF.
* **Video**: each line is prefetched into a two-line block-RAM buffer during
  the previous line, then goes through the LUT to the 6/7/6-bit VGA DAC (and
  the TFP410 on the HDMI board).
* **CGA emulator**: when FUNCTION bit 1 (EM0H) is 0, the video block fetches
  40 or 80 words per line from the emulator RAM instead of display memory and
  renders them like the emulator card: 8x16 character ROM (U25), attributes,
  blink and cursor for text; the CGA bit-pair shifter for graphics (each CGA
  line shown twice, odd lines from the 2000h bank). It produces the same PEL
  values as the real card (text `{0, ~colour, x, x, x}`, graphics
  `F8 | phase<<2 | pixel`), so the firmware's palette turns them into CGA
  colours.
* **Multi-pel write modes** (the PGC's fast area fill): one CPU write becomes
  up to 20 SRAM writes in hardware, stalling the CPU until done. The real card
  enables DRAM banks (RAS) from mode bits M3:M2 and pel lanes from M1:M0; the
  FPGA models that as bank rule (target / all / up to target / from target) x
  lane rule (the same four choices), which covers all 16 mode codes and
  reproduces MAME's seven special cases.

SRAM layout:

| SRAM address | Contents |
|---|---|
| 00000-4FFFF | display memory, 640 x 512, `line * 640 + x` (lines 480-511 are off screen) |
| 50000-57FFF | CGA emulator RAM, 16K x 16 stored as bytes (even = character, odd = attribute) |
| 60000-6FFFF | IBM firmware image, copied from flash offset 0xF0000 at power-up |

### PGC 8088 memory map

From the processor card logic diagram (decoders U20-U24), checked against the
firmware with `pgc_trace.py` and the RTL simulation:

| 8088 address | Function |
|---|---|
| 00000-07FFF | ROM U44 (starts with the interrupt vector table) |
| 08000-0FFFF | ROM U43 |
| 10000-1001F | state length memory, 16 x 8, even addresses, write only: 10000 + 2s = horizontal state s, 10010 + 2s = vertical state s |
| 18000-1FFFF | CGA emulator RAM: one 16KB half (FUNCTION bit 2) seen twice |
| 28000-2FFFF | 2KB RAM (stack at 2800:0800), mirrored; the host sees 28000-283FF at C6000 |
| 30000 / 30001 | LUT write, index = A8-A1: even byte = R<<4 \| G, odd byte = B |
| 32000 (even) | **MODE**: latches *address* bits A4-A1 = multi-pel write mode and A5 = BOARDEN (3200A and 32020-3203F are the same register) |
| 32001 | control (NIBBLE): bit 0 CPU BLANK (0 = CPU owns the LUT, display blanked), bit 2 / bit 1 = high / low nibble write enable for CPU writes to display memory (6 after start-up), bits 5:4 / 7:6 CPU / display memory board select |
| 34000 | emulator FUNCTION: b0 graphics, b1 EM0H (1 = high-function display, 0 = emulator), b2 CPU bank (16KB half), b3 attribute bit 7 = background intensity, b4 blink phase, b5 80-column dot rate |
| 34001 / 34003 / 34005 / 34007 | emulator start address (high / low + displayed half) and cursor address (high / low), as byte addresses shifted left by one |
| 36001 | emulator CURSOR: bit n = cursor on character scan lines 2n and 2n+1 (blink is done by the firmware) |
| 38000 | LUT read: R<<4 \| G |
| 38001 | LUT read: B in bits 3:0, EM0H in bit 4, emulator jumper W1 in bit 7 |
| 3C001 | INIT strobe: presets the video timing sequencer (maps nothing) |
| 80000-FFFFF | display memory, 1KB per line, 512 lines, x < 640 used, **except** where A19, A9 and A8 are all 1 (offsets 300-3FF of every line): ROM U43. This is how the reset vector at FFFF0 is reached. |

I/O space is unused; the firmware is entirely memory mapped. Interrupts: one
maskable vertical-blanking interrupt, cleared by INTA, with D7 = 0 and D6 = 1
driven during INTA (so vector 40h-7Fh). The 8088 TEST pin is HSYNC.

### Host interface

| Host address | Function |
|---|---|
| C6000-C60FF | output FIFO (host to PGC); write pointer C6300, read pointer C6301 |
| C6100-C61FF | input FIFO (PGC to host); C6302 / C6303 |
| C6200-C62FF | error FIFO; C6304 / C6305; enable with C6308 |
| C6306 / C6307 | cold / warm restart flags, both acted on in the next vertical interrupt: a non-zero C6306 restarts the firmware from its power-on self test (back to the emulator display if switch 1 is closed); a non-zero C6307 resets the command, reply and error FIFOs (300h-305h) and the command processor, and clears C6307 and C6309. Commands already sent are lost either way |
| C6309 / C630A | program upload: the IBM diagnostic sets C6309 = FF, starts its 8088 program through a command in the output FIFO, and reads the result from C630A once the PGC clears C6309 |
| C630B | 1 if CGA emulation can be selected (emulator jumper on) |
| C630C / C630D | display request / acknowledge: 1 = CGA emulation, 0 = high-function |
| C630E / C630F | emulator RAM bank request / acknowledge: bit 1 = the 16KB half the host sees at B8000 (FUNCTION bit 2), set by the firmware's vertical interrupt |
| C63D8-C63DF | host writes to 3D8-3DF (filled by hardware) |
| C63E0-C63FF | host writes to the emulated 6845, at 0x3E0 + index (filled by hardware) |
| C63F8 / C63F9 | firmware version (03 01 for the 1984 firmware) |
| C63FB-C63FE | self test results: A5 (CPU), 5A (ROM low), 55 (ROM high), AA (RAM) |
| C63FF | 50h halts the firmware (it spins with interrupts off), A0h then restarts it from the self test; the idle loop clears other values |
| B8000-BFFFF | CGA emulator RAM, 16KB seen twice (switch 1 closed) |
| 3D0-3DF | CGA registers (switch 1 closed), all readable: even 3D0-3D6 = RAM 0x3D0-0x3D6, and the byte also loads the 6845 index latch (on reads too); odd 3D1-3D7 = 6845 data via RAM 0x3E0 + index; 3D8-3DF via RAM 0x3D8; 3DA = live status (bit 0 horizontal display inactive, bit 3 vertical blanking) |

The communication area is 1KB (the card forces A10 low for host accesses);
the build option `COMM_ALT=1` moves it to C6400. The PGC never interrupts the host and never masters
the bus, so the board's lack of an IRQ line does not matter.

**Bus timing.** Like the real card, the board holds I/O CH RDY (IOCHRDY) low
on every host access except the 3DA status read, from the start of the
strobe until the read data is on the bus or the write has been taken
(typically 200-300 ns), so it works with any ISA clock and wait-state setting.
Before this, comm-area reads needed MEMR# to last about 200 ns, and the
testbench showed a fast PC reading the previous byte with 120 ns strobes.
IOCHRDY is never held longer than 2.5 us.

Two differences from the IBM card, both in the host's favour:

* On the IBM card the communication area is its 8088's own RAM, and every
  host access holds that 8088 off its bus (HOLD) until the access ends, so a
  PC polling back to back slows the PGC down. Here the RAM is dual-ported and
  a host access costs the soft 8088 at most one clock.
* PGCIMG's author found that the IBM card's host logic loses accesses that
  follow the previous one too closely (a race with the 8088's hold
  acknowledge, seen on a 386, not on an XT), so a write is lost or a read
  returns rubbish. This board has no such race. Software that guards against
  it, like PGCIMG with its spacing and read-back checks, still works and
  simply never sees a failure.

## Findings from the logic diagrams and firmware

MAME's `isa/pgc.cpp` is the only other implementation that runs the IBM
firmware. It was a useful starting point, but it fails the IBM diagnostics and
does not implement the CGA emulator, so this project works from the logic
diagrams (transcribed in [pgc_docs/](pgc_docs/README.md)) and the firmware
itself. Findings so far:

1. **The ROM image at the top of memory is permanent.** U43 is selected
   whenever A19, A9 and A8 are all 1, so FFFF0 reaches the reset code. INIT
   (3C001) is only a strobe to the video sequencer. MAME's "INIT swaps the ROM
   at F8000 for emulator RAM" is wrong.
2. **Display lines 480-511 are real memory** at F8000-FFFFF (x < 300h),
   the manual's "20K for other purposes". The firmware keeps its LUT shadow
   there (F8400 = line 481) and other tables.
3. **Emulator RAM is at 18000**, a 16KB window with a bank bit, not at F8000.
4. **LUT updates happen in the vertical interrupt.** The `LUT` command only
   writes the shadow at F8400 + 2 x index; the vblank handler copies half the
   table per frame with `rep movsw` to 30000 (even byte R/G, odd byte B), with
   control bit 0 (CPU BLANK) cleared while it owns the LUT.
5. **The vertical interrupt uses any vector from 40h to 7Fh.** All 64 vectors
   point to one dispatcher (`0025:C96B`) that jumps through a RAM pointer at
   28402. **INT 3 is the firmware's warm-restart entry**, which is why MAME
   (which supplies vector 3) soft-resets.
6. **WAIT / TEST.** Before rewriting the timing registers the firmware executes
   `WAIT` with TEST tied to HSYNC (`0025:4669`).
7. **CGA register capture is hardware.** The firmware reads 3D8/3D9 at
   0x3D8/0x3D9 and 6845 register n at 0x3E0 + n of its RAM and seeds the CGA
   power-on values there itself (`0025:4470`).
8. **CGA emulation availability comes from hardware.** At start-up the
   firmware reads 38001 and enables CGA emulation (C630B = 1, display request
   C630C = 1) only if bit 7 (jumper W1) is 1 and bit 4 (EM0H) is 0. In CGA
   emulation the firmware loads the emulator palette into the LUT (for text,
   pel value = {0, ~colour, x, x, x}).
9. **MODE latches address bits.** Writing anywhere in 32000-3203E (even)
   latches A4-A1 as the write mode and A5 as BOARDEN; that is why the self test
   writes 3200A (mode 5, BOARDEN off) and 32020.
10. **State length memory.** The firmware writes horizontal states 2-7 =
    `0E 01 9D 01 02 17` and vertical states 1-7 = `A0 02 02 0C 0C A0 A0`. With
    horizontal units of 4 pels lasting N+1 units and vertical states of N
    lines, that is 640 active pels (states 4, 5), 96 pels of sync (state 7),
    and 480 active lines (three 160-line states) in 508. It writes the same
    values on every mode change (and derives them from the CGA 6845 values in
    emulation mode).
11. **Scratch use of display memory** never touches x >= 640, so the
    compacted framebuffer is safe (checked with `pgc_trace.py`).
12. **EM0H (FUNCTION bit 1) selects the picture.** The firmware leaves it at
    0 in CGA emulation (FUNCTION 20h/30h, bit 4 toggling for blink) and sets
    it in high-function mode (22h/2Ah).
13. **CGA emulation timing.** In emulation the firmware writes vertical
    states `64 2A 02 20 20 C8 64` (computed from the 6845 R4-R7): 400 active
    lines with 40 extra blank lines above and below, same frame and sync as
    high-function mode, so the monitor does not resync when switching.
14. **Start-up takes about 0.33 s** from power-up with the CPU at 8 MHz
    (firmware copy 45 ms, self test done after about 0.30 s, then the
    firmware clears the screen and sets its display mode). A display
    request written before that is overwritten by the firmware's own start-up
    value, so host software should send a command and wait for it to be
    consumed first.

Found by running IBM's diagnostic against the design (see
[IBM diagnostics](#ibm-diagnostics)):

15. **Even CGA ports read back.** 3D0/3D2/3D4/3D6 land in the PGC's RAM at
    0x3D0-0x3D6 like the other ports, besides loading the 6845 index latch.
    IBM's emulator detection writes 55h/AAh to C63D4 and expects to read them
    from port 3D4. The 6845 register test writes all 32 registers through
    3D4/3D5 and reads them back (they are RAM 0x3E0-0x3FF, so register 31 is
    the C63FF restart byte; the test halts the PGC first).
16. **The CPU speed is part of the specification.** The timing test counts
    the passes of an empty loop between two vertical interrupts and accepts
    2432-2736, i.e. an 8 MHz 8088 within about 6%.
17. **Vertical states take effect one by one.** The timing test loads three
    different state tables and counts HSYNCs (with `WAIT`) between the first
    two vertical interrupts after each load, expecting 464-544 (the tables
    all total 508 lines). That only works if each state's length is read
    when the state begins.
18. **Nibble write enables.** NIBBLE (32001) bit 2 enables the high nibble
    and bit 1 the low nibble of CPU writes to display memory: with bit 2 only,
    writing 55h over FFh must read back 5Fh. The FPGA does a read-modify-write
    per pel when one of them is off.
19. **The write modes check out.** The display memory test writes pel 6 of a
    line in six write modes and checks pels 0-19 against IBM's expected
    patterns (mode 1: pels 4-7, 2: 4-6, 3: 6-7, 5: 0-19, 9: 0-7, 13: 4-19).
    The bank x lane model above gives exactly these.
20. **Restart and bank handshakes run in the vertical interrupt.** A
    non-zero C6306 makes the interrupt handler jump to the power-on self
    test; a C630E different from C630F makes it switch the emulator RAM half
    (FUNCTION bit 2 = C630E bit 1) and copy C630E to C630F. Both need the
    interrupt to be running.

### z8086 interrupt bug (found and fixed here)

With interrupts enabled the firmware crashed every few frames: it would stop
consuming commands, or restart and clear the screen. With the vblank interrupt
disabled it was perfect. The cause is in z8086: at the first clock of an
instruction, the core pops the opcode byte from the prefetch queue **even when
it takes an interrupt instead of executing that instruction**. The interrupt
microcode corrects IP only by the bytes still in the queue, so the return
address pushed on the stack is one byte too far whenever the queue holds the
next opcode, and `IRET` resumes mid-instruction. z8086's tests are
single-instruction vectors without external interrupts, which is why it had not
shown up. The fix (one condition) is part of `pgc_z8086.patch` and should be
reported upstream.

### z8086 CMP write-back bug (found and fixed here)

IBM's diagnostic halts the PGC by writing 50h to C63FF, then restarts it by
writing A0h. The firmware waits in `cmp byte [0x3FF],0A0h / jnz` (with
interrupts off), and on the FPGA the A0h was sometimes lost. z8086 executes
`CMP` (and `TEST`) with a memory operand as a read-modify-write: it writes the
unchanged value back. The real 8086/8088 has no write cycle for them, which is
why they are faster. That is harmless for private memory, but when the host
writes the shared RAM between the CPU's read and its write-back, the host's
value is overwritten. The patch suppresses the write for these instructions.

### Speed (clock enable)

z8086 runs one microcode step per clock and completes a bus cycle as soon as
memory answers, so at 25 MHz it was about 2.2 times faster than the PGC's
8 MHz 8088, and IBM's timing test failed. The patch adds a clock enable to
the core (every register stage is gated by it). `pgc_cpu.v` drives it at
8/25 of the system clock and holds `ready` so that each byte transfer takes at
least four CPU clocks, like the 8088's T1-T4 (a word is two transfers). The
measured loop count is within 1% of the window's centre.

## The CPU core and its patch

`pgc.mk` clones [nand2mario/z8086](https://github.com/nand2mario/z8086) (Apache
2.0) at revision `596d9a6616b90c31f35b0d0947d4c1b11aa7a674` into `pgc_build/`
and applies `pgc_z8086.patch`, which:

1. replaces `return` statements in the `translate()` function with
   assignments, so Yosys can parse it (no functional change);
2. adds a `test_n` input wired to the WAIT instruction's TEST condition;
3. fixes the interrupt-entry prefetch-queue bug described above;
4. stops `CMP`/`TEST` with a memory operand from writing their operand back
   (also above);
5. adds a `ce` clock-enable input that gates every clocked block.

The core's `ucode.hex` is Intel's original 8086 microcode. Its author flags its
copyright status as the main limitation for broader use, so it is fetched at
build time rather than stored here.

Measured on this board's FPGA (iCE40HX4K die used as HX8K, `--hx8k --package tq144:4k`,
as the original Makefile already does):

| Design | Logic cells | Block RAM | Fmax |
|---|---|---|---|
| `cga_top` (original) | 970 / 7680 | 10 / 32 | 80 MHz |
| `mda_top` (original) | 739 / 7680 | 8 / 32 | 100 MHz |
| z8086 alone | 3,703 / 7680 | 3 / 32 | 34.5 MHz |
| `pgc_top` (original board) | 5,618 / 7680 | 22 / 32 | 32.7 MHz (25 MHz needed) |
| `pgc_top` with `-DPGC_HDMI` (HDMI board) | 5,710 / 7680 | 22 / 32 | 34.4 MHz |

The PGC does not fit the official 3,520-cell HX4K configuration; it relies on
the full 7,680-cell array of the HX4K/HX8K die.

## Files

All new files; nothing original is modified (the original `README.md` is now
`READORIG.md`).

| File | Purpose |
|---|---|
| `verilog/pgc_top.v` | FPGA top level: pins, PLL, reset, tristates; `-DPGC_HDMI` for the HDMI board |
| `verilog/pgc_core.v` | 8088 memory map, registers, multi-pel fill engine, interrupt; everything except pins (simulation top) |
| `verilog/pgc_cpu.v` | z8086 wrapper: 16-bit bus to 8-bit transfers, INTA vector, TEST# |
| `verilog/pgc_host.v` | ISA side: communication area, emulator RAM, CGA register capture, 3DA |
| `verilog/pgc_sram.v` | SRAM arbiter and pin timing |
| `verilog/pgc_video.v` | timing, line prefetch, LUT, DAC |
| `verilog/pgc_hdmiport.v` | TFP410 output for the HDMI board: ordered dithering to its 32 colours |
| `verilog/pgc_hdmiport_tb.v` | Icarus Verilog test of the HDMI colour output (`make -f pgc.mk test-hdmi`) |
| `verilog/pgc_flash.v` | copies the firmware from SPI flash to SRAM at power-up |
| `verilog/pgc_ram.v` | block-RAM building blocks, character ROM |
| `verilog/pgc_mkfont.py` | builds the character generator from U25, or from the line-doubled `cga.hex` |
| `verilog/pgc_sim.cpp` | Verilator testbench: SRAM, SPI flash, ISA host, frame grabber |
| `verilog/pgc_trace.py` | firmware tracer on the unicorn CPU emulator |
| `verilog/pgc_diag.py` | runs the IBM diagnostics' PGC test on the RTL (host PC on unicorn, PGC on Verilator) |
| `verilog/pgc_dos.py` | runs a DOS program (for example PGCIMG) on an emulated PC whose PGC is the RTL; DOS layer adapted from PGCIMG's `tests/ibmpgc.py` |
| `verilog/pgc_cosim.py` | the Verilator model as an ISA bus target, shared by the two above |
| `verilog/pgc_z8086.patch` | patch applied to the fetched z8086 core |
| `verilog/pgc.mk` | build, simulation, multiboot and programming targets |
| `verilog/pgc.pcf` | `gremlin.pcf` plus the four SPI flash pins (67, 68, 70, 71) |
| `verilog/pgc_hdmi.pcf` | the same for the HDMI board (TFP410 pins instead of RGBI) |
| `verilog/.gitignore` | keeps `pgc_build/` and `pgc_roms/` out of git |
| `pgc_docs/` | logic diagram transcriptions (processor, emulator, memory cards) |
| `images/pgc_sim_scene.png`, `images/pgc_sim_cga.png`, `images/pgc_hdmi_chart.png` | simulated output shown above |

## Simulation

`pgc_sim.cpp` drives `pgc_core` like the real board:

1. an SPI flash model holds the firmware at 0xF0000; the core copies it into
   the SRAM model (about 1.1M cycles, 45 ms);
2. the CPU boots; the testbench polls C63FB-C63FE through ISA memory reads
   until the self test finishes (about 7.5M cycles, 300 ms);
3. it waits for the firmware's main loop (sends `CA ` and waits for it to be
   consumed); with `--emu` it turns the emulator jumper on and checks the CGA
   host path (B8000 RAM, 3D4/3D5/3D8/3D9 capture, 3DA); `--hf` asks for
   high-function display through C630C; `--cga-mode 1|3|4|6` programs the
   emulated CGA like the BIOS and writes a test pattern to B8000;
4. it sends each `--cmd` string through the output FIFO exactly as the IBM
   manual describes, and waits for the PGC to consume it;
5. after `--settle-frames` frames it saves a frame from the VGA pins and the
   raw framebuffer (`--progress N` reports every N frames).

Typical output:

```
[   1117020] firmware loaded from flash, CPU released from reset
[   7519836] self test C63FB..C63FE = A5 5A 55 AA  (expect A5 5A 55 AA)
[   8120166] firmware initialized (version 03 01, display C630C/D = 01 01)
[  12034486] firmware main loop running (FIFO drained)
[  12044772] consumed (rp == wp == 06)
[  15107250] consumed (rp == wp == 23)
framebuffer colours: 1:306352 14:848
RESULT: self-test PASS, CGA host path not tested, commands consumed
```

A simulated second of PGC time takes roughly 10 seconds. Debug aids:
Verilator `-DPGC_TRACE_LUT` prints LUT writes; `PGC_SAMPLE_PC=1` prints a
histogram of code fetch addresses while waiting for `--hf`;
`PGC_TRAP=0x2830C` (with `PGC_TRAP_AFTER=cycles`) prints the bus history the
first time the CPU writes an address; `PGC_COUNT=addr` counts the CPU's bus
cycles to an address per frame. `--server` turns the testbench into a bus
model driven from stdin (memory and I/O cycles, run N clocks, address
histogram, frame dump); `pgc_diag.py` uses it.

`pgc_trace.py` runs the same firmware on the unicorn CPU emulator with the
schematic memory map (or MAME's with `--mame-map`) and prints every hardware
access; `--watch ADDR`, `--poke OFF=VAL` and `--r38001 VAL` help chase a
behaviour:

```bash
pip install unicorn
python3 pgc_trace.py pgc_roms --irq --accel --log-f8 --cmd 'CA ' --cmd 'LUT 1,15,0,0 '
python3 pgc_trace.py pgc_roms --irq --r38001 0x80 --cmd-at 150 --poke 0x30C=0 --watch 0x2830D
```

## IBM diagnostics

IBM's own test for the PGC is the module `US1PGC.DGS` on the diagnostics
diskettes that came with the card (archived at
[archive.org/details/ibm_pgc_disks](https://archive.org/details/ibm_pgc_disks):
`DIAG208.IMG`, *Diagnostics* 2.08 for the PC/XT, and `DIAGA103.IMG`, the
PC AT diagnostics 1.03; in that AT image the module's sectors read as
blank, so the XT module is the one used here; it checks for an AT itself).
It is IBM copyright and not in this repository.

`pgc_diag.py` runs it against the RTL. The module (8088 code) runs on the
unicorn CPU emulator as the host PC; every access it makes to the PGC
(C6000-C67FF, B8000-BFFFF, ports 3D0-3DF) becomes an ISA bus cycle on the
Verilator model, which runs the IBM firmware (`pgc_sim.cpp --server`). Host
time advances the RTL by about what a 4.77 MHz 8088 would take, and the BIOS
tick count (INT 1Ah) comes from simulated time, so the module's timeouts work
as on a PC. Other ports read FFh (no expansion unit), and the diagnostics
framework's services (INT 80h-94h: screen, keyboard, error log) are stubbed.
The module is called like the framework does (entry 4Fh, AH = 1: run the
tests without operator interaction) and returns AL = 0 when everything
passed, else an error code.

```bash
pip install unicorn
make -f pgc.mk sim pgc_build/pgc_fw.bin
python3 pgc_diag.py --img DIAG208.IMG        # or --dgs US1PGC.DGS; --no-emu: jumper off
```

What it tests, and the results (about 20 s of PGC time, 4 minutes of
simulation):

| Module routine | Test | Result |
|---|---|---|
| 162h / 21Bh | detection: comm RAM at C6000 (55h/AAh), CGA emulator through C63D4 and port 3D4 | found, emulator yes (with switch 1) |
| 533h | halts the PGC (C63FF = 50h), tests the comm RAM's address and data lines, restarts it (A0h), waits for the self test (C6306, C63FB = A5h) and the idle loop | pass |
| 3A8h | comm RAM patterns (1KB), all 32 6845 registers through 3D4/3D5, RAM below 3D0 untouched, restart | pass |
| 60Bh | power-on self test results C63FC-C63FE | pass |
| 34Fh | *8088 program run on the PGC*: vertical interrupt within 20000 loops, HSYNCs per frame (464-544) and CPU loops per frame (2432-2736), for three timing tables | pass (508 lines, 2560 loops) |
| 35Bh | *8088 program*: LUT data and address lines, all 256 entries, walking ones | pass |
| 368h | *8088 program*: display memory data and address lines, all 512 lines x 640 pels with three patterns, six write modes, nibble enables (about 10 s) | pass |
| 39Ch | emulator RAM at B8000: address lines, 16KB patterns in both halves, bank switch through C630E/C630F | pass (emulator only) |
| 3A0h | high-function display test: sends IBM's test drawings through the command FIFO, for an operator to look at | commands consumed, no error (the picture is not judged) |
| 3A4h | CGA emulator display test: draws through the diagnostics framework's screen services, for an operator to look at | returns no error, but with the framework stubbed it does not exercise the PGC; needs a real PC |

Getting there needed the host-port fix and findings 15-20 above, the two
z8086 fixes and the 8 MHz CPU timing. The 8088 programs reach the PGC through
its command FIFO: the module copies each one, behind a short command header,
to C6000, sets C6309 = FFh and the FIFO write pointer, and the firmware's
command processor starts it. The programs report through C630A and jump back
to the firmware (FFFF:0008).

`--turbo` runs it with switch 2 closed (the timing test then fails with
0Eh; add `--skip 34F` to run the rest at full speed, which passes),
`--verbose` logs every framework call and the communication flags,
`--log-cmds FILE` records the bus traffic (it can be replayed into the model),
`--snap PREFIX` saves the final video frame, and `PGC_COUNT=0x280B4` (a
`pgc_sim.cpp` debug aid) counts the timing test's loop passes per frame.

## Running DOS programs (PGCIMG)

`pgc_dos.py` runs a DOS program on an emulated PC whose PGC is the RTL: the
PC (real mode, on unicorn) gets a minimal DOS, the BIOS tick at 0040:006C
and port 61h, and every access to the PGC is an ISA bus cycle on the
Verilator model. Its DOS layer is adapted from
[PGCIMG](https://github.com/trguhq/pgcimg)'s `tests/ibmpgc.py` (CC BY-SA 4.0),
which runs PGCIMG on a Python model of the PGC; here the RTL takes the
model's place. The first key the program waits for is pressed once the
board has run its queued commands; `--out` saves the picture then and
`--expect` compares it with a reference.

```bash
cd /dir/with/pgcimg.exe/and/pictures
python3 /path/to/verilog/pgc_dos.py --emu --out shot --expect ref.ppm pgcimg.exe -v picture.bmp
```

Options: `--emu` (switch 1), `--turbo` (switch 2), `--mips N` for the PC's
speed (default 5, a 386; 0.33 is an XT), `--seconds` (time limit);
`PGC_STROBE=n` shortens the PC's ISA strobes to n clocks, as on a fast PC.

PGCIMG 0.1.18 (its released `pgcimg.exe`) with 160x120 test pictures,
compared with the screen its own emulated IBM PGC gives (same IBM firmware):

| Run | Result |
|---|---|
| 256-colour BMP, 386-speed PC | finds the IBM PGC, 0 bus retries, picture identical at the PGC's 4-bit levels, text display restored |
| 24-bit BMP (dithered), 386 | identical, 0 retries |
| 24-bit BMP, 386 with 120 ns ISA strobes, overclocked 8088 | identical, 0 retries; PGCIMG never waits for the board |
| 256-colour BMP, XT-speed PC | identical, 0 retries; 6.1 s, nearly all of it the XT itself sending rows (0.1 s waiting for the board) |

At 8 MHz PGCIMG reports 0.3 s of its 0.6 s spent waiting for the board;
its own emulated PGC, which runs the firmware at a fixed 0.7 instructions per
microsecond, reports none.

## To do / open questions

* **CGA emulator details** from the transcription not yet modelled: the
  firmware adds the start address to the cursor address (harmless at start
  address 0), CPU/display slot contention ("snow" in 80 columns), the border
  colour (not shown by the real card either), light pen.
* **Switching between emulator and high-function output** is done by EM0H;
  the exact gating on the card (HFGL / HUMPL / BOARDEN) is not fully traced.
* **State length memory**: the horizontal states and the INIT preset are not
  used yet; vertical timing follows the registers state by state.
* The exact FPLA/FPLS behaviour for multi-pel writes (modelled, not
  transcribed; the six modes IBM tests match).
* **IBM diagnostics on hardware**: they pass in co-simulation (MAME fails with
  3905 "cold start cycle power error"). The interactive display tests need a
  person and a real board.
* **Real hardware**: SRAM write timing, flash read after configuration, VGA
  and HDMI monitor acceptance of 30.49 kHz, ISA timing on fast machines (the
  board now holds IOCHRDY on every access, which the simulation checks down
  to 40 ns strobes, but the IOCHRDY driver's timing on the board is not
  measured).
* **Performance**: area fills are SRAM-write bound: measured 2.7M pels/s, so
  a full-screen `CLEARS` takes about 113 ms (7 frames); with the CPU at its
  original 8 MHz, `CLEARS 1 COLOR 14 CIRCLE 150` is consumed in 122 ms.
  How this compares with a real PGC is not measured yet.
* Report the z8086 interrupt and CMP write-back bugs upstream.

## References

* *IBM Personal Computer Professional Graphics Controller Technical Reference*,
  6138161, August 1984 (in IBM *Options and Adapters*), including logic
  diagrams of the processor, emulator and memory cards.
* John Elliott, [Professional Graphics Controller notes](https://www.seasip.info/VintagePC/pgc.html).
* MAME, [`src/devices/bus/isa/pgc.cpp`](https://github.com/mamedev/mame/blob/master/src/devices/bus/isa/pgc.cpp).
* nand2mario, [z8086](https://github.com/nand2mario/z8086).
* yeokm1, [Graphics Gremlin HDMI](https://github.com/yeokm1/graphics-gremlin-hdmi).

## License

Like the original Graphics Gremlin, this work is licensed under a Creative
Commons Attribution-ShareAlike 4.0 International License. See
[LICENSE](LICENSE). The z8086 core is Apache 2.0 and is fetched at build time.
The IBM firmware and character ROMs are not included.
