# IBM PGC Memory Card: logic diagram transcription

Source: PDF pp. 202-209 = memory card Sheets 1-8 of 8, scanned at about 600 dpi. Raw bitmaps were extracted, rotated -90 and saved as `sheetN_full.png`. The crops used as evidence are `sN_*.png` in this directory. Manual text is from PDF pp. 21-25.
For context only, I also looked at the processor card (PDF p.190 = proc Sheet 1, p.195 = proc Sheet 6, p.196 = proc Sheet 7). Those crops are in `other/`.

Tags: **CONFIRMED** means read directly from the drawing. **LIKELY** means a strong inference from wiring, part function or cross-references. **INFERRED** means a reasoned guess, for example about PAL/FPLS contents. **UNREADABLE** means it can't be determined from these drawings.

---------------------------------------------------------------------------------------------------

## 0. Big picture (summary)

* The memory card holds **only** the DRAM array, its data path, the 50 MHz timing generator, the mode register, an 82S153 FPLA (lane and nibble enables) and an 82S105 FPLS (bank RAS sequencer and READY). **CONFIRMED**
* The following are **NOT on the memory card**: the address-translator PROM, the high-function scanner (H/V counters), the row/column address multiplexer, the LUT, the DAC, and sync/blank generation. All of them are on the **processor card** (proc Sheet 7 = scanner and translator, proc Sheet 6 = LUT/DAC). The memory card receives a ready-multiplexed 8-bit DRAM address bus `AD0-7` on J2 and latches it per bank. **CONFIRMED** (mem Sht 8 U71-U75; proc Sht 7 U56-U60)
* The **50 MHz oscillator is on the memory card**. All high-function display timing derives from it: DOTCLK, Φ1B, Φ3B, ΦC, ΦD, DISPL/CPU, SEL0-3L and ADVCAS1L are exported to the processor card. **CONFIRMED**
* Pel bit n is CPU data bit n throughout (XDATn ↔ PODn ↔ SRn ↔ PIXBUSn). **CONFIRMED**

---------------------------------------------------------------------------------------------------

## 1. Connectors (Sheet 1)

### 1.1 General

* PA1/PB1 is the PC slot edge, used for **power only** as drawn: B1 GND, B3 +5V, B9 +12V, B10 GND, B29 +5V, B31 GND. PA1 has no connections. **CONFIRMED** (s1_pab.png)
  * Sheet 6 uses `(SHT 1) RESETDRVH`, but PB1-B2 (ISA RESET DRV) is not drawn as connected. The processor card's PB1-B2 is "+RESET DRVH". The memory card very probably takes RESET DRV from its own B2, and this is a drafting omission. **LIKELY**
* J1 and J2 are 50-pin connectors carrying a common inter-card bus between the processor, emulator and memory cards. The pin numbering matches the processor card's (p.190) and emulator card's (p.197) J1/J2 lists. **CONFIRMED**
* The parenthetical numbers on the connector sheet are **sheet references with an offset of +2** (an older numbering): (8) = Sheet 6, (9) = Sheet 7, (10) = Sheet 8. The processor card's connector sheet uses the same offset. **LIKELY** (every cross-checked signal fits)
* **The memory card's Sheet 1 pin list is stale.** Several pins it calls SPARE/NC actually carry signals per the processor card Sheet 1 and the memory card's own cross-references. Corrections are given in the right-hand column of the tables below.

### 1.2 J1

| Pin | Mem Sht1 label | Dir (mem card) | Used on mem card | Correction / note |
|---|---|---|---|---|
| 1 | INITL (8) | in | U70 74F175 CLR (Sht 6) | CONFIRMED |
| 3 | INITH (9) | in | U50 82S105 pin19 PR/OE (Sht 7) | CONFIRMED |
| 5 | DOTCLK (8) | out | U65 Q1 (Sht 6) | CONFIRMED |
| 7 | MODE WTL (8) | in | U52 74ALS174 CLK (Sht 6) | CONFIRMED |
| 9 | SPARE | out | -- | proc card: **ΦD**. Mem U68 QD is labelled "ΦD (SHT 1,7)". LIKELY |
| 11 | SPARE | out | -- | proc card: **ΦC** (U68 QB). LIKELY |
| 13/15/17 | DRAM4/3/2 (9) | in | U50 I4/I5/I6 | CONFIRMED. From proc U56 TBP28L22N Q2/Q1/Q0 = CPU target bank number |
| 19/21/23 | EM0H/EM1H/EM2H (NC) | -- | not used | emulator outputs to the processor |
| 25-31 | CPUDAT0-3 (10) | bidir | U59 Q / U61 D (Sht 8) | CONFIRMED |
| 33-41 | CPUAD0-4 (8) | in | U52 D, U58 I4/I5 | CONFIRMED |
| 43 | CPUAD5 (NC) | in | **U52 5D** (Sht 6) | Sheet 1 says NC, but Sheet 6 uses CPUAD5. Stale. CONFIRMED |
| 45-49 | CPUAD6-8 (NC) | -- | -- | |
| 2,4,48,50 | GND | | | |
| 6, 46 | RESERVED | | | |
| 8 | EVERESTL (10) | in | -- | The only otherwise unexplained Sht 8 input is `(SHT 1) HFGL` = U49 74F374 OE (PIXBUS driver enable). EVERESTL is driven by proc Sht 4. **LIKELY EVERESTL ≡ HFGL** |
| 10 | DISPRDL (8,10) | in | U54 1D (Sht 6), U59 OE (Sht 8) | CPU display-memory read strobe. CONFIRMED |
| 12 | DISPRWRL (8,10) | in | U55 6D (Sht 6), U61 CLK (Sht 8) | = DISPWRL, the CPU display-memory write strobe. CONFIRMED |
| 14 | DISPRDYL (9) | out | U76 O7 "DISPRDYL*" (Sht 7) | display-memory READY to the processor card. CONFIRMED |
| 16 | XSYN (8) | ? | not found on Sht 6 | proc card: RESERVED. UNREADABLE / unused |
| 18 / 20 | ERDL / ERWL (NC) | -- | | emulator |
| 22 | Φ3B (8) | out | U65 Q3 | proc: NC. Used by the emulator (p.197). CONFIRMED |
| 24 | Φ1B (8) | out | U65 Q2 | proc Sht 4 and 7. CONFIRMED |
| 26-32 | CPUDAT4-7 (10) | bidir | | CONFIRMED |
| 34 | STARTADOWTL (NC) | -- | not used | start-address register write strobe is **not** on the memory card |
| 36-44 | CPUAD9-13 (NC) | -- | | |

