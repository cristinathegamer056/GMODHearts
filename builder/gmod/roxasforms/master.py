"""Master Form: a shooting star. A long four-pointed star stands on each knee where yellow ends over black, a light grey cut-metal star in its heart; behind it a
comet's tail sweeps round the outer side of the leg. A small sister on each black sleeve, the star alone on the back. Silver piping on every seam and hem."""
import numpy as np

from . import common as K
from . import px
from .cloth import U, V, aa, curve, mix, paint, ramp_v, shape, stroke

SHINE, INK = .7, np.array((20, 11, 4), np.float32)
YELLOW, ORANGE = [[134, 64, 0], [220, 150, 3], [255, 218, 22]], [[122, 44, 0], [214, 86, 2], [246, 132, 22]]
FIRE = (206, 34, 0), (246, 84, 4), (255, 150, 14), (255, 226, 84)
TAIL = [(95, 166, 2.5), (87, 172, 5.6), (77, 174.6, 8), (66, 172.4, 8.4), (56, 165, 6.6), (49, 154, 4), (45.5, 142, 1.8), (45, 131, .1)]
SPARK = [(88, 157, 1.5), (79, 160.2, 3), (70, 159.4, 3.2), (62, 153.5, 2.2), (57.5, 145, .1)]       # a thin one flies along above it
SLEEVE_TAIL = [(203, 42.5, 1.5), (197.5, 45.8, 3.2), (190, 47, 4.1), (182, 45.4, 3.5), (175.5, 41, 2.2), (171.5, 34.5, .8), (170.5, 30, .1)]


def _star(cx, cy, up, down, a, b, w, h, e=0, n=40):
    """four long points with hollow sides; e = edge: the sides move out by e and the points run out sharp"""
    p = [(0, -up), (b, 0), (0, down), (-a, 0)]
    if e:
        p = [(0, -up - e * 3.2), (b + e * 2.4, 0), (0, down + e * 3.6), (-a - e * 2.4, 0)]
    o = []
    for (x0, y0), (x1, y1) in zip(p, p[1:] + p[:1]):
        qx, qy = np.sign(x0 + x1) * (w + e * .95), np.sign(y0 + y1) * (h + e * .95)
        for t in np.linspace(0, 1, n, endpoint=False):
            o.append((cx + (1 - t) ** 2 * x0 + 2 * t * (1 - t) * qx + t * t * x1, cy + (1 - t) ** 2 * y0 + 2 * t * (1 - t) * qy + t * t * y1))
    return shape(o)


def _tail(p, e=0):
    return stroke([(a, b, w + 2 * e * min(1, w / 2.2)) for a, b, w in curve(p)], smooth=False)


def _fire(*v):
    return ramp_v(list(zip(v, FIRE)))


def _along(a, b):
    """the tail: orange at the star, red at its tip"""
    return np.stack([np.interp(U, [a, (a + b) / 2, b], c) for c in ((206, 242, 255), (34, 82, 140), (0, 4, 14))], -1).astype(np.float32)


def _facets(cx, cy, steep, v):
    """light grey as cut metal: eight facets, light and dark in turn"""
    x, y = U - cx, v - cy
    f, g, h = np.clip(x * 2 + .5, 0, 1), np.clip(y * 2 + .5, 0, 1), np.clip((abs(x) * steep - abs(y)) * 2 + .5, 0, 1)
    a = f * (1 - g) + g * (1 - f)
    return mix(np.array((132, 134, 140), np.float32), (204, 205, 209), a * (1 - h) + h * (1 - a))


