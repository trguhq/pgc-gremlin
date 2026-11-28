# IBM PGC Emulator Card: logic-diagram transcription

Source: IBM PGC Technical Reference (Aug 15 1984), PDF pages 197-201. These are the printed "Sheet 1 of 5" through "Sheet 5 of 5" (book pages 191-195).
Method: rendered at 6x and 10x, then visually traced with a grid overlay. Long wires were checked with an automatic line and junction
detector (`lines.py`, `lines{2..5}.txt`, `dots{2..5}.txt` in this directory). The tile and crop PNGs are in this directory too.
The firmware cross-checks use `scratchpad/pgc.dis` (a linear disassembly of the u44+u43 image `pgc64k.bin`). In the firmware,
DS=SS=0x2800, so `[0xA000]`=0x32000, `[0xA001]`=0x32001, `[0xC000..C007]`=0x34000..7 and `[0xE001]`=0x36001.

Confidence tags: **CONFIRMED** means the drawing is legible and the reading is consistent. **LIKELY** means the reading is
inferred, or the drawing has an apparent error that I corrected. **UNREADABLE/UNKNOWN** means the information is not on the drawing.

## 0. Drawing conventions and errata (read first)

| # | Item | Status |
|---|------|--------|
| E1 | On Sheet 1, the numbers in parentheses after a connector signal are the printed sheet number **+1**. For example, `DOTCLK(4,5,6)` is used on printed sheets 3,4,5, and `CURSORWTL(6)` on sheet 5. All 30+ references are consistent with this offset. A signal whose `(n)` stands *before* its name is an output of this card. | CONFIRMED |
| E2 | J2-6 is labelled `AERASH(3,4,6)`. Sheets 2, 3 and 5 all call this connector input `(SHT 1) AECASH`, so the connector label is a typo for AECASH. | LIKELY |
| E3 | At the top-left of Sheet 2 the first two input labels read "(SHT 1) ECASH" and "(SHT 5) INITL". The *names* appear swapped, while the sheet refs are right: INITL comes from the connector (sheet 1) and ECASH from U41 (sheet 5). With the swap, ECASH clocks the cursor-compare FF U10b and INITL drives /CCLR of the address counters. That is the only functionally sensible reading. | LIKELY |
| E4 | Sheet 4's attribute bus has a member "AT6". Sheet 5's U39 Q3 output, which latches PAT6, is labelled "AT7 (SHT 4)". Both are the same net: **attribute bit 6** (background R). | LIKELY |
| E5 | Sheet 4's "(SHT 5) LCL" should read (SHT 2). LCL is generated on Sheet 2 by U5 B8. | CONFIRMED (net traced) |
| E6 | On U35 (74ALS174, Sheet 4) the 1D pin is printed "8" and 1Q "6". They are really pins 3 and 2. | LIKELY |
| E7 | U21 (Sheet 3) has only Q3 labelled. The three other wires leaving its right edge are Q2, Q1, Q0 and go to ROM A6, A8, A10. | LIKELY |
| E8 | Sheet 5's "(SHT 1) I3B" is Φ3B. The Sheet 1 cross-reference Φ3B(3,5,6) includes sheet 5. | LIKELY |
| E9 | Gate symbols are drawn in De Morgan form: 74F32 as a bubbled AND and 74F08 as a bubbled OR. In this file the logic follows the **part number** (F32=OR, F08=AND, F11=3-AND). | CONFIRMED |

## 1. Connector signals (Sheet 1)

The card has two 50-pin connectors, J1 and J2. The "Dir" column is from the card's point of view. "Used on" lists printed sheets.

### J1
| Pin | Signal | Dir | Used on / function | Conf |
|---|---|---|---|---|
| 1 | INITL | in | S2: /CCLR of address counters U8/U9 (see E3). Name suggests the "INIT" strobe (0x3C00x read?) | CONFIRMED pin, LIKELY function |
| 2,4 | GND | | | CONFIRMED |
| 5 | DOTCLK (EMDOTCLK) | in | S3/4/5: CP of all 74F194 shift regs, U26/U39 attribute latches, U37 PEL register. Pel clock (25 MHz) | CONFIRMED |
| 6 | +5V | | | CONFIRMED |
| 18 | ERDL | in | S4: U31 /OC (drives RAM read data onto CPUDAT) | CONFIRMED |
| 19 | EM0H | out | FUNCTION bit 1. Not used on this card | CONFIRMED |
| 20 | EWRL | in | S2: U14 A1A (WOL/WIL); S4: U29/U30 DIR, U32 /G | CONFIRMED |
| 21 | EM1H | out | FUNCTION bit 0 (graphics) | CONFIRMED |
| 22 | Φ3B | in | S2: SOH, SOA; S4: PEL bit 2; S5: U41 clock (CAS resync) | CONFIRMED |
| 23 | EM2H | out | FUNCTION bit 5 (80-col, full-rate shift) | CONFIRMED |
| 24 | Φ1B | in | S2: CCK/RCK of U8/U9; S4: U1 row-counter clock | CONFIRMED |
| 25,27,29,31 / 26,28,30,32 | CPUDAT0-3 / CPUDAT4-7 | bi | S2 U2/U3; S4 U31/U32/U35; S5 U40 | CONFIRMED |
| 33..49 odd | CPUAD0-8 | in | S2 | CONFIRMED |
| 34 | STARTADDWTL | in | S2: U2/U3 GW | CONFIRMED |
| 36..44 even | CPUAD9-13 | in | S2 | CONFIRMED |
| 46 | +5V; 48,50 GND | | | CONFIRMED |
| 3,7-17 odd, 8-16 even | n.c. | | | CONFIRMED |

