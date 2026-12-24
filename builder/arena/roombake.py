"""Data Axel's room (map/tt20.map) as layers: its flat floor and its ceiling, from the player's own files. Called by glassbake.py; KH2-derived output.

  layers(data)      [dict pic, solid, add, high, u, v, tris]: the room's own pieces, in KH2's order, tris = [x, up, z, u, v, r, g, b, alpha, ..]
  bake(kh2, out, ps2)   the arena.json entry; writes axel_*.png into out

entry = {source, r: cm, back: [r, g, b], pics: [{pic: "<png>", turn: [u, v] = goes round | stops at its edge (and then does not move), cut: holes}], layers: [as above, pic 0-based],
         fans: {pic, tris: one fan about its own middle, at: [[x, up, z], ..], turn: rad a GFR, from z forward to x left}}   missing when it cannot be made
  places     cm, the room model's axes: x LEFT, up, z forward (glassbake.py)
  r, g, b    128 = the picture as it is, as KH2 has them (some are over 128); alpha 255 = all of it
  u, v       of the part of the picture that is used (kh2map.areas): the PC's files hold only that part, the disc's pictures are cut to it here
  high       the ceiling: it does not go with the ground
What is taken (DATA map/tt20.map): the floor = |y| under 1 cm within 830 cm, and what begins inside the wall of fire but ends farther out, else there are
gaps in its corners from 601 cm on (8 layers, 800 + 12 triangles), the ceiling = all from 950 cm up (4 layers, 276).
Walls, pipes and consoles stand from 754 cm on, behind the wall of fire (748 cm): left out; `back` is their colour high up, over the flames.
The last layer is ours: KH2's soft glow, laid on the floor's own solid triangles as added light. FOOTAGE (five frames of the Data fight, 61.5 to 69.3 s,
camera fitted on the lines): far from the lines the glass is as bright as the bare picture, beside them it has (0, 27, 24) more, on them (0, 45, 50). So only
the parts brighter than GLOW_FROM shine, in their whole colour, wide and narrow (GLOW: cm, strength). The green is at 255 there, so more light turns the
lines from green to KH2's turquoise. The ceiling has nothing so bright: no glow there.
The line picture moves 0.005 of its used part a GFR (UVSC 0.005; FOOTAGE: 0.24 round from 68.7 to 69.5 s, 48 GFR; 61.5 s fits too).
The soft lights beside the lines name the same movement, but their pictures stop at the edge, and in all five frames they lie still.
The fans over the ceiling's three grids are an object of its own in the file (parts BOB and out): one flat model, half a round in 120 GFR. FOOTAGE (163.0
to 163.8 s, camera fitted on the grid): 72 degrees in 48 GFR, as the file says, and clockwise seen from below: that is `turn`'s way round.
"""
import os
import struct
from collections import OrderedDict

import numpy as np
from PIL import Image, ImageFilter

from arena import kh2map

MAP = "kh2_fifth/original/map/tt20.map"
HD = "kh2_fifth/remastered/map/tt20.map/-%d.dds"
FLAT, RADIUS, INSIDE, CEILING = 1.0, 830.0, 748.0, 950.0   # cm; INSIDE: the wall of fire (DATA, the file's own effect)
GLOW, GLOW_FROM, GLOW_SIDE, STEPS = ((20.0, 1.0), (7.0, 0.5)), 110, 512, 8   # STEPS (ours): a moving picture's glow is its mean over one round
ABOVE = (500.0, 950.0)                        # cm: the height of what shows over the flames. GUESS (seen in the footage, not measured)
ROUND = 700.0                                 # cm: what stands farther out is the wall behind the flames. DATA map/tt20.map: its wall for Sora, 697 to 700
WHOLE, STEP, HOLES = 700.0, 15.0, 0.01        # the floor must cover this circle (cm, the ring), looked at every STEP cm, but for this part (seams). DATA: the real
#                                               one has no gap up to 748; without any one of its pictures 4 % or more is missing


