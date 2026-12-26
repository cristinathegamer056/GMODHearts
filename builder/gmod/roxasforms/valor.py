"""Valor Form: his two Keyblades as two hooked blades woven into one flame at each knee, set where the red cloth ends over black; the border licks up as a black
flame at the outer back of the leg. A sister flame on each sleeve and on the back; black side panels in the jacket; a black and white checkerboard."""
import numpy as np

from . import common as K
from . import px
from .cloth import N, U, V, aa, curve, mix, paint, ramp_v, stroke

SHINE, INK, WHITE = .75, np.array((20, 2, 5), np.float32), np.array([222, 223, 226], np.float32)
RED = [[54, 0, 5], [142, 3, 10], [220, 17, 25]]


def _line(pts, u=0, v=0, s=1, across=1., flip=1, edge=0):
    """distance in units to a tapered line (minus = inside), true on the body: across = how many u make one v. edge = extra width that runs out in the points"""
    p = curve(pts, 30)
    o, k, q = np.full((N, N), 99., np.float32), s * 4, [p[0]]
    for a, b in zip(p, p[1:]):
        n = max(1, int(np.hypot(*(b - a)[:2]) * k / 1.5))
        q += [a + (b - a) * t for t in np.linspace(0, 1, n + 1)[1:]]
    for x, y, w in q:
        w = w * s / 2
        w += edge * min(1, w / 1.1)
        cu, cv, r = u + x * s * across * flip, v + y * s, w + 4
        y0, y1, x0, x1 = [int(np.clip(i * 4, 0, N)) for i in (cv - r, cv + r + 1, cu - r * across, cu + r * across + 1)]
        if y0 < y1 and x0 < x1:
            o[y0:y1, x0:x1] = np.minimum(o[y0:y1, x0:x1], np.hypot((U[y0:y1, x0:x1] - cu) / across, V[y0:y1, x0:x1] - cv) - w)
    return o


def _hot(a, b):
    return ramp_v([(a, (255, 160, 26)), (a + (b - a) * .36, (255, 92, 12)), (a + (b - a) * .64, (216, 12, 34)), (b, (112, 0, 64))])


# the blades: (across, down, width). Leg: the back one and its barb, the front one and its barb
LEG_BACK = [(-15, -31, .2), (-15.5, -19, 4), (-10, -8, 7), (-1, 3, 7.8), (6, 14, 6.4), (5.5, 27, 4.2), (1, 42, .2)], [(3, 8, 5), (11, 7, 4.6), (16, -1, 3), (16.5, -11, .2)]
LEG_FRONT = ([(-1, -48, .2), (8.5, -36, 5), (11.5, -21, 8.2), (6, -6, 9.2), (-2.5, 6, 8), (-5.5, 17, 5.8), (-3.5, 29, 3.8), (1, 42, .2)],
             [(-5, 12, 5), (-13, 10, 4.6), (-17.5, 3, 3), (-18, -7, .2)])
SLEEVE_BACK = [(-21, -26, .2), (-19, -14, 6.5), (-11, -3, 10), (0, 8, 11.5), (3, 22, 8.5), (1, 42, .2)], [(0, 16, 8), (12, 12, 7.5), (20, 3, 5), (21, -10, .2)]
SLEEVE_FRONT = ([(-2, -46, .2), (9, -34, 8), (12, -19, 12.5), (6, -4, 13.5), (-1, 10, 12), (-1, 25, 7.5), (1, 42, .2)],
                [(-1, 17, 8), (-13, 14, 7.5), (-22, 5, 5), (-23, -7, .2)])
# back: both alike, his back is mirrored at u 256; the flame between them is one half
BACK_BLADE = [(0, 31, .2), (3.6, 21, 5), (10, 11.5, 8.4), (17, 2, 8.2), (18, -8, 5.4), (23.5, -20, .2)]
BACK_FLAME = [(0, 13, .2), (5, 5, 5), (7.6, -4, 7), (5.4, -14, 6), (2, -22, 4.6), (0, -32, .2)]


