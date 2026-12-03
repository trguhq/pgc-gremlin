#!/usr/bin/env python3
# Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
#
# Run a DOS program on an emulated PC whose PGC is this design's RTL.
#
#   python3 pgc_dos.py [options] PROGRAM.EXE [ARGS...]
#
# The PC runs in real mode on the unicorn CPU emulator with a minimal DOS
# (EXE loader, files in the current directory, memory, console, keyboard),
# the BIOS tick count at 0040:006C and port 61h. Its accesses to the PGC
# (C6000-C6FFF, B8000-BFFFF and ports 3D0-3DF) are ISA bus cycles on the
# Verilator model of pgc_core (pgc_sim.cpp --server), which runs the IBM
# firmware. Host time advances the model at --mips instructions per
# microsecond (estimated from the code bytes executed) plus about 1 us per
# other I/O cycle, and the BIOS tick comes from the model's time.
#
# The first key the program waits for is "pressed" once the board has run
# every queued command and a few more frames have passed; --out saves the
# picture at that moment (PREFIX_video.ppm from the VGA pins, PREFIX_fb.pgm
# raw display memory), and --expect compares it with a reference picture.
#
# Written to run PGCIMG (github.com/trguhq/pgcimg) on the RTL:
#
#   python3 pgc_dos.py --emu --out pic pgcimg.exe -v picture.bmp
#
# Needs the unicorn Python package (pip install unicorn) and the model and
# firmware built by pgc.mk (make -f pgc.mk sim pgc_build/pgc_fw.bin).
#
# The DOS layer is adapted from PGCIMG's tests/ibmpgc.py, Copyright (c) 2026
# trguhq, licensed under the Creative Commons Attribution-ShareAlike 4.0
# International License (it in turn adapts this project's pgc_trace.py).
# Its PGC model is replaced here by the RTL.
#
# This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
# International License, like the rest of the Graphics Gremlin.

import argparse
import os
import struct
import sys
import time

from unicorn import (Uc, UcError, UC_ARCH_X86, UC_MODE_16, UC_HOOK_BLOCK, UC_HOOK_INTR,
                     UC_HOOK_INSN)
from unicorn.x86_const import (UC_X86_REG_AX, UC_X86_REG_BX, UC_X86_REG_CX, UC_X86_REG_DX,
                               UC_X86_REG_CS, UC_X86_REG_IP, UC_X86_REG_SP, UC_X86_REG_SS,
                               UC_X86_REG_DS, UC_X86_REG_ES, UC_X86_REG_EFLAGS,
                               UC_X86_INS_IN, UC_X86_INS_OUT)

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)            # pgc_cosim.py (also under python -I)
from pgc_cosim import Sim, CLK, CLK_PER_TICK, DEFAULT_SIM, DEFAULT_FW  # noqa: E402

ap = argparse.ArgumentParser(description='Run a DOS program on a PC whose PGC is the RTL')
ap.add_argument('--sim', default=DEFAULT_SIM)
ap.add_argument('--fw', default=DEFAULT_FW)
ap.add_argument('--emu', action='store_true', help='CGA emulator jumper on (switch 1 closed)')
ap.add_argument('--turbo', action='store_true', help='overclocked 8088 (switch 2 closed)')
ap.add_argument('--mips', type=float, default=5.0,
                help='PC speed in instructions per microsecond (default 5: a 386; 0.33: an XT)')
ap.add_argument('--seconds', type=float, default=120.0, help='give up after this much simulated time')
ap.add_argument('--boot-settle', type=float, default=0.5,
                help='seconds of PGC time after its firmware finished initializing')
ap.add_argument('--out', help='save the picture at the first key press (PREFIX_video.ppm, PREFIX_fb.pgm)')
ap.add_argument('--expect', help='compare that picture with this 640x480 P6 PPM (4-bit levels)')
ap.add_argument('--env', action='append', default=[], help='NAME=VALUE for the program\'s environment')
ap.add_argument('--verbose', '-v', action='count', default=0)
ap.add_argument('program')
ap.add_argument('args', nargs=argparse.REMAINDER)
a = ap.parse_args()
if a.expect and not a.out:
    a.out = 'pgc_dos'


def say(*x):
    print('pgc_dos:', *x)
    sys.stdout.flush()


sim = Sim(a.sim, a.fw, emu=a.emu, turbo=a.turbo, verbose=a.verbose)
t_wall = time.time()
sim.boot(a.boot_settle, say=say)
say('PGC ready: 300-30F', ' '.join('%02X' % sim.memr(0xC6300 + i) for i in range(16)))

