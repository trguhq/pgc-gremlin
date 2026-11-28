# IBM PGC — Processor Card transcription (Logic Diagrams, Sheets 1-7 of 7)

Source: OA - IBM Professional Graphics Controller.pdf, PDF pages 190-196 (pypdfium2 index 189-195).
Embedded scans are 1-bit, ~3300x4900 px. They were extracted at native resolution, rotated with
`rotate(-90)`, and cut into tiles: `s<sheet>_r<row>_c<col>.png` (1400x1000, 200 px overlap,
origin x=350+1200*c, y=200+800*r). The `up_<idx>.png` files are full upright sheets and the
`z*.png` files are zoomed crops. Everything is in this directory.

Confidence tags:
* **CONFIRMED**: legible on the drawing.
* **LIKELY**: line traced through dense or bused routing, or the inference is strong.
* **INFERRED**: reasoning from the circuit and/or firmware; nothing drawn shows it.
* **UNREADABLE/UNKNOWN**: not drawn, or the contents of a programmable part.

Firmware cross-checks use `scratchpad/pgc.dis` (disassembly of the 64 KB ROM image) and the ROM
IVT. They are marked **FW**.

> **Sheet cross-reference quirk (CONFIRMED):** on Sheet 1 the "(n)" sheet references are offset by +2.
> (4)=Sheet 2, (5)=Sheet 3, (6)=Sheet 4, (7)=Sheet 5, (8)=Sheet 6, (9)=Sheet 7. The other sheets use
> "(SHT n)" with the true numbers. A few of them are wrong as well, e.g. Sheet 2 calls
> I/O CH RDY "(SHT 3)" and Sheet 3 calls COMMRAMENL "(SHT 4)".
> On Sheet 1, a label on the **left** of a connector pin is a signal the processor card **drives**,
> and a label on the **right** is an **input** to the processor card. This was checked against the
> emulator card Sheet 1 (PDF p.197, which has a text layer).

---------------------------------------------------------------------------------------------------

## 1. Connectors (Sheet 1)

### 1.1 ISA edge connector PA1/PB1 (Sheet 1). CONFIRMED

| Pin | Signal | Used by | Notes |
|---|---|---|---|
| A1 | (I/O CH CK) | not connected | |
| A2..A9 | +D7..+D0 | Sheet 2: U4 74ALS245 A-side; U28 74ALS241 drives D0-D3 | A2=D7 … A9=D0 |
| A10 | I/O CH RDY | **driven** by Sheet 2 U8 82S153 pin 11 (B1) | the only "wait" output to the host |
| A11 | +AEN | Sheet 2 U70 74F32 (qualifies IOR/IOW only) | |
| A12..A31 | +A19..+A0 | Sheet 2 decoders/buffers | A12=A19 … A31=A0 |
| B1, B10, B31 | GND | | |
| B2 | +RESET DRV | Sheet 3 U26 → 8284 RES | the only reset source |
| B3, B29 | +5V | | |
| B11 | MEMW L | Sheet 2 | |
| B12 | MEMR L | Sheet 2 | |
| B13 | IOW L | Sheet 2 | |
| B14 | IOR L | Sheet 2 | |
| all other B pins | — | **not connected** | **no IRQ (B4/B21-B25), no DRQ/DACK, no CLK/OSC, no ALE, no 0WS, no -5/±12 V** |

**No host interrupt is used.** IOCHRDY and AEN are the only bus-control signals, apart from the strobes and RESET DRV.

### 1.2 J1 (50-pin inter-card ribbon: processor ↔ emulator card ↔ memory card). CONFIRMED (Sheet 1)

Direction is from the processor card's point of view (OUT = the processor card drives it).

| Pin | Signal | Dir | Processor-card source/sink |
|---|---|---|---|
| 1 | INITL | OUT | Sheet 3 U21 Y5 (read of 0x3C001) |
| 2,4 | GND | | |
| 3 | INITH | OUT | Sheet 3 U50 (INITL inverted) |
| 5 | DOTCLK | IN | Sheet 6 (DAC strobe through U50) |
| 6 | RESERVED | | |
| 7 | MODEWTL | OUT | Sheet 3 U22 Y2 (write 0x32000 even) |
| 8 | EVERESTL | OUT | from Sheet 4. Not named there; most likely = **HFGL** (U34 O3). LIKELY |
| 9 | ΦD | IN | Sheet 4 U27 I15 (and Sheet 7 per the ref) |
| 10 | DISPRDL | OUT | Sheet 3 U46 O2A |
| 11 | ΦC | IN | Sheet 7 per the ref. Not found on Sheet 7 |
| 12 | DISPWRL | OUT | Sheet 3 U46 O1A |
| 13,15,17 | DRAM4, DRAM3, DRAM2 | OUT | Sheet 7 U56 TBP28L22 Q2,Q1,Q0 |
| 14 | DISPRDYL | IN | Sheet 3 U2 → 8284 RDY2 |
| 16 | RESERVED | | |
| 18 | ERDL | OUT | Sheet 3 U46 O1B |
| 19,21,23 | EM0H, EM1H, EM2H | IN | from the emulator card. EM0H → Sheet 4/5/6. EM2H → U27 I10 + RP1 |
| 20 | EWRL | OUT | Sheet 3 U46 O2B |
| 22 | Φ3B | — | marked (NC) on the processor card |
| 24 | Φ1B | IN | Sheet 4 master clock (U27, U30, U31, U38, U39) + Sheet 7 |
| 25,27,29,31 | CPUDAT0..3 | I/O | |
| 26,28,30,32 | CPUDAT4..7 | I/O | |
| 33..49 odd | CPUAD0..CPUAD8 | OUT | |
| 34 | STARTADDWTL | OUT | Sheet 3 U22 Y5 (write 0x34001 odd) |
| 36..44 even | CPUAD9..CPUAD13 | OUT | (CPUAD14-19 never leave the card) |
| 46 | RESERVED | | |
| 48,50 | GND | | |

### 1.3 J2 (50-pin inter-card ribbon). CONFIRMED (Sheet 1)

