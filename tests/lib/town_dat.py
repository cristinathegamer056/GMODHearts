"""tests/lib/town_dat.lua's half: town_dat.py <key>.dat -> stdout: for each part u32 bytes packed, u32 unpacked, the packed block, the unpacked one (the game's util.Decompress)."""
import os
import struct
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "builder"))
from gmod import fxpack  # noqa: E402

b = open(sys.argv[1], "rb").read()
at = 4
for _ in range(2):
    at += 1 + b[at]
n, = struct.unpack_from("<H", b, at)
at += 2
p = at + 16 * n
for i in range(n):
    size, = struct.unpack_from("<I", b, at + 16 * i)
    block = b[p:p + size]
    raw = fxpack.gmod_unlzma(block)
    sys.stdout.buffer.write(struct.pack("<2I", len(block), len(raw)) + block + raw)
    p += size