def hd(k):
    """picture k's file on the PC. Measured, each compared with its small PS2 picture: 5, 15 and 21 have two files each"""
    return k + (k > 5) + (k > 15) + (k > 21)


def _part(data, kind, name="MAP"):
    for t, n, b in kh2map.parts(data):
        if t == kind and name in (n, None):
            return b
    raise ValueError("no part %s (%d) in the room file" % (name, kind))


def _nearest(p):
    """triangles seen from above (n, 3, 2), none of them over the middle -> how near each comes to it"""
    d = []
    for i in range(3):
        a, u = p[:, i], p[:, (i + 1) % 3] - p[:, i]
        t = np.clip(-(a * u).sum(1) / np.maximum((u * u).sum(1), 1e-9), 0, 1)
        d.append(np.linalg.norm(a + u * t[:, None], axis=1))
    return np.min(d, 0)


def _takes(pos):
    """triangles (n, 3, 3) -> (floor, ceiling)"""
    y, p = pos[..., 1], pos[..., (0, 2)].astype(np.float64)
    return (np.abs(y).max(1) < FLAT) & ((np.linalg.norm(p, axis=2).max(1) <= RADIUS) | (_nearest(p) < INSIDE)), y.min(1) >= CEILING


def _rows(pos, uv, rgba):
    n = np.concatenate([np.round(pos, 2), np.round(uv, 4), np.rint(rgba)], -1).reshape(-1).tolist()
    return [round(x, 4) if k % 9 < 5 and x != int(x) else int(x) for k, x in enumerate(n)]


def _covers(rows):
    """does the solid floor cover the circle the fight is in?"""
    p = np.concatenate([np.asarray(l["tris"], np.float64).reshape(-1, 3, 9)[..., (0, 2)] for l in rows])
    at = np.arange(-WHOLE, WHOLE + 1e-6, STEP)
    q = np.stack(np.meshgrid(at, at), -1).reshape(-1, 2)
    q = q[np.hypot(q[:, 0], q[:, 1]) <= WHOLE]
    side = lambda a, b: (b[0] - a[0]) * (q[:, 1] - a[1]) - (b[1] - a[1]) * (q[:, 0] - a[0])   # noqa: E731
    there = np.zeros(len(q), bool)
    for a, b, c in p:
        d = np.stack([side(a, b), side(b, c), side(c, a)])
        if abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) > 1e-3:
            there |= (d >= -1e-6).all(0) | (d <= 1e-6).all(0)
    return there.mean() >= 1 - HOLES


def layers(data):
    tim, by = _part(data, 7), OrderedDict()
    areas, move = kh2map.areas(tim), kh2map.scrolls(tim)
    for c in kh2map.chunks(_part(data, 4)):
        for high, m in enumerate(_takes(c.pos)):
            if m.any():
                if c.sub or c.alpha and not c.add or c.scroll and c.scroll - 1 not in move:
                    raise ValueError("a layer of an unknown kind")
                by.setdefault((c.add, c.order, bool(high), c.tex, c.scroll), []).append((c.pos[m], c.uv[m], c.rgba[m]))
    if {k[2] for k in by} != {False, True}:
        raise ValueError("no floor or no ceiling in the room")
    out = []
    for (add, _, high, tex, scroll), got in sorted(by.items(), key=lambda q: q[0][:2]):   # added light last; else in the file's order
        pos, uv, rgba = (np.concatenate(x).astype(np.float64) for x in zip(*got))
        a = areas[tex]
        rgba[..., 3] = np.minimum(rgba[..., 3] * 255 / 128, 255) if add else 255
        u, v = (x if a.turn[i] else 0 for i, x in enumerate(move[scroll - 1] if scroll else (0, 0)))
        out.append({"pic": tex, "solid": not add, "add": add, "high": high, "u": round(u, 7), "v": round(v, 7),
                    "tris": _rows(pos, (uv - a.at) / a.size, rgba)})
    if not _covers([l for l in out if l["solid"] and not l["high"]]):
        raise ValueError("the room's floor has holes")
    return out


