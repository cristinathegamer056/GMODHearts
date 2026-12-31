"""Larxene's room (map/hb33.map), from the player's own files: the round marble floor, its pillars, the sky round it, and the line of its wall. KH2-derived output.

  bake(kh2, out, ps2)  the arena.json entry; writes larxene_* into out

entry = {source, r: cm, back: [0, 0, 0], middle: [0, 0], edge, cam: 72 distances (cm) from the middle to the wall that stops bodies / the camera, every 5 degrees, from straight
         ahead turning to the left (cam is missing when it cannot be read), rock, pics, layers: all as depthsbake.py has them (its parts "sky", "floor", "near"; no "far"),
         places: {boss, sora: [left, up, ahead], cm: where they stand at the start}}
  places    cm from the middle on the floor: LEFT, up, ahead. Ahead = from Sora's place at the start to hers, as in the other rooms. DATA ard/us/hb33.ard b_81: she (-138, 0, -138),
            Sora (110, 0, 110), so ahead = KH2's (-1, -1): the room is turned by 225 degrees against KH2's x and z. Everything her script counts, it counts from (0, 0) (DATA B_EX400.bdx)
  axes      in the file's collision and places x right, y down, z ahead; in its models x the same, y up, z backwards (depthsbake.py, town/objects.py)
What is there: the groups 0 (always) and 1: DATA ard/us/hb33.ard, program 0x94 of "map", MapVisibility 3 = bits 0 and 1. Groups 2 and 3 are a larger floor (r 1000) with its
  own pillars and walls, for other fights in the same file: left out.
sky: the dome (r 4619 cm) and eight see-through layers inside it whose pictures move, in KH2's order. All of it lies farther out than the camera and the pillars ever are, so
  nothing near can stand behind it. The file has no sky part (SK0) and no colours for figures (types 14, 15): nothing to give on, `light` is missing.
floor: flat, at 0, drawn to r 800.5; the wall (type 6, bit 4) has 24 sides, corners at 849. The ground goes on to it, not drawn (DATA, both).
near: four pillars (r 67 cm, their middles 900 from the room's), an object of its own in the file (BOB), and under each the shaft that fades into the dark (a second one).
  They have no motion; the light on them moves (their pictures do). The pillars have the bit that lets one see Sora through them (bgobj.py look 1), the shafts have not (DATA, both): their
  layers name the places, spots = [[left, ahead, low, high], ..] in cm (cl_arena.lua, D-BOSS-388). The camera's wall (type 11) is 1255 away: it does go round and into them, as KH2's.
rock: DATA type 6, bit 7: upright faces round the pillars, up to 6 m. They stop attacks, not bodies.
"""
import math
import struct

import numpy as np

from arena import bgobj, depthsbake, kh2map, landbake
from arena.roombake import _part
from town import picture as townpicture

MAP = "kh2_fifth/original/map/hb33.map"
HD = "kh2_fifth/remastered/map/hb33.map/-%d.dds"
ON = (0, 1)
BOSS, SORA = (-138.0, 0.0, -138.0), (110.0, 0.0, 110.0)      # DATA ard/us/hb33.ard b_81
NEAR = 1500.0                        # cm (ours): what lies wholly farther from the middle is sky. DATA: the nearest of it begins at 1565, the pillars end at 967 from above
UPRIGHT = 1e-3                       # rad: a pillar tilted by more is not hers (DATA: 1e-16)
_a = np.array([BOSS[0] - SORA[0], BOSS[2] - SORA[2]]) / math.hypot(BOSS[0] - SORA[0], BOSS[2] - SORA[2])
# the file's x, y down, z -> left, up, ahead
AXES = np.array([[-_a[1], 0.0, _a[0]], [0.0, -1.0, 0.0], [_a[0], 0.0, _a[1]]])
MODEL = np.array([1.0, -1.0, -1.0])  # a model's x, y up, z backwards -> the file's


def _turned(p):
    return p @ AXES.T


def _faces(part):
    """the faces of her groups as depthsbake's reach() and rock() want them: round its own middle, in its axes"""
    shift, turn = np.array([depthsbake.MIDDLE[0], 0.0, depthsbake.MIDDLE[1]]), np.diag([-1.0, -1.0, 1.0]) @ AXES
    return [f._replace(p=f.p @ turn.T + shift, n=f.n @ turn.T, group=0) for f in depthsbake.faces(part) if f.group in ON]


