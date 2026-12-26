"""Places beside a doubled passage (passage.py, seam.py) that KH2 left open, because nobody ever came so far: through a slit between two walls one sees into nothing. Ours, not KH2's:
a piece of wall closes it (our notes). Which passages have one: areas.py `gaps`, how many ; where and how: from the player's own files. Called by bake.py.

  void(a, b, spots) -> [(spot, direction)]      a, b = (key, picture table, where its middle lies) ; spots = [(x, y, z)] where somebody can stand: from there one sees nothing at all
  rays(walls, camera) -> (faces for `attack`, faces for `camera`)
  close(a, b, solid, spots, many) -> [faces], how many looks still end in nothing    solid = the walls that stop a body while the passage is open ; many = so many gaps at most. Adds lists to the picture tables, gives back the
                                                faces of `walls`. ValueError: there is none, or nothing that could go on
The wall of the house beside it goes on over the slit: its lists, their pictures and movement of u, the light it has at its edge ; as high as it stands there. Seen from both sides.
"""
import numpy as np

from town import picture

EYE = 64.0                    # u
STEPS, DOWN = 2.0, 8.0        # degrees between two looks round, and how far down: over the horizon one sees the sky, and that is right
APART, NEAR = (8.0, 64.0), 16.0    # u: how wide a slit is ; so near to its solid sides stand the walls that are drawn (ours)
TALL, SEEN = 60.0, 200.0      # u: a wall's edge is at least so high ; and how far up one looks (ours)


def _scene(a, b):
    """what is drawn in the passage -> triangles (n, 3, 9), [(0 | 1, list)]"""
    T, of = [], []
    for w, ((_, p, at), other) in enumerate(((a, b[0]), (b, a[0]))):
        for i, l in enumerate(p["layers"]):
            if l.get("alone") == other or l.get("far") == other:
                continue
            t = np.array(l["tris"], float).reshape(-1, 3, 9)
            t[..., :3] += at
            T.append(t)
            of += [(w, i)] * len(t)
    return np.concatenate(T), of


def _blind(T, o, d):
    """rays d (n, 3) from o: which of them meet nothing"""
    e, f, s = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0], o - T[:, 0]
    q = np.cross(s, e)
    far, out = (q * f).sum(1), []
    for k in range(0, len(d), 64):
        r = d[k:k + 64]
        h = np.cross(r[:, None], f[None])
        det = (h * e[None]).sum(-1)
        with np.errstate(all="ignore"):
            u, v, t = (h * s[None]).sum(-1) / det, (r @ q.T) / det, far[None] / det
            hit = (np.abs(det) > 1e-7) & (u >= -1e-4) & (v >= -1e-4) & (u + v <= 1.0002) & (t > 0.5)
        out.append(~hit.any(1))
    return np.concatenate(out)


def _look(T, spots):
    yaw, down = np.radians(np.arange(0, 360, STEPS)), np.radians(DOWN)
    d = np.stack([np.cos(yaw) * np.cos(down), np.sin(yaw) * np.cos(down), np.full(len(yaw), -np.sin(down))], -1).astype(np.float32)
    P, out = T[..., :3].astype(np.float32), []
    lo, hi = P[..., 2].min(1), P[..., 2].max(1)
    for p in spots:
        o = np.array(p, np.float32) + (0, 0, EYE)
        # what lies wholly over the look, or wholly under it where it is farthest away, no look meets
        far = np.linalg.norm(P[..., :2] - o[:2], axis=2).max(1)
        near = P[(lo <= o[2] + 1) & (hi >= o[2] - far * np.tan(np.radians(DOWN)) - 1)]
        out += [(p, d[i]) for i in np.nonzero(_blind(near, o.astype(np.float32), d))[0]]
    return out


def void(a, b, spots):
    return _look(_scene(a, b)[0], spots)


