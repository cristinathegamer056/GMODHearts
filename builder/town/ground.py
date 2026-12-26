"""The ground of a KH2 area: its collision, entries and exits (map/<area>.map, ard/<area>.ard), in Garry's Mod's units and axes. Called by bake.py.

  read(map file) -> {"body": [Face], "camera": [Face], "light": [Face]}    the three collision parts (BAR types 6, 11, 15), every face, every group;
                                                                           light may be missing or broken: then none (some areas have it so)
  sets(read(..), on) -> {"body", "attack", "camera", "light"}   what is there in free play. body = stops Sora, attack = stops his Keyblade and bullets
  doors(ard file, which) -> (entries, exits)                    [{door, at, yaw}], [{to, door, at, yaw, half}]: door = the number of the entry there
  table(key, map file, ard file, on, which) -> dict, places     all of it, checked: what goes into ground.json; how many places there are where the ground
                                                                ends and no wall stands. ValueError = this area cannot be made
Layout: PUBLIC (OpenKH docs coct.md, SpawnPoint): eight tables, faces of 3 or 4 corners, a plane, u32 flags; axes x, y DOWN, z, cm. A row of table 2 names the
  group of its faces: bits 8 to 15 (as in the picture, areas.py).
Light: the first byte of a face is its colour's number (EXE), the second the level of who stands over it
  (EXE; DATA: 1 to 3 on the stage, the benches): picture.json has it (shade), this table does not.
Flags, names PUBLIC (OpenKH): bit 0 = one can stand on it, 2 = a stair step, 4 = stops Sora, 7 = stops attacks. GUESS that the exe uses them so; what speaks
  for it: in tt04 the faces with bit 4 alone close the square without a gap, and one can stand on all that are flat (trial, 2026-12-24).
"""
import collections
import math
import struct

import numpy as np

from arena import kh2map

K = 2.54                                    # KH cm a GMod unit (core/units.lua)
STAND, STEP, BODY, ATTACK = 1, 4, 0x10, 0x80
FLOOR = 0.7                                 # sh_move.lua: a floor's normal
CELL, BLOCK = 8.0, 256.0                    # u: the steps of a walk; the squares its walls are sorted into
CLIMB = 18.0                                # u: Garry's Mod's step
WIDE = 8192.0                               # u: nothing of an area lies farther from its middle, else the file is broken (ours; the plan has the real numbers)
BESIDE = 0.5                                 # u: so far beside a wall a ray is still looked at (the ends of a triangle are not sharp: cast eps)
CELLS, REACH = 2000000, 400000              # cells of the ground to look at, cells walked on: more = a broken file, not minutes of work (ours)
WAYS = ((1, 0), (-1, 0), (0, 1), (0, -1))    # the steps of a walk
TALL = 72.0                                 # u: a player of Garry's Mod, standing
HULL, DEEP = 16.0, 8.0                      # u: half a player's width; what reaches farther than DEEP into him gets a wall of its own (ours)
BOARDS = {2074: "sora", 1451: "roxas", 2240: "nm", 2241: "wi", 2242: "al", 2243: "he", 2244: "ca", 2245: "tr"}   # DATA 00objentry: F_TT010_SORA, F_TT010, ..: a parked skateboard (skate.py), nobody's place
Face = collections.namedtuple("Face", "p n flag group colour level", defaults=(0, 0))   # p (3|4, 3) u, counterclockwise from the open side; n = unit normal to it;
# colour, level: only of the light part: which of the picture's 16 colours a figure over it has; how high he is for the shadows (picture.py shade)


def gmod(v):
    """the file's axes, cm -> GMod (x = z, y = -x, z = -y), u: core/movemath.lua to_gmod"""
    v = np.asarray(v, float)
    return np.stack([v[..., 2], -v[..., 0], -v[..., 1]], -1) / K


