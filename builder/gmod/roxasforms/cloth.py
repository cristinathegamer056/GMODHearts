"""Roxas's clothes picture as something to draw on: where each piece of cloth lies in it, where each of its points sits on his body, and the drawing tools for the outfits.

Nothing of KH2 is kept here. The pieces are found on the player's PC, from his own model (which triangles hang together, SEEDS = a place inside each) and the
brightness of his own picture; all colours and lines of the outfits are ours. Pictures are N x N; u, v = KH2's 256 units, as in the model's own small picture.

  Cloth(rgb, uv, body, log) rgb = the picture (h, w, 3), any size: made N wide; uv (n, 3, 2) 0 .. 1 and body (n, 3, 3) cm in the bind pose = its triangles
  .base .light .mask .x .y .z .leg     picture, its brightness, {piece: 0 .. 1}, each point's place on the body (x = from the middle: he is mirrored), bool: the leg
  .on .recolour .plain .fold           pieces together / one in new colours / all of them / the cloth's own light and shadow, about 1
All others are plain functions on (N, N) and (N, N, 3) pictures. A design has two: color = the cloth in the light, glow = the light it gives by itself (black: none); where it
gives some, the room's light counts less. lit(color, glow) -> the one RGBA picture that is the same in the game ($selfillum: alpha = how much of a point needs no light).
"""
import numpy as np
from PIL import Image, ImageDraw

from . import px

N = 1024
OVER = 4                                     # drawn that much larger, then averaged
LUM = np.array([.299, .587, .114], np.float32)
V, U = (np.mgrid[0:N, 0:N].astype(np.float32) + .5) / 4
# a place (u, v) in each piece of the picture that hangs together; more than one: the PC's, then the disc's. A piece that is at none of them keeps his own colour
SEEDS = {"leg": (97.2, 103.2), "shirt": (239.8, 37), "shoe_side": (70.1, 14.5), "cuff": (85.8, 244.4), "jacket": (148.8, 203.8), "shoulder": (86.2, 35.7),
         "shoe_top": (189.5, 136), "shirt_collar": (193.1, 82.2), "sleeve": (185.7, 44.1), "shirt_in": (251.5, 220.3), "sole": (175.8, 234.8),
         "back_1": (170, 16.6), "collar": (154.8, 72.5), "in_1": ((127.4, 73.5), (54.1, 30.8)), "back_2": (191.3, 14.2), "necklace": (145.2, 54.1), "metal_1": (13.2, 57.6),
         "wrist": (249.8, 240.2), "metal_2": (9.8, 20.8), "wrist_in": (140.1, 8), "metal_3": (13.8, 79.3), "metal_4": (3.8, 64.3)}


# ---- drawing ----
def mix(a, b, m):
    m = np.clip(m, 0, 1)[..., None]
    return a * (1 - m) + np.asarray(b, np.float32) * m


def aa(d, s=4):
    """a distance (in units, minus = inside) as a mask with a soft edge"""
    return np.clip(.5 - d * s, 0, 1)


def curve(pts, n=24):
    """a smooth line through points (u, v) or (u, v, width)"""
    p = np.array(pts, float)
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    t = np.linspace(0, 1, n, endpoint=False)[:, None]
    o = [.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(q, q[1:], q[2:], q[3:])]
    return np.vstack(o + [p[-1:]])


def _canvas():
    im = Image.new("L", (N * OVER,) * 2)
    return im, ImageDraw.Draw(im)


def _down(im):
    return np.asarray(im.resize((N, N), Image.BOX)).astype(np.float32) / 255


def stroke(pts, width=2., smooth=True):
    """a line with round ends -> 0 .. 1; one width, or one a point (u, v, width)"""
    p = np.array(pts, float)
    p = p if p.shape[1] == 3 else np.c_[p, np.full(len(p), width)]
    p = curve(p) if smooth else p
    im, d = _canvas()
    k = 4 * OVER
    for a, b in zip(p, p[1:]):
        n = max(1, int(np.hypot(*(b - a)[:2]) * k / 3))
        for t in np.linspace(0, 1, n + 1):
            x, y, w = (a + (b - a) * t) * k
            r = max(w / 2, .6)
            d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return _down(im)


def shape(pts):
    return shapes([pts])


def shapes(polys):
    """outlines filled as one: no joints between them"""
    im, d = _canvas()
    for p in polys:
        d.polygon([(float(x) * 4 * OVER, float(y) * 4 * OVER) for x, y in p], fill=255)
    return _down(im)


def grow(m, n):
    """a mask n points fatter"""
    return np.clip(n + .5 - px.near(m < .5, n + 1), 0, 1) * (m < .5) + (m >= .5)


def inside(m):
    """how far to its edge, in units, minus = inside"""
    return (px.edt(m < .5) - px.edt(m >= .5)) / 4


def ramp_v(stops, by=V):
    """a picture whose colour changes with v (or `by`): [(v, RGB), ..]"""
    s = sorted(stops)
    return np.stack([np.interp(by, [a for a, _ in s], [c[i] for _, c in s]) for i in range(3)], -1).astype(np.float32)