### J2
| Pin | Signal | Dir | Function | Conf |
|---|---|---|---|---|
| 1,3 / 47,49 | GND | | | CONFIRMED |
| 5, 45 | +5V | | | CONFIRMED |
| 2 | LINCNTRCOL | out | inverted RCO of the 4-bit character-row (scan-line) counter U1. Low means the last scan line of a character row (RA=15) | CONFIRMED |
| 4 | ERASH | in | DRAM RAS (U36 inverts it to ERASL; RP3 47Ω to /RAS); also the address-phase mux select | CONFIRMED |
| 6 | AECASH (printed AERASH, see E2) | in | CAS timing; resynced by U41 to Φ3B, becomes ECASH/ECASL/DECASL (/CAS) | LIKELY |
| 8 | EDISPH/CPU | in | 1 = display cycle, 0 = CPU cycle. Steers the address mux and data buffers; U31 latch clock | CONFIRMED |
| 20 | HUMPL | in | U37 /OE: the card drives PIXBUS only while it is low | CONFIRMED |
| 22 | LINCNTEN | in | U1 ENP: advance the scan-line counter (one pulse per line, presumably) | CONFIRMED |
| 23 | FUNCTIONWTL | in | U35 clock | CONFIRMED |
| 24 | DISPL/CPU | in | U5 PLA input I4 only | CONFIRMED |
| 25 | CURSORWTL | in | U40 data-latch clock | CONFIRMED |
| 26 | HENH | in | U5 PLA input (B9). Presumably the horizontal display window | CONFIRMED pin |
| 36..50 even | PIXBUS0-7 | out | U37 74F374 outputs (3-state, /OE=HUMPL) | CONFIRMED |
| 37,39,41,43 | A, B, C, D | in | U5 PLA inputs I0-I3 only. Probably the timing-state code from the processor card | CONFIRMED pin, UNKNOWN meaning |

**Not present on the connector**: MODE WT L (0x32000), NIBBLE WT L (0x32001), any reset, host-bus signals, sync, and any status
output. The MODE and NIBBLE registers therefore live on another card. **CONFIRMED.**

## 2. Chip list
| Ref | Part | Sheet | Role |
|---|---|---|---|
| U2,U3 | 74LS670 | 2 | 4×8 "parameter registers" (start hi/lo, cursor hi/lo); U2=bits7-4, U3=bits3-0 |
| U4 | 74F139 | 2 | a: address-source decoder; b: counter carry gate |
| U5 | **82S153 FPLA (contents unknown)** | 2 | display-address sequencer |
| U6 | 74LS541 | 2 | drives selected parameter register onto EAD bus |
| U7 | 74F521 | 2 | 8-bit cursor comparator (C vs EAD) |
| U8,U9 | 74LS593 | 2 | 8-bit counters with input register, 3-state I/O on EAD: U8 low/row, U9 high/column |
| U10 | 74F74 | 2 | cursor compare two-phase capture |
| U11 | 74LS367 | 2 | CPUAD13..8 → EAD6..1 (CPU column address) |
| U12 | 74LS541 | 2 | CPUAD7..1 + BANK → EAD7..0 (CPU row address) |
| U13 | 74F153 | 2+3 | A half: DRAM A6 mux; B half: SIG (shift mode) mux |
| U14 | 74F139 | 2 | byte-lane write strobes WOL/WIL, buffer selects BSO/BSI |
| U15 | 74F11 | 2,3,5 | SOH gate; A6-mux select gate; blink gate |
| U16 | 74F32 | 2,4 | SOA; FOREL logic; delay buffers for PEL bit 2 |
| U33 | 74F08 | 2,4,5 | U14 A1B; FOREL; ENBCKGND gate |
| U36 | 74F04 | 2,3,4,5 | AECASH inv, SOAL, ERASL, LINCNTRCOL |
| U17-U20 | IMS2620P-12 (16K×4 DRAM, 120 ns, TMS4416 pinout) | 3 | emulator RAM, 16K×16 |
| U21-U24 | 74F194 | 3 | RAM data latch / graphics 2-bit shifter |
| U25 | HN61365P (IBM 6137560) 4K×8 mask ROM | 3 | 8×16 character generator, CE=OE=GND |
| U26 | 74F378 | 3 | attribute latch bits 0-5 |
| U27,U28 | 74F194 | 3 | character dot shifter |
| U1 | 74ALS161 | 4 | scan-line (row address) counter RA0-RA3 |
| U29,U30 | 74ALS245 | 4 | ED bus to YD bus transceivers (even/odd byte) |
| U31 | 74ALS574 | 4 | CPU read-data latch |
| U32 | 74ALS541 | 4 | CPU write-data buffer |
| U34 | 74F158 | 4 | fg/bg colour 2:1 mux (inverting) |
| U35 | 74ALS174 | 4 | FUNCTION register |
| U37 | 74F374 | 4 | PEL bus output register |
| U39 | 74F378 | 5 | attribute bits 6/7 processing + cursor pipeline |
| U40 | 74LS354 | 5 | CURSOR shape register / 8:1 mux |
| U41 | 74F74 | 5 | CAS resynchronizer |
| RP1 | 4.7k SIP | 5 | pull-ups RPUL1,2,3,6 etc. |
| RP3 | 47Ω | 3,5 | series terminations on /RAS, /CAS, /W |