| Pin | Signal | Dir | Source/sink |
|---|---|---|---|
| 1,3,47,49 | GND | | |
| 5,45 | RESERVED | | |
| 7..21 odd | AD0..AD7 | OUT | Sheet 7 U57/U58/U59/U60 74ALS373 (multiplexed display/refresh address to the memory card) |
| 23 | FUNCTIONWTL | OUT | Sheet 3 U22 Y4 (write 0x34000 even) |
| 25 | CURSORWTL | OUT | Sheet 3 U22 Y7 (write 0x36001 odd) |
| 27,29 | SPARE | | |
| 31 | DISACCH | OUT | Sheet 7 U45 (NAND of DISPRDL, DISPWRL) |
| 33 | N1 | OUT | Sheet 6 U68 Q3 (0x32001 bit 2) |
| 35 | N0 | OUT | Sheet 6 U68 Q2 (0x32001 bit 1) |
| 37,39,41,43 | A, B, C, D | OUT | Sheet 4 U27 82S105 F4, F5, F6, F7 |
| 2 | LINCNTRCOL | IN | from the emulator card → Sheet 4 U27 I8 (+RP1 pull-up) |
| 4 | ERASH | OUT | Sheet 4 (U27 F3, LIKELY) |
| 6 | AECASH (emulator sheet calls it AERASH) | OUT | Sheet 4 (U27 F2, LIKELY) |
| 8 | EDISPH/CPU | OUT | Sheet 4 (U27 F1, LIKELY) |
| 10 | LPENSW | IN | refs (8,9) = Sheets 6, 7. **No consumer is drawn on those sheets** |
| 12 | LPENINPUT | IN | ref (9) = Sheet 7. **No consumer is drawn** |
| 14,16,26 | SPARE | | (Sheet 4 labels HENH "(SHTS 1,7)", and the emulator card has HENH on J2-26. Probably J2-26 = HENH. LIKELY) |
| 18,30,32,34 | ADEN0L, ADEN1L, ADEN2L, ADEN3L | IN | Sheet 7. Almost certainly the nets called **SEL0L..SEL3L** on Sheet 7 (OE/LE of U58/U57/U60/U59). LIKELY |
| 20 | HUMPL | OUT | Sheet 4 U34 O2 |
| 22 | LINCNTEN | OUT | Sheet 4 (U29 B9, LIKELY) |
| 24 | DISPL/CPU | IN | Sheet 4 U27 I9, U29 I7, + the U38/U39 area |
| 28 | CAS4TL | IN | Sheet 7. Almost certainly the net called **ADVCASIL** on Sheet 7. LIKELY |
| 36..50 even | PIXBUS0..7 | IN | Sheet 6 LUT RAM address (from the memory card) |

The emulator card (PDF p.197, text layer) shows the same pins: INITL, DOTCLK, EM0-2H, ERDL, EWRL, Φ3B, Φ1B,
CPUDAT0-7, CPUAD0-13, STARTADDWTL, FUNCTIONWTL, CURSORWTL, A-D, LINCNTRCOL, ERASH, AERASH,
EDISPH/CPU, HUMPL, LINCNTEN, DISPL/CPU, HENH, PIXBUS0-7.
**Both** the processor card and the emulator card use DOTCLK, Φ1B, DISPL/CPU as inputs. They therefore come from the **memory card**.

Nets on Sheets 2/7 that are labelled "(SHT 1)" but **do not appear on Sheet 1**:
* **BOARDEN** (Sheet 2): UNREADABLE origin. Treat it as a constant 1 (pull-up).
* **SEL0L..SEL3L, ADVCASIL** (Sheet 7): see the J2 rows above.

### 1.4 J3 (9-pin video out). CONFIRMED

| Pin | Signal | Source |
|---|---|---|
| 1 | REDOUT | Sheet 6 DAC |
| 2 | GRNOUT | Sheet 6 DAC |
| 3 | BLUOUT | Sheet 6 DAC |
| 4 | CSYNCOUT | Sheet 5 U69 75158 ← COMPSYNC (Sheet 4 U34 O7). Probably inverted by the driver |
| 5 | MODEOUT | Sheet 5 U69 75158 ← EM0H (emulator mode → monitor scan-mode select) |
| 6-9 | GND | |

The video output has composite sync only. The DAC GRN SYNC/SYNC ENABLE pins are grounded, so there is no sync-on-green.

---------------------------------------------------------------------------------------------------

## 2. Host interface (Sheet 2)

### 2.1 Host-side decoders. CONFIRMED

| Decoder | Chip | Inputs | Output | Range |
|---|---|---|---|---|
| I/O 3Dx | **U5 74ALS30** | I/O (U2-6), EMEN (W1 pin 2), A9, A8, A7, A6, A5L (U26), A4 | **O3DXL** | I/O 0x3D0-0x3DF. Only A4-A9 are decoded, plus A0-A3 in the FPLA. A10-A15 are **not** decoded, so 3Dx aliases every 0x400 (normal for ISA). Active only when W1 = 1-2 |
| B8000 | **U6 74ALS30** | MEM, MEM, EMEN, A19, A18L, A17, A16, A15 | **EMULATORL** | memory 0xB8000-0xBFFFF (32 KB window). Active only when W1 = 1-2 |
| Comm RAM | **U7 74ALS133** | MEM, MEM, BOARDEN, A19, A18, A17L, A16L, A15L, A14, A13, A12L, A11L, W2 | **COMMRAML** | memory 0xC6000-0xC63FF (W2 1-2: pin 15 = A10L) or 0xC6400-0xC67FF (W2 2-3: pin 15 = A10) |

Qualifiers:
* U70 74F32 (OR): IORvL = IOR+AEN, IOWvL = IOW+AEN.
* U1 74F08: READL = AND(IORvL, MEMRL) and WRITEL = AND(IOWvL, MEMWL). Each is active low.
* U2 74F00: MEM = MEMR or MEMW; I/O = IORv or IOWv.
* U41 inverts READL to give READ.

Jumpers (CONFIRMED, from the notes on Sheet 2):
* **W1**: 1-2 = emulator enabled (EMEN = BOARDEN), 2-3 = emulator disabled (EMEN = GND). The EMEN net is also
  sent to Sheet 6 as **EMULATOREN**. It is readable by firmware as **bit 7 of 0x38001** (FW: `F845: test al,0x80`).
* **W2**: comm RAM at C6000 (1-2) or C6400 (2-3). The firmware cannot see W2.

### 2.2 U8 N82S153 host FPLA (contents unknown)