# ---------------------------------------------------------------- the PC
H = {'exit': None, 'accesses': 0, 'keys': 0, 'frac': 0.0, 'shot': False}
CPB = CLK / (a.mips * 1e6 * 3.0)    # model clocks per code byte (~3 bytes an instruction)
IO_CLK = 25                         # another ISA cycle: about 1 us


def spend(clocks):
    """Host time passes (given to the model before its next bus cycle)."""
    H['frac'] += clocks
    n = int(H['frac'])
    H['frac'] -= n
    sim.pending += n


def update_tick():
    est = sim.cycles + sim.pending
    pc.mem_write(0x46C, struct.pack('<I', int(est / CLK_PER_TICK) & 0xFFFFFFFF))


def block(uc_, addr, size, data):
    spend(size * CPB)


def mmio_r(uc_, off, size, base):
    v = 0
    for i in range(size):                   # an 8-bit card: a bus cycle a byte
        H['accesses'] += 1
        v |= sim.memr(base + off + i) << (8 * i)
    return v


def mmio_w(uc_, off, size, val, base):
    for i in range(size):
        H['accesses'] += 1
        sim.memw(base + off + i, (val >> (8 * i)) & 0xFF)


def port_in(uc_, port, size, data):
    v = 0
    for i in range(size):
        p = port + i
        if 0x3D0 <= p <= 0x3DF:
            H['accesses'] += 1
            b = sim.ior(p)
        else:
            spend(IO_CLK)
            b = 0x20 if p == 0x61 else 0xFF
        v |= b << (8 * i)
    update_tick()
    return v


def port_out(uc_, port, size, val, data):
    for i in range(size):
        p = port + i
        if 0x3D0 <= p <= 0x3DF:
            H['accesses'] += 1
            sim.iow(p, (val >> (8 * i)) & 0xFF)
        else:
            spend(IO_CLK)


def r(reg):
    return pc.reg_read(reg)


def w(reg, v):
    pc.reg_write(reg, v & 0xFFFF)


def carry(on, ax=None):
    fl = r(UC_X86_REG_EFLAGS)
    pc.reg_write(UC_X86_REG_EFLAGS, (fl | 1) if on else (fl & ~1))
    if ax is not None:
        w(UC_X86_REG_AX, ax)


def asciiz(seg, off):
    s, ad = b'', seg * 16 + off
    while pc.mem_read(ad, 1)[0]:
        s += bytes(pc.mem_read(ad, 1))
        ad += 1
    return s.decode('latin1')


def flags():
    return ' '.join('%02X' % sim.memr(0xC6300 + i) for i in range(16))


