"""Saix's room, Addled Impasse (map/eh15.map), from the player's own files: the hall behind the round window front, its pit, the city, sky and moon outside as layers, and the line of its
walls. The entry is the same as Sephiroth's (depthsbake.py has every field); KH2-derived output.

  layers(data)         [layer] with pic = (the texture part's name, its number); in drawing order
  bake(kh2, out, ps2)  the arena.json entry; writes saix_* into out

What is more, or other, than in Sephiroth's:
  walls     his room's exact line, corners, as Xaldin's: THE edge. `edge` is the same as 72 distances, which run up to 36 cm inside the pipes at the right wall and cut 46 cm off at the pit
  camera    {low, high: corners, from: cm} as Xaldin's: the rail round the pit leans toward the room up to `from`; over that the eye may go on to the pit's rim
  layers    add = its light is added (the moon's beam). part "floor" also has see-through layers: KH2's floor is in places a solid one 5 cm lower (it takes no shadows: `shade`) or a hole with
            pipes, under thin sheets at 0 that do take them. KH2 draws all that is solid first. So: floor solid, near solid, floor see-through, the shadows, near see-through
  places    {boss, sora, friends}: where they stand at the start, left, up, ahead from the middle
  moon      [left, up, ahead]: what he looks at when he calls the moon, a place of his script; a direction, it is far outside
What is there: the drawing groups ON: DATA ard/us/eh15.ard, "map" program 0x66 (the Data fight; 0x38, the story's, has the same), command 1 = bits 0 to 8, 10, 11 and 62.
MIDDLE: his place at the start (DATA the same file, b_80). The largest free circle lies round it too, 1,085 cm.
Axes: the model's are x KH2's right, y up, z KH2's BACKWARDS, as in Sephiroth's (DATA: the drawn pit and the pit's walls lie on each other only so).
edge: the raised block 7 m from (0, 0) is a round pit with a rail, 820 cm wide to each side of (0, -1500). DATA type 6: an invisible wall (0x172) stands on its rim from the floor to 27 m,
  so nobody gets onto it: its front is a part of the edge, like any wall, and not a thing in the ring. Beside it the way to the back is shut while group 62 is there (one face, 0x972).
rock: bit 7 stops attacks, and that wall on the rim has it not. The rail has it (0x82, 170 cm): what he throws low breaks on the rail, higher it flies over the pit, as in KH2. Given are the
  faces that come nearer than BEHIND to the edge: the back way's are out of every fighter's reach and would be half of the work (446 faces, 248 of them near)
walls: DATA type 6, flag bit 4, cut at 60 cm; from the floor to 120 cm they are the same, at 150 one pipe leans 4 cm in. In a room where they do not close there are only the 72 distances.
cam: the camera's own walls (type 11) have no such shut way: KH2's eye may go in there.
camera: DATA type 11. low: cut at 60 cm. high: free of all that stands between RAIL and EYE over the floor, at once (the pipes lean in and out), so it is up to 1 m before a wall where a pipe
  passes over or under. The way back ends at SHUT (ours: no eye comes so far), and both lines have so few corners that one text holds them (core/ringedge.lua): made simpler only by cutting
  into the room, up to SLACK. Over EYE a pipe may stand farther in (not measured): only an eye that is up there in a jump could meet it.
mesh: the same walls as they are, face by face (landbake.mesh): they hold the eye, the two lines are for a build or a moment without them.
Left out: the groups that are not there (the moon as it breaks up: 12). Else there is next to nothing that no eye sees: of the 26,028 triangles 22,649 were seen from 144 places in the hall
  (drawn offline, 2026-12-29), the rest lies scattered among them. Not made: the light that marks the shut way (type 18, effect 2, group 62).
light: BAR types 14 and 15: the hall has no face of its own, so everybody has the first colour; the faces are the back way's.
"""
import math

import numpy as np

from arena import depthsbake, kh2map, landbake, shine
from arena.roombake import _part
from town import picture as townpicture

