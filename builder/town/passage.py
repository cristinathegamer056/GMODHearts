"""Passages that KH2 built twice, once in each of two areas: one can walk through them, when the two areas are laid as KH2 has them. Called by bake.py.

  join(a, b) -> {key of a: row, key of b: row}    a, b = (key, KH2's number of the area, map file, its ground table). ValueError: no such passage, or one that cannot be walked through
  row = {to: the other's key, at: [x, y, z] where the other's middle lies in this area's axes, line: [x, y, z, nx, ny, wide, deep, low, high], gates: [numbers of body, from 1], walls: [faces],
         attack, camera: [numbers of those lists]}
        line    the middle of the passage, the way out of this area (nx, ny), half its width, half its length (from one closing wall to the other), its height over z
        gates   the faces of this area's body that close it (kind x): they are left out while the other area stands
        walls   faces that stand only then: the passage's sides
        attack, camera   the faces of these lists that stand across the way: left out while the other area stands
Nothing about where areas lie stands in here: it comes from the player's files. Both files have the same triangles of the passage; the distance that most
of them agree on is the distance of the two areas (DATA: five of the town's doors are so, none of them turned).
"""
import collections

import numpy as np

from arena import kh2map
from town import ground

NEAR = 900.0          # u round the exit: where triangles are compared
EDGE = 12.0           # u: a triangle with a shorter side is not compared
VOTES, MORE = 40, 2   # so many equal triangles at least, and so many times as many as for the next best distance (ours; DATA: the closest of the five has nearly 3)
HEIGHTS = (20.0, 40.0, 64.0)   # u over the ground: where somebody who walks through would meet a wall
SPARE = 40.0          # u: the passage's sides beyond the exits' own width (ours)


def _drawn(data, at):
    """(n, 3, 3): the triangles near an exit, each one's corners in an order of their own"""
    b = [b for t, n, b in kh2map.parts(data) if t == 4 and n == "MAP"]
    if not b:
        raise ValueError("no picture model")
    p = np.concatenate([c.pos for c in kh2map.chunks(b[0])]).astype(float).reshape(-1, 3)
    t = (np.stack([-p[:, 2], -p[:, 0], p[:, 1]], -1) / ground.K).reshape(-1, 3, 3)
    t = t[np.abs(t.mean(1) - at)[:, :2].max(1) < NEAR]
    t = t[np.linalg.norm(t - np.roll(t, 1, 1), axis=2).min(1) > EDGE]
    order = np.lexsort(tuple(np.round(t[..., k]) for k in (2, 1, 0)))
    return np.take_along_axis(t, order[..., None], 1)


def _apart(a, b):
    """where b's middle lies in a's axes, by the triangles both have"""
    seen, votes = collections.defaultdict(list), collections.defaultdict(list)

    def shape(t):
        return map(tuple, np.round(np.concatenate([t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]], -1)).astype(int).tolist())
    for t, k in zip(b, shape(b)):
        seen[k].append(t[0])
    for t, k in zip(a, shape(a)):
        for q in seen.get(k, ()) if len(seen.get(k, ())) <= 8 else ():
            votes[tuple(np.round((t[0] - q) / 2).astype(int).tolist())].append(t[0] - q)
    best = sorted(votes, key=lambda k: -len(votes[k]))
    if not best:
        raise ValueError("no passage in both files")
    near = [v for k in votes if max(abs(x - y) for x, y in zip(k, best[0])) <= 1 for v in votes[k]]
    other = max([len(votes[k]) for k in best if max(abs(x - y) for x, y in zip(k, best[0])) > 1], default=0)
    if len(near) < VOTES or len(near) < MORE * other:
        raise ValueError("no passage in both files (%d equal triangles, %d elsewhere)" % (len(near), other))
    near = np.array(near)          # (the most crowded place among them, not their middle: small equal pieces lie beside each other)
    crowd = [(np.abs(near - v).max(1) < 0.1).sum() for v in near]
    v = near[int(np.argmax(crowd))]
    return np.median(near[np.abs(near - v).max(1) < 0.1], 0)


def _exit(t, to):
    e = [e for e in t["exits"] if e[0] == to]
    if len(e) != 1:
        raise ValueError("%d exits from %s to area %d" % (len(e), t["key"], to))
    return e[0]


def _faces(t, leave, at=(0, 0, 0)):
    out = []
    for i, f in enumerate(t["body"]):
        if i + 1 not in leave:
            p = np.array(f[1:], float).reshape(-1, 3) + at
            n = np.cross(p[1] - p[0], p[2] - p[0])
            out.append(ground.Face(p, n / np.linalg.norm(n), 0, 0))
    return out


def _box(e):
    return dict(at=np.array(e[1:4]), yaw=e[4], half=e[5:8])


def _gates(t, e):
    """the closing walls in this exit's box"""
    got = ground.gates(_faces(t, ()), [_box(e)])
    return sorted(i + 1 for i in got if t["body"][i][0] == "x")