def compare(got, ref):
    """Compare two 640x480 P6 pictures at the PGC's 4-bit colour levels."""
    def load(fn):
        d = open(fn, 'rb').read()
        parts = d.split(maxsplit=4)
        if parts[0] != b'P6' or int(parts[1]) != 640 or int(parts[2]) != 480:
            raise SystemExit('%s: not a 640x480 P6 picture' % fn)
        return parts[4][:640 * 480 * 3]
    g, e = load(got), load(ref)
    bad = sum(1 for i in range(0, len(g), 3)
              if any((g[i + k] + 8) // 17 != (e[i + k] + 8) // 17 for k in range(3)))
    return bad


def keypress():
    """The user looks at the screen, then presses Enter."""
    H['keys'] += 1
    if H['keys'] > 1:
        return
    sim.now()
    for _ in range(2000):                   # let the board run what is queued
        if sim.memr(0xC6300) == sim.memr(0xC6301):
            break
        sim.run(CLK // 200)
    sim.run(CLK // 10)                      # and a few more frames
    say('key pressed at %.2f s; display request/ack C630C/D = %02X %02X; 300-30F %s' %
        (sim.seconds(), sim.memr(0xC630C), sim.memr(0xC630D), flags()))
    if a.out:
        sim.snap(os.path.abspath(a.out))
        H['shot'] = True
        say('saved %s_video.ppm and %s_fb.pgm' % (a.out, a.out))


def dos(ah):
    al = r(UC_X86_REG_AX) & 0xFF
    bx, cx, dx = r(UC_X86_REG_BX), r(UC_X86_REG_CX), r(UC_X86_REG_DX)
    ds, es = r(UC_X86_REG_DS), r(UC_X86_REG_ES)
    if ah == 0x30:                                  # version: DOS 5
        w(UC_X86_REG_AX, 0x0005); w(UC_X86_REG_BX, 0); w(UC_X86_REG_CX, 0)
    elif ah == 0x25:                                # set vector
        pc.mem_write(al * 4, struct.pack('<HH', dx, ds))
    elif ah == 0x35:                                # get vector
        o, s = struct.unpack('<HH', pc.mem_read(al * 4, 4))
        w(UC_X86_REG_BX, o); pc.reg_write(UC_X86_REG_ES, s)
    elif ah == 0x4A:                                # resize block
        others = [s for s in blocks if s > es]
        limit = (min(others) if others else 0xA000) - es
        if bx <= limit:
            blocks[es] = bx; carry(False)
        else:
            blocks[es] = limit; w(UC_X86_REG_BX, limit); carry(True, 8)
    elif ah == 0x48:                                # allocate
        ends = sorted((s, s + n) for s, n in blocks.items())
        found, best = None, 0
        for i, (s, e) in enumerate(ends):
            gap = (ends[i + 1][0] if i + 1 < len(ends) else 0xA000) - e
            if gap >= bx and found is None:
                found = e
            best = max(best, gap)
        if found is not None and bx:
            blocks[found] = bx; carry(False, found)
        else:
            w(UC_X86_REG_BX, best); carry(True, 8)
    elif ah == 0x49:                                # free
        blocks.pop(es, None); carry(False)
    elif ah == 0x44:                                # IOCTL: handles 0-4 are the console
        if al == 0:
            w(UC_X86_REG_DX, 0x80D3 if bx < 5 else 0x0002)
        carry(False)
    elif ah == 0x45:                                # duplicate a handle
        dups[nexth[0]] = bx
        carry(False, nexth[0]); nexth[0] += 1
    elif ah == 0x3D:                                # open
        name = asciiz(ds, dx).replace('\\', '/').split('/')[-1].upper()
        hits = [n for n in os.listdir('.') if n.upper() == name]
        if not hits:
            carry(True, 2); return
        files[nexth[0]] = open(hits[0], 'rb')
        carry(False, nexth[0]); nexth[0] += 1
    elif ah == 0x3E:                                # close
        if dups.pop(bx, None) is not None:
            carry(False); return
        f = files.pop(bx, None)
        if f:
            f.close()
        carry(False)
    elif ah == 0x3F:                                # read
        b = files[bx].read(cx) if bx in files else b''
        pc.mem_write(ds * 16 + dx, b); carry(False, len(b))
    elif ah == 0x40:                                # write
        b = bytes(pc.mem_read(ds * 16 + dx, cx))
        if bx in (1, 2) or bx in dups:
            sys.stdout.write(b.decode('latin1').replace('\r\n', '\n'))
            sys.stdout.flush()
        carry(False, cx)
    elif ah == 0x42:                                # seek
        if bx not in files:
            carry(True, 6); return
        off = (cx << 16) | dx
        files[bx].seek(off - (1 << 32) if off & 0x80000000 else off, al)
        p = files[bx].tell()
        w(UC_X86_REG_DX, p >> 16); carry(False, p & 0xFFFF)
    elif ah == 0x0B:                                # key waiting: no
        w(UC_X86_REG_AX, r(UC_X86_REG_AX) & 0xFF00)
    elif ah in (0x01, 0x06, 0x07, 0x08):            # read a key: Enter
        keypress()
        w(UC_X86_REG_AX, (r(UC_X86_REG_AX) & 0xFF00) | 13)
    elif ah == 0x4C:                                # exit
        H['exit'] = al; pc.emu_stop()
    else:                                           # (others are not needed)
        carry(True, 1)


def intr(uc_, intno, data):
    if intno == 0x21:
        dos(r(UC_X86_REG_AX) >> 8)
    elif intno == 0x20:
        H['exit'] = 0; pc.emu_stop()
    elif intno == 0x16:
        keypress(); w(UC_X86_REG_AX, 0x1C0D)
    else:
        say('unhandled INT %02X AX=%04X' % (intno, r(UC_X86_REG_AX)))


pc = Uc(UC_ARCH_X86, UC_MODE_16)
pc.mem_map(0x00000, 0xB8000)
pc.mem_map(0xC0000, 0x06000)
pc.mem_map(0xC7000, 0x100000 - 0xC7000)
pc.mmio_map(0xB8000, 0x8000, mmio_r, 0xB8000, mmio_w, 0xB8000)
pc.mmio_map(0xC6000, 0x1000, mmio_r, 0xC6000, mmio_w, 0xC6000)
pc.hook_add(UC_HOOK_INSN, port_in, None, 1, 0, UC_X86_INS_IN)
pc.hook_add(UC_HOOK_INSN, port_out, None, 1, 0, UC_X86_INS_OUT)
pc.hook_add(UC_HOOK_BLOCK, block)
pc.hook_add(UC_HOOK_INTR, intr)

# Load the EXE after a PSP and an environment
data = open(a.program, 'rb').read()
(sig, last, pages, nrel, hdrpar, minalloc, maxalloc, ss0, sp0, csum, ip0, cs0,
 reloff) = struct.unpack('<2sHHHHHHHHHHHH', data[:26])
if sig not in (b'MZ', b'ZM'):
    raise SystemExit('%s is not a DOS EXE' % a.program)
img = data[hdrpar * 16:(pages - (1 if last else 0)) * 512 + (last or 512)]
ENV, PSP = 0x0700, 0x0800
LOAD = PSP + 0x10
pc.mem_write(LOAD * 16, img)
for i in range(nrel):
    o, s = struct.unpack('<HH', data[reloff + 4 * i:reloff + 4 * i + 4])
    ad = (LOAD + s) * 16 + o
    v = struct.unpack('<H', pc.mem_read(ad, 2))[0]
    pc.mem_write(ad, struct.pack('<H', (v + LOAD) & 0xFFFF))
env = ''.join('%s=%s\0' % kv for kv in (('PATH', 'C:\\'), ('COMSPEC', 'C:\\COMMAND.COM')) +
              tuple(tuple(e.split('=', 1)) for e in a.env))
pc.mem_write(ENV * 16, env.encode() + b'\0\1\0C:\\PROGRAM.EXE\0')
tail = (' ' + ' '.join(a.args)).encode() if a.args else b''
psp = bytearray(256)
psp[0:2] = b'\xCD\x20'
psp[2:4] = struct.pack('<H', 0xA000)        # first segment after the program
psp[0x2C:0x2E] = struct.pack('<H', ENV)
psp[0x80] = len(tail)
psp[0x81:0x81 + len(tail) + 1] = tail + b'\r'
pc.mem_write(PSP * 16, bytes(psp))
blocks = {PSP: 0xA000 - PSP}                # memory blocks: segment -> paragraphs
files, nexth, dups = {}, [5], {}
pc.reg_write(UC_X86_REG_DS, PSP); pc.reg_write(UC_X86_REG_ES, PSP)
pc.reg_write(UC_X86_REG_SS, LOAD + ss0); pc.reg_write(UC_X86_REG_SP, sp0)
pc.reg_write(UC_X86_REG_CS, LOAD + cs0); pc.reg_write(UC_X86_REG_IP, ip0)

t0 = sim.cycles
SLICE = 20000
limit = t0 + int(a.seconds * CLK)
while H['exit'] is None and sim.cycles + sim.pending < limit:
    try:
        pc.emu_start(r(UC_X86_REG_CS) * 16 + r(UC_X86_REG_IP), 0x100000, count=SLICE)
    except UcError as e:
        say('PC CPU error %s at %04x:%04x' % (e, r(UC_X86_REG_CS), r(UC_X86_REG_IP)))
        break
    update_tick()
    if sim.pending > CLK // 50:             # keep the model within 20 ms
        sim.now()
sim.run(CLK // 10)                          # the board's next few frames
if H['exit'] is None:
    say('still running after %.0f simulated seconds, at %04x:%04x' %
        (sim.seconds(), r(UC_X86_REG_CS), r(UC_X86_REG_IP)))
say('exit %s after %.2f simulated seconds (%.0f s wall time); %d board accesses; '
    'C630C/D = %02X %02X; 300-30F %s' % (
        H['exit'], (sim.cycles - t0) / CLK, time.time() - t_wall, H['accesses'],
        sim.memr(0xC630C), sim.memr(0xC630D), flags()))
status = 2 if H['exit'] is None else H['exit']
if a.expect:
    if not H['shot']:
        say('no picture was saved (the program never waited for a key)')
        status = status or 3
    else:
        bad = compare(a.out + '_video.ppm', a.expect)
        say('picture vs %s: %s' % (a.expect, 'identical at 4-bit levels' if bad == 0 else
                                   '%d pixels differ' % bad))
        if bad:
            status = status or 3
sim.quit()
sys.exit(status)
