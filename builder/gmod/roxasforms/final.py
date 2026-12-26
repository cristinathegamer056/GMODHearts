"""Final Form: the swan's neck. One long teal-black sweep comes round from behind each shin, rises over the knee and bows into a hook, a line of light runs inside it; a
counter-sweep answers below, a small sister on each sleeve. On the back two of these necks lean together into an open heart round the star of his necklace."""
import numpy as np

from . import common as K
from . import px
from .cloth import LUM, U, V, curve, fill, grow, mix, paint, ramp_v, shape, stroke

SHINE = .62
SILVER, WHITE, INK, AURA, ICE = (np.array(c, np.float32) for c in ((204, 216, 220), (250, 253, 253), (13, 25, 28), (150, 224, 226), (200, 244, 243)))
JACKET, TEAL, STEEL = [[90, 102, 111], [180, 190, 198], [230, 236, 239]], [[8, 15, 17], [21, 38, 42], [62, 98, 104]], [[52, 70, 76], [128, 146, 152], [222, 232, 235]]
SUIT = K.suit(JACKET, TEAL, trousers=[[84, 95, 104], [176, 185, 193], [234, 239, 242]], shoe_side=[[78, 90, 98], [172, 182, 189], [228, 234, 237]],
              hips=[[6, 10, 12], [16, 28, 31], [50, 76, 82]], shirt=[[6, 10, 12], [15, 26, 29], [46, 70, 76]], shirt_trim=STEEL, zip=STEEL, jacket_trim=JACKET, shoe_lines=STEEL,
              shoe_laces=[[92, 112, 118], [182, 200, 205], [240, 247, 248]], shoe_sole=[[24, 34, 37], [66, 80, 84], [134, 148, 152]],
              wrist_light=[[150, 165, 170], [214, 224, 227], [248, 251, 251]], wrist_dark=TEAL)
NECK = [(19, 217, .1), (31, 215.8, 3), (48, 211.5, 5.6), (68, 202.5, 8.8), (86, 188, 11.6), (98.5, 170, 12.5), (102.5, 152, 10.5), (98.5, 138.5, 7.8), (90, 134.5, 5.2),
        (83.5, 140, 2.8), (84.5, 150, .1)]
ANSWER = [(111, 168, .1), (112.6, 183, 4.2), (107.5, 198.5, 7), (97, 208.6, 5.6), (86, 212, .1)]
SLEEVE = [(178.5, 52.2, .1), (187, 50.6, 2.6), (196, 46.2, 4.6), (203.5, 39.8, 5.2), (202.5, 34.2, 3.8), (197, 32.6, 2.3), (193.3, 36.8, .1)]
HEART = [(255.6, 146, .1), (248.5, 140.5, 3.6), (238.5, 132.5, 6.6), (230.5, 123, 7.8), (229.5, 113.6, 6.4), (236, 107.8, 4.6), (243, 110.6, 2.8), (243.4, 117.5, .1)]
STAR_V = 124.5         # above the checkerboard: at the waist his model is pinched on one side and bends every line
SEAMS = [[(138, 176), (139.6, 166), (141.2, 161.6), (145, 158.9), (151, 157.8), (168, 157.8), (196, 157.8)], [(200, 157.8), (215, 157.8), (240, 157.8), (258, 157.8)],
         [(136, 169.6), (146, 169.6), (156, 169.6)], [(156, 169.6), (157, 176.4), (161, 184.5), (168, 192.6), (177, 198.6), (187, 201.8), (200, 203.2), (212, 204)]]


def _soft(d, s=4):
    return np.clip(d * s + .5, 0, 1)


def _fat(line, more):
    """the same tapered line, wider by `more` on each side, still running out in a point"""
    return stroke([(a, b, w + 2 * more * min(1, w / 2.6)) for a, b, w in curve(line)], smooth=False)


def _star(r, up, down, k):
    """a slender one with hollow sides"""
    e, o = [(256, STAR_V - up), (256 - r, STAR_V), (256, STAR_V + down), (256 + r, STAR_V)], []
    for a, b in zip(e, e[1:] + e[:1]):
        m = np.array((256 + np.sign(a[0] + b[0] - 512) * k, STAR_V + np.sign(a[1] + b[1] - 2 * STAR_V) * k))
        o += [tuple((1 - x) ** 2 * np.array(a) + 2 * x * (1 - x) * m + x * x * np.array(b)) for x in np.linspace(0, 1, 24)]
    return shape(o)


