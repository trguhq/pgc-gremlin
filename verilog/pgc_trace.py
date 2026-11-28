#!/usr/bin/env python3
# Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
#
# Firmware tracer: runs the IBM PGC 8088 firmware on the unicorn CPU
# emulator with a deliberately minimal hardware model and logs every access
# to hardware addresses. Used to find out what the firmware needs from the
# hardware, independently of MAME.
#
#   pip install unicorn pillow   (pillow only for --png)
#   python3 pgc_trace.py pgc_roms --irq --accel --cmd 'CA ' \
#       --cmd 'CLEARS 1 COLOR 14 CIRCLE 100 ' --dumpfb fb.pgm
#
# The ROM directory must contain 6137323.u44 and 6137322.u43 (not included,
# IBM copyright).
#
# Hardware model (what the firmware is known to use):
#   00000-0FFFF ROM; 10000 state memory; 28000 2KB RAM; 30000-3FFFF register
#   strobes (logged); 3C001 read = INIT (F8000 switches from ROM image to
#   emulator RAM); 80000-F7FFF framebuffer (1KB per line); optional vblank
#   interrupt injected between slices (--irq, vector 40h).
#
# This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
# International License, like the rest of the Graphics Gremlin.

import argparse
import collections

from unicorn import (Uc, UcError, UC_ARCH_X86, UC_MODE_16, UC_HOOK_MEM_UNMAPPED,
                     UC_HOOK_MEM_READ, UC_HOOK_MEM_WRITE, UC_MEM_WRITE)
from unicorn.x86_const import (UC_X86_REG_CS, UC_X86_REG_IP, UC_X86_REG_SP,
                               UC_X86_REG_SS, UC_X86_REG_EFLAGS)

ap = argparse.ArgumentParser(description=__doc__)
ap.add_argument('romdir')
ap.add_argument('--steps', type=int, default=400, help='number of slices to run')
ap.add_argument('--slice', type=int, default=20000, help='instructions per slice')
ap.add_argument('--irq', action='store_true', help='inject a vblank interrupt after each slice')
ap.add_argument('--irqvec', type=lambda x: int(x, 0), default=0x40)
ap.add_argument('--cmd', action='append', default=[],
                help='bytes to send through the output FIFO (python escapes allowed)')
ap.add_argument('--cmd-at', type=int, default=50, help='slice at which host traffic starts')
ap.add_argument('--seq', type=int, default=300,
                help='print the first N hardware accesses after --cmd-at (or from reset if 0)')
ap.add_argument('--log-f8', action='store_true', help='also log F8000-FFFFF accesses after INIT')
ap.add_argument('--accel', action='store_true', help='model the multi-pel write modes')
ap.add_argument('--dumpfb', default=None, help='write the framebuffer as a PGM file')
ap.add_argument('--watch', type=lambda x: int(x, 0), action='append', default=[],
                help='log every access to this address (repeatable)')
ap.add_argument('--poke', action='append', default=[],
                help='host write ADDR=VAL into the communication area at --cmd-at, e.g. 0x30C=0')
ap.add_argument('--r38001', type=lambda x: int(x, 0), default=0xFF,
                help='value returned by 38001 (bit 7 = emulator jumper, bit 4 = EM0H); 0x80 enables CGA emulation')
ap.add_argument('--count-pc', type=lambda x: int(x, 0), action='append', default=[],
                help='count executions of this linear code address (repeatable)')
ap.add_argument('--mame-map', action='store_true',
                help="use MAME's memory map (INIT swaps F8000 from ROM to emulator RAM)")
a = ap.parse_args()

lo = open(a.romdir + '/6137323.u44', 'rb').read()
hi = open(a.romdir + '/6137322.u43', 'rb').read()

uc = Uc(UC_ARCH_X86, UC_MODE_16)
uc.mem_map(0x00000, 0x10000)
uc.mem_write(0, lo + hi)
uc.mem_map(0x28000, 0x1000)                  # 2KB local RAM (+ unused mirror)
if a.mame_map:
    uc.mem_map(0x80000, 0x78000)             # framebuffer, y*1024 + x
    uc.mem_map(0xF8000, 0x8000)
    uc.mem_write(0xF8000, hi)                # ROM image until INIT
else:
    # Processor card logic diagram: display memory 80000-FFFFF (512 lines of
    # 1KB), except that U43 is selected whenever A19, A9 and A8 are all 1
    # (offsets 300-3FF of every line); emulator RAM at 18000-1FFFF.
    uc.mem_map(0x80000, 0x80000)
    for line in range(512):
        base = 0x80000 + line * 1024 + 0x300
        uc.mem_write(base, bytes(hi[(base + i) & 0x7FFF] for i in range(0x100)))
    uc.mem_map(0x18000, 0x8000)