def layers(data):
    """sky and floor"""
    there = {i for number, row in townpicture.groups(data) if number in ON for i in row}
    tim, got = _part(data, 7), landbake.Layers()
    areas, moves = kh2map.areas(tim), kh2map.scrolls(tim)
    for i, c in enumerate(kh2map.chunks(_part(data, 4, "MAP"))):
        if i in there:
            pos = _turned(c.pos * MODEL)
            got.add("sky" if np.linalg.norm(pos, axis=-1).min() >= NEAR else "floor" if c.shade and not c.alpha else "near", "MAP", c, areas, moves, pos)
    return landbake.whole(got.rows())


def pillars(data):
    """the objects where they stand, as layers; pic = (the object's number, the picture's)"""
    found, solid, clear, through = bgobj.objects(data), {}, [], {}
    models = [bgobj.model(t.model) for t in found]
    at = [q for q in bgobj.places(_part(data, 21, None)) if q.group in ON]
    for n, (t, m) in enumerate(zip(found, models)):
        spots = []
        for q in at:
            if q.model == n:
                if max(abs(q.turn[0]), abs(q.turn[2])) > UPRIGHT or q.size != (1, 1, 1) or q.motion >= 0:
                    raise ValueError("a pillar that is tilted, moves or has another size")
                c, s = math.cos(q.turn[1]), math.sin(q.turn[1])
                spots.append((np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]), np.array(q.at)))
        if len(m.bones) != 1 or m.bones[0].rest != (1, 1, 1, 0, 0, 0, 0, 0, 0) or t.tim is None:
            raise ValueError("a pillar of another kind")
        if not spots:
            continue
        areas, moves = kh2map.areas(t.tim), kh2map.scrolls(t.tim)
        first, seen = len(clear), [q for q in at if q.model == n]
        for p in m.pieces:
            if p.add:
                raise ValueError("a pillar's piece of an unknown kind")
            got = [(_turned(p.pos * MODEL @ turn.T + to), p.uv, p.rgba) for turn, to in spots]
            row = ("near", p.clear, False, False, (n, p.tex), landbake.moved(p.scroll, moves), areas[p.tex])
            if p.clear:
                clear.append(row + (got,))
            else:
                solid.setdefault(row[4:6], row + ([],))[-1].extend(got)
        if all(q.look & 1 for q in seen):                              # (only some of them: not known, so none)
            up = np.concatenate([p.pos[..., 1].ravel() for p in m.pieces])
            spots = [[round(float(x), 1) + 0.0 for x in (*_turned(np.array(q.at))[[0, 2]], up.min() - q.at[1], up.max() - q.at[1])] for q in seen]
            through.update({id(r[-1]): spots for r in [*clear[first:], *(r for k, r in solid.items() if k[0][0] == n)]})
    if not solid:
        raise ValueError("no pillars")
    return [dict(landbake.layer(*x), **({"spots": through[id(x[-1])]} if id(x[-1]) in through else {})) for x in [*solid.values(), *clear]]


def bake(kh2, out, ps2=False, log=print):
    data = landbake.read(kh2, MAP)
    bodies = _faces(_part(data, 6, None))
    edge = depthsbake.reach(bodies, depthsbake.BODY)
    put = lambda p: [round(float(x), 1) + 0.0 for x in _turned(np.array(p))]   # noqa: E731
    row = {"source": "ps2" if ps2 else "pc", "r": round(max(edge)), "back": [0, 0, 0], "middle": [0, 0], "edge": edge, "rock": depthsbake.rock(bodies),
           "places": {"boss": put(BOSS), "sora": put(SORA)}}
    try:
        things = {n: (t.tim, t.first) for n, t in enumerate(bgobj.objects(data)) if t.tim is not None}
    except (ValueError, IndexError, struct.error):                       # (pillars() says it)
        things = {}
    pics = landbake.Pictures(data, kh2, out, ps2, "larxene", HD, things=things, once=True)
    row["layers"] = pics.use(layers(data))
    landbake.optional(row, "Larxene", (("the camera's walls", lambda: {"cam": depthsbake.reach(_faces(_part(data, 11, None)), depthsbake.CAMERA)}),
                                       ("its pillars", lambda: {"layers": row["layers"] + pics.use(pillars(data))})), log)
    row["pics"] = pics.rows
    return row
