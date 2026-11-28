#!/usr/bin/env python3
# Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
#
# Co-simulation of the IBM PC diagnostics' PGC test against the RTL.
#
# The PGC test module of the IBM diagnostics (US1PGC.DGS on the Diagnostics
# 2.08 diskette that came with the PGC, DIAG208.IMG at
# archive.org/details/ibm_pgc_disks) runs on the unicorn CPU emulator as the
# host PC. Every host access to the PGC
# (C6000-C67FF, B8000-BFFFF, ports 3D0-3DF) is a real ISA bus cycle on the
# Verilator model of pgc_core (pgc_sim.cpp --server), which runs the IBM
# PGC firmware. Host time advances the RTL by roughly what a 4.77 MHz 8088
# would take, and the BIOS tick count (INT 1Ah) comes from simulated time,
# so the module's timeouts behave as on a real PC.
#
# The module and the firmware are IBM copyright and are not in this
# repository: give the module file or the disk image it is on.
#
#   make -f pgc.mk sim pgc_build/pgc_fw.bin
#   python3 pgc_diag.py --img DIAG208.IMG            # or --dgs US1PGC.DGS
#
# Needs the unicorn Python package (pip install unicorn).
#
# What the module does (from its code): detection (comm RAM at C6000, the
# CGA emulator through C63D4 / port 3D4), then
#   533h  halt the PGC (C63FF=50h), local RAM address/data lines, restart
#         (C63FF=A0h), self-test result C63FB=A5h, idle-loop check
#   3A8h  local RAM patterns, 6845 registers through 3D4/3D5, restart
#   60Bh  power-on self test results C63FC-C63FE
#   and up to six tests from a table; three of them upload an 8088 program
#   into the PGC's local RAM through the command FIFO and read its result
#   from C630A:
#   34Fh  vertical interrupt and timing (hsync and frame counts)
#   35Bh  look-up table write/read
#   368h  display memory, write modes, nibble enables
#   39Ch  CGA emulator RAM at B8000 and its bank switch (C630E/C630F)
#   3A0h  high-function display test (drawings sent as commands, for an
#         operator to look at)
#   3A4h  CGA emulator display test (drawn through the framework's screen
#         services, which are stubbed here)
#
# The module returns AL = 0 when every test passed, else an error code.
#
# This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
# International License, like the rest of the Graphics Gremlin.

import argparse
import os
import struct
import subprocess
import sys
import time

from unicorn import (Uc, UcError, UC_ARCH_X86, UC_MODE_16, UC_HOOK_BLOCK, UC_HOOK_CODE,
                     UC_HOOK_INTR, UC_HOOK_INSN, UC_HOOK_MEM_UNMAPPED)
from unicorn.x86_const import (UC_X86_REG_AX, UC_X86_REG_BX, UC_X86_REG_CX, UC_X86_REG_DX,
                               UC_X86_REG_SI, UC_X86_REG_DI, UC_X86_REG_CS, UC_X86_REG_DS,
                               UC_X86_REG_ES, UC_X86_REG_SS, UC_X86_REG_SP, UC_X86_REG_IP,
                               UC_X86_REG_EFLAGS, UC_X86_INS_IN, UC_X86_INS_OUT)

HERE = os.path.dirname(os.path.abspath(__file__))

ap = argparse.ArgumentParser(description='Run the IBM PGC diagnostic against the RTL')
src = ap.add_mutually_exclusive_group(required=True)
src.add_argument('--dgs', help='US1PGC.DGS module file')
src.add_argument('--img', help='diagnostics disk image (FAT12) holding US1PGC.DGS')
ap.add_argument('--sim', default=os.path.join(HERE, 'pgc_build', 'obj_dir', 'Vpgc_core'))
ap.add_argument('--fw', default=os.path.join(HERE, 'pgc_build', 'pgc_fw.bin'))
ap.add_argument('--no-emu', action='store_true', help='CGA emulator jumper off')
ap.add_argument('--turbo', action='store_true',
                help='overclocked 8088 (switch 2 closed); the timing test then fails with 0Eh')
ap.add_argument('--skip', action='append', default=[],
                help='leave out a table test (34F, 35B, 368, 39C, 3A0, 3A4), repeatable;'
                     ' e.g. --turbo --skip 34F to run the rest at the overclocked speed')
ap.add_argument('--clocks-per-byte', type=int, default=42,
                help='RTL clocks (25 MHz) per host code byte executed (8088 timing estimate)')
ap.add_argument('--boot-settle', type=float, default=0.5,
                help='seconds of PGC time after its firmware finished initializing')