def draw(c):
    on, pipe = c.on, K.piper(c, K.SILVER, INK)
    color, glow = c.plain(K.suit(RED, K.BLACK, jacket=[[60, 0, 6], [146, 4, 11], [218, 17, 25]], cuffs=K.JET, hips=K.JET, shirt=K.JET, wrist_light=K.STEEL,
                                 shoe_side=[[56, 0, 5], [140, 3, 10], [214, 20, 27]], shoe_laces=[[80, 0, 4], [150, 4, 8], [228, 16, 26]]),
                          {"trousers": 1.2, "jacket": 1.2, "cuffs": 1.1})
    color = mix(color, WHITE * np.clip((color[..., 0:1] - 60) / 150, .55, 1), K.checkers(c) * (1 - c.mask["check_dark"]))
    # legs: red over black; the border rises toward the front and licks up once at the outer back
    leg = on("trousers")
    black = c.recolour(c.base, "trousers", K.JET, 1.25)
    b = curve([(-12, 180), (0, 178), (18, 178), (38, 177), (56, 178), (76, 174), (95, 167), (113, 171), (131, 178), (143, 181)], 40)
    border = (np.interp(U, b[:, 0], b[:, 1]) - V) * .95
    lick = np.minimum(_line([(66, 192, 17), (61, 178, 12), (52, 165, 7), (46, 153, 3.4), (47, 141, .2)]), _line([(46, 194, 16), (40, 180, 10), (31, 170, 5), (27, 159, .2)]))
    h = np.clip(.5 + .5 * (lick - border) / 3, 0, 1)
    border = lick * (1 - h) + border * h - 3 * h * (1 - h)          # joined with round corners
    color = pipe(mix(color, black, leg * aa(border)), aa(abs(border) - .72), leg, "trousers")
    color = K.leg_top(c, K.no_rivets(c, color), pipe, 1.7)
    color = K.sleeve_line(K.cuff_line(c, color, pipe, .6), pipe)
    # the jacket's front
    color, area = K.no_front_lines(c, color)
    color = mix(color, np.minimum(color, np.array([216, 24, 30], np.float32)), area * px.blur(c.mask["jacket"], 2))
    front = on("jacket", "jacket_trim") * area
    lum = np.clip((c.light - 60) / 170, 0, 1)[..., None]
    color = mix(color, np.array([14, 14, 15], np.float32) + lum ** 1.4 * np.array([50, 49, 52], np.float32), K.side_panel() * front)
    color = K.front_lines(color, pipe, front, (1.9, 3.2, 3.2, 2.2))

    def mark(color, glow, blades, core, part, within, edge, **at):
        """blades from back to front, each with its own silver edge, so that they lie over each other"""
        k = c.fold(part)[..., None]
        ds = [[np.minimum.reduce([_line(q, edge=e, **at) for q in b]) for e in (0, edge)] for b in blades]
        color = mix(color, INK, np.clip(1 - (np.minimum.reduce([d[1] for d in ds]) + .2) / 1.6, 0, 1) * .7 * within)
        for d, e in ds:
            color, glow = paint(color, glow, aa(e), K.SILVER * np.clip(k, .82, 1.06), within=within)
            lit = mix(core, core * .6 + np.array([255, 206, 90], np.float32) * .4, np.clip((-d - .7) / 2.4, 0, 1) * np.clip((core[..., 1] - 30) / 90, 0, 1))
            color, glow = paint(color, glow, aa(d), lit * k, SHINE, within)
        return color, glow
    color, glow = mark(color, glow, (LEG_BACK, LEG_FRONT), _hot(124, 193), "trousers", leg, 1.25, u=98, v=160.5, s=.8)
    sleeve = on("jacket") * (V < 54.8) * (U > 150)
    color, glow = mark(color, glow, (SLEEVE_BACK, SLEEVE_FRONT), _hot(29.5, 54.5), "jacket", sleeve, .85, u=198.5, v=42.8, s=.28, across=1.4)
    back = on("jacket") * (U > 206) * (V > 158.6)
    return mark(color, glow, ((BACK_BLADE,), (BACK_FLAME,)), _hot(160, 209), "jacket", back, 1.3, u=256, v=186, s=.8, flip=-1)