seq = []
counts = collections.Counter()
state = {'accel': 0, 'init': False, 'stateparam': [0] * 16, 'regs': {}}


def cur():
    return (uc.reg_read(UC_X86_REG_CS), uc.reg_read(UC_X86_REG_IP))


def log(kind, addr, val):
    cs, ip = cur()
    counts[(kind, addr)] += 1
    if len(seq) < a.seq:
        seq.append('%04x:%04x %-4s %05x %s' % (cs, ip, kind, addr, '' if val is None else '%02x' % val))


def hw_read(uc_, off, size, base):
    addr = base + off
    v = 0xFF
    if 0x10000 <= addr < 0x10020:
        v = state['stateparam'][(addr - 0x10000) >> 1]
    elif addr == 0x38001:
        v = a.r38001
    elif addr in (0x3C000, 0x3C001):
        if not state['init']:
            state['init'] = True
            if a.mame_map:
                uc.mem_write(0xF8000, bytes(0x8000))   # MAME: emulator RAM replaces ROM image
        v = 0
    log('R%d' % size, addr, None)
    return v | (v << 8) if size == 2 else v


def hw_write(uc_, off, size, val, base):
    addr = base + off
    if 0x10000 <= addr < 0x10020:
        state['stateparam'][(addr - 0x10000) >> 1] = val & 0xFF
    if 0x32020 <= addr < 0x32040:
        state['accel'] = (addr - 0x32020) >> 1
    state['regs'][addr] = val
    log('W%d' % size, addr, val & 0xFF)


for base, size in [(0x10000, 0x1000), (0x30000, 0x10000)] + ([(0x18000, 0x1000)] if a.mame_map else []):
    uc.mmio_map(base, size, hw_read, base, hw_write, base)


def unmapped(uc_, access, addr, size, value, data):
    cs, ip = cur()
    print('UNMAPPED access %d at %05x size %d val %x from %04x:%04x' % (access, addr, size, value, cs, ip))
    return False


uc.hook_add(UC_HOOK_MEM_UNMAPPED, unmapped)


def vram_any(uc_, access, addr, size, value, data):
    # Self-check: the FPGA stores only x < 640 of each 1KB line.
    off = addr - 0x80000
    if (off % 1024) >= 0x300 and not a.mame_map:
        counts[('ROMALIAS', 1 if access == UC_MEM_WRITE else 0)] += 1
        return
    if (off % 1024) + size > 640:
        counts[('X>=640', 0)] += 1
        if counts[('X>=640', 0)] <= 12:
            cs, ip = cur()
            print('framebuffer x>=640 %s at %05x from %04x:%04x' %
                  ('W' if access == UC_MEM_WRITE else 'R', addr, cs, ip))


VRAM_END = 0xF7FFF if a.mame_map else 0xFFFFF
uc.hook_add(UC_HOOK_MEM_WRITE, vram_any, begin=0x80000, end=VRAM_END)
uc.hook_add(UC_HOOK_MEM_READ, vram_any, begin=0x80000, end=VRAM_END)


def vram_w(uc_, access, addr, size, value, data):
    counts[('VRAMW', state['accel'])] += 1
    if a.accel and state['accel'] and size == 1:
        off = addr - 0x80000
        m = state['accel']
        d = bytes([value & 0xFF])

        def fill(s, e):
            if e > s:
                uc.mem_write(0x80000 + s, d * (e - s))
        if m == 1:
            fill(off, off + 4)
        elif m == 2:
            fill(off & ~3, off + 1)
        elif m == 3:
            fill(off, (off + 4) & ~3)
        elif m == 5:
            fill(off, off + 20)
        elif m == 9:
            fill(off - ((off % 1024) % 20), (off + 4) & ~3)
        elif m == 13:
            fill(off, (off + 20) - ((off % 1024) + 20) % 20)


uc.hook_add(UC_HOOK_MEM_WRITE, vram_w, begin=0x80000, end=VRAM_END)

if a.log_f8:
    def f8_w(uc_, access, addr, size, value, data):
        if state['init']:
            log('F8W%d' % size, addr, value & 0xFF)

    def f8_r(uc_, access, addr, size, value, data):
        if state['init']:
            log('F8R%d' % size, addr, None)
    uc.hook_add(UC_HOOK_MEM_WRITE, f8_w, begin=0xF8000, end=0xFFFFF)
    uc.hook_add(UC_HOOK_MEM_READ, f8_r, begin=0xF8000, end=0xFFFFF)