ap.add_argument('--verbose', '-v', action='count', default=0)
ap.add_argument('--snap', default=None, help='save the PGC video output at the end (prefix)')
ap.add_argument('--log-cmds', default=None, help='record the simulator command stream to this file')
a = ap.parse_args()

CLK = 25_000_000
TICK = 65536 / 1193182.0          # BIOS timer tick, seconds
CLK_PER_TICK = CLK * TICK


def fat12_file(img, name):
    """Read one root-directory file from a FAT12 disk image."""
    d = open(img, 'rb').read()
    bps, spc, rsv, nfat, nroot = struct.unpack_from('<HBHBH', d, 11)
    spf = struct.unpack_from('<H', d, 22)[0]
    fat = d[rsv * bps:(rsv + spf) * bps]
    root = (rsv + nfat * spf) * bps
    data = root + nroot * 32
    base, _, ext = name.upper().partition('.')
    key = (base.ljust(8) + ext.ljust(3)).encode()
    for i in range(nroot):
        e = d[root + i * 32: root + i * 32 + 32]
        if e[0] in (0, 0xE5):
            continue
        if e[:11] == key:
            clus = struct.unpack_from('<H', e, 26)[0]
            size = struct.unpack_from('<I', e, 28)[0]
            out = bytearray()
            while 2 <= clus < 0xFF8:
                off = data + (clus - 2) * spc * bps
                out += d[off:off + spc * bps]
                v = struct.unpack_from('<H', fat, clus * 3 // 2)[0]
                clus = (v >> 4) if clus & 1 else (v & 0xFFF)
            return bytes(out[:size])
    raise SystemExit('%s not found in %s' % (name, img))


dgs = open(a.dgs, 'rb').read() if a.dgs else fat12_file(a.img, 'US1PGC.DGS')
if dgs[3:40].find(b'PROFESSIONAL GRAPHICS') < 0:
    raise SystemExit('this does not look like the PGC diagnostic module')


# ---------------------------------------------------------------- RTL
class Sim:
    def __init__(self):
        cmd = [os.path.abspath(a.sim), '--fw', os.path.abspath(a.fw), '--server'] + \
              ([] if a.no_emu else ['--emu']) + (['--turbo'] if a.turbo else [])
        # run in the build directory: the model loads ucode.hex and
        # pgc_font.hex from there
        self.p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  text=True, bufsize=1,
                                  cwd=os.path.dirname(os.path.dirname(os.path.abspath(a.sim))))
        self.pending = 0           # host time not yet given to the RTL (clocks)
        self.cycles = 0
        r = self._reply()
        self.cycles = int(r.split()[1])

    def _reply(self):
        while True:
            line = self.p.stdout.readline()
            if not line:
                raise SystemExit('simulator exited')
            if line.startswith('='):
                return line[1:].strip()
            if a.verbose:
                print('  rtl:', line.rstrip())

    def _cmd(self, s):
        self.p.stdin.write(s + '\n')
        r = self._reply()
        if cmdlog:
            cmdlog.write('%s\t%s\n' % (s, r))
        return r

    def _adv(self):
        n, self.pending = self.pending, 0
        return n

    def memr(self, addr):
        v = int(self._cmd('r %x %x' % (addr, self._adv())))
        return v & 0xFF if v >= 0 else 0xFF

    def memw(self, addr, val):
        self._cmd('w %x %x %x' % (addr, val, self._adv()))

    def ior(self, port):
        v = int(self._cmd('i %x %x' % (port, self._adv())))
        return v & 0xFF if v >= 0 else 0xFF

    def iow(self, port, val):
        self._cmd('o %x %x %x' % (port, val, self._adv()))

    def now(self):
        self.cycles = int(self._cmd('t %x' % self._adv()))
        return self.cycles

    def run(self, n):
        self.pending += n
        return self.now()

    def snap(self, prefix):
        self._cmd('s ' + prefix)

    def quit(self):
        try:
            self._cmd('q')
        except SystemExit:
            pass
        self.p.wait()


cmdlog = open(a.log_cmds, 'w') if a.log_cmds else None
sim = Sim()
t_wall = time.time()
print('PGC firmware loaded; waiting for it to initialize')
while sim.memr(0xC63F8) != 0x03:
    sim.run(1_000_000)
    if sim.cycles > 200_000_000:
        raise SystemExit('firmware did not initialize')
post = [sim.memr(0xC63FB + i) for i in range(4)]
print('PGC initialized at %.3f s, self test C63FB-E = %s' %
      (sim.cycles / CLK, ' '.join('%02X' % v for v in post)))
