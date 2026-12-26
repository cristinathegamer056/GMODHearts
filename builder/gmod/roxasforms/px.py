"""Picture tools for Roxas's form outfits, in NumPy alone: the player kit has no SciPy. Each gives what SciPy's gives (the designs were drawn with those: 1 of 255 at the most).

  edt(b, where)            distance of each point to the nearest False one, in points; where = also (y, x) of that point
  near(b, reach)           the same for a few points only, much faster: right up to `reach`, beyond it just more than that
  blur(a, s)               a Gauss curve of width s, or (down, across); mirrored at the edges, cut at 4 s
  close_grey(a, n)         gaps narrower than n x n points take the lighter colour round them (n odd)
  close_box(b, h, w)       the same for yes / no, h x w points (odd); outside the picture = no
  close_steps, open_steps(b, n)   n steps up, down, left, right: gaps are closed / thin pieces go
  largest(b)               the biggest piece alone (touching by a corner is not touching)
  look(a, y, x, edge)      a read at places between its points; outside = 0, or the edge's own
"""
import numpy as np

NONE = 1e6      # "far": no such point at all


def edt(b, where=False):
    b = np.asarray(b, bool)
    h, w = b.shape
    n = np.arange(h)[:, None]
    up = np.maximum.accumulate(np.where(b, -NONE, n), 0)            # the nearest one above and below in its own column
    down = np.minimum.accumulate(np.where(b, NONE, n)[::-1], 0)[::-1]
    row = np.where(n - up <= down - n, up, down)
    f = (np.minimum(np.abs(row - n), NONE).astype(np.float64) ** 2).T.copy()   # (across, down)
    # across: the lowest of the parabolas f[q] + (x - q)^2, all rows at once (Felzenszwalb and Huttenlocher, 2012)
    at, all_ = np.zeros((w, h), np.int32), np.arange(h)             # at[k] = whose parabola is the k-th
    start = np.full((w + 1, h), np.inf)                             # from where on it is the lowest
    start[0] = -np.inf
    top = np.zeros(h, np.int32)
    sq = np.arange(w, dtype=np.float64) ** 2
    for q in range(1, w):
        todo, new = all_, np.empty(h)
        fq = f[q] + sq[q]
        while len(todo):
            k = top[todo]
            v = at[k, todo]
            s = (fq[todo] - f[v, todo] - sq[v]) / (2 * (q - v))
            new[todo] = s
            bad = s <= start[k, todo]
            todo = todo[bad]
            top[todo] -= 1
        top += 1
        at[top, all_] = q
        start[top, all_] = new
        start[np.minimum(top + 1, w), all_] = np.inf
    k, near = np.zeros(h, np.int32), np.empty((w, h), np.int32)
    for q in range(w):
        while True:
            more = (start[np.minimum(k + 1, w), all_] < q) & (k < top)
            if not more.any():
                break
            k += more
        near[q] = at[k, all_]
    x = np.arange(w)[:, None]
    d = np.sqrt(np.take_along_axis(f, near, 0) + (x - near) ** 2).T.astype(np.float32)
    if not where:
        return d
    return d, (np.take_along_axis(row, near.T, 1).astype(np.int64).clip(0, h - 1), near.T.astype(np.int64))


def near(b, reach):
    b = np.asarray(b, bool)
    far = float((reach + 1) ** 2)
    d = np.where(b, np.float32(far), np.float32(0))
    for i in range(1, reach + 1):            # down its own column, then across
        d[i:] = np.minimum(d[i:], np.where(b[:-i], far, i * i))
        d[:-i] = np.minimum(d[:-i], np.where(b[i:], far, i * i))
    out = d.copy()
    for i in range(1, reach + 1):
        np.minimum(out[:, i:], d[:, :-i] + i * i, out=out[:, i:])
        np.minimum(out[:, :-i], d[:, i:] + i * i, out=out[:, :-i])
    return np.sqrt(out)


