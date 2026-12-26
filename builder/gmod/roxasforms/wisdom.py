"""Wisdom Form: a breaking wave. Blue cloth ends over black at the knee in one flowing silver border; on the front of each knee it rears up into a hooked crest, and
under it a long current runs round the outer side of the leg to the back. A small sister wave on each sleeve, the cross of his necklace between the shoulders."""
import numpy as np

from . import common as K
from . import px
from .cloth import N, U, V, curve, fill, mix, paint, paint_edged, ramp_v, shape, stroke

SHINE, CROSS_V = .6, 121.5
SILVER, PALE = np.array((212, 218, 228), np.float32), np.array((200, 222, 246), np.float32)
BLUE, BLACK, GOLD = [[8, 16, 62], [20, 42, 138], [56, 96, 212]], [[5, 5, 9], [17, 18, 24], [50, 54, 66]], [[150, 86, 4], [222, 156, 4], [245, 190, 40]]
BORDER = [(-9, 199), (0, 200.4), (16, 203.6), (33, 204.6), (50, 198.5), (64, 189.5), (76, 183.5), (87, 181.5), (97, 179), (105, 177), (111, 181), (117, 189.5),
          (123, 196.4), (131, 200.4), (140, 202.4)]
CREST = [(6.4, 69.6, .05), (1.4, 64.6, 1.6), (-1.8, 58, 3.2), (-1.9, 51, 4.3), (.8, 45.4, 4.2), (4.7, 43.3, 3), (7.7, 44.9, 1.6), (9.4, 48.4, .05)]   # cm: round the leg, height
FLOW = [(110, 200.4, .1), (104.5, 202.8, 1.7), (98, 204.5, 3.3), (90, 205, 4.5), (78, 203.5, 4.6), (63, 201.6, 3.6), (50, 205.5, 2.7), (38, 211, 1.6), (28, 214.8, .1)]
SLEEVE = ([(209, 37, .1), (207.5, 44.5, 1.8), (200, 50.4, 2.6), (190, 51.3, 2.4), (178, 50.6, 1.8), (164, 51.4, .1)],
          [(188, 29.5, .1), (196, 32.5, 1.8), (200.5, 37.5, 3.2), (199, 42.8, 3.8), (193.5, 44.8, 2.8), (189, 42, 1.6), (189.4, 37.4, .1)])


def _soft(d, s=4):
    return np.clip(d * s + .5, 0, 1)


def _sharp(*lines, edge=1.3, full=2.2):
    """(core, with its edge) of tapered lines whose edge runs out in a point too"""
    wide = [[(a, b, w + 2 * edge * min(1, w / full)) for a, b, w in curve(q)] for q in lines]
    return np.maximum.reduce([stroke(q) for q in lines]), np.maximum.reduce([stroke(q, smooth=False) for q in wide])


def _cross(u, v, up, side, down, w):
    """four barbed points"""
    o, k = [], w * .5
    for (dx, dy), far in zip(((0, -1), (1, 0), (0, 1), (-1, 0)), (up, side, down, side)):
        for f, t in ((k * 1.25, -k * 1.25), (w * .95, -k), (w * 1.35, -k * 1.15), (w * 1.6, -w), (far, 0), (w * 1.6, w), (w * 1.35, k * 1.15), (w * .95, k)):
            o.append((u + dx * f - dy * t, v + dy * f + dx * t))
    return shape(o)


def _silver_lines(c, color):
    """the jacket's silver piping drawn anew with clean edges (his small picture has stairs, and a pale blot beside the zip belongs to it)"""
    trim, cloth = c.mask["jacket_trim"], c.mask["jacket"]
    zone = ((U > 140.6) & (V > 155.5) & (V < 229) & (cloth + trim > .4)).astype(np.float32)
    blot = (U < 151) & (V > 173) & (V < 220.5)
    clean = np.clip((px.blur(np.where(blot, 0, trim), 2.6) - .42) * 5 + .5, 0, 1) * zone
    off = px.edt(trim * zone < .05)
    away = ((cloth > .95) & (off > 3)).astype(np.float32)
    color = mix(color, fill(color, away, 7, 1e-5), np.clip(px.blur((off < 5).astype(np.float32), 1.5), 0, 1) * zone)
    pipe = np.maximum.reduce([
        stroke([(140.4, 168.5), (140.9, 163.8), (143.2, 160), (147.5, 158.2), (152, 158)], 1.5), stroke([(152, 158), (190, 158)], 1.5, smooth=False),
        stroke([(138, 170.2), (157.2, 170.2)], 2.8, smooth=False),
        stroke([(157.2, 170.2), (158.9, 178.2), (163.2, 186.4), (170, 194.2), (178.7, 199.9), (187.5, 202.7), (199, 203.4)], 2.8),
        stroke([(138, 227.2), (203.5, 212.8)], 1.7, smooth=False), stroke([(187.6, 154), (183.6, 169.6), (202.5, 213)], 1.8, smooth=False)])
    return mix(color, SILVER * .94, np.maximum(clean * (U > 204), pipe * (U < 204) * np.clip(cloth + trim, 0, 1) * (U > 139)))


