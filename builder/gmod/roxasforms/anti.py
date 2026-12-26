"""Anti Form: darkness climbs up his clothes. A ring of torn black smoke rises round each leg out of the black shins and becomes one hooked flame on the knee, open below;
the same smoke and flame climb out of the black sleeve hems, and on his back the smoke swallows the lower arm of his necklace's cross."""
import numpy as np
from PIL import Image

from . import common as K
from . import px
from .cloth import LUM, N, U, V, aa, curve, grow, inside, mix, paint, ramp_v, shape, stroke

SHINE = .2          # quiet: only the slate inside the marks lights a little by itself
NAVY, BLACK, STEEL = [[1, 2, 6], [7, 9, 24], [29, 35, 59]], [[0, 0, 2], [5, 6, 12], [26, 29, 43]], [[34, 40, 62], [92, 102, 132], [168, 177, 202]]
PIPING, EDGE, DARK, SMOKE = (np.array(c, np.float32) for c in ((120, 130, 158), (172, 182, 206), (0, 0, 4), (120, 130, 162)))
SUIT = K.suit(NAVY, BLACK, hips=BLACK, shirt=BLACK, collar=[[2, 2, 7], [14, 17, 34], [48, 56, 88]], shirt_trim=[[16, 19, 34], [52, 59, 84], [112, 121, 150]],
              jacket_trim=STEEL, zip=STEEL, shoe_laces=[[26, 31, 52], [74, 83, 114], [126, 136, 166]], shoe_lines=[[24, 29, 48], [70, 79, 108], [122, 132, 160]],
              shoe_sole=[[16, 19, 32], [43, 49, 72], [90, 98, 126]], check_dark=[[2, 2, 5], [5, 5, 10], [14, 15, 24]], wrist_dark=BLACK, wrist_light=STEEL,
              metal=[[22, 27, 44], [70, 79, 108], [150, 160, 188]])         # (necklace and zip pulls, bright silver in the approved clothes: dark with the rest of him)
# the flame: ragged licks that all flick the same way, curves between sharp points; below it has no end, it stands in the black
FLAME = [[(-6, -46), (4, -33), (7, -20), (4, -8), (5, -1)], [(5, -1), (11, -6), (13.5, -14), (11, -25)], [(11, -25), (19, -12), (19, 2), (16, 14), (15, 27), (21, 46)],
         [(21, 46), (0, 54), (-21, 46)], [(-21, 46), (-13, 38), (-10, 31), (-11, 25)], [(-11, 25), (-16, 23), (-20, 17), (-22, 8)],
         [(-22, 8), (-16, 12), (-11, 11), (-9.5, 7)], [(-9.5, 7), (-17, 2), (-22, -8), (-22, -22)], [(-22, -22), (-17, -12), (-11, -9), (-7.5, -13)],
         [(-7.5, -13), (-3, -22), (-2, -34), (-6, -46)]]
# smoke: (u of its foot, width, u and v of its tip); round the leg every shard leans the same way and the picture closes at u 0 = u 131
SHARDS = [(2, 17, -6, 170), (16, 17, 9, 154), (30, 15, 20, 172), (43, 19, 36, 148), (57, 16, 49, 167), (70, 20, 62, 144), (86, 20, 79, 171), (100, 20, 97, 184),
          (114, 17, 119, 160), (123, 14, 128, 175)]
SLEEVE = [(162.5, 7, 167.5, 46), (173.5, 6.4, 177.5, 50.6), (210.5, 6, 207.5, 51.6), (217.5, 7, 212.5, 46.6), (226.5, 6.2, 222.5, 50.4)]
BACK = [(213, 11.5, 207.2, 185.5), (224.5, 9, 219.5, 202.5), (235.5, 11.5, 228.5, 192.5), (247, 9.5, 240.5, 202)]


