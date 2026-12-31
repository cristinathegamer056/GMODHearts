"""Xaldin's room, the bridge before Beast's castle at night (map/bb15.map), from the player's own files: bridge, statues, castle, woods and sky as layers, and its walls as they
are: a long narrow room, not a circle. Called by glassbake.py; KH2-derived output.

  walls(faces, bit, height)   [[left, ahead], ..] (cm from MIDDLE): the corners of what one sees from the middle at that height, exact, from straight ahead on turning to the left
  reach(corners)              the same as 72 distances, every 5 degrees (depthsbake.py's form)
  layers(data)                its layers, as depthsbake.py's
  bake(kh2, out, ps2)         the arena.json entry; writes xaldin_* into out

entry = depthsbake.py's {source, r, back, middle, edge, cam, pics, layers, rock, light}, without cogs, and
         walls: corners of the bodies' walls at the floor. THE edge: `edge` is the same as 72 distances, which cut the room's four corners off (cut: how deep at the most, cm)
         camera: {low: corners, high: corners, from: cm}   where the eye may be: low beside the bridge's own walls, over `from` cm out over them, to `high`. Missing when it cannot be read
                  bodies: [[top, left, ahead, ..], ..]  what stands there by itself (statues, gate posts): not into those either
         floor: 0                 the height of what one walks on
         places: {boss, sora: [left, up, ahead]} where they stand at the start, as in the other rooms
         dragon: {left, up, ahead: least and most, beside: "left"}     where HE is while his dragon flies beside the bridge: his place stays inside the walls, only his bones go out over
                                  them, on that side (FOOTAGE: tower to the left, woods to the right behind it, 4757.9 s). So nothing of the walls may hold bones or beam
  axes      cm from MIDDLE on the floor: LEFT, up, ahead. Ahead = from Sora's place at the start to his: KH2's BACKWARDS here (DATA ard/us/bb15.ard b_80: Sora z -50, he z -400), so left is
            KH2's x; the castle is behind Sora, the gate behind him (FOOTAGE: the start scene). The model's own axes are the same three: its z is KH2's backwards (DATA: the spears of its six
            statues lie on the collision's only so, at left +707 / ahead -1618, 182, 1982 and left -707 / -1882, -82, 1718)
What is there: the drawing groups 0 and 62: DATA ard/us/bb15.ard, program 0x61 of "map", command 1 = bits 0 and 62; the walls of group 62 shut the castle's door.
Left out: group 62's one drawn piece, a square of 24 cm that lies 10 cm under the floor (DATA); the file's one effect (BAR type 18, number 100: it does not run by itself and is over in a
  second, DATA). Nothing else: KH2 has left out itself what is not seen (looked at offline from 56 places: 85 % of the triangles are seen, the rest is 2 % of the surface).
walls: DATA map/bb15.map type 6, flag bit 4 (stops Sora). Cut at TOP over the floor, so the spears that lean in from 2 m up are no wall for who walks. They hold up to 20 m
  (y -2000) at 7.69 m to either side, along the low walls of the bridge.
camera: DATA type 11: +-7.5 m up to 1.45 m, a bevel to 1.6 m, from there on 14 m to either side; HIGH: over the statues' heads (6.2 m) and the gate's posts (8.4 m), below its upper end (19 m).
mesh: the same faces as they are (landbake.mesh): they hold the eye, lines and bodies are for a build or a moment without them.
rock: DATA type 6, faces with bit 7 (it stops attacks): low walls, statues, towers, gate. The invisible walls at the sides have it not: wind and lances go out over the bridge.
light: BAR types 14, 15: only beside the gate there are faces with other colours; elsewhere the first one. The haze takes nothing (it ends at 100 km, DATA).
"""
import numpy as np

from arena import depthsbake, kh2map, landbake
from arena.landbake import number as _num
from arena.roombake import _part
from town import picture as townpicture

MAP = "kh2_fifth/original/map/bb15.map"
HD = "kh2_fifth/remastered/map/bb15.map/-%d.dds"
MIDDLE = (0, 0)                      # cm, KH2's x and z: DATA, the walls lie the same way to both sides of it, and the ends too (2570)
ON = (0, 62)
BODY, ATTACK, CAMERA = 0x10, 0x80, 0  # the flag's bit that must be set
TOP, HIGH, OVER = 60.0, 1000.0, 160.0  # cm over the floor (TOP: ours, as depthsbake.py's; HIGH: ours, see camera; OVER: DATA type 11)
THING = 500.0                        # cm (ours): no wider than this = a thing of its own, not the room
STEPS = 72
ROCK = 3000.0                        # cm (ours): it takes in the whole bridge
NEAR = 6000.0                        # cm (ours): what begins nearer is drawn at its own size; it ends 76 m from the middle, as hb01's. The far part is drawn first: looked at offline
#                                      (56 places, up to 22 m high, 4 ways each), it never stands before a near one but for 12 of 40,000 dots.
SORA, BOSS = (0, -50), (0, -400)     # x, z: DATA ard/us/bb15.ard b_80
DRAGON = (250, -50, 1800)            # x, y, most |z|: DATA obj/B_EX130_LV99.mdlx, his script (the act with motions 207 to 209)
FLOOR = 0
UNDER, SIDE, END = 40.0, 760.0, 2500.0   # cm (ours): how deep under the floor, and how far out, a piece is surely covered by it (DATA: the drawn floor reaches 769, 2570)


