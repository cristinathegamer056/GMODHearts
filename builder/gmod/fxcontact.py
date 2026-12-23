"""Contact sheet of recorded KH2 effect elements (formfx job; dev only, a look at what fxrec recorded, never shipped).

  <kit python> -I -m builder.gmod.fxcontact --bake <bake> --out <png> [--prefix valor] [--frames 6] [--tile 112]

Reads <bake>/fx/kh2_fx.bin (PHF2 v4, fxdata.Phf2) and draws each element whose name starts with a prefix as one row of tiles:
`--frames` frames spread over its recording, seen from the front (Sora frame: +x left, +y up, as gen/fx.lua; billboard offsets
added along the view's right / up). Each tile fits the element's whole recording (one scale per row, printed). Additive
batches add, alpha batches blend over; colours as fxdata.colour (KH2 x 1.992188). Textures: the recording's own DDS.
A look only: no depth sort, nearest texel, no KH2 bone / actor placement (bone shown in the label).
"""
import argparse
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw

from . import fxdata


def element_frames(src, name):
    """[[(blend, tex, flags, verts ndarray (n, 13): x, y, z, ox, oy, u, v, r, g, b, a)]] per frame, gen/fx.lua coordinates"""
    _off, _nf, _bone, pf = src.effects[name]
    bound = bool(pf & 1) and not pf & 4
    out = []
    for fr in src.frames(name):
        bs = []
        for b, vs in fr:
            en, dst = b[3], b[6]
            blend = 0 if dst == fxdata.BLEND_ONE else (1 if dst == fxdata.BLEND_INVSRCALPHA else 2)
            if not en or blend == 2 or not vs:
                continue
            a = np.array([(p[0], -p[1], -p[2]) if bound else (-p[0], -p[1], p[2]) for p in vs], dtype=np.float32)
            rest = np.array([(p[3], -p[4], p[6], p[7], *[min(255, c * fxdata.COLOR_SCALE) for c in fxdata.rgba(p)[:3]], fxdata.rgba(p)[3]) for p in vs], dtype=np.float32)
            bs.append((blend, b[0], np.hstack([a, rest[:, :2] * 0, rest])))
        out.append(bs)
    return out


def _tex(src, i, cache):
    if i in cache:
        return cache[i]
    t = None
    if i < 0xFFFE and i < len(src.textures):
        try:
            w, h, bgra = fxdata.dds_bgra(src.texture(i))
            t = np.frombuffer(bgra, dtype=np.uint8).reshape(h, w, 4)[:, :, [2, 1, 0, 3]].astype(np.float32) / 255.0
        except (ValueError, struct.error):
            t = None
    cache[i] = t
    return t


def _bounds(frames):
    pts = [np.stack([v[:, 0] + v[:, 5], v[:, 1] + v[:, 6]], 1) for fr in frames for _b, _t, v in fr if len(v)]
    if not pts:
        return None
    p = np.concatenate(pts)
    lo, hi = np.percentile(p, 1, axis=0), np.percentile(p, 99, axis=0)
    return lo, hi