## 3. Emulator RAM (Sheets 2, 3, 4)

### 3.1 Organization (CONFIRMED)
- There are four IMS2620P-12 parts (16K×4), giving **16K × 16** (32 KB).
- U17 holds DQ4..1 = ED7..4 and U18 holds ED3..0. Together they are the **low byte ED0-7**, the even byte = character code / even graphics byte. Their /W is **WOL**.
- U19 holds ED15..12 and U20 holds ED11..8. Together they are the **high byte ED8-15**, the odd byte = attribute / odd graphics byte. Their /W is **WIL**.
- All four parts share /RAS = ERASL (U36 inverts ERASH; RP3 47Ω), /CAS = DECASL (from U41; RP3 47Ω) and OE = GND (LIKELY).
- DRAM address pins: A7=EAD7, A5..A0 = EAD5..EAD0, and **A6 = U13 ZA** (the mux output). The 4416-type part takes an 8-bit row (A0-A7) and a 6-bit column (A1-A6).

### 3.2 Address multiplexing: the EAD7..0 bus (CONFIRMED)
U4a decodes the address source from A1a = EDISPH/CPU and A0a = ERASL. It is enabled by /Ea = PLA B6.

| EDISPH/CPU | ERASL | U4a output | EAD source | Meaning |
|---|---|---|---|---|
| 0 (CPU) | 1 (RAS not yet asserted) | O1a → U12 /G | EAD7..1 = CPUAD7..1, **EAD0 = BANK** | CPU row address |
| 0 | 0 (RAS asserted) | O0a → U11 /G | EAD6..1 = CPUAD13..8 (EAD0/7 floating) | CPU column address |
| 1 (display) | 1 | O3a → U8 /G | U8 counter QA..QH → EAD0..7 | display row = low counter byte |
| 1 | 0 | O2a → U9 /G | U9: QA..QF→EAD1..6, QG→EAD0, QH→EAD7 | display column = high counter byte |

There is a separate path while PLA B2 (RB) = 0: U6 drives the selected start-address register onto EAD, so the counters can load it.
The PLA must then hold U4a disabled through B6 (LIKELY).

**DRAM A6 mux (U13 A half, Sheet 3)**: ZA = S0 ? RA1 : EAD6, where S0 = U15(3,4,5) = AECASH · EDISPH/CPU · EM1H.
In graphics display cycles, during the CAS phase, column bit A6 is therefore replaced by scan-line bit RA1. **CONFIRMED.**

Resulting logical map:
- CPU byte address bits: B0 = CPUAD0 = byte lane; B1..B7 → row A1..A7; B8..B13 → column A1..A6; **row A0 = BANK** (FUNCTION bit 2).
  The CPU path has no A14, so the CPU sees one 16 KB half at a time. That half is mirrored throughout the window (B8000/BC000 on the host).
  **CONFIRMED.**
- CPU byte address bit 13 (0x2000) is column A6. That is exactly the bit replaced by RA1 in graphics mode, so the CGA even/odd
  scan-line banks fall out of the hardware. **CONFIRMED.**