# ---- the files
def _faces(b, what):
    if b[:4] != b"COCT" or len(b) < 0x50:
        raise ValueError("no collision in the %s part" % what)
    e = [struct.unpack_from("<ii", b, 0x10 + 8 * i) for i in range(8)]
    if any(o < 0 or n < 0 or o + n > len(b) for o, n in e):
        raise ValueError("a table of the %s part lies outside of it" % what)

    def table(k, kind, wide):
        return np.frombuffer(b, kind, e[k][1] // np.dtype(kind).itemsize // wide * wide, e[k][0]).reshape(-1, wide)
    corners, faces, planes, flags = table(4, "<f4", 4)[:, :3], table(3, "<i2", 8), table(5, "<f4", 4), table(7, "<u4", 1)[:, 0]
    group = np.zeros(len(faces), int)
    for r in range(e[2][1] // 20):
        a, z, g = struct.unpack_from("<3H", b, e[2][0] + 20 * r + 12)
        group[a:z] = g >> 8 & 255
    out = []
    for i, f in enumerate(faces):
        idx = f[1:5] if f[4] >= 0 else f[1:4]
        if idx.min() < 0 or idx.max() >= len(corners) or not 0 <= f[5] < len(planes) or not 0 <= f[7] < len(flags):
            raise ValueError("face %d of the %s part names something that is not there" % (i, what))
        p, n = gmod(corners[idx]), gmod(planes[f[5]][:3])
        size = np.linalg.norm(n)
        if what == "light" and size == 0 and len(set(map(tuple, p.tolist()))) < 3:   # DATA: one each in tt06, tt12, tt25: a line, no plane. It is over nobody
            continue
        if not np.abs(p).max() <= WIDE or not np.isfinite(size) or not size > 0:   # (nan fails too)
            raise ValueError("face %d of the %s part is broken or far too large" % (i, what))
        n = n / size
        if np.dot(np.cross(p[1] - p[0], p[2] - p[0]), n) < 0:
            p = p[[0] + list(range(len(p) - 1, 0, -1))]   # (corner 0 stays: KH2 cuts a face of four from there)
        out.append(Face(p, n, int(flags[f[7]]), int(group[i]), int(f[0]) & 255, int(f[0]) >> 8 & 255))
    return out


def read(data):
    out = {}
    parts = kh2map.parts(data)
    for kind, name in ((6, "body"), (11, "camera"), (15, "light")):
        b = [b for t, _n, b in parts if t == kind]
        try:
            if not b:
                raise ValueError("no %s part in the area file" % name)
            out[name] = _faces(b[0], name)
        except ValueError:
            if name != "light":
                raise
            out[name] = []
    return out


def sets(got, on):
    there = {k: [f for f in v if f.group == 0 or f.group in on] for k, v in got.items()}
    return {"body": [f for f in there["body"] if f.flag & BODY], "attack": [f for f in there["body"] if f.flag & ATTACK],
            "camera": there["camera"], "light": there["light"]}


def _near(at, yaw, *more):
    """the numbers of an entry or an exit: a broken file has any"""
    if not np.abs(np.array(at + more) / K).max() <= WIDE or not abs(yaw) <= 100:
        raise ValueError("an entry or exit lies nowhere")


def doors(data, which):
    """The file's y points down, so its turns are GMod's; an entry looks along -z at 0 (trial: only so every exit's wall and every way in fit)"""
    entries, exits, parked = {}, {}, {}
    for t, _n, b in kh2map.parts(data):
        if t != 12 or len(b) < 8:
            continue
        p = 8
        for _ in range(struct.unpack_from("<i", b, 4)[0]):
            kind, _f, _i, ne, na, nw, nr, ns = struct.unpack_from("<BBhhhhhh", b, p)
            place, door = b[p + 0x1C], b[p + 0x1D]
            p += 0x2C
            for _ in range(ne):
                e = struct.unpack_from("<i6fBBh", b, p)
                p += 64
                if e[7] == 1 and e[8] in which:
                    _near(e[1:4], e[5])
                    (parked if e[0] in BOARDS else entries).setdefault((e[8],) + tuple(round(x) for x in e[1:4]), (e[1:4], e[5]))
            for _ in range(na):
                a = struct.unpack_from("<hh9f", b, p)
                p += 64
                if kind == 1 and a[1] == 0:
                    _near(a[2:5], a[9], *a[5:8])
                    exits.setdefault((place,) + tuple(round(x) for x in a[2:5]), (a[2:5], a[9], a[5:8], door))
            for _ in range(nw):
                p += 8 + 12 * struct.unpack_from("<h", b, p + 2)[0]
            p += 16 * nr + 8 * ns
    people = {k[0] for k in entries}
    entries.update((k, v) for k, v in parked.items() if k[0] not in people)      # (a door with nothing else: better there than nowhere)
    # an exit's box: half its size across the way (z of the file), along it (x), up
    return ([dict(door=k[0], at=gmod(v[0]), yaw=(math.degrees(v[1]) + 180) % 360) for k, v in entries.items()],
            [dict(to=k[0], door=v[3], at=gmod(v[0]), yaw=math.degrees(v[1]) % 360, half=np.abs([v[2][2], v[2][0], v[2][1]]) / K) for k, v in exits.items()])


# ---- faces and rays
def tris(p):
    return [p[[0, i, i + 1]] for i in range(1, len(p) - 1)]


def kind(f):
    return "s" if f.flag & STEP else "g" if f.flag & STAND else "w"


def soup(faces):
    """-> (n, 3, 3) triangles, which face each belongs to"""
    t = [(q, i) for i, f in enumerate(faces) for q in tris(f.p)]
    return np.array([q for q, _i in t]).reshape(-1, 3, 3), np.array([i for _q, i in t], int)


def cast(T, a, d, eps=1e-6):
    """rays a (m, 3) + t d (3 or m, 3), 0 <= t <= 1, on the triangles T -> (m, len T) of t, inf = no hit"""
    a = np.atleast_2d(a)[:, None, :]
    d = np.broadcast_to(np.atleast_2d(np.asarray(d, float))[:, None, :], a.shape)
    e1, e2 = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
    h = np.cross(d, e2[None])
    det = (h * e1[None]).sum(-1)
    with np.errstate(divide="ignore", invalid="ignore"):
        s = a - T[None, :, 0]
        u = (s * h).sum(-1) / det
        q = np.cross(s, e1[None])
        v = (q * d).sum(-1) / det
        t = (q * e2[None]).sum(-1) / det
        ok = (np.abs(det) > 1e-9) & (u >= -eps) & (v >= -eps) & (u + v <= 1 + eps) & (t >= 0) & (t <= 1)
    return np.where(ok, t, np.inf)


# ---- faces that lie on others
def _turn(a, b):
    return a[0] * b[1] - a[1] * b[0]


def _area(p):
    return sum(_turn(p[i], p[(i + 1) % len(p)]) for i in range(len(p))) / 2


def _shared(f, g):
    """the area (u2, on the face) that two faces of one plane share"""
    ax = np.argsort(np.abs(f.n))[:2]

    def flat(p):
        p = [np.array(x) for x in p[:, ax]]
        return p if _area(p) > 0 else p[::-1]
    a, b = flat(f.p), flat(g.p)
    for i in range(len(b)):
        u, d, out = b[i], b[(i + 1) % len(b)] - b[i], []
        for j, p in enumerate(a):
            q = a[(j + 1) % len(a)]
            sp, sq = _turn(d, p - u), _turn(d, q - u)
            if sp >= 0:
                out.append(p)
            if (sp > 0) != (sq > 0) and sp != sq:
                out.append(p + (q - p) * sp / (sp - sq))
        a = out
        if len(a) < 3:
            return 0.0
    return abs(_area(a)) / np.abs(f.n).max()


def single(faces, near=0.1):
    """without the faces that lie wholly on another one that looks the same way"""
    lo, hi = np.array([f.p.min(0) for f in faces]) - near, np.array([f.p.max(0) for f in faces]) + near
    size = [sum(np.linalg.norm(np.cross(q[1] - q[0], q[2] - q[0])) / 2 for q in tris(f.p)) for f in faces]
    gone = set()
    for i in sorted(range(len(faces)), key=lambda i: (size[i], i)):
        f = faces[i]
        for j in np.nonzero((lo <= hi[i]).all(1) & (hi >= lo[i]).all(1))[0]:
            g = faces[j]
            if j != i and j not in gone and np.dot(f.n, g.n) > 0.9999 and np.abs((g.p - f.p[0]) @ f.n).max() < near and _shared(f, g) > 0.999 * size[i]:
                gone.add(i)
                break
    return [f for i, f in enumerate(faces) if i not in gone]


# ---- where one can walk
def _heights(faces):
    """{(i, j): [z]} of the ground faces over a net of CELL"""
    out, look = collections.defaultdict(list), 0
    for t in soup(faces)[0]:
        a, m = t[0, :2], np.c_[t[1, :2] - t[0, :2], t[2, :2] - t[0, :2]]
        if abs(np.linalg.det(m)) < 1e-6:
            continue
        lo, hi = np.ceil(t[:, :2].min(0) / CELL - 1e-9).astype(int), np.floor(t[:, :2].max(0) / CELL + 1e-9).astype(int)
        look += int(np.prod(np.maximum(hi - lo + 1, 0)))
        if look > CELLS:
            raise ValueError("far too much ground")
        q = np.stack(np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1), indexing="ij"), -1).reshape(-1, 2)
        uv = (q * CELL - a) @ np.linalg.inv(m).T
        ok = (uv.min(1) >= -1e-6) & (uv.sum(1) <= 1 + 1e-6)
        for c, z in zip(q[ok].tolist(), t[0, 2] + uv[ok] @ (t[1:, 2] - t[0, 2])):
            if all(abs(z - y) > 0.05 for y in out[tuple(c)]):
                out[tuple(c)].append(float(z))
    return out


