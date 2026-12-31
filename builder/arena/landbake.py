"""What the rooms of Saix, Xaldin, Xigbar and Larxene have in common (saixroom.py, xaldinroom.py, xigbarroom.py, larxeneroom.py): the player's own room file as layers, pictures, colours
and lines. Every entry has the form of depthsbake.py's, which stays as it is (Sephiroth's built files are guarded byte for byte). KH2-derived output.

  Pictures(..)             the room's pictures: KH2's own blocks on the PC, the disc's from inside the file; .use(rows) writes what the rows need and gives them its numbers
  Layers(by_part)          .add(part, order, piece, area, moves, pos) piece by piece, .rows() -> [layer]: neighbours of one kind joined, in drawing order
  light(data, place)       the colours of who stands there and the faces they belong to
  open_side(f, p)          a face's corners in the room's axes, counterclockwise from its open side
  hits(ends, turns)        how far the nearest of the lines is in each direction; around(ends) = the 72 of core/ringedge.lua
  outline(ends)            the closed line round all that can be reached from the middle; of level(faces, height) or swept(faces, low, high); straight, fewer: with less corners
  optional(..)             what costs only itself when it cannot be read
  number, numbers          0.1 cm, whole ones as int
Places are cm from the room's middle: left, up, ahead. A direction is an angle from ahead, turning to the left.
"""
import os
from collections import OrderedDict

import numpy as np
from PIL import Image

from arena import depthsbake, dxt, kh2map
from arena.roombake import _cut, _part, _rows, _size

PARTS = ("sky", "far", "floor", "near")
AT_FLOOR = ("floor", "near")


def number(v):
    v = round(float(v), 1)
    return int(v) if v == int(v) else v


def numbers(v):
    return [number(x) for x in np.asarray(v, float).reshape(-1)]


def read(kh2, rel):
    with open(os.path.join(kh2, *rel.split("/")), "rb") as f:
        return f.read()


def optional(row, who, parts, log):
    """parts: (its name in plain words, a function that gives what goes into the row)"""
    for what, make in parts:
        try:
            row.update(make())
        except Exception as e:
            log("arena: %s's room without %s (%s: %s)" % (who, what, type(e).__name__, e))