def _blur0(a, s):
    """down the columns"""
    r = int(4 * s + .5)
    if r < 1:
        return a
    k = np.exp(-.5 * (np.arange(r + 1) / s) ** 2)
    k /= k[0] + 2 * k[1:].sum()
    h = a.shape[0]
    p = np.pad(a, ((r, r), (0, 0)), mode="symmetric")
    if r <= 12:
        out = p[r:r + h] * k[0]
        for i in range(1, r + 1):
            out += (p[r - i:r - i + h] + p[r + i:r + i + h]) * k[i]
        return out
    n = 1
    while n < h + 2 * r:
        n *= 2
    n = next((m for m in (n * 5 // 8, n * 3 // 4) if m >= h + 2 * r), n)
    kern = np.zeros(n)
    kern[:r + 1], kern[-r:] = k, k[:0:-1]
    line = np.fft.rfft(p.T, n)              # (one row after the other: they lie side by side in memory)
    return np.fft.irfft(line * np.fft.rfft(kern).real, n)[:, r:r + h].T


def blur(a, s):
    down, across = s if isinstance(s, tuple) else (s, s)
    a = np.asarray(a, np.float64)
    return _blur0(_blur0(a, down).T, across).T.astype(np.float32)


def _slide(a, n, best, pad):
    """best = np.maximum / minimum of n (odd) points down the columns, n // 2 to each side; pad = what lies outside, None = mirrored"""
    r = n // 2
    p = np.pad(a, ((r, r), (0, 0)), mode="symmetric") if pad is None else np.pad(a, ((r, r), (0, 0)), constant_values=pad)
    size = 1
    while size * 2 <= n:
        p = best(p[:-size], p[size:])
        size *= 2
    rest = n - size
    return best(p[:-rest], p[rest:]) if rest else p


def _square(a, h, w, best, pad=None):
    return _slide(_slide(a, h, best, pad).T, w, best, pad).T


def close_grey(a, n):
    return _square(_square(a, n, n, np.maximum), n, n, np.minimum)


def close_box(b, h, w):
    return _square(_square(np.asarray(b, bool), h, w, np.logical_or, False), h, w, np.logical_and, False)


def _grow(b, n):
    for _ in range(n):
        c = b.copy()
        c[1:] |= b[:-1]
        c[:-1] |= b[1:]
        c[:, 1:] |= b[:, :-1]
        c[:, :-1] |= b[:, 1:]
        b = c
    return b


def _shrink(b, n):
    return ~_grow(~np.pad(b, 1), n)[1:-1, 1:-1]


def close_steps(b, n):
    return _shrink(_grow(np.asarray(b, bool), n), n)


def open_steps(b, n):
    return _grow(_shrink(np.asarray(b, bool), n), n)


def largest(b):
    b = np.asarray(b, bool)
    step = np.diff(np.pad(b, ((0, 0), (1, 1))).astype(np.int8), axis=1)
    (y, a), (_, z) = np.nonzero(step == 1), np.nonzero(step == -1)      # runs: row, first, last + 1
    if not len(y):
        return b.copy()
    up = list(range(len(y)))

    def of(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i
    i = j = 0       # j = a run of the row above that may still touch run i
    first = np.searchsorted(y, np.arange(b.shape[0] + 1))
    for row in range(1, b.shape[0]):
        i, j, ie, je = first[row], first[row - 1], first[row + 1], first[row]
        while i < ie and j < je:
            if a[i] < z[j] and a[j] < z[i]:
                up[of(i)] = of(j)
            if z[i] < z[j]:
                i += 1
            else:
                j += 1
    root = np.array([of(i) for i in range(len(y))])
    best = np.bincount(root, z - a).argmax()
    out = np.zeros_like(b)
    for i in np.nonzero(root == best)[0]:
        out[y[i], a[i]:z[i]] = True
    return out


def look(a, y, x, edge=False):
    h, w = a.shape
    y, x = np.asarray(y, np.float64), np.asarray(x, np.float64)
    inside = (y >= 0) & (y <= h - 1) & (x >= 0) & (x <= w - 1)
    y, x = y.clip(0, h - 1), x.clip(0, w - 1)
    y0, x0 = np.minimum(y.astype(np.int64), max(h - 2, 0)), np.minimum(x.astype(np.int64), max(w - 2, 0))
    fy, fx = y - y0, x - x0
    y1, x1 = np.minimum(y0 + 1, h - 1), np.minimum(x0 + 1, w - 1)
    out = (a[y0, x0] * (1 - fx) + a[y0, x1] * fx) * (1 - fy) + (a[y1, x0] * (1 - fx) + a[y1, x1] * fx) * fy
    return (out if edge else np.where(inside, out, 0)).astype(np.float32)
