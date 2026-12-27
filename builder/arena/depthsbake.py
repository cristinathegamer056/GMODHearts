"""Sephiroth's room, The Dark Depths (map/hb01.map), from the player's own files: its rock, sky and castle as layers, and the line of its cliffs. Called by
glassbake.py; KH2-derived output.

  faces(part)          [Face(p, n, flag, group)] of a collision part (BAR type 6 bodies, 11 the camera): cm, KH2's own axes (x right, y DOWN, z ahead)
  reach(faces, bit)    the 72 distances (cm) from MIDDLE to the nearest wall, every 5 degrees, from straight ahead turning to the left
  bake(kh2, out, ps2)  the arena.json entry; writes sephiroth_* into out

entry = {source, r: cm, back: [r, g, b], middle: [x, z], edge: reach of the bodies' walls, cam: of the camera's (missing when it cannot be read),
         pics: [{pic: "<png | dds>", turn: [u, v], cut: holes}],
         layers: [{pic (0-based), part, solid, add, shade: shadows lie on it, u, v (pictures per GFR), tris: [left, up, ahead, u, v, r, g, b, alpha, ..]}], in drawing order,
         rock: [[left, up, ahead, ..], ..] three or four corners each, counterclockwise from the open side: what stops his orbs and meteors,
         cogs: {pic, tris, at: [{at: [left, up, ahead], size, turn: rad a GFR}]}, light: {colours: [[r, g, b, dark], ..], faces: [[number, left, up, ahead, ..], ..]}}   both optional
  part      "sky" (it is drawn first and stands before nothing) | "far" (nothing of it is nearer than NEAR to the middle) | "floor" (what a fighter's shadow lies on, near) | "near"
  places    cm from MIDDLE on the floor: LEFT, up, ahead. Ahead = from Sora's place at the start to his = KH2's z (DATA ard/us/hb01.ard b_60: he (-325, 1533), Sora (-325, 783)).
            The model's own axes are x KH2's right, y up, z KH2's BACKWARDS: the bodies' walls (type 6) fit the drawn rim only so (looked at, all four ways, 2026-12-26)
  colours   r, g, b 128 = the picture as it is; alpha 255 = all of it
What is there: the drawing groups 0 (always) and 62: DATA ard/us/hb01.ard, program 0x4B of "map", command 1 = bits 0 and 62. Group 1, the army of a thousand Heartless
  far below, is of other programs; FOOTAGE (Final Mix HD, the whole fight): it is not there.
edge: DATA map/hb01.map type 6: upright faces (|ny| < 0.5) with flag bit 4 (stops Sora, EXE; every one of them has bit 5, a boss's, too) that reach from TOP cm over
  the floor down to it. cam: the same of type 11; KH2's eye stops 5 cm before it (EXE).
rock: DATA the same part: upright faces with bit 7 (it stops attacks: town/ground.py) that rise over the ground, no farther than ROCK from the middle. The invisible walls have it not.
light: BAR types 14 and 15 (town/picture.py, town/ground.py): the number of the face under a figure names his colour, and how dark his shadow is; over none: the first.
  The room's haze takes nothing (least = most = 255), and the colour behind everything is black (both DATA, type 14).
cogs: the file's one thing of its own (BOB): three cogs on the castle's tower, turning in their own plane (30, 20 and 30 s a round, DATA), 545 m away.
"""
import math
import os
import struct
from collections import OrderedDict, namedtuple

import numpy as np
from PIL import Image

from arena import bgobj, dxt, kh2map
from arena.roombake import _cut, _part, _rows, _size
from town import picture as townpicture

MAP = "kh2_fifth/original/map/hb01.map"
HD = "kh2_fifth/remastered/map/hb01.map/-%d.dds"
MIDDLE = (-200, 550)                 # cm, KH2's x and z: about where the largest circle fits (ours: KH2's room has no middle)
ON = (0, 62)
BODY, CAMERA = 0x10, 0               # the flag's bit that must be set
TOP, FOOT = 60.0, 30.0               # cm: a wall begins at least so high over the floor and ends no higher than FOOT
STEPS = 72
ATTACK, ROCK = 0x80, 3000.0          # cm (ours): farther out nothing of his flies in the times of his script
NEAR = 4000.0                        # cm (ours): what begins nearer is drawn at its own size. DATA: it ends 75 m from the middle, inside every map's far clipping
Face = namedtuple("Face", "p n flag group first")


