"""KH2 particle programs without the PC exe (gmod/ppp.py). Made-up effect files only: no KH2 bytes."""
import importlib
import math
import os
import struct
import sys
import unittest

import numpy as np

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


def shape_key(shape, speed=1, sort=1, over=0):
    return struct.pack("<IihxxBBBBB3x", 0, shape, speed, 0, 0, 0, sort, over)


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


def sprite(number=0, colour=(128, 128, 128, 128), place=(1, 2, 3), extra=(), over=0, **kw):
    return program([*extra, (POINT, [v3(0, *place)], (0x40, 0)), (SCALE, [v3(0, 1, 1, 1)], (0x50, 0)),
                    (COLOR, [col(0, *(c * 128 for c in colour))], (0x60, 0)), (MSCL, [only(0)], (0x40, 0x50)),
                    (FRONT, [only(0)], (0x70, 0)), (SHAPE, [shape_key(number, over=over)], (0x80, 0x60))], **kw)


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

    def test_a_page_of_16_colours(self):
        """GS format 0x14: two pixels a byte, the first in the low half; 16 colours in plain order (Photon Debugger's file has one)"""
        pal = b"".join(bytes((i * 10, 0, 0, 128)) for i in range(16))
        raw = struct.pack("<4h4h", TBP, 0, 2, 0x14, 0, 0, 8, 4).ljust(0x20, b"\0") + bytes((0x21, 0x93, 0xFE, 0x00)) * 4 + pal
        t = ppp.Texture(raw, 0)
        self.assertEqual(t.pixels[:8], bytes((1, 2, 3, 9, 14, 15, 0, 0)))
        w, h, rgba = ppp.picture((TBP, 0, 8, 4), [t])
        self.assertEqual((w, h, [rgba[4 * i] for i in range(8)], rgba[3]), (8, 4, [10, 20, 30, 90, 140, 150, 0, 0], 255))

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
        fr = ppp.play(one([sprite(over=1), sprite()]), 21)
        self.assertEqual([s[2] & ppp.OVER for s, _v in fr[0]], [ppp.OVER, 0], "a key may switch its depth test off")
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

    def test_a_fountain_whose_colours_move(self):
        """key byte 0xC9: each place of the fountain has a colour of its own on top of the source's, that moves (floats +0x28) ever faster
        (+0x38). A new drop starts its speed anew, its colour goes on from the last one's (EXE: only the speed is set)"""
        def colours(life, *floats):
            b = {0xC9: 1}
            for at, v in floats:
                b.update({at + i: x for i, x in enumerate(struct.pack("<f", v))})
            fr = ppp.play(self.fountain(room=1, life=life, bytes=b), 21)
            return [tuple(round(c / 32767 * 255) for c in f[0][1][0][10:14]) for f in fr[1::2] if f]
        still, = set(colours(2))
        moved = colours(9, (0x28, -8.0), (0x30, -4.0), (0x34, -16.0))
        ratio = [[round((still[i] - c[i]) / still[i] * 128) for i in range(4)] for c in moved]
        self.assertEqual(ratio, [[8 * n, 0, 4 * n, max(16 * n - 1, 0)] for n in range(len(moved))])      # (alpha stops at 127)
        faster = [round((still[0] - c[0]) / still[0] * 128) for c in colours(9, (0x28, -2.0), (0x38, -2.0))]
        self.assertEqual(faster, [0, 2, 6, 12][:len(faster)])
        again = [round((still[0] - c[0]) / still[0] * 128) for c in colours(1, (0x28, -8.0))]
        self.assertEqual(again, [0, 8])                                 # (one step of life; its place stands empty a step between)

    def test_a_share_upwards_only(self):
        """pppRandUpFV, command 64 (EXE name table, between RandFV 63 and RandDownFV 65)"""
        def xs(cid):
            k = struct.pack("<Ii3fi", 0, 0x40, 10, 0, 0, 0)
            g = sprite(place=(0, 0, 0))
            g["commands"].insert(1, (cid, [k], (0xA0, 0)))
            return [ppp.play(one([g]), 21, seed=s)[0][0][1][0][0] for s in range(1, 9)]
        self.assertTrue(all(0 <= x <= 10 for x in xs(64)))
        self.assertEqual(xs(64), [-x for x in xs(65)])

    def pushed(self, z=-80.0, mode=1, on=0x20, draw=None):
        """what row word 9 of each corner says: a sprite with pppKeZCrctShp (125) before its draw"""
        g = sprite()
        shift = struct.pack("<I6fB3x", 0, 0, 0, z, 1, 1, 1, mode)
        key = bytearray(g["commands"][-1][1][0].ljust(0x14, b"\0"))
        key[0xE] = on
        g["commands"][-1:] = [(125, [shift], (0x70, 0)), (g["commands"][-1][0], [bytes(key)], g["commands"][-1][2])]
        return {v[9] for f in ppp.play(one([g]), 21) for _s, vs in f for v in vs}

    def test_a_draw_nearer_in_depth(self):
        """commands 124 / 125 (EXE re names pppKeZCrct, pppKeZCrctShp): a matrix of its own for the depth, shifted along the view's axis; the draw
        takes it when its key says so. The picture stays (vertex shader: only the position's z comes from it)"""
        self.assertEqual(self.pushed(), {-80})
        self.assertEqual(self.pushed(z=50.0), {50})
        self.assertEqual(self.pushed(on=0), {0}, "the draw does not ask for it")
        self.assertEqual(self.pushed(mode=3), {-80}, "an upright draw's view matrix: the same way")
        self.assertEqual(self.pushed(mode=2), {0}, "along the map's axes: not copied")
        self.assertEqual(self.pushed(mode=0), {ppp.ALONG}, "along the owner's axes: the number of the shift")
        self.assertEqual(self.pushed(mode=0, z=4.0), {0}, "too small to matter")

    def test_a_fountain_nearer_in_depth(self):
        """a fountain has it in its own key: byte 0xE, the view's z at +0x18"""
        b = {0xE: 1, **{0x18 + i: x for i, x in enumerate(struct.pack("<f", -30.0))}}
        self.assertEqual({v[9] for f in ppp.play(self.fountain(bytes=b), 21) for _s, vs in f for v in vs}, {-30})
        b[0xE] = 0
        self.assertEqual({v[9] for f in ppp.play(self.fountain(bytes=b), 21) for _s, vs in f for v in vs}, {0})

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

    def test_the_turn_about_z_first(self):
        """command 92, pppMatrixZYX (EXE): about z, then y, then x (87 the other way round); then the sizes, then the place"""
        def corner(cid):
            g = sprite()
            g["commands"] = [(POINT, [v3(0, 1, 2, 3)], (0x40, 0)), (41, [i3(0, 0x4000, 0x4000, 0x4000)], (0x30, 0)), (SCALE, [v3(0, 2, 3, 1)], (0x50, 0)),
                             (COLOR, [col(0, *[128 * 128] * 4)], (0x60, 0)), (cid, [only(0)], (0x40, 0x30, 0x50)), (112, [only(0)], (0x70, 0)),
                             (SHAPE, [shape_key(0)], (0x80, 0x60))]
            (_s, vs), = ppp.play(one([g]), 21)[0]
            return [round(float(x), 3) for x in vs[5][:3]]
        # the picture's corner (1, 1), sized (2, 3, 0). z: (-3, 2, 0), y: (0, 2, 3), x: (0, -3, 2); 87 = x: (2, 0, 3), y: (3, 0, -2), z: (0, 3, -2)
        self.assertEqual(corner(92), [1, -1, 5])
        self.assertEqual(corner(87), [1, 5, 1])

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

    def test_a_ribbon_of_the_other_kind(self):
        """key byte 9 = 2 (EXE on): a line's width goes along the way before it and the way after it, both 1 long: twice as
        wide where it runs straight, once at its ends. The recorder cannot place it; Player.whole draws it all the same"""
        raw = self.ribbon(_09=2)
        (state, vs), = ppp.play(raw, 21)[4]
        self.assertTrue(state[2] & ppp.LEFT_OUT)
        self.assertEqual([round(v[3], 3) for v in vs[:6]], [3, 6, -3, -3, 6, -6])
        self.assertEqual([round(v[3], 3) for v in vs[6:]], [6, 3, -6, -6, 3, -3])
        pax = ppp.Pax(raw)
        pl = ppp.Player(pax.effect(21), element=pax.element(21))
        pl.whole = True
        (state, vs), = pl.play()[4]
        self.assertEqual((state[2], len(vs)), (9, 12))

    def test_a_ribbon_that_stands_still_keeps_its_width(self):
        """KH2 gives a ribbon its width along its way. In a player whose owner stands still a trail tied to him has none, so its width would be lost; the
        client makes the way anew from where he was (core/fxplay.lua build_ribbon) and needs it: Player.widths"""
        g = sprite(place=(30, 0, 0), extra=[(36, [v3(0, 0, 0, 0)], (0x40, 0x30))])
        k = bytearray(0xA4)
        struct.pack_into("<Ii", k, 0, 0, 0xFFFF)
        k[9], k[0xB], k[0x10], k[0x11], k[0x12], k[0x13], k[0x15] = 1, 8, 1, 1, 2, 1, 1
        struct.pack_into("<f", k, 0xC, 3)
        g["commands"] = g["commands"][:-1] + [(241, [bytes(k)], (0x90, 0x50, 0x60, 0xB0))]
        def wide(on, raw=None):   # noqa: E306
            p = ppp.Pax(raw or one([g]))
            pl = ppp.Player(p.effect(21), element=p.element(21))
            pl.widths = on
            f = [pl.frame() for _ in range(5)][4]
            return [round(math.hypot(*v[3:6]), 3) for v in (f[0][1][0], f[0][1][1], f[0][1][2], f[0][1][7])], [round(v[3], 3) for v in f[0][1][:3]]
        self.assertEqual(wide(False)[0], [0, 0, 0, 0], "as KH2 has it")
        self.assertEqual(wide(True)[0], [3, 1.5, 3, 0], "and it still ends in a point")
        self.assertEqual(wide(True)[1][0], -wide(True)[1][2], "the two sides")
        self.assertEqual(wide(True, self.ribbon()), wide(False, self.ribbon()), "one that moves: as it was")

    def test_how_a_ribbon_picture_is_laid(self):
        """0 along it, 1 along it from the far end, 2 / 3 the same down the picture (KH2 keeps 0.01 away from the edges)"""
        def laid(way):
            (_s, vs), = ppp.play(self.ribbon(_A0=way), 21)[4]
            return [round(vs[i][6], 3) for i in (0, 1, 7)], [round(vs[i][7], 3) for i in (0, 1, 7)]
        self.assertEqual(laid(0), ([0.01, 0.5, 0.99], [0.01, 0.01, 0.01]))
        self.assertEqual(laid(1), ([0.99, 0.5, 0.01], [0.01, 0.01, 0.01]))
        self.assertEqual(laid(2), ([0.01, 0.01, 0.01], [0.01, 0.5, 0.99]))
        self.assertEqual(laid(3), ([0.01, 0.01, 0.01], [0.99, 0.5, 0.01]))
        # with a length of its own (40 cm = the whole picture) the far end only says where it starts: it goes on from the near edge
        (_s, vs), = ppp.play(self.ribbon(_A0=3, _90=40.0), 21)[4]
        self.assertEqual([round(vs[i][7], 3) for i in (0, 1, 6, 7)], [0.99, 1.235, 0.255, 0.5])
        for at in ({"_A0": 4}, {"_9E": 4}):
            with self.assertRaises(ppp.Unsupported):
                ppp.play(self.ribbon(**at), 21)

    def test_a_ribbon_picture_that_starts_further_in(self):
        """key byte 0x9E (EXE): the strip begins 1 / 2 / 3 quarters into the picture, and ends that much later: past the edge the picture goes on"""
        def along(axis=6, corners=(0, 1, 7), **at):
            (_s, vs), = ppp.play(self.ribbon(**at), 21)[4]
            return [round(vs[i][axis], 3) for i in corners]
        self.assertEqual(along(_9E=1), [0.26, 0.75, 1.24])
        self.assertEqual(along(_9E=2), [0.51, 1.0, 1.49])
        self.assertEqual(along(_9E=3), [0.76, 1.25, 1.74])
        self.assertEqual(along(axis=7, _9E=2), [0.01, 0.01, 0.01], "across it nothing changes")
        self.assertEqual(along(_9C=1, _9E=2), [0.51, 0.75, 0.99], "a strip half as long: the second half")
        self.assertEqual(along(_9C=2, _9E=3), [0.76, 0.875, 0.99], "the last quarter")
        self.assertEqual(along(axis=7, _A0=3, _9E=2), [1.49, 1.0, 0.51], "down the picture from the far end")
        # with a length of its own (8 cm = the strip, a piece is 10): past the strip's end it starts at the strip's start again, not at the picture's
        self.assertEqual(along(corners=(0, 1, 6, 7), _9E=2, _90=8.0), [0.51, 1.735, 0.755, 1.98])

    def test_the_blend_that_only_darkens(self):
        state, _vs = ppp.play(one([sprite()], shapes=[shape(0, [(10, -1, (128,) * 4, 0x46)])]), 21)[0][0]
        self.assertEqual(state[3:7], (1, 1, 1, 6))                          # the picture x (1 - alpha), nothing added
        for number, want in ((0, (1, 1, 5, 6)), (1, (1, 1, 5, 2)), (2, (1, 3, 5, 2)), (3, (1, 3, 5, 2)), (4, (1, 1, 1, 6))):
            (state, _vs), = ppp.play(self.ribbon(_15=number), 21)[4]
            self.assertEqual(state[3:7], want, "a ribbon's blend %d" % number)

    def test_the_effect_flags(self):
        """pppRyjMngFlag: which layer the whole effect is drawn in, no drawing of its own; a pause or the camera's shift are not played"""
        def flags(*v):
            g = program([(202, [struct.pack("<I4B", 0, *v)], (0, 0))], end=STEP)
            return [len(f) for f in ppp.play(one([g, sprite()]), 21)[:4]]
        self.assertEqual(flags(0, 0, 3, 0), [1, 1, 1, 1])
        for v in ((1, 0, 0, 0), (0, 1, 0, 0)):
            with self.assertRaises(ppp.Unsupported):
                flags(*v)

    def without_the_owners_turn(self, place):
        g = sprite(place=place)
        g["commands"][4] = (114, [only(0)], (0x70, 0))
        return ppp.play(one([g], scale=(2, 2, 2), element=dict(place=(100, 0, 0), turn=(0, 0, math.pi / 2), scale=(1, 3, 1))), 21)

    def test_axes_without_the_owners_turn(self):
        """command 114, pppDrawMatrixNoRot (EXE): the axes are the camera's, the owner gives his place and his size, not his turn"""
        (state, vs), = self.without_the_owners_turn((0, 0, 0))[0]
        self.assertEqual((state[2], [round(x, 3) for x in vs[5][:6]]), (1 | ppp.CLAMP, [100, 0, 0, 2, 6, 0]))

    def test_lens_flares_are_named(self):
        for cid in (221, 224, 225):
            g = sprite()
            g["commands"].append((cid, [only(0, 0x14)], (0xA0, 0x40)))
            pl = ppp.Player(ppp.Pax(one([g])).effect(21))
            self.assertEqual((pl.unshown, len(pl.frame())), ([cid], 1))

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

    def test_a_blade_whose_row_has_no_size(self):
        """flag 0x10000 (a band between two bone points): neither the row's size nor its place moves the resting band"""
        def blade(size):
            g = program([(COLOR, [col(0, *[128 * 128] * 4)], (0x60, 0)), (200, [struct.pack("<Ii16x", 0, 3)], (0x60, 0))])
            raw = one([g], models=[model(3, [(100, 0, 0), (0, 100, 0), (0, 0, 0), (0, 0, 0)])], element=dict(flags=0x10001, scale=(size,) * 3, place=(0, -5, 0)))
            return ppp.play(raw, 21)
        self.assertEqual(blade(0), blade(1))
        (_s, vs), = blade(0)[1]                                              # a bound one waits one frame
        self.assertEqual((len(vs), {v[:6] for v in vs}, {v[13] for v in vs}), (6, {(0,) * 6}, {0}))

    def test_screen_passes_are_named(self):
        g = sprite()
        g["commands"].append((160, [only(0, 0x20)], (0xA0, 0)))
        p = ppp.Pax(one([g]))
        self.assertEqual(ppp.Player(p.effect(21)).unshown, [160])

    def test_a_model_that_shows_the_picture_before_is_named(self):
        """command 145, pppKeMdlDtt (EXE): it draws the picture of the frame before, and throws no dice"""
        g = sprite()
        plain = ppp.play(one([g]), 21)
        g["commands"].append((145, [only(0, 0x18)], (0xA0, 0x60, 0x70)))
        pl = ppp.Player(ppp.Pax(one([g])).effect(21))
        self.assertEqual((pl.unshown, pl.play()), ([145], plain))
        self.assertIn(145, ppp.SCREEN_COPY)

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

    def test_born_at_a_point_that_goes_on(self):
        """pppVertexApAt tells the new one the point's place in the list, pppVertexAttend keeps it on that point of its parent"""
        born = struct.pack("<IhBBB3x2i", 0, 5, 2, 9, 0, 1, 0x98)
        g = sprite(place=(0, 0, 0), extra=[(36, [v3(0, 10, 0, 0)], (0x40, 0x30))])
        g["commands"] = g["commands"][:-2] + [(178, [born], (0xA0, 0))]
        child = sprite(place=(50, 50, 50), start=0x7FFFFFFF)
        child["commands"].insert(1, (45, [struct.pack("<I2ih2x", 0xFFFFFFFF, 0, 0x40, 5)], (0x98, 0x40)))
        raw = one([g, child], models=[model(3, [(7, 0, 0), (0, 0, 5), (0, 0, 0), (0, 0, 0)])], point_lists=[points(5, 3, [1, 0])])
        pl = ppp.Player(ppp.Pax(raw).effect(21))
        out = [pl.frame() for _ in range(6)]
        at = [sorted({tuple(round(x, 3) for x in v[:3]) for _s, rows in f for v in rows.tolist()}) for f in out]
        self.assertEqual(at[2:], [[(20, 0, 5), (27, 0, 0)], [(20, 0, 5), (27, 0, 0)], [(30, 0, 5), (37, 0, 0)], [(30, 0, 5), (37, 0, 0)]])
        self.assertEqual(sorted(struct.unpack_from("<H", q.work, 0x98)[0] for q in pl.slots[1].run), [0, 1])

    def test_the_blend_that_takes_away_like_0x42(self):
        for blend in (0x41, 0x42):
            state, _vs = ppp.play(one([sprite()], shapes=[shape(0, [(10, -1, (128,) * 4, blend)])]), 21)[0][0]
            self.assertEqual(state[3:7], (1, 3, 5, 2))

    def test_a_loop_counts_its_points_from_the_start_again(self):
        """pppVertexApAt's place in the list and its wait go back to 0 with the loop"""
        born = struct.pack("<IhBBB3x2i", 0, 5, 1, 1, 0, 1, 0x98)
        g = sprite(loop=2 * STEP, pre=0)
        g["commands"].append((178, [born], (0xA0, 0)))
        raw = one([g, sprite(start=0x7FFFFFFF)], loops=1, models=[model(3, [(7, 0, 0), (0, 0, 5), (0, 0, 0), (0, 0, 0)])],
                  point_lists=[points(5, 3, [0, 1, 2, 3])])
        pl = ppp.Player(ppp.Pax(raw).effect(21))
        seen, order = set(), []
        for _ in range(14):
            pl.frame()
            for q in pl.slots[1].run:
                if id(q) not in seen:
                    seen.add(id(q)), order.append(struct.unpack_from("<H", q.work, 0x98)[0])
        self.assertEqual(order[:6], [0, 1, 0, 1, 0, 1])

    def test_the_point_of_a_turned_parent(self):
        """pppVertexAttend: the point goes through the parent's whole matrix, its turn too"""
        born = struct.pack("<IhBBB3x2i", 0, 5, 1, 9, 0, 1, 0x98)
        g = sprite(place=(1, 0, 0), extra=[(41, [i3(0, 0, 0, 0x4000)], (0x90, 0))])
        g["commands"] = g["commands"][:-3] + [(87, [only(0)], (0x40, 0x90, 0x50)), (178, [born], (0xA0, 0))]
        child = sprite(start=0x7FFFFFFF)
        child["commands"].insert(1, (45, [struct.pack("<I2ih2x", 0, 0, 0x40, 5)], (0x98, 0x40)))
        raw = one([g, child], models=[model(3, [(7, 0, 2), (0, 0, 0), (0, 0, 0), (0, 0, 0)])], point_lists=[points(5, 3, [0])])
        (_s, vs), = ppp.play(raw, 21)[2]
        self.assertEqual([round(x, 3) for x in vs[0][:3]], [1, 7, 2])

    def fountain_of_models(self, colour=(128, 128, 128, 128), turn=0, seed=9, **at):
        """a drop a step, straight up at 2 cm a step, gone after 3; each at its own axes. at = _<offset>: a float, a byte or an int in
        a tuple. turn = the particle's own, about z. The seed: its dice show both signs in the tests below"""
        k = bytearray(0x10C)
        struct.pack_into("<2i", k, 0, 0, 3)
        struct.pack_into("<4H", k, 0x1C, 8, 1, 1, 3)
        for o in (0x7C, 0x80, 0x84, 0xF4, 0xF8, 0xFC, 0xC8):
            struct.pack_into("<f", k, o, 1)
        struct.pack_into("<f", k, 0xDC, 2)
        struct.pack_into("<h", k, 0x108, -1)
        k[8], k[0x105] = 2, 1
        for o, v in at.items():
            struct.pack_into("<f" if isinstance(v, float) else "<i" if isinstance(v, tuple) else "<B", k, int(o[1:], 16), v[0] if isinstance(v, tuple) else v)
        g = sprite(place=(1, 0, 0), colour=colour)
        g["commands"] = g["commands"][:-3] + [(41, [i3(0, 0, 0, turn)], (0x90, 0)), (87, [only(0)], (0x40, 0x90, 0x50)),
                                              (208, [bytes(k)], (0x38, 0x60, 0x80))]
        raw = one([g], total=9 * STEP, models=[model(3, [(100, 0, 0), (0, 100, 0), (0, 0, 100), (0, 0, 0)])], point_lists=[points(5, 3, [0, 1])])
        return ppp.play(raw, 21, seed)

    @staticmethod
    def corners(frame):
        return [tuple(round(x, 3) for x in v[:3]) for _s, vs in frame for v in vs]

    def test_a_fountain_of_models(self):
        fr = self.fountain_of_models()
        self.assertEqual([sum(len(vs) for _s, vs in f) // 6 for f in fr[:10]], [0, 1, 1, 2, 2, 3, 3, 3, 3, 3])
        # its own axes: up = the way it flies, z = up x (1, 0, 0), x = z x up .. the model's z points back
        self.assertEqual(self.corners(fr[1])[:3], [(101, 0, 0), (1, 100, 0), (1, 0, -100)])
        self.assertEqual(sorted({c[1] for c in self.corners(fr[5])}), [0, 2, 4, 100, 102, 104])

    def test_a_fountain_of_models_turns_and_grows(self):
        turned = self.fountain_of_models(_58=(0x4000,), _dc=0.0)            # a quarter turn a step about x
        self.assertEqual(self.corners(turned[3])[:3], [(101, 0, 0), (1, 0, -100), (1, -100, 0)])
        grown = self.fountain_of_models(_88=0.5, _dc=0.0)                   # wider by half a step
        self.assertEqual(self.corners(grown[3])[0], (151, 0, 0))

    def test_a_fountain_of_models_fades_and_slides(self):
        fr = self.fountain_of_models(_25=2, _b0=0.25)
        (_s, vs), = fr[5]
        self.assertEqual([v[13] for v in vs[::6]], [0, 8224, 16320])     # 2 steps before its end it starts to go
        self.assertEqual([v[6] for v in vs[::6]], [0.0625, 0.03125, 0])        # as pppDrawMdlTs3's
        gone = self.fountain_of_models(colour=(128, 128, 128, 0))
        self.assertEqual(sum(len(vs) for _s, vs in gone[1]), 6)             # unlike a single model it is drawn without alpha too

    def test_a_picture_that_slides_without_end(self):
        """a slide past 32 bits: the PC's conversion gives its lowest number (DATA recording of W_EX010_A0 element 0: -512 pages)"""
        plain, far = self.fountain_of_models(), self.fountain_of_models(_b8=math.inf)
        # (the page is 4 high: -2^31 / (4 x 16) of 4096 to a page)
        self.assertEqual([v[7] - u[7] for u, v in zip(plain[1][0][1], far[1][0][1])], [-2 ** 31 / 64 / 4096] * 6)

    def one_model(self, steps, **at):
        """the only drop of a fountain that bears one, after so many steps: its first three corners, (100, 0, 0), (0, 100, 0) and
        (0, 0, 100) of the model, less the particle's place"""
        fr = self.fountain_of_models(**{"_1c": 1, "_22": 8, "_dc": 0.0, **at})
        (_s, vs), = fr[2 * steps + 1]
        self.assertEqual(len(vs), 6)
        return [(round(v[0] - 1, 2), round(v[1], 2), round(v[2], 2)) for v in vs[:3]], vs[0]

    @staticmethod
    def throws(n):
        """what the first drop's dice show: three for its way, four pairs for its tint (the first of a pair is not read), then the options"""
        r = ppp.Rand(9)
        return [float(r.unit()) for _ in range(11 + n)]

    def test_a_model_drop_speeds_up_and_brakes(self):
        up = lambda **at: [self.one_model(n, _dc=3.0, _e0=-1.0, **at)[0][0][1] for n in range(6)]  # noqa: E731
        self.assertEqual(up(), [0, 2, 3, 3, 3, 3])                          # at rest it stays
        self.assertEqual(up(_10b=1), [0, 2, 3, 3, 2, 0])                    # without the brake it comes back

    def test_a_model_drop_falls(self):
        """down is any way of any length: it is made 1 long"""
        x = [self.one_model(n, _d0=3.0, _e8=1.0, _ec=0.5)[0][0][0] for n in range(4)]
        self.assertEqual(x, [100, 101.5, 103.5, 106])

    def test_a_model_drop_fades_in(self):
        a = [self.one_model(n, _24=2)[1][13] for n in range(4)]
        self.assertEqual(a, [0, 8224, 16320, 16320])

    def test_a_model_drop_has_its_own_tint(self):
        u = self.throws(0)
        v = self.one_model(0, colour=(100, 100, 100, 60), _48=40, _4b=20)[1]
        red, alpha = 100 + int(u[4] * 80 - 20), 60 + int(u[10] * 40 - 10)
        self.assertEqual((v[10], v[13]), (round(red / 255 * 32767.5), round(alpha / 255 * 32767.5)))
        self.assertNotEqual((int(u[4] * 80), int(u[10] * 40)), (int(u[3] * 80), int(u[9] * 40)))

    def test_a_model_drop_turns_and_grows_ever_faster(self):
        y = [self.one_model(n, _64=(0x4000,))[0][1] for n in range(4)]     # its speed joins after the turn
        self.assertEqual(y, [(0, 100, 0), (0, 100, 0), (0, 0, -100), (0, 0, 100)])
        x = [self.one_model(n, _94=0.5)[0][0][0] for n in range(4)]
        self.assertEqual(x, [100, 100, 150, 250])

    def test_a_model_drop_without_axes_of_its_own(self):
        self.assertEqual(self.one_model(0, _105=0)[0], [(100, 0, 0), (0, 100, 0), (0, 0, 100)])

    def test_a_turned_particle_moves_the_drop_but_does_not_turn_it(self):
        self.assertEqual(self.one_model(1, turn=0x4000, _dc=2.0)[0], [(98, 0, 0), (-2, 100, 0), (-2, 0, -100)])

    def test_the_dice_for_a_model_drop_size(self):
        u, r = self.throws(6), (0.5, 0.25, 0.75)
        each = [a * b for a, b in zip(r, u[11:14])]
        flip = [-1 if x > 0.5 else 1 for x in u[14:17]]
        self.assertEqual(len(set(flip)), 2)                                 # or the test below would show nothing
        same, sign = [r[0] * u[11]] * 3, -1 if u[12] > 0.5 else 1
        for bits, steps, want in ((5, 0, each), (6, 0, [-x for x in each]), (7, 0, [x * s for x, s in zip(each, flip)]), (0x25, 0, same),
                                  (0x26, 0, [-x for x in same]), (0x27, 0, [x * sign for x in same]), (1, 1, [0] * 3), (9, 0, [0] * 3),
                                  (9, 1, each), (0x11, 1, [0] * 3), (0x11, 2, each)):
            c = self.one_model(steps, _102=bits, _a0=r[0], _a4=r[1], _a8=r[2])[0]
            for got, w in zip((c[0][0], c[1][1], -c[2][2]), want):
                self.assertAlmostEqual(got, 100 + 100 * w, 1, (hex(bits), steps))

    def test_the_dice_for_a_model_drop_turn(self):
        u, wide = self.throws(6), 0x2000
        each = [int(wide * x) for x in u[11:14]]
        flip = [-1 if x > 0.5 else 1 for x in u[14:17]]
        deg = lambda a: a * 2 * math.pi / 65536  # noqa: E731
        for axis in range(3):
            only_it = {"_%x" % (0x70 + 4 * axis): (wide,)}
            for bits, steps, want in ((5, 0, each[axis]), (6, 0, -each[axis]), (7, 0, each[axis] * flip[axis]), (9, 0, 0), (9, 1, each[axis]),
                                      (0x11, 1, 0), (0x11, 2, each[axis])):
                c = self.one_model(steps, _103=bits, **only_it)[0]
                # the turned axis' neighbour goes towards the next one; the drop's z points back
                got = {0: (c[1][1], -c[1][2]), 1: (-c[2][2], c[2][0]), 2: (c[0][0], c[0][1])}[axis]
                for g, w in zip(got, (100 * math.cos(deg(want)), 100 * math.sin(deg(want)))):
                    self.assertAlmostEqual(g, w, 1, (axis, hex(bits), steps))
        one_ = int(wide * u[11])                                            # 0x20: one throw, the first range, one sign
        c = self.one_model(0, _103=0x26, _70=(wide,))[0]
        a = -deg(one_)
        m = np.eye(3)
        for i, j in ((0, 1), (2, 0), (1, 2)):                              # z first, then y, then x
            t = np.eye(3)
            t[i, i] = t[j, j] = math.cos(a)
            t[i, j], t[j, i] = -math.sin(a), math.sin(a)
            m = t @ m
        for got, w in zip(c, (np.diag([100, 100, -100]) @ m).T):
            for g, x in zip(got, w):
                self.assertAlmostEqual(g, x, 1)

    def test_the_dice_for_a_model_drop_speed(self):
        u = self.throws(1)
        self.assertAlmostEqual(self.one_model(1, _dc=2.0, _e4=1.5)[0][0][1], 2 + 3 * u[11] - 1.5, 2)

    def test_the_dice_for_a_model_drop_slide(self):
        u, across, down = self.throws(2), 100.0, 50.0
        for how, a, b in ((0, 1, 1), (1, u[11], 1), (2, 1, u[11]), (3, u[11], u[11]), (4, u[11], u[12])):
            v = self.one_model(0, _104=how, _ac=across, _b8=down)[1]
            self.assertAlmostEqual(v[6], across * a * 65536 / 128 / 4096, 3, how)       # an 8 x 4 page
            self.assertAlmostEqual(v[7], down * b * 65536 / 64 / 4096, 3, how)
        v = [self.one_model(n, _b0=1.0, _b4=0.5, _bc=0.5, _c0=0.25)[1][6:8] for n in range(3)]
        self.assertEqual([tuple(round(x * 8, 3) for x in t) for t in v], [(0, 0), (1, 1), (2.5, 2.5)])

    def test_a_fountain_of_models_says_what_it_cannot(self):
        for at in ({"_26": 9}, {"_26": 10}, {"_09": 1}, {"_106": 1, "_26": 1}):
            with self.assertRaises(ppp.Unsupported):
                self.fountain_of_models(**at)

    def test_a_model_drop_has_a_colour_that_moves(self):
        """key byte 0x101 (EXE: 32 bytes a drop; EXE its speed from +0x28, EXE the speed-up from +0x38, EXE drawn on top)"""
        at = {"colour": (100, 100, 100, 60), "_101": 1, "_28": 10.0, "_34": -4.0, "_38": 5.0}
        see = lambda n, **more: self.one_model(n, **at, **more)[1]  # noqa: E731
        red = alpha = lambda x: round(x / 255 * 32767.5)  # noqa: E731
        self.assertEqual([see(n)[10] for n in range(4)], [red(100 + x) for x in (0, 10, 25, 45)])
        self.assertEqual([see(n)[13] for n in range(4)], [alpha(60 - 4 * n) for n in range(4)])

    def test_models_that_stand_and_turn_to_the_camera(self):
        """an odd source kind: the axes are the upright camera's, the place is the owner's (EXE)"""
        for kind in (1, 5, 7):
            plain, stands = (self.fountain_of_models(_26=k, _105=0)[1] for k in (kind - 1, kind))
            (_s, a), (_t, b) = plain[0], stands[0]
            self.assertEqual((_s[2] & 4, _t[2] & 4), (0, 4), kind)
            self.assertEqual([[round(x, 2) for x in v[3:6]] for v in b[:3]], [[100, 0, 0], [0, 100, 0], [0, 0, 100]])
            self.assertEqual([round(x, 2) for x in b[0][:3]], [1, 0, 0], "the point is the drop's own")

    def test_a_fountain_of_models_nearer_in_depth(self):
        """key byte 0xD: a second matrix for the depth alone, shifted along the view (EXE, the same slot of EXE as
        commands 124 / 125 fill), z at +0x18. The picture and the dice stay"""
        plain, near = (self.fountain_of_models(_0d=on, _18=-80.0) for on in (0, 1))
        self.assertEqual({v[9] for f in plain for _s, vs in f for v in vs}, {0})
        self.assertEqual({v[9] for f in near for _s, vs in f for v in vs}, {-80})
        self.assertEqual([[(s, [v[:9] + v[10:] for v in vs]) for s, vs in f] for f in near], [[(s, [v[:9] + v[10:] for v in vs]) for s, vs in f] for f in plain])

    def test_a_fountain_of_models_left_behind(self):
        """key byte 0x106: each drop keeps the owner's matrix of its birth (EXE): its corners say how long ago that
        was. Our owner stands still, so nothing else changes"""
        plain, kept = self.fountain_of_models(), self.fountain_of_models(_106=1)
        self.assertEqual({v[8] for f in plain for _s, vs in f for v in vs}, {0})
        self.assertEqual([[v[8] for _s, vs in f for v in vs[::6]] for f in kept[:9]], [[], [0], [1], [2, 0], [3, 1], [4, 2, 0], [5, 3, 1], [4, 2, 0], [5, 3, 1]])
        self.assertEqual([self.corners(f) for f in kept], [self.corners(f) for f in plain])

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


BAKE, BAKE_PS2 = os.environ.get("GMODSORA_BAKE") or "", os.environ.get("GMODSORA_BAKE_PS2") or ""
ROXAS = os.path.join(BAKE_PS2 + ".work", "kh2", "kh2_fifth", "original", "obj", "B_EX390.a.us")


@unittest.skipUnless(BAKE_PS2 and os.path.isfile(ROXAS), "no disc files of Roxas (GMODSORA_BAKE_PS2 = a PS2 bake with its .work next to it)")
class RealRoxas(unittest.TestCase):
    """his own effect file from the disc; the numbers are DATA of that file played by the EXE's rules"""

    @classmethod
    def setUpClass(cls):
        with open(ROXAS, "rb") as f:
            cls.raw = f.read()
        cls.pax = ppp.Pax(cls.raw)

    def length(self, ident, let_go=60, most=1200):
        pl, n, drawn = ppp.Player(self.pax.effect(ident), element=self.pax.element(ident)), 0, 0
        while n < most:
            f = pl.frame()
            if f is None:
                break
            drawn += sum(len(rows) for _s, rows in f)
            n += 1
            if pl.fx.flags & 1 and n == let_go:
                pl.loop_end()
        return n - let_go if pl.fx.flags & 1 else n, drawn

    def test_the_lifetime_commands(self):
        """how long they live on after loop_end, GFR; the PC recording's numbers (played with the PAX row, as paxlife.py does)"""
        for ident, tail in ((14, 70), (17, 70), (21, 327), (39, 14)):
            with self.subTest(element=ident):
                n, drawn = self.length(ident)
                self.assertEqual(n, tail)
                self.assertTrue(drawn)

    def test_against_the_pc_recording(self):
        """tools/ppp_compare.py's own check at its thresholds. GMODSORA_FXREC = a PC recording (kh2_fx.bin) that has his elements;
        without it the one of the GMODSORA_BAKE bake"""
        rec = os.environ.get("GMODSORA_FXREC") or os.path.join(BAKE, "fx", "kh2_fx.bin")
        if not os.path.isfile(rec):
            self.skipTest("no PC recording (GMODSORA_FXREC)")
        sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools")))
        try:
            ppp_compare = importlib.import_module("ppp_compare")
        except ImportError:
            self.skipTest("tools/ppp_compare.py is not in the public copy")
        ppp_compare.start(rec, os.path.join(BAKE_PS2 + ".work", "kh2"))
        have = [n for n in ppp_compare.G["rec"].effects if n.startswith("bex390.")]
        if not have:
            self.skipTest("this recording has none of his elements")
        for ident in (14, 17, 18, 19, 21, 36, 37, 39, 40, 43, 59, 80):
            for name in ("bex390.%d" % ident, "bex390.%d~60" % ident):
                if name in have or "~" not in name:
                    with self.subTest(name):
                        _n, verdict, d = ppp_compare.one((name, "obj/B_EX390.a.us", ident, 60 if "~" in name else None, 0))
                        self.assertEqual(verdict, "AGES" if ident == 39 else "PASS", d)   # (39, the orb: the recording lost half its tail's ages)

    def test_the_looks(self):
        for ident in (*range(24, 37), 37, 43, 59, 80):
            with self.subTest(element=ident):
                n, drawn = self.length(ident)
                self.assertTrue(0 < n < 1140 and drawn, (n, drawn))

    def test_the_pillar_ring(self):
        """24..35: twelve copies 30 degrees apart, all standing at (0, -251, -20) cm (DATA)"""
        turns = []
        for ident in range(24, 36):
            v = struct.unpack_from("<9f", self.pax.element(ident), 0x1C)
            self.assertEqual([round(x) for x in v[:3]], [0, -251, -20])
            turns.append(round(math.degrees(v[4])) % 360)
        self.assertEqual(sorted(turns), list(range(0, 360, 30)))

    def test_what_is_left(self):
        """nothing: 18 and 40 (what his hits show) were the last, fountains of models that ask for lights"""
        left = []
        for ident in sorted(self.pax.elements):
            try:
                self.length(ident, most=400)
            except ppp.Unsupported:
                left.append(ident)
        self.assertEqual(left, [])


SEPHIROTH = os.path.join(BAKE_PS2 + ".work", "kh2", "kh2_fifth", "original", "obj", "N_HB630.a.us")


@unittest.skipUnless(BAKE_PS2 and os.path.isfile(SEPHIROTH), "no effect file of Sephiroth (GMODSORA_BAKE_PS2 = a bake with its .work next to it)")
class RealSephiroth(unittest.TestCase):
    """his own effect file (disc = PC, byte for byte); DATA of that file played by the EXE's rules"""
    NEW = (19, 20, 35, 36, 39, 40, 42, 48, 50, 58, 59, 60, 61, 62, 63)
    LOOPS = [0, 2] + list(range(23, 34)) + [35, 36, 50]

    @classmethod
    def setUpClass(cls):
        from boss import paxlife
        with open(SEPHIROTH, "rb") as f:
            cls.raw = f.read()
        cls.pax, cls.life = ppp.Pax(cls.raw), paxlife.elements(cls.raw)

    def test_all_of_them_play(self):
        self.assertEqual(([i for i, r in self.life.items() if r["ps2_missing"]], len(self.life)), ([], 64))
        self.assertEqual([i for i, r in self.life.items() if r["loop"]], self.LOOPS)

    def test_each_to_its_own_length(self):
        """one that does not loop lasts as long as its file says; a loop, let go, ends by itself"""
        for ident in self.NEW:
            with self.subTest(element=ident), np.errstate(all="ignore"):
                row = self.life[ident]
                pl, n, drawn = ppp.Player(self.pax.effect(ident), element=self.pax.element(ident)), 0, 0
                while n < 1200:
                    if row["loop"] and n == 60:
                        pl.loop_end()
                    f = pl.frame()
                    if f is None:
                        break
                    drawn += sum(len(rows) for _s, rows in f)
                    n += 1
                self.assertEqual(n, 60 + row["tail"] if row["loop"] else row["total"] + row["delay"])
                self.assertTrue(drawn)



ORG4 = os.environ.get("GMODSORA_KH2_OBJ") or os.path.join(BAKE_PS2 + ".work", "kh2", "kh2_fifth", "original", "obj")


class RealOrg4(unittest.TestCase):
    """Data Saix, Xaldin, Xigbar: the elements that needed command 92 or a ribbon picture that starts further in. GMODSORA_KH2_OBJ = a folder with
    their effect files (.a.us of the PC, .a.fm of the disc: the same effects); without it those of the GMODSORA_BAKE_PS2 bake"""
    # {file: (its elements, {the new ones: how many GFR it lasts})}
    WANT = {"B_EX160_LV99": (26, {22: 130}), "B_EX130_LV99": (143, {135: 351}), "B_EX140_LV99": (77, {83: 52, 84: 52, 85: 52})}

    def test_the_last_ones_play(self):
        seen = 0
        for name, (count, new) in self.WANT.items():
            path = next((p for p in (os.path.join(ORG4, name + e) for e in (".a.us", ".a.fm")) if os.path.isfile(p)), None)
            if not path:
                continue
            seen += 1
            with open(path, "rb") as f:
                pax = ppp.Pax(f.read())
            self.assertEqual(len(pax.elements), count, name)
            for ident in sorted(pax.elements):
                with self.subTest(name, element=ident), np.errstate(all="ignore"):
                    pl = ppp.Player(pax.effect(ident), element=pax.element(ident))      # raises Unsupported for a command it does not know
                    n, drawn = 0, 0
                    while ident in new and n < 600:
                        f = pl.frame()
                        if f is None:
                            break
                        drawn += sum(len(rows) for _s, rows in f)
                        n += 1
                    if ident in new:
                        self.assertTrue(drawn)
                        self.assertEqual(n, new[ident])
        if not seen:
            self.skipTest("no effect files of the four (GMODSORA_KH2_OBJ)")


if __name__ == "__main__":
    unittest.main()