# ---- the pictures
class Pictures:
    """name: the files are <name>_<n>; hd: the PC's file name with %d; low: a solid piece's picture has holes where its alpha is under this;
    things: {key: (texture part, number of its first file on the PC)} besides the room's own parts; once: a picture that is in the file twice is made once"""
    def __init__(self, data, kh2, out, ps2, name, hd, low=128, things=None, once=False):
        self.kh2, self.out, self.ps2, self.name, self.hd, self.low, self.once = kh2, out, ps2, name, hd, low, once
        self.parts, self.areas, self.pages, self.images, self.known, self.same, self.rows = dict(things or {}), {}, {}, {}, {}, {}, []
        self.loud = {}
        n = 0
        for kind, part, b in kh2map.parts(data):                         # the PC's files are numbered through all texture parts
            if kind == 7 and len(b) >= 16:
                self.parts.setdefault(part, (b, n))
                n += kh2map.files(b)[1]

    def place(self, key):
        """of its file on the PC; key = (the part's name, the picture's number in it)"""
        tim, first = self.parts[key[0]]
        return first + kh2map.files(tim)[0][key[1]]

    def _file(self, key):
        return read(self.kh2, self.hd % self.place(key))

    def area(self, key):
        if key[0] not in self.areas:
            self.areas[key[0]] = kh2map.areas(self.parts[key[0]][0])
        return self.areas[key[0]][key[1]]

    def _loud(self, key, layers):
        """Has this picture more than a whole alpha (DATA: 128 = once, the swirls in Saix's windows up to 247) and room for it in the corners? Then it keeps the file's own numbers,
        255 = twice, and the corners get the rest (use). The PC's own file has those numbers already; of any other picture it has twice as many (DATA: every one of the room)"""
        mine = [l for l in layers if l["pic"] == key]
        if any(l["solid"] for l in mine) or max(max(l.get("tris", [0])[8::9], default=0) for l in mine) > 128:
            return False
        a = _cut(kh2map.pictures(self.parts[key[0]][0], own=True)[key[1]], self.area(key))
        if a[..., 3].max() <= 128:
            return False
        if self.ps2:
            self.images[key] = a
        return self.ps2 or bool(self.image(key)[..., 3].mean() < 1.4 * a[..., 3].mean())   # (between once and twice)

    def image(self, key):
        """(h, w, 4), only the part of it that is used"""
        if key not in self.images:
            if self.ps2:                                                 # never an HD one, even if it lies there
                if key[0] not in self.pages:
                    self.pages[key[0]] = kh2map.pictures(self.parts[key[0]][0])
                im = _cut(self.pages[key[0]][key[1]], self.area(key))
            else:
                with Image.open(os.path.join(self.kh2, *(self.hd % self.place(key)).split("/"))) as p:
                    im = np.asarray(p.convert("RGBA"))
            _size(im, "picture %s %d" % key)
            self.images[key] = im
        return self.images[key]

    def least(self, key):
        return int(self.image(key)[..., 3].min())

    def _make(self, key):
        im, turn, least = self.image(key), self.area(key).turn, self.least(key)
        same = (im.shape, im.tobytes(), turn) if self.once else key
        if same not in self.same:
            raw = None if self.ps2 else self._file(key)
            raw = raw if raw and dxt.dds(raw) else None
            name = "%s_%d%s" % (self.name, len(self.rows), ".dds" if raw else ".png")
            if raw:                                                      # KH2's own blocks: nothing is packed twice
                with open(os.path.join(self.out, name), "wb") as f:
                    f.write(raw)
            else:
                Image.fromarray(im if least < 255 else im[..., :3]).save(os.path.join(self.out, name), compress_level=1)
            self.same[same] = len(self.rows)
            self.rows.append({"pic": name, "turn": [bool(t) for t in turn], "cut": False, "clear": least < 255})
        return self.same[same]

    def use(self, layers, keys=None):
        """the layers with their pictures' numbers here instead of the file's; keys: the order the pictures are made in (none: as they come). Whole or not at all"""
        had = len(self.rows)
        try:
            for key in keys or dict.fromkeys(l["pic"] for l in layers):
                if key not in self.known:
                    self.loud[key] = self._loud(key, layers)
                    self.known[key] = self._make(key)
        except Exception:
            for p in self.rows[had:]:
                os.remove(os.path.join(self.out, p["pic"]))
            del self.rows[had:]
            self.known, self.same = ({k: v for k, v in d.items() if v < had} for d in (self.known, self.same))
            raise
        for l in layers:
            p = self.rows[self.known[l["pic"]]]
            p["cut"] = p["cut"] or l["solid"] and self.least(l["pic"]) < self.low
        return [dict(l, pic=self.known[l["pic"]], **({"tris": [min(round(x * 255 / 128), 255) if k % 9 == 8 else x for k, x in enumerate(l["tris"])]} if self.loud[l["pic"]] and "tris" in l else {})) for l in layers]


# ---- the layers
def moved(n, moves):
    """(u, v) a GFR of a piece whose flags name the movement n; 0 = still"""
    if n and n - 1 not in moves:
        raise ValueError("a picture that moves in an unknown way")
    return moves[n - 1] if n else (0, 0)


def layer(part, clear, add, shade, pic, move, area, got):
    """got: [(places in the room's axes, u v, colours)] of its pieces"""
    pos, uv, rgba = (np.concatenate(x).astype(np.float64) for x in zip(*got))
    rgba[..., 3] = np.minimum(np.rint(rgba[..., 3] * 255 / 128), 255) if clear else 255
    u, v = (round(x, 7) if area.turn[k] else 0 for k, x in enumerate(move))
    return {"pic": pic, "part": part, "solid": not clear, "add": bool(add), "shade": bool(shade and part in AT_FLOOR), "u": u, "v": v,
            "tris": _rows(np.round(pos, 2 if part in AT_FLOOR else 0), (uv - area.at) / area.size, rgba)}