def _stand(H, at):
    c = tuple(int(round(x / CELL)) for x in at[:2])
    z = [h for h in H.get(c, ()) if abs(h - at[2]) < 40]
    return c + (min(z, key=lambda h: abs(h - at[2])),) if z else None


def stand(faces, at):
    """the cell of the walk one stands in at a place: (i, j, z) | None"""
    return _stand(_heights([f for f in faces if f.n[2] >= FLOOR]), at)


def reach(ways, start):
    """the cells one comes to from a cell; ways: what walk() has put there"""
    on = collections.defaultdict(list)
    for a, b in ways:
        on[a].append(b)
    seen, todo = {start}, [start]
    while todo:
        for b in on[todo.pop()]:
            if b not in seen:
                seen.add(b)
                todo.append(b)
    return seen


def _shut(T, lo, hi, a, way):
    """(places, ways, rays) a + way, all of one length and along x or y -> which of them meet one of the triangles T (lo, hi = their boxes). As cast, but only those are worked out that
    lie near each other: a street has thousands of walls"""
    out = np.zeros(a.shape[:3], bool)
    end = a + way
    first, last = np.minimum(a, end).min((1, 2)) - BESIDE, np.maximum(a, end).max((1, 2)) + BESIDE
    near = np.ones((len(a), len(T)), bool)
    for k in range(3):
        near &= (first[:, k, None] <= hi[None, :, k]) & (last[:, k, None] >= lo[None, :, k])
    at, t = np.nonzero(near)
    for k in range(0, len(at), 4096):
        i, q = at[k:k + 4096], t[k:k + 4096]
        x, y = np.minimum(a[i], end[i]), np.maximum(a[i], end[i])
        close = ((x <= hi[q][:, None, None] + BESIDE) & (y >= lo[q][:, None, None] - BESIDE)).all(-1)
        p, d, s = np.nonzero(close)
        o, v, w = a[i[p], d, s], way[0, d, s], T[q[p]]
        e1, e2 = w[:, 1] - w[:, 0], w[:, 2] - w[:, 0]
        h = np.cross(v, e2)
        det = (h * e1).sum(-1)
        with np.errstate(divide="ignore", invalid="ignore"):
            g = o - w[:, 0]
            m = (g * h).sum(-1) / det
            c = np.cross(g, e1)
            n = (c * v).sum(-1) / det
            r = (c * e2).sum(-1) / det
            ok = (np.abs(det) > 1e-9) & (m >= -1e-6) & (n >= -1e-6) & (m + n <= 1 + 1e-6) & (r >= 0) & (r <= 1)
        out[i[p][ok], d[ok], s[ok]] = True
    return out