def join(a, b):
    (ka, na, da, ta), (kb, nb, db, tb) = a, b
    ea, eb = _exit(ta, nb), _exit(tb, na)
    at = _apart(_drawn(da, np.array(ea[1:4])), _drawn(db, np.array(eb[1:4])))
    ga, gb = _gates(ta, ea), _gates(tb, eb)
    if not ga or not gb:
        raise ValueError("no wall that closes the passage")
    p, q = np.array(ea[1:4]), np.array(eb[1:4]) + at
    yaw = np.radians(ea[4])
    n = np.array((-np.sin(yaw), np.cos(yaw)))
    deep = float((q - p)[:2] @ n) / 2
    if deep < 0:
        n, deep = -n, -deep
    mid = (p + q) / 2
    wide = abs(float((q - p)[:2] @ (-n[1], n[0]))) / 2 + max(ea[5], eb[5]) + SPARE
    low, high = min(p[2] - ea[7], q[2] - eb[7]) - mid[2], max(p[2] + ea[7], q[2] + eb[7]) - mid[2]

    def sides(t, o):
        """KH2 lets nobody get this far on foot, so its walls for bodies have gaps here; those that stop attacks have none. Not the ends'"""
        out = []
        for f in t["attack"]:
            c = np.array(f[1:], float).reshape(-1, 3)
            along, across = (c[:, :2] + o[:2] - mid[:2]) @ n, (c[:, :2] + o[:2] - mid[:2]) @ (-n[1], n[0])
            z = np.cross(c[1] - c[0], c[2] - c[0])
            if abs(z[2]) < ground.FLOOR * np.linalg.norm(z) and along.min() < deep and along.max() > -deep and across.min() < wide and across.max() > -wide and f not in t["body"]:
                out.append(["w"] + f[1:])
        ends = ground.gates(_faces({"body": out}, (), o), [_box(ea), dict(_box(eb), at=q)])
        return [f for i, f in enumerate(out) if i not in ends]
    wa, wb = sides(ta, np.zeros(3)), sides(tb, at)
    both = _faces(ta, ga) + _faces(tb, gb, at) + _faces({"body": wa}, ()) + _faces({"body": wb}, (), at)
    starts = [(np.array(e[1:4]) + o).tolist() for t, o in ((ta, 0), (tb, at)) for e in t["entries"]]
    kept = {}
    for s in (starts[0], starts[len(ta["entries"])]):      # there and back
        seen, ends = ground.walk(both, [s], ground.HULL, True, kept=kept)
        cells = np.array([(c[0] * ground.CELL, c[1] * ground.CELL) for c in seen])
        if ends:
            raise ValueError("%d places on the way through where the ground ends: %s" % (len(ends), ends[:9]))
        if any(np.linalg.norm(cells - x[:2], axis=1).min() > 60 for x in starts):
            raise ValueError("a wall stands in the passage")
    steps = np.array([(c[0] * ground.CELL, c[1] * ground.CELL, z) for c, z in seen.items()])
    steps = steps[np.abs((steps[:, :2] - mid[:2]) @ n) < deep + 2 * ground.CELL]

    def across(t, what, o):
        """the walls of that part that stand where one walks through: they are left out too"""
        T, own = ground.soup(_faces({"body": t[what]}, (), o))
        out, wide = set(), 2 * ground.CELL
        if len(T):                   # (only what lies round the places at all: an area has thousands)
            near = (T.min(1)[:, :2] <= steps[:, :2].max(0) + wide).all(1) & (T.max(1)[:, :2] >= steps[:, :2].min(0) - wide).all(1)
            T, own = T[near], own[near]
        for up in HEIGHTS if len(T) else ():
            hit = np.isfinite(ground.cast(T, steps + (0, 0, up), (n[0] * ground.CELL, n[1] * ground.CELL, 0)))
            out |= {int(own[i]) + 1 for i in np.nonzero(hit.any(0))[0]}
        return sorted(out)

    def row(t, o, to, at, n, gates, walls):
        return {"to": to, "at": ground._nums(at), "line": ground._nums(mid - o, n, wide, deep, low, high), "gates": gates, "walls": walls,
                "attack": across(t, "attack", o), "camera": across(t, "camera", o)}
    return {ka: row(ta, np.zeros(3), kb, at, n, ga, wa), kb: row(tb, at, ka, -at, -n, gb, wb)}


def standing(ta, ra, tb, rb):
    """while the way is open, in a's axes: (the faces that stop a body, the places in the passage where somebody can stand). ra, rb = the tables' rows about each other"""
    o, mid = np.array(ra["at"], float), np.array(ra["line"][:2])
    both = _faces(ta, ra["gates"]) + _faces(tb, rb["gates"], o) + _faces({"body": ra["walls"]}, ()) + _faces({"body": rb["walls"]}, (), o)
    seen = ground.walk(both, [ta["entries"][0][1:4]], ground.HULL, True)[0]
    spots = [(c[0] * ground.CELL, c[1] * ground.CELL, z) for c, z in seen.items()]
    return both, [p for p in spots if abs((np.array(p[:2]) - mid) @ ra["line"][3:5]) < ra["line"][6]]
