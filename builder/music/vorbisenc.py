"""A small Ogg Vorbis encoder of our own (numpy only), for the music a PS2 build renders: a player's kit has no encoder.

  encode(pcm, rate, quality=0.0, tags=()) -> Ogg Vorbis bytes. pcm: float or int (n, 2) in int16 units.

From the PUBLIC Vorbis I specification (xiph.org): block sizes 256 / 2048, floor type 1, residue type 1, square polar
coupling (lossless on the integers), and code books made for each file from its own counts (two passes), so no tables
of any other encoder are needed. Ours: the choice of the noise level (_threshold: a bark-band spreading model) and of
short blocks (_transients). `quality`: dB less noise than the default, + = larger files.

The same sound gives the same file on every PC: no matrix product of numpy's in here. OpenBLAS adds in an order of its
own (another one per kind of processor), and in float32 that moved values lying half way between two steps to the other
side: a few of a song's millions. A disc's songs could differ from PC to PC that way (seen with OpenBLAS told to work as on
other processors). Now the transform is an FFT in float64, the bands are summed one addition at a time, and _transients sums whole numbers.
"""
import math

import numpy as np

try:
    import oggcut
except ImportError:
    from music import oggcut

LONG, SHORT = 2048, 256
RUN = 8                             # short blocks in the place of one long one: 8 x 128 = 1024 samples
OFFSET_DB = 14.5                    # noise under the spread signal, in dB (ours; compared with libvorbis in the tests' notes)
LOW_DB = 16                         # more under the bass, falling to nothing at 15 bark (2.7 kHz): it costs few bits there
FLOOR_DB = -math.log10(1.0649863e-07) * 20 / 255        # one step of the floor's table (spec 10.1: 256 steps to 1.0)
MULT = 2                            # floor values count two steps each
YRANGE = 128                        # the range that goes with MULT 2
XLONG = (4, 8, 12, 16, 20, 26, 32, 40, 48, 58, 70, 84, 100, 120, 144, 172, 206, 246, 294, 352, 420, 500, 596, 710, 820, 920)
XSHORT = (2, 4, 7, 11, 16, 24, 36, 52, 74, 98)
# residue classes: (largest value, books); a book = (dims, steps to either side, step size)
BOOKS = ((4, 1, 1), (4, 2, 1), (2, 4, 1), (2, 7, 1), (2, 15, 1), (2, 8, 1), (2, 8, 17), (1, 120, 17))
CLASSES = ((0, ()), (1, (0,)), (2, (1,)), (4, (2,)), (7, (3,)), (15, (4,)), (8 + 8 * 17, (6, 5)), (8 + 120 * 17, (7, 5)))
CDIM = {LONG: 2, SHORT: 2}          # partitions per class word
PART = {LONG: 32, SHORT: 16}


# --- transform ---

