"""DXT1 (BC1) blocks and VTF files with their smaller copies, without the game's vtex: the glass must come out the same on every PC and without
visible squares, so the encoder takes its time. Pure numpy.

  dxt1(rgb)                     (h, w, 3) uint8 -> bytes; sides are multiples of 4
  dxt5(rgba)                    (h, w, 4) uint8 -> bytes: dxt1's colours, and an alpha of eight steps for each block of 4 x 4
  double_alpha(blocks)          DXT5 blocks with twice their alpha, 255 at the most; the colours stay to the last bit
  undxt1(data, w, h)            back to (h, w, 3) (tests)
  smaller(rgb)                  half the size, averaged in light (gamma 2.2), as the floor far away is seen
  vtf(path, rgb, kind, flags)   VTF 7.2 with every smaller copy; kind "dxt1" | "bgr" | "bgra", "dxt5" (h, w, 4)
  dds(data)                     a DXT5 .dds -> (w, h, [its copies' blocks, large to small]) | None: another kind, or not every copy is there
  as_dxt1(blocks)               DXT5 blocks without their alpha: the same colours in half the bytes
  vtf_blocks(path, w, h, kind, levels, flags)   those blocks as they are; kind "dxt1" | "dxt5"
"""
import struct

import numpy as np

CLAMP, NOLOD, ANISO, EIGHTBITALPHA = 0x4 | 0x8, 0x200, 0x10, 0x2000
FORMATS = {"dxt1": 13, "bgr": 3, "bgra": 12, "dxt5": 15}
_W = np.array([0.0, 1.0, 1 / 3, 2 / 3], np.float32)   # how much of the second colour each of the four has


def _pack(c):
    q = np.round(np.clip(c, 0, 255) * np.array([31, 63, 31], np.float32) / 255).astype(np.uint16)
    return q[:, 0] << 11 | q[:, 1] << 5 | q[:, 2]


def _unpack(v):
    r, g, b = v >> 11 & 31, v >> 5 & 63, v & 31
    return np.stack([r << 3 | r >> 2, g << 2 | g >> 4, b << 3 | b >> 2], -1).astype(np.float32)


def _try(px, a, b):
    """packed ends -> (error, ends in the four-colour order, picks)"""
    swap = a < b
    a, b = np.where(swap, b, a), np.where(swap, a, b)
    ca, cb = _unpack(a), _unpack(b)
    d = 0                                 # (one colour after the other: numpy is slow at sums of three)
    for k in range(3):
        pal = ca[:, k, None] + (cb[:, k] - ca[:, k])[:, None] * _W
        off = px[:, :, k, None] - pal[:, None]
        off *= off
        d = d + off if k else off
    pick = d.argmin(-1)
    pick[a == b] = 0                      # equal ends = the three-colour mode: only its first colour is safe
    return np.take_along_axis(d, pick[..., None], -1)[..., 0].sum(-1), a, b, pick