sim.run(int(a.boot_settle * CLK))

# ---------------------------------------------------------------- host PC
SEG = 0x1000                       # where the module is loaded (offset 0)
RET_SEG, RET_OFF = 0x0050, 0x0000  # far return lands here and stops
uc = Uc(UC_ARCH_X86, UC_MODE_16)
uc.mem_map(0x00000, 0xB8000)
uc.mem_map(0xC0000, 0x06000)
uc.mem_map(0xC7000, 0x39000)
uc.mem_write(SEG * 16, dgs)
uc.mem_write(RET_SEG * 16 + RET_OFF, b'\xF4')
uc.mem_write(0xFFFFE, b'\xFE')     # machine ID: PC XT


FLAGS = (0x300, 0x301, 0x306, 0x309, 0x30A, 0x30E, 0x30F, 0x3FB, 0x3FF)
last_flag = {}


def mmio_r(uc_, off, size, base):
    v = 0
    for i in range(size):
        addr = base + off + i
        b = sim.memr(addr)
        v |= b << (8 * i)
        if a.verbose and base == 0xC6000 and (addr & 0x3FF) in FLAGS and last_flag.get(addr) != b:
            last_flag[addr] = b
            print('  [%8.3f s] host reads  %05X = %02X' % (sim.cycles / CLK, addr, b))
    if a.verbose > 1:
        print('    rd %05X = %0*X' % (base + off, size * 2, v))
    return v


def mmio_w(uc_, off, size, val, base):
    for i in range(size):
        b = (val >> (8 * i)) & 0xFF
        addr = base + off + i
        if a.verbose > 1 or (a.verbose and base == 0xC6000 and (addr & 0x3FF) in FLAGS):
            print('  [%8.3f s] host writes %05X = %02X' % (sim.cycles / CLK, addr, b))
        sim.memw(addr, b)


uc.mmio_map(0xC6000, 0x1000, mmio_r, 0xC6000, mmio_w, 0xC6000)
uc.mmio_map(0xB8000, 0x8000, mmio_r, 0xB8000, mmio_w, 0xB8000)


def port_in(uc_, port, size, data):
    v = 0
    for i in range(size):
        p = port + i
        if 0x3D0 <= p <= 0x3DF:
            b = sim.ior(p)
        else:
            b = 0xFF                   # nothing else is on this bus
        v |= b << (8 * i)
    if a.verbose > 1:
        print('    in  %03X = %X' % (port, v))
    return v


def port_out(uc_, port, size, val, data):
    for i in range(size):
        p = port + i
        if 0x3D0 <= p <= 0x3DF:
            sim.iow(p, (val >> (8 * i)) & 0xFF)
    if a.verbose > 1:
        print('    out %03X = %X' % (port, val))


uc.hook_add(UC_HOOK_INSN, port_in, None, 1, 0, UC_X86_INS_IN)
uc.hook_add(UC_HOOK_INSN, port_out, None, 1, 0, UC_X86_INS_OUT)


def block(uc_, addr, size, data):
    sim.pending += size * a.clocks_per_byte


uc.hook_add(UC_HOOK_BLOCK, block)

int_counts = {}


def ds_string(off, maxlen=80):
    ds = uc.reg_read(UC_X86_REG_DS)
    raw = bytes(uc.mem_read(ds * 16 + off, maxlen))
    return ''.join(chr(c) if 32 <= c < 127 else '.' for c in raw)


def intr(uc_, intno, data):
    ax = uc.reg_read(UC_X86_REG_AX)
    int_counts[intno] = int_counts.get(intno, 0) + 1
    if intno == 0x1A and (ax >> 8) == 0:
        sim.pending += 500             # BIOS call overhead
        t = int(sim.now() / CLK_PER_TICK)
        uc.reg_write(UC_X86_REG_CX, (t >> 16) & 0xFFFF)
        uc.reg_write(UC_X86_REG_DX, t & 0xFFFF)
        uc.reg_write(UC_X86_REG_AX, ax & 0xFF00)
        return
    if a.verbose and intno != 0x1A:
        bx = uc.reg_read(UC_X86_REG_BX)
        extra = ''
        if intno == 0x82:
            extra = ' "%s"' % ds_string(bx, 40)
        print('  [%8.3f s] INT %02Xh AX=%04X BX=%04X%s' % (sim.cycles / CLK, intno, ax, bx, extra))
    # Diagnostics framework services (INT 80h-94h: display, keyboard,
    # error logging): nothing to do for the automatic tests.


uc.hook_add(UC_HOOK_INTR, intr)