def draw(c):
    on = c.on
    color, glow = c.plain(K.suit(BLUE, BLACK, hips=BLACK, collar=[[92, 102, 126], [170, 182, 204], [226, 234, 246]], shoe_laces=GOLD, wrist_light=GOLD),
                          {"jacket": 1.2, "trousers": 1.25})
    color = _silver_lines(c, color)
    leg, black = on("trousers"), c.recolour(color, "trousers", BLACK, 1.15)
    # drawn by the body and not by the picture, so that lines stay smooth where the knee and the folds bend it
    tall = 140 + (60.43 - c.y) * 2.143                      # real height, in about the units of v
    low = (V > 112) * (V < 232)

    def bent(m, u, v):
        return px.look(m, v * 4 - .5, u * 4 - .5)

    def turn(m):
        return bent(m, U, np.clip(tall, 0, 255)) * low
    step = np.zeros((N, N))
    step[:, 1:] = np.sqrt(np.diff(c.x, axis=1) ** 2 + np.diff(c.z, axis=1) ** 2) * (leg[:, 1:] > .5)
    way = np.cumsum(step, axis=1)
    way = (way[:, 400:401] - way).astype(np.float32)        # cm round the leg on the cloth itself, from the front (u 100), + to the outer side

    def seen(m):
        return bent(m, (way + 14) * 6, (76 - c.y) * 6) * (U > 66) * (U < 122) * low

    def mark(color, glow, m, core, part, within):
        k = c.fold(part, .9, .72, 1.16)[..., None]
        color, glow = paint(color, glow, m[1], SILVER * k, within=within)
        return paint(color, glow, m[0], core * k, SHINE, within)
    # the border round the leg: one height at the inner seam, rising to the emblem
    b = curve(BORDER)
    color = mix(color, black, _soft(tall - np.interp(U, b[:, 0], b[:, 1])) * leg)
    color, glow = paint(color, glow, turn(stroke([(x, y, 1.7) for x, y in b], smooth=False)), SILVER, within=leg)
    # two rivets at the inner seam become cloth
    rivet = (np.hypot(U - 3.3, V - 142) < 2.2) | (np.hypot(U - 128, V - 142) < 2.2)
    rivet = np.clip(px.blur((px.edt(~rivet) < 4).astype(np.float32), 1), 0, 1)
    color = mix(color, fill(color, ((leg > .95) & (rivet < .02) & (V > 140.5)).astype(np.float32), 9, 1e-5), rivet)
    # piping: the trousers' top with its round cut-outs, sleeve, cuff
    d = px.blur(px.edt(~px.largest(c.mask["hips"] > .5)) / 4, 2.2)
    color, glow = paint(color, glow, _soft(.65 - abs(d - 1.3)) * np.clip((141.6 - V) * 3, 0, 1), SILVER, within=leg)
    color, glow = paint(color, glow, _soft(.6 - abs(V - 56)) * (U > 150) * (U < 226), SILVER, within=on("jacket", "jacket_hem"))
    color, glow = paint(color, glow, _soft(.6 - abs(V - 252.2)) * (U < 141.5), SILVER, within=on("cuffs"))
    # the wave
    sea = ramp_v([(126, (148, 198, 248)), (146, (120, 184, 246)), (166, (58, 128, 236)), (180, (34, 96, 220)), (190, (26, 98, 190)), (206, (22, 112, 138))], tall)
    color, glow = mark(color, glow, _sharp(FLOW), sea, "trousers", leg)
    crest = [((a + 14) * 6, (76 - y) * 6, w * 6) for a, y, w in CREST]
    color, glow = mark(color, glow, [seen(m) for m in _sharp(crest, edge=3.4, full=10)], sea, "trousers", leg)
    small = ramp_v([(30, (214, 236, 255)), (38, (130, 190, 248)), (45, (48, 108, 228)), (48, (30, 104, 196)), (52, (34, 146, 170))])
    color, glow = mark(color, glow, _sharp(*SLEEVE, edge=1), small, "jacket", on("jacket") * (U > 150) * (V < 56))
    # the cross, an orange spark in its middle
    back = on("jacket") * (U > 205)
    deep = ramp_v([(100, (206, 234, 255)), (118, (110, 178, 246)), (136, (44, 112, 230)), (148, (26, 104, 190))]) * c.fold("jacket", .9, .72, 1.16)[..., None]
    color, glow = paint_edged(color, glow, _cross(256, CROSS_V, 19.5, 20, 24, 7), deep, SILVER, 4, SHINE, back)
    color, glow = paint_edged(color, glow, shape([(256, CROSS_V - 3.4), (259, CROSS_V), (256, CROSS_V + 3.4), (253, CROSS_V)]), (240, 150, 16), SILVER, 3, SHINE, back)
    # checkerboard: light squares between the black ones; the row on the back anew (his own has a double-wide square in the middle)
    dark = c.mask["check_dark"] > .5
    light = px.blur((px.close_box(np.pad(dark, 30), 19, 19)[30:-30, 30:-30] & ~dark).astype(np.float32), .6) * c.mask["jacket"]
    color = mix(color, PALE * np.clip(.72 + .28 * c.light / 230, 0, 1)[..., None], light)
    black = (np.floor((V - 149) / 3) + np.floor((258 - U) / 4)) % 2 == 0
    row = np.where(black[..., None], np.array((9, 10, 14), np.float32), PALE * .9)
    row = np.stack([px.blur(row[..., i], .5) for i in range(3)], -1)
    return mix(color, row, _soft(V - 148.9) * _soft(155.1 - V) * (U > 206) * np.clip(c.mask["jacket"] + c.mask["check_dark"], 0, 1)), glow
