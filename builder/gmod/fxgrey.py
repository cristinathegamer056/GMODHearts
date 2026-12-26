"""Grey copies of the pictures of Sora's effects, for Timeless River's clothes (addon .. core/fxgrey.lua says why each has weights of its own).

  build(out, boss_packs, log) -> how many     after fxdata.build, only in a convert with that costume
      <out>/materials/kh2sora/fx/<tex>_g.vtf   the same file with grey = KH2's 0.299 r + 0.596 g + 0.211 b (EXE), divided by their sum 1.106 so that white fits;
                                               every size, alpha as it was
      <out>/lua/kh2sora/gen/fxgrey.lua         { v = 1, tex = { <tex> = { r, g, b } } }: the weights for the corner colours. With T = the picture's mean colour
                                               (by alpha): w * T / sum(w * T) * 1.106, so grey copy x corner = the grey of picture x corner
  clear(out)                                  an earlier convert's
Which pictures: those of gen/fx.lua, gen/fxdrive.lua and every pack but the bosses'.
"""
import os
import re
import struct

import numpy as np

from . import fxpack

W = np.array([0.299, 0.596, 0.211])
BYTES = {12: 4, 3: 3}   # VTF BGRA8888, BGR888: what the effects' pictures are (fxdata.py: not compressed)
NONE = 0xFFFFFFFF


def _dirs(out):
    return os.path.join(out, "materials", "kh2sora", "fx"), os.path.join(out, "lua", "kh2sora", "gen"), os.path.join(out, "data_static", "kh2sora", "fx")


def clear(out):
    mat, gen, _ = _dirs(out)
    for fn in os.listdir(mat) if os.path.isdir(mat) else ():
        if fn.endswith("_g.vtf"):
            os.remove(os.path.join(mat, fn))
    if os.path.isfile(os.path.join(gen, "fxgrey.lua")):
        os.remove(os.path.join(gen, "fxgrey.lua"))


def _levels(b):
    """[(offset, w, h)], biggest first, and bytes a texel. The pictures lie at the file's end, smallest first"""
    if b[:4] != b"VTF\0":
        raise ValueError("no VTF")
    w, h, _flags, frames = struct.unpack_from("<HHIH", b, 16)
    fmt, mips = struct.unpack_from("<I", b, 52)[0], b[56]
    if fmt not in BYTES or frames != 1:
        raise ValueError(f"format {fmt}, {frames} frames")
    out, end = [], len(b)
    for i in range(mips):
        mw, mh = max(1, w >> i), max(1, h >> i)
        end -= mw * mh * BYTES[fmt]
        out.append((end, mw, mh))
    if end < struct.unpack_from("<I", b, 12)[0]:
        raise ValueError("too short")
    return out, BYTES[fmt]


def pixels(b):
    """every size, biggest first: (h, w, 4) RGBA"""
    levels, n = _levels(b)
    out = []
    for off, w, h in levels:
        a = np.frombuffer(b, np.uint8, w * h * n, off).reshape(h, w, n)
        out.append(np.dstack([a[..., 2], a[..., 1], a[..., 0], a[..., 3] if n == 4 else np.full((h, w), 255, np.uint8)]))
    return out


def grey(b):
    """(the grey file, its weights)"""
    levels, n = _levels(b)
    new = bytearray(b)
    for (off, w, h), px in zip(levels, pixels(b)):
        g = np.clip(np.round(px[..., :3].astype(float) @ W / W.sum()), 0, 255).astype(np.uint8)
        a = np.frombuffer(b, np.uint8, w * h * n, off).reshape(h, w, n).copy()
        a[..., 0] = a[..., 1] = a[..., 2] = g
        new[off:off + w * h * n] = a.tobytes()
    top = pixels(b)[0].astype(float)
    m = (top[..., :3] * top[..., 3:]).sum((0, 1))
    if not m.any():
        m = np.ones(3)
    k = W * m
    return bytes(new), k / k.sum() * W.sum()


def _names(payload):
    """a packed element's pictures: its head alone (fxpack.encode_element), not the corners"""
    q = 5 + (2 if payload[0] & 4 else 0) + (6 if payload[0] & 16 else 0) + 12
    out, q = set(), q + 1
    for _ in range(payload[q - 1]):
        out.add(payload[q + 1:q + 1 + payload[q]].decode("ascii"))
        q += 1 + payload[q]
    return out - {""}


def used(out, boss_packs):
    _, gen, dat = _dirs(out)
    names = set()
    for fn in ("fx.lua", "fxdrive.lua"):
        p = os.path.join(gen, fn)
        if os.path.isfile(p):
            with open(p, encoding="ascii") as f:
                names |= set(re.findall(r'\["tex"\]="(\w+)"', f.read()))
    for fn in sorted(os.listdir(dat)) if os.path.isdir(dat) else ():
        if fn.endswith(".dat") and fn[:-4] not in boss_packs:
            for p in fxpack.read_pack(os.path.join(dat, fn)).values():
                names |= _names(p)
    return names


def build(out, boss_packs, log=print):
    clear(out)
    mat, gen, _ = _dirs(out)
    rows, size = {}, 0
    for t in sorted(used(out, boss_packs)):
        p = os.path.join(mat, t + ".vtf")
        if not os.path.isfile(p):
            continue
        try:
            with open(p, "rb") as f:
                b, k = grey(f.read())
        except (ValueError, IndexError, struct.error) as e:
            log(f"WARNING fxgrey: {t}: {e}: it keeps its colours in Timeless River's clothes")
            continue
        with open(os.path.join(mat, t + "_g.vtf"), "wb") as f:
            f.write(b)
        size += len(b)
        rows[t] = k
    if rows:
        with open(os.path.join(gen, "fxgrey.lua"), "w", encoding="ascii", newline="\n") as f:
            f.write("-- KH2-derived (builder/gmod/fxgrey.py): the weights of Sora's effects without colour. Do not share.\nreturn { v = 1, tex = {\n"
                    + "".join(f"\t{t} = {{ {k[0]:.4f}, {k[1]:.4f}, {k[2]:.4f} }},\n" for t, k in rows.items()) + "} }\n")
    log(f"fxgrey: {len(rows)} grey pictures, {size / 1e6:.1f} MB")
    return len(rows)
