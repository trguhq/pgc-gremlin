# Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
#
# Shared by pgc_diag.py and pgc_dos.py: the Verilator model of pgc_core
# (pgc_sim.cpp --server, running the IBM firmware) as an ISA bus target.
# Every call is a real bus cycle on the model; `pending` holds host time not
# yet given to it, in 25 MHz clocks, and is spent before the next cycle.
#
# This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
# International License, like the rest of the Graphics Gremlin.

import os
import subprocess

CLK = 25_000_000                   # model clock
TICK = 65536 / 1193182.0           # BIOS timer tick, seconds
CLK_PER_TICK = CLK * TICK

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_SIM = os.path.join(HERE, 'pgc_build', 'obj_dir', 'Vpgc_core')
DEFAULT_FW = os.path.join(HERE, 'pgc_build', 'pgc_fw.bin')


class Sim:
    def __init__(self, sim=DEFAULT_SIM, fw=DEFAULT_FW, emu=True, turbo=False,
                 verbose=0, cmdlog=None):
        cmd = [os.path.abspath(sim), '--fw', os.path.abspath(fw), '--server'] + \
              (['--emu'] if emu else []) + (['--turbo'] if turbo else [])
        self.verbose = verbose
        self.cmdlog = open(cmdlog, 'w') if cmdlog else None
        # run in the build directory: the model loads ucode.hex and
        # pgc_font.hex from there
        self.p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  text=True, bufsize=1,
                                  cwd=os.path.dirname(os.path.dirname(os.path.abspath(sim))))
        self.pending = 0           # host time not yet given to the model (clocks)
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
            if self.verbose:
                print('  rtl:', line.rstrip())

    def _cmd(self, s):
        self.p.stdin.write(s + '\n')
        r = self._reply()
        if self.cmdlog:
            self.cmdlog.write('%s\t%s\n' % (s, r))
        return r

    def _adv(self):
        n, self.pending = self.pending, 0
        return n

    # Bus cycles: the reply also gives the model's clock count afterwards
    def _read(self, cmd):
        v, c = self._cmd(cmd).split()
        self.cycles = int(c)
        v = int(v)
        return v & 0xFF if v >= 0 else 0xFF

    def _write(self, cmd):
        self.cycles = int(self._cmd(cmd))

    def memr(self, addr):
        return self._read('r %x %x' % (addr, self._adv()))

    def memw(self, addr, val):
        self._write('w %x %x %x' % (addr, val, self._adv()))

    def ior(self, port):
        return self._read('i %x %x' % (port, self._adv()))

    def iow(self, port, val):
        self._write('o %x %x %x' % (port, val, self._adv()))

    def now(self):
        """Spend the pending host time; the model's clock count."""
        self.cycles = int(self._cmd('t %x' % self._adv()))
        return self.cycles

    def run(self, n):
        self.pending += n
        return self.now()

    def seconds(self):
        return self.cycles / CLK

    def ticks(self):
        return int(self.cycles / CLK_PER_TICK)

    def snap(self, prefix):
        """Save PREFIX_video.ppm (VGA pins) and PREFIX_fb.pgm (display memory)."""
        self._cmd('s ' + prefix)

    def boot(self, settle=0.5, say=print):
        """Wait for the firmware to finish starting up, as a PC would by the
        time it runs a program, then `settle` more seconds."""
        say('PGC firmware loaded; waiting for it to initialize')
        while self.memr(0xC63F8) != 0x03:
            self.run(1_000_000)
            if self.cycles > 200_000_000:
                raise SystemExit('firmware did not initialize')
        post = [self.memr(0xC63FB + i) for i in range(4)]
        say('PGC initialized at %.3f s, self test C63FB-E = %s' %
            (self.seconds(), ' '.join('%02X' % v for v in post)))
        self.run(int(settle * CLK))
        return post

    def quit(self):
        try:
            self._cmd('q')
        except SystemExit:
            pass
        self.p.wait()