### 3.3 Byte lanes and CPU data path (Sheet 2 U14, Sheet 4)
- U14a (enabled when EDISPH/CPU=0) has A1A = EWRL and A0A = CPUAD0 (a bus tap). It decodes **WOL = O0A** (write the even byte, ED0-7) and **WIL = O1A** (write the odd byte, ED8-15). **CONFIRMED.**
- U14b (enabled when EDISPH/CPU=0) has A1B = U33 = /AECASH·ERASL, which is low while RAS or CAS is asserted, and A0B = CPUAD0. It decodes **BSO = O0B** → U29 /G (ED0-7 ↔ YD) and **BSI = O1B** → U30 /G (ED8-15 ↔ YD). **CONFIRMED.**
- On writes, U32 drives YD from CPUDAT (/G = EWRL), and U29/U30 DIR = EWRL (0 means YD→ED). **CONFIRMED.**
- On reads, U29/U30 pass ED→YD. U31 (74ALS574) **latches YD on the rising edge of EDISPH/CPU**, at the end of the CPU slot, and drives CPUDAT while ERDL is low. The read is therefore a slot access: the processor card has to stretch the bus cycle until the slot completes. **CONFIRMED** wiring, LIKELY interpretation.
- So the even CPU address carries the character/even byte and the odd CPU address carries the attribute/odd byte. This matches CGA. **CONFIRMED.**
- The card cannot tell host accesses from 8088 accesses. Both arrive as "CPU" cycles on CPUAD/CPUDAT from the processor card. **CONFIRMED.**

### 3.4 Arbitration and timing
All arbitration happens on the processor card. This card only obeys EDISPH/CPU, DISPL/CPU, ERASH, AECASH, EWRL and ERDL.
- **CAS resync**: U41a has D = AECASH and CP = Φ3B. Its outputs are Q = ECASH and /Q = ECASL, which becomes DECASL (RP3) and drives the DRAM /CAS.
- **Shift-register load pulse**: SOH = ERASL · AECASH · Φ3B (U15 on Sheet 2). It is true when RAS is already de-asserted but CAS (AECASH) is still asserted and Φ3B is high. That is the tail of a cycle in which CAS outlives RAS (the 4416 keeps its output valid while CAS is low). SOAL = /SOH (U36) enables the attribute latches U26/U39. **CONFIRMED** logic. The "display cycles end RAS-before-CAS" interpretation is LIKELY.
- Manual p.28 says the CPU and the display have equal access except in 80-column text, where CPU access causes random patterns (snow). That fits one RAM slot per 8 dots, with 80-column text consuming every slot. LIKELY.

## 4. Registers written by the 8088

The firmware writes FUNCTION at 0x34000. STARTADD occupies 0x34001/3/5/7, so A0 distinguishes it from FUNCTION. CURSOR is at 0x36001.

### 4.1 FUNCTION WT L, 0x34000. U35 74ALS174, 6 bits, clocked on the rising edge of FUNCTIONWTL, CLR tied to RPUL3 (no reset). **CONFIRMED** bit→net mapping.
| Bit | Net | Effect on this card | Firmware usage |
|---|---|---|---|
| D0 | **EM1H** | **Graphics mode.** Effects: U34 mux disabled and PIX7=1 (PEL 0xF8-0xFF); U1 reloads 12 instead of 0 (4 lines per "row"); DRAM col A6 := RA1 (odd/even bank); U21-24 shift instead of hold; SIG = SOA; PLA input; connector J1-21 | set (=1) by graphics setup (0x48C3) |
| D1 | **EM0H** | no load on this card; connector J1-19 only | init value has it set (0x2A). Mode setups clear it (`and 0xDC`); the VBL LUT-copy path sets it (`or 2`) |
| D2 | **BANK** | CPU-access 16 KB half (DRAM row A0 in CPU cycles) | = bit1 of shared byte [0x30E] |
| D3 | **INTENH** | 1 = attribute bit 7 is background intensity: ENBCKGNDH = attr7·INTENH | set when 3D8 bit 5 (blink enable) = 0 |
| D4 | **CHARL** | blink phase: ENALPHAL = CHARL·attr7. 1 hides characters whose attr7 = 1 | toggled every 16 VBLs only when D3 = 0. Cleared whenever blink mode changes |
| D5 | **EM2H** | 1 = dot shifter at full DOTCLK rate (8 dots/char, **80-column text**). 0 = half rate (Φ3B), used by 40-column text and both graphics modes. Also a PLA input and connector J1-23 | 80-column setup sets it; 40-column and graphics clear it |
| D6,D7 | n.c. | | |

The firmware's values are 0x2A at init. Each mode setup first applies `[0x4AC] & 0xDC`. 40×25 text then has D0=D1=D5=0, 80×25 text sets D5, and graphics sets D0.
**640 vs 320 graphics is not distinguished on this card. Only the LUT contents differ** (see §6). **CONFIRMED** by both the hardware and the firmware.

