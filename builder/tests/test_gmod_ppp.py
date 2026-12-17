"""KH2 particle programs without the PC exe (gmod/ppp.py). Made-up effect files only: no KH2 bytes."""
import math
import os
import struct
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
from gmod import ppp  # noqa: E402

STEP, NEVER, END = 0x1000, 0x70000000, struct.pack("<I", 0xFFFFF000)
TBP = 0x2345
TEX0 = TBP | 0x13 << 20 | 3 << 26 | 2 << 30             # an 8 x 4 page


def v3(t, *v):
    return struct.pack("<I3f", t, *v)


def i3(t, *v):
    return struct.pack("<I3i", t, *v)


def col(t, *v):
    return struct.pack("<I4h", t, *v)


def only(t, size=4):
    return struct.pack("<I", t).ljust(size, b"\0")


def shape_key(shape, speed=1, sort=1):
    return struct.pack("<IihxxBBBBB3x", 0, shape, speed, 0, 0, 0, sort, 0)


def program(commands, end=NEVER, start=0, size=0x200, loop=NEVER, pre=NEVER):
    return dict(commands=commands, end=end, start=start, size=size, loop=loop, pre=pre)


def effect(total, programs, loops=0, point=(0, 0, 0), angles=(0, 0, 0), scale=(1, 1, 1)):
    """effect head + program block; commands = (id, [keys], (work offsets))"""
    body, data = bytearray(0x10), None
    for g in programs:
        at, n = len(body), len(g["commands"])
        head = 0x28 + 16 * n
        table, data = b"", b""
        for cid, keys, work in g["commands"]:
            ko = at + head + len(data)
            data += b"".join(keys) + END
            wo = at + head + len(data)
            data += struct.pack("<%di" % len(work), *work)
            table += struct.pack("<IHHii", cid, len(keys[0]), 1, ko, wo)
        nxt = at + head + len(data)
        body += struct.pack("<5iI3i2h", nxt, 0, 0, 0, g["start"], g["end"], g["pre"], g["loop"], g["size"], 0, n) + table + data
    body += bytes(0x10)
    uses = sorted({c[0] for g in programs for c in g["commands"]})
    a = len(body)
    body += struct.pack("<i%dI" % len(uses), len(uses), *uses)
    struct.pack_into("<4I", body, 0, total, loops, a, len(body))
    head = bytearray(ppp.HEAD)
    struct.pack_into("<3f4x3i4x3f", head, 0x80, *point, *angles, *scale)
    return bytes(head) + bytes(body) + struct.pack("<i", len(programs))


def shape(ident, frames):
    """frames = [(length, loop flag, colour, blend)]: one 32 x 32 (2 cm) square each"""
    head = (struct.pack("<I", 0x346) + struct.pack("<2h", 0, len(frames))).ljust(16, b"\0")
    at, table, data = 16 + 8 * len(frames), b"", b""
    for length, flag, c, blend in frames:
        table += struct.pack("<hhbxh", at + len(data), length, flag, 0)
        data += struct.pack("<HhI8xQ8x", 0, 1, 0x30, TEX0) + struct.pack("<8h", -16, -16, 16, 16, 1024, 0, 2048, 4096) + bytes(c) + bytes((blend, 0, 0, 0))
    return struct.pack("<h14x", ident) + head + table + data


def model(ident, verts):
    """one textured quad over the first four vertices, red 128 / 64 / 0 / 0"""
    quad = bytes((128, 0, 0, 128, 64, 0, 0, 128, 0, 0, 0, 128, 0, 0, 0, 128)) + struct.pack("<4H8h", 0, 1, 2, 3, 0, 0, 4096, 0, 0, 4096, 4096, 4096)
    parts = struct.pack("<BBhIQ", 0, 6, 1, 0, TEX0) + quad + b"\xff\xff".ljust(16, b"\xff")
    vb = b"".join(struct.pack("<3h", *v) for v in verts)
    head = struct.pack("<4I4hI", 3, 0x20, 0x20 + len(parts), 0, 1, len(verts), 0, 0x48, 0).ljust(0x20, b"\0")
    return struct.pack("<h14x", ident) + head + parts + vb


def points(ident, mdl, ids):
    return struct.pack("<3i%dH" % len(ids), ident, mdl, len(ids), *ids)