# ---- the fans over the ceiling's grids: an object of its own in the room file, one model at three places
def _turning(b):
    """a motion file -> rad a GFR (1/60 s): KH2's simple kind (0), one bone that turns evenly about its y axis. Layout: PUBLIC (OpenKH, interpolated
    motion): head at 0x90, offsets from there; a curve = u16 bone, u8 channel (4 = turn about y), u8 keys, u16 first key; a key = u16 kind | time * 4,
    value, two slopes, all numbers of the tables behind. A key's time is in GFR (120 for the file's 60 frames at 30 a second)"""
    if struct.unpack_from("<I", b, 0x90)[0] != 0:
        raise ValueError("a fan's motion of another kind")
    u32 = lambda o: struct.unpack_from("<I", b, 0x90 + o)[0]   # noqa: E731
    curves, n, keys, times, values = u32(0x30), u32(0x34), u32(0x40), u32(0x44), u32(0x48)
    bone, channel, count, first = struct.unpack_from("<HBBH", b, 0x90 + curves)
    if (n, bone, channel & 15, count) != (1, 0, 4, 2):
        raise ValueError("a fan's motion with other curves")
    k = [struct.unpack_from("<2H", b, 0x90 + keys + 8 * (first + i)) for i in (0, 1)]
    t = [struct.unpack_from("<f", b, 0x90 + times + 4 * (x >> 2))[0] for x, _ in k]
    v = [struct.unpack_from("<f", b, 0x90 + values + 4 * x)[0] for _, x in k]
    if not t[1] - t[0] > 0:
        raise ValueError("a fan's motion without a length")
    return (v[1] - v[0]) / (t[1] - t[0])


OBJECT = np.array([-1.0, -1.0, 1.0])   # KH2's objects have x right and y down (EXE), the room x left and y up


def fans(data):
    """-> {pic: its number among the PC's files, area, tris: one fan about its own middle, as a layer's, at: [[x, up, z]], turn: rad a GFR}"""
    m, tim, place = _part(data, 4, "BOB"), _part(data, 7, "BOB"), _part(data, 21, None)
    head = struct.unpack_from("<I12x2HI4xI", m, kh2map.HEAD)
    if head[:3] != (3, 1, 1) or head[4] != 1:
        raise ValueError("the fan's model is of another kind")
    tex, chain = struct.unpack_from("<I", m, kh2map.HEAD + 0x24)[0], struct.unpack_from("<I", m, kh2map.HEAD + 0x30)[0]
    tag, at = struct.unpack_from("<2I", m, kh2map.HEAD + chain)
    if tag >> 28 & 7 != 3:
        raise ValueError("the fan's model packet is of another kind")
    packet = m[kh2map.HEAD + at:kh2map.HEAD + at + 16 * (tag & 0xFFFF)]
    got = [kh2map._triangles(x) for x in kh2map._memory(packet + struct.pack("<I", 0x14 << 24))]
    pos, uv, rgba = (np.concatenate(x).astype(np.float64) for x in zip(*got))
    size, turns, places = struct.unpack_from("<I", place, 4)[0], set(), []
    motions = [b for _, _, b in kh2map.parts(_part(data, 30, "BOB"))]
    for o in range(8, 8 + size, 104):
        row, motion = struct.unpack_from("<9f", place, o), struct.unpack_from("<i", place, o + 44)[0]
        if any(row[3:6]) or row[6:9] != (1, 1, 1) or not 0 <= motion < len(motions):
            raise ValueError("a fan that is turned or has another size")
        places.append([round(float(x), 2) for x in np.array(row[:3]) * OBJECT])
        turns.add(round(_turning(motions[motion]), 7))
    if not places or len(turns) != 1:
        raise ValueError("%d fans of %d speeds" % (len(places), len(turns)))
    a = kh2map.areas(tim)[tex]
    rgba[..., 3] = 255
    return {"pic": tex, "area": a, "tris": _rows(pos * OBJECT, (uv - a.at) / a.size, rgba), "at": places, "turn": turns.pop()}


