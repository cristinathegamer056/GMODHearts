"""Data Xigbar's room (map/eh10.map) in all its shapes, from the player's own files: what always stands there as layers, and one set a shape: its floor, edge, holes,
unseen walls and places. Called by glassbake.py; KH2-derived output. Drawing and data only: nothing here changes a room during a fight.

  bake(kh2, out, ps2)   the arena.json entry; writes xigbar_* into out
  loops(segments)       the walls seen from above, joined to closed lines
  party(shape, n)       where n fighters stand when the shape begins

entry = {source, r: cm, round every shape, back: [r, g, b], middle: [x, z], haze: {rgb, near, far: cm, ends}, pics: [as depthsbake.py's],
         layers: [as depthsbake.py's, without "floor"]: there in every shape, in drawing order,
         rock: [[left, up, ahead, ..], ..] as depthsbake.py's, but faces of any slope: what stops an attack in every shape,
         cam: 72 distances (missing when they cannot be read), light: as depthsbake.py's, scope: {rifle, ledge: places},
         mesh: [[left, up, ahead, ..], ..] the camera's own walls as they are, three or four corners, counterclockwise from the open side: those an eye can get to (missing: `cam` alone),
         story: [the same, all "near"]: the bridges, only in the scenes before and after the fight (missing alone when they cannot be made),
         shapes: {name: S}}   name = one of SHAPES; plain must be there, each other one is missing alone when it cannot be made
S = {n: its own number, the place in SHAPES (0 = the plain floor), whichever others there are, bg: KH2's number of the shape (what his script shows and hides), shown: all the numbers that are there with it,
     layers: [the same, pic of the entry's pics]: "floor" (shadows lie on it) and "near" (the sides of the platform, down into its holes),
     floor: [[left, ahead, ..], ..] convex pieces a fighter stands on, height 0,
     line: [left, ahead, ..] the outer edge, holes: [[left, ahead, ..], ..] what is walled off inside it; both counterclockwise from above, corners only,
     walls: [[left, up, ahead, ..], ..] all the unseen walls, outer and inner, counterclockwise from the side one walks on, high: cm, how far up they go,
     edge: 72 distances from the middle to `line`, as core/ring.lua takes them. A corner between two directions is cut off by the straight line there; `line` is exact,
     rock: the sides of the platform and its holes, which stop attacks too (all below the floor),
     mesh: the camera's faces that are there only in this shape (its floor and sides),
     sora, boss, friends: KH2's places when the shape begins, party: MOST places [left, up, ahead], KH2's three first, the others are ours}
Drawing: the solid layers of the room and of the shape, then the see-through ones.
  places    cm from MIDDLE: LEFT, up, ahead = KH2's -x, -y, z. The model's own axes: x KH2's right, y up, z KH2's backwards. Checked: the drawn holes lie on the walls' holes only so.
  floor     DATA map/eh10.map type 6: every shape's floor is at y = 0.
What is there: DATA ard/us/eh10.ard, program 0x64 of "map", command 1 = the numbers 0, 2, 10 and 62 (62 has nothing to draw). 11 and 12 (another sky picture, moving clouds
  of light) are not, nor the file's one own effect (type 18, of number 12), nor 1, the bridges of the story. So nothing in this room moves but its sky.
  The two scenes round the Data fight (events 605 and 606, programs 0x6B and 0x6C, which have no list of their own in "map") show the plain floor and the bridges, also when he was beaten in
  another shape (FOOTAGE ps_3840 41 to 45.5 s, ps_4320 11 to 17 s); the fight's start scene has none (ps_3840 47 to 49.5 s, as its program says). D-BOSS-682, D-BOSS-683.
Shapes: DATA obj/B_EX140_LV99.mdlx, his script (change_space, reset_space, atk_ultima_shot). 8 goes with 2: the two walls that close the plain floor where the bridges begin (x -280 to 280 at
  z -780 and 780). The script leaves 8 on with the square, where it lies outside. 5 (two halves) is in the file; his acts do not ask for it: left out.
  FOOTAGE (the Data fight, four of the five shapes): four square holes = 4, a beam from the far side between two long holes that meet before it = 7, the strip = 3.
walls: upright faces with depthsbake.BODY that go down to the floor. rock: faces with depthsbake.ATTACK (EXE mode 4, what his script's bg_cross_pos asks): the unseen walls
  have it not, so the blue bolt flies over the edge to the room's own walls.
Left out: pieces of the room that no eye in the fight's space sees (eyes(), seen()), and rock that shows it only its back.
"""
import math
import struct
from collections import OrderedDict

