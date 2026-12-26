"""Two areas that share a passage (passage.py), drawn at the same time: what each of the two leaves out, so that one sees the real other area through it. Called by bake.py.

  join(a, b, mixed=False, seen=False) -> u     a, b = (key, picture table, its row of `next` about the other, its ground table). Changes both picture tables; u = where the seam lies, from the passage's middle to b.
                      ValueError: they cannot be drawn together (nothing in common, or nowhere is their light as alike as LIKE): then the door keeps KH2's fade (bake.py)
                      mixed (areas.py): then it may be as far apart as REACH, and round the seam it goes over from the one's to the other's (ours)
                      seen (areas.py): the seam lies where all that somebody in the passage sees of the two is most alike, not only the triangles both have (_ring); and where a floor or a
                      wall of the one does not go on to the unit in the other's there, a strip closes the step (_steps): both = drawn only while the other area is drawn too
  twice(a, b) -> [area, how far the light is apart]     what can be seen of both at once in one plane with different light, u2: it would flicker. After join it is next to nothing
  In the tables: with = [the other's key, ..] ; a list may have  alone = <key>   drawn only while that area is not drawn too
                                                                 far = <key>     drawn only while the camera is in its own area and not in the passage: it reaches
                                                                                 into the other area's rooms, or its walls lie in that area's walls (what of it
                                                                                 lies right behind the opening: alone)
                                                                 edge = <key>    drawn only while the camera is in its own area or in the passage
                                                                 both = <key>    drawn only while that area is drawn too (_steps)
Both files have the passage, but only its shape is the same: each one's end is a stand-in for the other area (DATA: a painted curtain in the Back Alley, a slice of the alley in the
Usual Spot), and the painted light goes its own way. So each area is drawn up to a seam, where the light of the triangles both have is most alike.
Beyond the seam, a triangle is left out (alone) when the other area has the same one, or has something in its place, or when it stands across the passage's other end. What is left in the passage stays, else there would be holes
(neither file is whole there); what is left outside of it are the area's own ground, roofs and houses over there: far or edge. A wall that lies in a wall of the other area's is cut along
that one's sides; one that reaches into its rooms is cut into small pieces.
What lies exactly in a plane of the other area's own side, where that one has a triangle too but another light, is left out just there (alone): both would show, by turns. Only solid lists are cleared of such doubles: patches, grass and glass lie on something anyway. Triangles in the seam are cut (_halves: town work-window's).
Smoke and water (areafx.py loops) are drawn of both areas: none of the five passages has the same ones in both files (DATA: only Sunset Terrace has any), so none is left out.
"""
import collections
import functools

import numpy as np

from town import picture

SAME = 0.15           # u: two files' equal corners
STEP, FEW = 4.0, 0.5  # u between two places that are tried; there must be so much of what both have, beside the best place (ours)
ROOF, END = 40.0, 60.0   # u over and behind the passage's box: still the passage (ours)
MOUTH = 400.0         # u behind the passage's end: what of the one area stands there in a room of the other hides that one (ours; DATA: a wall of Tram Common's 200 u behind)
CELL, MUCH = 12.0, 0.95  # u: so near is "in its place", and so much of the triangle (ours)
SMALL = 32.0          # u: the pieces of what reaches into a room (ours)
MANY = 8              # so many sides of the other's walls, and only the outermost count (ours)
FLAT = 1.5            # u: so near to each other two walls are in the same place (ours)
TALL = 20             # CELL: so high over a floor is still its room (ours)
SLANT = 0.75             # the same where the seam is chosen by all one sees: a house's corner at 45 degrees is none (DATA: Station Heights)
ACROSS = 0.7          # a wall's normal along the way: it stands across it
LIKE = 10.0           # of 255: so far apart may the light of the two be at the seam (ours; DATA: four of the five passages have 0 to 8, the fifth 24)
MIX = 128.0           # u to both sides of the seam: as far does the light go over from one to the other (ours)
REACH = 30.0          # of 255: farther apart the light is not mixed either (ours; DATA: 24 between Tram Common and the Woods, and there nobody sees a seam any more)
PLANE, SEEN = 0.1, 6.0   # u: two triangles are in one plane ; of 255: with light so far apart one would see them take turns (ours)
ON = 0.02             # u: so near to the plane is on it (half of 1/32, the game's own step, and a little)


RAYS = 180            # so many ways one looks round from the middle of the passage, eyes EYES u over its floor (ours)
EYES, NEXT = 64.0, 8.0   # u ; so far apart a floor or wall of the one still goes on in the other's (ours; DATA: up to 5 between Station Heights and the Plaza)
FULL = 0.98           # of the best: as much of what one sees must go on at the seam (ours)
BESIDE = 40.0            # u: so far from each other stand the two files' lamps at most (ours; DATA: 5 and 25)
TURN = 15.0              # degrees: and so far are they turned against each other (ours; DATA: 9)
THING = 160.0            # u: no larger is a thing that stands by itself, a lamp (ours)
BUSHY = 36.0             # u: so near to each other are the leaves of one bush (ours)
BUSH, NEAR = 5.0, 60.0   # of 255: so much more apart may the light be where the seam goes through no bush ; u beside the passage: its bushes (ours)
STRIP = 16.0          # u: the longest strip
SLOT = 4.0            # u: a slot in the other's wall is looked for as fine as that (ours; DATA: one of 6 u between a wall and a post in the Plaza's file, right behind the seam)


def _section(T, at, n):
    """where the plane cuts the triangles T (k, 3, 9): the lines (m, 2, 9), and whose they are"""
    d = (T[..., :3] - at) @ n
    own = np.nonzero((d.min(1) < -ON) & (d.max(1) > ON))[0]
    out = np.empty((len(own), 2, 9))
    for k, i in enumerate(own):
        ring = []
        for a in range(3):
            b = (a + 1) % 3
            if abs(d[i, a]) <= ON:
                ring.append(T[i, a])
            elif d[i, a] * d[i, b] < 0 and abs(d[i, b]) > ON:
                ring.append(T[i, a] + (T[i, b] - T[i, a]) * d[i, a] / (d[i, a] - d[i, b]))
        out[k] = ring[:2]
    return out, own