def texture(cbp=0, x=0, red=0):
    px = bytes(range(32))
    return struct.pack("<8h", TBP, cbp, 2, 0x13, x, 0, 8, 4).ljust(0x20, b"\0") + px + b"".join(
        bytes(((i + red) % 256, 0, 0, 128 if i else 0)) for i in range(256))


def dpd(effects, textures=(), shapes=(), models=(), point_lists=()):
    lists = [effects, textures, shapes, models, point_lists]
    at, head, data = 4 + sum(4 + 4 * len(x) for x in lists), struct.pack("<I", 0x96), b""
    for x in lists:
        head += struct.pack("<I", len(x))
        for blob in x:
            data += bytes(-(at + len(data)) % 16)
            head += struct.pack("<I", at + len(data))
            data += blob
    return head + data


def row(r, ident, flags=0, wait=0, place=(0, 0, 0), turn=(0, 0, 0), scale=(1, 1, 1)):
    return struct.pack("<2H12xIf4x9f16x", r, ident, flags, wait, *place, *turn, *scale)


def pax(d, rows=((7, 0),), elements=((7, 21),), **kw):
    """rows = (row id, effect number), elements = (row id, element id)"""
    dpx = struct.pack("<3I", 0x82, 0, 0) + struct.pack("<I", len(rows))
    dpx += b"".join(struct.pack("<3I20x", 16 + 32 * len(rows), n, i) for i, n in rows) + d
    el = b"".join(row(r, i, **kw) for r, i in elements)
    raw = b"PAX_" + struct.pack("<3I", 0, len(elements), 16 + len(el)) + el + dpx
    return b"BAR\x01" + struct.pack("<3I", 1, 0, 0) + struct.pack("<HH4sII", 0x12, 0, b"made", 0x20, len(raw)) + raw


POINT, SCALE, COLOR, MSCL, FRONT, SHAPE = 40, 42, 43, 94, 113, 142


def sprite(number=0, colour=(128, 128, 128, 128), place=(1, 2, 3), extra=(), **kw):
    return program([*extra, (POINT, [v3(0, *place)], (0x40, 0)), (SCALE, [v3(0, 1, 1, 1)], (0x50, 0)),
                    (COLOR, [col(0, *(c * 128 for c in colour))], (0x60, 0)), (MSCL, [only(0)], (0x40, 0x50)),
                    (FRONT, [only(0)], (0x70, 0)), (SHAPE, [shape_key(number)], (0x80, 0x60))], **kw)


def one(programs, total=4 * STEP, **kw):
    kw.setdefault("shapes", [shape(0, [(10, -1, (128, 128, 128, 128), 0x48)])])
    fx = {k: kw.pop(k) for k in ("loops", "point", "angles", "scale") if k in kw}
    el = kw.pop("element", {})
    return pax(dpd([effect(total, programs, **fx)], **kw), **el)