def _pipe_leg(c, leg):
    """his leg has coarse knees, a line drawn straight on the picture gets corners there. So lines are drawn on a smooth sheet (places round the leg, height) and carried
    over by where each point really lies on the body -> warp(mask)"""
    ok = (c.mask["trousers"] > .6) & c.leg
    if not ok.any():
        return lambda m: m
    y = c.y[ok]
    knots = np.linspace(y.min(), y.max(), 7)
    middle = [np.polyfit(knots, [np.mean([a[ok][abs(y - k) < 4].min(), a[ok][abs(y - k) < 4].max()]) for k in knots], 2) for a in (c.x, c.z)]
    a = np.arctan2(c.z - np.polyval(middle[1], c.y), c.x - np.polyval(middle[0], c.y))          # 0 = outside, + = front
    a = a if np.median(a[ok & (abs(U - 95) < 6)]) > 0 else -a
    a = np.where((U < 30) & (a > 1.2), a - 2 * np.pi, np.where((U > 100) & (a < -1.2), a + 2 * np.pi, a))
    h = (c.y - y.mean()) / y.std()

    def terms(a, y):
        return np.stack([a ** 0, a, a * a, a ** 3, a ** 4, a ** 5, y, y * y, a * y, a * a * y, a * y * y, a ** 3 * y, np.cos(a), np.sin(2 * a), np.cos(2 * a), y * np.cos(a), y * np.sin(a)], -1)
    known, full = terms(a[ok], h[ok]), terms(a, h)

    def place(q):       # where a fold of the model stands out from the leg the places jump: softened, or the line gets a nick
        d = np.clip(full @ np.linalg.lstsq(known, q[ok], rcond=None)[0] - q, -2.6, 2.6) * leg
        return q + px.blur(d, 5) / (px.blur(leg, 5) + 1e-4)
    u, v = place(U), place(V)
    return lambda m: px.look(m, v * 4 - .5, u * 4 - .5)


def _trousers_light(c, color):
    """the big soft light on the thigh is taken back, the folds themselves are made stronger, so that no place is washed out"""
    lum, m = color @ LUM, c.mask["trousers"]
    if not (m > .6).any():
        return color

    def cloth(s):
        return px.blur(lum * m, s) / (px.blur(m, s) + 1e-5)
    wide = np.maximum(cloth(34), 1)
    usual = np.median(wide[m > .6])
    want = usual * (wide / usual) ** .6 * np.clip(cloth(2) / wide, .5, 1.5) ** 1.35 * 1.04
    want = np.where(want > 205, 205 + (want - 205) * .62, want)
    return mix(color, np.clip(color * (want / np.maximum(lum, 1))[..., None], 0, 247), m)


def _jacket_seams(c, color):
    """the piping drawn anew with clean edges: silver on a teal-black shadow line"""
    cloth, trim = c.mask["jacket"], c.mask["jacket_trim"]
    zone = ((U > 140.6) & (V > 155.5) & (V < 229) & (cloth + trim > .4)).astype(np.float32)
    hem = np.interp(U, [139, 200.5, 204, 256], [225.6, 213.2, 212.6, 212.6])                    # one straight line round him
    old = grow((trim > .3).astype(np.float32), 3) * zone
    away = ((cloth > .95) & (old < .1)).astype(np.float32)
    color = mix(color, fill(color, away, 7, 1e-5), np.clip(px.blur(old, 1.2) * 1.3, 0, 1) * zone)

    def seams(w):
        return np.maximum.reduce([stroke(s, w) * (1 if i < 3 else U < 204) for i, s in enumerate(SEAMS)])
    color = mix(color, (20, 40, 45), np.maximum(seams(4.1), _soft(V - hem + 3.1)) * zone)
    silver = np.array((228, 237, 240), np.float32) * np.clip(1 - np.clip(V - hem - 1, 0, 2) * .12 * (U > 139), .7, 1)[..., None]
    return mix(color, silver, np.maximum(seams(2.1), _soft(V - hem + 2.)) * zone)


def _leg_top(c, color):
    """the piping round the trousers' top and its round cut-outs -> (color, the leg with its rivets)"""
    m = c.mask
    hips = px.largest(m["hips"] > .5)
    d = px.blur((px.edt(~hips) - px.edt(hips)) / 4, 2.2)                                         # minus = inside the dark cut-out
    d[:, 500:] = d[:, 499:500]                                                                  # straight on to the inner seam
    same = np.where(U > 66, (60.3 - c.y) / .525, (60.3 - c.y) / .585) + .3                      # there: the same height of the body on both sides
    w = np.clip((9 - np.minimum(U, np.abs(131.5 - U))) / 6, 0, 1) * (V > 134) * (V < 150) * ((U < 12) | (U > 119)) * (m["trousers"] + m["hips"] > .3)
    w = px.blur(w, 1.5)
    d = d * (1 - w) + np.where(w > 0, same, 0) * w
    low = c.on("trousers", "hips") * (U < 132) * (V > 112)
    rivets = ((m["trousers"] < .95) & ~hips & (V > 139) & (V < 150) & ((U < 9) | ((U > 119) & (U < 131.8)))).astype(np.float32)
    color = mix(color, fill(color, m["trousers"], 7, 1e-5), np.clip(px.blur(grow(rivets, 3), 1.2) * 1.3, 0, 1))
    leg = np.maximum(m["trousers"], rivets)
    color = mix(color, (13, 23, 26), np.clip(.5 - d * 4, 0, 1) * np.clip(w * 2, 0, 1) * low)
    color = mix(color, INK, _soft(.45 - abs(d - 2.5)) * (V < 147) * leg)
    return mix(color, WHITE, _soft(.95 - abs(d - 1.05)) * (V < 147) * low), leg