# Trace the module's test routines
TESTS = {
    0x162: 'detect', 0x21B: 'detect adapter at C6000', 0x533: 'test 533h: halt, address/data lines, restart',
    0x3A8: 'test 3A8h: local RAM patterns, 6845 registers', 0x60B: 'test 60Bh: power-on self test results',
    0x34F: 'test 34Fh: interrupt and timing (PGC program)', 0x35B: 'test 35Bh: LUT (PGC program)',
    0x368: 'test 368h: display memory (PGC program)', 0x39C: 'test 39Ch: emulator RAM and bank switch',
    0x3A0: 'test 3A0h (interactive)', 0x3A4: 'test 3A4h (interactive)',
}
# instruction after each test call in the module's dispatcher, AL = result
AFTER = {0x104: '533h', 0x10C: '3A8h', 0x114: '60Bh', 0x129: 'table test'}
results = []


def code(uc_, addr, size, data):
    off = addr - SEG * 16
    if off in TESTS:
        print('[%8.3f s] %s' % (sim.cycles / CLK, TESTS[off]))
    if off in AFTER:
        al = uc.reg_read(UC_X86_REG_AX) & 0xFF
        results.append((AFTER[off], al))
        print('[%8.3f s]   -> %s' % (sim.cycles / CLK, 'pass' if al == 0 else 'ERROR %02Xh' % al))


for off in list(TESTS) + list(AFTER):
    uc.hook_add(UC_HOOK_CODE, code, None, SEG * 16 + off, SEG * 16 + off)

# --skip: the dispatcher at 116h loads the table-test mask from [6Fh]
# (bit n = n-th entry of the table at 79h); clear the skipped bits there.
TABLE = ['34F', '35B', '368', '39C', '3A0', '3A4']
skip_mask = 0
for t in a.skip:
    t = t.upper().rstrip('H')
    if t not in TABLE:
        raise SystemExit('--skip: unknown test %s (one of %s)' % (t, ', '.join(TABLE)))
    skip_mask |= 1 << TABLE.index(t)


def skip_tests(uc_, addr, size, data):
    ds = uc.reg_read(UC_X86_REG_DS)
    m = struct.unpack('<H', uc.mem_read(ds * 16 + 0x6F, 2))[0]
    uc.mem_write(ds * 16 + 0x6F, struct.pack('<H', m & ~skip_mask))
    print('[%8.3f s] table tests mask %02Xh, skipping %s' %
          (sim.cycles / CLK, m & ~skip_mask, ', '.join(a.skip)))


if skip_mask:
    uc.hook_add(UC_HOOK_CODE, skip_tests, None, SEG * 16 + 0x116, SEG * 16 + 0x116)


def unmapped(uc_, access, addr, size, value, data):
    print('unmapped access at %05X' % addr)
    return False


uc.hook_add(UC_HOOK_MEM_UNMAPPED, unmapped)

# Far call to the module entry (offset 4Fh) with AH = 1 (run the tests,
# no operator interaction), AL = 0
SS, SP = 0x9000, 0xFFF0
uc.reg_write(UC_X86_REG_SS, SS)
sp = SP - 4
uc.mem_write(SS * 16 + sp, struct.pack('<HH', RET_OFF, RET_SEG))
uc.reg_write(UC_X86_REG_SP, sp)
for r in (UC_X86_REG_CS, UC_X86_REG_DS, UC_X86_REG_ES):
    uc.reg_write(r, SEG)
uc.reg_write(UC_X86_REG_AX, 0x0100)
uc.reg_write(UC_X86_REG_EFLAGS, 0x0202)
print('[%8.3f s] calling the module (AH=1)' % (sim.cycles / CLK))
try:
    uc.emu_start(SEG * 16 + 0x4F, RET_SEG * 16 + RET_OFF)
except UcError as e:
    cs, ip = uc.reg_read(UC_X86_REG_CS), uc.reg_read(UC_X86_REG_IP)
    print('host CPU error %s at %04X:%04X' % (e, cs, ip))
    sim.quit()
    sys.exit(2)

ax = uc.reg_read(UC_X86_REG_AX)
bx = uc.reg_read(UC_X86_REG_BX)
err = ax & 0x7F
print('[%8.3f s] module returned AX=%04X BX=%04X (%.0f s wall time)' %
      (sim.cycles / CLK, ax, bx, time.time() - t_wall))
if a.snap:
    sim.snap(a.snap)
sim.quit()
print('RESULT: IBM PGC diagnostic %s' % ('PASS' if err == 0 else 'FAIL, error %02Xh' % err))
sys.exit(0 if err == 0 else 1)