def _room(p):
    """KH2's x, y (down), z -> left, up, ahead"""
    p = np.asarray(p, float)
    return np.stack([p[..., 0] - MIDDLE[0], -p[..., 1], MIDDLE[1] - p[..., 2]], -1)


def _slice(all_faces, bit, height):
    """[(left, ahead), (left, ahead)] where the faces cut the level plane so high over the floor"""
    return landbake.level([_room(f.p) for f in all_faces if f.group in ON and f.flag & bit == bit and abs(f.n[1]) <= 0.99], height)


def walls(all_faces, bit, height):
    ends = _slice(all_faces, bit, height)
    if not len(ends):
        raise ValueError("no walls in the room")
    # the line changes only where a wall ends or two of them cross: a look a hair to each side of every such place
    marks = [ends.reshape(-1, 2)]
    a, d = ends[:, 0], ends[:, 1] - ends[:, 0]
    for i in range(len(ends)):
        cross = d[i, 0] * d[:, 1] - d[i, 1] * d[:, 0]
        ok = np.abs(cross) > 1e-9
        w = a[ok] - a[i]
        t, u = (w[:, 0] * d[ok, 1] - w[:, 1] * d[ok, 0]) / cross[ok], (w[:, 0] * d[i, 1] - w[:, 1] * d[i, 0]) / cross[ok]
        t = t[(t >= 0) & (t <= 1) & (u >= 0) & (u <= 1)]
        marks.append(a[i] + d[i] * t[:, None])
    p = np.concatenate(marks)
    turn = np.unique(np.round(np.arctan2(p[:, 0], p[:, 1]) % (2 * np.pi), 9))
    turn = np.sort(np.concatenate([turn - 1e-7, turn + 1e-7]) % (2 * np.pi))
    r = landbake.hits(ends, turn)
    at = list(landbake.straight(np.stack([np.sin(turn) * r, np.cos(turn) * r], -1)))
    at.sort(key=lambda q: np.arctan2(q[0], q[1]) % (2 * np.pi))
    return [[_num(q[0]), _num(q[1])] for q in at]


def reach(corners):
    return landbake.numbers(landbake.around(landbake.line(corners)))


def lost(corners, edge):
    """how deep the 72 distances cut into the room at the most: from its corners to the line between their ends, cm"""
    w = 2 * np.pi * np.arange(STEPS) / STEPS
    a = np.stack([np.sin(w), np.cos(w)], -1) * np.array(edge, float)[:, None]
    d = np.roll(a, -1, 0) - a
    most = 0.0
    for q in np.array(corners, float):
        k = int(np.arctan2(q[0], q[1]) % (2 * np.pi) / (2 * np.pi / STEPS)) % STEPS
        out = -(d[k, 0] * (q - a[k])[1] - d[k, 1] * (q - a[k])[0]) / np.hypot(*d[k])   # (they go round to the left: ahead x left is up)
        most = max(most, -out)
    return round(float(most), 1)


def rock(all_faces):
    out = []
    for f in all_faces:
        if abs(f.n[1]) < 0.5 and f.flag & ATTACK and f.group in ON and f.p[:, 1].min() < 0:
            p = _room(f.p)
            if _nearest(p[None])[0] > ROCK:
                continue
            out.append(landbake.numbers(landbake.open_side(f, p)))
    return out


def _nearest(p):
    """triangles or squares (n, k, 3) -> how near each comes to the middle, seen from above"""
    q, near = p[..., (0, 2)].astype(float), np.inf
    for k in range(q.shape[1]):
        a, d = q[:, k], q[:, (k + 1) % q.shape[1]] - q[:, k]
        t = np.clip(-(a * d).sum(1) / np.maximum((d * d).sum(1), 1e-9), 0, 1)
        near = np.minimum(near, np.hypot(*(a + d * t[:, None]).T))
    return near