def draw(c):
    on = c.on
    color, glow = c.plain(SUIT, {"jacket": 1.1, "trousers": 1.05})
    color = mix(color, fill(color, c.mask["shoe_side"], 3, 1e-5), c.mask["shoe_side"] * .8)      # his shoe leather is blotchy when it is white
    color = _trousers_light(c, color)
    warp = _pipe_leg(c, on("trousers"))

    def mark(color, glow, lines, core, part, within, edge=1.2, shift=.1, warp=lambda m: m, more=None):
        """light edge, teal-black body, a line of light inside (nearer the hollow side of the bow), a breath of light on the cloth. more = masks that belong to the three"""
        k, light = c.fold(part, 1, .7, 1.2)[..., None], []
        rim, body = (np.maximum.reduce([_fat(q, e) for q in lines]) for e in (edge, 0))
        for q in lines:
            p = curve(q)
            t = np.gradient(p[:, :2], axis=0)
            t /= np.hypot(*t.T)[:, None] + 1e-6
            p[:, :2] += np.c_[t[:, 1], -t[:, 0]] * (p[:, 2:] * shift)
            p[:, 2] *= .34
            light.append(stroke(p[8:-8], smooth=False))
        rim, body, light = [warp(m) for m in ([rim, body, np.maximum.reduce(light)] if more is None else map(np.maximum, (rim, body, np.maximum.reduce(light)), more))]
        h = np.clip(px.blur(rim, 13) * 1.5, 0, 1) * within * .4
        color, glow = mix(color, AURA * np.clip(k, .8, 1.08), h), glow + AURA * (h * .16)[..., None]
        color, glow = paint(color, glow, rim, WHITE * np.clip(k, .84, 1), within=within)
        color, glow = paint(color, glow, body, np.array((18, 36, 40), np.float32) * k ** 1.6, within=within)
        return paint(color, glow, light, core, SHINE, within)
    color, leg = _leg_top(c, _jacket_seams(c, color))
    color = mix(color, SILVER, _soft(.6 - abs(V - 56)) * (U > 150) * (U < 226) * on("jacket", "jacket_hem"))
    color = mix(color, SILVER, _soft(.7 - abs(V - 252)) * (U < 141.5) * c.mask["cuffs"])
    light = ramp_v([(136, (226, 250, 250)), (160, (196, 242, 242)), (182, (150, 224, 225)), (200, (104, 196, 200)), (214, (74, 164, 170))])
    color, glow = mark(color, glow, [ANSWER, NECK], light, "trousers", leg, warp=warp)
    light = ramp_v([(30, (226, 250, 250)), (38, (196, 242, 242)), (46, (140, 220, 222)), (53, (84, 172, 178))])
    color, glow = mark(color, glow, [SLEEVE], light, "jacket", on("jacket") * (U > 150) * (V < 56), edge=.7)
    light = ramp_v([(108, (226, 250, 250)), (118, (190, 240, 240)), (131, (132, 216, 218)), (145, (80, 172, 178))])
    color, glow = mark(color, glow, [HEART], light, "jacket", on("jacket") * (U > 205) * (V > 100) * (V < 147), edge=1.3, shift=-.1,
                       more=(_star(10.4, 15.4, 18, 2.9), _star(8.8, 13, 15.4, 2.1), _star(5.8, 9, 11, 1.2)))
    # checkerboard: the squares between the black ones take the light, quietly
    dark = c.mask["check_dark"] > .5
    row = px.close_box(np.pad(dark, 60, mode="symmetric"), 3, 37)[60:-60, 60:-60] & (V > 146) & (V < 157) & (U > 138)
    band = px.close_box(np.pad(dark, 60), 19, 19)[60:-60, 60:-60] & (V < 50)
    color, glow = paint(color, glow, px.blur(((row | band) & ~dark).astype(np.float32), .6) * (1 - c.mask["check_dark"]), ICE, .4, on("jacket"))
    return paint(color, glow, c.mask["wrist_light"], ICE * np.clip(c.fold("wrist_light", 1, .7, 1.2), .8, 1)[..., None], .4)