### 1.3 J2

| Pin | Mem Sht1 label | Dir | Used on mem card | Correction / note |
|---|---|---|---|---|
| 1,3,47,49 | GND | | | |
| 5,45 | RESERVED | | | |
| 7..21 (odd) | AD0..AD7 (10) | in | U71-U75 D inputs (Sht 8) | multiplexed DRAM row/col address from proc Sht 7 (U57-U60 74ALS373). CONFIRMED |
| 23 | FUNCTION WTL (NC) | -- | **not used** | No FUNCTION/ROP hardware on the memory card. CONFIRMED |
| 25/27/29 | SETLPENL / CLRLPENL / STATSELL (NC) | -- | | |
| 31 | DISACCH (8) | in | U58 82S153 B0 (pin 9) | proc U45 = NAND(DISPRDL, DISPWRL), so DISACCH means "any CPU display access". CONFIRMED (proc Sht 7) |
| 33 | N1 (A) [sic] | in | U58 I1 | proc Sht 6 U68 (NIBBLE WT register) Q3 = CPU data bit 2. CONFIRMED |
| 35 | "N6 (8)" [sic, = N0] | in | U58 I0 | NIBBLE register Q2 = data bit 1. CONFIRMED |
| 37-43 | A, B, C, D (NC) | -- | | emulator/proc |
| 2 | SPARE | -- | | proc: LINCNTRCOL |
| 4/6/8 | ERASH / ECASH / EDISPH/CPU (NC) | -- | | emulator |
| 10 / 12 | LPENSW / LPENINPUT | -- | no on-card use drawn | |
| 14 | ADVWHSYNCSCAN (9) | out | U50 F6 "ADVWH/SYNCSCANH" | proc: SPARE. Possibly used only by the emulator. UNREADABLE whether anyone uses it |
| 16 | SPARE | | | |
| 18 | LPST (NC) | out | -- | proc: **ADEN0L**. Mem SEL0L is labelled "(SHT 1,2)". LIKELY = SEL0L |
| 20 / 22 | HUMPL / LINCNTEN (NC) | | | emulator/proc |
| 24 | DISPL/CPU (8) | out | U66 pin 8 | CONFIRMED |
| 26 | MEN (8,9) | out? | -- | proc: SPARE. Emulator: **HENH**. Mem `BOARDEN (SHT 1)` (U52 5Q) is the only unexplained Sht-6 output to Sht 1. **INFERRED MEN ≡ BOARDEN → emulator HENH** (pin-26 naming only) |
| 28 | CAS4TL (9) | out | U53 Q2 "ADVCAS1L (SHT 1)" (Sht 7) | proc: CAS4TL, which enters proc Sht 7 as "ADVCASIL". LIKELY the same signal, renamed |
| 30/32/34 | SPARE | out | -- | proc: **ADEN1L/2L/3L**. Mem SEL1L/2L/3L are labelled "(SHT 1,n)". LIKELY = SEL1L-3L |
| 36..50 (even) | PIXBUS0..7 (10) | out | U49 74F374 O0..O7 | CONFIRMED |

### 1.4 Sheet-1 references with no pin in the list

These signals carry a "(SHT 1)" cross-reference elsewhere but have no pin in the Sheet 1 list. Their pins are **UNREADABLE**:

* `Φ4B (SHT 1)`: this is U70 /Q1 = C̄, unregistered, 12.5 MHz.
* `EMDOTCLK (SHT 1)`: this is U65 Q7, a second 25 MHz dot-clock copy, presumably for the emulator.
* `BOARDEN (SHT 1)`: probably J2-26, see above.
* `HFGL`: probably J1-8, see above.
* `RESETDRVH`: probably PB1-B2.

---------------------------------------------------------------------------------------------------

## 2. Display memory organisation

### 2.1 Chips and banks (Sheets 2-5). CONFIRMED except where marked

* There are 40 × **IMS2620** (Inmos 16K×4 DRAM). The pinout drawn is OE 1, DQ1 2, DQ2 3, W 4, RAS 5, A6 6, A5 7, A4 8, A7 10, A3 11, A2 12, A1 13, A0 14, DQ3 15, CAS 16, DQ4 17. This is TMS4416-compatible: 8 row bits A0-A7 and 6 column bits A1-A6. The pinout is CONFIRMED. The 8+6 multiplex is LIKELY, and is corroborated because proc Sht 7 drives only 6 meaningful column bits (see 2.3).
* Each sheet is one **pel lane** (one byte of the 32-bit bank word). Each sheet has 10 chips = 5 banks × 2 nibbles.