def layers(data):
    """[layer] with pic = (the texture part's name, its number); in drawing order. "far" = nothing of it is nearer than NEAR to the middle"""
    there = {i for number, row in townpicture.groups(data) if number in ON for i in row}
    got = landbake.Layers()
    for name in ("SK0", "MAP"):
        tim = _part(data, 7, name)
        areas, move = kh2map.areas(tim), kh2map.scrolls(tim)
        for i, c in enumerate(kh2map.chunks(_part(data, 4, name))):
            if name == "MAP" and i not in there:
                continue
            pos = c.pos - np.array([MIDDLE[0], 0, -MIDDLE[1]], float)
            if name == "SK0":
                got.add("sky", name, c, areas, move, pos)
                continue
            far, seen = _nearest(pos) >= NEAR, ~_hidden(pos)
            got.add("far", name, c, areas, move, pos, seen & far)
            got.add("floor" if c.shade and not c.alpha else "near", name, c, areas, move, pos, seen & ~far)
    return landbake.whole(got.rows())


def _hidden(pos):
    """what no fighter can see: close under the floor, inside the bridge's own outline"""
    x, y, z = (np.abs(pos[..., k]) for k in range(3))
    return (pos[..., 1].max(1) < FLOOR) & (y.max(1) < UNDER) & (x.max(1) < SIDE) & (z.max(1) < END)


def camera(all_faces):
    low, high = walls(all_faces, CAMERA, TOP), walls(all_faces, CAMERA, HIGH)
    row = {"low": low, "high": high, "from": _num(OVER)}
    stand = bodies(all_faces)
    if stand:
        row["bodies"] = stand
    return {"cam": reach(low), "camera": row}


def mesh(data, around):
    """the camera's own faces (D-BOSS-600): low wall, bevel, statues and posts as they lean; a Jump takes Sora up to HIGH and more"""
    got = landbake.mesh(data, _room, lambda f: f.group in ON, np.abs(around).max(0), 3000.0)
    return {"mesh": got} if got else {}


def bodies(all_faces):
    """[[top, left, ahead, left, ahead, ..], ..] cm: what stands by itself between the low line and the high one, in the camera's mesh too (DATA type 11: the six statues, the gate's two
    posts), as upright bodies: its outline from above, corners in turn, and its top. (Ours: straight up; DATA: the statues lean in over their last 90 cm)"""
    p = [_room(f.p) for f in all_faces if f.group in ON]
    root = list(range(len(p)))

    def find(i):
        while root[i] != i:
            i = root[i]
        return i
    at = {}
    for i, q in enumerate(p):
        for v in q:
            root[find(i)] = find(at.setdefault(tuple(np.round(v).astype(int)), i))
    out = []
    for r in sorted({find(i) for i in range(len(p))}):
        v = np.concatenate([p[i] for i in range(len(p)) if find(i) == r])
        if v[:, 1].min() <= OVER < v[:, 1].max() < HIGH and np.ptp(v[:, 0]) < THING and np.ptp(v[:, 2]) < THING:
            out.append([_num(v[:, 1].max())] + [_num(c) for q in _outline(v[:, [0, 2]]) for c in q])
    return sorted(out)


def _outline(p):
    """the convex outline of points, turning from left to ahead"""
    p = sorted({(round(float(a), 1), round(float(b), 1)) for a, b in p})

    def half(points):
        out = []
        for q in points:
            while len(out) > 1 and (out[-1][0] - out[-2][0]) * (q[1] - out[-2][1]) - (out[-1][1] - out[-2][1]) * (q[0] - out[-2][0]) <= 0:
                out.pop()
            out.append(q)
        return out[:-1]
    return half(p) + half(p[::-1])


def bake(kh2, out, ps2=False, log=print):
    data = landbake.read(kh2, MAP)
    rows = layers(data)
    bodies = depthsbake.faces(_part(data, 6, None))
    around = walls(bodies, BODY, TOP)
    edge = reach(around)
    x, y, z = DRAGON
    row = {"source": "ps2" if ps2 else "pc", "r": round(max(np.hypot(*q) for q in around)), "back": list(_part(data, 14, None)[:3]), "middle": list(MIDDLE), "floor": FLOOR,
           "walls": around, "edge": edge, "cut": lost(around, edge), "rock": rock(bodies),
           "places": {k: [_num(v + 0.0) for v in _room((q[0], 0, q[1]))] for k, q in (("boss", BOSS), ("sora", SORA))},
           "dragon": {"left": x - MIDDLE[0], "up": -y, "ahead": [MIDDLE[1] - z, MIDDLE[1] + z], "beside": "left"}}
    pics = landbake.Pictures(data, kh2, out, ps2, "xaldin", HD)
    row["layers"] = pics.use(rows, sorted({l["pic"] for l in rows}, key=pics.place))
    landbake.optional(row, "Xaldin", (("the camera's walls", lambda: camera(depthsbake.faces(_part(data, 11, None)))), ("the camera's own faces", lambda: mesh(data, around) if "camera" in row else {}),
                                      ("the figures' colours", lambda: {"light": landbake.light(data, _room)})), log)
    row["pics"] = pics.rows
    return row