def _turns(n):
    """the factors before and behind the FFT that make it an MDCT"""
    i, k = np.arange(n), np.arange(n // 2)
    return np.exp(-1j * np.pi / n * i), 4 / n * np.exp(-2j * np.pi / n * (0.5 + n / 4) * (k + 0.5))


def _lines(kind, x):
    """forward MDCT of windowed blocks (2, frames, n) -> spectral lines (2, frames, m): the sum over i of
    4 / n * x[i] * cos(2 pi / n * (i + 0.5 + n / 4) * (k + 0.5)). The decoder's inverse, windowed and overlapped, gives the
    input back"""
    before, behind = kind.turns
    return np.stack([(np.fft.fft(c * before)[:, :kind.m] * behind).real for c in x])


def _slope(n):
    return np.sin(np.pi / 2 * np.sin(np.pi * (np.arange(n // 2) + 0.5) / n) ** 2)


def _window(n, prev, nxt):
    """the Vorbis window of a block of n samples next to blocks of prev and nxt samples"""
    w = np.zeros(n)
    for side, m in ((0, min(n, prev)), (1, min(n, nxt))):
        s = np.ones(n // 2)
        a = n // 4 - m // 4
        s[:a] = 0
        s[a:a + m // 2] = _slope(m)
        if side:
            w[n // 2:] = s[::-1]
        else:
            w[:n // 2] = s
    return w


# --- what may be heard ---

def _bark(f):
    return 13 * np.arctan(0.00076 * f) + 3.5 * np.arctan((f / 7500.0) ** 2)


class _Model:
    def __init__(self, n, rate):
        m = n // 2
        f = (np.arange(m) + 0.5) * rate / n
        z = _bark(f)
        bands = max(8, int(z[-1] * (3 if n == LONG else 1.5)))
        b = np.minimum((z / z[-1] * bands).astype(int), bands - 1)
        _, b = np.unique(b, return_inverse=True)
        bands = b.max() + 1
        self.width = np.bincount(b)
        self.band = b
        c = np.array([z[b == i].mean() for i in range(bands)])
        d = c[:, None] - c[None, :]                             # to band i from band j
        self.spread = (10 ** (np.where(d >= 0, -12 * d, 25 * d) / 10)).astype(np.float32)
        self.spread /= self.spread.sum(1, keepdims=True).max()
        self.x = np.array([f[b == i].mean() for i in range(bands)]) * n / rate
        kf = f / 1000
        ath = 3.64 * kf ** -0.8 - 6.5 * np.exp(-0.6 * (kf - 3.3) ** 2) + 1e-3 * kf ** 4
        ath = np.where(f < 1000, np.minimum(ath, 8), np.minimum(ath, 90))
        self.ath = np.array([ath[b == i].min() for i in range(bands)])
        self.more = LOW_DB * np.clip(1 - c / 15, 0, 1)

    def threshold_db(self, power, offset):
        """power per line (frames, m) -> noise power per line in dB for each band"""
        e = np.zeros((len(self.width), len(power)))             # (bands, frames); no matrix product, see the top
        for b, line in zip(self.band, power.T):
            e[b] += line
        heard = np.zeros((len(power), len(self.width)))
        for b, row in enumerate(e):
            heard += row[:, None] * self.spread[:, b]
        e = e.T
        mean = 10 * np.log10(np.maximum(heard / self.width, 1e-12))
        near = 10 * np.log10(np.maximum(e / self.width, 1e-12))
        t = np.maximum(mean, near - 3) - offset - self.more
        # full scale is taken as 96 dB SPL; a sine of amplitude 1 has a line power of about 1/4 here
        return np.maximum(t, self.ath - 96 - 14)


def _posts(xs, m):
    """floor posts in a coarse-to-fine order: [0, m, then the list halved again and again]"""
    out = [0, m]
    todo = [list(xs)]
    while todo:
        nxt = []
        for q in todo:
            if q:
                h = len(q) // 2
                out.append(q[h])
                nxt += [q[:h], q[h + 1:]]
        todo = nxt
    return out


class _Floor:
    def __init__(self, xs, m):
        self.m, self.x = m, _posts(xs, m)
        self.bits = m.bit_length() - 1
        self.order = np.argsort(self.x)
        self.near = []                                          # (lower, upper) neighbour among the posts before it
        for i in range(2, len(self.x)):
            lo = max((j for j in range(i) if self.x[j] < self.x[i]), key=lambda j: self.x[j])
            hi = min((j for j in range(i) if self.x[j] > self.x[i]), key=lambda j: self.x[j])
            self.near.append((lo, hi))

    def code(self, y):
        """wanted post values (frames, posts) 0..YRANGE-1 -> (values to write, curve (frames, m) in table steps)"""
        n = len(y)
        y = np.clip(y, 0, YRANGE - 1).astype(np.int64)
        val = y.copy()
        used = np.zeros(y.shape, dtype=bool)
        used[:, :2] = True
        for i, (lo, hi) in enumerate(self.near, 2):
            x0, x1, x = self.x[lo], self.x[hi], self.x[i]
            dy = y[:, hi] - y[:, lo]
            p = y[:, lo] + np.sign(dy) * (np.abs(dy) * (x - x0) // (x1 - x0))
            d = y[:, i] - p
            d[np.abs(d) < 2] = 0                                # within a step of the line: not worth a post
            y[:, i] = p + d
            high, low = YRANGE - p, p
            room = np.minimum(high, low)
            v = np.where(d > 0, np.where(d < room, 2 * d, d + low), np.where(-d <= room, -2 * d - 1, high - d - 1))
            # past the room on one side only: the rest of the range is counted straight on (spec 7.2.4)
            v = np.where((d > 0) & (d >= room) & (high <= low), 2 * d, v)
            v = np.where((d < 0) & (-d > room) & (high > low), -2 * d - 1, v)
            val[:, i] = np.where(d == 0, 0, v)
            on = d != 0
            used[:, i] = on
            used[on, lo] = used[on, hi] = True
        return val, self.curve(y, used)

    def curve(self, y, used):
        o = self.order
        xs = np.array(self.x)[o]
        y, used = y[:, o] * MULT, used[:, o]
        k = np.arange(len(xs))
        prev = np.maximum.accumulate(np.where(used, k, -1), axis=1)
        nxt = np.minimum.accumulate(np.where(used, k, len(xs))[:, ::-1], axis=1)[:, ::-1]
        line = np.arange(self.m)
        seg = np.searchsorted(xs, line, side="right") - 1
        a, b = prev[:, seg], nxt[:, seg + 1]
        rows = np.arange(len(y))[:, None]
        ya, dx, dy = y[rows, a], xs[b] - xs[a], y[rows, b] - y[rows, a]
        return ya + np.sign(dy) * (np.abs(dy) * (line - xs[a]) // dx)


# --- bits ---

def _lengths(count, limit=24):
    """Huffman code lengths (0 = unused), at least two codes"""
    import heapq
    count = np.asarray(count, dtype=np.int64).copy()
    if np.count_nonzero(count) < 2:
        for i in np.argsort(-count, kind="stable")[:2]:
            count[i] = max(count[i], 1)
        if np.count_nonzero(count) < 2:
            count[:2] = 1
    use = np.nonzero(count)[0]
    while True:
        heap = [(int(count[i]), k, k) for k, i in enumerate(use)]
        heapq.heapify(heap)
        parent, n = {}, len(use)
        while len(heap) > 1:
            a, b = heapq.heappop(heap), heapq.heappop(heap)
            parent[a[2]] = parent[b[2]] = n
            heapq.heappush(heap, (a[0] + b[0], n, n))
            n += 1
        depth = {n - 1: 0}
        for k in range(n - 2, -1, -1):
            depth[k] = depth[parent[k]] + 1
        out = np.zeros(len(count), dtype=np.int64)
        out[use] = [depth[k] for k in range(len(use))]
        if out.max() <= limit:
            return out
        count[use] = (count[use] + 1) // 2 + 1                  # flatter counts until the longest code fits


def _codes(lengths):
    """spec 3.2.1: entries in order take the lowest free code of their length -> codes, first bit lowest"""
    marker, out = [0] * 33, np.zeros(len(lengths), dtype=np.int64)
    for i, n in enumerate(lengths):
        n = int(n)
        if not n:
            continue
        e = marker[n]
        out[i] = int(format(e, "0%db" % n)[::-1], 2)
        for j in range(n, 0, -1):
            if marker[j] & 1:
                marker[j] = marker[1] + 1 if j == 1 else marker[j - 1] << 1
                break
            marker[j] += 1
        for j in range(n + 1, 33):
            if marker[j] >> 1 == e:
                e = marker[j]
                marker[j] = marker[j - 1] << 1
            else:
                break
    return out


class _Bits:
    def __init__(self):
        self.v, self.n = 0, 0

    def put(self, v, n):
        self.v |= (int(v) & ((1 << n) - 1)) << self.n
        self.n += n

    def bytes(self):
        return self.v.to_bytes((self.n + 7) // 8, "little")


def _float_word(v):
    """spec 9.2.2: whole numbers only"""
    return (0x80000000 if v < 0 else 0) | 788 << 21 | abs(int(v))


def _put_book(b, dims, lengths, lattice=None):
    b.put(int.from_bytes(b"BCV", "little"), 24)
    b.put(dims, 16)
    b.put(len(lengths), 24)
    b.put(0, 1)
    b.put(1, 1)
    for n in lengths:
        b.put(1 if n else 0, 1)
        if n:
            b.put(n - 1, 5)
    if lattice is None:
        b.put(0, 4)
        return
    side, step = lattice
    b.put(1, 4)
    b.put(_float_word(-side * step), 32)
    b.put(_float_word(step), 32)
    bits = (2 * side).bit_length()
    b.put(bits - 1, 4)
    b.put(0, 1)
    for k in range(2 * side + 1):
        b.put(k, bits)


# --- the encoder ---

def _transients(mono, blocks):
    """which long blocks become a run of short ones: a jump of 10 dB between 2.7 ms pieces of the upper band. mono: float64,
    multiples of 1/2, so the sums are exact"""
    d = np.diff(mono, prepend=mono[:1])
    d = np.diff(d, prepend=d[:1])
    hop = 128
    n = len(d) // hop
    if n < 8:
        return np.zeros(blocks, dtype=bool)
    e = (d[:n * hop].reshape(n, hop) ** 2).mean(1) + 4.0
    past = np.stack([np.concatenate([np.full(k, e[0]), e[:-k]]) for k in range(1, 7)]).mean(0)
    hit = np.nonzero((e > 10 * past) & (e > 400))[0]
    out = np.zeros(blocks, dtype=bool)
    k = (hit * hop + hop // 2 + LONG // 4) // (LONG // 2)
    out[k[k < blocks]] = True
    return out


def _couple(q):
    """(2, ...) integers -> magnitude and angle (spec 4.3.5 undone)"""
    left, right = q
    big = np.abs(left) > np.abs(right)
    mag = np.where(big, left, right)
    ang = np.where(big, np.where(left > 0, left - right, right - left), np.where(right > 0, left - right, right - left))
    return np.stack([mag, ang])


class _Kind:
    """everything of one block size"""

    def __init__(self, n, rate):
        self.n, self.m = n, n // 2
        self.turns, self.model = _turns(n), _Model(n, rate)
        self.floor = _Floor(XLONG if n == LONG else XSHORT, self.m)
        self.part, self.parts = PART[n], self.m // PART[n]


def _analyse(kind, x, offset):
    """x: windowed blocks (2, frames, n) -> (floor values (frames, posts), residue (2, frames, m) int, silent (frames))"""
    spec = _lines(kind, x)
    p = (spec ** 2).mean(0)
    t = kind.model.threshold_db(p, offset)
    xs = np.array(kind.floor.x, dtype=float)
    want = np.empty((len(t), len(xs)))
    pos = kind.model.x
    j = np.clip(np.searchsorted(pos, xs) - 1, 0, len(pos) - 2)
    w = np.clip((xs - pos[j]) / (pos[j + 1] - pos[j]), 0, 1)
    want[:] = t[:, j] * (1 - w) + t[:, j + 1] * w
    db = want + 10 * np.log10(12)                               # rounding to whole steps makes step^2 / 12 of noise
    y = np.round((db / FLOOR_DB + 255) / MULT)
    val, curve = kind.floor.code(y)
    q = np.round(spec / 10 ** ((curve - 255) * FLOOR_DB / 20)).astype(np.int64)
    top = CLASSES[-1][0] // 2
    q = np.clip(q, -top, top)
    return val, q, ~q.any(axis=(0, 2))


def encode(pcm, rate, quality=0.0, tags=()):
    pcm = np.clip(np.round(np.asarray(pcm, dtype=np.float64)), -32768, 32767) / 32768
    n, half = len(pcm), LONG // 2
    blocks = (n + half - 1) // half + 1                         # block k is centred on sample k x 1024
    pad = np.concatenate([np.zeros((LONG, 2)), pcm, np.zeros((2 * LONG, 2))])
    short = _transients(pcm.sum(1) * 16384, blocks)
    offset = OFFSET_DB + quality
    kinds = {LONG: _Kind(LONG, rate), SHORT: _Kind(SHORT, rate)}

    # the packets in their order: (size, centre, previous size, next size)
    size = np.repeat(np.where(short, SHORT, LONG), np.where(short, RUN, 1))
    first = np.cumsum(np.where(short, RUN, 1)) - np.where(short, RUN, 1)
    which = np.repeat(np.arange(blocks), np.where(short, RUN, 1))
    centre = which * half + np.where(size == SHORT, (np.arange(len(size)) - first[which]) * (SHORT // 2) - (RUN - 1) * SHORT // 4, 0)
    last = int(np.argmax(np.cumsum((size[:-1] + size[1:]) // 4) >= n)) + 2
    size, which, centre = size[:last], which[:last], centre[:last]          # no packet after the one that reaches the end
    prev, nxt = np.concatenate([[LONG], size[:-1]]), np.concatenate([size[1:], [LONG]])

    packets = len(size)
    tok = []                                                    # (packet, order, book, entry) arrays
    raw = []                                                    # (packet, order, value, bits) arrays
    silent = np.zeros(packets, dtype=bool)
    for s in (LONG, SHORT):
        kind, idx = kinds[s], np.nonzero(size == s)[0]
        for part in np.array_split(idx, len(idx) // 1500 + 1) if len(idx) else ():
            x = np.empty((2, len(part), s))
            at = LONG + centre[part] - s // 2
            g = at[:, None] + np.arange(s)
            x[0], x[1] = pad[g, 0], pad[g, 1]
            for a in (SHORT, LONG):
                for b in (SHORT, LONG):
                    k = (prev[part] == a) & (nxt[part] == b)
                    if k.any():
                        x[:, k] *= _window(s, a, b)
            val, q, quiet = _analyse(kind, x, offset)
            silent[part] = quiet
            _tokens(kind, part, val, _couple(q), ~quiet, tok, raw)
    flag = size == LONG
    o = np.zeros(packets, dtype=np.int64)
    raw.append((np.arange(packets), o, flag.astype(np.int64) << 1, o + 2))      # audio packet, mode number
    raw.append((np.arange(packets), o + 1, (prev == LONG) * 1 + (nxt == LONG) * 2, np.where(flag, 2, 0)))

    books, audio = _pack(tok, raw, packets)
    ident = b"\x01vorbis" + bytes(4) + b"\x02" + int(rate).to_bytes(4, "little") + bytes(12) + bytes([11 << 4 | 8, 1])
    text = [b"GMODHearts"] + [("%s=%s" % t).encode() for t in tags]
    comment = b"\x03vorbis" + len(text[0]).to_bytes(4, "little") + text[0] + (len(text) - 1).to_bytes(4, "little")
    comment += b"".join(len(t).to_bytes(4, "little") + t for t in text[1:]) + b"\x01"
    end = np.concatenate([[0], np.cumsum((size[:-1] + size[1:]) // 4)])
    return oggcut._mux([ident, comment, _setup(books, kinds)], audio, [int(min(e, n)) for e in end])


# book numbers: 0/1 the first two floor posts and the others (long), 2/3 (short), 4/5 class words, then BOOKS
B_FLOOR, B_CLASS, B_RES = {LONG: 0, SHORT: 2}, {LONG: 4, SHORT: 5}, 6


def _tokens(kind, packet, val, q, on, tok, raw):
    """everything one batch of blocks writes. Order inside a packet: floor (2 channels), then per stage, per group of
    partitions: the class words, then the partitions' values"""
    f = len(packet)
    posts = val.shape[1]
    for ch in (0, 1):
        base = 10 + ch * 1000
        raw.append((packet, np.full(f, base), on.astype(np.int64), np.ones(f, np.int64)))
        p = packet[on]
        for j in (0, 1):
            raw.append((p, np.full(len(p), base + 1 + j), val[on, j], np.full(len(p), YRANGE.bit_length() - 1)))
        oo = np.broadcast_to(base + 3 + np.arange(posts - 2), (len(p), posts - 2))
        tok.append((np.repeat(p, posts - 2), oo.ravel(), np.full(oo.size, B_FLOOR[kind.n] + 1), val[on, 2:].ravel()))
    q = q[:, on].reshape(2, -1, kind.parts, kind.part)
    p = packet[on]
    if not len(p):
        return
    big = np.abs(q).max(-1)
    cls = np.searchsorted([c[0] for c in CLASSES], big)
    d = CDIM[kind.n]
    groups = kind.parts // d
    c = cls.reshape(2, len(p), groups, d)
    word = np.zeros(c.shape[:3], dtype=np.int64)
    for k in range(d):
        word = word * len(CLASSES) + c[..., k]                  # the first partition is the highest digit (spec 8.6.2)
    UNIT = 1 << 12                                              # room for one group's values in the order number
    base = 10000
    for ch in (0, 1):
        oo = np.broadcast_to(base + np.arange(groups) * UNIT + ch, (len(p), groups))
        tok.append((np.repeat(p, groups), oo.ravel(), np.full(oo.size, B_CLASS[kind.n]), word[ch].ravel()))
    for ci, (_, stages) in enumerate(CLASSES):
        for st, bk in enumerate(stages):
            dims, side, step = BOOKS[bk]
            ch, fr, pa = np.nonzero(cls == ci)
            if not len(ch):
                continue
            v = q[ch, fr, pa]
            if step > 1:
                v = np.clip(_div(v, step), -side, side)
            elif st:
                big_step = BOOKS[stages[0]][2]
                v = v - np.clip(_div(v, big_step), -BOOKS[stages[0]][1], BOOKS[stages[0]][1]) * big_step
            v = v.reshape(len(v), -1, dims) + side
            e = np.zeros(v.shape[:2], dtype=np.int64)
            for k in range(dims - 1, -1, -1):
                e = e * (2 * side + 1) + v[..., k]
            cnt = e.shape[1]
            g, inside = pa // d, pa % d
            o0 = base + st * groups * UNIT + g * UNIT + 2 + (inside * 2 + ch) * 64
            oo = o0[:, None] + np.arange(cnt)
            tok.append((np.repeat(p[fr], cnt), oo.ravel(), np.full(oo.size, B_RES + bk), e.ravel()))


def _div(v, step):
    """to the nearest multiple"""
    return np.sign(v) * ((np.abs(v) + step // 2) // step)


def _entries():
    c = len(CLASSES)
    return [2, YRANGE, 2, YRANGE, c ** CDIM[LONG], c ** CDIM[SHORT]] + [(2 * s + 1) ** d for d, s, _ in BOOKS]


def _pack(tok, raw, packets):
    """-> (code lengths per book, [packet bytes])"""
    pk = np.concatenate([t[0] for t in tok])
    od = np.concatenate([t[1] for t in tok])
    bk = np.concatenate([t[2] for t in tok])
    en = np.concatenate([t[3] for t in tok])
    sizes = _entries()
    start = np.cumsum([0] + sizes)
    count = np.bincount(start[bk] + en, minlength=start[-1])
    books = [_lengths(count[a:b]) for a, b in zip(start, start[1:])]
    codes = np.concatenate([_codes(b) for b in books])
    lens = np.concatenate(books)
    v = np.concatenate([codes[start[bk] + en]] + [r[2] for r in raw])
    n = np.concatenate([lens[start[bk] + en]] + [r[3] for r in raw])
    pk = np.concatenate([pk] + [r[0] for r in raw])
    od = np.concatenate([od] + [r[1] for r in raw])
    o = np.argsort(pk * (1 << 26) + od, kind="stable")
    v, n, pk = v[o], n[o], pk[o]
    bits = np.bincount(pk, weights=n, minlength=packets).astype(np.int64)
    size = (bits + 7) // 8
    at = np.concatenate([[0], np.cumsum(size)])
    before = np.concatenate([[0], np.cumsum(n)[:-1]])
    first = np.concatenate([[0], np.cumsum(bits)[:-1]])
    pos = at[pk] * 8 + before - first[pk]
    k = np.repeat(np.arange(len(n)), n)
    j = np.arange(len(k)) - np.repeat(before, n)
    out = np.zeros(int(at[-1]) * 8, dtype=np.uint8)
    out[pos[k] + j] = v[k] >> j & 1
    data = np.packbits(out, bitorder="little").tobytes()
    return books, [data[a:b] for a, b in zip(at, at[1:])]


def _setup(books, kinds):
    b = _Bits()
    for x in b"\x05vorbis":
        b.put(x, 8)
    b.put(len(books) - 1, 8)
    dims = [1, 1, 1, 1, CDIM[LONG], CDIM[SHORT]]
    for i, lengths in enumerate(books):
        if i < B_RES:
            _put_book(b, dims[i], lengths)
        else:
            d, side, step = BOOKS[i - B_RES]
            _put_book(b, d, lengths, (side, step))
    b.put(0, 6)                                                 # one time placeholder
    b.put(0, 16)
    order = (SHORT, LONG)                                       # floor, residue, mapping and mode 0 = short, 1 = long
    b.put(1, 6)
    for s in order:
        f = kinds[s].floor
        rest = f.x[2:]
        groups = [rest[i:i + 8] for i in range(0, len(rest), 8)]
        sizes = sorted({len(g) for g in groups})
        b.put(1, 16)
        b.put(len(groups), 5)
        for g in groups:
            b.put(sizes.index(len(g)), 4)
        for z in sizes:
            b.put(z - 1, 3)
            b.put(0, 2)
            b.put(B_FLOOR[s] + 1 + 1, 8)
        b.put(MULT - 1, 2)
        b.put(f.bits, 4)
        for x in rest:
            b.put(x, f.bits)
    b.put(1, 6)
    for s in order:
        b.put(1, 16)
        b.put(0, 24)
        b.put(kinds[s].m, 24)
        b.put(kinds[s].part - 1, 24)
        b.put(len(CLASSES) - 1, 6)
        b.put(B_CLASS[s], 8)
        for _, st in CLASSES:
            b.put((1 << len(st)) - 1, 3)
            b.put(0, 1)
        for _, st in CLASSES:
            for k in st:
                b.put(B_RES + k, 8)
    b.put(1, 6)
    for i in range(2):
        b.put(0, 16)
        b.put(0, 1)                                             # one submap
        b.put(1, 1)
        b.put(0, 8)                                             # one coupling step: channels 0 and 1
        b.put(0, 1)
        b.put(1, 1)
        b.put(0, 2)
        b.put(0, 8)
        b.put(i, 8)
        b.put(i, 8)
    b.put(1, 6)
    for i in range(2):
        b.put(i, 1)
        b.put(0, 32)
        b.put(i, 8)
    b.put(1, 1)
    return b.bytes()