class Parse(unittest.TestCase):
    def test_programs_keys_and_lists(self):
        raw = one([sprite(), sprite(start=2 * STEP, end=STEP)], textures=[texture()], models=[model(3, [(0, 0, 0)] * 4)],
                  point_lists=[points(5, 3, [1, 2])])
        fx = ppp.Pax(raw).effect(21)
        self.assertEqual((fx.total, [p.start for p in fx.programs], [p.end for p in fx.programs]), (4 * STEP, [0, 2 * STEP], [NEVER, STEP]))
        self.assertEqual([c.id for c in fx.programs[0].commands], [POINT, SCALE, COLOR, MSCL, FRONT, SHAPE])
        self.assertEqual(sorted({c.id for c in fx.programs[0].commands}), fx.uses)
        self.assertEqual(fx.programs[1].commands[0].keys, [(0, v3(0, 1, 2, 3))])
        self.assertEqual(fx.dpd.points, {5: (3, (1, 2))})
        self.assertEqual(ppp.commands_of(raw)[SHAPE], 2)

    def test_an_element_names_its_row_by_id(self):
        d = dpd([effect(STEP, [sprite()]), effect(3 * STEP, [sprite()])], shapes=[shape(0, [(1, -1, (1, 1, 1, 1), 0x48)])])
        p = ppp.Pax(pax(d, rows=((9, 1), (4, 0)), elements=((4, 100), (9, 200))))
        self.assertEqual((p.effect(100).total, p.effect(200).total), (STEP, 3 * STEP))

    def test_texture(self):
        bank = ppp.Dpd(dpd([], textures=[texture()])).textures()
        w, h, px = ppp.picture(ppp.tex_key(TEX0), [], bank)
        self.assertEqual((w, h, len(px)), (8, 4, 8 * 4 * 4))
        self.assertEqual(px[:4], bytes(4))                                  # alpha 0
        self.assertEqual(px[4 * 7:4 * 7 + 4], bytes((7, 0, 0, 255)))        # alpha 128 = solid
        self.assertEqual(px[4 * 8], 16)                                     # the GS keeps colours 8-15 and 16-23 swapped
        self.assertIsNone(ppp.picture((TBP, 5, 8, 4), bank))                # the page with colours nobody has
        w, h, px = ppp.picture((TBP, 0, 8, 8), bank)
        self.assertEqual((w, h, px[8 * 4 * 4:]), (8, 8, bytes(8 * 4 * 4)))

    def test_a_page_of_several_pieces(self):
        """two halves with colours of their own: a page is read with the colours TEX0 names"""
        bank = ppp.Dpd(dpd([], textures=[texture(), texture(cbp=4, x=8, red=100)])).textures()
        w, _h, px = ppp.picture((TBP, 0, 16, 4), bank)
        self.assertEqual((w, px[4 * 7], px[4 * 15]), (16, 7, 7))
        w, _h, px = ppp.picture((TBP, 4, 16, 4), bank)
        self.assertEqual((w, px[4 * 7], px[4 * 15]), (16, 107, 107))

    def test_the_later_of_two_pieces_on_one_place(self):
        bank = ppp.Dpd(dpd([], textures=[texture(), texture(red=100)])).textures()
        self.assertEqual(ppp.picture((TBP, 0, 8, 4), bank)[2][4 * 7], 107)

    def test_broken_files(self):
        with self.assertRaises(ValueError):
            ppp.Pax(b"BAR\x01" + bytes(12))
        with self.assertRaises(ValueError):
            ppp.Dpd(bytes(64))


