"""KH2's parked skateboards and the rails one grinds on, out of an area's lists of things -> ground.json (bake.py): part of the ground's table, so everybody has the
same. Units and axes of Garry's Mod, the area's own middle; each only where the area has it.

  boards   [x, y, z, yaw, deck]     yaw = where a rider looks, as an entry's (EXE); deck: builder/deck/roster.py
  rails    [[x, y, z], ..]          straight from point to point; a rail's number is its place in the list, from 1
  rail_at  [[x, y, z, yaw, along, across, up], ..]   a rail's boxes (middle, turn as an exit's, half sizes): "Grind" is offered only in one, and in several the last one's of the list
Which (DATA .ard, BAR type 12, the lists; a row: OpenKH SpawnPoint):
  a rail   a row of kind 10. Who stands in one of its boxes has that row's first way as his rail (EXE: each step none, then every row in turn, EXE with
           the box EXE case 9 -> the player's +0xDDC; EXE "Grind" -> EXE). All other ways are walks of people and Heartless, the tram's, the camera's. A way's flags: 1 = it goes round, 2 = straight, no curve (EXE);
           all of the town's rails are straight, and the one that goes round (the Struggle's ring) has its first point again as its last: like any other it ends there,
           both ways
  a board  a thing of one of the eight kinds that comes only through one door (how it comes = 1, which = the door he came in by: EXE). KH2 so sets down one, beside the
           door he used; with several players there are all of them (ours). Two within a metre (Back Alley, two doors side by side): the first. Doors that are only the story's and jobs' are none
LISTS: which lists are there in free play, by the rule of tools/town/freeplay.py (the map program KH2's story ends on; test_town_skate.py compares). In the Tunnelway
that program has none, though others have.
"""
import math
import struct

import numpy as np

from arena import kh2map
from town import ground

OBJECTS = ground.BOARDS
LISTS = {"tt03": (("m_94",), ()), "tt04": (("m_94", "m_95"), ("m_99",)), "tt05": (("m_96", "m_97"), ("m_99",)), "tt06": (("m_94", "m_95"), ("m_99",)),
         "tt07": (("m_94", "m_95"), ("m_99",)), "tt08": (("m_94",), ()), "tt09": (("m_94", "m_95"), ("m_99",)), "tt37": (("m_94",), ("m_99",))}   # (its boards', its rails')
RAIL, DOOR = 10, 1
APART = 100.0      # cm (ours)


def _rows(b):
    """yields (kind, [(object, (x, y, z), turn, how it comes, which)], [(flags, points)], [(shape, (x, y, z), turn, half sizes)])"""
    p = 8
    for _ in range(struct.unpack_from("<i", b, 4)[0] if len(b) >= 8 else 0):
        kind, _f, _i, ne, na, nw, nr, ns = struct.unpack_from("<BBhhhhhh", b, p)
        p += 0x2C
        things = []
        for _ in range(ne):
            e = struct.unpack_from("<I6fBB", b, p)
            things.append((e[0], e[1:4], e[5], e[7], e[8]))
            p += 64
        boxes = []
        for _ in range(na):
            a = struct.unpack_from("<hh9f", b, p)
            boxes.append((a[0], a[2:5], a[9], a[5:8]))
            p += 64
        ways = []
        for _ in range(nw):
            _id, n, flags = struct.unpack_from("<hhB", b, p)
            ways.append((flags, [struct.unpack_from("<3f", b, p + 8 + 12 * k) for k in range(n)]))
            p += 8 + 12 * n
        p += 16 * nr + 8 * ns
        yield kind, things, ways, boxes


def _lists(ard, names):
    there = {n: b for t, n, b in kh2map.parts(ard) if t == 12}
    return [r for n in names if n in there for r in _rows(there[n])]


def has(ard, name):
    """(has this list a board, a rail)"""
    rows = _lists(ard, (name,))
    return any(t[0] in OBJECTS for _k, ts, _w, _b in rows for t in ts), any(k == RAIL and w for k, _t, w, _b in rows)


def _near(points):
    if not np.abs(np.array(points, float) / ground.K).max() <= ground.WIDE:   # (nan fails too)
        raise ValueError("a board or a rail lies nowhere")


def table(a, ard, lists=None):
    boards, rails, rail_at, at = [], [], [], []
    own, ways = lists or LISTS.get(a.key, ((), ()))
    for _k, things, _w, _b in _lists(ard, own):
        for what, place, turn, how, door in things:
            if what not in OBJECTS or how != DOOR or door not in a.doors:
                continue
            _near([place])
            if not abs(turn) <= 100:
                raise ValueError("a board that looks nowhere")
            if any(math.dist(place, q) < APART for q in at):
                continue
            at.append(place)
            boards.append(ground._nums(ground.gmod(place), (math.degrees(turn) + 180) % 360) + [OBJECTS[what]])
    for kind, _t, ws, boxes in _lists(ard, ways):
        if kind != RAIL or not ws:
            continue
        points = ws[0][1]
        _near(points)
        if len(points) < 2 or any(math.dist(p, q) < 1 for p, q in zip(points, points[1:])):
            raise ValueError("a rail without a length")
        if not boxes:
            continue                                  # nobody can ever stand in it
        for shape, mid, turn, half in boxes:
            _near([mid, half])
            if shape != 0 or not abs(turn) <= 100 or not min(half) > 0:
                raise ValueError("a rail's box is none")
        rails.append([ground._nums(ground.gmod(p)) for p in points])
        rail_at.append([ground._nums(ground.gmod(mid), math.degrees(turn) % 360, [half[2] / ground.K, half[0] / ground.K, half[1] / ground.K]) for _s, mid, turn, half in boxes])
    return {k: v for k, v in (("boards", boards), ("rails", rails), ("rail_at", rail_at)) if v}
