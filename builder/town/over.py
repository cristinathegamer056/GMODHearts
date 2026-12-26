"""Pieces of an area's picture that lie in one plane, over each other: of two such faces the depth buffer cannot tell which is in front, and unless they have the same corners it says one
thing here and another there, with every step of the camera (our notes). KH2 draws its pieces in an order, and the later one is what one is to see. Called by gmod/towndata.py.

  levels(layers) -> [the level of each triangle]
  lift(layers, after[, levels]) -> (layers, after)     layers, after = picture.json's (after = how many are drawn before the shadows). A list may have  over = 1 .. MOST: it is drawn that many small
                                             steps nearer to the eye (cl_town.lua OVER): each point goes along his line of sight, so nothing moves on the screen
A face that lies on nothing stays in its list; the others get one of their own, right behind it. A see-through list is cut where
the level changes, for its order is what one sees. What stands a little before a
lifted face goes along with it. Two see-through ones never fight: they leave no depth.
"""
import numpy as np

PLACE = 32                 # the game gets places in 1/32 u (gmod/towndata.py)
FLAT, NEAR = 1.01 / 32, 2.0   # u: one plane, as the game has it ; so little before a wall hangs what goes along with it (ours. DATA: KH2's posters 0.08 to 0.55)
REAL = 0.003               # u: from here on a gap in KH2's file is one, and the one in front is in front, whatever is drawn first (the game's numbers in 1/32 u may lose it)
MOST = 3                   # a step is 0.0005 of the distance (cl_town.lua OVER); the lamps' glow has to stand nearer than that (cl_townglow.lua CLOSER)
LEAST = 1.0                # u2: less than that over each other is nothing
CLEAR = ("alpha", "add")


def _faces(layers):
    T = [np.asarray(l["tris"], float).reshape(-1, 3, 9)[..., :3] for l in layers]
    of = np.concatenate([np.full(len(t), i) for i, t in enumerate(T)]) if T else np.zeros(0, int)
    kh2 = np.concatenate(T) if T else np.zeros((0, 3, 3))
    X = np.round(kh2 * PLACE) / PLACE
    n = np.cross(X[:, 1] - X[:, 0], X[:, 2] - X[:, 0])
    size = np.linalg.norm(n, axis=1)
    n = n / np.maximum(size, 1e-9)[:, None]
    flip = np.where(np.abs(n) > 1e-3, n, 0)                 # (one sign for both ways round)
    first = np.take_along_axis(flip, (flip != 0).argmax(1)[:, None], 1)[:, 0]
    return X, of, n * np.where(first < 0, -1, 1)[:, None], size / 2, kh2


def _apart(X, i, j, n):
    """does one of the triangles X[j] lie beside a side of X[i], or only touch it (all seen along n)"""
    out = np.zeros(len(i), bool)
    for k in range(3):
        o = X[i, k]
        side = np.cross(n, X[i, (k + 1) % 3] - o)
        side *= (np.sign(((X[i, (k + 2) % 3] - o) * side).sum(1)) / np.maximum(np.linalg.norm(side, axis=1), 1e-9))[:, None]
        out |= ((X[j] - o[:, None]) * side[:, None]).sum(2).max(1) <= 0.05
    return out


def _shared(a, b, n):
    """the area two triangles of one plane have in common"""
    u = np.cross(n, (0, 0, 1.0) if abs(n[2]) < 0.9 else (1.0, 0, 0))
    u /= np.linalg.norm(u)
    v = np.cross(n, u)
    p, q = (np.stack([t @ u, t @ v], -1) for t in (a, b))
    if (q[1, 0] - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[1, 1] - q[0, 1]) * (q[2, 0] - q[0, 0]) < 0:
        q = q[::-1]
    ring = list(p)
    for k in range(3):
        o, d, out = q[k], q[(k + 1) % 3] - q[k], []
        s = [d[0] * (r[1] - o[1]) - d[1] * (r[0] - o[0]) for r in ring]
        for i, r in enumerate(ring):
            j = (i + 1) % len(ring)
            if s[i] >= 0:
                out.append(r)
            if s[i] * s[j] < 0:
                out.append(r + (ring[j] - r) * (s[i] / (s[i] - s[j])))
        ring = out
        if len(ring) < 3:
            return 0.0
    r = np.array(ring)
    return abs(float((r[:, 0] * np.roll(r[:, 1], -1) - r[:, 1] * np.roll(r[:, 0], -1)).sum())) / 2


