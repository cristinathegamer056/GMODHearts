"""The picture of a place's name, which KH2 shows when one comes into it (BAR types 24 = IMGD, 25 = SEQD). On the disc they are the last two parts of the area's file: Japanese with
English below. On the PC they lie in a file of their own for each language (map/us/<area>.bar, a stand-in of 64 x 32), and the picture itself is the PC's bigger one, 1024 x 512, in
that language. Without one KH2 writes the name as a text (core/townname.lua). Our own in the Japanese look are ready-made: core/townart.lua, tools/town/nameart.py.

  read(data)              -> (table, Image) | None: no such parts
  write(folder, t, im)    plate.json, plate.png beside the area's ground.json
  trim(t, im)             only the parts that have ink: a quad for each line of writing, EDGE pixels larger on each side (also over the page's border). A picture larger than KH2's (an
                          addon for KH2 with bigger ones) is made smaller
  pack(plates)            the parts of many on a few pages
  dxt5(im)                a white picture's strength as DXT5 blocks: a quarter of the size, the edges as they were
table: {w, h: the page's size, times: [begins, is there, begins to go, is gone] in 1/60 s, most: how strong it gets, 0 .. 1,
        quads: [[left, top, right, bottom on KH2's 512 x 416 screen, left, top, right, bottom in the page, dark], ..]}; dark = its shadow, all of them first
Every plate of the town is of this one kind (looked at, 2026-12-25): some words, each with a black copy 2 lower right, that stand still and fade in and out together.
Another kind is refused: that place then has the text.
"""
import json
import os

import numpy as np
from PIL import Image

from hud import disc, kh2hud

PICTURE, TABLE = "plate.png", "plate.json"
MOST = 1024               # pixels wide or high: KH2's own on the PC
IMGD, SEQD = 24, 25
EDGE = 2                  # empty pixels round a part: drawn larger, its neighbour on the page must not shine in
C = {n: i for i, n in enumerate(kh2hud.ANIM_COLS)}
STILL = ("tx0", "tx1", "ty0", "ty1", "rx0", "rx1", "ry0", "ry1", "rz0", "rz1", "bx0", "bx1", "by0", "by1")
ONES = ("sc0", "sc1", "sx0", "sx1", "sy0", "sy1")


def _strength(colour):
    return (colour >> 24 & 0xFF) / 128


def _quads(q):
    rows, phases = {}, set()
    for a in q["anims"]:
        def of(n):
            return a[C[n]]
        if any(of(n) for n in STILL) or any(of(n) != 1 for n in ONES) or of("px0") != of("px1") or of("py0") != of("py1"):
            raise ValueError("a plate that moves")
        phases.add((of("f0"), of("f1"), _strength(of("col0")), _strength(of("col1"))))
        rows.setdefault(of("sg"), set()).add((of("px0"), of("py0")))
    phases = sorted(phases)
    if len(phases) != 3 or any(len(r) != 1 for r in rows.values()) or len(q["anims"]) != 3 * len(rows):
        raise ValueError("a plate of another kind")
    (a0, a1, s0, s1), (b0, b1, s2, s3), (c0, c1, s4, s5) = phases
    if s0 or s5 or len({s1, s2, s3, s4}) != 1 or b0 != a1 + 1 or c0 != b1 + 1:
        raise ValueError("a plate that fades in another way")
    out = []
    for sg, at in rows.items():
        (x, y), (first, count) = next(iter(at)), q["sgroups"][sg]
        for left, top, right, bottom, sprite in q["parts"][first:first + count]:
            l, t, r, b, _u, _v, *cols = q["sprites"][sprite]
            out.append([left + x, top + y, right + x, bottom + y, l, t, r, b, not cols[0] & 0xFFFFFF])
    return sorted(out, key=lambda r: not r[8]), [a0, a1, b1, c1], s1


def read(data, picture=disc.picture):
    parts = {t: data[off:off + size] for t, _name, off, size in kh2hud.read_bar(data) if t in (IMGD, SEQD)}
    if len(parts) < 2:
        return None
    quads, times, most = _quads(kh2hud.read_seqd(parts[SEQD]))
    a = np.asarray(picture(parts[IMGD]).convert("RGBA")).copy()
    a[..., :3] = 255          # its ink is white; where nothing is the page is black, which would be a dark rim when it is drawn larger
    w, h = kh2hud.imgd_size(parts[IMGD])     # (the PC's bigger picture lies over the same page)
    return {"w": w, "h": h, "times": times, "most": most, "quads": quads}, Image.fromarray(a)


def _bands(alpha, l, u, r, b):
    """the lines of writing in that part of the page: [(left, top, right, bottom), ..], each with EDGE pixels round it, over the border too"""
    part = alpha[u:b, l:r]
    rows, out, top, last = np.flatnonzero(part.any(1)), [], None, None
    for y in [*rows.tolist(), None]:
        if top is not None and (y is None or y - last > 2 * EDGE):
            cols = np.flatnonzero(part[top:last + 1].any(0))
            out.append((l + int(cols[0]) - EDGE, u + top - EDGE, l + int(cols[-1]) + 1 + EDGE, u + last + 1 + EDGE))
            top = None
        if y is not None:
            top, last = y if top is None else top, y
    return out