def draw_frame(img, frame, lo, scale, tile, tex_of):
    """rasterise one frame into img (tile x tile x 3 float, additive black background)"""
    for blend, tex, v in frame:
        t = tex_of(tex)
        n = len(v) // 3 * 3
        for k in range(0, n, 3):
            tri = v[k:k + 3]
            sx = (tri[:, 0] + tri[:, 5] - lo[0]) * scale + 4
            sy = tile - 4 - (tri[:, 1] + tri[:, 6] - lo[1]) * scale
            x0, x1 = int(max(0, np.floor(sx.min()))), int(min(tile - 1, np.ceil(sx.max())))
            y0, y1 = int(max(0, np.floor(sy.min()))), int(min(tile - 1, np.ceil(sy.max())))
            if x1 < x0 or y1 < y0:
                continue
            den = (sy[1] - sy[2]) * (sx[0] - sx[2]) + (sx[2] - sx[1]) * (sy[0] - sy[2])
            if abs(den) < 1e-6:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            w0 = ((sy[1] - sy[2]) * (gx - sx[2]) + (sx[2] - sx[1]) * (gy - sy[2])) / den
            w1 = ((sy[2] - sy[0]) * (gx - sx[2]) + (sx[0] - sx[2]) * (gy - sy[2])) / den
            w2 = 1 - w0 - w1
            m = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
            if not m.any():
                continue
            ws = np.stack([w0[m], w1[m], w2[m]], 1)
            col = ws @ tri[:, 9:13] / 255.0   # r, g, b, a
            if t is not None:
                uv = ws @ tri[:, 7:9]
                th, tw = t.shape[:2]
                tx = np.mod(np.floor(uv[:, 0] * tw), tw).astype(int)
                ty = np.mod(np.floor(uv[:, 1] * th), th).astype(int)
                col = col * t[ty, tx]
            ys, xs = np.nonzero(m)
            ys, xs = ys + y0, xs + x0
            rgb, a = col[:, :3], col[:, 3:4]
            if blend == 0:
                np.add.at(img, (ys, xs), rgb * a)
            else:
                img[ys, xs] = img[ys, xs] * (1 - a) + rgb * a


def contact(bake, png, prefixes, nframes=6, tile=112, log=print):
    src = fxdata.Phf2(os.path.join(bake, "fx", fxdata.SRC_NAME))
    names = [n for n in src.effects if n.startswith(tuple(prefixes))]
    names.sort(key=lambda n: (n.split(".")[0], int(n.split(".")[1]) if n.split(".")[1].isdigit() else 0))
    label_w = 150
    sheet = Image.new("RGB", (label_w + nframes * tile, max(1, len(names)) * tile), (24, 24, 24))
    dr = ImageDraw.Draw(sheet)
    cache = {}
    for row, n in enumerate(names):
        frames = element_frames(src, n)
        _off, nf, bone, pf = src.effects[n]
        b = _bounds(frames)
        dr.text((4, row * tile + 4), "%s\nframes %d\nbone %d\nflags %d" % (n, nf, bone, pf), fill=(230, 230, 230))
        if b is None:
            dr.text((4, row * tile + 64), "(no vertices)", fill=(255, 120, 120))
            continue
        lo, hi = b
        span = float(max(hi[0] - lo[0], hi[1] - lo[1], 1e-3))
        scale = (tile - 8) / span
        dr.text((4, row * tile + 76), "%.0f cm / tile" % span, fill=(160, 200, 255))
        picks = sorted({int(round(i * (nf - 1) / max(1, nframes - 1))) for i in range(nframes)}) if nf else []
        for col, fi in enumerate(picks):
            img = np.zeros((tile, tile, 3), dtype=np.float32)
            draw_frame(img, frames[fi], lo, scale, tile, lambda i: _tex(src, i, cache))
            im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
            sheet.paste(im, (label_w + col * tile, row * tile))
            dr.text((label_w + col * tile + 2, row * tile + tile - 12), "f%d" % fi, fill=(140, 140, 140))
        dr.line([(0, row * tile), (sheet.width, row * tile)], fill=(60, 60, 60))
    os.makedirs(os.path.dirname(os.path.abspath(png)), exist_ok=True)
    sheet.save(png)
    log("fx contact: %d elements (%s) -> %s" % (len(names), ",".join(prefixes), png))
    return len(names)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--bake", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--prefix", action="append", default=[], help="element name prefix, e.g. valor. (repeatable; default all)")
    ap.add_argument("--frames", type=int, default=6)
    ap.add_argument("--tile", type=int, default=112)
    a = ap.parse_args(argv)
    contact(a.bake, a.out, a.prefix or [""], a.frames, a.tile)
    return 0


if __name__ == "__main__":
    sys.exit(main())