def _blocks(px):
    """(n, 16, 3) float32 -> (a, b, picks): ends along the main direction, then three rounds of least squares, the best kept"""
    mid = px.mean(1, keepdims=True)
    c = px - mid
    cov = np.einsum("nki,nkj->nij", c, c)
    v = np.linalg.eigh(cov)[1][:, :, 2].astype(np.float32)
    t = np.einsum("nki,ni->nk", c, v)
    ends = [mid[:, 0] + v * t.max(1)[:, None], mid[:, 0] + v * t.min(1)[:, None]]
    best = list(_try(px, _pack(ends[0]), _pack(ends[1])))
    for _ in range(3):
        w = _W[best[3]]
        aa, ab, bb = ((1 - w) ** 2).sum(1), ((1 - w) * w).sum(1), (w ** 2).sum(1)
        det = aa * bb - ab * ab
        ok = det > 1e-4
        ax, bx = np.einsum("nk,nki->ni", 1 - w, px), np.einsum("nk,nki->ni", w, px)
        s = np.where(ok, det, 1)[:, None]
        ea, eb = (ax * bb[:, None] - bx * ab[:, None]) / s, (bx * aa[:, None] - ax * ab[:, None]) / s
        got = _try(px, np.where(ok, _pack(ea), best[1]), np.where(ok, _pack(eb), best[2]))
        better = got[0] < best[0]
        for k in range(3):
            best[k] = np.where(better, got[k], best[k])
        best[3] = np.where(better[:, None], got[3], best[3])
    for k, s in ((k, s) for k in (1, 2) for s in (0x0800, 0x0020, 0x0001)):   # one step up / down of each end's colour
        for sign in (1, -1):
            shift = 11 if s == 0x0800 else 5 if s == 0x0020 else 0
            top = 63 if s == 0x0020 else 31
            now = best[k] >> shift & top
            can = now < top if sign > 0 else now > 0
            e = [best[1], best[2]]
            e[k - 1] = np.where(can, best[k].astype(np.int32) + sign * s, best[k]).astype(np.uint16)
            got = _try(px, *e)
            better = got[0] < best[0]
            for j in range(3):
                best[j] = np.where(better, got[j], best[j])
            best[3] = np.where(better[:, None], got[3], best[3])
    return best[1], best[2], best[3]