### 4.2 STARTADD WT L, 0x34001 + 2·n. U2/U3 74LS670 4×8 register file, written while GW is low, n = CPUAD2:CPUAD1. **CONFIRMED**
Reads: RA = **ERASL**. RB = **PLA B2**, which also enables U6. The register outputs C7..0 go to U6 and U7.

| n | Addr | Read when | Destination | Bit meaning (per firmware) |
|---|---|---|---|---|
| 0 | 0x34001 | RB=0, ERASL=0 | U6 → EAD → **U9** input register (high/column counter) | D6..D1 = word-addr bits W12..W7 (col A6..A1). D0 → counter bit QG (not a RAM address bit). D7 → QH (=W13, not a RAM address bit). Firmware writes `((2*start)>>8 & 0x7F) << 1` |
| 1 | 0x34003 | RB=0, ERASL=1 | U6 → EAD → **U8** input register (low/row counter) | D7..D1 = W6..W0 (row A7..A1). **D0 = row A0 = which 16 KB half the display shows.** Firmware writes `(2*start & 0xFF) | ([0x30E]&1)` |
| 2 | 0x34005 | RB=1, ERASL=0 | U7 comparator vs U9 output on EAD (column phase) | cursor high, same format as n=0 |
| 3 | 0x34007 | RB=1, ERASL=1 | U7 comparator vs U8 output on EAD (row phase) | cursor low, same format as n=1 |

The manual's "four parameter registers" (p.12) are these four. The firmware writes them during VBL (routine 0x43D0) and only when they change.
**Firmware quirk:** the cursor registers get `2*(R14:R15 + R12:R13)`, i.e. the start address is *added* to the 6845 cursor address.
On straightforward hardware this is wrong whenever start ≠ 0 (see open questions).

### 4.3 CURSOR WT L, 0x36001. U40 74LS354. **CONFIRMED** wiring
- D7..D0 = CPUDAT7..0, latched by CURSORWTL (pin 9). S2,S1,S0 = **RA3,RA2,RA1**. SC = GND (transparent select). G2 = GND, G3 = RPUL3 (high), **G1 = U39 Q4** (latched cursor match, active low).
- The output W (inverted, 3-state, pulled up by RP1) feeds U39 D0, and U39 Q0 = **CURSORL**.
- **Bit n turns the cursor on for character scan lines 2n and 2n+1** of the 16-line cell, but only at the cursor address.
- Firmware (0x4425): mask = bits [R10..R11] with values clipped to 0-7. If R10 > R11 the mask wraps (split cursor). The mask is 0 if R10 bits 5-6 ≠ 0 or R10 ≥ 8.
  Each CGA cursor line therefore becomes 2 PGC lines. **Blink is done in firmware**: the VBL handler alternates 0 and the mask every 8 VBLs (`[0x660]^=[0x661]`).

### 4.4 Registers NOT on this card
MODE WT L (0x32000) and NIBBLE WT L (0x32001) have no connector pins. Firmware: NIBBLE bit 0 = "emulator display enabled". It is set when 3D8 bit 3 = 1 and R6 ≠ 0, and cleared while the mode or LUT is being reprogrammed. The init value is 6.
It probably drives HUMPL or PEL-source selection on another card. LIKELY.

## 5. Display address generation (Sheets 2, 4)

### 5.1 Character address counter: U8 (low) and U9 (high), two 74LS593 on the EAD bus. **CONFIRMED** wiring
| Pin | U8 | U9 |
|---|---|---|
| I/O | QA..QH ↔ EAD0..7 | QA..QF ↔ EAD1..6, **QG ↔ EAD0, QH ↔ EAD7** |
| CCK, RCK | Φ1B | Φ1B |
| count enable | CCKEN(15) = **PLA B7**; /CCKEN(14) = RPUL2 | /CCKEN(14) = U4b /O3b = NOT(B7 · U8 carry); CCKEN(15) = GND |
| /RCKEN | **PLA B5** | **PLA B4** |
| /CLOAD | **PLA B3** | **PLA B3** |
| /CCLR | INITL (see E3) | INITL |
| /G, G | /G = U4 O3a, G = RPUL2 | /G = U4 O2a, G = RPUL2 |

Each counter has one of its two count enables tied inactive. The counter can only work if a single enable suffices (OR semantics).
Functionally, U8 counts on Φ1B when B7 = 1, and U9 counts when B7 = 1 and U8 is at its terminal count. LIKELY.