def _ends(solid):
    """[(x, y)] of the upright sides of walls"""
    out = set()
    for f in solid:
        if abs(f.n[2]) < 0.7:
            out |= {tuple(np.round(p[:2], 1)) for p in f.p}
    return np.array(sorted(out))


def _crossed(p, q, rays):
    """how many rays go through between p and q, seen from above"""
    o, d = np.array([r[0][:2] for r in rays], float), np.array([r[1][:2] for r in rays], float)
    e = q - p
    det = d[:, 0] * -e[1] + d[:, 1] * e[0]
    w = p - o
    with np.errstate(all="ignore"):
        t, s = (w[:, 0] * -e[1] + w[:, 1] * e[0]) / det, (d[:, 0] * w[:, 1] - d[:, 1] * w[:, 0]) / det
        return (t > 0) & (s > -0.05) & (s < 1.05)


def _slit(T, solid, rays):
    """the two solid sides of the slit most looks go through, and the edges of the walls that are drawn beside them -> [(place, its _edges)] x 2"""
    E, pairs = _ends(solid), []
    for i in range(len(E)):
        far = np.linalg.norm(E - E[i], axis=1)
        for j in np.nonzero((far >= APART[0]) & (far <= APART[1]))[0]:
            if j > i:
                n = int(_crossed(E[i], E[j], rays).sum())
                if n:
                    pairs.append((n, i, int(j)))
    if not pairs:
        raise ValueError("no two walls stand beside the gap")
    most, seen, best = max(pairs)[0], {}, None
    for n, i, j in pairs:
        if 2 * n < most:
            continue
        for k in (i, j):
            if k not in seen:
                seen[k] = _edges(T, E[k])
        (_, x), (_, y) = seen[i], seen[j]
        if x is None or y is None or np.linalg.norm(x - y) < 1:
            continue
        # (what is drawn has to cover it ; the narrowest, and there the solid sides that lie nearest)
        rank = int(_crossed(x, y, rays).sum()), -round(float(np.linalg.norm(x - y))), -float(np.linalg.norm(E[i] - x) + np.linalg.norm(E[j] - y))
        if best is None or rank > best[0]:
            best = rank, (E[i], seen[i]), (E[j], seen[j])
    if best is None:
        raise ValueError("no two walls are drawn beside the gap")
    return best[1:]


def _edges(T, at):
    """the upright edge near a place that covers most of the height a player sees (not the nearest: that may be a cornice's): [(triangle, its two corners there, lower first,
    the third)], (x, y)"""
    found = []
    for k in range(3):
        i, j = k, (k + 1) % 3
        ok = (np.linalg.norm(T[:, i, :2] - T[:, j, :2], axis=1) < 0.3) & (np.abs(T[:, i, 2] - T[:, j, 2]) > 1) & (np.linalg.norm(T[:, i, :2] - at, axis=1) < NEAR)
        found += [(int(t), i, j, 3 - i - j) for t in np.nonzero(ok)[0]]
    places = {}
    for t, i, j, m in found:
        if T[t, i, 2] > T[t, j, 2]:
            i, j = j, i
        places.setdefault(tuple(np.round(T[t, i, :2]).tolist()), []).append((t, i, j, m))

    def tall(rows):                      # what of it is there, up to SEEN
        up, high = 0.0, -np.inf
        for lo, hi in sorted((T[t, i, 2], min(T[t, j, 2], SEEN)) for t, i, j, _ in rows):
            up += max(0.0, hi - max(lo, high))
            high = max(high, hi)
        return up
    good = {p: (round(tall(rows) / 10), -float(np.linalg.norm(np.array(p) - at))) for p, rows in places.items() if tall(rows) >= TALL}
    if not good:
        return [], None
    rows = places[max(good, key=good.get)]
    return rows, T[rows[0][0], rows[0][1], :2]


