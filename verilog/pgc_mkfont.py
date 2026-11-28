#!/usr/bin/env python3
# Graphics Gremlin - IBM Professional Graphics Controller (PGC) port
#
# Build pgc_font.hex, the 8x16 character generator of the PGC's CGA emulator
# (256 characters x 16 lines, one byte per line, MSB = leftmost dot,
# 1 = foreground), for $readmemh in pgc_video.v.
#
# Source, in order of preference:
#   1. the IBM ROM 6137560 (U25, 4KB), which is IBM copyright and therefore
#      not in this repository (put it in pgc_roms/);
#   2. a fallback made by doubling every line of the 8x8 CGA font that the
#      original Graphics Gremlin already uses (cga.hex, second 2KB).
#
# This work is licensed under the Creative Commons Attribution-ShareAlike 4.0
# International License, like the rest of the Graphics Gremlin.

import argparse
import os
import sys

ap = argparse.ArgumentParser(description=__doc__)
ap.add_argument('--u25', help='IBM 6137560 character ROM image (4096 bytes)')
ap.add_argument('--cga', default='cga.hex', help='Graphics Gremlin CGA font (hex)')
ap.add_argument('-o', '--out', required=True)
a = ap.parse_args()

font = None
if a.u25 and os.path.exists(a.u25):
    data = open(a.u25, 'rb').read()
    if len(data) != 4096:
        sys.exit('%s: expected 4096 bytes, got %d' % (a.u25, len(data)))
    font = data
    print('pgc_mkfont: using IBM character ROM %s' % a.u25)
else:
    cga = [int(x, 16) for x in open(a.cga).read().split()]
    if len(cga) != 4096:
        sys.exit('%s: expected 4096 bytes, got %d' % (a.cga, len(cga)))
    normal = cga[0x800:0x1000]               # 256 x 8 lines
    font = bytes(normal[c * 8 + r // 2] for c in range(256) for r in range(16))
    print('pgc_mkfont: IBM ROM 6137560 not found, using line-doubled %s' % a.cga)

with open(a.out, 'w') as f:
    for b in font:
        f.write('%02x\n' % b)