How the 593 is meant to be used (LIKELY): the input register holds the **row-start address**.
- During vertical blanking, the start address is loaded from U2/U3 through U6 (RB=0).
- /CLOAD copies the row start into the counter at the start of each scan line.
- At the end of the last scan line of a row, the counter value (which is driving EAD) is captured back into the input register with RCK. U8 captures during the ERASL=1 phase (B5) and U9 during the ERASL=0 phase (B4). That value becomes the next row start.
- This is why there is no row-offset register: the line width equals the number of fetches.

**Important oddity (LIKELY interpretation):** the counter's **LSB, U8.QA, is on DRAM row A0**, the same bit that BANK drives in CPU cycles (the firmware's display-half flag).
The character word address W0 is on U8.QB. For the display to stay in one 16 KB half, the counter must advance by **2 per fetched word**.
A consistent reading: there is one RAM slot every 8 dots, and the counter steps once per slot (Φ1B, B7).
- In 40-column text and graphics, the display fetch uses the slots where QA = flag, and the other slots go to the CPU.
- In 80-column text (EM2H, a PLA input), the PLA enables two Φ1B counts per slot.

This is UNVERIFIABLE without the 82S153 fuse map. For an FPGA: keep a 13-bit word counter plus a fixed "display bank" bit, and advance the counter once per displayed word.

### 5.2 Scan-line counter: U1 74ALS161, Sheet 4. **CONFIRMED**
- CK = Φ1B, ENP = LINCNTEN (connector), ENT = CLR = RPUL2, /LOAD = **LCL = PLA B8**.
- Load data D,C,B,A = EM1H, EM1H, 0, 0. In **text it loads 0 and counts RA = 0..15** (16 lines per character row, one per PGC line). In **graphics it loads 12 and counts 12..15** (4 PGC lines per counter row).
- QA..QD = RA0..RA3. They go to ROM A0..A3, to U40 S0..S2 (RA1..RA3), and RA1 goes to the DRAM A6 mux. RCO is inverted by U36 to give LINCNTRCOL (J2-2).
- **Graphics line doubling and interleave:** RA0 toggles every PGC line, and RA1 replaces address bit 13 during display CAS. The sequence is: lines 12,13 → bank 0x0000 (CGA even line, shown twice); lines 14,15 → bank 0x2000 (CGA odd line, shown twice); then the row start advances by 40 words = 80 bytes. 200 CGA lines × 2 = 400 PGC lines. **CONFIRMED** logic. The capture-at-row-end behaviour is LIKELY.
- **Text:** 25 rows × 16 = 400 lines with a native 8×16 font. There is no line doubling in text mode.
- Words per line, inferred from 640 dots: 80-column = 80 words at 8 dots each; 40-column = 40 at 16; graphics = 40 words (80 bytes) at 16 dots each. LIKELY; it is set by the processor-card timing and the PLA.

### 5.3 Cursor comparator (U7, U10). **CONFIRMED** wiring
- U10a: D = /A=B (U7 pin 19), CP = ERASH↑ (RAS asserted, row address on EAD), CD = ECASL, Q1 → U7 /IA=B.
- U10b: D = /A=B, CP = **ECASH↑** (CAS asserted, column on EAD; see E3), Q2 = **CURSL**.
- The result: CURSL is low when the row byte matched register 3 and the column byte matches register 2. It is re-evaluated on every RAM cycle.
- U39 samples CURSL into Q4 at the display load (SOAL), then copies Q4 into Q0 at the next load (see §6.3). This aligns the cursor with the character's dots, which arrive one fetch later.

## 6. Character ROM, attributes, PEL output (Sheets 3, 4, 5)

### 6.1 Data latches and shifters (CONFIRMED)
| Reg | P3,P2,P1,P0 | Outputs |
|---|---|---|
| U21 | ED0,ED2,ED4,ED6 | Q3→ROM A4, Q2→A6, Q1→A8, Q0→A10 **and GSR0**. DSR/DSL = U23.Q0 |
| U22 | ED1,ED3,ED5,ED7 | Q3→A5, Q2→A7, Q1→A9, Q0→A11 **and GSR1**. DSR/DSL = U24.Q0 |
| U23 | ED8,ED10,ED12,ED14 | Q3=PAT0, Q2=PAT2, Q1=PAT4, Q0=PAT6 (and → U21 serial) |
| U24 | ED9,ED11,ED13,ED15 | Q3=PAT1, Q2=PAT3, Q1=PAT5, Q0=PAT7 (and → U22 serial) |