def _smaller(im, k):
    """(only its strength: Pillow would make black of the white where nothing is)"""
    a = im.getchannel("A").resize([max(1, int(v * k)) for v in im.size], Image.LANCZOS)
    out = Image.new("RGBA", a.size, (255, 255, 255, 0))
    out.putalpha(a)
    return out


def trim(t, im, most=MOST):
    if max(im.size) > most:
        im = _smaller(im, most / max(im.size))
    alpha, kx, ky, quads, seen = np.asarray(im.getchannel("A")), im.width / t["w"], im.height / t["h"], [], {}
    for q in t["quads"]:
        part = tuple(round(v * k) for v, k in zip(q[4:8], (kx, ky, kx, ky)))
        if part not in seen:
            seen[part] = _bands(alpha, *part)
        l, u, r, b = part
        sx, sy = (q[2] - q[0]) / (r - l), (q[3] - q[1]) / (b - u)
        quads += [[round(v, 4) for v in (q[0] + (x0 - l) * sx, q[1] + (y0 - u) * sy, q[0] + (x1 - l) * sx, q[1] + (y1 - u) * sy)] + [x0, y0, x1, y1, q[8]]
                  for x0, y0, x1, y1 in seen[part]]
    if not quads:
        raise ValueError("an empty picture")
    return dict(t, w=im.width, h=im.height, quads=quads), im


def _part(im, box, side, tall):
    """that part with nothing in its EDGE: what stands there belongs to a neighbour"""
    l, u, r, b = box
    p = Image.new("RGBA", (r - l, b - u), (255, 255, 255, 0))
    p.paste(im.crop((l + EDGE, u + EDGE, r - EDGE, b - EDGE)), (EDGE, EDGE))
    if p.width > side or p.height > tall:
        p = _smaller(p, min(side / p.width, tall / p.height))
    return p


def pack(plates, side=1024, bad=None, tall=1024):
    """{key: (table of trim(), its picture)} -> [(page, {(key, the quad's number): [left, top, right, bottom there]}), ..]. In rows, the high ones first; the same part only once.
    side, tall = a page's size, powers of two. bad(key, error): called for one that cannot be used, which is left out"""
    parts = {}
    for key, (t, im) in sorted(plates.items()):
        try:
            own = [_part(im, q[4:8], side, tall) for q in t["quads"]]
        except Exception as e:
            if not bad:
                raise
            bad(key, e)
            continue
        for i, p in enumerate(own):
            parts.setdefault((-p.height, p.width, p.tobytes()), (p, []))[1].append((key, i))
    pages, x, y, row = [], 0, 0, 0
    for _, (p, users) in sorted(parts.items(), key=lambda v: v[0]):
        if x + p.width > side:
            x, y, row = 0, y + row, 0
        if not pages or y + p.height > tall:
            pages.append([Image.new("RGBA", (side, tall), (255, 255, 255, 0)), {}, 0])
            x = y = row = 0
        page = pages[-1]
        page[0].paste(p, (x, y))
        page[1].update({u: [x, y, x + p.width, y + p.height] for u in users})
        x, row, page[2] = x + p.width, max(row, p.height), max(page[2], y + p.height)
    out = []
    for page, where, used in pages:
        h = tall
        while h // 2 >= max(used, 4):
            h //= 2
        out.append((page.crop((0, 0, side, h)), where))
    return out


def dxt5(im):
    a = np.asarray(im.getchannel("A")).astype(np.int32)
    h, w = a.shape
    if h % 4 or w % 4:
        raise ValueError("a picture of %d x %d" % (w, h))
    px = a.reshape(h // 4, 4, w // 4, 4).swapaxes(1, 2).reshape(-1, 16)
    n, some = len(px), (px > 0) & (px < 255)
    hi, lo = px.max(1), px.min(1)
    # either eight steps between the ends (first end larger), or six between those that are neither 0 nor 255, and these two beside them
    lo6, hi6 = np.where(some.any(1), np.where(some, px, 255).min(1), 0), np.where(some.any(1), np.where(some, px, 0).max(1), 0)
    eight = np.stack([hi, lo] + [((7 - k) * hi + k * lo) // 7 for k in range(1, 7)], 1)
    six = np.stack([lo6, hi6] + [((5 - k) * lo6 + k * hi6) // 5 for k in range(1, 5)] + [np.zeros(n, int), np.full(n, 255)], 1)
    best = [np.abs(px[:, :, None] - p[:, None, :]) for p in (eight, six)]
    use6 = (best[1].min(2).sum(1) < best[0].min(2).sum(1)) | (hi == lo)
    pick = np.where(use6[:, None], best[1].argmin(2), best[0].argmin(2)).astype(np.uint64)
    e0, e1 = np.where(use6, lo6, hi), np.where(use6, hi6, lo)
    bits = (pick << (np.arange(16, dtype=np.uint64) * np.uint64(3))).sum(1, dtype=np.uint64)
    out = np.zeros((n, 2), "<u8")
    out[:, 0] = e0.astype(np.uint64) | e1.astype(np.uint64) << np.uint64(8) | bits << np.uint64(16)
    out[:, 1] = 0xFFFFFFFF            # both colours white, no steps between them
    return out.tobytes()


def write(folder, t, im):
    im.save(os.path.join(folder, PICTURE))
    with open(os.path.join(folder, TABLE), "w", encoding="ascii") as f:
        json.dump(t, f)