def walk(faces, starts, radius=0.0, body=False, ways=None, head=0.0, kept=None):
    """from the entries on foot over the ground faces -> reached {(i, j, z): z}, [(place, way)] where the ground ends and no wall stands. One place may be reached
    at more than one height: a bridge and the way under it. Ground too steep to stand on is not walked, but it is no end either.
    head: so much room he needs over him: under other ground that is lower, and too high to step on, he does not go (0: not looked at)
    body: he must fit through with his whole width, not only with his middle. ways: a list that gets each step (cell, cell)
    kept: a dict for walks over the same faces with the same radius and body: the next one need not find out again what stands where"""
    kept = {} if kept is None else kept
    if not kept:
        W, _own = soup([f for f in faces if f.n[2] < FLOOR])
        kept.update(H=_heights([f for f in faces if f.n[2] >= FLOOR]), slope=_heights([f for f in faces if 0.05 < f.n[2] < FLOOR]), W=W, near={}, stop={})
    H, slope, W, near, known = (kept[k] for k in ("H", "slope", "W", "near", "stop"))
    lo, hi = (W.min(1), W.max(1)) if len(W) else (np.zeros((0, 3)),) * 2
    sides = (0, 1 - radius, radius - 1) if body else (0,)
    rays = np.array([[[side * d[1], side * d[0], up] for side in sides for up in (20.0, 40.0, 64.0)] for d in WAYS], float)
    way = np.broadcast_to(np.array([[*d, 0] for d in WAYS], float)[:, None] * (CELL + radius), rays.shape)[None]

    def low(m, h):
        return head and any(h + CLIMB < z < h + head for z in [*H.get(m, ()), *slope.get(m, ())])

    def walls(b):
        if b not in near:
            a = np.array(b) * BLOCK - radius - CELL
            i = (lo[:, :2] <= a + BLOCK + 2 * (radius + CELL)).all(1) & (hi[:, :2] >= a).all(1) if len(W) else slice(None)
            near[b] = W[i], lo[i], hi[i]
        return near[b]
    seen, todo, ends = {}, {}, []
    for s in starts:
        c = _stand(H, s)
        if c:
            todo[c] = c[2]
        else:
            ends.append((tuple(float(x) for x in s), "no ground under the entry"))
    while todo:
        seen.update(todo)
        if len(seen) > REACH:
            raise ValueError("far too much ground")
        blocks = collections.defaultdict(list)
        for c, z in todo.items():
            blocks[int(c[0] * CELL // BLOCK), int(c[1] * CELL // BLOCK)].append((c, z))
        todo = {}
        for b, cells in blocks.items():
            new = [c for c, _z in cells if c not in known]
            if new:      # all rays of the block at once: over a step, at the middle, at the head
                at = np.array([[c[0] * CELL, c[1] * CELL, c[2]] for c in new])
                known.update(zip(new, _shut(*walls(b), at[:, None, None] + rays, way).any(2).tolist()))
            for k, d in enumerate(WAYS):
                for c, z in cells:
                    no = known[c][k]
                    m = (c[0] + d[0], c[1] + d[1])
                    if no:
                        continue
                    up = [h for h in H.get(m, ()) if h <= z + CLIMB and not low(m, h)]
                    if up:
                        to = m + (max(up),)
                        if ways is not None:
                            ways.append((c, to))
                        if to not in seen:
                            todo[to] = to[2]
                    elif not H.get(m) and not slope.get(m):
                        ends.append(((c[0] * CELL, c[1] * CELL, z), d))
    return seen, ends


def falls(faces, ends, most=8):
    """those of walk()'s ends where a player falls: he goes on, half his width from the walls, and comes to a place where his whole body finds no ground. The others are
    gaps narrower than he is, or a wall is near. most: so many steps he goes on"""
    H = _heights([f for f in faces if f.n[2] > 0.05])
    T, side, out = soup([f for f in faces if f.n[2] < FLOOR])[0], int(HULL // CELL), []
    for end in ends:
        if isinstance(end[1], str):
            continue
        (x, y, z), d = end
        c = (round(x / CELL), round(y / CELL))
        seen, todo = {c}, [(c, d)]
        near = T[(np.abs(T.mean(1)[:, :2] - (x, y)).max(1) < 4096)] if len(T) else T
        while todo:
            (a, b), way = todo.pop(0)
            if len(near) and np.isfinite(cast(near, np.array([[a * CELL, b * CELL, z + up] for up in (20.0, 40.0, 64.0)]), (way[0] * (CELL + HULL), way[1] * (CELL + HULL), 0))).any():
                continue
            m = (a + way[0], b + way[1])
            if m in seen or max(abs(m[0] - c[0]), abs(m[1] - c[1])) > most or any(h <= z + CLIMB for h in H.get(m, ())):
                continue
            seen.add(m)
            if not any(h <= z + CLIMB for i in range(-side, side + 1) for j in range(-side, side + 1) for h in H.get((m[0] + i, m[1] + j), ())):
                out.append(end)
                break
            todo += [(m, w) for w in WAYS]
    return out


def low(body, attack, starts):
    """KH2 keeps Sora's middle 35 u from a wall (DATA body radius 90 cm), Garry's Mod 16: the attack faces he would stand in get into the body too, and the flat
    tops beside them. D-TOWN-1"""
    seen, _ends = walk(body, starts, HULL)
    at = np.array([[c[0] * CELL, c[1] * CELL, z] for c, z in seen.items()]).reshape(-1, 3)
    only = [f for f in attack if not f.flag & BODY]
    met = set()
    for i, f in enumerate(only):
        if f.n[2] >= FLOOR:
            continue
        lo, hi = f.p.min(0), f.p.max(0)
        a = at[(at[:, :2] >= lo[:2] - DEEP).all(1) & (at[:, :2] <= hi[:2] + DEEP).all(1) & (at[:, 2] < hi[2]) & (at[:, 2] + 72 > lo[2])]
        T = np.array(tris(f.p))
        if len(a) and any(np.isfinite(cast(T, a + (0, 0, up), d)).any() for up in (10.0, 30.0, 60.0) for d in ((DEEP, 0, 0), (-DEEP, 0, 0), (0, DEEP, 0), (0, -DEEP, 0))):
            met.add(i)

    def edges(f):
        q = [tuple(np.round(x, 2)) for x in f.p]
        return {frozenset((q[k], q[k - 1])) for k in range(len(q))}
    rims = set().union(*(edges(only[i]) for i in met)) if met else set()
    return [f for i, f in enumerate(only) if i in met or f.n[2] >= FLOOR and edges(f) & rims]


def gates(faces, exits):
    """the numbers of the walls that close an exit: KH2 puts one into the exit's own box (its fade comes before he touches it).
    A wall that begins over the box's middle is the house above the doorway (DATA: Back Alley), one wholly under the box belongs to a floor below"""
    out = set()
    for e in exits:
        yaw = math.radians(e["yaw"])
        across, along = np.array((math.cos(yaw), math.sin(yaw), 0)), np.array((-math.sin(yaw), math.cos(yaw), 0))
        for i, f in enumerate(faces):
            d = (f.p.min(0) + f.p.max(0)) / 2 - e["at"]
            if kind(f) == "w" and f.p[:, 2].min() <= e["at"][2] and f.p[:, 2].max() > e["at"][2] - e["half"][2] and abs(f.n @ along) > 0.9 and abs(d @ along) <= e["half"][1] + 1 and abs(d @ across) <= e["half"][0] and np.ptp(f.p @ across) > e["half"][0]:
                out.add(i)
    return out


# ---- the table
def _num(x):
    x = round(float(x), 4)
    return 0 if x == 0 else int(x) if x == int(x) else x


def _nums(*v):
    return [_num(x) for a in v for x in np.ravel(a)]


def table(key, area, ard, on, which):
    s = sets(read(area), on)
    entries, exits = doors(ard, which)
    if not entries:
        raise ValueError("no entry")
    body, starts = single(s["body"]), [e["at"] for e in entries]
    if not body:
        raise ValueError("no ground")
    more = low(body, s["attack"], starts)
    ends = walk(body + more, starts)[1]
    lost = [e for e in ends if isinstance(e[1], str)]
    if lost:
        raise ValueError("%s at %s" % (lost[0][1], [round(x) for x in lost[0][0]]))
    shut = gates(body, exits)
    return {"v": 1, "key": key,
            "body": [["x" if i in shut else kind(f)] + _nums(f.p) for i, f in enumerate(body)] + [["l"] + _nums(f.p) for f in more],
            "attack": [[kind(f)] + _nums(f.p) for f in single(s["attack"])],
            "camera": [[f.flag] + _nums(f.p) for f in single(s["camera"])],
            "light": [[f.colour] + _nums(f.p) for f in s["light"]],
            "entries": [[e["door"]] + _nums(e["at"], e["yaw"]) for e in entries],
            "exits": [[e["to"]] + _nums(e["at"], e["yaw"], e["half"]) + [e["door"]] for e in exits]}, len(ends)