- U21-U24: CP = EMDOTCLK, MR = RPUL6, **S0 = SOH, S1 = SIG**. U23/U24 DSR/DSL = GND.
- SIG = U13 B half = EM1H ? SOA : SOH, where SOA = Φ3B | EM2H (U16) and SOH is as in §3.4.
- **Text (EM1H=0):** S1 = S0 = SOH, so the registers load on SOH and otherwise hold. They act as a plain latch holding the char code and attribute.
- **Graphics (EM1H=1):** the registers load on SOH, and otherwise **shift left (Q3→Q0) whenever SOA = 1**. With EM2H = 0 that means every other dot (Φ3B).
  - GSR1:GSR0 (U22.Q0:U21.Q0) output the bit pairs (7,6), (5,4), (3,2), (1,0) of the even byte, then (15,14) … (9,8), i.e. the odd byte.
  - That is 8 two-bit pairs per 16-dot word, in CGA order: bits 7-6 are the leftmost pixel. **CONFIRMED.**

### 6.2 Character ROM (U25, 6137560)
- **Address = char_code·16 + RA**: A0-A3 = RA0-3, A4-A11 = char bits 0-7 (ED0..ED7). CE and OE are tied to GND. **CONFIRMED.**
- Dot shifter: U27 gets P0..P3 = O7,O6,O5,O4 and U28 gets P0..P3 = O3,O2,O1,O0. U27 Q3 → U28 DSR, U27 DSR/DSL = 1, U28 DSL = 0. Output = U28 Q3 = **ALPHADOTSL**. Control is S1 = SIG (= SOH in text) and **S0 = SOA**, with CP = EMDOTCLK.
  - SOH loads the shifter. Otherwise it **shifts right on every dot (80-column, EM2H=1) or every other dot (40-column)**. **CONFIRMED.**
- **Discrepancy:** as drawn, the shift order is O0, O1, …, O7, and FOREL needs ALPHADOTSL = 0 for "ink". The ROM dump's glyphs, however, are correct when read MSB-left with 1 = ink: 'F', 'L' and '/' all look right (`roms/6137560.u25`). Either the drawing mis-numbers the ROM outputs and polarity, or the dump was not raw. **FPGA guidance: use the dump MSB-first with 1 = foreground.** UNRESOLVED.

### 6.3 Attribute and blink/cursor pipeline (CONFIRMED)
- U26 (74F378, /E = SOAL, CP = EMDOTCLK): AT0..AT5 = PAT0..PAT5.
- U39 (74F378, /E = SOAL, CP = EMDOTCLK):

| U39 input | Source | U39 output | Meaning |
|---|---|---|---|
| D3 | PAT6 | Q3 = "AT7" | attribute bit 6 (see E4) |
| D2 | U15 = CHARL · PAT7 | Q2 = **ENALPHAL** | 0 means the character is shown |
| D1 | U33 = PAT7 · INTENH | Q1 = **ENBCKGNDH** | background intensity |
| D5, D4 | CURSL | Q4 | → U40 G1 |
| D0 | U40 W (pull-up RP1) | Q0 = **CURSORL** | cursor on this dot row |

- **FOREL** = CURSORL · (ENALPHAL + ALPHADOTSL) (U16 and U33 on Sheet 4). It is low (foreground) when the cursor is active, or when characters are enabled and the dot is on.

### 6.4 PEL bus value (U34, U37). **CONFIRMED**
- U34 (74F158, inverting 2:1): S = FOREL, /E = EM1H. I0 = AT3..AT0 (foreground). I1 = {ENBCKGNDH, AT6, AT5, AT4} (background).
- U37 (74F374, CP = EMDOTCLK, /OE = HUMPL): D7 = **EM1H**, D6..D3 = U34 ZD..ZA, D2 = Φ3B (through two U16 buffers), D1 = GSR1, D0 = GSR0.

| Mode | PIX7 | PIX6..3 | PIX2 | PIX1 | PIX0 | LUT entries used |
|---|---|---|---|---|---|---|
| Text (40/80) | 0 | **NOT colour[3:0]**. colour = fg = attr[3:0] when FOREL=0, else bg = {attr7·INTENH, attr[6:4]} | Φ3B (toggles each dot) | char bit 7 (of the char being *fetched*, junk) | char bit 6 (junk) | **0x00-0x7F**: entries `8·(15-c) … 8·(15-c)+7` must all hold CGA colour c |
| Graphics 320×200 | 1 | 1111 (mux disabled) | ph | C1 | C0 | 0xF8+c and 0xFC+c = palette colour c (c = C1C0) |
| Graphics 640×200 | 1 | 1111 | ph (0 = left/bit7, 1 = right/bit6) | bit 2k+1 | bit 2k | F8=F9=FC=FE = black, FA=FB=FD=FF = foreground |

- The graphics rows match the firmware exactly. Routine 0x4545+ writes the LUT words at 0x301F0..0x301FE, which are entries 0xF8..0xFF:
  - 320×200: `[F8]=bg(3D9&15)`, F9-FB = palette, F8-FB repeated at FC-FF.
  - 640×200: `0,0,fg,fg,0,fg,0,fg`.
  - The firmware's LUT word format is 0x0BRG (4 bits each).
