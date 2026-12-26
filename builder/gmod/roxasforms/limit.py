"""Limit Form: one sign, a royal-blue crown over its band: big on each knee, small on the sleeves, once on the back; silver piping. Painted, hardly any shine."""
import numpy as np
from PIL import Image, ImageDraw

from . import common as K
from . import px
from .cloth import N, U, V, fill, grow, mix, paint, paint_edged, ramp_v, shape, shapes, stroke

SILVER, SHINE = np.array((206, 208, 212), np.float32), .1
BLACK, GREY, BLUE = [[9, 9, 11], [27, 27, 30], [60, 60, 66]], [[70, 70, 72], [142, 142, 143], [198, 198, 197]], [[9, 20, 78], [22, 62, 168], [66, 112, 214]]
SUIT = K.suit([[42, 0, 5], [96, 2, 9], [150, 8, 18]], [[36, 0, 4], [84, 1, 7], [134, 7, 15]], jacket=BLACK, jacket_hem=BLACK, shirt=[[32, 0, 5], [82, 2, 10], [128, 8, 18]],
              hips=[[7, 7, 8], [20, 20, 22], [46, 46, 50]], shirt_trim=GREY, jacket_trim=GREY, check_dark=GREY, zip=[[54, 52, 54], [112, 110, 112], [164, 163, 164]],
              collar=BLUE, shoe_laces=BLUE, wrist_dark=BLUE, wrist_light=GREY, shoe_side=[[150, 78, 4], [232, 164, 12], [255, 214, 60]],
              shoe_top=[[158, 84, 4], [236, 170, 14], [255, 218, 70]], shoe_lines=[[110, 60, 8], [150, 88, 12], [190, 120, 24]], shoe_sole=[[44, 44, 48], [104, 105, 110], [186, 187, 192]])
TOP, MIDDLE, FOOT = (40, 86, 196), (18, 46, 146), (10, 20, 66)      # the crown's blues


def _soft(d, s=4):
    return np.clip(d * s + .5, 0, 1)


def _path(start, *seg, n=20):
    """an outline from curves: a piece = (control u, v, end u, v), or (u, v): straight"""
    o, p = [start], np.array(start, float)
    for s in seg:
        if len(s) == 2:
            o.append(s)
            p = np.array(s, float)
            continue
        c, e = np.array(s[:2], float), np.array(s[2:], float)
        o += [tuple((1 - t) ** 2 * p + 2 * t * (1 - t) * c + t * t * e) for t in np.linspace(0, 1, n + 1)[1:]]
        p = e
    return o


# 0, 0 = the middle of its foot, which hangs a little like a hoop seen from the front; the band under it: as wide, its ends cut straight, so that it is no smile
CROWN = _path((0, -22), (1.2, -13, 5.4, -9), (9.5, -10.5, 14.5, -18), (11.5, -10, 10.5, -3), (0, 3, -10.5, -3), (-11.5, -10, -14.5, -18), (-9.5, -10.5, -5.4, -9), (-1.2, -13, 0, -22))
BAND = _path((-10.4, -2.6), (0, 3.2, 10.4, -2.6), (9.9, 2.0), (0, 7.8, -9.9, 2.0), (-10.4, -2.6))


def _put(pts, at, ku=1., kv=None):
    return [(at[0] + x * ku, at[1] + y * (ku if kv is None else kv)) for x, y in pts]


def _edged(pts, e, cap=2.8):
    """an outline and its edge e all round, corners stay corners -> polygons to fill together"""
    p = [np.array(pts[0], float)]
    for q in pts[1:]:
        if np.hypot(*(np.array(q) - p[-1])) > 1e-6:
            p.append(np.array(q, float))
    if np.hypot(*(p[0] - p[-1])) < 1e-6:
        p.pop()
    p = np.array(p)
    a, k = np.roll(p, -1, 0) - p, len(p)
    s = np.sign((p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]).sum())
    n = np.stack([a[:, 1], -a[:, 0]], 1) * s / np.hypot(*a.T)[:, None]
    m = n + np.roll(n, 1, 0)
    far = np.maximum(np.hypot(*m.T), 1e-3)                  # half of it = the cosine of half the turn
    o = p + m / far[:, None] * (e * np.minimum(2 / far, cap))[:, None]
    return [p] + [np.array([p[i], p[(i + 1) % k], o[(i + 1) % k], o[i]]) for i in range(k)]