import numpy as np

from arena import depthsbake, kh2map, landbake, shine
from arena.landbake import numbers as _n
from arena.roombake import _part
from town import picture as townpicture

MAP = "kh2_fifth/original/map/eh10.map"
HD = "kh2_fifth/remastered/map/eh10.map/-%d.dds"
MIDDLE = (0, 0)                          # DATA map/eh10.map: the plain floor and the square lie evenly round it
ALWAYS = (0, 10, 62)
STORY = (1,)                             # the bridges
SHAPES = OrderedDict((("plain", (2, 8)), ("holes", (4,)), ("beam", (7,)), ("strip", (3,)), ("square", (6,))))
# KH2's x, y, z. DATA obj/B_EX140_LV99.mdlx, his script, change_space; plain: ard/us/eh10.ard b_80, the start of the fight. (Sora, him, Donald and Goofy)
PLACES = {"plain": ((0, 0, -150), (0, 0, 200), ((100, 0, -250), (-100, 0, -250))),
          "holes": ((0, 0, 500), (0, -200, -500), ((-100, 0, 550), (100, 0, 550))),
          "beam": ((0, 0, -500), (0, -200, 0), ((100, 0, -550), (-100, 0, -550))),
          "strip": ((-1200, 0, 150), (1200, -200, 150), ((-1250, 0, 50), (-1250, 0, 250))),
          "square": ((0, 0, 250), (0, 0, 0), ((-100, 0, 300), (100, 0, 300)))}
AFTER = (0, -250, 0)                     # .. his place on the plain floor after the storm (the script, reset_space)
RIFLE, LEDGE = (0, 0, 550), (0, -800, 1900)   # .. where he puts the rifle together, and where he shoots from in the scope view (the script, scope_start)
MOST = 8                                 # fighters (the spec)
GAP, BESIDE = 100.0, 50.0                # cm between two fighters, as KH2's friends beside Sora ; from a wall (ours)
FITS = 0.01                              # so much of its size the floor may differ from what the walls enclose (ours)
EYE = (100.0, 250.0, 400.0)              # cm over the floor (ours): where the camera behind a figure is
OUT = (300.0, 1.25)                      # .. and those beyond the floor: how high, cm, and how far out, the floor's edge = 1 (ours)
SIDE, HIGH = 192, (120.0, 900.0)         # pixels of a view of seen(), and its eyes' heights over the floor, cm (ours: a figure's, and nearly the unseen walls' top)


def place(p):
    """KH2's x, y, z -> left, up, ahead"""
    return [MIDDLE[0] - p[0], -p[1], p[2] - MIDDLE[1]]


def _area(q):
    """(n, 2) left, ahead -> its size, + when counterclockwise from above"""
    a, b = q, np.roll(q, -1, 0)
    return float((a[:, 1] * b[:, 0] - a[:, 0] * b[:, 1]).sum() / 2)


def _corners(f):
    """a face -> (n, 3) left, up, ahead, counterclockwise from its open side"""
    return landbake.open_side(f, _place(f.p))


def _place(p):
    return np.stack([MIDDLE[0] - p[:, 0], -p[:, 1], p[:, 2] - MIDDLE[1]], -1)


def body_walls(faces, on):
    T, F = depthsbake.TOP, depthsbake.FOOT
    return [f for f in faces if f.group in on and abs(f.n[1]) < 0.5 and f.flag & depthsbake.BODY and f.p[:, 1].min() < -T and f.p[:, 1].max() > -F]