| Pin | Name | Connection |
|---|---|---|
| 1-4 | I0-I3 | host A0, A1, A2, A3 |
| 5 | I4 | HOLDAH (8088 HOLDA) |
| 6 | I5 | COMMRAML |
| 7 | I6 | EMULATORL |
| 8 | I7 | O3DXL |
| 17 | B7 (input) | EREADYL (Sheet 4: emulator RAM access done) |
| 9 | B0 | **EMURAMENL** → Sheet 3 (selects the emulator RAM via U25-11 → ERDL/EWRL) |
| 11 | B1 | **I/O CH RDY** → ISA A10 |
| 12 | B2 | **HOLDH** → Sheet 3 U14 2D (HOLD request) |
| 13 | B3 | **COMMRAMENL** → Sheet 3 (LOCRAMSELL) **and** U1 pin 13 (CPUAD10 = A10 AND COMMRAMENL) |
| 14 | B4 | status-read enable → U45 pin 2 (with READ) → U28 1G (3DA status buffer) |
| 15,16 | B5,B6 | not connected externally (may hold internal state) |
| 18 | B8 | **ODDL** → U9 OC (index-latch output enable) and, via U26, U12 G1 |
| 19 | B9 | **EVENL** → U9 CLK (index latch) |

Notably, **READL/WRITEL and HOLDQ are not inputs**, so the FPLA cannot tell host reads from writes (CONFIRMED).

### 2.3 Address/data path during a host access. CONFIRMED (except the FPLA terms)

The host drivers are enabled by **U45-6 = NAND(HOLDQ, HOLDAH)**, i.e. only while HOLD **and** HOLDA are both high:
* **U4 74ALS245**: host D0-7 ↔ CPUDAT0-7. G = U45-6. DIR = READL (DIR=1 host→CPUDAT for writes, DIR=0 CPUDAT→host for reads).
* **U10 74LS367** (section 1, G1 = U45-6): A14→CPUAD14, A15→CPUAD15, **READL→CPURDL**, **WRITEL→CPUWRL** (Y4/Y3).
* **U11 74LS367** (G1=G2 = U45-6): A8, A9, A11, A12, A13 → CPUAD8, 9, 11, 12, 13.
  CPUAD10 = **U1-11 = A10 AND COMMRAMENL**. Comm-RAM accesses therefore always land in the low 1 KB, whatever W2 is set to.
* **U12 74LS541** (G1 = NOT ODDL via U26, G2 = U45-6): host A0-A7 → CPUAD0-7, except during "odd" 3Dx cycles.
* **U9 74ALS574 (CRTC index latch)**: D1-D5 ← CPUDAT0-4. D6-D8 ← RPUL1 (=1). CLK = EVENL. OC = ODDL.
  Q1-Q8 → CPUAD0-7. During ODDL cycles CPUAD7..0 = **1,1,1,idx4..idx0 = 0xE0 + index**.
* **CPUAD16-19 are NOT driven by the host path.** U16 74LS75 has no output enable, so it keeps the 8088's last latched
  A16-A19. That does not matter, because every 8088-side decoder is disabled by HOLDAL (§4).

Data placement (U12/U11 give CPUAD8-9 = 1,1 for any 3Dx port; A10 forced to 0):

| Host access | PGC address (8088 view) | Evidence |
|---|---|---|
| MEM C6000-C63FF (or C6400-C67FF) | comm RAM **0x28000-0x283FF** (6116 low half) | CONFIRMED |
| MEM B8000-BFFFF | emulator RAM through ERDL/EWRL, offset = host A0-A13. The emulator card has 16 KB, so B8000-BBFFF and BC000-BFFFF alias | CONFIRMED (path). 8088 sees the same RAM at 0x18000 |
| IOW 3D0/2/4/6 ("EVEN") | U9 latches data[4:0] = CRTC index. The write also lands at comm 0x3D0/2/4/6 (address = host A) | path CONFIRMED; FPLA LIKELY |
| IOR/IOW 3D1/3/5/7 ("ODD") | comm RAM **0x283E0 + index** (CRTC register file) | FW: firmware keeps CRTC R4-R7 at 0x3E4-0x3E7, R10/11 at 0x3EA/B, R12/13 at 0x3EC/D, R14/15 at 0x3EE/F, light-pen R16/17 at 0x3F0/1 (CONFIRMED by FW) |
| IOR/IOW 3D8, 3D9 (…3DF) | comm RAM 0x283D8, 0x283D9, … | FW: mode at 0x3D8, color at 0x3D9 (`46C0: mov byte [0x3d8],0x21`) |
| IOR 3DA (status) | **not RAM**. U28 drives host D0-D3 directly | see 2.4 |

Assumption: the FPLA asserts COMMRAMENL (not EMURAMENL) for 3Dx. This is INFERRED from the firmware reading these values from comm RAM.

Reading 3D4 re-clocks U9 with comm RAM[0x3D4]. That byte is the last index written, so the latch stays consistent. (This is a consequence of the FPLA having no R/W input.)

### 2.4 3DA status port: U28 74ALS241 (1G = U45-3 = NAND(READ, U8-B4)). CONFIRMED

| Host bit | Source |
|---|---|
| D0 | **HORZDIH** (Sheet 7: U1 74F08 = H4 AND H3 of the refresh H counter) |
| D1 | 1A2, not connected → floats (reads 1 on ALS) |
| D2 | 1A3, not connected → floats |
| D3 | **VENL** (Sheet 4 U34 O0). High outside the vertical display period = "vertical retrace", as in CGA |
| D4-D7 | not driven (ISA open bus, normally 1) |

The status read does **not** require HOLD. U4 must stay disabled during it (U4 is enabled only by HOLD·HOLDA), so the FPLA cannot be requesting HOLD for 3DA (INFERRED).

### 2.5 HOLD handshake (Sheets 2, 3). Paths CONFIRMED, FPLA terms INFERRED

1. A host strobe hits COMMRAML, EMULATORL or O3DXL. U8 pulls **I/O CH RDY low** and raises **HOLDH**.
2. **U14 (2nd FF) 74ALS74**: D = HOLDH, CLK = CPUCLK (8 MHz), PRE = RPUL3, CLR = **LOCKOUTL** → Q = **HOLDQ** → 8088 HOLD (pin 31).
3. The 8088 answers with HOLDA (pin 30) and floats its bus. U17/U18 (OE = HOLDA) go tri-state. U20/U21/U22/U24 are disabled by HOLDAL (U26-8).
4. U45-6 = NAND(HOLDQ, HOLDAH) enables U4/U10/U11/U12 → the host address, data and RD/WR now drive the CPU bus. U8 asserts COMMRAMENL (→ LOCRAMSELL → 6116 CS) or EMURAMENL (→ U46 EB → ERDL/EWRL).
   For the emulator RAM it waits for EREADYL (U8 B7).