def _pairs(X, n, size, clear):
    """[(i, j, how far apart, 0 = in one plane)] of faces that are parallel, over each other, less than NEAR apart, i < j; not two see-through ones"""
    ok = np.nonzero(size > 1e-3)[0]
    lo, hi, found, count = X.min(1) - NEAR, X.max(1) + NEAR, [np.zeros(0, np.int64)], len(X)
    for shift in (0.0, 0.5):                                # (in groups that look the same way; twice, so that no two fall on both sides of a border)
        key = np.floor(n * 24 + shift + 100).astype(np.int64)
        order = ok[np.lexsort((lo[ok, 0], key[ok, 2], key[ok, 1], key[ok, 0]))]
        k = key[order]
        cut = np.nonzero((k[1:] != k[:-1]).any(1))[0] + 1
        for g in np.split(order, cut):
            last = np.searchsorted(lo[g, 0], hi[g, 0], "right")
            for a in range(len(g) - 1):
                b = g[a + 1:last[a]]
                b = b[(lo[b, 1:] <= hi[g[a], 1:]).all(1) & (hi[b, 1:] >= lo[g[a], 1:]).all(1)]
                b = b[(np.abs(((X[b, 0] - X[g[a], 0]) * n[g[a]]).sum(1)) < 3 * NEAR) & ~(clear[b] & clear[g[a]])]
                if len(b):
                    found.append(np.minimum(b, g[a]) * count + np.maximum(b, g[a]))
    both = np.unique(np.concatenate(found))
    i, j = both // max(count, 1), both % max(count, 1)
    turn = size[i] > size[j]
    small, large = np.where(turn, j, i), np.where(turn, i, j)
    m = n[large]
    off = ((X[small] - X[large, :1]) * m[:, None]).sum(2)
    keep = (np.abs((n[i] * n[j]).sum(1)) >= 0.9995) & (np.abs(off).max(1) < NEAR)
    keep[keep] = ~_apart(X, i[keep], j[keep], m[keep])
    keep[keep] = ~_apart(X, j[keep], i[keep], m[keep])
    out = []
    for i, j, m, off in zip(i[keep].tolist(), j[keep].tolist(), m[keep], off[keep]):
        if _shared(X[i], X[j], m) >= LEAST:
            far = float(np.abs(off).max())
            out.append((i, j, 0.0 if far <= FLAT else far))
    return out


def _front(a, b):
    """of two faces as KH2 has them, a drawn before b: 1 = b is the one in front, -1 = a is, 0 = they lie in one plane (or cut through each other), None = nobody can tell.
    KH2 winds a face towards the one who is to see it: where both are wound alike, that is the side one looks from (DATA: it is the side one can walk on, for 99 of 100 such pairs)"""
    m, o = (np.cross(t[1] - t[0], t[2] - t[0]) for t in (a, b))
    long = np.linalg.norm(m)
    if long < 1e-6:
        return 0
    off = (b - a[0]) @ m / long
    if np.abs(off).max() < REAL or off.min() < -REAL and off.max() > REAL:
        return 0
    return None if m @ o <= 0 else 1 if off[np.abs(off).argmax()] > 0 else -1


def ring(pairs):
    """the ones that lie over themselves by way of others: what is left when all that lies on nothing, or under nothing, is taken away"""
    left, was = {tuple(p) for p in pairs}, None
    while was != len(left):
        was = len(left)
        under, upper = {a for a, _ in left}, {b for _, b in left}
        left = {(a, b) for a, b in left if a in upper and b in under}
    return {x for p in left for x in p}