| Sheet | Lane (pel within 4-pel word) | DRAMs (top = bits 7-4, bottom = bits 3-0) | Lane data bus | Transceiver (CPU side) | Output latch | Write enables (hi/lo nibble) | 245 enable | Output enable |
|---|---|---|---|---|---|---|---|---|
| 2 | 0 (displayed 1st) | U2,U4,U6,U8,U10 / U1,U3,U5,U7,U9 | POD0-7 | U42 74ALS245 | U41 74AS574 | W01L / W00L | EN0L | SEL0L |
| 3 | 1 | U12..U20 even / U11..U19 odd | PID0-7 | U44 74ALS245 | U43 74AS574 | W11L / W10L | EN1L (drawn "EN0L") | SEL1L |
| 4 | 2 | U32..U40 even / U31..U39 odd | P3D0-7 [sic] | U48 74ALS245 | "U43" 74AS574 (duplicate refdes) | W21L (drawn "W31L") / W20L | EN2L (drawn "EN1L") | SEL2L |
| 5 | 3 | U22..U30 even / U21..U29 odd | P2D0-7 [sic] | U46 74ALS245 | U45 74AS574 | W31L (drawn "W01L") / W30L | EN3L (drawn "EN0L") | SEL3L |

* **Drafting errors**: the EN and high-nibble W labels on Sheets 3-5 look copy-pasted. The table follows the **Sheet 6 cross-references** (EN1L→Sht3, EN2L→Sht4, EN3L→Sht5, W11L→3, W21L→4, W31L→5, W10L→3, W20L→4, W30L→5), which are self-consistent and match the SEL labels and bottom-row W labels. **LIKELY**
* **Banks**: within every sheet the chip pair in column k belongs to bank k. Chips U1/U2 use the B0A0-7 address bus with RAS0L/CAS0L (CONFIRMED by junctions on Sht 2). The other pairs use B1A..B4A with RAS1-4L/CAS1-4L (LIKELY, consistent naming).
* Bank word = 32 bits = 4 pels (lanes 0-3). Size per bank = 16K words = 64 KB. 5 banks give 320 KB. **CONFIRMED**
* **OE wiring**: the DRAM OE of banks 0, 1 and 2 goes to **OEL0**, and of banks 3 and 4 to **OEL1** (CONFIRMED on Sht 2). OEL0 and OEL1 are the same logical signal, split for fan-out (see 6.6).
* W is shared by all 5 banks of a lane/nibble. Only the bank that gets RAS+CAS is written (early write). **CONFIRMED** wiring.
* DQ ordering is DQ4..DQ1 → bits 7..4 on top chips and 3..0 on bottom chips. **CONFIRMED**

### 2.2 Bank address latches (Sheet 8). CONFIRMED

* U71..U75 74ALS574: D = AD0-7 from J2. Q go through RP4..RP8 (33 Ω) to BnA0-7 for bank n = 0..4. Clocks: U71 ← RCS0, U72 ← RCS1, U73 ← RCS2, U74 ← RCS3, U75 ← RCS4. OE is grounded.
* Each latch is clocked **twice per access**: first with the row address, then with the column address (see 6.5).

### 2.3 How a CPU address maps (processor card, proc Sht 7, p.196: context, not memory-card evidence)