def _look(lines, eye, ways):
    """from eye along each of the ways (k, 2) in the plane: how far to the first line, its light there. lines (m, 2, 2 + 3) = across, up, light"""
    a, b = lines[:, 0, :2] - eye, lines[:, 1, :2] - lines[:, 0, :2]
    with np.errstate(all="ignore"):
        det = ways[:, None, 1] * b[None, :, 0] - ways[:, None, 0] * b[None, :, 1]
        t = (a[:, 1] * b[:, 0] - a[:, 0] * b[:, 1])[None] / det
        u = (ways[:, None, 0] * a[None, :, 1] - ways[:, None, 1] * a[None, :, 0]) / det
        t = np.where((np.abs(det) > 1e-9) & (t > 0) & (u >= 0) & (u <= 1), t, np.inf)
    i, k = t.argmin(1), np.arange(len(ways))
    u = np.where(np.isfinite(t[k, i]), u[k, i], 0)[:, None]
    return t[k, i], lines[i, 0, 2:] * (1 - u) + lines[i, 1, 2:] * u


def _ring(A, B, mid, n, side, deep, high, wide, bushes):
    """A, B = the solid triangles of both -> (where what one sees of the two all round goes on from one to the other and is most alike, how far its light is apart there).
    bushes = the triangles of both with holes in their picture (leaves, railings): the two hang them differently, so a seam through one leaves half a bush in the air. Only if nowhere else"""
    bushes = bushes[np.abs((bushes[..., :3].mean(1) - mid) @ side) < wide + NEAR]
    b0, b1 = ((f((bushes[..., :3] - mid) @ n, 1) if len(bushes) else np.zeros(0)) for f in (np.min, np.max))
    turn = np.arange(RAYS) * 2 * np.pi / RAYS
    ways, tried = np.stack([np.cos(turn), np.sin(turn)], -1), []
    A, B = (T[(np.abs((T[..., :3] - mid) @ n) <= deep).any(1) | (((T[..., :3] - mid) @ n).min(1) < 0) & (((T[..., :3] - mid) @ n).max(1) > 0)] for T in (A, B))
    for s in np.arange(-deep, deep + STEP / 2, STEP):
        at, cut = mid + n * s, []
        for T in (A, B):
            x = _section(T, at, n)[0]
            cut.append(np.concatenate([((x[..., :3] - at) @ side)[..., None], x[..., 2:3] - at[2], x[..., 5:8]], -1))
        if not len(cut[0]) or not len(cut[1]):
            continue
        down = _look(cut[0], np.array((0, high)), np.array(((0, -1.0),)))[0][0]
        if not np.isfinite(down):
            continue
        (da, la), (db, lb) = (_look(x, np.array((0, high - down + EYES)), ways) for x in cut)
        there = np.isfinite(da) | np.isfinite(db)
        with np.errstate(invalid="ignore"):
            on = np.isfinite(da) & np.isfinite(db) & (np.abs(da - db) < NEXT)
        if on.any():
            tried.append((float(s), on.sum() / there.sum(), float(np.abs(la - lb)[on].mean()), bool(((b0 < s - ON) & (b1 > s + ON)).any())))
    if not tried:
        raise ValueError("nothing of the passage goes on from one picture to the other")
    most = max(t[1] for t in tried)
    best = min((t for t in tried if t[1] >= FULL * most), key=lambda t: (round(t[2] + BUSH * t[3], 1), abs(t[0])))
    return best[0], best[2]


def _steps(pic, off, other, B, at, n, inside, but=None):
    """strips in the seam from each floor and wall this area shows there to where the other's goes on, in the picture and light of its own edge: lists that are there only while both are drawn.
    -> their triangles, not moved by off. inside(corners) -> in the passage, but = those of the other area: the same gap is closed from one side only, else both would show by turns"""
    lines = _section(B, at, n)[0][..., :3]
    a, e = lines[:, 0], lines[:, 1] - lines[:, 0]
    long = np.linalg.norm(e, axis=1)
    a, e, long = a[long > ON], e[long > ON], long[long > ON]
    out, all_, but = [], [], None if but is None or not len(but) else _Own(but)
    for l in pic["layers"]:
        if l["how"] != "solid" or {"alone", "far", "edge", "both"} & set(l):
            continue
        T = _tris(l).copy()
        T[..., :3] += off
        # (its own triangles end in the plane: the side that lies in it. One that goes on has none)
        on = np.abs((T[..., :3] - at) @ n) <= 2 * ON
        new = []
        for q, o in zip(T[on.sum(1) == 2], on[on.sum(1) == 2]):
            p, r = q[o]
            size = np.linalg.norm(r[:3] - p[:3])
            if size <= ON or not len(a):
                continue
            way = (r[:3] - p[:3]) / size
            like = np.abs(e @ way) > 0.9 * long             # (the same floor or wall, not one that meets it)
            if not like.any():
                continue
            k = int(np.ceil(size / STRIP))
            row = p + (r - p) * (np.arange(k + 1) / k)[:, None]
            t = np.clip(((row[:, None, :3] - a[like]) * e[like]).sum(2) / long[like] ** 2, 0, 1)
            to = a[like] + t[..., None] * e[like]
            far = np.linalg.norm(to - row[:, None, :3], axis=2)
            i = far.argmin(1)
            far, to = far[np.arange(k + 1), i], to[np.arange(k + 1), i]
            end = np.concatenate([to, row[:, 3:]], 1)
            for j in range(k):
                if inside(row[j:j + 2, :3]) and max(far[j], far[j + 1]) < NEXT and max(far[j], far[j + 1]) > ON:
                    for t3 in ((row[j], row[j + 1], end[j + 1]), (row[j], end[j + 1], end[j])):
                        t3 = np.array(t3)
                        if np.linalg.norm(np.cross(t3[1, :3] - t3[0, :3], t3[2, :3] - t3[0, :3])) > 1e-4:
                            for x in [t3] if but is None else but.cut(t3, -1)[1]:
                                new += [x, x[::-1]]             # (seen from both sides)
        all_ += new[::2]                                        # (one of the two sides)
        for part in range(0, len(new), picture.MOST):
            x = np.array(new[part:part + picture.MOST])
            x[..., :3] -= off
            x[..., 5:] = np.round(x[..., 5:])
            out.append((l, dict(l, tris=picture._nums(x), both=other)))
    after, layers = pic.get("shade", {}).get("after"), []
    for i, l in enumerate(pic["layers"]):                       # (each behind its own list: the order of painting stays)
        mine = [s for own, s in out if own is l]
        layers += [l] + mine
        if after is not None and i < after:
            pic["shade"]["after"] += len(mine)
    pic["layers"] = layers
    return np.array(all_).reshape(-1, 3, 9)