MAP = "kh2_fifth/original/map/eh15.map"
HD = "kh2_fifth/remastered/map/eh15.map/-%d.dds"
MIDDLE = (0, 400)                    # cm, KH2's x and z. DATA ard/us/eh15.ard b_80: his place
ON = tuple(range(9)) + (10, 11, 62)  # DATA ard/us/eh15.ard (above)
SORA = (0, 0, 50)                    # DATA ard/us/eh15.ard, b_80: 0x236; KH2's x, y, z
FRIENDS = ((-100, 0, -50), (100, 0, -50))   # DATA the same, b_80: 0x237, 0x238
MOON = (-35000, 0, 50000)            # DATA B_EX160_LV99.mdlx, his script (long_idle)
NEAR = 4000.0                        # cm (ours): what begins nearer is drawn at its own size. DATA: the hall ends 35 m from the middle, the city begins farther out
HOLES = 64                           # of 255 (ours): a solid piece's picture has holes only where its alpha is less. DATA: the lamp's HD picture has 105 and more, without a hole
FLAT = 5.0                           # cm: a piece that keeps so near to 0 is the floor's. DATA: the solid one under the sheets lies at -5
BEHIND = 300.0                       # cm (ours): the pit's near rail and all that stands at the walls
PARTS = landbake.PARTS
RAIL = 130                           # cm. DATA map/eh15.map type 11: the lean faces round the pit end there, 40 cm farther out than at the floor
EYE = 520.0                          # cm: the highest eye behind one who stands. EXE: 170 - 150 + (500 - 250)^2 x 0.008
SHUT = ((-450, -1900), (-1600, -1900))   # left, ahead (ours): across the way back, 7 m and more from every place a fighter gets to; the eye is at most 5 m behind him (EXE)
CORNERS, SLACK = 38, 30.0            # (ours) of the high line; cm (measured: 28.5)


def _there(part):
    """the part's faces as depthsbake.py reads them: moved so that our middle lies on its, group 0 = there in this fight, 1 = not"""
    move = np.array([depthsbake.MIDDLE[0] - MIDDLE[0], 0.0, depthsbake.MIDDLE[1] - MIDDLE[1]])
    return [f._replace(p=f.p + move, group=0 if f.group in ON else 1) for f in depthsbake.faces(part)]


def _place(p):
    """KH2's x, y (down), z -> left, up, ahead from the middle"""
    return [MIDDLE[0] - p[0], 0 - p[1], p[2] - MIDDLE[1]]


def _turned(p):
    """the model's axes -> the room's: left, up, ahead, from the middle on"""
    return np.stack([MIDDLE[0] - p[..., 0], p[..., 1], -p[..., 2] - MIDDLE[1]], -1).astype(np.float64)


def layers(data, shine=()):
    """shine: the numbers of the room's own pieces that glow (shine.py)"""
    there = {i for number, row in townpicture.groups(data) if number in ON for i in row}
    got = landbake.Layers()
    for name in ("SK0", "MAP"):
        tim = _part(data, 7, name)
        areas, move = kh2map.areas(tim), kh2map.scrolls(tim)
        for i, c in enumerate(kh2map.chunks(_part(data, 4, name))):
            if name == "MAP" and i not in there:
                continue
            pos = _turned(c.pos)
            if name == "SK0":
                got.add("sky", name, c, areas, move, pos)
                continue
            far = np.hypot(pos[..., 0], pos[..., 2]).min(1) >= NEAR
            flat = c.shade and not c.alpha or bool((np.abs(pos[~far][..., 1]) <= FLAT + 0.01).all())
            got.add("far", name, c, areas, move, pos, far, i in shine)
            got.add("floor" if flat else "near", name, c, areas, move, pos, ~far, i in shine)
    return landbake.whole(got.rows())


def _past(edge, p):
    """places (n, 2: left, ahead) -> how far each is outside the edge, 0 = inside"""
    w = np.arange(len(edge)) * 2 * math.pi / len(edge)
    a = np.stack([np.sin(w), np.cos(w)], -1) * np.array(edge)[:, None]
    d = np.roll(a, -1, 0) - a
    q = p[:, None] - a
    off = q - d * np.clip((q * d).sum(-1) / (d * d).sum(-1), 0, 1)[..., None]
    k = np.floor(np.arctan2(p[:, 0], p[:, 1]) / (2 * math.pi) * len(edge)).astype(int) % len(edge)
    e, s = d[k], p - a[k]
    return np.where(e[:, 0] * s[:, 1] - e[:, 1] * s[:, 0] > 0, np.hypot(off[..., 0], off[..., 1]).min(1), 0)