def loops(segments):
    """[((left, ahead), (left, ahead))] in any order and direction -> [(n, 2)] closed lines, counterclockwise, the largest first"""
    key = lambda p: (round(float(p[0])), round(float(p[1])))             # noqa: E731  (DATA: the ends meet to a tenth of a cm)
    at = OrderedDict()
    for i, (a, b) in enumerate(segments):
        if key(a) == key(b):
            raise ValueError("a wall without a width")
        for p in (a, b):
            at.setdefault(key(p), []).append(i)
    if not at or any(len(v) != 2 for v in at.values()):
        raise ValueError("a gap in the walls")
    left, out = set(range(len(segments))), []
    while left:
        i = min(left)
        start, now, line = key(segments[i][0]), key(segments[i][1]), [segments[i][0]]
        left.discard(i)
        while now != start:
            i = next(k for k in at[now] if k != i)
            left.discard(i)
            a, b = segments[i] if key(segments[i][0]) == now else segments[i][::-1]
            line.append(a)
            now = key(b)
        q = np.array(line, float)
        d, e = q - np.roll(q, 1, 0), np.roll(q, -1, 0) - q               # a corner where nothing turns is none
        q = q[np.abs(d[:, 0] * e[:, 1] - d[:, 1] * e[:, 0]) > 1e-3 * np.hypot(*d.T) * np.hypot(*e.T)]
        out.append(q if _area(q) > 0 else q[::-1])
    return sorted(out, key=lambda q: -_area(q))


def inside(q, p):
    """is p within the closed line q?"""
    a, b, c = q, np.roll(q, -1, 0), False
    for (x0, y0), (x1, y1) in zip(a, b):
        if (y0 > p[1]) != (y1 > p[1]) and p[0] < x0 + (p[1] - y0) * (x1 - x0) / (y1 - y0):
            c = not c
    return c


def _beside(q, p):
    """from p to the nearest part of the line q"""
    d = np.roll(q, -1, 0) - q
    t = np.clip(((p - q) * d).sum(1) / (d * d).sum(1), 0, 1)
    return float(np.hypot(*(q + d * t[:, None] - p).T).min())


def party(shape, n=MOST):
    """[[left, up, ahead]]: Sora's, his friends', then the nearest free ones beside and behind Sora, seen from the boss"""
    line, holes = (np.reshape(shape["line"], (-1, 2)).astype(float), [np.reshape(h, (-1, 2)).astype(float) for h in shape["holes"]])
    flat = lambda p: np.array([p[0], p[2]], float)                       # noqa: E731
    me, ahead = flat(shape["sora"]), flat(shape["boss"]) - flat(shape["sora"])
    ahead /= np.hypot(*ahead)
    side = np.array([ahead[1], -ahead[0]])
    free = lambda p: inside(line, p) and not any(inside(h, p) for h in holes) and min(_beside(q, p) for q in [line] + holes) >= BESIDE - 1e-6   # noqa: E731
    out = [me] + [flat(p) for p in shape["friends"]]
    if not all(map(free, out)):
        raise ValueError("a place of KH2's own is in a wall")
    steps = sorted(((a, b) for a in range(-2 * n, 2 * n + 1) for b in range(2 * n)), key=lambda s: (math.hypot(*s), s[1], abs(s[0]), s[0]))
    for a, b in steps:
        p = me + (side * a - ahead * b) * GAP / 2                        # half steps, so that they fit round KH2's three
        if len(out) < n and free(p) and min(np.hypot(*(p - q)) for q in out) >= GAP - 1e-6:
            out.append(p)
    if len(out) < n:
        raise ValueError("no room for %d fighters" % n)
    return [_n((p[0], 0, p[1])) for p in out[:n]]


def shape(name, faces):
    """the numbers of a shape, without its layers"""
    on = SHAPES[name]
    walls = [_corners(f) for f in body_walls(faces, on)]
    ends = []
    for p in walls:
        low = p[np.argsort(p[:, 1])[:2]][:, (0, 2)]
        ends.append((tuple(low[0]), tuple(low[1])))
    line, *holes = loops(ends)
    if not inside(line, (0, 0)) or not all(inside(line, q) for h in holes for q in h):
        raise ValueError("walls that do not lie round the middle")
    ground = [f for f in faces if f.group in on and f.n[1] < -0.7]       # KH2's y looks down
    if not ground or max(np.abs(f.p[:, 1]).max() for f in ground) > 0.5:
        raise ValueError("a floor that is not at height 0")
    floor = [_corners(f)[:, (0, 2)] for f in ground]
    size, want = sum(map(_area, floor)), _area(line) - sum(map(_area, holes))
    if abs(size - want) > FITS * want:
        raise ValueError("its floor (%.0f m2) and its walls (%.0f m2) do not fit" % (size / 1e4, want / 1e4))
    sora, boss, friends = PLACES[name]
    s = {"n": list(SHAPES).index(name), "bg": on[0], "shown": sorted(ALWAYS + on), "floor": [_n(q) for q in floor], "line": _n(line), "holes": [_n(h) for h in holes], "walls": [_n(p) for p in walls],
         "high": _n([min(p[:, 1].max() for p in walls)])[0], "edge": _n(landbake.around(landbake.line(line))), "sora": place(sora), "boss": place(boss), "friends": [place(p) for p in friends],
         "rock": [_n(_corners(f)) for f in faces if f.group in on and f.flag & depthsbake.ATTACK and abs(f.n[1]) <= 0.7]}
    s["party"] = party(s)
    if name == "plain":
        s["after"] = place(AFTER)
    return s