def _halves(t, at, n):
    """(k, 3, 9) -> the parts before and behind the plane, both (.., 3, 9)"""
    out = ([], [])
    for q in t:
        d = (q[:, :3] - at) @ n
        d[np.abs(d) < ON] = 0
        for keep, sign in ((0, -1), (1, 1)):
            s = d * sign
            if s.max() <= 0 and (keep or d.any()):
                continue
            if s.min() >= 0:
                out[keep].append(q)
                continue
            ring = []
            for i in range(3):
                j = (i + 1) % 3
                if s[i] >= 0:
                    ring.append(q[i])
                if s[i] * s[j] < 0:
                    # (always from the same end: two neighbours get the same point)
                    (e, f), (de, df) = ((q[i], q[j]), (d[i], d[j])) if tuple(q[i]) < tuple(q[j]) else ((q[j], q[i]), (d[j], d[i]))
                    ring.append(e + (f - e) * (de / (de - df)))
            out[keep].extend(np.array((ring[0], ring[k], ring[k + 1])) for k in range(1, len(ring) - 1))
    return tuple(np.array(x).reshape(-1, 3, 9) for x in out)


def _tris(l):
    return np.asarray(l["tris"], float).reshape(-1, 3, 9)


def _twins(A, B):
    """[(i, j)]: triangles of A that B has too"""
    spots = collections.defaultdict(list)
    for j, m in enumerate(np.floor(B[..., :3].mean(1)).astype(int).tolist()):
        spots[tuple(m)].append(j)
    out = []
    for i, m in enumerate(A[..., :3].mean(1)):
        lo, hi = np.floor(m - SAME).astype(int), np.floor(m + SAME).astype(int)
        for c in {(x, y, z) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])}:
            for j in spots.get(c, ()):
                d = np.abs(A[i, :, None, :3] - B[j, None, :, :3]).max(-1)
                if (d.min(1) < SAME).all() and (d.min(0) < SAME).all():
                    out.append((i, j))
    return sorted(set(out))


def _seam(A, B, twins, along, deep):
    """where the light of what both have is most alike"""
    if not twins:
        raise ValueError("nothing of the passage is in both pictures")
    i, j = np.array(twins).T
    a, b = A[i], B[j]
    near = np.abs(a[:, :, None, :3] - b[:, None, :, :3]).max(-1).argmin(2)
    apart = np.abs(a[..., 5:8] - np.take_along_axis(b[..., 5:8], near[..., None], 1)).mean((1, 2))
    area = np.linalg.norm(np.cross(a[:, 1, :3] - a[:, 0, :3], a[:, 2, :3] - a[:, 0, :3]), axis=1) / 2
    d = along(a[..., :3])
    lo, hi, tried = d.min(1), d.max(1), []
    for s in np.arange(-deep, deep + STEP / 2, STEP):
        on = (lo < s) & (hi > s)
        if on.any():
            tried.append((float(s), float(area[on].sum()), float((area * apart)[on].sum() / area[on].sum())))
    if not tried:
        raise ValueError("nothing of the passage is in both pictures")
    most = max(t[1] for t in tried)
    best = min((t for t in tried if t[1] >= FEW * most), key=lambda t: (round(t[2], 1), abs(t[0])))
    return best[0], best[2]


WIDE = 1 << 20         # CELLs: the numbers of a cube lie between -WIDE / 2 and WIDE / 2 (an area is 1,400 wide at the most)


