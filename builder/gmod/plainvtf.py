"""Uncompressed pictures as .vtf files, as the game's own vtex.exe makes them: a player without the Windows tools (Steam Deck) gets the same files. Pure numpy.

  vtf(tga, txt) -> bytes     tga = textures.tga's, txt = textures.vtex_txt's (both as bytes)
  make(txt_path, outdir)     <outdir>/<name>.vtf from <name>.txt and the <name>.tga beside it

What vtex does, measured on the 429 of its files in a finished build (tools/compare_textures.py compares):
- 32 bits a point (BGRA) when any point is see-through, else 24 (BGR). VTF 7.4, three parts: a DXT1 preview, the pictures, the CRC32 of the .txt and then the .tga.
- A smaller copy is made from the big picture, from the fifth copy on from the one four steps bigger. A new point is the mean of a round window six new points wide,
  weighted with sinc(d) * sinc(d / 3), d = distance in new points; colours in light (gamma 2.2), alpha as it is. Beyond the edge the picture goes round, or its last
  point goes on where "clamps" / "clampt" say so.
- "nomip" (not measured against vtex: its two flags and the file's shape are the format's own): the big picture alone.
- The preview has 16 points at the most and is always made as if the picture went round. Its blocks are the one thing that differs here: vtex has its own DXT1 coder,
  ours is arena/dxt.py. The game doesn't draw it.
"""
import os
import struct
import zlib

import numpy as np

from arena import dxt

from . import textures

PREVIEW = 16
NOMIP = 0x100
KNOWN = {textures.vtex_txt(s, t, whole): (s, t, whole) for s in (False, True) for t in (False, True) for whole in (False, True)}
_LIGHT = (np.arange(256) / 255.0) ** 2.2
_PLAIN = np.arange(256) / 255.0


def _window(rx, ry):
    """(blocks down * blocks across, ry * rx): the weights, one row for each block of points that makes a new point; a side that stays has one block"""
    def far(r):
        return (np.arange(6 * r) + 0.5) / r - 3 if r > 1 else np.zeros(1)
    d = np.hypot(far(rx)[None], far(ry)[:, None])
    k = np.where(d > 3, 0, np.sinc(d) * np.sinc(d / 3))
    ny, nx = (6 if r > 1 else 1 for r in (ry, rx))
    return (k / k.sum()).reshape(ny, ry, nx, rx).swapaxes(1, 2).reshape(ny, nx, ry * rx)


def _places(n, r, clamp):
    """the points a side needs, those beyond its ends too"""
    if r == 1:
        return np.arange(n)
    i = np.arange(-5 * r // 2, n + 5 * r // 2)
    return i.clip(0, n - 1) if clamp else i % n


def smaller(px, w, h, clamp_s=False, clamp_t=False):
    """(H, W, 3 or 4) uint8, alpha last -> (h, w, the same)"""
    H, W, n = px.shape
    rx, ry = W // w, H // h
    k = _window(rx, ry)
    ys, xs = _places(H, ry, clamp_t), _places(W, rx, clamp_s)
    out = np.empty((h, w, n), np.uint8)
    for c in range(n):
        a = (_PLAIN if c == 3 else _LIGHT)[px[..., c]][ys[:, None], xs]
        a = a.reshape(len(ys) // ry, ry, len(xs) // rx, rx).swapaxes(1, 2).reshape(len(ys) // ry, len(xs) // rx, ry * rx)
        s = sum(a[j:j + h, i:i + w] @ k[j, i] for j in range(k.shape[0]) for i in range(k.shape[1])).clip(0, 1)
        out[..., c] = np.floor((s if c == 3 else s ** (1 / 2.2)) * 255 + 0.5)
    return out


def _mean(px):
    """the mean colour in light, red first, summed point after point in 32 bits as vtex does it"""
    rgb = _LIGHT.astype(np.float32)[px[..., 2::-1].reshape(-1, 3)]
    return np.cumsum(rgb, axis=0, dtype=np.float32)[-1] / np.float32(len(rgb))


def vtf(tga, txt):
    clamp = KNOWN.get(txt.decode("ascii").replace("\r\n", "\n"))
    if clamp is None:
        raise ValueError("not our options: %r" % txt)
    *clamp, whole = clamp
    w, h = struct.unpack_from("<2H", tga, 12)
    if tga[:18] != textures.tga(w, h, b"") or len(tga) != 18 + w * h * 4 or not w or not h or w & w - 1 or h & h - 1:
        raise ValueError("not our kind of picture (%d x %d)" % (w, h))
    px = np.frombuffer(tga, np.uint8, offset=18).reshape(h, w, 4)
    see = bool((px[..., 3] < 255).any())
    if not see:
        px = px[..., :3]
    levels = [px]
    for i in range(1, 1 if whole else max(w, h).bit_length()):
        levels.append(smaller(levels[max(0, i - 4)], max(1, w >> i), max(1, h >> i), *clamp))
    pw, ph = w, h
    while max(pw, ph) > PREVIEW:
        pw, ph = max(1, pw // 2), max(1, ph // 2)
    small = smaller(px[..., :3], pw, ph)[..., ::-1]
    preview = dxt.dxt1(np.pad(small, ((0, -ph % 4), (0, -pw % 4), (0, 0)), "edge"))
    flags = dxt.NOLOD | (NOMIP if whole else 0) | (0x4 if clamp[0] else 0) | (0x8 if clamp[1] else 0) | (dxt.EIGHTBITALPHA if see else 0)
    head = struct.pack("<4s3I2HI2H4x3f4xfIBI3B4xI8x", b"VTF\0", 7, 4, 104, w, h, flags, 1, 0, *_mean(px), 1.0, dxt.FORMATS["bgra" if see else "bgr"], len(levels),
                       dxt.FORMATS["dxt1"], pw, ph, 1, 3)
    parts = struct.pack("<4sI4sI4sI", b"\x01\0\0\0", 104, b"\x30\0\0\0", 104 + len(preview), b"CRC\x02", zlib.crc32(txt + tga))
    return b"".join([head, parts, preview] + [a.tobytes() for a in reversed(levels)])


def make(txt_path, outdir):
    stem = os.path.splitext(txt_path)[0]
    with open(stem + ".tga", "rb") as f, open(txt_path, "rb") as g:
        b = vtf(f.read(), g.read())
    with open(os.path.join(outdir, os.path.basename(stem) + ".vtf"), "wb") as f:
        f.write(b)
