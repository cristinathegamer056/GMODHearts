"""DXT1 (BC1) blocks and VTF files with their smaller copies, without the game's vtex: the glass must come out the same on every PC and without
visible squares, so the encoder takes its time. Pure numpy.

  dxt1(rgb)                     (h, w, 3) uint8 -> bytes; sides are multiples of 4
  undxt1(data, w, h)            back to (h, w, 3) (tests)
  smaller(rgb)                  half the size, averaged in light (gamma 2.2), as the floor far away is seen
  vtf(path, rgb, kind, flags)   VTF 7.2 with every smaller copy; kind "dxt1" | "bgr" | "bgra" (h, w, 4)
"""
import struct

import numpy as np

CLAMP, NOLOD, ANISO, EIGHTBITALPHA = 0x4 | 0x8, 0x200, 0x10, 0x2000
FORMATS = {"dxt1": 13, "bgr": 3, "bgra": 12}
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
    pal = ca[:, None] + (cb - ca)[:, None] * _W[None, :, None]
    d = ((px[:, :, None] - pal[:, None]) ** 2).sum(-1)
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
    out = np.zeros((len(px), 2), np.uint32)
    for i in range(0, len(px), 65536):
        a, b, pick = _blocks(px[i:i + 65536].astype(np.float32))
        out[i:i + 65536, 0] = a.astype(np.uint32) | b.astype(np.uint32) << 16
        out[i:i + 65536, 1] = (pick.astype(np.uint32) << np.arange(0, 32, 2, dtype=np.uint32)).sum(1, dtype=np.uint32)
    return out.astype("<u4").tobytes()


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
    return dxt1(rgb)


def vtf(path, rgb, kind="dxt1", flags=CLAMP | ANISO):
    """rgb: square or not, sides powers of two. Returns the file's size"""
    h, w = rgb.shape[:2]
    if w & w - 1 or h & h - 1:
        raise ValueError("a picture of %d x %d" % (w, h))
    if kind == "bgra":
        flags |= EIGHTBITALPHA
    levels = [rgb]
    while max(levels[-1].shape[:2]) > 1:
        a = levels[-1]
        if min(a.shape[:2]) == 1:
            a = np.repeat(a, 2, 0) if a.shape[0] == 1 else np.repeat(a, 2, 1)
        levels.append(smaller(a))
    mean = (rgb[..., :3].reshape(-1, 3).mean(0) / 255).tolist()
    head = struct.pack("<4s2IIHHIHH4x3f4xfIBIBBH", b"VTF\0", 7, 2, 80, w, h, flags, 1, 0, *mean, 1.0, FORMATS[kind], len(levels), 0xFFFFFFFF, 0, 0, 1)
    head += bytes(80 - len(head))
    with open(path, "wb") as f:
        f.write(head)
        for a in reversed(levels):
            f.write(_body(a, kind))
        return f.tell()