def _knee(c):
    """-> flat(polygons in cm): the distance (points) to a sign drawn on a plane that looks at the leg from between front and three-quarter and laid on the leg from there: the
    model's hard knee folds do not bend it. Across it is measured on the cloth from the sign's middle line, so that the outer points are not pulled long"""
    turn, mid, foot, slant, r, x0, x1 = np.radians(24), 4.5, 48, .05, 40, 288, 500
    seen = c.x * np.cos(turn) - c.z * np.sin(turn) - mid + np.clip(foot - c.y, 0, 40) * slant
    across = np.zeros((N, N))
    across[:, x0 + 1:x1] = np.cumsum(np.hypot(np.diff(c.x[:, x0:x1], axis=1), np.diff(c.z[:, x0:x1], axis=1)), 1)
    for v in range(440, 920):
        q = seen[v, x0:436]
        i = np.clip(np.argmin(abs(q)), 1, len(q) - 2)
        o = np.argsort(q[i - 1:i + 2])
        across[v] -= np.interp(0, q[i - 1:i + 2][o], across[v, x0 + i - 1:x0 + i + 2][o])       # between the points, or the edges get teeth
    across[440:920] = px.blur(across[440:920], (10, 0))

    def flat(polys):
        im = Image.new("L", (60 * r, 80 * r))
        d = ImageDraw.Draw(im)
        for o in polys:
            d.polygon([((30 + x) * r, (40 + y) * r) for x, y in o], fill=255)
        m = np.asarray(im) > 127
        return px.look(px.blur(px.edt(~m) - px.edt(m), 1.5) / r, (40 + foot - c.y) * r, (30 - across) * r, edge=True) * 8.6
    return flat


def _whole_pieces(c):
    """the pieces as this outfit needs them -> (hips, the checkerboard's dark squares, the jacket's own lines); c is changed"""
    m = c.mask
    hips = px.open_steps(m["hips"] > .5, 10)
    hips = px.close_steps(np.pad(hips, 40, mode="edge"), 14)[40:-40, 40:-40]
    crumbs = px.blur(((~hips) & (V > 112) & (V < 232) & (U < 131.5)).astype(np.float32), .7) * (U < 131.5)      # rivets and crumbs beside the inner seam: the trousers'
    m["trousers"], m["hips"] = np.clip(m["trousers"] + m["hips"] * crumbs, 0, 1), m["hips"] * (1 - crumbs)
    trim, none = m["jacket_trim"], np.zeros((N, N), np.float32)
    squares = m["check_dark"].reshape(256, 4, 256, 4).mean((1, 3)) > .42                   # brought back sharp
    squares = px.blur(np.kron(squares, np.ones((4, 4), np.float32)), .55)
    m["jacket"] = np.clip(np.clip(m["jacket"] + trim, 0, 1) + m["check_dark"], 0, 1)
    m["jacket_trim"], m["check_dark"] = none, none
    return hips, squares, trim