def rock(faces, line):
    """what stops attacks in every shape: over the floor, no farther than depthsbake.ROCK, and it turns its open side to some of the space of the fight"""
    q = np.reshape(line, (-1, 2))
    space = np.array([(a, h, b) for a, b in q for h in (0, 1000)] + [place(LEDGE)], float)   # (1000: DATA, the unseen walls' height)
    out = []
    for f in faces:
        if f.group in ALWAYS and f.flag & depthsbake.ATTACK and f.p[:, 1].min() < 0:
            p = _corners(f)
            n = np.cross(p[1][[2, 0, 1]] - p[0][[2, 0, 1]], p[2][[2, 0, 1]] - p[0][[2, 0, 1]])[[1, 2, 0]]   # ahead, left, up is right-handed
            if ((space - p[0]) @ n).max() > 0 and _near(p[:, (0, 2)]) <= depthsbake.ROCK:
                out.append(_n(p))
    return out


def _near(q):
    return 0.0 if inside(q, (0, 0)) else _beside(q[np.hypot(*(np.roll(q, -1, 0) - q).T) > 1e-6], np.zeros(2))


# ---- which pieces an eye in the fight sees
def _clipped(p, near=5.0):
    """(n, 3, 3) right, up, ahead -> the same before the eye, and whose each is"""
    front = p[..., 2] >= near
    n = front.sum(1)
    out, own = [p[n == 3]], [np.nonzero(n == 3)[0]]
    for i in np.nonzero((n > 0) & (n < 3))[0]:
        line = []
        for a, b in zip(p[i], np.roll(p[i], -1, 0)):
            if a[2] >= near:
                line.append(a)
            if (a[2] >= near) != (b[2] >= near):
                line.append(a + (b - a) * (near - a[2]) / (b[2] - a[2]))
        out.append(np.array([(line[0], line[k], line[k + 1]) for k in range(1, len(line) - 1)]))
        own.append(np.full(len(line) - 2, i))
    return np.concatenate(out), np.concatenate(own)


def _view(p, own, hides, side, found):
    """one square view of 90 degrees: the owners of what is in front -> into found"""
    s = side / 2 * (1 + p[..., :2] / p[..., 2:])
    far, who = np.zeros((side, side)), np.full((side, side), -1)
    lo, hi = np.maximum(np.ceil(s.min(1) - .5), 0).astype(int), np.minimum(np.floor(s.max(1) - .5), side - 1).astype(int)
    d = (s[:, 1, 0] - s[:, 0, 0]) * (s[:, 2, 1] - s[:, 0, 1]) - (s[:, 1, 1] - s[:, 0, 1]) * (s[:, 2, 0] - s[:, 0, 0])
    todo = np.nonzero((lo <= hi).all(1) & (np.abs(d) > 1e-9))[0]
    for solid in (True, False):                                          # what one sees through hides nothing: it is looked at last
        for i in todo[hides[todo] == solid]:
            (ax, ay), (bx, by), (cx, cy) = s[i]
            x, y = np.arange(lo[i, 0], hi[i, 0] + 1) + .5, (np.arange(lo[i, 1], hi[i, 1] + 1) + .5)[:, None]
            v, w = ((x - ax) * (cy - ay) - (y - ay) * (cx - ax)) / d[i], ((bx - ax) * (y - ay) - (by - ay) * (x - ax)) / d[i]
            z = (1 - v - w) / p[i, 0, 2] + v / p[i, 1, 2] + w / p[i, 2, 2]   # 1 / distance: straight on the picture
            part = (slice(lo[i, 1], hi[i, 1] + 1), slice(lo[i, 0], hi[i, 0] + 1))
            m = (v >= 0) & (w >= 0) & (v + w <= 1) & (z > far[part])
            if solid:
                far[part][m], who[part][m] = z[m], own[i]
            elif m.any():
                found.add(int(own[i]))
    found.update(np.unique(who[who >= 0]).tolist())