def _polys(data, part, bit):
    """the corners of what is no floor, in the room's axes"""
    return [np.stack([MIDDLE[0] - f.p[:, 0], -f.p[:, 1], f.p[:, 2] - MIDDLE[1]], -1) for f in depthsbake.faces(_part(data, part, None))
            if f.group in ON and f.flag & bit == bit and abs(f.n[1]) <= 0.99]


def walls(data):
    line = landbake.straight(landbake.outline(landbake.level(_polys(data, 6, depthsbake.BODY), depthsbake.TOP)))
    return {"walls": [landbake.numbers(p) for p in line], "r": round(float(np.hypot(*line.T).max()))}


def camera(data):
    faces = _polys(data, 11, depthsbake.CAMERA)
    high, _ = landbake.fewer(landbake.straight(landbake.outline(np.concatenate([landbake.swept(faces, RAIL + 0.5, EYE), np.array([SHUT], float)]))), CORNERS)
    high = np.round(high, 1)
    low = landbake.straight(landbake.outline(np.concatenate([landbake.level(faces, depthsbake.TOP), landbake.line(high)])))
    return {"camera": {"low": [landbake.numbers(p) for p in low], "high": [landbake.numbers(p) for p in high], "from": RAIL}}


def mesh(data, edge):
    """the camera's own faces (D-BOSS-600). `camera`'s high line is up to SLACK, at a pipe up to 1 m, inside them: with Sora at a wall the eye was 10 cm behind him, by KH2's faces 1 m"""
    got = landbake.mesh(data, lambda p: np.stack([MIDDLE[0] - p[:, 0], -p[:, 1], p[:, 2] - MIDDLE[1]], -1), lambda f: f.group in ON, (max(edge), max(edge)))
    return {"mesh": got} if got else {}


def _near_rock(rock, edge):
    out = []
    for f in rock:
        p = np.array(f, float).reshape(-1, 3)[:, (0, 2)]
        along = np.concatenate([p + (np.roll(p, -1, 0) - p) * t for t in np.arange(0, 1, 0.125)])
        if _past(edge, along).min() <= BEHIND:
            out.append(f)
    return out


def light(data):
    return landbake.light(data, lambda p: np.stack([MIDDLE[0] - p[:, 0], -p[:, 1], p[:, 2] - MIDDLE[1]], -1), lambda f: f.group in ON)


def bake(kh2, out, ps2=False, log=print):
    data = landbake.read(kh2, MAP)
    rows = layers(data, shine.room(kh2, MAP, data, log))
    bodies = _there(_part(data, 6, None))
    edge = depthsbake.reach(bodies, depthsbake.BODY)
    row = {"source": "ps2" if ps2 else "pc", "r": round(max(edge)), "back": [0, 0, 0], "middle": list(MIDDLE), "edge": edge, "rock": _near_rock(depthsbake.rock(bodies), edge),
           "places": {"boss": [0, 0, 0], "sora": _place(SORA), "friends": [_place(p) for p in FRIENDS]}, "moon": _place(MOON)}
    pics = landbake.Pictures(data, kh2, out, ps2, "saix", HD, HOLES)
    row["layers"] = pics.use(rows, sorted({l["pic"] for l in rows}, key=pics.place))
    row["pics"] = pics.rows
    landbake.optional(row, "Saix", (("its exact walls", lambda: walls(data)), ("the camera's walls", lambda: {"cam": depthsbake.reach(_there(_part(data, 11, None)), depthsbake.CAMERA)}),
                                    ("the camera's exact walls", lambda: camera(data) if "cam" in row else {}),
                                    ("the camera's own faces", lambda: mesh(data, edge) if "camera" in row else {}),
                                    ("the figures' colours", lambda: {"light": light(data)})), log)
    return row