def _cut(im, a):
    h, w = im.shape[:2]
    x, y = round(a.at[0] * w), round(a.at[1] * h)
    return im[y:y + round(a.size[1] * h), x:x + round(a.size[0] * w)]


def _view(rows, pics, turns, half, side, t):
    """the layers straight from below / above as one picture (side, side, 3) float for -half .. half; t = how far the moving ones are, 0 .. 1 round"""
    out, near = np.zeros((side, side, 3)), np.full((side, side), np.inf)
    for l in rows:
        im, turn = pics[l["pic"]], turns[l["pic"]]
        h, w = im.shape[:2]
        for p in np.asarray(l["tris"], np.float64).reshape(-1, 3, 9):
            q = (p[:, (0, 2)] + half) / (2 * half) * side
            x0, z0 = np.maximum(np.floor(q.min(0)), 0).astype(int)
            x1, z1 = np.minimum(np.ceil(q.max(0)), side).astype(int)
            e = np.c_[q[1] - q[0], q[2] - q[0]]
            if x1 <= x0 or z1 <= z0 or abs(np.linalg.det(e)) < 1e-6:
                continue
            gx, gz = np.meshgrid(np.arange(x0, x1) + 0.5 - q[0, 0], np.arange(z0, z1) + 0.5 - q[0, 1])
            i = np.linalg.inv(e)
            b, c = i[0, 0] * gx + i[0, 1] * gz, i[1, 0] * gx + i[1, 1] * gz
            at = p[0] + b[..., None] * (p[1] - p[0]) + c[..., None] * (p[2] - p[0])
            px = []
            for k, size, step in ((3, w, l["u"]), (4, h, l["v"])):
                j = np.floor((at[..., k] + (t if step else 0)) * size).astype(int)
                px.append(j % size if turn[k - 3] else np.clip(j, 0, size - 1))
            s = im[px[1], px[0]].astype(np.float64)
            m = (b >= -1e-6) & (c >= -1e-6) & (b + c <= 1 + 1e-6) & (at[..., 1] <= near[z0:z1, x0:x1] + (1 if l["add"] else 0))
            col = s[..., :3] * at[..., 5:8] / 128
            into, deep = out[z0:z1, x0:x1], near[z0:z1, x0:x1]
            if l["add"]:
                into[m] += (col * (s[..., 3] * at[..., 8] / 255 ** 2)[..., None])[m]
            else:
                m &= s[..., 3] >= 128
                into[m], deep[m] = col[m], at[..., 1][m]
    return np.minimum(out, 255)


def _glow(rows, pics, turns):
    """-> (picture, its layer without a number): on all solid triangles of rows"""
    half = float(max(np.abs(np.asarray(l["tris"], np.float64).reshape(-1, 9)[:, (0, 2)]).max() for l in rows))
    steps = STEPS if any(l["u"] or l["v"] for l in rows) else 1
    seen = 0
    for k in range(steps):
        x = _view(rows, pics, turns, half, GLOW_SIDE, k / steps)
        seen = seen + x * np.maximum(x.max(-1, keepdims=True) - GLOW_FROM, 0) / (255 - GLOW_FROM) / steps
    bright = Image.fromarray(np.rint(seen).astype(np.uint8))
    lit = sum(np.asarray(bright.filter(ImageFilter.GaussianBlur(cm * GLOW_SIDE / 2 / half))).astype(np.float64) * strength for cm, strength in GLOW)
    im = Image.fromarray(np.minimum(np.rint(lit), 255).astype(np.uint8))
    p = np.concatenate([np.asarray(l["tris"], np.float64).reshape(-1, 9) for l in rows if l["solid"]])
    p[:, 3:5] = (p[:, (0, 2)] + half) / (2 * half)
    p[:, 5:] = (128, 128, 128, 255)
    return im, {"solid": False, "add": True, "high": rows[0]["high"], "u": 0, "v": 0, "tris": _rows(p[:, :3], p[:, 3:5], p[:, 5:])}