def seen(pos, own, hides, eyes, side=SIDE):
    """pos (n, 3, 3) left, up, ahead; own (n) = their pieces; hides (n) = nothing is seen through it -> {the pieces that are in front in some pixel of some eye}"""
    found = set()
    for eye in eyes:
        p = pos - np.asarray(eye, float)
        for axis in range(3):
            for way in (1, -1):
                q = np.stack([p[..., axis - 2], p[..., axis - 1], p[..., axis] * way], -1)
                z = np.maximum(q[..., 2], 5.0)
                ok = q[..., 2].max(1) > 5
                for k in (0, 1):
                    ok &= ~((q[..., k] > z).all(1) | (-q[..., k] > z).all(1))
                i = np.nonzero(ok)[0]
                if len(i):
                    c, whose = _clipped(q[i])
                    _view(c, own[i][whose], hides[i][whose], side, found)
    return found


def eyes(line):
    """a few places of the fight: near the corners, the middles of the sides and in the middle, low and high; the same places OUT farther, beyond the floor, where the camera is behind one who
    stands at the edge (without them a slab at the hall's left side was missing); the ledge of the scope view"""
    q = np.reshape(line, (-1, 2)).astype(float)
    lo, hi = q.min(0), q.max(0)
    mid, half = (lo + hi) / 2, (hi - lo) / 2
    return [(mid[0] + a * half[0] * k, h, mid[1] + b * half[1] * k) for h, k in [(h, 0.95) for h in HIGH] + [OUT] for a in (-1, 0, 1) for b in (-1, 0, 1)] + [np.add(place(LEDGE), (0, 200, 0))]   # (200: EXE, the scope's eye)


# ---- the drawing
def _layers(name, chunks, which, areas, move, part_of, glows=()):
    """the pieces `which` of a model -> [layer]"""
    got = landbake.Layers(by_part=False)
    for i in which:
        c = chunks[i]
        pos = turned(c.pos)
        got.add(part_of(c, pos), name, c, areas, move, pos, shine=i in glows)
    return got.rows()


def turned(p):
    """the model's axes -> left, up, ahead"""
    return np.stack([MIDDLE[0] - p[..., 0], p[..., 1], -p[..., 2] - MIDDLE[1]], -1).astype(np.float64)


def drawing(data, shapes, clear, glows=()):
    """-> (the layers that are always there, {shape: its own}, the bridges'). clear(number) -> has that picture of the room holes? glows: the pieces that do (shine.py)"""
    groups, tim = townpicture.groups(data), _part(data, 7)
    chunks, areas, move = kh2map.chunks(_part(data, 4)), kh2map.areas(tim), kh2map.scrolls(tim)
    of = lambda on: [i for number, row in groups if number in on for i in row]   # noqa: E731
    near = lambda pos: np.hypot(pos[..., 0], pos[..., 2]).min() < depthsbake.NEAR   # noqa: E731
    there = sorted(of(ALWAYS))
    own = np.concatenate([np.full(len(chunks[i].pos), i) for i in there])
    shown = set(there)                                                   # (another group's picture is not asked for: the lists have it not)
    hides = np.array([i in shown and not c.alpha and not clear(c.tex) for i, c in enumerate(chunks)])
    found = seen(np.concatenate([turned(chunks[i].pos) for i in there]), own, hides[own], eyes(shapes["plain"]["line"]))
    there = [i for i in there if i in found]
    sky = _part(data, 7, "SK0")
    dome = kh2map.chunks(_part(data, 4, "SK0"))
    rows = _layers("SK0", dome, range(len(dome)), kh2map.areas(sky), kh2map.scrolls(sky), lambda c, p: "sky")
    rows += _layers("MAP", chunks, there, areas, move, lambda c, p: "near" if near(p) else "far", glows)
    each = {name: _layers("MAP", chunks, sorted(of(SHAPES[name])), areas, move, lambda c, p: "floor" if c.shade and not c.alpha else "near", glows) for name in shapes}
    return rows, each, _layers("MAP", chunks, sorted(of(STORY)), areas, move, lambda c, p: "near", glows)