def watch(uc_, access, addr, size, value, data):
    for w in a.watch:
        if addr <= w < addr + size:
            cs, ip = cur()
            print('watch %05x %s size %d %s from %04x:%04x' % (
                w, 'W' if access == UC_MEM_WRITE else 'R', size,
                ('val %x' % value) if access == UC_MEM_WRITE else '', cs, ip))


if a.watch:
    uc.hook_add(UC_HOOK_MEM_WRITE, watch)
    uc.hook_add(UC_HOOK_MEM_READ, watch)

from unicorn import UC_HOOK_CODE
for pc in a.count_pc:
    def _cnt(uc_, addr, size, data):
        counts[('PC', data)] += 1
    uc.hook_add(UC_HOOK_CODE, _cnt, pc, begin=pc, end=pc)

# Reset: CS:IP = F000:FFF0 -> ROM alias at FFFF0
uc.reg_write(UC_X86_REG_CS, 0xF000)
ip = 0xFFF0
host = bytearray()
for c in a.cmd:
    host += c.encode('latin1').decode('unicode_escape').encode('latin1')


def comm(o):
    return uc.mem_read(0x28000 + o, 1)[0]


for step in range(a.steps):
    cs = uc.reg_read(UC_X86_REG_CS)
    try:
        uc.emu_start(cs * 16 + ip, 0xFFFFFF, count=a.slice)
    except UcError as e:
        cs, ipx = cur()
        print('STOP %s at %04x:%04x' % (e, cs, ipx))
        break
    cs, ip = cur()
    if step == a.cmd_at and a.seq:
        seq.clear()
    if step == a.cmd_at:
        for pk in a.poke:
            k, v = pk.split('=')
            uc.mem_write(0x28000 + (int(k, 0) & 0x3FF), bytes([int(v, 0) & 0xFF]))
    # Host: push command bytes into the output FIFO (C6000, wp C6300, rp C6301)
    if step >= a.cmd_at and host:
        wp, rp = comm(0x300), comm(0x301)
        while host and ((wp + 1) & 0xFF) != rp:
            uc.mem_write(0x28000 + wp, bytes([host.pop(0)]))
            wp = (wp + 1) & 0xFF
        uc.mem_write(0x28300, bytes([wp]))
    if a.irq:
        fl = uc.reg_read(UC_X86_REG_EFLAGS)
        if fl & 0x200:
            sp = uc.reg_read(UC_X86_REG_SP)
            ss = uc.reg_read(UC_X86_REG_SS)
            for w in (fl, cs, ip):
                sp = (sp - 2) & 0xFFFF
                uc.mem_write(ss * 16 + sp, w.to_bytes(2, 'little'))
            uc.reg_write(UC_X86_REG_SP, sp)
            uc.reg_write(UC_X86_REG_EFLAGS, fl & ~0x300)
            vec = uc.mem_read(a.irqvec * 4, 4)
            ip = int.from_bytes(vec[0:2], 'little')
            cs = int.from_bytes(vec[2:4], 'little')
            uc.reg_write(UC_X86_REG_CS, cs)
            counts[('IRQ', a.irqvec)] += 1

cs, ip = cur()
print('final %04x:%04x  init=%s accel=%d' % (cs, ip, state['init'], state['accel']))
print('C63F8..C63FF (version, self test):', bytes(uc.mem_read(0x283F8, 8)).hex(' '))
print('C6300..C630F (FIFO pointers, flags):', bytes(uc.mem_read(0x28300, 16)).hex(' '))
print('input FIFO C6100:', bytes(uc.mem_read(0x28100, 32)).hex(' '))
print('error FIFO C6200:', bytes(uc.mem_read(0x28200, 32)).hex(' '))
print('state memory:', ' '.join('%02x' % x for x in state['stateparam']))
print('--- hardware accesses in order')
print('\n'.join(seq))
print('--- access counts')
for k, v in sorted(counts.items(), key=lambda kv: (kv[0][0], kv[0][1])):
    print('%-6s %05x %d' % (k[0], k[1], v))
print('--- last values written')
for k in sorted(state['regs']):
    print('%05x = %04x' % (k, state['regs'][k]))
if a.dumpfb:
    fb = uc.mem_read(0x80000, 0x78000)
    with open(a.dumpfb, 'wb') as f:
        f.write(b'P5 640 480 255\n')
        for y in range(480):
            f.write(bytes(fb[y * 1024:y * 1024 + 640]))
