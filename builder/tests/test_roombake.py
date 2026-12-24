"""Data Axel's room: builder/arena/roombake.py (layers, the parts of pictures, glow), its place beside Roxas' glass (glassbake.bake) and in
gen/arena.lua (builder/gmod/arenadata.py). A made-up room file only.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_roombake.py
With the player's own files (never in git): GMODSORA_GLASS_KH2 = an extract with kh2_fifth/original/map/tt20.map (+ its remastered pictures);
GMODSORA_GLASS_PS2 = the same from the disc.
"""
import json
import os
import re
import struct
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, HERE)
import glassfix as gf  # noqa: E402
from PIL import Image  # noqa: E402
from arena import dxt, glassbake, kh2map, roombake  # noqa: E402
from gmod import arenadata  # noqa: E402

FLAG = 0x4001
CORNERS = [(128, 64, 32, 128), (64, 128, 32, 128), (32, 64, 128, 128), (144, 144, 144, 128)]   # x-z-, x+z-, x-z+, x+z+
roombake.WHOLE = 390.0                                                 # cm: the made-up floor is a square of 800
HALF_ROUND = 3 | 3 << 2 | 127 << 4 | 0 << 14 | 63 << 24 | 0 << 34      # goes round in 128 x 64 pixels from 0, 0 on
STOPS = 2 | 2 << 2 | 0 << 4 | 127 << 14 | 0 << 24 | 127 << 34           # stops at its edges
LOWER = 2 | 2 << 2 | 0 << 4 | 127 << 14 | 64 << 24 | 127 << 34         # stops at its lower half


def plain(*c):
    return np.full((gf.SIZE, gf.SIZE, len(c)), c, np.uint8)


def pictures():
    """0 the floor's, 1 a line (its lower half is another's), 2 the ceiling's and the walls', 3 a grid with holes in its lower half, 4 a soft light"""
    line, grid = plain(0, 200, 100), plain(200, 0, 0, 255)
    line[16:48] = (0, 40, 80)
    line[64:] = (250, 0, 0)
    grid[64:] = (60, 60, 90, 255)
    grid[80:112, 32:96] = (9, 9, 9, 0)
    return [plain(100, 100, 100), line, plain(40, 60, 90), grid, plain(0, 220, 120, 64)]


def quad(x0, z0, x1, z1, y, colours=((128,) * 4,) * 4, uv=(0, 0, 1, 1)):
    a, b, c, d = uv
    return gf.packet([(a, b, 0, 0x10), (c, b, 1, 0x10), (a, d, 2, 0x20), (c, d, 3, 0x30)], [(x0, y, z0), (x1, y, z0), (x0, y, z1), (x1, y, z1)], list(colours))


def wall(z):
    return gf.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], [(-500, 1000, z), (500, 1000, z), (-500, 0, z), (500, 0, z)],
                     [(64, 64, 64, 128)] * 4)


def rows(floor_y=0.0, floor=True):
    light = FLAG | 0x140 | 1 << 1                                      # added light, see-through, moves
    return [(4, light, quad(-300, -300, 300, 300, 0.2, ((128, 128, 128, 127),) * 4)),
            (3, FLAG & ~0x7C00 | 17 << 10, quad(-200, -200, 200, 200, 980.0, uv=(0, .5, 1, 1))),
            *([(0, FLAG, quad(-400, -400, 400, 400, floor_y, CORNERS))] if floor else []),
            (1, FLAG | 1 << 1, quad(-100, -100, 100, 100, 0.0, uv=(0, -.25, 1, .25))),
            (0, FLAG, quad(700, 700, 900, 900, 0.0)),                  # farther than 830 cm
            (2, FLAG, quad(-900, -900, 900, 900, 1000.0)),
            (2, FLAG, wall(800)), (2, FLAG, wall(-800))]