def haze(data):
    """BAR type 14, bytes 68 on (town/picture.py `fog` has the rule and its sources)"""
    b = _part(data, 14, None)
    near, far, least, most = struct.unpack_from("<4f", b, 72)
    if not (np.isfinite([near, far, least, most]).all() and far > near):
        raise ValueError("odd numbers")
    return {"rgb": list(b[68:71]), "near": near, "far": far, "ends": [least, most]}


def camera(data):
    """the 72 distances to the camera's walls at an eye's heights (EYE), the nearest: they lean. All are the room's own; a shape has only the sides under its floor.
    An open door has no end (DATA: one direction, straight behind, the way to the bridge): there as far as beside it"""
    ends = []
    for f in depthsbake.faces(_part(data, 11, None)):
        if f.group in ALWAYS:
            p = _corners(f)
            q = np.roll(p, -1, 0)
            for h in EYE:
                m = (p[:, 1] - h) * (q[:, 1] - h) < 0
                if m.sum() == 2:
                    ends.append((p[m] + (q[m] - p[m]) * ((h - p[m, 1]) / (q[m, 1] - p[m, 1]))[:, None])[:, (0, 2)])
    out = landbake.around(np.array(ends, float).reshape(-1, 2, 2), math.inf).tolist()
    wide = [max(out[k - 1], out[(k + 1) % len(out)]) if t == math.inf else t for k, t in enumerate(out)]
    if max(wide) == math.inf:
        raise ValueError("a gap in its walls")
    return _n(wide)


def mesh(data, on, shapes):
    """the camera's faces (DATA type 11) of the numbers `on` that an eye can get to: landbake.mesh"""
    return landbake.mesh(data, _place, lambda f: f.group in on, np.max([np.abs(np.reshape(s["line"], (-1, 2))).max(0) for s in shapes.values()], 0))


def meshes(data, shapes):
    room, got = mesh(data, ALWAYS, shapes), {name: mesh(data, SHAPES[name], shapes) for name in shapes}
    if not room:                                                         # none so near: `cam` does
        return {}
    for name, m in got.items():
        shapes[name]["mesh"] = m
    return {"mesh": room}


def bake(kh2, out, ps2=False, log=print):
    data = landbake.read(kh2, MAP)
    faces, shapes = depthsbake.faces(_part(data, 6, None)), OrderedDict()
    for name in SHAPES:
        try:
            shapes[name] = shape(name, faces)
        except Exception as e:                                           # it costs only itself; without the plain floor there is no room
            if name == "plain":
                raise
            log("arena: Xigbar's room without its shape %s (%s: %s)" % (name, type(e).__name__, e))
    pics = landbake.Pictures(data, kh2, out, ps2, "xigbar", HD)
    rows, each, story = drawing(data, shapes, lambda k: pics.least(("MAP", k)) < 255, shine.room(kh2, MAP, data, log))
    rows = pics.use(rows)
    for name, ls in each.items():
        if "floor" not in {l["part"] for l in ls}:
            raise ValueError("no floor is drawn in its shape %s" % name)
        shapes[name]["layers"] = pics.use(ls)
    row = {"source": "ps2" if ps2 else "pc", "r": round(max(max(s["edge"]) for s in shapes.values())), "back": list(_part(data, 14, None)[:3]), "middle": list(MIDDLE),
           "rock": rock(faces, shapes["plain"]["line"]), "scope": {"rifle": place(RIFLE), "ledge": place(LEDGE)}, "layers": rows, "shapes": dict(shapes)}
    landbake.optional(row, "Xigbar", (("the camera's walls", lambda: {"cam": camera(data)}), ("the camera's own faces", lambda: meshes(data, shapes)), ("the figures' colours", lambda: {"light": landbake.light(data, _place)}),
                                      ("its haze", lambda: {"haze": haze(data)}), ("the bridges of its scenes", lambda: {"story": pics.use(story)} if story else {})), log)
    row["pics"] = pics.rows
    return row