def _size(im, what):
    h, w = im.shape[:2]
    if min(h, w) < 16 or max(h, w) > 4096 or h & h - 1 or w & w - 1:
        raise ValueError("%s is %d x %d" % (what, w, h))


def _back(data, pics):
    """the mean colour, by size, of what stands round the room at the height over the flames"""
    total, size = np.zeros(3), 0.0
    for c in kh2map.chunks(_part(data, 4)):
        y = c.pos[..., 1]
        m = (y.max(1) > ABOVE[0]) & (y.min(1) < ABOVE[1]) & (np.hypot(c.pos[..., 0], c.pos[..., 2]).min(1) > ROUND)
        if m.any() and not (c.add or c.sub or c.alpha):
            p = c.pos[m].astype(np.float64)
            area = np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1)
            colour = pics(c.tex)[..., :3].reshape(-1, 3).mean(0) * c.rgba[m][..., :3].mean(1) / 128
            total, size = total + (colour * area[:, None]).sum(0), size + area.sum()
    if not size:
        raise ValueError("nothing stands round the room")
    return np.minimum(np.rint(total / size), 255).astype(int).tolist()


def bake(kh2, out, ps2=False, log=print):
    with open(os.path.join(kh2, *MAP.split("/")), "rb") as f:
        data = f.read()
    rows, tim = layers(data), _part(data, 7)
    areas, low, ready = kh2map.areas(tim), kh2map.pictures(tim), {}

    def picture(k):
        """the part of it that is used, (h, w, 4)"""
        if k not in ready:
            if ps2:
                ready[k] = _cut(low[k], areas[k])
            else:
                with Image.open(os.path.join(kh2, *(HD % hd(k)).split("/"))) as im:
                    ready[k] = np.asarray(im.convert("RGBA"))
            _size(ready[k], "picture %d" % k)
        return ready[k]

    used = sorted({l["pic"] for l in rows})
    small = {}
    for k in used:
        im = Image.fromarray(picture(k))
        small[k] = np.asarray(im.resize(tuple(min(s, 256) for s in im.size), Image.Resampling.BOX))
    turns = {k: areas[k].turn for k in used}
    back = _back(data, picture)
    pics, solid = [], {l["pic"] for l in rows if l["solid"]}
    for i, k in enumerate(used):
        cut = k in solid and int(picture(k)[..., 3].min()) < 128
        name = "axel_%d.png" % i
        keep = cut or k not in solid
        Image.fromarray(picture(k) if keep else picture(k)[..., :3]).save(os.path.join(out, name), compress_level=1)
        pics.append({"pic": name, "turn": list(turns[k]), "cut": cut})
    done = [dict(l, pic=used.index(l["pic"])) for l in rows]
    im, layer = _glow([l for l in rows if not l["high"]], small, turns)
    im.save(os.path.join(out, "axel_glow.png"), compress_level=1)
    done.append(dict(layer, pic=len(pics)))
    pics.append({"pic": "axel_glow.png", "turn": [False, False], "cut": False})
    row = {"source": "ps2" if ps2 else "pc", "r": RADIUS, "back": back, "pics": pics, "layers": done}
    try:
        f = fans(data)
        if ps2:
            im = _cut(kh2map.pictures(_part(data, 7, "BOB"))[f["pic"]], f["area"])
        else:
            with Image.open(os.path.join(kh2, *(HD % hd(len(low) + f["pic"])).split("/"))) as p:   # its pictures' files follow the room's
                im = np.asarray(p.convert("RGBA"))
        _size(im, "the fan's picture")
        Image.fromarray(im).save(os.path.join(out, "axel_fan.png"), compress_level=1)
        pics.append({"pic": "axel_fan.png", "turn": [False, False], "cut": True})
        row["fans"] = {"pic": len(pics) - 1, "tris": f["tris"], "at": f["at"], "turn": f["turn"]}
    except Exception as e:   # they cost only themselves
        log("arena: Axel's room without its fans (%s: %s)" % (type(e).__name__, e))
    return row