- In text mode, the firmware's palette for 0x00-0x7F was not found as a table in ROM. **Open question.**
- Border (3D9 in text mode): not implemented on this card. Outside HUMPL the card does not drive PIXBUS.

## 7. Timing and synchronization
- This card has **no oscillator or sync logic**. All timing comes from the processor/timing card:
  - DOTCLK (pel clock; 25 MHz assumed)
  - Φ1B and Φ3B (clock phases; Φ3B behaves as a dot/2 enable, LIKELY)
  - ERASH, AECASH, EDISPH/CPU, DISPL/CPU, HENH
  - A..D (probably the timing state machine's state code)
  - LINCNTEN, HUMPL, INITL
- Where the 400 active lines sit within the 480/508-line raster, and the horizontal position, is decided entirely off-card. On this card that shows up through HUMPL, LINCNTEN, A..D and HENH. **CONFIRMED** (no such logic exists here).
- Firmware evidence for the off-card timing (processor-card state-length registers at 0x10004..0x1001E, written with ES=0x1000):

| Reg | Native/init | 40×25 | 80×25 and graphics |
|---|---|---|---|
| 0x04 | 0x0E | 0x08 | 0x0C |
| 0x06 | 0x01 | 0x07 | 0x03 |
| 0x08 | 0x9D | 0x97 | 0x9B |
| 0x0A | 0x01 | 0x07 | 0x03 |
| 0x0C | 0x02 | 0x02 | 0x02 |
| 0x0E | 0x17 | 0x17 | 0x17 |

  The horizontal values differ by mode, probably to compensate the emulator pipeline.
  Vertical (routine 0x493C) is computed from CGA R4-R7:
  - T = 8(R4+1)+R5 in text, 2(R4+1)+R5 in graphics (=262 for BIOS values).
  - D = 8·min(R6,R7) in text, 2·min(R6,R7) in graphics (=200 CGA lines).
  - V = 8·R7 in text, 2·R7 in graphics (=224).
  - Writes: [0x1C]=D, [0x1E]=[0x12]=D/2, [0x14]=2·(V−D−3)=42, [0x16]=2, [0x18]=[0x1A]=T−8−V+2=32. The native values are 0xA0,0xA0,0xA0,2,2,0x0C,0x0C.
  - So the vertical placement follows CGA R6/R7. The meaning of the units belongs to the processor-card analysis.

## 8. Status, PLA, unknown-content parts
- **No status is readable on this card.** The only CPU read path is the RAM read latch U31. 3DA retrace bits and light-pen registers must be on other cards (the firmware reads 0x38001 bits 0x80/0x40/0x20/0x10, 0x3A000 and 0x3E000). **CONFIRMED.** LINCNTRCOL is an output to the processor card.
- **U5 82S153 FPLA, fuse map UNKNOWN.**
  - Inputs: I0=A, I1=B, I2=C, I3=D, I4=DISPL/CPU, I5=AECASH, I6=EM1H, I7=EM2H, B1(pin 11)=EDISPH/CPU, B9(pin 19)=HENH. B0 is unused.
  - Outputs:

| Pin | Name | Function |
|---|---|---|
| B2 (12) | RB | parameter-register read bit 1 and U6 /G (0 = put the start address on EAD) |
| B3 (13) | /CLOAD | counter ← input register |
| B4 (14) | U9 /RCKEN | |
| B5 (15) | U8 /RCKEN | |
| B6 (16) | U4a /Ea | address-source enable |
| B7 (17) | count enable | |
| B8 (18) | LCL | U1 /LOAD |

  - Inferred job: per-frame start-address load, per-line reload, per-row capture, and per-fetch counting (1× or 2×, see §5.1), all sequenced by the processor card's state code A..D and HENH. Its equations have to be re-derived from behaviour.
- **U25 HN61365P** = IBM 6137560 (dump available). See §6.2 for the bit-order and polarity issue.

## 9. Open questions
1. 82S153 contents: exactly when start loads, reloads, captures and counts happen, and whether the counter steps twice per word (§5.1).
2. Meaning of A, B, C, D, HENH, DISPL/CPU (versus EDISPH/CPU), and INITL; which processor-card strobes generate them.
3. Character ROM bit order and polarity versus the dump (§6.2).
4. Whether the firmware's cursor = 2·(cursor+start) is a firmware bug or reflects relative addressing. The drawn hardware compares absolute counter values.
5. EM0H's function on the other card, and what NIBBLE bit 0 and HUMPL control.
6. Where the firmware loads LUT 0x00-0x7F for text mode. The hardware requires colour c at `8·(15−c)..+7`.
7. 74LS593 count-enable semantics: the drawn tie-offs only work if CCKEN and /CCKEN are OR'ed.