def paint(color, glow, mask, core, shine=0., within=1.):
    """core = RGB or a picture; shine 0 .. 1 = how much of it lights by itself"""
    m = (mask * within)[..., None]
    core = np.broadcast_to(np.asarray(core, np.float32), color.shape)
    return color * (1 - m) + core * m, glow * (1 - m) + core * shine * m


def paint_edged(color, glow, mask, core, edge, n=3, shine=0., within=1.):
    """the same with an edge of n points round it that never shines"""
    o = np.maximum(grow(mask, n), mask) * within
    return paint(mix(color, edge, o), glow * (1 - o[..., None]), mask, core, shine, within)


def lit(color, glow):
    """In the design a point is seen as color * L * (1 - s) + glow, L = the room's light, s = glow's largest of R, G, B. The game has c * (L * (1 - a) + a): the same for every
    L when c * a = glow and c * (1 - a) = color * (1 - s)"""
    color, glow = np.clip(color, 0, 255), np.clip(glow, 0, 255)
    c = color * (1 - glow.max(-1, keepdims=True) / 255) + glow
    a = (glow @ LUM) / np.maximum(c @ LUM, 1e-3)
    return np.dstack([np.clip(c + .5, 0, 255), np.clip(a * 255 + .5, 0, 255)]).astype(np.uint8)


def fill(color, m, s, least=1e-4):
    """the colours where m is, spread out over the rest"""
    n = px.blur(m, s) + least
    return np.stack([px.blur(color[..., i] * m, s) / n for i in range(3)], -1)


# ---- the picture and his body ----
def _pieces(uv, log):
    """{name: which triangles}: those that share corners belong together. A piece that is not there has none (one line)"""
    q = np.round(uv * N).astype(np.int64)
    key = q[..., 0] * 100000 + q[..., 1]
    ids, at = np.unique(key, return_inverse=True)
    at, lab = at.reshape(-1, 3), np.arange(len(ids))
    while True:
        low = lab[at].min(1)
        new = lab.copy()
        for k in range(3):
            np.minimum.at(new, at[:, k], low)
        if (new == lab).all():
            break
        lab = new
    lab = lab[at[:, 0]]
    a, b, c = uv[:, 0] * 256, uv[:, 1] * 256, uv[:, 2] * 256

    def cross(p, r, s):
        return (r[..., 0] - p[..., 0]) * (s[..., 1] - p[..., 1]) - (r[..., 1] - p[..., 1]) * (s[..., 0] - p[..., 0])
    out, taken = {}, set()
    for n, places in SEEDS.items():
        out[n] = np.zeros(len(uv), bool)
        for s in np.array(places).reshape(-1, 2):
            w = np.stack([cross(a, b, s), cross(b, c, s), cross(c, a, s)])
            hit = np.nonzero(((w >= 0).all(0) | (w <= 0).all(0)) & (np.abs(cross(a, b, c)) > 1e-9))[0]
            hit = [j for j in hit if lab[j] not in taken]        # (two may lie on the same place)
            if hit:
                out[n] = lab == lab[hit[0]]
                taken.add(lab[hit[0]])
                break
    if not any(k.any() for k in out.values()):
        raise ValueError("not his clothes: none of their pieces is in this model")
    for n, k in out.items():
        if not k.any():
            log(f"roxas: his clothes: no place of {n} in this model: it keeps its own colour")
    return out


def _smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