def draw(c):
    on = c.on
    hips, squares, trim = _whole_pieces(c)
    color, glow = c.plain(SUIT, {"jacket": .8, "jacket_hem": .6, "shoe_side": .75, "shoe_top": .85})
    # under the squares the jacket is black, also where his own were darker or lighter
    color = mix(color, (24, 24, 27), np.clip(px.blur((squares > .3).astype(np.float32), 5) * 3, 0, 1) * on("jacket"))
    color = mix(color, np.array((204, 204, 204), np.float32) * np.clip(px.blur(c.light, 9) / 130, .8, 1.04)[..., None], squares)
    # the jacket's lines: the old ones off, then clean strokes
    side, cloth = np.interp(V, [150, 168, 213, 230], [188, 183, 202, 202]), on("jacket") * (V > 155.4) * (V < 232)
    area = cloth * (((U > 138) & (U < side - 1)) | (U > 204.5))
    old = np.clip(grow(trim, 4), 0, 1) * area
    color = mix(color, fill(color, cloth * (1 - np.clip(grow(trim, 6), 0, 1)), 9), px.blur(old, 1) * (old > 0))
    for q, w in ((K.CHEST, 1.8), ([(139, 169.8), (148, 169.8), (157.2, 169.8)], 2.2), (K.POCKET, 2.2), (K.HEM, 2.), ([(203, 157.6), (256, 157.6)], 1.8), ([(203, 212.7), (256, 212.7)], 2.)):
        color = mix(color, SILVER, stroke(q, w) * area)
    # piping: the leg's top hem, side seam, cuff, sleeve
    leg, hip = on("trousers"), px.blur(px.edt(~hips), 3) / 4
    color, glow = paint(color, glow, _soft(.55 - abs(hip - 1.6)) * (V < 150), SILVER, within=leg)
    seam = np.clip((.34 - abs(c.z + 4.1)) / .12 + .5, 0, 1) * (U > 44) * (U < 72) * (hip > 1.6)
    color, glow = paint_edged(color, glow, seam, SILVER, (40, 0, 4), 2, within=leg)
    color, glow = paint_edged(color, glow, _soft(.65 - abs(V - 250.5)), SILVER, (30, 0, 3), 2, within=on("cuffs"))
    color, glow = paint(color, glow, _soft(.6 - abs(V - 56.2)), SILVER, within=on("jacket", "jacket_hem") * (U > 152) * (U < 226) * (V > 40) * (V < 64))
    # the crowns: folds go on through them
    fold = (np.clip(px.blur(c.light, 1.5) / np.maximum(px.blur(c.light, 26), 8), .7, 1.35) ** 1.5)[..., None]
    rim = SILVER * np.clip(fold, .8, 1.08)
    flat, knee, w = _knee(c), [_put(CROWN, (0, 0), .405, .5), _put(_put(BAND, (0, 3.6)), (0, 0), .405, .5)], leg * (U > 70) * (U < 124)
    color, glow = paint(color, glow, np.clip(.5 - flat([q for o in knee for q in _edged(o, 4 / 8.6)]), 0, 1), rim, within=w)
    color, glow = paint(color, glow, np.clip(.5 - flat(knee), 0, 1), ramp_v([(58, TOP), (46, MIDDLE), (37, FOOT)], c.y) * fold, SHINE, w)
    small = [_put(CROWN, (195, 46), .54), _put(BAND, (195, 49.1), .54)]
    color, glow = paint(color, glow, shapes([q for o in small for q in _edged(o, 3 / 4)]), rim, within=on("jacket"))
    color, glow = paint(color, glow, np.maximum(*[shape(o) for o in small]), ramp_v([(35, TOP), (45, MIDDLE), (51, FOOT)]) * fold, SHINE, on("jacket"))
    m = np.maximum(shape(_put(CROWN, (256, 193), 1.75, 1.3)), shape(_put(BAND, (256, 196.4), 1.75, 1.3)))
    d, back = px.blur(px.edt(m < .5) - px.edt(m >= .5), 1.7), on("jacket") * (U > 205)      # smoothed, so that the edge has no steps
    color, glow = paint(color, glow, np.clip(5.5 - d, 0, 1), rim, within=back)
    return paint(color, glow, np.clip(.5 - d, 0, 1), ramp_v([(166, TOP), (190, MIDDLE), (203, FOOT)]) * fold, SHINE, back)