def _name(c):
    """(n, 3) numbers of CELL cubes -> one number each, which grows with z, then y, then x"""
    return ((c[:, 0] + WIDE // 2) * WIDE + c[:, 1] + WIDE // 2) * WIDE + c[:, 2] + WIDE // 2


@functools.lru_cache(64)
def _net(k):
    """k x k places on a triangle: how far along its two sides"""
    u, v = np.meshgrid(np.linspace(0, 1, k), np.linspace(0, 1, k))
    ok = u + v <= 1 + 1e-9
    return u[ok][:, None], v[ok][:, None]


def _spots(T, most):
    """the CELL cubes each of the triangles T (n, 3, 3) goes through -> their names, which triangle (each cube once for each of them)"""
    T = np.asarray(T, float).reshape(-1, 3, 3)
    e, f, g = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0], T[:, 2] - T[:, 1]
    long = np.sqrt(np.maximum(np.maximum((e * e).sum(1), (f * f).sum(1)), (g * g).sum(1)))
    size, names, own = np.minimum(np.ceil(long / (CELL / 2)).astype(int) + 1, most), [], []
    for k in np.unique(size):
        (u, v), those = _net(int(k)), np.nonzero(size == k)[0]
        for i in range(0, len(those), max(1, 400000 // len(u))):
            w = those[i:i + max(1, 400000 // len(u))]
            c = np.floor((T[w, None, 0] + u * e[w, None] + v * f[w, None]) / CELL).astype(np.int64)
            n = np.sort(_name(c.reshape(-1, 3)).reshape(len(w), -1), 1)
            new = np.ones(n.shape, bool)
            new[:, 1:] = n[:, 1:] != n[:, :-1]
            names.append(n[new])
            own.append(np.repeat(w, new.sum(1)))
    return (np.concatenate(names), np.concatenate(own)) if names else (np.zeros(0, np.int64), np.zeros(0, int))


def _middles(names):
    return (np.stack([names // WIDE // WIDE, names // WIDE % WIDE, names % WIDE], -1) - WIDE // 2 + 0.5) * CELL


class _Filled:
    """the CELL cubes that the triangles T cover, and those round them"""
    def __init__(self, T):
        self.all = np.unique(_spots(T[..., :3], 400)[0])

    def has(self, names):
        new, back = np.unique(names, return_inverse=True)
        out = np.zeros(len(new), bool)
        if len(self.all):
            for i in (-1, 0, 1):
                for j in (-1, 0, 1):     # (three on top of each other are three numbers in a row)
                    at = new + (i * WIDE + j) * WIDE
                    out |= np.searchsorted(self.all, at - 1) < np.searchsorted(self.all, at + 1, "right")
        return out[back]


class _Walls:
    """what one area draws, to be asked for what lies in the same plane as a triangle of the other's"""
    def __init__(self, T):
        n = np.cross(T[:, 1, :3] - T[:, 0, :3], T[:, 2, :3] - T[:, 0, :3])
        long = np.linalg.norm(n, axis=1)
        self.T, self.n = T[long > 1e-6][..., :3], n[long > 1e-6] / long[long > 1e-6, None]
        self.lo, self.hi = self.T.min(1), self.T.max(1)

    def cut(self, q):
        """a triangle (3, 9) -> (its parts in a wall of the other's, its other parts)"""
        p = q[:, :3]
        n = np.cross(p[1] - p[0], p[2] - p[0])
        long = np.linalg.norm(n)
        if long < 1e-6:
            return [], [q]
        n = n / long
        near = np.nonzero((self.lo < p.max(0) + FLAT).all(1) & (self.hi > p.min(0) - FLAT).all(1) & (np.abs(self.n @ n) > 0.999))[0]
        near = near[np.abs((self.T[near] - p[0]) @ n).max(1) < FLAT] if len(near) else near
        if not len(near):
            return [], [q]
        u = np.cross(n, (0, 0, 1.0) if abs(n[2]) < 0.9 else (0, 1.0, 0))
        u /= np.linalg.norm(u)
        pieces = [q]
        for way in (u, np.cross(n, u)):
            at, last = sorted((self.T[near] @ way).reshape(-1).tolist()), None
            if len({round(x) for x in at}) > MANY:      # (a floor of many triangles: its outer sides)
                at = [at[0], at[-1]]
            for x in at:
                if last is not None and x - last < 1 or not (p @ way).min() + 1 < x < (p @ way).max() - 1:
                    continue
                last = x
                pieces = [k for t in pieces for half in _halves(t[None], way * x, way) for k in half]
        out = ([], [])
        a, e, f = self.T[near][:, 0], self.T[near][:, 1] - self.T[near][:, 0], self.T[near][:, 2] - self.T[near][:, 0]
        ee, ef, ff = (e * e).sum(1), (e * f).sum(1), (f * f).sum(1)
        for t in pieces:
            d = t[:, :3].mean(0) - a
            de, df, det = (d * e).sum(1), (d * f).sum(1), ee * ff - ef * ef
            v, w = (ff * de - ef * df) / det, (ee * df - ef * de) / det
            out[0 if ((v > -0.01) & (w > -0.01) & (v + w < 1.01)).any() else 1].append(t)
        return out


class _Bare:
    """the solid triangles of one area, to be asked how much of a face of the other's has none of them before or behind it (_Filled only knows cubes: a slot of some units between two posts
    is none for it, but one looks through)"""
    def __init__(self, T):
        T = T[..., :3]
        n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
        long = np.linalg.norm(n, axis=1)
        self.T, self.n = T[long > 1e-6], n[long > 1e-6] / long[long > 1e-6, None]
        self.lo, self.hi = self.T.min(1) - CELL, self.T.max(1) + CELL

    def covered(self, p):
        """corners (3, 3) -> how much of it, 0 .. 1"""
        n = np.cross(p[1] - p[0], p[2] - p[0])
        long = np.linalg.norm(n)
        if long < 1e-6:
            return 1.0
        n = n / long
        near = np.nonzero((self.lo < p.max(0)).all(1) & (self.hi > p.min(0)).all(1) & (np.abs(self.n @ n) > ACROSS))[0]
        k = int(min(24, np.ceil(max(np.linalg.norm(p[1] - p[0]), np.linalg.norm(p[2] - p[0]), np.linalg.norm(p[2] - p[1])) / SLOT))) + 2
        i, j = np.meshgrid(np.arange(k), np.arange(k))
        ok = i + j < k                                 # (the middles of small triangles, none on a side)
        u, v = ((x[ok] + 1 / 3) / k for x in (i, j))
        at, on = p[0] + u[:, None] * (p[1] - p[0]) + v[:, None] * (p[2] - p[0]), np.zeros(len(u), bool)
        for t in self.T[near]:
            side = np.cross(n, np.roll(t, -1, 0) - t)
            side = side * np.sign(((np.roll(t, -2, 0) - t) * side).sum(1))[:, None]
            m = np.cross(t[1] - t[0], t[2] - t[0])
            on |= (((at[:, None] - t) * side).sum(2) >= -ON * np.linalg.norm(side, axis=1)).all(1) & (np.abs((at - t[0]) @ m / (n @ m)) < CELL)
        return float(on.mean())


class _Own:
    """what one area shows on its own side of the seam whatever the camera does (solid lists, (n, 3, 9)): there a triangle of the other's in the same plane is one too many"""
    def __init__(self, T):
        e, f = T[:, 1, :3] - T[:, 0, :3], T[:, 2, :3] - T[:, 0, :3]
        n = np.cross(e, f)
        long = np.linalg.norm(n, axis=1)
        ok = long > 1e-6
        self.T, self.n = T[ok], n[ok] / long[ok, None]
        self.lo, self.hi = self.T[..., :3].min(1) - PLANE, self.T[..., :3].max(1) + PLANE

    def over(self, q):
        """-> [(triangle of this area in the plane of q (3, 9), the part of q it covers (k, 3, 9))], the plane's normal"""
        p = q[:, :3]
        n = np.cross(p[1] - p[0], p[2] - p[0])
        long = np.linalg.norm(n)
        if long < 1e-6:
            return [], None
        n = n / long
        near = np.nonzero((self.lo < p.max(0)).all(1) & (self.hi > p.min(0)).all(1) & (np.abs(self.n @ n) > 0.999))[0]
        near = near[np.abs((self.T[near][..., :3] - p[0]) @ n).max(1) < PLANE] if len(near) else near
        if len(near):                    # (most of them only lie beside it)
            t = self.T[near][..., :3]
            near = near[~(_beside(t, p[None], n) | _beside(p[None], t, n))]
        out = []
        for t in self.T[near]:
            part = q[None]
            for k in range(3):
                side = np.cross(n, t[(k + 1) % 3, :3] - t[k, :3])
                size = np.linalg.norm(side)
                if size < 1e-6 or not len(part):
                    part = part[:0]
                    break
                side = side / size * (1 if (t[(k + 2) % 3, :3] - t[k, :3]) @ side > 0 else -1)
                part = _halves(part, t[k, :3], side)[1]
            if _area(part) > 0.5:
                out.append((t, part))
        return out, n

    def cut(self, q, apart=SEEN):
        """a triangle (3, 9) -> (its parts that this area shows too, with another light, (k, 3, 9)), the rest (apart: how far another it must be, of 255). Along the outline of all these triangles together, not along each"""
        over, n = self.over(q)
        T = np.array([t[:, :3] for t, part in over if _apart(t, part) > apart]).reshape(-1, 3, 3)
        if not len(T):
            return q[None][:0], q[None]
        T = T - ((T - q[0, :3]) @ n)[..., None] * n
        sides = collections.Counter(frozenset(tuple(np.round(t[i], 1)) for i in (k, (k + 1) % 3)) for t in T for k in range(3))
        lines = []
        for t in T:
            for k in range(3):
                a, b = t[k], t[(k + 1) % 3]
                if sides[frozenset((tuple(np.round(a, 1)), tuple(np.round(b, 1))))] == 1 and np.linalg.norm(b - a) > 1e-6:
                    lines.append((a, b))
        gone, rest, todo = [], [], [(q, np.array(lines).reshape(-1, 2, 3))]
        while todo:
            ring, lines = todo.pop()
            lines = lines[_crosses(ring[:, :3], lines, n)]
            if not len(lines):
                (gone if _covers(T, ring[:, :3].mean(0), n) else rest).append(ring)
                continue
            # (the longest sides first: a street's edge is one line of many triangles)
            a, b = lines[int(np.argmax(np.linalg.norm(lines[:, 1] - lines[:, 0], axis=1)))]
            side = np.cross(n, b - a)
            for half in _split(ring, a, side / np.linalg.norm(side)):
                if half is not None:
                    todo.append((half, lines))
        gone, rest = (np.array([r[[0, k, k + 1]] for r in x for k in range(1, len(r) - 1)]).reshape(-1, 3, 9) for x in (gone, rest))
        return (gone, rest) if _area(rest) > 0.5 else (q[None], rest[:0])    # (all of it: in one piece)


def _lies(q):
    """a patch on the ground, no leaf"""
    m = np.cross(q[1, :3] - q[0, :3], q[2, :3] - q[0, :3])
    return abs(m[2]) > 0.7 * np.linalg.norm(m)


def _leaves(pic, twin):
    """{(list, triangle)}: the leaves of the bushes that both files have, from the very same ones on from leaf to leaf (a lamp that stands elsewhere in the other file has no such one)"""
    all_ = [(i, k, q) for i, l in enumerate(pic["layers"]) if l["how"] == "cut" for k, q in enumerate(_tris(l)) if not _lies(q)]
    left = np.ones(len(all_), bool)
    m, new = np.array([q[:, :3].mean(0) for _, _, q in all_]), np.array([j for j, (i, k, _) in enumerate(all_) if (i, k) in twin], int)
    while len(new):                      # (one bush lies in several lists)
        left[new] = False
        rest = np.where(left)[0]
        new = rest[np.array([np.linalg.norm(m[new] - m[j], axis=1).min() < BUSHY for j in rest], bool)]
    return {all_[j][:2] for j in np.where(~left)[0]}


def _things(T):
    """triangles (n, 3, 9) -> [their numbers]: what has a corner in common is one thing. Only the small ones"""
    up, at = list(range(len(T))), {}

    def top(j):
        while up[j] != j:
            j = up[j]
        return j
    for j, q in enumerate(T):
        for v in np.round(q[:, :3]).astype(int).tolist():
            up[top(j)] = top(at.setdefault(tuple(v), j))
    out = collections.defaultdict(list)
    for j in range(len(T)):
        out[top(j)].append(j)
    return [x for x in out.values() if np.ptp(T[x][..., :3], axis=(0, 1)).max() < THING]


def _double(pic, twin, there, leaf, at, n, inside, its):
    """the small things of see-through pictures behind the seam (lamps) that the other file has a little beside them: when most of one goes, all of it does. -> {(list, triangle)}, {list: [its triangles
    that the other's lamp lacks, moved and turned onto that]}. its = the other's triangles of such pictures"""
    names = [(i, k, q) for i, l in enumerate(pic["layers"]) if l["how"] == "cut" and not {"alone", "far", "edge", "both"} & set(l) for k, q in enumerate(_tris(l))
             if (i, k) not in leaf and ((q[:, :3] - at) @ n).min() > -ON and inside(q[:, :3])]
    T, out, more = np.array([q for _, _, q in names]).reshape(-1, 3, 9), set(), collections.defaultdict(list)
    others = [its[x] for x in _things(its)]
    for thing in _things(T):
        size = [_area(T[j][None]) for j in thing]
        gone = [names[j][:2] in twin or there.has(_spots(T[j][None, :, :3], 40)[0]).mean() >= MUCH for j in thing]
        if np.dot(size, gone) > sum(size) / 2:
            out.update(names[j][:2] for j in thing)
            for j, x in zip(thing, _lacks(T[thing], others)):
                more[names[j][0]].extend(x)
    return out, more


def _lacks(T, others):
    """a thing (n, 3, 9), those of the other file -> for each of its triangles what the same thing there has not, moved onto it (KH2 left out of each file the sides one cannot see there)"""
    def edges(x):                        # the directions of its level edges, in degrees
        e = (np.roll(x, -1, 1) - x)[..., :3].reshape(-1, 3)
        e = e[(np.abs(e[:, 2]) < SAME) & (np.linalg.norm(e, axis=1) > 4)]
        return np.unique(np.round(np.degrees(np.arctan2(e[:, 1], e[:, 0])) % 180, 1))

    def turned(p, w):
        c, s = np.cos(np.radians(w)), np.sin(np.radians(w))
        return np.concatenate([(p[..., :2] - at) @ np.array(((c, s), (-s, c))) + at, p[..., 2:]], -1)
    at = T[..., :2].reshape(-1, 2).mean(0)
    best = (0, None, None, None)
    for x in others:
        c = np.unique(np.round(x[..., :3].reshape(-1, 3), 2), axis=0)
        if np.linalg.norm(np.maximum(0, np.maximum(c.min(0) - T[..., :3].max((0, 1)), T[..., :3].min((0, 1)) - c.max(0)))) > BESIDE:
            continue
        w = (edges(x)[:, None] - edges(T)[None]).reshape(-1)
        w = (w + 90) % 180 - 90
        for turn in sorted({0.0, *np.round(w[np.abs(w) <= TURN], 1).tolist()}, key=abs):
            corners = np.unique(np.round(turned(T[..., :3], turn).reshape(-1, 3), 2), axis=0)
            way = (c[:, None] - corners[None]).reshape(-1, 3)
            way = way[np.linalg.norm(way, axis=1) < BESIDE]
            if not len(way):
                continue
            hits = (np.abs(way[:, None] - way[None]).max(2) < SAME).sum(1)          # (so many corners lie on one of the other's when it is moved so)
            k = int(np.lexsort((np.linalg.norm(way, axis=1), -hits))[0])
            if hits[k] > max(best[0], len(c) / 2, 3):
                best = (int(hits[k]), way[np.abs(way - way[k]).max(1) < SAME].mean(0), x, turn)
    if best[1] is None:
        return [[]] * len(T)
    has, out = _Own(best[2]), []
    c = best[2][..., :3].reshape(-1, 3)
    for q in T.copy():
        q[:, :3] = turned(q[:, :3], best[3]) + best[1]
        far = np.linalg.norm(q[:, None, :3] - c[None], axis=2)
        near = far.min(1) < 2 * SAME
        q[near, :3] = c[far.argmin(1)[near]]             # (no crack between the two halves)
        rest = has.cut(q, -1)[1]
        out.append(list(rest) if _area(rest) > 0.5 else [])
    return out


def _split(ring, at, n):
    """a convex ring (k, 9) -> its part before and its part behind the plane | None"""
    d = (ring[:, :3] - at) @ n
    d[np.abs(d) < ON] = 0
    out = []
    for s in (-d, d):
        if s.max() <= 0:
            out.append(None)
            continue
        got = []
        for i in range(len(ring)):
            j = (i + 1) % len(ring)
            if s[i] >= 0:
                got.append(ring[i])
            if s[i] * s[j] < 0:
                (e, f), (de, df) = ((ring[i], ring[j]), (d[i], d[j])) if tuple(ring[i]) < tuple(ring[j]) else ((ring[j], ring[i]), (d[j], d[i]))
                got.append(e + (f - e) * (de / (de - df)))
        out.append(np.array(got))
    return out


def _crosses(ring, lines, n):
    """which of the lines (m, 2, 3) go through the inside of a convex ring, not only along its sides"""
    if not len(lines):
        return np.zeros(0, bool)
    side = np.cross(n, np.roll(ring, -1, 0) - ring)
    size = np.linalg.norm(side, axis=1)
    side, at = side[size > ON] / size[size > ON, None], ring[size > ON]
    side = side * np.sign(((ring.mean(0) - at) * side).sum(1))[:, None]
    a, b = (((lines[:, i, None] - at[None]) * side[None]).sum(2) - 2 * ON for i in (0, 1))       # how far inside of each side both ends are
    with np.errstate(all="ignore"):
        t = a / (a - b)
    first = np.where((a < 0) & (b > 0), t, np.where((a < 0) & (b <= 0), np.inf, 0)).max(1)
    last = np.where((a > 0) & (b < 0), t, np.where((a <= 0) & (b <= 0), -np.inf, 1)).min(1)
    return (last - first) * np.linalg.norm(lines[:, 1] - lines[:, 0], axis=1) > 2 * ON


def _covers(T, p, n):
    """does one of the triangles of this plane lie over the place"""
    side = np.cross(n, np.roll(T, -1, 1) - T)
    side = side * np.sign(((np.roll(T, -2, 1) - T) * side).sum(2, keepdims=True))
    return bool((((p - T) * side).sum(2) >= -1e-6 * np.linalg.norm(side, axis=2)).all(1).any())


def _beside(a, b, n):
    """triangles (m, 3, 3) of one plane with the normal n: does b lie wholly beside one of the sides of a"""
    side = np.cross(n, np.roll(a, -1, 1) - a)
    side = side / np.maximum(np.linalg.norm(side, axis=2, keepdims=True), 1e-9)
    side = side * np.sign(((np.roll(a, -2, 1) - a) * side).sum(2, keepdims=True))
    return ((b[:, None, :, :] - a[:, :, None, :]) * side[:, :, None, :]).sum(3).max(2).min(1) <= ON


def _area(t):
    return float(np.linalg.norm(np.cross(t[:, 1, :3] - t[:, 0, :3], t[:, 2, :3] - t[:, 0, :3]), axis=1).sum() / 2) if len(t) else 0.0


def _apart(t, part):
    """how far the light of a triangle t is from that of the pieces in its plane, at their corners"""
    e, f = t[1, :3] - t[0, :3], t[2, :3] - t[0, :3]
    ee, ef, ff, d = e @ e, e @ f, f @ f, part[..., :3] - t[0, :3]
    de, df, det = d @ e, d @ f, ee * ff - ef * ef
    u, v = (ff * de - ef * df) / det, (ee * df - ef * de) / det
    light = t[0, 5:8] + u[..., None] * (t[1, 5:8] - t[0, 5:8]) + v[..., None] * (t[2, 5:8] - t[0, 5:8])
    return float(np.abs(light - part[..., 5:8]).max())


def _parts(q, meets, small=SMALL):
    """a triangle (3, 9) -> (small pieces that meet the other area, pieces that do not). meets(corners) = how much of it does, 0 .. 1"""
    todo, out = [q], ([], [])
    while todo:
        t = todo.pop()
        m = meets(t[:, :3])
        side = [np.linalg.norm(t[(k + 1) % 3, :3] - t[k, :3]) for k in range(3)]
        k = int(np.argmax(side))
        if m == 0 or m > 0.98 or side[k] <= small:
            out[0 if m >= 0.5 else 1].append(t)
            continue
        x, a, b, c = (t[k] + t[(k + 1) % 3]) / 2, t[k], t[(k + 1) % 3], t[(k + 2) % 3]
        todo += [np.array((x, b, c)), np.array((a, x, c))]
    return out


def _rooms(t, o, behind):
    """the names of the cubes of a ground table's floors behind the passage (its plates go on under the passage and beside it, where that area has no room). behind((n, 3) places) -> (n,)"""
    T = [p[[0, k, k + 1]] for p in (np.array(f[1:], float).reshape(-1, 3) + o for f in t["body"] if f[0] == "g") for k in range(1, len(p) - 1)]
    names = np.unique(_spots(T, 400)[0])
    at = np.stack([names // WIDE // WIDE - WIDE // 2 + 0.5, names // WIDE % WIDE - WIDE // 2 + 0.5, np.zeros(len(names))], -1)
    return names[behind(at * CELL)]


def _mark(pic, other, twin, there, walls, at, n, inside, rooms, own, mouth, bare=None, its=None):
    """the lists of one area; its own side lies before the plane. Lists with an earlier passage's marks stay as they are: they are not looked at again for this one (an area with two
    passages far from each other: DATA, Sunset Terrace). twin = {(list, triangle)}, there, walls = the other's cubes and _Walls, inside(corners) -> in the passage, rooms = _rooms of the other,
    own = _Own of the other, mouth(places) -> which of them lie behind the opening at the passage's other end, where only somebody who looks through it can see them, bare = _Bare of the other: what of a face in the passage has nothing of the other's in its place stays | None, its = the other's see-through triangles"""
    out, after, moved = [], pic.get("shade", {}).get("after"), 0
    leaf = _leaves(pic, twin) if bare is not None else set()
    double, more = _double(pic, twin, there, leaf, at, n, inside, its) if bare is not None else (set(), {})
    across = ACROSS if bare is None else SLANT
    for i, l in enumerate(pic["layers"]):
        if {"alone", "far", "edge", "both"} & set(l):       # (another passage's, somewhere else)
            out.append(l)
            continue
        t, sets = _tris(l), {"": [], "alone": [], "far": [], "edge": []}
        d = (t[..., :3] - at) @ n
        for k, q in enumerate(t):
            if d[k].max() < ON:
                sets[""].append(q)
                continue
            before, behind = _halves(q[None], at, n) if d[k].min() < -ON else ((), q[None])
            gone = (i, k) in twin or (i, k) in double
            if not gone and inside(q[:, :3], True):    # what stands across its other end stands in for all that lies behind it (a painted curtain)
                m = np.cross(q[1, :3] - q[0, :3], q[2, :3] - q[0, :3])
                gone = abs(m @ n) > across * np.linalg.norm(m)
            if not gone:
                c = there.has(_spots(behind[..., :3], 40)[0])
                gone = c.sum() >= MUCH * len(c)
                if gone and bare is not None and l["how"] == "cut" and inside(q[:, :3]) and (i, k) in leaf:
                    gone = False         # (leaves: each file lacks those that one cannot see from its own side. Only the very same ones go)
                if gone and bare is not None and l["how"] == "solid" and inside(q[:, :3]):
                    for p in behind:
                        x, y = _parts(p, bare.covered, SLOT)
                        if y:
                            sets["alone"] += x
                            for z in y:          # (its own: it stays when the way is shut too. But what of it lies in a face of the other's would show by turns with that one)
                                two, bit = own.cut(z)
                                sets["alone"].extend(two)
                                sets[""].extend(bit)
                        else:
                            sets["alone"].append(p)
                    sets[""].extend(before)
                    continue
            if gone:
                sets[""].extend(before)
                sets["alone"].extend(behind)
                continue
            left = [q]
            if l["how"] == "solid":
                two = [own.cut(p) for p in behind]
                if any(len(x) for x, _ in two):
                    sets["alone"].extend(p for x, _ in two for p in x)
                    left = [p for _, x in two for p in x]
                    if len(before) or inside(q[:, :3]):
                        sets[""].extend(before)
                        sets[""].extend(left)
                        continue
            for q in left:               # (or a house of its own that reaches over there)
                if len(before) or inside(q[:, :3]):
                    sets[""].append(q)
                else:
                    def high(p):         # (what is under the floor nobody sees: it has no say)
                        m = _spots(p, 200)[0]
                        over = np.searchsorted(rooms, m - TALL + 1) < np.searchsorted(rooms, m, "right")
                        under = ~over & (np.searchsorted(rooms, m, "right") < np.searchsorted(rooms, m + TALL))
                        return int(over.sum()) / max(1, len(m) - int(under.sum()))

                    def seen(p):
                        return float(mouth(_middles(_spots(p, 200)[0])).mean())
                    far, rest = walls.cut(q)
                    if not far:
                        rest = [q]
                    for p in rest:
                        x, y = _parts(p, high)
                        far += x
                        sets["edge"] += y if x else [p]
                    for p in far:        # (through the opening it would hide the other area)
                        x, y = _parts(p, seen)
                        sets["alone"] += x
                        sets["far"] += y
        sets["both"] = more.get(i, [])
        new = []
        for how, q in sets.items():
            for part in range(0, len(q), picture.MOST):
                if how == "" and len(q) == len(t) and not (sets["alone"] or sets["far"] or sets["edge"]):
                    new.append(l)        # (as it was, to the last number)
                    break
                x = np.array(q[part:part + picture.MOST])
                x[..., 5:] = np.round(x[..., 5:])
                new.append(dict(l, tris=picture._nums(x), **({how: other} if how else {})))
        out += new
        if after is not None and i < after:
            moved += len(new) - 1
    pic["layers"] = out
    if after is not None:
        pic["shade"]["after"] = after + moved
    pic["with"] = pic.get("with", []) + [other]


def _mixed(l, k, T, twin, s, along, wide):
    """a list -> its triangles, cut round the seam, each one's light there on the way to its twin's: the mean in the seam itself. twin = {(list, triangle): (T of the other, corners)}"""
    out = []
    for i, q in enumerate(T):
        j = twin.get((k, i))
        d = along(q[:, :3]) - s
        if j is None or d.min() > wide or d.max() < -wide:
            out.append(q)
            continue
        # (the other one's light rides along where x, y, z, u, v, light, alpha are cut: in a second copy)
        near = np.abs(q[:, None, :3] - j[None, :, :3]).max(-1).argmin(1)
        two = np.concatenate([q[:, :5], j[near][:, 5:8], q[:, 8:]], 1)
        n = along(np.eye(3)) - along(np.zeros(3))
        pieces, others = q[None], two[None]
        for x in (s - wide, s, s + wide):
            at = n * (x - along(np.zeros(3)))
            pieces, others = (np.concatenate(_halves(y, at, n)) for y in (pieces, others))
        f = np.clip(1 - np.abs(along(pieces[..., :3]) - s) / wide, 0, 1)[..., None] / 2
        pieces[..., 5:8] = np.round(pieces[..., 5:8] * (1 - f) + others[..., 5:8] * f)
        out.extend(pieces)
    l["tris"] = picture._nums(np.array(out))


def _own_side(p, off, at, n):
    """an area's solid triangles on its own side of the seam (behind the plane), all of which are always shown"""
    T = [_tris(l) for l in p["layers"] if l["how"] == "solid"]
    T = np.concatenate(T) if T else np.zeros((0, 3, 9))
    T[..., :3] += off
    d = (T[..., :3] - at) @ n
    across = (d.min(1) < -ON) & (d.max(1) > ON)
    return np.concatenate([T[d.min(1) >= -ON], _halves(T[across], at, n)[1]])


def twice(a, b):
    """a, b = (key, picture table, where its middle lies)"""
    def shown(p, off, other):            # far: 0 always, 1 edge, 2 far
        T, far = [], []
        for l in p["layers"]:
            if l["how"] == "solid" and l.get("alone") != other:
                T.append(_tris(l))
                far += [2 if l.get("far") == other else 1 if l.get("edge") == other else 0] * len(T[-1])
        T = np.concatenate(T) if T else np.zeros((0, 3, 9))
        T[..., :3] += off
        return T, np.array(far, int)
    (ka, pa, oa), (kb, pb, ob) = a, b
    (A, fa), (B, fb) = shown(pa, oa, kb), shown(pb, ob, ka)
    out = []
    for own, T in ((_Own(B[fb == 0]), A), (_Own(B[fb == 1]), A[fa < 2]), (_Own(B[fb == 2]), A[fa == 0])):      # (never both at once: far and the other one's far or edge)
        for q in T:
            for t, part in own.over(q)[0]:
                d = _apart(t, part)
                if d > SEEN:
                    out.append((_area(part), d, *part[..., :3].mean((0, 1))))
    return out


def join(a, b, mixed=False, seen=False):
    (ka, pa, ra, ga), (kb, pb, rb, gb) = a, b
    o, line = np.array(ra["at"], float), ra["line"]
    mid, n, (wide, deep, low, high) = np.array(line[:3]), np.array((line[3], line[4], 0.0)), line[5:]
    side = np.array((-n[1], n[0], 0.0))

    def flat(p):
        """whole lists -> their triangles, (list, triangle) of each"""
        t = [_tris(l) for l in p["layers"]]
        return np.concatenate(t), [(i, k) for i, x in enumerate(t) for k in range(len(x))]
    (A, na), (B, nb) = flat(pa), flat(pb)
    B = B.copy()
    B[..., :3] += o

    def along(p):
        return (p - mid) @ n

    def inside(p, sign, end=False):          # end: only in the half beyond the middle
        d, w, z = along(p) * sign, np.abs((p - mid) @ side), p[..., 2] - mid[2]
        return bool((not end or (d >= 0).all()) and (d <= deep + END).all() and (w <= wide).all() and (z >= low - ROOF).all() and (z <= high + ROOF).all())
    def mouth(p, sign):                      # (as wide as one who stands before the passage can look through both its ends)
        d = along(p) * sign - deep
        return (d >= 0) & (d <= MOUTH) & (np.abs((p - mid) @ side) <= wide + d * wide / deep) & (p[:, 2] - mid[2] <= high + ROOF + d)
    twins = _twins(A, B)
    if seen:
        SA, SB = (T[[p["layers"][i]["how"] == "solid" for i, _ in names]] for p, T, names in ((pa, A, na), (pb, B, nb)))
        bushes = [T[[p["layers"][i]["how"] == "cut" for i, _ in names]] for p, T, names in ((pa, A, na), (pb, B, nb))]
        s, apart = _ring(SA, SB, mid, n, side, deep, high, wide, np.concatenate(bushes))
    else:
        s, apart = _seam(A, B, twins, along, deep)
    if apart > LIKE:
        if not mixed or apart > REACH:
            raise ValueError("the light of the two is nowhere alike (%.0f of 255 apart)" % apart)
        for p, T, names, other, off in ((pa, A, na, {i: B[j] for i, j in twins}, 0), (pb, B, nb, {j: A[i] for i, j in twins}, o)):
            there, k = {names[i]: x for i, x in other.items()}, 0
            for i, l in enumerate(p["layers"]):
                size = len(l["tris"]) // 27
                if any(x[0] == i for x in there):
                    _mixed(l, i, T[k:k + size], there, s, along, min(MIX, deep))
                    t = _tris(l)
                    t[..., :3] -= off
                    l["tris"] = picture._nums(t)
                k += size
        (A, na), (B, nb) = flat(pa), flat(pb)
        B = B.copy()
        B[..., :3] += o
        twins = _twins(A, B)
    at = mid + n * s
    oa, ob = _Own(_own_side(pb, o, at, n)), _Own(_own_side(pa, 0, at, -n))
    fa, fb = A[along(A[..., :3]).min(1) < s], B[along(B[..., :3]).max(1) > s]
    _mark(pa, kb, {na[i] for i, _ in twins}, _Filled(fb), _Walls(fb), at, n, lambda p, end=False: inside(p, 1, end), _rooms(gb, o, lambda p: along(p) > deep), oa, lambda p: mouth(p, 1), _Bare(SB) if seen else None, bushes[1] if seen else None)
    # b in its own axes: the cubes and the passage lie in a's
    whole = [dict(l, tris=None) for l in pb["layers"]]
    for l, w in zip(pb["layers"], whole):
        t = _tris(l).copy()
        t[..., :3] += o
        w["tris"], w["own"] = t, l
    moved = dict(pb, layers=whole)
    _mark(moved, ka, {nb[j] for _, j in twins}, _Filled(fa), _Walls(fa), at, -n, lambda p, end=False: inside(p, -1, end), _rooms(ga, 0, lambda p: along(p) < -deep), ob, lambda p: mouth(p, -1), _Bare(SA) if seen else None, bushes[0] if seen else None)
    for l in moved["layers"]:
        own = l.pop("own")
        if isinstance(l["tris"], np.ndarray):
            l["tris"] = own["tris"]      # (as it was)
        else:
            t = _tris(l)
            t[..., :3] -= o
            l["tris"] = picture._nums(t)
    pb.update({k: moved[k] for k in ("layers", "with")})
    if seen:
        _steps(pb, o, ka, SA, at, n, lambda p: inside(p, 1), _steps(pa, 0, kb, SB, at, n, lambda p: inside(p, 1)))
    return s
