"""What several of Roxas's outfits share: his own small lines and rivets come off, the piping goes on again, the checkerboard gets its light squares."""
import numpy as np

from . import px
from .cloth import U, V, aa, curve, fill, grow, mix, shape, stroke

SILVER = np.array((214, 215, 220), np.float32)
# plain cloths: [dark, mid, light]
STEEL, BLACK, JET = [[70, 72, 76], [150, 152, 156], [226, 228, 230]], [[9, 9, 9], [24, 24, 24], [58, 58, 59]], [[7, 7, 8], [25, 25, 27], [72, 71, 75]]
SOLE, SQUARES = [[40, 40, 42], [92, 93, 96], [170, 171, 174]], [[8, 8, 8], [14, 14, 14], [30, 30, 30]]
# lines on the jacket's front: over the chest seam and round the corner; the pocket; across to it; the bottom hem
CHEST = [(140, 168.5), (140.6, 162), (144.5, 158.3), (151, 157.6), (165, 157.6), (188, 157.6)]
POCKET = [(157.2, 170), (158, 178), (162.5, 187.5), (170, 195.5), (179, 200.6), (188, 202.6), (197, 203)]
ACROSS = [(139, 169.8), (148, 169.8), (157.5, 169.8)]
HEM = [(137, 227), (160, 221.6), (180, 217), (203, 212.6)]
# the top of the trouser legs with its round cut-outs
LEG_TOP = ([(-3, 140.3), (0, 140), (7, 138.2), (13, 134.5), (18, 129), (21.3, 122), (22.3, 114.6)],
           [(134, 140.3), (131, 140), (124, 138.2), (118, 134.5), (112.5, 129), (107, 122), (105, 114.6)], [(22.3, 114.6), (60, 114.6), (105, 114.6)])


def suit(main, second, **kw):
    """an outfit's cloths from two colours, kw = the pieces that have others"""
    r = dict(jacket=main, trousers=main, cuffs=second, hips=BLACK, shirt=BLACK, jacket_hem=second, shirt_trim=STEEL, jacket_trim=STEEL, zip=STEEL, collar=second,
             shoe_top=second, shoe_side=main, shoe_laces=main, shoe_lines=STEEL, shoe_sole=SOLE, check_dark=SQUARES, wrist_dark=BLACK, wrist_light=main)
    r.update(kw)
    return r


def piper(c, silver, ink, folds=(.6, .78, 1.05), shadow=.75):
    """-> pipe(img, m, w, part): piping with a soft dark line under it, so that it lies ON the cloth; part = whose folds go through it"""
    def pipe(img, m, w=1., part=None, line=silver):
        line = line if part is None else line * c.fold(part, *folds)[..., None]
        return mix(mix(img, ink, px.blur(m, 3) * shadow * w), line, m * w)
    return pipe


def checkers(c):
    """0 .. 1: where the checkerboard's rows are, light and dark squares"""
    band = px.close_grey(c.mask["check_dark"], 23) * np.clip(c.mask["jacket"] + c.mask["check_dark"], 0, 1)
    return np.where((V > 140) & (V < 160), ((V >= 148.4) & (V < 155.2)) * c.on("jacket", "check_dark"), band)


def no_rivets(c, color):
    """the two at the inner seam of the leg become cloth"""
    leg = c.on("trousers")
    spot = ((V > 139) & (V < 147) & ((U < 10) | ((U > 121) & (U < 132.5)))).astype(np.float32)
    src = leg * (1 - spot) * (V > 141) * (V < 154)
    return mix(color, fill(color, src, 10), px.blur(spot, 2) * np.maximum(leg, V > 141))


def no_front_lines(c, color):
    """his small picture has stair-stepped silver lines on the jacket's front: off -> (color, the area they were in)"""
    side = np.interp(V, [150, 168, 213, 230], [188, 183, 202, 202])
    area = ((V > 155.4) & (V < 232) & (U > 138) & (U < side - 1)).astype(np.float32)
    old = np.clip(grow(c.mask["jacket_trim"], 3), 0, 1) * area
    clean = c.mask["jacket"] * (1 - np.clip(grow(c.mask["jacket_trim"], 5), 0, 1)) * (V > 155)
    return mix(color, fill(color, clean, 9), px.blur(old, 1) * (old > 0)), area


def side_panel():
    """the piece of the jacket's front between chest seam, pocket and side"""
    return shape([tuple(p) for p in curve(CHEST)] + [(206, 157.6), (206, 203)] + [tuple(p) for p in curve(POCKET)[::-1]] + [(157.2, 169.8), (139.5, 169.8)])


def front_lines(color, pipe, front, widths):
    for q, w in zip((CHEST, ACROSS, POCKET, HEM), widths):
        color = pipe(color, stroke(q, w), front)
    return color


def leg_top(c, color, pipe, w):
    for q in LEG_TOP:
        color = pipe(color, stroke(q, w), c.on("trousers", "hips"))
    return color


def cuff_line(c, color, pipe, half, **kw):
    return pipe(color, aa(abs(V - 252.2) - half) * (U < 141.5), c.on("cuffs"), **kw)


def sleeve_line(color, pipe):
    return pipe(color, aa(abs(V - 55.6) - .6) * (U > 154) * (U < 225))