def _bow(a, b, c, d, n=30):
    t = np.linspace(0, 1, n)[:, None]
    a, b, c, d = (np.array(q, float) for q in (a, b, c, d))
    return (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d


def _cross(x, y, r, long):
    """the necklace's, its lower arm `long` times the others -> 0 < : inside"""
    best = .235 - np.hypot(x, y) / r
    for a, w in ((x, y), (-x, y), (-y, x), (y / long, x)):
        a = a / r
        h = np.interp(a, [0, .2, .3, .42, .52, .58, .64, .8, 1.], [.15, .115, .1, .135, .21, .265, .165, .075, 0])
        best = np.maximum(best, np.where((a > 0) & (a < 1), h - abs(w) / r, -9))
    return best


def draw(c):
    on, pipe = c.on, K.piper(c, PIPING, DARK, shadow=.8)
    color, glow = c.plain(SUIT, {"trousers": 1.25, "jacket": 1.15})

    def fold(part):
        return c.fold(part, .8, .65, 1.15)[..., None]

    def black(part):
        return c.recolour(c.base, part, BLACK, 1.3)
    # shirt collar and knitted hem: slate, not white
    color = mix(color, color * np.array([.5, .52, .6], np.float32), np.maximum(c.mask["shirt_trim"], c.mask["zip"] * np.clip((U - 249.6) * 2, 0, 1) * .9))
    cloth = c.mask["jacket"]
    shade = np.clip(px.blur(c.light * cloth, 6) / (px.blur(cloth, 6) + 1e-3) / 215, .65, 1)[..., None]
    color = mix(color, np.array([154, 164, 192], np.float32) * shade, K.checkers(c) * (1 - c.mask["check_dark"]))
    color, area = K.no_front_lines(c, K.no_rivets(c, color))
    front, leg = on("jacket", "jacket_trim") * area, on("trousers")
    color = mix(color, np.minimum(color, np.array([27, 34, 62], np.float32)), front)
    color = K.front_lines(mix(color, color * .42, K.side_panel() * front), pipe, front, (1.8, 3, 3, 2.2))

    def shards(color, rows, base, within, part, top, low, period, flat):
        """torn black smoke: straight, sharp tongues that stand on v = base; their edge glimmers and sinks into the black between v top and low"""
        m = (V > base - flat).astype(np.float32)
        for f, w, t, v in rows:
            for k in (-period, 0, period):
                h = base - v
                if -20 < f + k < 276:
                    m = np.maximum(m, stroke([(f + k, base, w), (f + k + (t - f) * .06, base - h * .14, w * .86), (f + k + (t - f) * .42, base - h * .55, w * .42), (t + k, v, .25)]))
        d = inside(m)
        color = mix(mix(color, DARK, np.clip(1 - d / 6, 0, 1) ** 2 * .7 * within), black(part), aa(d, 2) * within)
        glimmer = np.exp(-np.maximum(np.clip(-d, 0, None) - .5, 0) / (9 / 4)) * aa(d) * np.clip((low - V) / (low - top), 0, 1)
        return mix(color, SMOKE * fold(part), glimmer * within * .8)

    def licks(color, rows, base, within, part, pale, period, reach):
        """small tongues bent like the flame's: the tip leans over the hollow side; only the tip glimmers, each foot sinks into the black"""
        m = np.clip((V - base + 1.) * 2 + .5, 0, 1)
        f = np.zeros_like(m)
        for u, w, t, v in rows:
            for k in ((-period, 0, period) if period else (0,)):
                if not -20 < u + k < 276:
                    continue
                h, q, x, tip = base - v, 1 if t > u else -1, u + k, t + k
                full = _bow((x - q * w * .62, base + 1), (x - q * w * .5, base - h * .3), (x - q * w * .36, base - h * .64), (tip, v))
                hollow = _bow((tip, v), (x + q * w * .2, base - h * .58), (x + q * w * .12, base - h * .3), (x + q * w * .7, base + 1))
                a = shape([tuple(z) for z in np.vstack([full, hollow])])
                m, f = np.maximum(m, a), np.maximum(f, grow(a, 3) * np.clip(1.5 * (v + h * .68 - V) / (h * .68), 0, 1))
        d, f = px.blur(inside(m), .8) - .2, px.blur(f, 1.2)
        color = mix(mix(color, DARK, np.clip(1 - d / 4, 0, 1) ** 2 * .6 * within), black(part), aa(d, 2) * within)
        return mix(color, SMOKE * fold(part), np.exp(-np.maximum(-d - .5, 0) / (reach / 4)) * aa(d, 2) * f * within * pale)

    def flame(color, glow, u, v, s, tall, part, within, fade, hot, n):
        m = shape([(u + x * s, v + y * tall) for seg in FLAME for x, y in curve(seg)[:-1]])
        d, k, f = inside(m), fold(part), np.clip((fade[1] - V) / (fade[1] - fade[0]), 0, 1)
        color = mix(color, DARK, np.clip(1 - d / 2.5, 0, 1) * .85 * within * np.maximum(f, .3))
        color = mix(color, black(part), aa(d) * within)         # it stands in the black, no navy shows through its foot
        color, glow = paint(color, glow, aa(d) * within * np.clip(f * 1.6, 0, 1), ramp_v(hot) * k, SHINE)
        e = np.maximum(m - np.clip(px.edt(m > .5) - n, 0, 1), 0) * within * f
        return mix(color, EDGE * np.clip(k, .8, 1.05), e), glow * (1 - e[..., None])
    color = shards(color, SHARDS, 198, leg, "trousers", 180, 205, 131, 5)
    color, glow = flame(color, glow, 100, 164.5, .88, .88, "trousers", leg, (166, 196), [(124, (112, 121, 146)), (142, (62, 69, 94)), (162, (20, 23, 38)), (180, (5, 6, 12))], 5)
    color = K.cuff_line(c, K.leg_top(c, color, pipe, 1.6), pipe, .5, line=np.float32(.6))
    sleeve = on("jacket") * (V < 56) * (V > 26) * (U > 153) * (U < 225.5)
    color = licks(color, SLEEVE, 58, sleeve, "jacket", .45, 69, 5)
    color, glow = flame(color, glow, 195.5, 43, .52, .29, "jacket", sleeve, (47, 55.5), [(30, (116, 125, 152)), (37, (78, 86, 114)), (44, (34, 39, 60)), (51, (5, 6, 12))], 4)
    color = K.sleeve_line(color, pipe)
    # back: the same darkness from the hem, in it the cross
    back = on("jacket") * (U > 205.5) * (V > 158.6)
    color = licks(color, BACK, 214, back, "jacket", .5, 0, 10)
    d, f, k = inside((_cross((254.2 - U) * .283, (V - 179.5) * .283, 5.6, 1.6) > 0).astype(np.float32)), np.clip((203 - V) / 19, 0, 1), fold("jacket")
    color = mix(color, DARK, np.clip(1 - d / 3.5, 0, 1) * .8 * back * f)
    slate = ramp_v([(160, (112, 121, 146)), (174, (74, 82, 108)), (186, (28, 32, 50)), (198, (5, 6, 12))])
    color, glow = paint(color, glow, aa(d) * np.clip(f * 3, 0, 1), slate * k, SHINE, back)
    e = aa(d) * aa(-d - 1.3) * f * back
    color, glow = mix(color, EDGE * np.clip(k, .8, 1.05), e), glow * (1 - e[..., None])
    return pipe(color, aa(abs(V - 212.8) - .75), on("jacket", "jacket_trim") * (U > 204.5)), glow


# ---- his head, arms and fingers (his second picture): as dark as Sora's Anti Form, the eyes two yellow lights (decided, 2026-12-26). The colours are ours
EYES, EYE_SHINE = ((16, 44.7), (65.5, 44.7)), .6
FACE, SKIN, HAIR = [[0, 0, 16], [4, 7, 34], [16, 22, 50]], [[4, 8, 30], [21, 26, 52], [38, 46, 75]], [[3, 4, 9], [7, 8, 16], [13, 15, 25]]


def _ramp(light, where, ramp):
    a, m, b = np.percentile(light[where], [4, 50, 97]) if where.any() else (0, 1, 2)
    t = np.where(light < m, .5 * (light - a) / max(m - a, 1), .5 + .5 * (light - m) / max(b - m, 1))
    r = np.array(ramp, np.float32)
    return np.stack([np.interp(t, [0, .5, 1, 1.4], [*r[:, i], r[2, i] * 1.3]) for i in range(3)], -1)


def head(rgb):
    """his skin, hair and finger rings (h, w, 3), any size -> (color, glow), N x N"""
    im = Image.fromarray(np.asarray(rgb, np.uint8))
    p = np.asarray(im if im.size == (N, N) else im.resize((N, N), Image.BICUBIC)).astype(np.float32)
    light, warm = p @ LUM, p[..., 2] / np.maximum(p[..., 0], 1)             # hair has hardly any blue, skin half as much as red
    skin = np.clip((px.blur(warm, 1) - .24) / .12, 0, 1)
    # the front of his face: beside the neck (u < 40.5) and two scraps above his ear
    face = (U < 158) & (V < 124) & ~((U < 40.5) & (V > 58.5)) & ~((U > 89) & (V < 31.7) & (U < 122))
    soft = px.blur(light, 3)                                                # (his brows and lashes go; nose, mouth and cheek stay)
    low = np.clip((V - 56) / 26, 0, 1)
    dark = _ramp(np.where(V < 62, soft, light), face & (skin > .5) & (V > 60), FACE) * (low * low * (3 - 2 * low))[..., None]
    color = mix(_ramp(light, skin < .5, HAIR), np.where(face[..., None], dark, _ramp(light, ~face & (skin > .5), SKIN)), skin)
    glow = np.zeros_like(color)
    for u, v in EYES:
        r = np.hypot(U - u, V - v)
        m = (r < 18)[..., None]
        ball = np.stack([np.interp(r, [0, 2.5, 5, 6.6, 7.4], c) for c in ((255, 255, 246, 228, 190), (246, 236, 210, 176, 138), (140, 100, 58, 52, 56))], -1)
        halo = np.array([124, 104, 84], np.float32) * (np.exp(-(np.maximum(r - 7, 0) / 3.2) ** 2))[..., None]
        eye = mix(np.maximum(np.where((r < 13)[..., None], np.minimum(color, 6), color), halo), ball, aa(r - 7.2, 2))
        color = np.where(m, eye, color)
        glow = np.where(m, ball * aa(r - 7.2, 2)[..., None] * EYE_SHINE + halo * (1 - aa(r - 7.2, 2))[..., None] * .5, glow)
    return color, glow