5. U8 releases IOCHRDY. The host finishes its cycle, and U8 drops HOLDH → HOLDQ falls.
6. **Lockout, U71 74ALS74**:
   * FF1: D = HOLDA, CLK = CPUCLK, CLR = RESET, PRE = RPUL5 → Q1 = HOLDA delayed by one clock.
   * FF2: CLK = U14 Q̄ (rising edge when HOLD drops), D = Q1, CLR = Q1, PRE = RPUL5 → Q̄2 = **LOCKOUTL** → U14 2CLR.

   After HOLD drops, HOLD is held cleared until the synchronized HOLDA has gone low, so the 8088 cannot be re-HOLDed before it has taken the bus back.

---------------------------------------------------------------------------------------------------

## 3. 8088 core (Sheet 3)

| Item | Finding | Conf. |
|---|---|---|
| CPU | **U15 P8088-2**, MN/MX = +5V (minimum mode) | CONFIRMED |
| Clock | **U13 8284A** with **U40 24 MHz crystal** on X1/X2 (R2, R3 510 Ω to GND). F/C, EFI, CSYNC grounded → CLK = 24/3 = **8.0 MHz** (33 % duty) → 8088 CLK and **CPUCLK** (U14, U71). PCLK and OSC not used | CONFIRMED |
| RESET | ISA +RESET DRV → U26 (5→6) → 8284 RES (pin 11) → 8284 RESET → 8088 RESET. The same active-low net clears U71 FF1. **There is no other reset source** (no software reset, no watchdog) | CONFIRMED |
| READY | 8284: AEN1 = GND, ASYNC = GND (2-stage sync). **RDY1 = AEN2 = WAITSELL** = U25-8 = AND(DISRAMSELL, EMUSELL). EMUSELL = U25-11 = AND(EMURAMENL, U20-Y3). **RDY2 = U2-11 = NAND(DISPRDYL, EREADYL) = DISPRDY OR EREADY**. So: if neither display RAM (0x80000+), emulator RAM (0x18000-0x1FFFF) nor a host emulator-RAM access is selected → zero wait. Otherwise wait until DISPRDY (memory card) or EREADY (Sheet 4 sequencer) | CONFIRMED |
| INTR | **U14 (1st FF) 74ALS74**: D = PRE = RPUL2 (1), **CLK = VENL** (rising edge = end of the vertical display period, i.e. start of vertical blanking), **CLR = INTA̅** (8088 pin 24, async). Q → INTR (pin 18). The single maskable vertical interrupt is cleared by the first INTA pulse. The FF is not reset at power-up | CONFIRMED |
| Vector byte | During INTA, **U10 section 2 (74LS367, G2 = INTA̅)** drives **CPUDAT7 = GND (0)** and **CPUDAT6 = HOLDAL (= 1 while the CPU owns the bus)**. CPUDAT0-5 are **not driven** (float, ~1 on ALS). The vector is therefore **0x40-0x7F** (probably 0x7F) | CONFIRMED |
| FW check | The ROM IVT (ROM is at 0x00000) gives vectors 0x40-0x7F **all → 0025:C96B** (linear 0xCBBB: `cmp [ss:0x306],0 / jmp far [ss:0x402]`). Vector 3 (MAME's choice) → 0025:CBAA = 0xCDFA, the **warm-restart entry**. This explains MAME's "irq 3 causes soft reset" | CONFIRMED |
| NMI | pin 17 = GND | CONFIRMED |
| TEST | pin 23 = **HSYNCL** (Sheet 4 U34 O5). FW: the routine at 0x48B9 is `WAIT` (opcode 9B). Before each state-memory write it waits until HSYNCL is low (inside horizontal sync) | CONFIRMED |
| HOLD/HOLDA | see 2.5 | CONFIRMED |
| IO/M̅ | **not connected**. I/O instructions would be decoded as memory 0x0xxxx (ROM). The firmware does no I/O | CONFIRMED (not drawn) |
| Latches | **U16 74LS75**: A16-A19 → CPUAD16-19, EN = ALE, **no OE**. **U17 74ALS573**: A8-A15, C = ALE, OE = HOLDA. **U18 74ALS573**: AD0-7, C = ALE, OC = HOLDA. **U19 74ALS245**: AD0-7 ↔ CPUDAT0-7, DIR = DT/R̅, G = DEN̅ (DEN also pulled up via RP1 pin 8, "DENL") | CONFIRMED |
| RD/WR | 8088 RD̅ → **CPURDL**, WR̅ → **CPUWRL** (RP1 pins 14/15 pull-ups). During HOLD they are driven by U10 from the host | CONFIRMED |

---------------------------------------------------------------------------------------------------

## 4. 8088-side address decoding (Sheets 3, 5, 6). Complete table

The primary decoder is **U20 74ALS138**: A = CPUAD15, B = CPUAD16, C = CPUAD17, G2A = CPUAD18, G2B = CPUAD19, **G1 = HOLDAL**.
It decodes 0x00000-0x3FFFF in 32 KB blocks.
Sub-decoders:
* **U21 74ALS138** (reads): A = CPUAD0, B = CPUAD13, C = CPUAD14, G1 = HOLDAL, G2A = CPURDL, G2B = U20-Y7 "38XXX".
* **U22 74ALS138** (writes): A = CPUAD0, B = CPUAD13, C = CPUAD14, G1 = HOLDAL, G2A = CPUWRL, G2B = U20-Y6 "30XXX".

All CONFIRMED unless marked otherwise. "Bits decoded" lists the address bits that matter. Every other bit is a don't-care, which causes aliasing.

| 8088 range | Bits decoded | R/W | Strobe (level) | Chip path | Destination |
|---|---|---|---|---|---|
| 0x00000-0x07FFF | A19-A15 = 00000 | R | ROM1SELL (L) = U20 Y0 | — | **U44 27256** (6137323 / "u44"), OE = CPURDL, A0-14 = CPUAD0-14 |
| 0x08000-0x0FFFF | 00001 | R | ROM2SELL (L) = U25-3 = Y1 OR ROMALIAS | U25 74F08 | **U43 27256** (6137322 / "u43") |
| **ROM alias**: any addr with **A19=1 & A9=1 & A8=1** (e.g. FFFF0, FFF00-FFFFF, F8300…) | A19, A9, A8 | R | ROMALIASL = U24-8 (74F20: CPUAD8, CPUAD9, CPUAD19, HOLDAL) → ROM2SELL | U24, U25 | U43 at offset A0-A14 (FFFF0 → U43 0x7FF0 = firmware 0x0FFF0). **Permanently active; not switched by INIT.** It never collides with pixels, because a 1024-byte line has x ≤ 0x27F |
| 0x10000-0x17FFF | 00010 (& ALE=0) | W | STATEPARAMWTL (L) = U70-6 = OR(U70-3, CPUWRL). STATEPARAMENH (H) = U41(NOT U70-3), U70-3 = OR(ALE, Y2) | U70, U41 | Sheet 4 state-length RAM U35 (D0-3) / U36 (D4-7) 74LS189. **Address = CPUAD1-4** (16 locations at 0x10000 + 2·n). A0 and A5-A14 are ignored (repeats every 32 bytes). **Write-only** (no read-back path; reads are open bus) |
| 0x18000-0x1FFFF | 00011 | R/W | EMUSELL (L) = U25-11 = AND(Y3, EMURAMENL) → U46 (74HCT139) section B: **ERDL** (read) / **EWRL** (write) | U46 B: A0B = CPUWRL, A1B = CPURDL | **Emulator card RAM**, CPUAD0-13 → 16 KB, aliased twice. **Wait states via EREADY** |
| 0x20000-0x27FFF | 00100 | — | U20 Y4: not connected | | open bus |
| 0x28000-0x2FFFF | 00101 | R/W | **LOCRAMSELL** (L) = U25-6 = AND(Y5, COMMRAMENL) | | **U42 HM6116P-3** 2 KB, A0-A10 (aliased 16×). Host sees 0x28000-0x283FF. **0x28400-0x287FF is private** (firmware stack SS=0x2800, SP=0x800). CS = LOCRAMSELL, WE = CPUWRL, OE = CPURDL |
| 0x30000 (even) | 00110, A14=0, A13=0, A0=0 | W | **LUTWROL** U22 Y0 | | Sheet 6 U65 (R ← D7-4) + U63 (G ← D3-0) WE. LUT index = **CPUAD1-8** |
| 0x30001 (odd) | …A0=1 | W | **LUTWRIL** U22 Y1 | | Sheet 6 U64 (B ← D3-0) WE (LIKELY) |
| 0x32000 (even) | A14=0, A13=1, A0=0 | W | **MODEWTL** U22 Y2 | | J1-7 → memory card. 0x3200A and 0x32020-0x3203F (MAME "accel") are aliases. The memory card gets CPUAD0-13 + CPUDAT, so the address bits act as data |
| 0x32001 (odd) | A13=1, A0=1 | W | **NIBBLEWTL** U22 Y3 | | Sheet 6 **U68 74ALS574 control register** (§6.3). MAME treats it as a no-op, which is wrong |
| 0x34000 (even) | A14=1, A13=0, A0=0 | W | **FUNCTIONWTL** U22 Y4 | | J2-23 → emulator card |
| 0x34001 (odd) | | W | **STARTADDWTL** U22 Y5 | | J1-34 → emulator card |
| 0x36000 (even) | A14=1, A13=1, A0=0 | W | U22 Y6: not connected | | nothing |
| 0x36001 (odd) | | W | **CURSORWTL** U22 Y7 | | J2-25 → emulator card |
| 0x38000 (even) | 00111, A14=0, A13=0, A0=0 | R | **LUTRDOL** U21 Y0 | | U66 74ALS541: D7-4 = R, D3-0 = G of LUT[CPUAD1-8] |
| 0x38001 (odd) | …A0=1 | R | **LUTRDIL** U21 Y1 | | U67 74ALS541: D3-0 = B, **D4 = EM0H**, D5 = float, D6 = float, **D7 = EMULATOREN (W1)**. FW: `F845` tests 0x80 and 0x10 |
| 0x3A000/0x3A001 | A14=0, A13=1 | R | U21 Y2/Y3: **not connected** | | open bus. The firmware reads a word here as a **light-pen latch** (`71AC`) but nothing is drawn |
| 0x3C000 (even) | A14=1, A13=0, A0=0 | R | U21 Y4: not connected | | open bus. FW reads it at 7002/706D (light-pen arm?) |
| **0x3C001 (odd)** | A14=1, A13=0, A0=1 | R | **INITL** U21 Y5. **INITH** = U50 inverted | | J1-1 INITL, J1-3 INITH, **Sheet 4 U27 82S105 PR/OE pin 19**. The read data is open bus |
| 0x3E000/0x3E001 | A14=1, A13=1 | R | U21 Y6/Y7: not connected | | open bus (FW reads 0x3E000 at CD8C after the light-pen calculation) |
| Writes in 0x38000-0x3FFFF, reads in 0x30000-0x37FFF | | | nothing | | |
| 0x40000-0x7FFFF | A19=0, A18=1 | — | nothing | | open bus |
| **0x80000-0xFFFFF** (except the ROM alias) | A19=1 & HOLDAL & ROMALIASL | R/W | **DISRAMSELL** (L) = U24-6 (74F20: HOLDAL, CPUAD19, ROMALIASL, ROMALIASL) → U46 section A: **DISPRDL / DISPWRL** | U46 A: A0A = CPURDL, A1A = CPUWRL | **Memory card** (J1-10/12). **Wait states via DISPRDY**. Address: x = A0-A9 (0-639 used), y = A10-A18 (0-479). See §7 for the translation |

**Read-back paths**:
* LUT: 0x38000 (R/G), 0x38001 (B + status bits).
* Comm RAM.
* Emulator RAM (0x18000).
* Display RAM (memory card).
* ROM.

There is **no** read-back of the state memory or of any write-only control register (U68, MODE, FUNCTION, …).

### 4.1 "INIT" explained. CONFIRMED (hardware) + FW

There is **no INIT flip-flop and no ROM-unmap logic on the processor card.** INIT is only a decoded **read strobe** at 0x3C001.
* It drives **INITH → U27 82S105 PR/OE**, which presets the video-timing sequencer (start/restart video timing).
* It is also sent as INITL/INITH on J1-1/J1-3 to the emulator card (INITL) and, presumably, the memory card.

The firmware boot code (`F644-F68F`) does the following:
1. Writes the state-length RAM (0x10004…0x1001E).
2. **Then reads 0x3C001**.
3. Then sets NIBBLE = 6 (0x32001), and writes MODE (0x32000, 0x3200A, 0x32020).
4. Tests display RAM at F8000 and emulator RAM at 18000.

The routine at `4725` also rewrites the state RAM (each write synchronized with `WAIT` on HSYNC, display blanked through 0x32001 bit 0). The caller then reads 0x3C001.

The F8000-FFFFF "ROM before INIT" behaviour is really the permanent **A19·A9·A8 ROM2 alias**. Addresses in F8000-FFFFF with A9·A8 ≠ 11 always reach display RAM, before INIT as well as after.

**MAME is wrong** to map emulator RAM at F8000 and the LUT at F8400 on INIT, and to return vector 3.

---------------------------------------------------------------------------------------------------

## 5. Video timing generator (Sheet 4)

### 5.1 Parts

| Ref | Part | Role |
|---|---|---|
| U27 | **82S105** FPLS (16 in, 8 out, 6 internal SR flip-flops) | Master sequencer, CLK = **Φ1B** |
| U30 | 74ALS161 | **Vertical state counter** VS0-2 (QA-QC). CLK = Φ1B, CLR = RPUL4 (never), **load value DCBA = 1001 → VS = 1** |
| U31 | 74ALS161 | **Horizontal state counter** HS0-2. CLK = Φ1B, CLR = RPUL4, **load value DCBA = 1010 → HS = 2** |
| U33 | 74F257 | State-RAM address mux: I0 = {HS0, HS1, HS2}, I1 = {VS0, VS1, VS2}, 4th bit I0D = I1D = **S = D (U27 F7)**. Z → PAD0-3. **OE = STATEPARAMENH** (off during CPU access) |
| U28 | 74ALS241 (section 2) | CPUAD1-4 → PAD0-3 when **2G (active-high) = STATEPARAMENH** |
| U35, U36 | **74LS189** 16×4 RAM (inverting outputs) | State-length memory, 16×8. DI = CPUDAT0-3 / 4-7. W = STATEPARAMWTL. S = GND. Address = PAD0-3 |
| U38, U39 | **74LS592** 8-bit counter with input register | Duration counters. A-H = the **complemented** RAM data (U35 DO1-4 → A-D, U36 DO1-4 → E-H, shared by both). **CCK = Φ1B** (LIKELY). CCLR = RPUL6 (never). RCK/CLOAD/CCKEN are separate per counter (from U29/U27, exact pins not traced). RCO → U27 I6/I7 (LIKELY). Loading ~N and counting to 255 → a state lasts N (+1) clocks |
| U29 | **82S153** FPLA | Counter control. I1-I4 = D, C, B, A (U27 F7-F4), I7 = DISPL/CPU, I0/I5/I6 from the bus. **B0-B3 → U30/U31 LOAD/ENP-ENT** (LIKELY). B4-B8 → U38/U39 RCK/CLOAD/CCKEN (LIKELY). **B9 → LINCNTEN** (J2-22) (LIKELY) |
| U32 | **82S153** FPLA | Sync/blank decoder. **I0 = EM0H, I1 = CPU BLANKL** (0x32001 bit 0), **I2 = HS2, I3 = HS1, I4 = HS0, I5 = VS2, I6 = VS1, I7 = VS0**, B9 = U34 O6 (registered feedback, probably VSYNC). B0-B7 → U34 |
| U34 | **74F374**, CP = **Φ4B** (top line "(SHT 3) Φ4B". Origin not found; probably a memory-card phase clock), OE = GND | O0 **VENL** (→ INTR clock, 3DA D3, Sheet 7). O1 **BLANKH** (DAC blank). O2 **HUMPL** (J2-20). O3 **HFGL** (= J1-8 EVERESTL?). O4 **HENH** (Sheet 7 H-counter load, J2-26?). O5 **HSYNCL** (8088 TEST, Sheet 7 line counter, RP1). O6 → U32 B9 feedback. O7 **COMPSYNC** (→ J3-4) |

U27 82S105 pin map (LIKELY where noted):

| Pin | Name | Connection |
|---|---|---|
| 1 | CLK | Φ1B |
| 9 | I0 | VS2 (LIKELY) |
| 8 | I1 | VS1 (LIKELY) |
| 7 | I2 | VS0 (LIKELY) |
| 6 | I3 | HS0 (LIKELY) |
| 5 | I4 | HS1 (LIKELY) |
| 4 | I5 | HS2 (LIKELY) |
| 3, 2 | I6, I7 | from the bus (probably U38/U39 RCO) |
| 27 | I8 | LINCNTRCOL |
| 26 | I9 | DISPL/CPU |
| 25 | I10 | EM2H |
| 24 | I11 | F0 (feedback) |
| 23 | I12 | EM0H |
| 22 | I13 | U2-8 = ERD OR EWR (emulator-RAM access request) |
| 21 | I14 | F1 (feedback) |
| 20 | I15 | ΦD |
| 19 | PR/OE | **INITH** |
| 18 | F0 | **EREADYL** (LIKELY) |
| 17 | F1 | **EDISPH/CPU** (LIKELY) |
| 16 | F2 | **AECASH** (LIKELY) |
| 15 | F3 | **ERASH** (LIKELY) |
| 13-10 | F4-F7 | **A, B, C, D** (J2-37..43). F7 = D is also the H/V select of the state-RAM address (CONFIRMED) |

The 82S105 therefore also produces the **emulator-card DRAM timing** (RAS/CAS/display-vs-CPU select) and **EREADYL** (wait/ready for 8088 and host emulator-RAM accesses).

### 5.2 State-memory semantics (hardware + FW, LIKELY)

* RAM address = {D, state[2:0]}. **0x10000 + 2·s = horizontal state s (s = 0..7)** and **0x10010 + 2·s = vertical state s**.
* The H counter is reloaded to **2** and the V counter to **1**. In practice the H states cycle **2..7** and the V states cycle **1..7**.
  * **FW proof**: the firmware writes exactly H2-H7 (offsets 4, 6, 8, A, C, E) and V1-V7 (offsets 0x12-0x1E), and never H0, H1 or V0.
* Default (normal 640×480) values from boot code `F644` and from `4725`:

| Addr | State | Value | Addr | State | Value |
|---|---|---|---|---|---|
| 0x10004 | H2 | 0x0E (14) | 0x10012 | V1 | 0xA0 (160) |
| 0x10006 | H3 | 0x01 | 0x10014 | V2 | 0x02 |
| 0x10008 | H4 | 0x9D (157) | 0x10016 | V3 | 0x02 |
| 0x1000A | H5 | 0x01 | 0x10018 | V4 | 0x0C (12) |
| 0x1000C | H6 | 0x02 | 0x1001A | V5 | 0x0C (12) |
| 0x1000E | H7 | 0x17 (23) | 0x1001C / 0x1001E | V6 / V7 | 0xA0 / 0xA0 |

* An alternate H table (`485C`: H2=0x0C, H3=3, H4=0x9B, H5=3, H6=2, H7=0x17) has the same total, 198.
* **Interpretation (INFERRED)**:
  * The H units are Φ1B clocks, plausibly 4-pixel groups: about 198-204 groups per line ≈ 800 pixels; display ≈ 160 groups = 640 px.
  * The V units are lines. V6 + V7 + V1 = 3×160 = **480 display lines**. V2-V5 = 28 blanking lines. Total ≈ 508 lines → 60 Hz at ≈ 30.5 kHz.
  * Whether a state lasts N or N+1 clocks (the RAM output is inverted and loaded into an up-counter that terminates at RCO) cannot be decided from the drawing. The V totals suggest **N**.
* Sync, blank, VENL and HSYNCL are **combinational decodes of the current H/V state** (U32), registered by Φ4B in U34. Which states mean sync, porch or display lives in the U32 FPLA (UNKNOWN). V display is probably V6, V7, V1, and H display H4 (+H5).
* **Vertical interrupt** = rising edge of VENL. **TEST** = HSYNCL. **3DA** = VENL (D3), HORZDIH (D0).

---------------------------------------------------------------------------------------------------

## 6. LUT / DAC / control register (Sheet 6)

### 6.1 LUT RAMs. CONFIRMED unless noted

Three **AM9122-25** 256×4 SRAMs (separate I/O):

| Ref | Colour | DI | O | WE |
|---|---|---|---|---|
| U65 | Red | CPUDAT4-7 | R0-R3 | LUTWROL |
| U63 | Green | CPUDAT0-3 | G0-G3 | LUTWROL |
| U64 | Blue | CPUDAT0-3 | B0-B3 | LUTWRIL (LIKELY) |

* Address A0-A7 = **PIXBUS0-7**.
* CS1 = OE = GND. CS2 = RPUL5. The outputs are always on.
* **PIXBUS** is normally the pixel value from the memory card (J2). **U61 74ALS541** drives **PIXBUS0-7 ← CPUAD1-8** when **G1 = CPU BLANKL** (U68 Q1) is low (G2 = GND).
* So the **CPU can only address the LUT while CPU BLANK is asserted** (0x32001 bit 0 = 0). The firmware does this: it clears bit 0 of its shadow [0x4AB] before writing.
* LUT entry *i*: write 0x30000 + 2i = (R<<4 | G), 0x30001 + 2i = B (low nibble). Read the same addresses + 0x8000 (0x38000 + 2i / 0x38001 + 2i).
* A9-A12 are ignored → the 512-byte LUT window repeats through 0x31FFF / 0x39FFF. This matches MAME's `lut_w` packing.

### 6.2 DAC. CONFIRMED

* Printed "**U65 TD444**". The refdes duplicates the red RAM's U65 (drafting error). The part is a triple 4-bit video DAC.
* R3-0, G3-0, B3-0 from the LUT RAMs. STROBE = **DOTCLK̅** (U50 74F04 13→12).
* RED/GRN/BLUE BLANK tied to **BLANKH** (U34 O1). GRN SYNC and SYNC ENABLE = GND.
* Outputs → J3-1/2/3. Power through R1 0.2 Ω, C104/C105.

### 6.3 U68 74ALS574 control register, write 0x32001 (NIBBLEWTL). CONFIRMED (bit→Q mapping)

| Bit | Q | Net | Destination |
|---|---|---|---|
| D0 | Q1 | **CPU BLANKL** (0 = blank display, CPU owns PIXBUS/LUT) | U32 I1 (blanking), U61 G1 |
| D1 | Q2 | **N0** | J2-35 |
| D2 | Q3 | **N1** | J2-33 |
| D3 | Q4 | not connected | |
| D4 | Q5 | **DCBS0** | Sheet 7 U60 D0 (CPU-access bank bit) |
| D5 | Q6 | **DCBS1** | Sheet 7 U60 D7 |
| D6 | Q7 | **DDBS0** | Sheet 7 U58 D0 (display-refresh bank bit) |
| D7 | Q8 | **DDBS1** | Sheet 7 U58 D7 |

* OC = GND. CLK = NIBBLEWTL. **No reset**, so the contents are random at power-up.
* FW writes 0x06 at boot (blanked, N0 = N1 = 1, banks 0). It keeps a shadow at comm 0x284AB.

### 6.4 0x38001 status bits. CONFIRMED + FW

* D4 = EM0H.
* D7 = EMULATOREN.
* D5 and D6 are not connected. The firmware treats them as light-pen switch and trigger (`7081: test 0x20 / test 0x40`); it waits on bit 6 only inside light-pen commands.
* For emulation, return **1** (floating ALS input).

---------------------------------------------------------------------------------------------------

## 7. Display-address path (Sheet 7)

| Ref | Part | Function |
|---|---|---|
| U51 | 74ALS161 | Refresh H counter. QB, QC, QD = H0, H1, H2 (QA unused). Data = 0. CLK = Φ1B. LD̅ = **HENH**. CLR = RPUL3. ENP/ENT ← ADVCAS (U50 ← ADVCASIL) (LIKELY) |
| U49 | 74ALS161 | Refresh H counter, upper part: QA, QB = H3, H4. Data = 0. CLK = Φ1B. LD̅ = HENH. ENP = ADVCAS. ENT = U51 RCO |
| U1 | 74F08 gate 9,10→8 | **HORZDIH = H4·H3** → 3DA bit 0. CONFIRMED gate; meaning INFERRED (late quarter of the refresh H count) |
| U52 | 74HC393 | Line counter. 1A clock = HSYNCL. 1CLR = 2CLR = **VENL** (cleared during vertical blank). Outputs VCL0-2, VCH0-4 |
| U53 | 74ALS74 | VCH5 (toggle on VCH4 falling edge). CLR = NOT VENL. PR = RPUL3 |
| U57 | 74ALS373 | D0-D4 = H0-H4, D5-D7 = VCL0-2. OE = LE = SEL1L (LIKELY) → AD0-7 |
| U58 | 74ALS373 | D0 = DDBS0, D1-D6 = VCH0-5, D7 = DDBS1. OE = LE = SEL0L (LIKELY) → AD0-7 |
| U56 | **TBP28L22N** 256×8 PROM (contents not shown) | A0-A7 = **CPUAD2-9** (x/4 within the 1024-byte line). G1 = G2 = GND. Q0-Q2 → **DRAM2, DRAM3, DRAM4** (J1-17/15/13). Q3-Q7 → U59 D0-D4. INFERRED function: x/4 (0-159) → 20-pixel group (x div 20 → 5 bits, Q7-Q3) and 4-pixel bank within the group ((x mod 20)/4 → Q2-Q0). This is the "VRAM address translator ROM" in MAME's to-do list |
| U59 | 74ALS373 | D0-D4 = U56 Q3-Q7, D5-D7 = CPUAD10-12. OE = SEL3L (LIKELY). LE ≈ DISACCH (LIKELY) |
| U60 | 74ALS373 | D0 = DCBS0, D1-D6 = CPUAD13-18, D7 = DCBS1. OE = SEL2L. LE = DISACCH |
| U45 | 74F00 gate 9,10→8 | **DISACCH** = DISPRD OR DISPWR → J2-31, U60 LE |

So the memory card receives:
* the CPU pixel address as {column group, row} over the AD bus, time-multiplexed by ADEN/SEL0-3, and
* the bank within the group on DRAM2-4, and
* CPUAD0-1 (pixel within a 4-pixel group) directly on J1.

The display refresh address uses H0-H4 / VCL / VCH.

DCBS and DDBS are the 2-bit CPU and display bank selects from 0x32001. Their meaning (page select?) is INFERRED.

---------------------------------------------------------------------------------------------------

## 8. Programmable parts whose contents are not shown

| Ref | Part | Sheet | Inputs | Outputs | Inferred function |
|---|---|---|---|---|---|
| U8 | N82S153 FPLA | 2 | A0-A3, HOLDAH, COMMRAML, EMULATORL, O3DXL, EREADYL (B7) | EMURAMENL, IOCHRDY, HOLDH, COMMRAMENL, STATUS-EN (3DA), ODDL, EVENL (B5/B6 unused or internal) | Host-access arbiter. 3Dx sub-decode (even = index latch, odd = CRTC data at 0x3E0+idx, 3D8-3DF direct, 3DA status) |
| U27 | 82S105 FPLS | 4 | see the §5.1 pin table | EREADYL, EDISPH/CPU, AECASH, ERASH, A, B, C, D | Master video and emulator-DRAM sequencer. PR/OE = INITH |
| U29 | 82S153 FPLA | 4 | A, B, C, D, DISPL/CPU, 3 bus inputs | U30/U31 LOAD/EN, U38/U39 RCK/CLOAD/CCKEN, LINCNTEN | H/V state-counter control |
| U32 | 82S153 FPLA | 4 | HS0-2, VS0-2, EM0H, CPU BLANKL, O6 feedback | VENL, BLANKH, HUMPL, HFGL(EVERESTL?), HENH, HSYNCL, (VSYNC?), COMPSYNC (via the U34 register) | Sync/blank decode of the H/V state |
| U56 | TBP28L22N PROM 256×8 | 7 | CPUAD2-9 | DRAM2-4, group[4:0] | x → (20-pixel group, 4-pixel bank) |
| U43/U44 | 27256 | 5 | | | firmware (we have the images) |

---------------------------------------------------------------------------------------------------

## 9. Other items for "real-hardware" fidelity

* **Pull-ups, RP1 4116R-002-472 (4.7 k bussed)**:
  * pins 2-6 → RPUL1-5, pin 13 → RPUL6 (constant-1 nets).
  * Also pulled up: EM2H, DENL, EM0H (pin 9), LINCNTRCOL, VENL, HSYNCL, CPURDL (14), CPUWRL (15).
* **Open bus**: unconnected reads (0x20000-0x27FFF, 0x3A000, 0x3C000, 0x3E000, 0x40000-0x7FFFF, state RAM, write-only registers) return whatever floats on CPUDAT. The data bus has no pull-ups, so assume 0xFF.
* **Wait states**: only display RAM (DISPRDY) and emulator RAM / 0x18000 (EREADY).
* **Host**: no IRQ. IOCHRDY stretches for every comm-RAM, B8000 and 3Dx access (except 3DA).
* **Interrupt**: one source, VENL↑. Vector 0x40-0x7F (bit 7 = 0, bit 6 = 1, bits 5-0 float).
* **INIT read (0x3C001)** after programming the state RAM. Required for the sequencer to start; presets U27.
* **0x38001 bit 7** must reflect the W1 jumper (emulator enabled). **Bit 4** = EM0H from the emulator card.
* **U68 / CPU BLANK**: the LUT is only CPU-addressable while bit 0 of 0x32001 = 0.
* **U71 FF1** is the only flip-flop reset by RESET DRV. U14 (INTR, HOLD) and U68 are not reset.

---------------------------------------------------------------------------------------------------

## 10. Open questions / not resolvable from these sheets

1. Contents of U8, U27, U29, U32 (FPLA/FPLS) and the U56 PROM. Dumps would settle the exact 3Dx semantics, the meaning of the H/V states, N vs N+1, and EREADY timing.
2. Origin of BOARDEN (Sheet 2) and of the Sheet 7 nets SEL0L-3L and ADVCASIL. None of them is on Sheet 1. Probable mapping: ADEN0L-3L / CAS4TL on J2 from the memory card. BOARDEN probably a pull-up.
3. Light pen: J2 LPENSW/LPENINPUT are referenced to Sheets 6/7 but no consumer is drawn. The firmware reads 0x3A000 (word latch), 0x3C000 and 0x3E000 and polls 0x38001 bits 5/6, but U21 Y2-Y4/Y6/Y7 are not connected. Possibly a depopulated option or an omission in the drawing.
4. Φ4B (U34 clock), ΦC, ΦD, Φ1B, DOTCLK frequencies and phases come from the memory card. Expected Φ1B ≈ dot clock / 4 ≈ 6.2 MHz (INFERRED from 198-204 units × 30.5 kHz).
5. EVERESTL = HFGL? HENH on J2-26? (name mismatches between Sheets 1 and 4)
6. Exact U29 output → U30/U31/U38/U39 control-pin mapping (only partially traced through the buses).
7. DAC part "TD444" and the duplicate U65 refdes.
8. Whether the FPLA also stores 3D4 writes into comm RAM 0x3D4. The firmware does not appear to use it.