def dxt1(rgb):
    h, w = rgb.shape[:2]
    px = rgb.reshape(h // 4, 4, w // 4, 4, 3).swapaxes(1, 2).reshape(-1, 16, 3)
    _, first, which = np.unique(np.ascontiguousarray(px.reshape(-1, 48)).view("V48")[:, 0], return_index=True, return_inverse=True)
    px = px[first]                        # (equal blocks only once: DATA, a third to two thirds of a picture's)
    out = np.zeros((len(px), 2), np.uint32)
    for i in range(0, len(px), 65536):
        a, b, pick = _blocks(px[i:i + 65536].astype(np.float32))
        out[i:i + 65536, 0] = a.astype(np.uint32) | b.astype(np.uint32) << 16
        out[i:i + 65536, 1] = (pick.astype(np.uint32) << np.arange(0, 32, 2, dtype=np.uint32)).sum(1, dtype=np.uint32)
    return out[which].astype("<u4").tobytes()


def _steps(a, b):
    """two ends of an alpha block (n,) -> its eight values (n, 8), as the format has them: a > b = six between them, else four, and 0 and 255"""
    a, b, k = a[:, None].astype(np.float32), b[:, None].astype(np.float32), np.arange(1, 7, dtype=np.float32)
    six, four = (a * (7 - k) + b * k) / 7, np.concatenate([(a * (5 - k[:4]) + b * k[:4]) / 5, np.zeros_like(a), np.full_like(a, 255)], 1)
    return np.concatenate([a, b, np.where(a > b, np.floor(six + 0.5), np.floor(four + 0.5))], 1)


def _pack_alpha(a, b, pick):
    """-> (n, 2) words: both ends, sixteen numbers of three bits"""
    bits = (pick.astype(np.uint64) << np.arange(0, 48, 3, dtype=np.uint64)).sum(1, dtype=np.uint64)
    v = a.astype(np.uint64) | b.astype(np.uint64) << np.uint64(8) | bits << np.uint64(16)
    return np.stack([v & np.uint64(0xFFFFFFFF), v >> np.uint64(32)], 1).astype(np.uint32)


def _alpha(px):
    """(n, 16) alphas -> (n, 2) words: the ends as they are, or a little closer to each other, or the kind that has 0 and 255 beside them; the best"""
    _, first, which = np.unique(np.ascontiguousarray(px.astype(np.uint8)).view("V16")[:, 0], return_index=True, return_inverse=True)
    px = px[first].astype(np.float32)     # (equal ones only once)
    lo, hi = px.min(1), px.max(1)
    inside = (px > 0) & (px < 255)
    lo4, hi4 = np.where(inside, px, 255).min(1), np.where(inside, px, 0).max(1)
    none = ~inside.any(1)
    lo4, hi4 = np.where(none, 0, lo4), np.where(none, 0, hi4)
    best = None
    tries = [(np.floor(hi - (hi - lo) * i / 32 + 0.5), np.floor(lo + (hi - lo) * k / 32 + 0.5)) for i in (0, 1, 2) for k in (0, 1, 2)] + [(lo4, hi4)]
    for a, b in tries:
        d = np.abs(px[:, :, None] - _steps(a, b)[:, None])
        pick = d.argmin(-1)
        e = (np.take_along_axis(d, pick[..., None], -1)[..., 0] ** 2).sum(1)
        if best is None:
            best = [e, a, b, pick]
            continue
        better = e < best[0]
        best = [np.where(better, e, best[0]), np.where(better, a, best[1]), np.where(better, b, best[2]), np.where(better[:, None], pick, best[3])]
    return _pack_alpha(*best[1:])[which]


def _unalpha(v):
    """(n, 2) words -> ends, numbers (n, 16), alphas (n, 16)"""
    w = v[:, 0].astype(np.uint64) | v[:, 1].astype(np.uint64) << np.uint64(32)
    a, b = (w & np.uint64(255)).astype(np.int64), (w >> np.uint64(8) & np.uint64(255)).astype(np.int64)
    pick = (w[:, None] >> np.arange(16, 64, 3, dtype=np.uint64) & np.uint64(7)).astype(np.int64)
    return a, b, pick, np.take_along_axis(_steps(a, b), pick, 1)


def dxt5(rgba):
    h, w = rgba.shape[:2]
    a = rgba[..., 3].reshape(h // 4, 4, w // 4, 4).swapaxes(1, 2).reshape(-1, 16)
    out = np.zeros((len(a), 4), np.uint32)
    for i in range(0, len(a), 65536):
        out[i:i + 65536, :2] = _alpha(a[i:i + 65536])
    out[:, 2:] = np.frombuffer(dxt1(rgba[..., :3]), "<u4").reshape(-1, 2)
    return out.astype("<u4").tobytes()


def double_alpha(blocks):
    v = np.frombuffer(blocks, "<u4").reshape(-1, 4).copy()
    for i in range(0, len(v), 65536):
        a, b, pick, now = _unalpha(v[i:i + 65536, :2])
        want = np.minimum(now * 2, 255)
        # both ends doubled: the same steps, unless they pass 255 or change the kind of block
        c, d = np.minimum(a * 2, 255), np.minimum(b * 2, 255)
        off = np.abs(np.take_along_axis(_steps(c, d), pick, 1) - want).max(1)
        v[i:i + 65536, :2] = np.where(((off <= 1) & ((c > d) == (a > b)))[:, None], _pack_alpha(c, d, pick), _alpha(want))
    return v.astype("<u4").tobytes()


def undxt1(data, w, h):
    v = np.frombuffer(data, "<u4").reshape(-1, 2)
    a, b = v[:, 0] & 0xFFFF, v[:, 0] >> 16
    ca, cb = _unpack(a), _unpack(b)
    four = (a > b)[:, None]
    pal = np.stack([ca, cb, np.where(four, (2 * ca + cb) / 3, (ca + cb) / 2), np.where(four, (ca + 2 * cb) / 3, 0)], 1)
    pick = v[:, 1:] >> np.arange(0, 32, 2, dtype=np.uint32) & 3
    px = np.take_along_axis(pal, pick[..., None].astype(int), 1)
    return np.round(px).astype(np.uint8).reshape(h // 4, w // 4, 4, 4, 3).swapaxes(1, 2).reshape(h, w, 3)


_LIGHT = (np.arange(256) / 255.0).astype(np.float32) ** 2.2


def smaller(rgb):
    h, w, n = rgb.shape
    if n == 4:   # see-through: the plain mean of its alpha
        a = rgb[..., 3].astype(np.float32).reshape(h // 2, 2, w // 2, 2).mean((1, 3))
        return np.dstack([smaller(rgb[..., :3]), np.round(a).astype(np.uint8)])
    x = _LIGHT[rgb].reshape(h // 2, 2, w // 2, 2, 3).mean((1, 3))
    return np.round(x ** (1 / 2.2) * 255).astype(np.uint8)


def _body(rgb, kind):
    if kind == "bgra":
        return rgb[..., (2, 1, 0, 3)].tobytes()
    if kind == "bgr":
        return rgb[..., ::-1].tobytes()
    h, w = rgb.shape[:2]
    if min(h, w) < 4:
        rgb = np.pad(rgb, ((0, max(4 - h, 0)), (0, max(4 - w, 0)), (0, 0)), "edge")
    return dxt5(rgb) if kind == "dxt5" else dxt1(rgb)


def _head(w, h, kind, levels, flags, mean):
    head = struct.pack("<4s2IIHHIHH4x3f4xfIBIBBH", b"VTF\0", 7, 2, 80, w, h, flags, 1, 0, *mean, 1.0, FORMATS[kind], levels, 0xFFFFFFFF, 0, 0, 1)
    return head + bytes(80 - len(head))


def vtf(path, rgb, kind="dxt1", flags=CLAMP | ANISO):
    """rgb: square or not, sides powers of two. Returns the file's size"""
    h, w = rgb.shape[:2]
    if w & w - 1 or h & h - 1:
        raise ValueError("a picture of %d x %d" % (w, h))
    if kind in ("bgra", "dxt5"):
        flags |= EIGHTBITALPHA
    levels = [rgb]
    while max(levels[-1].shape[:2]) > 1:
        a = levels[-1]
        if min(a.shape[:2]) == 1:
            a = np.repeat(a, 2, 0) if a.shape[0] == 1 else np.repeat(a, 2, 1)
        levels.append(smaller(a))
    with open(path, "wb") as f:
        f.write(_head(w, h, kind, len(levels), flags, (rgb[..., :3].reshape(-1, 3).mean(0) / 255).tolist()))
        for a in reversed(levels):
            f.write(_body(a, kind))
        return f.tell()


def dds(data):
    if len(data) < 128 or data[:4] != b"DDS " or data[84:88] != b"DXT5":
        return None
    h, w = struct.unpack_from("<2I", data, 12)
    if not 0 < w <= 4096 or not 0 < h <= 4096 or w & w - 1 or h & h - 1 or struct.unpack_from("<I", data, 28)[0] != max(w, h).bit_length():
        return None
    at, out, x, y = 128, [], w, h
    for _ in range(max(w, h).bit_length()):
        n = max(1, (x + 3) // 4) * max(1, (y + 3) // 4) * 16
        out.append(data[at:at + n])
        at, x, y = at + n, max(1, x // 2), max(1, y // 2)
    return (w, h, out) if at <= len(data) else None


def as_dxt1(blocks):
    """DXT5's colours always lie on a line of four; DXT1 has that only when the first end is the greater one: else the ends change places"""
    v = np.frombuffer(blocks, "<u4").reshape(-1, 4)[:, 2:].copy()
    a, b = v[:, 0] & 0xFFFF, v[:, 0] >> 16
    swap, same = a < b, a == b
    v[:, 0] = np.where(swap, b | a << 16, v[:, 0])
    v[:, 1] = np.where(same, 0, np.where(swap, v[:, 1] ^ 0x55555555, v[:, 1]))
    return v.astype("<u4").tobytes()


def vtf_blocks(path, w, h, kind, levels, flags=CLAMP | ANISO):
    if kind == "dxt5":
        flags |= EIGHTBITALPHA
    with open(path, "wb") as f:
        f.write(_head(w, h, kind, len(levels), flags, (0.5, 0.5, 0.5)))   # (the mean colour is for the engine's own light: these pictures take none)
        for b in reversed(levels):
            f.write(b)
        return f.tell()