class Cloth:
    def __init__(self, rgb, uv, body, log=print):
        im = Image.fromarray(np.asarray(rgb, np.uint8))
        self.base = np.asarray(im if im.size == (N, N) else im.resize((N, N), Image.BICUBIC)).astype(np.float32)
        self.light = self.base @ LUM
        self._lay(uv, body, log)
        self._find()

    def copy(self):
        c = object.__new__(Cloth)
        c.__dict__.update(self.__dict__, mask=dict(self.mask))
        return c

    def _lay(self, uv, body, log):
        """each point's place on the body and its piece; a few points beyond the edges, too"""
        pieces = _pieces(uv, log)
        self.names = list(pieces)
        pos, isl, area = np.zeros((N, N, 3), np.float32), np.full((N, N), -1), uv * N
        for i, n in sorted(enumerate(self.names), key=lambda r: -pieces[r[1]].sum()):       # small ones last
            for j in np.nonzero(pieces[n])[0]:
                x, y = area[j, :, 0], area[j, :, 1]
                d = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
                if abs(d) < 1e-6:
                    continue
                x0, x1 = max(int(x.min()), 0), min(int(x.max()) + 2, N)
                y0, y1 = max(int(y.min()), 0), min(int(y.max()) + 2, N)
                gx, gy = np.arange(x0, x1) + .5, np.arange(y0, y1)[:, None] + .5
                b = ((gx - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (gy - y[0])) / d
                c = ((x[1] - x[0]) * (gy - y[0]) - (gx - x[0]) * (y[1] - y[0])) / d
                a = 1 - b - c
                ok = (a >= -1e-4) & (b >= -1e-4) & (c >= -1e-4)
                p = np.stack([a, b, c], -1) @ body[j]
                p[..., 0] = abs(p[..., 0])
                pos[y0:y1, x0:x1][ok] = p[ok]
                isl[y0:y1, x0:x1][ok] = i
        d, (iy, ix) = px.edt(isl < 0, True)
        self._isl = np.where(d > 14, -1, isl[iy, ix])
        self.x, self.y, self.z = (pos[iy, ix, k] for k in range(3))
        self.leg = self._isl == self.names.index("leg")

    def _is(self, *names):
        return np.isin(self._isl, [self.names.index(n) for n in names]).astype(np.float32)

    def _find(self):
        """the kinds of cloth inside the pieces, by brightness and colour"""
        c, lum, is_ = self.base, self.light, self._is
        v, u = np.mgrid[0:N, 0:N] / 4.
        red, warm = _smooth(c[..., 0] - c[..., 1], 45, 80), _smooth(c[..., 0] - c[..., 2], 14, 26)     # the cream cloth is yellowish, its trims are grey
        z, front = {}, is_("jacket")
        jacket = is_("jacket", "shoulder", "sleeve")
        row = front * (v >= 148.3) * (v <= 155.2) * (u >= 139)
        black = 1 - _smooth(lum, 55, 110)
        band = is_("shoulder") * (v > 36) * black
        z["check_dark"] = np.clip(row * black + band, 0, 1)
        slash = is_("shoulder") * (v <= 36) * (1 - _smooth(lum, 60, 110))
        hem = is_("sleeve") * (1 - _smooth(lum, 55, 115)) * (v > 50)
        tape = front * (u < 139)
        trim = front * (v > 155) * (1 - tape) * (1 - warm) * _smooth(lum, 95, 140) * (1 - row)
        z["zip"] = np.clip(tape + is_("shirt") * (u >= 247.6) * (v > 1.5), 0, 1)
        z["jacket_trim"] = trim
        z["jacket_hem"] = np.clip(hem + slash + is_("back_1", "in_1", "back_2"), 0, 1)
        z["jacket"] = np.clip(jacket - z["check_dark"] - trim - tape - hem - slash, 0, 1)
        z["shirt_trim"] = np.clip(is_("shirt") * (v < 4) * _smooth(lum, 60, 95) + is_("shirt_collar"), 0, 1) * (1 - z["zip"])
        z["shirt"] = np.clip(is_("shirt", "shirt_in") - z["shirt_trim"] - z["zip"], 0, 1)
        z["collar"] = is_("collar")
        light = np.maximum(_smooth(lum, 62, 88) * (v > 113.2), v > 150)
        z["trousers"], z["hips"], z["cuffs"] = is_("leg") * light, is_("leg") * (1 - light), is_("cuff")
        grey = np.maximum(_smooth(lum, 62, 95), v < 7.2) * is_("shoe_side")
        z["shoe_sole"], z["shoe_side"] = np.clip(grey + is_("sole"), 0, 1), is_("shoe_side") * (1 - grey)
        top = is_("shoe_top")
        z["shoe_laces"], z["shoe_lines"] = top * red, top * (1 - red) * _smooth(lum, 85, 140)
        z["shoe_top"] = np.clip(top - z["shoe_laces"] - z["shoe_lines"], 0, 1)
        z["metal"] = is_("necklace", "metal_1", "metal_2", "metal_3", "metal_4")
        z["wrist_light"] = is_("wrist") * _smooth(lum, 95, 140)
        z["wrist_dark"] = np.clip(is_("wrist", "wrist_in") - z["wrist_light"], 0, 1)
        self.mask = {k: np.clip(m, 0, 1).astype(np.float32) for k, m in z.items()}

    def on(self, *parts):
        return np.clip(sum(self.mask[p] for p in parts), 0, 1)

    def recolour(self, img, part, ramp, contrast=1.):
        """one piece in new colours. ramp = [dark, mid, light]: its own brightness (folds, seams) picks the place between them; contrast > 1 = harder folds"""
        m = self.mask[part]
        w = m > .6
        if not w.any():
            return img
        a, b = np.percentile(self.light[w], [4, 97])
        md = np.median(self.light[w])
        t = np.where(self.light < md, .5 * (self.light - a) / max(md - a, 1), .5 + .5 * (self.light - md) / max(b - md, 1))
        t = np.clip(.5 + (t - .5) * contrast, -.25, 1.2)
        r = np.array(ramp, np.float32)
        c = np.stack([np.interp(t, [-.25, 0, .5, 1, 1.2], [r[0, i] * .55, *r[:, i], min(255, r[2, i] * 1.12)]) for i in range(3)], -1)
        return mix(img, c, m).astype(np.float32)

    def plain(self, ramps, contrast={}):
        """{piece: ramp} -> (color, glow); a piece not named keeps his own colours"""
        im = self.base.copy()
        for p, r in ramps.items():
            im = self.recolour(im, p, r, contrast.get(p, 1.))
        return im, np.zeros_like(im)

    def fold(self, part, p=.9, lo=.7, hi=1.14):
        if not (self.mask[part] > .6).any():
            return np.ones((N, N), np.float32)
        return np.clip((self.light / np.median(self.light[self.mask[part] > .6])) ** p, lo, hi)