def faces(part):
    if part[:4] != b"COCT" or len(part) < 0x50:
        raise ValueError("no collision in the part")
    e = [struct.unpack_from("<ii", part, 0x10 + 8 * i) for i in range(8)]

    def table(k, kind, wide):
        return np.frombuffer(part, kind, e[k][1] // np.dtype(kind).itemsize // wide * wide, e[k][0]).reshape(-1, wide)
    corners, rows, planes, flags = table(4, "<f4", 4)[:, :3].astype(float), table(3, "<i2", 8), table(5, "<f4", 4), table(7, "<u4", 1)[:, 0]
    group = np.zeros(len(rows), int)
    for r in range(e[2][1] // 20):
        a, z, g = struct.unpack_from("<3H", part, e[2][0] + 20 * r + 12)
        group[a:z] = g >> 8 & 255
    out = []
    for i, f in enumerate(rows):
        n = planes[f[5]][:3].astype(float)
        if np.isfinite(n).all() and np.linalg.norm(n) > 0.5:             # DATA: some faces are lines, without a plane
            out.append(Face(corners[f[1:5] if f[4] >= 0 else f[1:4]], n / np.linalg.norm(n), int(flags[f[7]]), int(group[i]), int(f[0]) & 255))
    return out


def reach(all_faces, bit):
    ends = []
    for f in all_faces:
        if abs(f.n[1]) < 0.5 and f.p[:, 1].min() < -TOP and f.p[:, 1].max() > -FOOT and f.group in ON and f.flag & bit == bit:
            p = f.p[:, (0, 2)] - MIDDLE
            ends += [(p[k], p[(k + 1) % len(p)]) for k in range(len(p))]
    ends = np.array(ends, float).reshape(-1, 2, 2)
    a, d = ends[:, 0], ends[:, 1] - ends[:, 0]
    out = []
    for k in range(STEPS):
        w = 2 * math.pi * k / STEPS
        x, z = -math.sin(w), math.cos(w)
        cross = x * d[:, 1] - z * d[:, 0]
        ok = np.abs(cross) > 1e-6
        t, u = (a[ok, 0] * d[ok, 1] - a[ok, 1] * d[ok, 0]) / cross[ok], (a[ok, 0] * z - a[ok, 1] * x) / cross[ok]
        hit = t[(t > 0) & (u >= -1e-9) & (u <= 1 + 1e-9)]
        if not hit.size:
            raise ValueError("a gap in the room's walls")
        out.append(round(float(hit.min()), 1))
    return [int(v) if v == int(v) else v for v in out]


def _from_middle(p):
    """a face's corners -> how near it comes to the middle, from above"""
    q, near = p[:, (0, 2)] - MIDDLE, np.inf
    for k in range(len(q)):
        a, d = q[k], q[(k + 1) % len(q)] - q[k]
        near = min(near, float(np.hypot(*(a + d * np.clip(-(a @ d) / max(d @ d, 1e-9), 0, 1)))))
    return near


def rock(all_faces):
    out = []
    for f in all_faces:
        if abs(f.n[1]) < 0.5 and f.flag & ATTACK and f.group in ON and f.p[:, 1].min() < 0 and _from_middle(f.p) <= ROCK:
            p = np.stack([MIDDLE[0] - f.p[:, 0], -f.p[:, 1], f.p[:, 2] - MIDDLE[1]], -1)
            if np.cross(f.p[1] - f.p[0], f.p[2] - f.p[0]) @ f.n < 0:     # (the axes' change turns nothing over)
                p = p[[0] + list(range(len(p) - 1, 0, -1))]
            out.append([int(v) if v == int(v) else v for v in np.round(p, 1).reshape(-1).tolist()])
    return out


def _turned(p):
    """the model's axes -> the room's: left, up, ahead, from the middle on"""
    return np.stack([MIDDLE[0] - p[..., 0], p[..., 1], -p[..., 2] - MIDDLE[1]], -1).astype(np.float64)


def layers(data):
    """[layer] with pic = (the texture part's name, its number); in drawing order"""
    there = {i for number, row in townpicture.groups(data) if number in ON for i in row}
    by = OrderedDict()
    for name in ("SK0", "MAP"):
        tim = _part(data, 7, name)
        areas, move = kh2map.areas(tim), kh2map.scrolls(tim)
        for i, c in enumerate(kh2map.chunks(_part(data, 4, name))):
            if name == "MAP" and i not in there:
                continue
            if c.add or c.sub or c.scroll and c.scroll - 1 not in move:
                raise ValueError("a piece of an unknown kind")
            pos, a = _turned(c.pos), areas[c.tex]
            uv = (c.uv - a.at) / a.size
            rgba = c.rgba.astype(np.float64)
            rgba[..., 3] = np.minimum(np.rint(rgba[..., 3] * 255 / 128), 255) if c.alpha else 255
            u, v = (x if a.turn[k] else 0 for k, x in enumerate(move[c.scroll - 1] if c.scroll else (0, 0)))
            far = np.hypot(pos[..., 0], pos[..., 2]).min(1) >= NEAR
            for part, m in ([("sky", slice(None))] if name == "SK0" else [("far", far), ("floor" if c.shade and not c.alpha else "near", ~far)]):
                if len(pos[m]):
                    key = (("sky", "far", "floor", "near").index(part), c.alpha, c.order, (name, c.tex), round(u, 7), round(v, 7), c.shade and part in ("floor", "near"))
                    by.setdefault(key, (part, []))[1].append((pos[m], uv[m], rgba[m]))
    out = []
    for key, (part, got) in sorted(by.items(), key=lambda q: q[0][:3]):  # the solid ones first, then KH2's order
        _, clear, _, tex, u, v, shade = key
        pos, uv, rgba = (np.concatenate(x) for x in zip(*got))
        out.append({"pic": tex, "part": part, "solid": not clear, "add": False, "shade": bool(shade), "u": u, "v": v,
                    "tris": _rows(np.round(pos, 2 if part in ("floor", "near") else 0), uv, rgba)})
    if not {"sky", "floor"} <= {l["part"] for l in out}:
        raise ValueError("no floor or no sky in the room")
    return out


def cogs(data):
    found = bgobj.objects(data)
    if len(found) != 1 or found[0].tim is None:
        raise ValueError("%d things of their own" % len(found))
    m = bgobj.model(found[0].model)
    if len(m.pieces) != 1 or len(m.bones) != 1 or m.pieces[0].clear or m.pieces[0].add or m.pieces[0].scroll:
        raise ValueError("a cog of another kind")
    at = []
    for q in bgobj.places(_part(data, 21, None)):
        if any(q.turn) or q.size != (1, 1, 1) or q.model or not 0 <= q.motion < len(found[0].motions):
            raise ValueError("a cog that is turned or has another size")
        w = bgobj.motion(found[0].motions[q.motion], 1)
        size = {w.pose.get((0, k), 1) for k in range(3)}
        if list(w.curves) != [(0, 5)] or len(w.curves[0, 5]) != 2 or len(size) != 1 or set(w.pose) - {(0, k) for k in range(3)}:
            raise ValueError("a cog's motion with other curves")
        (_, t0, v0, _, _), (_, t1, v1, _, _) = w.curves[0, 5]
        at.append({"at": [round(float(x), 2) for x in (MIDDLE[0] - q.at[0], -q.at[1], q.at[2] - MIDDLE[1])], "size": round(float(size.pop()), 4),
                   "turn": round((v1 - v0) / (t1 - t0), 7)})
    if not at:
        raise ValueError("no cogs")
    p = m.pieces[0]
    a, rgba = kh2map.areas(found[0].tim)[p.tex], p.rgba.astype(np.float64)
    rgba[..., 3] = 255
    return {"pic": ("BOB", p.tex), "tris": _rows(p.pos * np.array([-1.0, 1.0, -1.0]), (p.uv - a.at) / a.size, rgba), "at": at}


def light(data):
    b = _part(data, 14, None)
    rows, most = [], 0
    for f in faces(_part(data, 15, None)):
        p = np.stack([MIDDLE[0] - f.p[:, 0], -f.p[:, 1], f.p[:, 2] - MIDDLE[1]], -1)
        e, g = p[1] - p[0], p[2] - p[0]
        if e[2] * g[0] - e[0] * g[2] < 0:                                # (counterclockwise from above: the open side)
            p = p[[0] + list(range(len(p) - 1, 0, -1))]
        rows.append([f.first] + np.round(p, 1).reshape(-1).tolist())
        most = max(most, f.first)
    if most > 15 or len(b) < 68:
        raise ValueError("a colour that is not there")
    return {"colours": [list(b[4 + 4 * i:8 + 4 * i]) for i in range(most + 1)], "faces": rows}


def bake(kh2, out, ps2=False, log=print):
    with open(os.path.join(kh2, *MAP.split("/")), "rb") as f:
        data = f.read()
    rows = layers(data)
    bodies = faces(_part(data, 6, None))
    edge = reach(bodies, BODY)
    row = {"source": "ps2" if ps2 else "pc", "r": round(max(edge)), "back": [0, 0, 0], "middle": list(MIDDLE), "edge": edge, "rock": rock(bodies)}
    first, n = {}, 0
    for kind, name, b in kh2map.parts(data):                             # the PC's files are numbered through all texture parts
        if kind == 7 and len(b) >= 16:
            first.setdefault(name, n)
            n += kh2map.files(b)[1]
    names, pics, low = [], [], {}

    def picture(key, cut):
        """-> its row's number; cut: something of it is drawn as solid"""
        if key not in names:
            tim = _part(data, 7, key[0])
            a, name = kh2map.areas(tim)[key[1]], "sephiroth_%d" % len(names)
            if ps2:
                if key[0] not in low:
                    low[key[0]] = kh2map.pictures(tim)
                im, raw = _cut(low[key[0]][key[1]], a), None
            else:
                src = os.path.join(kh2, *(HD % (first[key[0]] + kh2map.files(tim)[0][key[1]])).split("/"))
                with open(src, "rb") as f:
                    raw = f.read()
                with Image.open(src) as p:
                    im = np.asarray(p.convert("RGBA"))
                raw = raw if dxt.dds(raw) else None
            _size(im, "picture %s %d" % key)
            holes = int(im[..., 3].min()) < 255
            if raw:                                                      # KH2's own blocks: nothing is packed twice
                with open(os.path.join(out, name + ".dds"), "wb") as f:
                    f.write(raw)
            else:
                Image.fromarray(im if holes else im[..., :3]).save(os.path.join(out, name + ".png"), compress_level=1)
            names.append(key)
            pics.append({"pic": name + (".dds" if raw else ".png"), "turn": [bool(t) for t in a.turn], "cut": False, "clear": holes, "low": int(im[..., 3].min()) < 128})
        k = names.index(key)
        pics[k]["cut"] = pics[k]["cut"] or cut and pics[k]["low"]
        return k

    for key in sorted({l["pic"] for l in rows}, key=lambda q: first[q[0]] + q[1]):
        picture(key, any(l["solid"] for l in rows if l["pic"] == key))
    row["layers"] = [dict(l, pic=names.index(l["pic"])) for l in rows]
    for what, make in (("the camera's walls", lambda: {"cam": reach(faces(_part(data, 11, None)), CAMERA)}), ("the figures' colours", lambda: {"light": light(data)}),
                       ("the cogs", lambda: {"cogs": (lambda c: dict(c, pic=picture(c["pic"], True)))(cogs(data))})):
        try:
            row.update(make())
        except Exception as e:                                           # they cost only themselves
            log("arena: Sephiroth's room without %s (%s: %s)" % (what, type(e).__name__, e))
    for p in pics:
        del p["low"]
    row["pics"] = pics
    return row