def fan_model(kind=3):
    """an object's model: one bone, one piece, a flat square of 200 cm in KH2's object axes (x right, y down)"""
    vif = quad(-100, -100, 100, 100, 0.5, ((64, 64, 64, 128),) * 4)[8:]
    return bytes(0x90) + struct.pack("<4I2H3I", kind, 0, 0, 0, 1, 1, 0, 0, 1) + struct.pack("<8I", 0, 0, 4, 0, 0x40, 0, 0, 0) \
        + struct.pack("<4I", 3 << 28 | len(vif) // 16, 0x50, 0, 0) + vif


def fan_motion(channel=4, turn=3.0, gfr=120.0):
    head = struct.pack("<I", 0).ljust(0x30, b"\0") + struct.pack("<2I", 0x60, 1)
    head = head.ljust(0x40, b"\0") + struct.pack("<3I", 0x68, 0x78, 0x80)
    return bytes(0x90) + head.ljust(0x60, b"\0") + struct.pack("<HBBH2x", 0, channel, 2, 0) + struct.pack("<8H", 2, 0, 0, 0, 2 | 1 << 2, 1, 0, 0) \
        + struct.pack("<4f", 0, gfr, 0, turn)


def fan_places(*at, turned=0.0):
    rows_ = b"".join(struct.pack("<9f3i", *p, 0, turned, 0, 1, 1, 1, 0, 0, i).ljust(104, b"\0") for i, p in enumerate(at))
    return struct.pack("<2I", 8, len(rows_)) + rows_


PLACES = ((10.0, -1040.0, 5.0), (-600.0, -1040.0, 5.0))


def room(fan=None, **kw):
    """fan: other parts for the fans, {} = as they are, None = the file has none"""
    junk = struct.pack("<4sIIff", b"UVSC", 12, 861155619, 1e-7, 1e-6)
    own = [(4, b"MAP", gf.model(rows(**kw))), (7, b"MAP", gf.tim(pictures(), [(0.0, 0.005)], {1: HALF_ROUND, 3: LOWER, 4: STOPS}, junk))]
    if fan is None:
        return gf.bar(own)
    blade = plain(70, 80, 90, 0)
    blade[:64] = (70, 80, 90, 255)
    p = dict({"model": fan_model(), "motions": [fan_motion(), fan_motion()], "places": fan_places(*PLACES)}, **fan)
    return gf.bar(own + [(21, b"out", p["places"]), (4, b"BOB", p["model"]), (7, b"BOB", gf.tim([blade])),
                         (30, b"BOB", gf.bar([(9, b"tt_2", m) for m in p["motions"]]))])


def extract(root, data=None, hd=False):
    p = os.path.join(root, *roombake.MAP.split("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(room() if data is None else data)
    if hd:                                                             # the PC's files: only the part that is used, twice as large, a little lighter
        d = os.path.join(root, *(roombake.HD % 0).split("/")[:-1])
        os.makedirs(d, exist_ok=True)
        for k, a in enumerate(pictures()):
            a = a[{1: slice(0, 64), 3: slice(64, 128)}.get(k, slice(None))].copy()
            a[..., :3] = np.minimum(a[..., :3].astype(int) + 5, 255)
            a = np.dstack([a, np.full(a.shape[:2], 255, np.uint8)]) if a.shape[2] == 3 else a
            Image.fromarray(np.repeat(np.repeat(a, 2, 0), 2, 1)).save(os.path.join(d, "-%d.dds" % k))
    return root


def both(root, axel=True, roxas=True, ps2=True, axel_data=None, roxas_data=None):
    """glassbake.bake with the made-up rooms -> (result, folder, lines)"""
    kh2, out, lines = os.path.join(root, "kh2"), os.path.join(root, "bake", "arena"), []
    if roxas:
        gf.extract(kh2, hd=None if ps2 else gf.hd_images(), data=roxas_data)
    if axel:
        extract(kh2, axel_data, not ps2)
    with mock.patch.multiple(glassbake, PIECES=4, RADIUS=141.4, SIDE={"pc": 512, "ps2": 256}, changed=lambda *_: []):
        r = glassbake.bake(kh2, out, ps2=ps2, log=lines.append)
    return r, out, lines


def entries(out):
    with open(os.path.join(out, "arena.json"), encoding="utf-8") as f:
        return json.load(f)


class Temp(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.root = t.name


class Reader(unittest.TestCase):
    def test_a_number_over_31_is_no_movement(self):
        self.assertEqual(sorted(kh2map.scrolls(roombake._part(room(), 7))), [0])

    def test_the_part_of_a_picture_that_is_used(self):
        a = kh2map.areas(roombake._part(room(), 7))
        self.assertEqual([tuple(map(tuple, x)) for x in (a[0], a[1], a[3])], [
            ((0, 0), (1, 1), (True, True)), ((0, 0), (1, .5), (True, True)), ((0, .5), (1, .5), (False, False))])

    def test_a_part_outside_its_picture(self):
        with self.assertRaises(ValueError):
            kh2map.areas(gf.tim(pictures(), clamps={0: 2 | 100 << 4 | 300 << 14}))


class Layers(unittest.TestCase):
    def setUp(self):
        self.l = roombake.layers(room())

    def rows(self, i):
        return np.array(self.l[i]["tris"], float).reshape(-1, 9)

    def test_kh2s_order_and_only_floor_and_ceiling(self):
        self.assertEqual([(l["pic"], l["solid"], l["add"], l["high"]) for l in self.l],
                         [(0, True, False, False), (1, True, False, False), (2, True, False, True), (3, True, False, True), (4, False, True, False)])
        self.assertEqual([len(l["tris"]) // 27 for l in self.l], [2] * 5)   # no wall, nothing from beyond 830 cm

    def test_a_piece_that_begins_inside_the_flames_and_ends_far_out(self):
        near = np.array([[[700, 0, 0], [900, 0, 0], [900, 0, 200]], [[760, 0, 0], [900, 0, 0], [900, 0, 200]], [[900, 0, -900], [900, 0, 900], [800, 0, 700]],
                         [[-900, 0, 700], [900, 0, 700], [0, 0, 1500]]], float)
        self.assertEqual(roombake._takes(near)[0].tolist(), [True, False, False, True])   # (the last one by its side, not by a corner)

    def test_coloured_corners(self):
        got = {(r[0], r[2]): tuple(r[5:]) for r in self.rows(0)}
        self.assertEqual(got, {(-400, -400): (128, 64, 32, 255), (400, -400): (64, 128, 32, 255), (-400, 400): (32, 64, 128, 255), (400, 400): (144, 144, 144, 255)})
        self.assertEqual(set(self.rows(4)[:, 8]), {253})                    # 127 of 128

    def test_places_and_movement_are_the_parts(self):
        self.assertEqual((set(self.rows(1)[:, 4]), self.l[1]["v"]), ({-.5, .5}, .005))   # half of the picture goes round
        self.assertEqual((set(self.rows(3)[:, 4]), self.l[4]["v"]), ({0, 1}, 0))    # what stops at its edge stays

    def test_what_is_not_his_room(self):
        for bad in (b"BAR\x01", room()[:3000]):
            with self.assertRaises((ValueError, struct.error, IndexError, KeyError)):
                roombake.layers(bad)

    def test_a_floor_that_is_missing_raised_or_too_small(self):
        for kw in ({"floor_y": 30.0}, {"floor": False}):
            with self.assertRaisesRegex(ValueError, "floor has holes"):
                roombake.layers(room(**kw))
            with tempfile.TemporaryDirectory() as t, self.assertRaisesRegex(ValueError, "floor has holes"):
                roombake.bake(extract(t, room(**kw)), t, True)
        with mock.patch.object(roombake, "WHOLE", 450.0), self.assertRaisesRegex(ValueError, "floor has holes"):
            roombake.layers(room())

    def test_the_pcs_file_numbers(self):
        self.assertEqual([roombake.hd(k) for k in (0, 5, 6, 15, 16, 21, 22, 37)], [0, 5, 7, 16, 18, 23, 25, 40])


class Bake(Temp):
    def bake(self, ps2):
        out = os.path.join(self.root, "o")
        os.makedirs(out)
        return roombake.bake(extract(self.root, hd=not ps2), out, ps2), lambda p: np.asarray(Image.open(os.path.join(out, p["pic"])))

    def test_pictures_hold_only_their_part(self):
        for ps2, size, line in ((True, (64, 128), 200), (False, (128, 256), 205)):
            with self.subTest(ps2=ps2), tempfile.TemporaryDirectory() as self.root:
                e, im = self.bake(ps2)
                self.assertEqual((e["source"], e["r"]), ("ps2" if ps2 else "pc", 830))
                self.assertEqual((im(e["pics"][1]).shape[:2], im(e["pics"][3]).shape[:2]), (size, size))
                self.assertEqual((int(im(e["pics"][1])[..., 1].max()), int(im(e["pics"][1])[..., 0].max()) < 9), (line, True))
                self.assertEqual([p["cut"] for p in e["pics"]], [False, False, False, True, False, False])
                self.assertEqual([p["turn"][1] for p in e["pics"]], [True, True, True, False, False, False])

    def test_the_glow_and_the_colour_behind(self):
        e, im = self.bake(True)
        self.assertEqual([l["high"] for l in e["layers"]], [False, False, True, True, False, False])
        floor = e["layers"][-1]
        self.assertEqual((floor["add"], floor["solid"], len(floor["tris"]) // 27), (True, False, 4))
        rows = np.array(floor["tris"], float).reshape(-1, 9)
        np.testing.assert_allclose(rows[:, 3], (rows[:, 0] + 400) / 800, atol=1e-4)
        self.assertEqual(set(map(tuple, rows[:, 5:])), {(128, 128, 128, 255)})
        g = im(e["pics"][floor["pic"]]).astype(int)
        s = g.shape[0]
        self.assertGreater(g[s // 2, s // 2, 1], g[s // 2, s // 4, 1])      # the lines shine most
        self.assertEqual(g[s // 2, s // 16].tolist(), [0, 0, 0])             # what is not bright does not shine
        x = g[s // 2, s // 2].astype(float)                                  # it keeps its colour: only the brightness decides, not each of red, green, blue
        self.assertAlmostEqual(x[2] / x[1], .5, delta=.12)
        self.assertGreater(x[1], 30)
        self.assertEqual(e["back"], [20, 30, 45])


class Fans(Temp):
    def bake(self, fan, ps2=True, hd=None):
        out, lines = os.path.join(self.root, "o"), []
        os.makedirs(out, exist_ok=True)
        extract(self.root, room(fan), not ps2)
        if hd is not None:
            hd.save(os.path.join(self.root, *(roombake.HD % 5).split("/")))
        return roombake.bake(self.root, out, ps2, lines.append), out, lines

    def test_model_places_and_speed(self):
        f = roombake.fans(room({}))
        t = np.array(f["tris"], float).reshape(-1, 9)
        self.assertEqual((len(t), sorted(set(t[:, 0])), sorted(set(t[:, 1])), set(t[:, 5])), (6, [-100, 100], [-.5], {64}))
        corner = {(x, z): (u, v) for x, _, z, u, v, *_ in t.tolist()}
        self.assertEqual(corner[100, -100], (0, 0))                       # an object's x is right, the room's is left
        self.assertEqual(f["at"], [[-10, 1040, 5], [600, 1040, 5]])      # its y is down
        self.assertAlmostEqual(f["turn"], 3 / 120, 6)

    def test_in_the_entry_ps2_and_pc(self):
        for ps2, side in ((True, 128), (False, 256)):
            e, out, lines = self.bake({}, ps2, None if ps2 else Image.fromarray(np.repeat(np.repeat(plain(70, 80, 90, 0), 2, 0), 2, 1)))
            p = e["pics"][e["fans"]["pic"]]
            self.assertEqual((p["cut"], Image.open(os.path.join(out, p["pic"])).size, lines), (True, (side, side), []))
            self.assertEqual(len(e["layers"]), 6)

    def test_a_failure_costs_only_the_fans(self):
        for fan in (None, {"model": fan_model(2)}, {"model": b"x"}, {"motions": [fan_motion(channel=3)] * 2}, {"motions": [fan_motion(), fan_motion(turn=5.0)]},
                    {"motions": [fan_motion()]}, {"motions": [fan_motion(gfr=0.0)] * 2}, {"places": fan_places()}, {"places": fan_places(*PLACES, turned=1.0)}):
            e, _, lines = self.bake(fan)
            self.assertEqual(("fans" in e, len(e["layers"]), len(lines)), (False, 6, 1))
            self.assertIn("without its fans", lines[0])
        e, _, lines = self.bake({}, False)                                  # (no PC picture of them)
        self.assertEqual(("fans" in e, len(lines)), (False, 1))

    def test_the_games_files(self):
        both(self.root, axel_data=room({}))
        out, lines = os.path.join(self.root, "addon"), []
        arena, gen, d = os.path.join(self.root, "bake"), os.path.join(out, *arenadata.GEN), os.path.join(out, *arenadata.MATS)
        arenadata.build(arena, out, log=lines.append)
        with open(gen, encoding="ascii") as f:
            self.assertTrue(re.search(r'fans=\{at=\{\{-10,1040,5\},\{600,1040,5\}\},mat="kh2sora/arena/kh2_axel_6_cut",tris=\{', f.read()))
        self.assertTrue(os.path.isfile(os.path.join(d, "kh2_axel_6_cut.vmt")) and os.path.isfile(os.path.join(d, "kh2_axel_6.vtf")))
        p = os.path.join(arena, "arena", "axel_fan.png")
        with open(p, "rb") as f:
            whole = f.read()
        for bad in (b"no picture", whole[:len(whole) // 2], None):            # broken, cut off, gone
            os.remove(p)
            if bad is not None:
                with open(p, "wb") as f:
                    f.write(bad)
            lines.clear()
            self.assertEqual(arenadata.build(arena, out, log=lines.append), "ok")
            with open(gen, encoding="ascii") as f:
                text = f.read()
            self.assertEqual(("axel={" in text, "roxas={" in text, "fans=" in text, sum("without its fans" in x for x in lines)), (True, True, False, 1))
            self.assertFalse([n for n in os.listdir(d) if n.startswith("kh2_axel_6")])
            self.assertTrue(os.path.isfile(os.path.join(d, "kh2_axel_5_add.vmt")))

    def test_a_held_file_does_not_stop_the_clearing(self):
        both(self.root)
        os.remove(os.path.join(self.root, "bake", "arena", "axel_1.png"))
        lines, real = [], os.remove

        def held(p):
            if "kh2_axel" in str(p):
                raise PermissionError("in use")
            real(p)
        with mock.patch.object(arenadata.os, "remove", held):
            self.assertEqual(arenadata.build(os.path.join(self.root, "bake"), os.path.join(self.root, "addon"), log=lines.append), "ok")
        self.assertTrue(any("WARNING arena" in x and "Axel" in x for x in lines))


class BesideRoxas(Temp):
    def test_both(self):
        r, out, lines = both(self.root)
        self.assertEqual((r, sorted(entries(out))), ("ps2", ["axel", "roxas", "v"]))
        self.assertEqual([x for x in lines if x.startswith(glassbake.TELL)], [])
        self.assertEqual([x for x in os.listdir(out) if os.path.isdir(os.path.join(out, x))], [])

    def test_the_pcs(self):
        r, out, _ = both(self.root, ps2=False)
        self.assertEqual((r, entries(out)["axel"]["source"]), ("pc", "pc"))

    def test_each_costs_only_itself(self):
        for kw, there, name in (({"axel": False}, "roxas", "Axel"), ({"axel_data": b"BAR\x01"}, "roxas", "Axel"), ({"roxas": False}, "axel", "Roxas"),
                                ({"roxas_data": gf.room()[:5000]}, "axel", "Roxas")):
            with self.subTest(kw=list(kw)), tempfile.TemporaryDirectory() as root:
                r, out, lines = both(root, **kw)
                told = [x for x in lines if x.startswith(glassbake.TELL)]
                self.assertEqual((r, sorted(entries(out))), ("ps2", sorted([there, "v"])))
                self.assertEqual((len(told), "against %s takes place on the normal map" % name in told[0]), (1, True))
                self.assertTrue(all(n == "arena.json" or n.startswith(there) for n in os.listdir(out)))

    def test_roxas_is_the_same_with_and_without_him(self):
        got = []
        for axel in (True, False):
            with tempfile.TemporaryDirectory() as root:
                _, out, _ = both(root, axel=axel)
                pics = {}
                for n in os.listdir(out):
                    if n.startswith("roxas"):
                        with open(os.path.join(out, n), "rb") as f:
                            pics[n] = f.read()
                got.append((entries(out)["roxas"], pics))
        self.assertEqual(got[0], got[1])
        self.assertGreater(len(got[0][1]), 3)

    def test_a_picture_that_cannot_be_moved_costs_only_its_room(self):
        real = os.replace

        def stuck(a, b):
            if "axel_1" in str(a):
                raise PermissionError("in use")
            return real(a, b)
        with mock.patch.object(glassbake.os, "replace", stuck):
            r, out, lines = both(self.root)
        self.assertEqual((r, sorted(entries(out))), ("ps2", ["roxas", "v"]))
        self.assertFalse([n for n in os.listdir(out) if n.startswith("axel")])
        self.assertEqual(sum("in use" in x for x in lines), 1)

    def test_his_changed_files_are_told_apart(self):
        for m in (glassbake.MAP, roombake.MAP):
            p = os.path.join(self.root, *m.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(b"changed")
        self.assertEqual((glassbake.changed(self.root, True), glassbake.changed(self.root, True, True)), ([glassbake.MAP], [roombake.MAP]))


class Convert(Temp):
    def build(self):
        out, lines = os.path.join(self.root, "addon"), []
        r = arenadata.build(os.path.join(self.root, "bake"), out, log=lines.append)
        with open(os.path.join(out, *arenadata.GEN), encoding="ascii") as f:
            return r, os.path.join(out, *arenadata.MATS), f.read(), lines

    def test_his_table_and_materials(self):
        both(self.root)
        r, d, text, _ = self.build()
        self.assertEqual(r, "ok")
        axel = text[text.index("axel={"):text.index(",roxas={")]
        self.assertNotIn("glass=", axel)
        for word in ("back={", "r=830", 'source="ps2"', "layers={{add=false,mat="):
            self.assertIn(word, axel)
        mats = re.findall(r'mat="kh2sora/arena/(\w+)"', axel)
        self.assertEqual(mats, ["kh2_axel_0_solid", "kh2_axel_1_solid", "kh2_axel_2_solid", "kh2_axel_3_cut", "kh2_axel_4_add", "kh2_axel_5_add"])
        for m in mats:
            with open(os.path.join(d, m + ".vmt"), encoding="ascii") as f:
                b = f.read()
            self.assertTrue('"$gammacolorread" "1"' in b and '"$linearwrite" "1"' in b, m)   # else added light has the wrong strength
            self.assertEqual(("$alphatest" in b, "$additive" in b), (m.endswith("cut"), m.endswith("add")))
        for m, want, clear in (("kh2_axel_1", 0, False), ("kh2_axel_3", dxt.CLAMP, True), ("kh2_axel_4", dxt.CLAMP, True), ("kh2_axel_5", dxt.CLAMP, False)):
            with open(os.path.join(d, m + ".vtf"), "rb") as f:
                b = f.read()
            self.assertEqual(struct.unpack_from("<I", b, 20)[0] & dxt.CLAMP, want, m)
            self.assertEqual(struct.unpack_from("<I", b, 52)[0] == dxt.FORMATS["bgra"], clear, m)

    def test_a_room_that_cannot_be_made_costs_only_itself(self):
        both(self.root)
        for gone, there in (("axel_1.png", "roxas"), ("roxas_glow.png", "axel")):
            p = os.path.join(self.root, "bake", "arena", gone)
            os.rename(p, p + "x")
            r, d, text, lines = self.build()
            os.rename(p + "x", p)
            lost = gone.split("_")[0]
            self.assertEqual((r, there + "={" in text, lost + "={" in text), ("ok", True, False))
            self.assertFalse([n for n in os.listdir(d) if n.startswith("kh2_" + lost)])
            self.assertTrue(any("WARNING arena" in x and lost.capitalize() in x for x in lines))

    def test_no_room_at_all_says_each_once(self):
        both(self.root)
        for n in ("axel_1.png", "roxas_glow.png"):
            os.remove(os.path.join(self.root, "bake", "arena", n))
        lines, out = [], os.path.join(self.root, "addon")
        self.assertEqual(arenadata.build(os.path.join(self.root, "bake"), out, log=lines.append), "failed")
        self.assertEqual([[b in x for b in ("Roxas", "Axel")] for x in lines if "WARNING" in x], [[True, False], [False, True]])
        self.assertFalse(os.path.exists(os.path.join(out, *arenadata.GEN)))

    def test_see_through_pictures_keep_their_alpha(self):
        a = np.zeros((4, 4, 4), np.uint8)
        a[:2, :, :] = (10, 20, 30, 255)
        p = os.path.join(self.root, "x.vtf")
        dxt.vtf(p, a, "bgra", 0)
        with open(p, "rb") as f:
            b = f.read()
        self.assertEqual((len(b), tuple(b[-64:-60]), b[80 + 3]), (80 + 4 * (1 + 4 + 16), (30, 20, 10, 255), 128))
        self.assertTrue(struct.unpack_from("<I", b, 20)[0] & dxt.EIGHTBITALPHA)   # as every other see-through picture of ours (huddata.py)


class Real(unittest.TestCase):
    def test_the_room(self):
        for ps2, env in ((False, "GMODSORA_GLASS_KH2"), (True, "GMODSORA_GLASS_PS2")):
            root = os.environ.get(env, "")
            with self.subTest(env):
                if not os.path.isfile(os.path.join(root, *roombake.MAP.split("/"))):
                    self.skipTest(env + " not set")
                with tempfile.TemporaryDirectory() as out:
                    e = roombake.bake(root, out, ps2)
                self.assertEqual((len(e["fans"]["at"]), len(e["fans"]["tris"]) // 27, round(e["fans"]["turn"] * 120, 3)), (3, 4, 3.142))
                own = e["layers"][:-1]
                for high, n, tris in ((False, 8, 812), (True, 4, 276)):
                    got = [len(l["tris"]) // 27 for l in own if l["high"] == high]
                    self.assertEqual((len(got), sum(got)), (n, tris))
                self.assertEqual(sum(p["cut"] for p in e["pics"]), 2)       # the grid, and the fan over it
                self.assertTrue(max(e["back"]) < 90 and e["back"][2] > e["back"][0])


if __name__ == "__main__":
    unittest.main()