class Layers:
    """solid before see-through, then KH2's order; by_part: each part of its own, one after the other, else all of them together"""
    def __init__(self, by_part=True):
        self.by, self.by_part = OrderedDict(), by_part

    def add(self, part, name, c, areas, moves, pos, take=slice(None), shine=False):
        """c: kh2map's piece of the model `name`; pos: its corners in the room's axes; take: which of its triangles; shine: it glows (shine.py)"""
        if c.sub or c.add and not c.alpha:
            raise ValueError("a piece of an unknown kind")
        move, area, shade = moved(c.scroll, moves), areas[c.tex], c.shade and part in AT_FLOOR
        if len(pos[take]):
            k = PARTS.index(part)
            first = (k, c.alpha, c.order) if self.by_part else (c.alpha, c.order, k)
            key = (first, (name, c.tex), c.add, tuple(round(x, 7) if area.turn[i] else 0 for i, x in enumerate(move)), shade, bool(shine))
            self.by.setdefault(key, ((part, c.alpha, c.add, shade, (name, c.tex), move, area), []))[1].append((pos[take], c.uv[take], c.rgba[take]))

    def rows(self):
        return [dict(layer(*what, got), **({"shine": True} if key[-1] else {})) for key, (what, got) in sorted(self.by.items(), key=lambda q: q[0][0])]


def whole(rows):
    if not {"sky", "floor"} <= {l["part"] for l in rows}:
        raise ValueError("no floor or no sky in the room")
    return rows


# ---- the collision
def open_side(f, p):
    """p: the corners of the face f in the room's axes (the change of axes turns nothing over)"""
    return p[[0] + list(range(len(p) - 1, 0, -1))] if np.cross(f.p[1] - f.p[0], f.p[2] - f.p[0]) @ f.n < 0 else p


FAR, HIGHEST = 800.0, 2000.0         # cm (ours): the eye is at most 5 m behind a fighter (EXE) and follows a throw late; how high a thrown one's eye gets


def mesh(data, place, there, half, highest=HIGHEST):
    """[[left, up, ahead, ..], ..] the camera's own faces (DATA type 11) that are there and that an eye can get to: three or four corners, counterclockwise from the open side (core/ring.lua
    Ring.faces). place: KH2's corners -> the room's; there: is a face in this fight; half: (left, ahead) how far a fighter gets from the middle. A face without a size holds nothing"""
    out, half = [], np.asarray(half, float) + FAR
    for f in depthsbake.faces(_part(data, 11, None)):
        p = open_side(f, place(f.p))
        low, high = p.min(0), p.max(0)
        d = (p[2] - p[0], p[3] - p[1]) if len(p) == 4 else (p[1] - p[0], p[2] - p[0])
        if there(f) and low[1] < highest and high[1] > -FAR and (low[[0, 2]] < half).all() and (high[[0, 2]] > -half).all() and np.linalg.norm(np.cross(*d)) > 1:
            out.append(numbers(p))
    return out


def light(data, place, there=lambda f: True):
    """BAR types 14 and 15 (depthsbake.py). place(corners in KH2's axes) -> in the room's"""
    b, rows = _part(data, 14, None), []
    for f in depthsbake.faces(_part(data, 15, None)):
        if there(f):
            p = place(f.p)
            e, g = p[1] - p[0], p[2] - p[0]
            if e[2] * g[0] - e[0] * g[2] < 0:                            # (counterclockwise from above: the open side)
                p = p[[0] + list(range(len(p) - 1, 0, -1))]
            rows.append([f.first] + (np.round(p, 1) + 0.0).reshape(-1).tolist())
    most = max([r[0] for r in rows], default=0)
    if most > 15 or len(b) < 68:
        raise ValueError("a colour that is not there")
    return {"colours": [list(b[4 + 4 * i:8 + 4 * i]) for i in range(most + 1)], "faces": rows}


def hits(ends, turns, gap=None):
    """ends: lines (n, 2, 2: left, ahead); turns: radians. gap: what a direction without a line gets (none: it is an error)"""
    a, d, out = ends[:, 0], ends[:, 1] - ends[:, 0], []
    for w in turns:
        x, z = np.sin(w), np.cos(w)
        cross = x * d[:, 1] - z * d[:, 0]
        ok = np.abs(cross) > 1e-9
        t, u = (a[ok, 0] * d[ok, 1] - a[ok, 1] * d[ok, 0]) / cross[ok], (a[ok, 0] * z - a[ok, 1] * x) / cross[ok]
        hit = t[(t > 0) & (u >= -1e-9) & (u <= 1 + 1e-9)]
        if not hit.size and gap is None:
            raise ValueError("a gap in the room's walls")
        out.append(hit.min() if hit.size else gap)
    return np.array(out)


def around(ends, gap=None):
    return hits(ends, 2 * np.pi * np.arange(depthsbake.STEPS) / depthsbake.STEPS, gap)