def _goes_on(T, rows, to):
    """[(triangle it goes on from, (m, 3, 9) new ones)]: the wall whose edge the rows are, on to the place `to`"""
    out, done, last = [], [], []
    for t, i, j, m in sorted(rows, key=lambda r: T[r[0], r[1], 2]):
        lo, hi, third = T[t, i], T[t, j], T[t, m]
        if any(a < hi[2] - 0.5 and lo[2] < b - 0.5 for a, b in done) or np.linalg.norm(third[:2] - lo[:2]) < 1:
            continue
        done.append((lo[2], hi[2]))
        # how u and v change along the wall: from the edge, at the third corner's height, to that corner
        k = (third[2] - lo[2]) / (hi[2] - lo[2])
        along = (third[3:5] - (lo[3:5] + (hi[3:5] - lo[3:5]) * k)) / np.linalg.norm(third[:2] - lo[:2])
        a, b = lo.copy(), hi.copy()
        for x in (a, b):
            x[3:5] -= along * np.linalg.norm(np.asarray(to) - lo[:2])
            x[:2] = to
        out.append((t, _wall(lo, a, b, hi)))
        last.append((t, a, b, lo, hi))
    for t, a, b, lo, hi in last:             # (behind a cornice the wall has no edge: up to the next one)
        over = [z for z, _ in done if z > hi[2] - 0.5]
        if over and min(over) - hi[2] > 0.5:
            part = (min(over) - hi[2]) / (hi[2] - lo[2])
            c, d = hi.copy(), b.copy()
            for x, y in ((c, lo), (d, a)):
                x[2:5] += (x[2:5] - y[2:5]) * part
            out.append((t, _wall(hi, b, d, c)))
    return out


def _wall(lo, a, b, hi):
    """a piece with two upright sides, lo to hi and a to b, to be seen from both sides"""
    return np.array([(lo, a, b), (lo, b, hi), (lo, b, a), (lo, hi, b)])


def rays(walls, camera):
    """the same faces for the camera, for blades and bullets, whose lists count only from the front -> (new ones for attack, for camera). camera = that area's own: its commonest flags"""
    both = [w for f in walls for w in (f, f[:1] + [x for k in range(len(f) - 3, 0, -3) for x in f[k:k + 3]])]
    flags = [f[0] for f in camera]
    flag = max(sorted(set(flags)), key=flags.count) if flags else 0
    return both, [[flag] + f[1:] for f in both]


def close(a, b, solid, spots, many):
    walls = []
    for _ in range(many):
        T, of = _scene(a, b)
        rays = _look(T, spots)
        if not rays:
            break
        (p, (ep, xp)), (q, (eq, xq)) = _slit(T, solid, rays)

        def high(rows):
            return max(T[t, j, 2] for t, _, j, _ in rows)
        rows, to = (ep, xq) if high(ep) <= high(eq) else (eq, xp)     # (the lower one, so that it stands over neither)
        new = {}
        for t, tris in _goes_on(T, rows, to):
            new.setdefault(of[t], []).append(tris)
        if not new:
            raise ValueError("no wall beside the gap can go on")
        for (w, i), tris in sorted(new.items(), reverse=True):
            _, pic, at = (a, b)[w]
            x = np.concatenate(tris)
            x[..., :3] -= at
            x[..., 5:] = np.round(x[..., 5:])
            l = {k: v for k, v in pic["layers"][i].items() if k not in ("alone", "far", "edge", "both")}
            pic["layers"].insert(i + 1, dict(l, tris=picture._nums(x)))
            if pic.get("shade", {}).get("after") is not None and i < pic["shade"]["after"]:
                pic["shade"]["after"] += 1
        top = min(high(ep), high(eq))
        low = min(f.p[:, 2].min() for f in solid if np.linalg.norm(f.p[:, :2] - p, axis=1).min() < 1 or np.linalg.norm(f.p[:, :2] - q, axis=1).min() < 1)
        walls.append(["w"] + [round(float(v), 4) for x, z in ((p, low), (q, low), (q, top), (p, top)) for v in (*x, z)])
    if not walls:
        raise ValueError("no gap to be seen")
    return walls, len(_look(_scene(a, b)[0], spots))