class Play(unittest.TestCase):
    def test_a_still_sprite(self):
        fr = ppp.play(one([sprite(colour=(128, 64, 0, 128))]), 21)
        self.assertEqual(len(fr), 8)                                        # 4 steps of 1/30 s = 8 frames
        (state, vs), = fr[0]
        self.assertEqual((ppp.tex_key(state[0]), state[1:]), ((TBP, 0, 8, 4), (0x17, 1 | ppp.CLAMP, 1, 1, 5, 2)))
        self.assertEqual(len(vs), 6)
        self.assertEqual(vs[0][:10], (1, 2, 3, -1, -1, 0, 0.25, 0, 0, 0))
        self.assertEqual(vs[5][:8], (1, 2, 3, 1, 1, 0, 0.75, 1))
        self.assertEqual(vs[0][10:], (16448, 8224, 0, 16448))               # 128 / 255 of full, as a recording has it
        self.assertEqual(fr[0], fr[7])

    def test_keys_and_sums(self):
        move = (36, [v3(0, 1, 0, 0), v3(2 * STEP, 1, 0, 0)], (0x40, 0x30))  # 1 cm a step, from step 2 on 2 cm
        fr = ppp.play(one([sprite(place=(0, 0, 0), extra=[move])]), 21)
        self.assertEqual([f[0][1][0][0] for f in fr], [1, 1, 2, 2, 4, 4, 6, 6])     # 30 Hz: every place twice

    def test_program_start_and_end(self):
        fr = ppp.play(one([sprite(start=STEP, end=2 * STEP)]), 21)
        self.assertEqual([len(f) for f in fr], [0, 0, 1, 1, 1, 1, 0, 0])

    def test_shape_frames(self):
        two = shape(0, [(2, 0, (128, 0, 0, 128), 0x48), (2, 0, (0, 128, 0, 128), 0x44)])
        fr = ppp.play(one([sprite()], total=6 * STEP, shapes=[two]), 21)
        red = [f[0][1][0][10] > 0 for f in fr[::2]]
        self.assertEqual(red, [True, True, False, False, False, False])     # the last frame stays (no loop flag)
        self.assertEqual((fr[0][0][0][6], fr[-1][0][0][6]), (2, 6))         # additive, alpha

    def test_model(self):
        corners = [(-4, -4, 0), (4, -4, 0), (-4, 4, 0), (4, 4, 2)]
        g = sprite()
        turn = [(41, [i3(0, 0, 0, 0x4000)], (0x90, 0)), (87, [only(0)], (0x40, 0x90, 0x50)), (FRONT, [only(0)], (0x70, 0)),
                (137, [struct.pack("<Ii4B4x", 0, 3, 2, 0, 0, 0)], (0x60, 0))]
        g["commands"] = g["commands"][:3] + turn
        (_s, vs), = ppp.play(one([g], models=[model(3, corners)]), 21)[0]
        near = [round(x, 3) for x in vs[0][:6]]
        self.assertEqual(near, [1, 2, 3, 4, -4, 0])                         # a quarter turn round z: (-4, -4) -> (4, -4)
        self.assertEqual(vs[5][3:6], (-4, 4, 2))
        self.assertEqual([v[10] for v in vs], [16448, 8224, 0, 0, 8224, 0])

    def test_born_from_a_model(self):
        born = struct.pack("<IhxxfBBBx4i", 0, 5, 2.0, 2, 2, 0, 1, 0x40, 1, 0x30)
        g = sprite(place=(0, 0, 0), end=3 * STEP)
        g["commands"] = g["commands"][:3] + [(41, [i3(0, 0, 0, 0)], (0x90, 0)), (87, [only(0)], (0x40, 0x90, 0x50)), (183, [born], (0xA0, 0xA0))]
        child = sprite(place=(0, 0, 0), start=0x7FFFFFFF, extra=[(36, [v3(0, 0, 0, 0)], (0x40, 0x30))])
        raw = one([g, child], models=[model(3, [(3, 0, 0), (0, 5, 0), (0, 0, 0), (0, 0, 0)])], point_lists=[points(5, 3, [0, 1])])
        fr = ppp.play(raw, 21)
        self.assertEqual([sum(len(b[1]) // 6 for b in f) for f in fr], [0, 0, 2, 2, 2, 2, 4, 4])    # seen a step after their birth
        at = [v[:3] for v in fr[2][0][1][::6]]
        self.assertEqual(at, [(5, 0, 0), (0, 7, 0)])                        # from the point, 2 cm a step away from the middle

    def fountain(self, **kw):
        k = bytearray(0xDC)
        struct.pack_into("<Iih", k, 0, 0, 0, 1)
        k[0xF] = 1
        struct.pack_into("<4H", k, 0x1C, kw.get("room", 3), kw.get("each", 1), kw.get("every", 1), kw.get("life", 2))
        struct.pack_into("<2f", k, 0x4C, 1, 1)
        struct.pack_into("<f", k, 0xB8, kw.get("far", 0))
        struct.pack_into("<3f", k, 0x8C, 1, 0, 0)
        struct.pack_into("<3f", k, 0xBC, 1, 1, 1)
        struct.pack_into("<f", k, 0xA4, 3)
        for at, b in kw.get("bytes", {}).items():
            k[at] = b
        g = sprite(place=(10, 0, 0))
        g["commands"] = g["commands"][:3] + [(41, [i3(0, 0, 0, 0)], (0x90, 0)), (87, [only(0)], (0x40, 0x90, 0x50)), (201, [bytes(k)], (0xA0, 0x60, 0xB0))]
        return one([g])

    def test_fountain(self):
        fr = ppp.play(self.fountain(), 21)
        self.assertEqual(fr[0], [])                                         # a fountain runs on the second call of a step
        self.assertEqual([[v[0] for v in (f[0][1] if f else [])[::6]] for f in fr[1:]],
                         [[10], [10], [13, 10], [13, 10], [13, 10], [13, 10], [10, 13]])    # a dead drop's place is free a step later
        self.assertEqual(fr[1][0][0][1], 0x2B)

    def test_fountain_spread_uses_the_dice(self):
        a = ppp.play(self.fountain(bytes={0x27: 90}, far=5), 21)
        self.assertEqual(a, ppp.play(self.fountain(bytes={0x27: 90}, far=5), 21))
        self.assertTrue(a != ppp.play(self.fountain(bytes={0x27: 90}, far=5), 21, seed=2))

    def test_random_share(self):
        k = struct.pack("<Ii3fi", 0, 0x40, 10, 0, 0, 0)
        g = sprite(place=(0, 0, 0))
        g["commands"].insert(1, (63, [k], (0xA0, 0)))
        xs = {ppp.play(one([g]), 21, seed=s)[0][0][1][0][0] for s in range(1, 9)}
        self.assertEqual(len(xs), 8)
        self.assertTrue(all(-10 <= x <= 10 for x in xs))

    def test_dice(self):
        r = ppp.Rand(1)
        self.assertEqual([r.next() for _ in range(4)], [41, 18467, 6334, 26500])    # the C library's well known first four

    def test_unknown_things_are_said(self):
        bad = sprite()
        bad["commands"].append((7, [only(0)], (0, 0)))
        with self.assertRaisesRegex(ppp.Unsupported, "command 7"):
            ppp.play(one([bad]), 21)

    def test_the_element_and_the_effect_head_place_it(self):
        half = math.pi / 2
        fr = ppp.play(one([sprite()], scale=(2, 2, 2), element=dict(place=(100, 0, 0), turn=(0, 0, half), scale=(1, 3, 1))), 21)
        v = fr[0][0][1][5]
        near = [round(x, 3) for x in v[:6]]
        self.assertEqual(near, [100 - 2 * 2 * 3, 2, 6, 2, 6, 0])            # (1, 2, 3) x 2, then (1, 3, 1), then a quarter turn

    def test_an_element_may_wait(self):
        fr = ppp.play(one([sprite()], element=dict(flags=1)), 21)
        self.assertEqual([len(f) for f in fr], [0] + [1] * 8)

    def test_a_sorted_sprite_stays_alone(self):
        g = sprite(), sprite()
        self.assertEqual([len(b[1]) for b in ppp.play(one(g), 21)[0]], [12])
        for p in g:
            p["commands"][-1] = (SHAPE, [shape_key(0, sort=0)], (0x80, 0x60))
        self.assertEqual([(b[0][2], len(b[1])) for b in ppp.play(one(g), 21)[0]], [(3 | ppp.CLAMP, 6)] * 2)

    def test_upright(self):
        g = sprite()
        g["commands"][4] = (115, [only(0)], (0x70, 0))
        state, _vs = ppp.play(one([g]), 21)[0][0]
        self.assertEqual((state[2], state[7]), (5 | ppp.CLAMP, (1, 0, 0, 0, 1, 0, 0, 0, 1)))

    def test_a_loop(self):
        move = (36, [v3(0, 1, 0, 0)], (0x40, 0x30))
        raw = one([sprite(place=(0, 0, 0), extra=[move], loop=3 * STEP, pre=STEP)], loops=1)
        p = ppp.Pax(raw)
        pl = ppp.Player(p.effect(21), element=p.element(21))
        xs = [f[0][1][0][0] for f in pl.play(14)]
        self.assertEqual(xs, [1, 1, 2, 2, 3, 3, 2, 2, 3, 3, 2, 2, 3, 3])    # back to step 1, not to the start
        self.assertFalse(pl.over)
        pl.loop_end()
        self.assertLess(len(pl.play(50)), 50)

    def tail(self, cid, key, work):
        g = sprite(place=(0, 0, 0), extra=[(36, [v3(0, 10, 0, 0)], (0x40, 0x30))])
        g["commands"] = g["commands"][:-1] + [(cid, [key], work)]
        return one([g])

    def test_a_tail_of_pictures(self):
        k = struct.pack("<Iih2x2f8Bf", 0, 0, 1, 2, 1, 128, 128, 128, 128, 0, 0, 0, 0, 4.0) + struct.pack("<H", 3) + bytes((1, 0, 0, 1, 0, 1, 0, 0, 0, 0))
        fr = ppp.play(self.tail(155, k, (0xA0, 0x60, 0xB0)), 21)
        (_s, vs), = fr[4]                                                   # the third step: it stands at 30
        self.assertEqual([round(v[0], 3) for v in vs[::6]], [30, 26, 23])         # 4 cm apart, then 3
        self.assertEqual([round(v[3], 3) for v in vs[::6]], [-2, -1.5, -1])
        self.assertEqual([v[10] for v in vs[::6]], [16448, 8224, 0])

    def test_a_tail_with_its_own_dice(self):
        k = bytearray(0x58)
        struct.pack_into("<3i5f", k, 0, 0, 0, 0, 2, 2, 0.5, 4, 0)
        k[0x1C:0x20], k[0x54] = bytes((3, 1, 1, 0)), 1
        struct.pack_into("<8h", k, 0x20, *[16383] * 4, 0, 0, 0, 0)
        fr = ppp.play(self.tail(157, bytes(k), (0xA0, 0x60, 0xB0)), 21)
        (_s, vs), = fr[4]
        self.assertEqual([round(v[0], 3) for v in vs[::6]], [30, 26, 22])
        wide = [math.hypot(*v[3:5]) / math.sqrt(2) for v in vs[::6]]        # turned any way, up to half as small
        self.assertTrue(all(1 <= w <= 2 for w in wide) and len(set(wide)) == 3, wide)

    def ribbon(self, key=b"", number=0xFFFF, **at):
        k = bytearray(0xA4)
        struct.pack_into("<Ii", k, 0, 0, number)
        k[9], k[0xB], k[0x12], k[0x13], k[0x15] = 1, 8, 2, 1, 1             # kind, notes, pieces, rows, additive
        struct.pack_into("<f", k, 0xC, 3)
        for o, v in at.items():
            o = int(o[1:], 16)
            k[o:o + (4 if isinstance(v, float) else 1)] = struct.pack("<f", v) if isinstance(v, float) else bytes((v,))
        return self.tail(241, bytes(k), (0x90, 0x50, 0x60, 0xB0))

    def test_a_ribbon(self):
        fr = ppp.play(self.ribbon(_94=0.25), 21)
        self.assertEqual([len(f) for f in fr], [0, 0, 0, 0, 1, 1, 1, 1])    # two notes are no ribbon yet
        (state, vs), = fr[4]
        self.assertEqual((state[1], state[2], len(vs)), (0x2B, 9, 12))
        self.assertEqual([round(v[0], 3) for v in vs[:6]], [30, 20, 30, 30, 20, 20])        # two pieces from 30 back to 10
        self.assertEqual([round(v[3], 3) for v in vs[:6]], [3, 3, -3, -3, 3, -3])           # along the way x half the width
        self.assertEqual([v[8] for v in vs[:6]], [0, 0, 0, 0, 0, 0])        # in the particle's own space: no ages
        self.assertEqual(vs[0][10], round(128 / 225 * 32767.5))
        us = [f[0][1][0][6] for f in fr[4:]]
        self.assertEqual([round(b - a, 3) for a, b in zip(us, us[1:])], [0, 0.25, 0])       # slides once a step
        far = [v[8] for v in ppp.play(self.ribbon(_11=1), 21)[4][0][1][:3]]
        self.assertEqual(far, [0, 2, 0])                                    # in the world: every place has its age

    def test_a_ribbon_that_ends_in_a_point_and_drifts(self):
        (_s, vs), = ppp.play(self.ribbon(_10=1), 21)[4]
        self.assertEqual([round(v[3], 3) for v in (vs[0], vs[1], vs[7])], [3, 1.5, 0])
        (_s, vs), = ppp.play(self.ribbon(_1D=1, _3C=2.0), 21)[4]
        self.assertEqual([round(v[1], 3) for v in (vs[0], vs[7])], [0, 4])          # the oldest one drifted for two steps

    def test_what_the_recorder_leaves_out_is_marked(self):
        (state, _vs), = ppp.play(self.ribbon(_09=2), 21)[4]
        self.assertTrue(state[2] & ppp.LEFT_OUT)
        with self.assertRaises(ppp.Unsupported):
            ppp.play(self.ribbon(_15=9), 21)

    def test_screen_passes_are_named(self):
        g = sprite()
        g["commands"].append((160, [only(0, 0x20)], (0xA0, 0)))
        p = ppp.Pax(one([g]))
        self.assertEqual(ppp.Player(p.effect(21)).unshown, [160])

    def test_the_owner_turn_is_taken_out_by_its_bits(self):
        """pppRyjMatrixWorldXYZ reads radians as whole numbers: a still owner gets its quarter turn back, and the bits' 22 degrees"""
        g = sprite(place=(0, 0, 0))
        g["commands"] = g["commands"][:3] + [(41, [i3(0, 0, 0, 0)], (0x90, 0)), (99, [only(0)], (0x40, 0x90, 0x50, 0xC0)), (112, [only(0)], (0x70, 0)),
                                             (137, [struct.pack("<Ii4B4x", 0, 3, 2, 0, 0, 0)], (0x60, 0))]
        p = ppp.Pax(one([g], models=[model(3, [(100, 0, 0), (0, 100, 0), (0, 0, 0), (0, 0, 0)])]))
        pl = ppp.Player(p.effect(21), element=p.element(21))
        (_s, vs), = pl.frame()
        idx = struct.unpack("<i", struct.pack("<f", -math.pi / 2))[0] >> 4 & 0xFFF
        a = -math.pi / 2 - idx * 2 * math.pi / 4096
        for got, want in zip(vs[0][:3], (100 * math.cos(a), 0, -100 * math.sin(a))):
            self.assertAlmostEqual(got, want, 2)
        self.assertEqual([round(x, 3) for x in vs[1][:3]], [0, 100, 0])

    def test_born_looking_outward(self):
        born = struct.pack("<IhBBB3x4i", 0, 5, 2, 9, 0, 1, 0x40, 1, 0x90)
        g = sprite(place=(0, 0, 0))
        g["commands"] = g["commands"][:3] + [(184, [born], (0xA0, 0))]
        child = sprite(place=(0, 0, 0), start=0x7FFFFFFF)
        child["commands"].insert(0, (41, [i3(0, 0, 0, 0)], (0x90, 0)))
        raw = one([g, child], models=[model(3, [(7, 0, 0), (0, 0, 5), (0, 0, 0), (0, 0, 0)])], point_lists=[points(5, 3, [0, 1])])
        p = ppp.Pax(raw)
        pl = ppp.Player(p.effect(21))
        pl.play(4)
        kids = sorted((q.f3(0x40).tolist(), q.i3(0x90).tolist()) for q in pl.slots[1].run)
        self.assertEqual(kids, [([0, 0, 5], [-0x4000, 0, 0]), ([7, 0, 0], [0, 0, 0x4000])])

    def lightning(self, speed, near, smooth=False):
        """a target at x = 70; a thread of 16 points from 0, 150 cm long at the most, that pulls straight at it"""
        k = bytearray(0x5C)
        struct.pack_into("<3i", k, 0, 0, 0, 0x10)
        struct.pack_into("<f", k, 0x2C, 150)
        struct.pack_into("<2f", k, 0x44, 0, speed)
        struct.pack_into("<f", k, 0x4C, 1)
        goal = program([(POINT, [v3(0, 70, 0, 0)], (0, 0)), (93, [only(0)], (0, 0)), (126, [struct.pack("<I3f2i", 0, near, 0, 0, -1, 0)], (0x10, 0xC))])
        g = program([(6, [only(0)], (0, 0)), (POINT, [v3(0, 0, 0, 0)], (0x480, 0)), (48, [v3(0, 1, 0, 0)], (0x490, 0)), (93, [only(0)], (0x480, 0)),
                     (129, [bytes(k)], (0x3C0, 0, 0x490, 0x380))], size=0x600)
        p = ppp.Pax(one([goal, g], total=9 * STEP))
        return ppp.Player(p.effect(21))

    def test_lightning_grows_to_its_target(self):
        pl = self.lightning(20.0, 15.0)
        self.assertEqual(pl.unshown, [129])
        long, dice = [], []
        for _ in range(6):
            pl.frame(), pl.frame()
            th = pl.slots[1].run[0].pool[0x3C0]
            long.append(float(th.long)), dice.append(pl.rand.state)
        self.assertEqual(long[:3], [2, 4, 6])                               # 20 cm a step, a point every 10 cm
        self.assertEqual(max(long), 6)                                      # 10 cm from it is near enough
        self.assertEqual([round(float(x)) for x in th.pts[:7, 0]], [0, 10, 20, 30, 40, 50, 60])
        self.assertEqual(len(set(dice)), 6)                                 # it throws dice every step, for everybody behind it too


if __name__ == "__main__":
    unittest.main()
