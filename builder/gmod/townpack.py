"""The numbers of Twilight Town's pictures, packed: <out>/data_static/kh2sora/town/<area>.dat, each player's own build. Written by towndata.py, read by core/townpack.lua (the layout is there).

  pack(key, sum, parts, columns) -> bytes     parts = [[[the list's number, [numbers]], ..], ..] as towndata.py _cut has them; columns = {a list's number: how many numbers a row of it has}, 9
                                              for all others. ValueError / TypeError: something in there is no whole number, or too large: the table is written as text then
  unpack(bytes) -> key, sum, parts            what was packed (tests, tools/town/unpack.py)
  blocks(bytes) -> [the unpacked bytes of each part]
As text the 32 areas took 82 MB, so 6 MB (DATA, 2026-12-25). A row of a list is a corner, and most corners come several times: LZMA finds them. The blocks are fxpack.py gmod_lzma's, the form
util.Decompress has read in the game since the Drive effects.
"""
import struct

import numpy as np

from . import fxpack

MAGIC, PARTS, WIDE, COLUMNS = b"KTP1", 200, 6, 9


def _hash(b):
    """core/genload.lua GenLoad.hash: FNV-1a, 32 bits"""
    h = 0x811C9DC5
    for x in b:
        h = (h ^ x) * 16777619 & 0xFFFFFFFF
    return b"%08x" % h


def _rows(number, v, columns):
    if any(type(x) is not int for x in v):
        raise TypeError("a number that is not whole in list %d" % number)
    if len(v) % columns or not 0 <= number < 65536:
        raise ValueError("list %d: %d numbers in rows of %d" % (number, len(v), columns))
    a, wide = np.array(v, np.int64).reshape(-1, columns), []
    for c in a.T:
        w = next((w for w in range(1, WIDE + 1) if not len(c) or -(1 << 8 * w - 1) <= c.min() and c.max() < 1 << 8 * w - 1), None)
        if w is None:
            raise ValueError("a number too large in list %d" % number)
        wide.append(w)
    cells = [(c + (1 << 8 * w - 1))[:, None] >> 8 * np.arange(w) & 255 for c, w in zip(a.T, wide)]
    return struct.pack("<HBI", number, columns, len(a)) + bytes(wide) + np.concatenate(cells, 1).astype(np.uint8).tobytes()


def pack(key, sum_, parts, columns):
    if len(parts) > PARTS:
        raise ValueError("%d parts" % len(parts))
    raw = [b"".join(_rows(n, v, columns.get(n, COLUMNS)) for n, v in p) for p in parts]
    packed = [fxpack.gmod_lzma(b) for b in raw]
    head = MAGIC + b"".join(struct.pack("B", len(s)) + s.encode("ascii") for s in (key, sum_)) + struct.pack("<H", len(parts))
    out = head + b"".join(struct.pack("<2I", len(p), len(r)) + _hash(p) for p, r in zip(packed, raw)) + b"".join(packed)
    if unpack(out) != (key, sum_, parts):      # (whatever went wrong: text is never wrong)
        raise ValueError("it does not come back as it was")
    return out


def _open(b):
    if b[:4] != MAGIC:
        raise ValueError("another kind of file")
    at, names = 4, []
    for _ in range(2):
        names.append(b[at + 1:at + 1 + b[at]].decode("ascii"))
        at += 1 + b[at]
    n, = struct.unpack_from("<H", b, at)
    at += 2
    p, out = at + 16 * n, []
    for k in range(n):
        size, long, mark = struct.unpack_from("<2I8s", b, at + 16 * k)
        block = b[p:p + size]
        if _hash(block) != mark:
            raise ValueError("part %d is damaged" % (k + 1))
        raw = fxpack.gmod_unlzma(block)
        if len(raw) != long:
            raise ValueError("part %d is damaged" % (k + 1))
        out.append(raw)
        p += size
    if p != len(b):
        raise ValueError("cut short")
    return names, out


def blocks(b):
    return _open(b)[1]


def unpack(b):
    (key, sum_), raw = _open(b)
    parts = []
    for r in raw:
        at, p = 0, []
        while at < len(r):
            number, columns, n = struct.unpack_from("<HBI", r, at)
            wide = r[at + 7:at + 7 + columns]
            at += 7 + columns
            cells, x = np.frombuffer(r, np.uint8, n * sum(wide), at).reshape(n, sum(wide)).astype(np.int64), 0
            a = np.zeros((n, columns), np.int64)
            for c, w in enumerate(wide):
                a[:, c] = (cells[:, x:x + w] << 8 * np.arange(w)).sum(1) - (1 << 8 * w - 1)
                x += w
            p.append([number, a.reshape(-1).tolist()])
            at += n * sum(wide)
        parts.append(p)
    return key, sum_, parts