def level(faces, height):
    """faces: corners in the room's axes -> the lines (n, 2, 2: left, ahead) where they cut the level plane so high over the floor"""
    out = []
    for p in faces:
        got = []
        for a, b in zip(p, np.roll(p, -1, 0)):
            if (a[1] < height) != (b[1] < height):
                got.append((a + (b - a) * (height - a[1]) / (b[1] - a[1]))[[0, 2]])
        if len(got) == 2 and np.hypot(*(got[1] - got[0])) > 1e-6:
            out.append(got)
    return np.array(out, float).reshape(-1, 2, 2)


def swept(faces, low, high):
    """.. and the outlines, from above, of what of them lies between two heights: level() at all heights there at once. Each line once"""
    out = set()
    for p in faces:
        for h, way in ((low, 1), (high, -1)):
            q = []
            for a, b in zip(p, np.roll(p, -1, 0)):
                x, y = (a[1] - h) * way, (b[1] - h) * way
                if x >= 0:
                    q.append(a)
                if x * y < 0:
                    q.append(a + (b - a) * (x / (x - y)))
            p = np.array(q, float).reshape(-1, 3)
        for a, b in zip(p, np.roll(p, -1, 0)):
            a, b = sorted(tuple((np.round(c[[0, 2]], 2) + 0.0).tolist()) for c in (a, b))
            if a != b:
                out.add((a, b))
    return np.array(sorted(out), float).reshape(-1, 2, 2)


MEET = 0.5                               # cm: ends so near to each other, or to a line, are on it (ours; DATA: they meet to a tenth of a cm)
JOIN = 0.05                              # cm: corners nearer to a straight line than this are none