def rounds(pairs):
    """-> {each one: the number of the round it is in}: ones that lead to each other by the pairs have the same (Kosaraju)"""
    to, back, order, seen, got = {}, {}, [], set(), {}
    for a, b in pairs:
        to.setdefault(a, []).append(b)
        back.setdefault(b, []).append(a)
    for s in [*to, *back]:
        if s in seen:
            continue
        seen.add(s)
        way = [(s, iter(to.get(s, ())))]
        while way:
            x, left = way[-1]
            y = next((y for y in left if y not in seen), None)
            if y is None:
                order.append(way.pop()[0])
            else:
                seen.add(y)
                way.append((y, iter(to.get(y, ()))))
    for s in reversed(order):
        way = [] if s in got else [s]
        while way:
            x = way.pop()
            if x not in got:
                got[x] = s
                way += [y for y in back.get(x, ()) if y not in got]
    return got


def _leads(to, a, b):
    seen, way = {a}, [a]
    while way:
        x = way.pop()
        if x == b:
            return True
        new = [y for y in to.get(x, ()) if y not in seen]
        seen.update(new)
        way += new
    return False


def _never(a, b):
    """two lists that are never drawn at the same time (seam.py: alone = only without that neighbour, both = only with him; there is one neighbour at a time)"""
    if "both" in a and "both" in b:
        return a["both"] != b["both"]
    return "both" in a and a["both"] == b.get("alone") or "both" in b and b["both"] == a.get("alone")


def levels(layers):
    """-> [the level of each triangle], through all lists"""
    X, of, n, size, kh2 = _faces(layers)
    clear = np.array([layers[i]["how"] in CLEAR for i in of], bool)
    level, over, beside = np.zeros(len(X), int), [], []               # over: (the one under, the one that is to be seen)
    for i, j, gap in _pairs(X, n, size, clear):
        if _never(layers[of[i]], layers[of[j]]):
            continue
        front = _front(kh2[i], kh2[j])
        if gap == 0:
            if front is None:
                continue
            if front < 0:
                over.append((j, i))
            elif {tuple(p) for p in X[i]} != {tuple(p) for p in X[j]}:    # (the same corners: the same depth to the last bit, and the later one is seen)
                over.append((i, j))
        elif front:                                                       # (wound against each other: a thin board's two sides. The smaller one is taken for the one that hangs there)
            beside.append((gap, i, j) if front > 0 else (gap, j, i))
        elif front is None:
            beside.append((gap, i, j) if size[i] >= size[j] else (gap, j, i))
    rings = ring(over)
    over = [(i, j) for i, j in over if i not in rings or j not in rings]
    # a over b, and b, by way of others, before a: they would lift each other to the top, where all are the same again. There the
    # ones nearest to each other come first, and what would close the round is left out
    where = rounds(over + [p[1:] for p in beside])
    rising = {where[i] for i, j in over if where[i] == where[j]}
    to, kept = {}, []
    for i, j in over:
        to.setdefault(i, []).append(j)
    for _, i, j in sorted(beside):
        if where[i] == where[j] and where[i] in rising:
            if _leads(to, j, i):
                continue
            to.setdefault(i, []).append(j)
        kept.append((i, j))
    beside = kept
    for _ in range(2 * MOST):
        was = level.copy()
        for i, j in over:
            level[j] = max(level[j], min(level[i] + 1, MOST))
        for i, j in beside:                                               # (what hangs before a lifted one goes along)
            level[j] = max(level[j], level[i])
        if (level == was).all():
            break
    return level.tolist()


def lift(layers, after, level=None):
    level, out, moved, at = np.array(levels(layers) if level is None else level, int), [], 0, 0
    if len(level) != sum(len(l["tris"]) // 27 for l in layers):
        raise ValueError("levels of other lists")
    for i, l in enumerate(layers):
        mine = level[at:at + len(l["tris"]) // 27]
        at += len(mine)
        if not mine.any():
            out.append(l)
            continue
        t = np.asarray(l["tris"], dtype=object).reshape(-1, 27)
        if l["how"] in CLEAR:                                             # one after the other, as they come
            rows = np.split(np.arange(len(mine)), np.nonzero(np.diff(mine))[0] + 1)
        else:
            rows = [np.nonzero(mine == k)[0] for k in sorted(set(mine.tolist()))]
        out += [dict(l, tris=t[r].reshape(-1).tolist(), **({"over": int(mine[r[0]])} if mine[r[0]] else {})) for r in rows]
        if after is not None and i < after:
            moved += len(rows) - 1
    return out, None if after is None else after + moved