* The translator PROM is **U56 TBP28L22N** (256×8). Inputs A7..A0 = CPUAD9..CPUAD2. Outputs Q2,Q1,Q0 = DRAM4, DRAM3, DRAM2 (bank number to the memory-card FPLS). Q7..Q3 feed U59 74ALS373 D4..D0. **CONFIRMED** (zoom `other/p196_rom.png`)
* CPU **row** latch U59: D7,D6,D5 = CPUAD12,11,10; D4..D0 = PROM Q7..Q3. CPU **column** latch U60: D6..D1 = CPUAD18..13. D0/D7 come from other signals (probably DCBS0/1 from the NIBBLE register: don't-care column bits A0/A7 of a 16K×4 part; a hook for 64K×4 parts?). **CONFIRMED** for D1-D6. D0/D7 sources LIKELY.
* Display side: U57 (H0-H4, VCL0-2) supplies the display row and U58 (VCH0-5) the display column, using the same {line[2:0], group[4:0]} / line[8:3] split. **CONFIRMED** (labels)
* So for the 8088 address `0x80000 + y*1024 + x`:
  * `y = A18..A10`, 9 bits.
  * `lane = x mod 4 = A1..A0`: these go to the memory-card PLA (U58 I4/I5). **LIKELY** lane = A1:A0.
  * `q = x div 4 = A9..A2` goes into the PROM, which gives `bank = q mod 5` and `group g = q div 5` (0..31). **INFERRED**: this is the only mapping consistent with the display scanning group g (20 pels) with banks 0→4 and lanes 0→3 in pel order.
  * DRAM row = `{y[2:0], g[4:0]}` and DRAM column = `y[8:3]`. **CONFIRMED** wiring, LIKELY interpretation.
* **x ≥ 640** (q = 160..255): the result depends on unknown PROM contents (**UNREADABLE**). A design-natural choice is a bank code 5-7 that the FPLS never matches (no RAS, so a write is dropped and a read returns bus garbage), or aliasing. The 82S105 contents decide what happens to a non-matching bank code. Unknown.
* **"Extra" memory**: 16K words per bank ÷ 32 groups = 512 lines × 640 pels = 320 KB. Lines 480-511 physically exist. The CPU window 0x80000-0xF7FFF covers y = 0..479 only. y = 480..511 would be 0xF8000-0xFFFFF (firmware ROM). Nothing on the memory card offers another path, so on this card lines 480-511 are **not CPU-reachable** (LIKELY). Possible hooks on the processor card: DCBS0/1 and DDBS0/1 (NIBBLE register bits 4-7), which feed proc Sht 7 address latches. These could relocate or select pages, but that is outside this card. The scanner (512-line counter VCL/VCH) presumably scans lines 480..507 during vertical blanking (total raster 508 lines), which also helps DRAM refresh.
* **DRAM refresh**: no refresh counter on the memory card. Every DRAM row {y[2:0], g} is touched every 8 scan lines by display reads (≈262 µs ≪ 4 ms). **LIKELY** that this is the refresh mechanism.

---------------------------------------------------------------------------------------------------

## 3. CPU write path

### 3.1 Data. CONFIRMED (Sheet 8, Sheets 2-5)

* **U61 74ALS574** = write-data latch. D = CPUDAT0-7. CLK = **DISPWRL (rising edge = end of the 8088 write strobe)**. Q drives XDAT0-7. OE = U60 (pins 12/13 tied) = NOT(DISPRDL**), so it drives XDAT whenever no CPU read is in progress.
* XDAT fans out to the A side of all four lane transceivers (U42/U44/U48/U46 74ALS245). DIR = DISPRDL** (high = A→B, i.e. XDAT→lane bus). G = ENnL.
* So **one byte is broadcast to every enabled lane in every bank written**. There is **no per-pel data, no plane mask register and no raster-op/FUNCTION hardware** on the memory card (FUNCTION WTL = NC on J2-23). **CONFIRMED**
* **Nibble masking exists**: each lane has separate W strobes for the high nibble (top chips) and low nibble (bottom chips). **CONFIRMED**

### 3.2 Mode register: U52 74ALS174 (Sheet 6). CONFIRMED

| U52 | D input | Q output | Use |
|---|---|---|---|
| 1D/1Q | CPUAD1 | M0 | U58 I2 |
| 2D/2Q | CPUAD2 | M1 | U58 I3 |
| 3D/3Q | CPUAD3 | M2 | U50 I8, I9, I10 (all three tied) |
| 4D/4Q | CPUAD4 | M3 | U50 I7 |
| 5D/5Q | CPUAD5 | **BOARDEN (SHT 1)** | off card (probably J2-26 "MEN", emulator "HENH") |
| 6D/6Q | tied to /RESET (logic 1) | 6Q not drawn | unused |
| CLK | MODEWTL (J1-7) | | latch on rising edge |
| CLR | U60 pin 8 = NAND(RESETDRVH, RESETDRVH) = /RESET | | |

* So **the mode is taken from the address bits, not the data**: mode = A4..A1 and BOARDEN = A5. This matches MAME's "write to 0x32020 + 2*mode" (A5 = 1, A4..A1 = mode). **CONFIRMED**
* M1:M0 go to the PLA (lane selection within a 4-pel word). M3:M2 go to the FPLS (bank sequencing). **CONFIRMED**

### 3.3 Lane and nibble enables: U58 82S153 FPLA, registered in U55 74ALS574 on Φ1B (Sheet 6)

| U58 pin | Signal | Source |
|---|---|---|
| I0 (1) | N0 | J2-35, NIBBLE register bit 1 (proc U68) |
| I1 (2) | N1 | J2-33, NIBBLE register bit 2 |
| I2 (3) | M0 | U52 1Q |
| I3 (4) | M1 | U52 2Q |
| I4 (5) | CPUAD0 | J1-33 |
| I5 (6) | CPUAD1 | J1-35 |
| I6 (7) | DISPRDL* | U54 1Q (DISPRDL synchronised to Φ1B) |
| I7 (8) | ADVWH/SYNCSCANH | U50 F6 |
| B0 (9) input | DISACCH | J2-31 |
| B1 (11) input | "DISP/CPU" = U65 Q4 (registered D, unbuffered) | Sht 6 |
| B2 (12) out | → U55 1D → 1Q **EN0L** | lane 0 enable |
| B3 (13) out | → U55 2D → 2Q → U62 pin 4 | **low-nibble write enable** |
| B4 (14) out | → U55 3D → 3Q → U62 pin 1 | **high-nibble write enable** |
| B5 (15) out | → U55 4D → 4Q **EN2L** | |
| B6 (16) out | → U55 5D → 5Q **EN3L** | |
| B9 (19) out | → U55 8D → 8Q **EN1L** | |
| B7, B8 | not drawn | unused |

* U55 also registers: 7D = DISPRDL* → 7Q **DISPRDL**** (to the 245 DIR pins on Shts 2-5 and to U60 on Sht 8). 6D = DISPWRL (J1-12) → 6Q **DISPWRL*** (to U50 I15). U55 CLK = Φ1B and OE is grounded. **CONFIRMED**
* Write-strobe generation (CONFIRMED wiring):
  * U62(3) = U55 3Q OR C̄. This is registered at 50 MHz in U65 5D → **Q5 = high-nibble strobe**.
  * U62(6) = C̄ OR U55 2Q. This is registered in U65 6D → **Q6 = low-nibble strobe**.
  * C is U70 Q1, so a strobe can be low only while C = 1: 40 ns windows, at counter states 2-3 and 6-7.
  * `WnHL = OR(ENnL, Q5)` and `WnLL = OR(ENnL, Q6)` are built from U56/U57 74F32 and go through RP1 (33 Ω):

| Gate | Inputs | Output |
|---|---|---|
| U56 (1,2→3) | Q5, EN1L | W11L (Sht 3) |
| U56 (12,13→11) | Q5, EN3L | W31L (Sht 5) |
| U57 (1,2→3) | Q5, EN2L | W21L (Sht 4) |
| U57 (12,13→11) | Q5, EN0L | W01L (Sht 2) |
| U56 (4,5→6) | Q6, EN1L | W10L |
| U56 (9,10→8) | Q6, EN3L | W30L |
| U57 (4,5→6) | Q6, EN2L | W20L |
| U57 (9,10→8) | Q6, EN0L | W00L |

  (U56/U57 are drawn with an XOR-style double back-curve and a boxed "1" note, but are labelled 74F32. The boxed note has no legend on these sheets.)
* **INFERRED PLA function** (contents unknown):
  * Lane enables follow MAME: M1:M0 = 0 gives lane A1:A0 only; 1 gives all 4 lanes; 2 gives lanes ≤ A1:A0; 3 gives lanes ≥ A1:A0.
  * Lanes are active only in the CPU phase (B1 DISP/CPU) and only for a display access (B0 DISACCH).
  * Writes are suppressed on reads (I6 DISPRDL*).
  * N1:N0 select which nibble W strobes fire. The exact encoding is UNREADABLE; plausibly 00 = both nibbles.
  * ADVWH (I7) may gate the actual write slot or distinguish the target bank from follow-on banks in multi-bank modes. UNREADABLE.

### 3.4 Bank sequencing (multi-bank modes)

* RAS for each bank comes only from the FPLS (U50 F0,F2,F4,F1,F3 → RAS0..4). The FPLS sees M3:M2, the CPU target bank DRAM4:2 and the current display bank ΦD:ΦC:ΦB. **CONFIRMED** inputs.
* **INFERRED** (matches MAME): M3:M2 = 00 writes the target bank only; 01 writes all 5 banks of the 20-pel group (mode 5); 10 writes banks ≤ target (mode 9, "ending at"); 11 writes banks ≥ target (mode 13, "starting at"). The row/column address is the same for all banks of the group, because the processor-card translator always presents group g, so only the RAS selection changes.
* **Pels per CPU write**: up to 4 per bank access (one RAS/CAS cycle writes all enabled lanes). Up to **20 per CPU write** (4 lanes × 5 banks), all with the same byte value. One bank is written per CPU slot (slots every 160 ns rotating through banks; see 6.4), so a 5-bank fill finishes within about 800 ns. **LIKELY**
* The manual says writes are latched and READY is immediate. U61 holds only one byte, so the FPLS must withhold READY for a following access while a write is still pending. **INFERRED**

---------------------------------------------------------------------------------------------------

## 4. CPU read path. CONFIRMED wiring

1. DISPRDL (J1-10) is synchronised in **U54 74ALS74** (1D = DISPRDL, 1CLK = Φ1B, PRE and CLR both on /RESET) → **DISPRDL*** → FPLS I11/I12/I13/I14 (all tied), PLA I6 and U55 7D.
2. U55 → **DISPRDL**** (one more Φ1B). Low DISPRDL** turns the four 245s to B→A (lane bus → XDAT) and tri-states U61.
3. The PLA enables exactly one lane's 245 (ENnL). **LIKELY** lane = A1:A0, i.e. **one pel (byte) is returned**. The FPLS opens a RAS/CAS cycle on bank DRAM4:2 in that bank's CPU slot. DRAM OE is active (see 6.6).
4. The FPLS asserts **F7 = DISPRDYL** → U76 D7 (registered at DOTCLK) → O7 **DISPRDYL*** → J1-14 → processor card (8088 READY logic on proc Sht 3).
   At the same time, U60 (pins 4/5 tied) inverts DISPRDYL → U76 D6 → O6 **DLATCH** (Sht 8). The rising DLATCH clocks XDAT into **U59 74ALS574** (D = XDAT, Q = CPUDAT, OE = DISPRDL). U59 drives the CPU data bus for the rest of the read strobe.
5. Latency: the CPU waits for the target bank's CPU slot (≤ 800 ns) plus pipeline. A display read of a bank and a CPU access of a different bank are interleaved 80 ns apart.

---------------------------------------------------------------------------------------------------

## 5. Display read-out ("scanner" data path)

* **Addresses**: generated off-card by the processor-card scanner (proc Sht 7: U49/U51 74ALS161 group counter H0-H4..., U52 74HC393 / U53 74ALS74 line counters VCL0-2 and VCH0-5). They are presented on AD0-7 in time slots selected by the memory card's SEL0L..SEL3L (= proc ADEN0L-3L). **No start-address, pan or scroll register exists on the memory card.** STARTADOWTL is NC here. Any start-address logic would be on the processor card. Proc Sht 7 was only skimmed; its visible page/bank hooks are DDBS0/1 and DCBS0/1. **CONFIRMED** for the memory card.
* **Bank sequence**: one display bank access every 160 ns, banks 0,1,2,3,4 over 800 ns = 20 pels = 1 group. **U68 74ALS161** is a mod-5 counter (A=B=D=0, C=1, LOAD←QC, so it counts 4,5,6,7,8,4,…) clocked once per 160 ns by U65 Q8 (= registered D̄). Its outputs ΦB=QA, ΦC=QB, ΦD=QD give the display bank number 0..4 in binary. ΦB/ΦC/ΦD go to the FPLS (I1..I3); ΦC and ΦD also go to the processor card. **CONFIRMED** wiring, LIKELY interpretation.
* **Pel serialisation** (the "tri-state drivers" in the manual):
  1. Every 160 ns, **SLATCH** (= U76 O5 = ADVSEL3L registered at DOTCLK) clocks all four 74AS574 output latches (U41, U43, U43', U45) simultaneously from the four lane buses. That captures 32 bits = 4 pels of the bank just read.
  2. **SEL0L, SEL1L, SEL2L, SEL3L** (ADVSEL0-3L registered at DOTCLK in U63/U64) then enable one latch at a time onto the shared 8-bit **SR0-7** bus, for 40 ns each. Lane 0 (Sheet 2) is output first.
  3. **U49 74F374** registers SR0-7 onto **PIXBUS0-7** at DOTCLK (25 MHz), giving one pel every 40 ns. U49's OE is **HFGL** (from off-card, probably J1-8 EVERESTL). That is how the memory card gets off the shared PEL bus in emulator mode.
  **CONFIRMED** (U41 OC = SEL0L and CLK = SLATCH verified on Sht 2. Sheets 3-5 identical by structure.)
* **No blanking, sync, border or line/frame timing is on the memory card.** Blanking (BLANKH, CPU BLANKL), HSYNC and VSYNC are on the processor card (proc Shts 4/6). Line timing is consistent with an 820-pel line = 41 groups × 800 ns. The scanner group counter counts 20-pel groups.

---------------------------------------------------------------------------------------------------

## 6. Timing and control (Sheets 6, 7)

### 6.1 Oscillator. CONFIRMED

* U51 "50MHZ OSC K1114A". Pin 8 output → jumper **W1** (pins 1-2) → the 50 MHz net, which clocks U70 (CLK 9) and U65 (CLK 11). W1 presumably lets you inject an external clock or isolate the oscillator for test.

### 6.2 Master counter U70 74F175 (50 MHz, CLR = INITL). CONFIRMED wiring

Using B = Q0, C = Q1, D = Q2, E = Q3 (pins 2/3, 7/6, 10/11, 15):

| FF | D input | Equation |
|---|---|---|
| Q0 (B) | D0 ← /Q0 | B' = /B |
| Q1 (C) | D1 ← U66(3) = XOR(/Q0, /Q1) | C' = C ⊕ B |
| Q3 (E) | D3 ← U62(8) = OR(/Q1, Q0) | E' = /C + B (E is low exactly when (C,B) = (1,1)) |
| Q2 (D) | D2 ← U66(6) = XOR(Q3, /Q2) | D' = D ⊕ /E (D toggles when C·B = 1) |

So **{D,C,B} is a synchronous mod-8 binary counter at 50 MHz**: 20 ns per state, 160 ns period. E is a registered carry lookahead. Call the state `n = 4D+2C+B`.

### 6.3 Derived clocks. CONFIRMED wiring

U65 74AS574 is clocked at 50 MHz with OE grounded. Each output is its input delayed by one 20 ns tick.

| Output | D input | Name / destination | Frequency |
|---|---|---|---|
| U65 Q1 (19) | B̄ | **DOTCLK** → J1-5, U63/U64/U76 CP, U49 CP | 25 MHz |
| U65 Q2 (18) | C̄ | **Φ1B** → J1-24, FPLS CLK, U55 CLK, U54 CLK | 12.5 MHz |
| U65 Q3 (17) | C | **Φ3B** → J1-22, U53 CP, U62(12) | 12.5 MHz, antiphase to Φ1B |
| U65 Q4 (16) | D | → U58 B1 ("DISP/CPU"); → U66 XOR buffers ×2 → **DISPL/CPU** → J2-24, FPLS I0 | 6.25 MHz (80 ns display / 80 ns CPU; low = DISP, LIKELY) |
| U65 Q5 (15) | U62(3) | high-nibble write strobe | |
| U65 Q6 (14) | U62(6) | low-nibble write strobe | |
| U65 Q7 (13) | B̄ | **EMDOTCLK (SHT 1)** | 25 MHz |
| U65 Q8 (12) | D̄ | U68 CLK (display bank counter) | 6.25 MHz |
| (U70 /Q1 direct) | -- | **Φ4B (SHT 1)** | 12.5 MHz |

Lane-select decode, U67 74F00 (unregistered): ADVSEL0L = NAND(C̄, D̄); ADVSEL1L = NAND(C, D̄); ADVSEL2L = NAND(C̄, D); ADVSEL3L = NAND(C, D). Each is low for 40 ns, in counter states {0,1}, {2,3}, {4,5}, {6,7} respectively.

Reset: RESETDRVH → U60 NAND-inverter → "/RESET", which also goes out as **RPUL1** (SHT 7). It drives U52 CLR, U68 CLR/ENP/ENT/C-data, U54 PRE/CLR and U53 MR. It is used as both reset and a "logic 1" source. **CONFIRMED**

### 6.4 CAS token shift register U53 74F174 (CP = Φ3B, MR = RPUL1). CONFIRMED wiring

* D0 = **ACASL** (FPLS F5). Then D1=Q0, D2=Q1, D3=Q2, D4=Q3: a 5-stage shift register with one 80 ns step per stage. D5 = ADVWH/SYNCSCANH → Q5 (one-stage delay, used for OE).
* Tap-to-bank wiring (registered once more at DOTCLK in U63/U64):

| Tap | U63/U64 reg | Signal |
|---|---|---|
| Q0 | U63 D2→Q2 | **CAS0L** (also feeds RCS1) |
| Q1 | U64 D2→Q2 | **CAS3L** (also feeds RCS4) |
| Q2 | U63 D4→Q4 | **CAS1L**; also **ADVCAS1L** (unregistered) → J2-28 (feeds RCS2) |
| Q3 | U64 D4→Q4 | **CAS4L** (feeds RCS0) |
| Q4 | U63 D6→Q6 | **CAS2L** (feeds RCS3) |

* With ACASL pulsing every 400 ns (5 steps), CAS fires every 80 ns in the order **b0, b3, b1, b4, b2, b0, b3, b1, b4, b2…**. Alternate slots are display (b0,b1,b2,b3,b4: one every 160 ns, 800 ns per group) and CPU (b3,b4,b0,b1,b2). This reproduces exactly the manual's "display cycle on one of five banks every 160 ns, staggered over 800 ns; CPU access possible every 160 ns; RAM cycle as low as 400 ns". The wiring is CONFIRMED. That ACASL has a 400 ns period is **LIKELY** (FPLS contents unknown).
* CAS is common timing for all banks. Whether a bank actually cycles is decided by its RAS (FPLS). "Display alone → 800 ns cycle" means RAS is asserted only in display slots.

### 6.5 Address latch strobes RCS0-4. CONFIRMED wiring

These are registered in U76 74F374 at DOTCLK, OE grounded.

| RCS | Gate | Inputs |
|---|---|---|
| RCS0 | U60 (1,2→3) | NAND(CAS2L, Q3) |
| RCS1 | U77 (1,2→3) | NAND(CAS3L, Q0) |
| RCS2 | U77 (4,5→6) | NAND(CAS4L, Q2) |
| RCS3 | U77 (9,10→8) | NAND(CAS0L, Q4) |
| RCS4 | U77 (12,13→11) | NAND(CAS1L, Q1) |

For each bank n, the U53 tap 2 slots (160 ns) **before** bank n's CAS latches the **row** address, and the registered CAS of the bank 1 slot before latches the **column** address. For example, bank 0's CAS is at Q0, its row is latched at Q3 and its column at CAS2 (= Q4). **LIKELY** interpretation; it fits all five banks exactly. Consequently the processor card must drive AD0-7 with an alternating row/column stream (40 ns sub-slots selected by SEL0-3L = ADEN0-3L).

U76 also outputs O5 **SLATCH** = ADVSEL3L (taken from the U64 D7 net), O6 **DLATCH**, and O7 **DISPRDYL***.

### 6.6 RAS / OE / SEL registers

U63 and U64 are 74AS574, CLK = DOTCLK, outputs through RP2/RP3 (33 Ω). CONFIRMED.

| U63 | D source | Q → signal | U64 | D source | Q → signal |
|---|---|---|---|---|---|
| D1 | F0 | RAS0L | D1 | F1 | RAS3L |
| D2 | U53 Q0 | CAS0L | D2 | U53 Q1 | CAS3L |
| D3 | F2 | RAS1L | D3 | F3 | RAS4L |
| D4 | U53 Q2 | CAS1L | D4 | U53 Q3 | CAS4L |
| D5 | F4 | RAS2L | D5 | U62(11) | OEL1 |
| D6 | U53 Q4 | CAS2L | D6 | ADVSEL2L | SEL2L |
| D7 | U62(11) | OEL0 | D7 | ADVSEL3L | SEL3L |
| D8 | ADVSEL1L | SEL1L | D8 | ADVSEL0L | SEL0L |

* `U62(11) = OR(U53 Q5, Φ3B)`: DRAM OE is enabled (low) in the low half of Φ3B, **except** in the slot after ADVWH/SYNCSCANH was high. In other words the FPLS disables DRAM outputs during CPU write slots, so the 245 can drive the lane bus. **CONFIRMED** wiring (the Q4 line has a visible gap between the CAS2 and OEL junctions; `s7_v.png`). Interpretation LIKELY.

### 6.7 FPLS U50 82S105. Contents UNKNOWN

The pinout is the standard 82S105 and CONFIRMED.

| Pin | Signal |
|---|---|
| CLK (1) | Φ1B (80 ns) |
| PR/OE (19) | INITH (J1-3) |
| I0 (9) | DISPL/CPU (labelled "(SHT 2)" [sic]) |
| I1 (8) | ΦB |
| I2 (7) | ΦC |
| I3 (6) | ΦD |
| I4 (5) | DRAM4 |
| I5 (4) | DRAM3 |
| I6 (3) | DRAM2 |
| I7 (2) | M3 |
| I8, I9, I10 (27, 26, 25) | M2 (all tied) |
| I11, I12, I13, I14 (24, 23, 22, 21) | DISPRDL* (all tied) |
| I15 (20) | DISPWRL* |
| F0 (18) | RAS0 |
| F1 (17) | RAS3 |
| F2 (16) | RAS1 |
| F3 (15) | RAS4 |
| F4 (13) | RAS2 |
| F5 (12) | **ACASL** → U53 D0 |
| F6 (11) | **ADVWH/SYNCSCANH** → J2-14, U58 I7, U53 D5 |
| F7 (10) | **DISPRDYL** → U76 D7 (READY) and, inverted, D6 (DLATCH) |

**Inferred state machine** (INFERRED):
* Each 80 ns tick, emit display RAS for the bank indicated by ΦD:ΦC:ΦB at the appropriate phase.
* Emit ACASL with a 400 ns period.
* When DISPRDL* or DISPWRL* is pending, wait until the CPU slot of bank DRAM4:2 (or, for multi-bank modes per M3:M2, of each bank in turn), then assert that bank's RAS.
* For writes, raise ADVWH (OE off, PLA write-enable gating). For reads, assert DISPRDYL when the data is valid. For writes, assert DISPRDYL immediately unless a previous write is still pending.
* "SYNCSCAN" suggests the same output also pulses at init to synchronise the processor-card scanner with U68's bank phase.

### 6.8 Clocks and strobes sent to other cards

DOTCLK (J1-5), Φ1B (J1-24), Φ3B (J1-22), ΦC (J1-11), ΦD (J1-9), DISPL/CPU (J2-24), ADVCAS1L (J2-28), SEL0-3L (J2-18/30/32/34), DISPRDYL* (J1-14), ADVWH/SYNCSCANH (J2-14), PIXBUS0-7. Plus EMDOTCLK, Φ4B and BOARDEN, whose pins are unknown. Pins confirmed via proc Sht 1 are LIKELY. The rest are per memory Sheet 1.

### 6.9 Timeline within one 160 ns cycle (n = U70 state, 20 ns each). LIKELY

| n | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|---|
| ADVSEL (unreg.) | 0L | 0L | 1L | 1L | 2L | 2L | 3L | 3L |
| SEL (reg., +1 DOTCLK) | 3L→0L | 0L | 0L→1L | 1L | 1L→2L | 2L | 2L→3L | 3L |
| C (W strobe window) | 0 | 0 | 1 | 1 | 0 | 0 | 1 | 1 |
| D (DISP/CPU phase) | 0 | 0 | 0 | 0 | 1 | 1 | 1 | 1 |

(Each registered output lags its U70 source by 20 ns. DOTCLK edges occur every 40 ns.)

---------------------------------------------------------------------------------------------------

## 7. LUT and DAC

**Not on the memory card.** The memory card's only video output is PIXBUS0-7 (U49, tri-state, OE = HFGL). Source selection between the emulator's PEL bus and the high-function PEL bus is done by **tri-stating U49 via HFGL**, with the emulator card presumably tri-stating its own driver (via HENH ≈ BOARDEN?). **CONFIRMED** for the memory side. For reference only: proc Sht 6 (p.195) holds U63/U64/U65 AM9122-25 (256×4 SRAM ×3 = 256×12 LUT, addressed by PIXBUS or by CPU AD1-8 through U61 74ALS541), a triple DAC ("U65 TD444"? label unclear), BLANKH, and RED/GRN/BLUE OUT. The **NIBBLE WT register** is also there (proc U68 74ALS574, CLK = NIBBLEWTL): D0 → CPU BLANKL, D1 → N0, D2 → N1, D3 unused, D4 → DCBS0, D5 → DCBS1, D6 → DDBS0, D7 → DDBS1.

---------------------------------------------------------------------------------------------------

## 8. Programmable parts with unknown contents (memory card)

| Ref | Part | Inputs | Outputs | Inferred function |
|---|---|---|---|---|
| U50 | Signetics **82S105** FPLS (16 in, 48 product terms, 6 state + 8 output S/R FFs) | see 6.7 | RAS0-4, ACASL, ADVWH/SYNCSCANH, DISPRDYL | bank/slot arbiter: display RAS rotation, CPU RAS in the target bank's slot, multi-bank write sequencing (M3:M2), READY, write-slot flag |
| U58 | Signetics **82S153** FPLA (combinational, 18 in / 10 out) | N0, N1, M0, M1, CPUAD0, CPUAD1, DISPRDL*, ADVWH/SYNCSCANH, DISACCH, DISP/CPU | EN0L-EN3L (via U55), hi/lo nibble WE (via U55 → U62 → U65) | lane mask from M1:M0 and A1:A0, nibble mask from N1:N0, qualified by CPU phase, access type and write slot |
| (off card) U56 proc | **TBP28L22N** 256×8 PROM | CPUAD2-9 | DRAM2-4 (bank), 5-bit group | bank = q mod 5, group = q div 5 for q = x/4 < 160. x ≥ 640 unknown |

No other PROMs or PALs are on the memory card.

---------------------------------------------------------------------------------------------------

## 9. Drafting inconsistencies noticed

* Sheet 1 pin list is stale: it uses an older sheet numbering (+2), shows CPUAD5 as NC although it is used, has SPARE pins where SEL/ΦC/ΦD actually run, and uses the names CAS4TL, MEN, EVERESTL, XSYN and N6.
* Sheets 3/4/5 have wrong EN and high-nibble W labels. Sheet 4's output latch reuses refdes U43 (Sheet 3 also has U43). Sheets 4 and 5 lane-bus names are swapped-looking (P3D on Sheet 4, P2D on Sheet 5).
* FPLS I0 is labelled "(SHT 2) DISPL/CPU" (should be Sheet 6). Sheet 7 "(SHT 1) DISPRDL*" (should be Sheet 6).
* U56/U57 74F32 are drawn with an XOR symbol plus a boxed "1". U41 also has a boxed "1". No notes legend appears on these sheets.

## 10. Open questions for the FPGA model

1. The 82S105 and 82S153 equations are not recoverable from the drawings. They must be reconstructed from behaviour (firmware and diagnostics) using the structure above. Key unknowns:
   * the nibble encoding of N1:N0;
   * whether the lane mask applies only to the target bank in M3:M2 ≠ 0 modes;
   * what happens for bank codes 5-7 (x ≥ 640);
   * the READY policy for back-to-back writes;
   * the exact ACASL and RAS waveforms;
   * the SYNCSCAN behaviour at INIT.
2. The TBP28L22N translator contents for q ≥ 160.
3. Whether lines 480-511 are CPU-reachable via the processor card (DCBS/DDBS or another decode).
4. The pin assignments of EMDOTCLK, Φ4B, BOARDEN, HFGL and RESETDRVH. The roles of BOARDEN (mode-write A5) and HFGL/EVERESTL (PIXBUS enable).