def draw(c):
    on, pipe = c.on, K.piper(c, K.SILVER, INK)
    color, glow = c.plain(K.suit(YELLOW, K.BLACK, shoe_laces=ORANGE, collar=ORANGE, hips=K.JET, shirt=K.JET, cuffs=K.JET, wrist_light=K.STEEL),
                          {"trousers": 1.05, "jacket": 1.05, "shoe_side": .75, "cuffs": 1.1})
    # the shirt's collar: quiet dark grey, so that the necklace stays the brightest thing at his neck
    quiet = c.recolour(c.base, "shirt_trim", [[24, 24, 26], [62, 62, 66], [128, 128, 134]])
    color = mix(color, quiet, c.mask["shirt_trim"] * (V > 60) * (V < 100) * (U > 160) * (U < 220))
    color = mix(color, np.array([222, 223, 226], np.float32) * np.clip((c.base[..., 1:2] - 20) / 200, .6, 1), K.checkers(c) * (1 - c.mask["check_dark"]))
    color, area = K.no_front_lines(c, color)
    color = K.front_lines(color, pipe, on("jacket", "jacket_trim") * area, (1.9, 3., 3., 2.2))
    tall = 140 + (60.43 - c.y) * 2.143                      # real height, in about the units of v: lines stay straight where knee and folds bend the picture

    def turn(m):
        return px.look(m, np.clip(tall, 0, 255) * 4 - .5, U * 4 - .5) * (V > 112) * (V < 232)

    def lay(color, glow, m, edge, core, part, within, shine=SHINE, rim=K.SILVER):
        """one layer of a mark: a soft dark breath on the cloth, light edge, core; folds go through all of it"""
        k, s = c.fold(part)[..., None], np.clip(px.blur(edge, 2.5) * 1.5, 0, 1) * within
        color, glow = paint(mix(color, INK, s * .75), glow * (1 - s[..., None]), edge, rim * np.clip(k, .82, 1.06), within=within)
        return paint(color, glow, m, core * k, shine, within)
    # legs: yellow over black, the border low at the front and higher at the outer back
    leg = on("trousers")
    color = K.no_rivets(c, color)
    border = 184 + 7 * np.cos(2 * np.pi * (U - 100) / 131)
    color = pipe(mix(color, c.recolour(c.base, "trousers", K.JET, 1.2), leg * aa(border - tall)), aa(abs(tall - border) - .75), leg, "trousers")
    color = K.cuff_line(c, K.leg_top(c, color, pipe, 1.7), pipe, .6)
    m, e = (np.maximum(turn(_tail(TAIL, e)), turn(_tail(SPARK, e))) for e in (0, 1.2))
    color, glow = lay(color, glow, m, e, _along(46, 86), "trousers", leg)
    big = dict(cx=95.5, cy=161, up=31, down=46, a=14.5, b=14.5, w=3.4, h=4.2)
    color, glow = lay(color, glow, turn(_star(**big)), turn(_star(e=1.25, **big)), _fire(134, 158, 180, 204), "trousers", leg)
    heart = dict(cx=95.5, cy=161, up=17, down=27, a=8, b=8, w=1.2, h=1.6)
    color, glow = lay(color, glow, turn(_star(**heart)), turn(_star(e=.45, **heart)), _facets(95.5, 161, 1.4, tall), "trousers", leg, .25, INK * 1.5)
    # sleeve
    sleeve = on("jacket") * (U > 150) * (V > 24) * (V < 64)
    color = K.sleeve_line(mix(color, c.recolour(c.base, "jacket", K.JET, 1.1), sleeve), pipe)
    color, glow = lay(color, glow, _tail(SLEEVE_TAIL), _tail(SLEEVE_TAIL, .85), _along(170, 196), "jacket", sleeve)
    small = dict(cx=204, cy=41, up=10, down=12, a=7, b=7, w=1.3, h=1.3)
    color, glow = lay(color, glow, _star(**small), _star(e=.8, **small), _fire(32, 40, 45, 52), "jacket", sleeve)
    # back: half a star against the middle, he is mirrored there: upright points light, side points dark
    back = on("jacket") * (U > 205) * (V > 158.6) * (V < 211)
    half = dict(cx=256, cy=179, up=17, down=27, a=23, b=23, w=2.4, h=2.4)
    color, glow = lay(color, glow, _star(**half), _star(e=1.2, **half), _fire(164, 180, 194, 206), "jacket", back)
    half = dict(cx=256, cy=179, up=11, down=18.5, a=12, b=12, w=1.1, h=1.3)
    metal = mix(np.array((206, 207, 211), np.float32), (128, 130, 137), np.clip((abs(U - 256) * 1.05 - abs(V - 179)) * 2 + .5, 0, 1))
    return lay(color, glow, _star(**half), _star(e=.45, **half), metal, "jacket", back, .35, INK * 1.5)