def _joined(ends):
    """lines that cross, touch or lie on each other -> (places, {place: the places a piece of a line leads to})"""
    e = np.asarray(ends, float).reshape(-1, 2, 2)
    e = e[np.hypot(*(e[:, 1] - e[:, 0]).T) > MEET]
    places, near = [], {}

    def number_of(p):
        x, y = int(p[0] // MEET), int(p[1] // MEET)
        for c in ((x + i, y + j) for i in (0, -1, 1) for j in (0, -1, 1)):
            for k in near.get(c, ()):
                if np.hypot(*(places[k] - p)) < MEET:
                    return k
        places.append(p)
        near.setdefault((x, y), []).append(len(places) - 1)
        return len(places) - 1
    corners = e.reshape(-1, 2)
    for p in corners:                                                    # first the corners themselves, so that a crossing beside one moves to it
        number_of(p)
    a, d, ways = e[:, 0], e[:, 1] - e[:, 0], {}
    size = np.hypot(*d.T)
    for i in range(len(e)):
        t = np.clip(((corners - a[i]) * d[i]).sum(1) / size[i] ** 2, 0, 1)
        at = [(t[k], corners[k]) for k in np.nonzero(np.hypot(*(corners - a[i] - d[i] * t[:, None]).T) < MEET)[0]]
        cross = d[i, 0] * d[:, 1] - d[i, 1] * d[:, 0]
        ok = np.abs(cross) > 1e-6 * size[i] * size
        w = a[ok] - a[i]
        u, v = (w[:, 0] * d[ok, 1] - w[:, 1] * d[ok, 0]) / cross[ok], (w[:, 0] * d[i, 1] - w[:, 1] * d[i, 0]) / cross[ok]
        at += [(x, a[i] + d[i] * x) for x in u[(u >= 0) & (u <= 1) & (v >= 0) & (v <= 1)]]
        row = [number_of(p) for _, p in sorted(at, key=lambda q: q[0])]
        for x, y in zip(row, row[1:]):
            if x != y:
                ways.setdefault(x, set()).add(y)
                ways.setdefault(y, set()).add(x)
    return np.array(places).reshape(-1, 2), ways


def outline(ends):
    """lines in any order -> (n, 2) the closed line round all one can reach from the middle without crossing one, counterclockwise from above: also what no look from the middle meets"""
    q, ways = _joined(ends)
    every = np.array([(q[x] + q[y]) / 2 for x in ways for y in ways[x]]).reshape(-1, 2)
    open_ends = [k for k in ways if len(ways[k]) == 1]
    while open_ends:
        k = open_ends.pop()
        for j in ways.pop(k, ()):
            ways[j].discard(k)
            if len(ways[j]) == 1:
                open_ends.append(j)
    first = None                                                         # the nearest wall straight ahead
    for x in ways:
        for y in ways[x]:
            if q[x][0] <= 0 < q[y][0]:
                h = q[x][1] - (q[y][1] - q[x][1]) * q[x][0] / (q[y][0] - q[x][0])
                if h > 0 and (first is None or h < first[0]):
                    first = (h, x, y)
    if first is None:
        raise ValueError("a gap in the room's walls")
    turn = lambda a, b: np.arctan2(q[b][0] - q[a][0], q[b][1] - q[a][1])   # noqa: E731
    x, y = first[1:]
    at = []
    while (x, y) != first[1:] or not at:                                 # to the left along it, and at each corner the first way on the inner side
        back = turn(y, x)
        at.append(y)
        x, y = y, min(ways[y], key=lambda k: ((back - turn(y, k)) % (2 * np.pi) or 2 * np.pi, k))
    p = q[at]
    if (p[:, 1] * np.roll(p[:, 0], -1) - p[:, 0] * np.roll(p[:, 1], -1)).sum() <= 0:   # (it went round the outside)
        raise ValueError("a gap in the room's walls")
    s = line(p)
    d = s[:, 1] - s[:, 0]
    for m in every:
        off = m - s[:, 0] - d * np.clip(((m - s[:, 0]) * d).sum(1) / (d * d).sum(1), 0, 1)[:, None]
        if np.hypot(*off.T).min() > MEET and _within(p, m):
            raise ValueError("a wall that stands free in the room")
    return p


def _within(p, m):
    a, b = p, np.roll(p, -1, 0)
    k = (a[:, 1] > m[1]) != (b[:, 1] > m[1])
    return bool((m[0] < a[k, 0] + (m[1] - a[k, 1]) * (b[k, 0] - a[k, 0]) / (b[k, 1] - a[k, 1])).sum() % 2)


def straight(corners, join=JOIN):
    """a closed line without the corners that lie on the line between their neighbours"""
    at, k, still = [np.asarray(q, float) for q in corners], 0, 0
    while still < len(at) and len(at) > 3:
        o, q, s = at[k - 1], at[k], at[(k + 1) % len(at)]
        way = s - o
        off = abs(way[0] * (q - o)[1] - way[1] * (q - o)[0]) / max(np.hypot(*way), 1e-9)
        if off < join or np.hypot(*(q - o)) < join:
            del at[k]
            still = 0
        else:
            k, still = k + 1, still + 1
        k %= len(at)
    return np.array(at)


def fewer(corners, n):
    """a closed line, counterclockwise from above -> (the same with at most n corners, the deepest cut, cm). Every step cuts INTO what it encloses, the smallest cut first, so nothing that was
    outside gets in: straight past an outer corner, or a wall goes and those beside it go on until they meet"""
    p, most = [np.asarray(q, float) for q in corners], 0.0
    side = lambda a, b, c: (b[1] - a[1]) * (c[0] - a[0]) - (b[0] - a[0]) * (c[1] - a[1])   # noqa: E731   (> 0: c is on the inner side of a -> b)

    def empty(t, own):
        """no other corner of the line in the piece that is cut off"""
        return side(*t) < 1e-6 or not any(all(side(t[k], t[(k + 1) % 3], q) > -1e-6 for k in range(3)) for i, q in enumerate(p) if i not in own)
    while len(p) > max(n, 3):
        best, m = None, len(p)
        for i in range(m):
            own = [(i + k) % m for k in range(4)]
            a, b, c, d = (p[k] for k in own)
            deep = side(a, b, c) / np.hypot(*(c - a))
            if deep >= 0 and (best is None or deep < best[0]) and empty((a, b, c), own):
                best = (deep, own[1], None)
            u, v, w = b - a, c - d, d - a
            x = u[1] * v[0] - u[0] * v[1]
            if abs(x) > 1e-9:
                q = a + u * ((w[1] * v[0] - w[0] * v[1]) / x)
                deep = side(b, c, q) / np.hypot(*(c - b))
                if (q - b) @ u >= 0 and (q - c) @ v >= 0 and deep > 0 and (best is None or deep < best[0]) and empty((b, c, q), own):
                    best = (deep, own[1], q)
        if best is None:
            break
        deep, i, q = best
        most = max(most, float(deep))
        if q is None:
            del p[i]
        else:
            p[i] = q
            del p[(i + 1) % m]
    return np.array(p), most


def line(corners):
    """a closed line's corners -> its sides, for hits"""
    p = np.array(corners, float)
    return np.stack([p, np.roll(p, -1, 0)], 1)
