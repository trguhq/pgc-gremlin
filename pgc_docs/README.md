# PGC logic diagram transcriptions

These files transcribe the logic diagrams in the *IBM Personal Computer
Professional Graphics Controller Technical Reference* (6138161, August 1984),
which document the three boards of the PGC. They are the hardware reference for
the FPGA implementation in `verilog/pgc_*.v`.

| File | Board | Manual pages (PDF) | Sheets |
|---|---|---|---|
| [logic_processor_card.md](logic_processor_card.md) | Processor card: host interface, 8088, address decoding, video timing generator, LUT/DAC, high-function scanner and address-translator PROM | 190-196 | 1-7 of 7 |
| [logic_emulator_card.md](logic_emulator_card.md) | Emulator card: 16Kx16 emulator RAM, character ROM, attribute and pel processing, FUNCTION / STARTADD / CURSOR registers | 197-201 | 1-5 of 5 |
| [logic_memory_card.md](logic_memory_card.md) | Memory card: 320KB DRAM array, 50 MHz timing, multi-pel write logic, display read-out | 202-209 | 1-8 of 8 |

## How they were made

The scanned sheets were rendered at high resolution, rotated upright, cut into
tiles and read one region at a time with AI assistance (Claude), then
cross-checked against a disassembly of the IBM firmware. Every claim carries a
tag:

* **CONFIRMED**: legible on the drawing;
* **LIKELY**: a strong inference from wiring, part function or cross-references;
* **INFERRED**: a reasoned guess (typically about PLA / FPLS / PROM contents,
  which the manual does not include);
* **UNREADABLE**: not determinable from the drawing.

The notes refer to image tiles and crops (`s3_r1_c2.png`, `z*.png`, and so
on) and helper scripts that were working files. They are not included here,
because they are pieces of IBM's manual and are easy to regenerate. The notes
also cite firmware addresses from a linear disassembly of the 64KB ROM image,
which you can regenerate with:

```bash
cat 6137323.u44 6137322.u43 > pgc64k.bin
ndisasm -b16 pgc64k.bin > pgc.dis
```

Firmware code runs with CS = 0025h, so a linear address in `pgc.dis` is
0250h + IP.

## How far they have been checked

Checked against the firmware and used in the FPGA design:

* the 8088 memory map: ROM U43 aliased wherever A19 & A9 & A8; display memory
  80000-FFFFF with 512 lines; emulator RAM at 18000; INIT is a strobe only.
  The firmware boots, passes its self test and draws correctly under this map,
  both in `verilog/pgc_trace.py` and in the RTL simulation;
* the interrupt vector (40h-7Fh) and TEST = HSYNC;
* the host 3Dx register capture into local RAM (0x3D8, 0x3E0 + index);
* the MODE register latching address bits (write mode and BOARDEN);
* the 38001 status bits (emulator jumper D7, EM0H D4), which decide whether
  the firmware enables CGA emulation;
* the emulator card: emulator RAM organisation and banks, FUNCTION /
  STARTADD / CURSOR formats, character ROM addressing, attribute logic and
  the PEL bus values. The FPGA renderer built from them shows CGA text and
  graphics correctly with the firmware's own palette;
* the vertical state length registers (states 6, 7, 1 active).

Not yet checked or used:

* the horizontal states, the U27 sequencer preset and the U32 decode;
* the emulator card's 82S153 sequencing (fetch slots, counter stepping), the
  cursor-address quirk, and CPU/display contention;
* nibble write enables, display memory board select, and the memory card's
  FPLA / FPLS equations, which are modelled from behaviour.

Corrections found so far are noted in the main [README](../README.md).
