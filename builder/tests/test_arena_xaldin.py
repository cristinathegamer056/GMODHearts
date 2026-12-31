"""Xaldin's room, the bridge before Beast's castle: builder/arena/xaldinroom.py (its long walls, its layers, the camera, the colours, the disc). A made-up room file only.

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_arena_xaldin.py
With the player's own files (never in git): GMODSORA_XALDIN_KH2 = a folder with kh2_fifth/original/map/bb15.map (+ its remastered pictures);
GMODSORA_XALDIN_PS2 = the same from the disc.
"""
import json
import math
import os
import struct
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, HERE)
import glassfix as gf  # noqa: E402
import townfix as tf  # noqa: E402
from PIL import Image  # noqa: E402
from arena import depthsbake, dxt, xaldinroom as xr  # noqa: E402

BODY, CAMERA, STONE = 0x172, 0x803F1, 0x1F2
FLAG, SHADE, CLEAR, MOVES = 0x4001, 0x4000, 0x4101, 1 << 1
GREY = (128, 128, 128, 128)


def wall(x0, z0, x1, z1, top=500.0, foot=0.0, flag=BODY, group=0):
    """an upright face in KH2's own axes, from `top` cm over the floor down to `foot` under it"""
    n = np.array([-(z1 - z0), 0, x1 - x0], float)
    return ([(x0, foot, z0), (x1, foot, z1), (x1, -top, z1), (x0, -top, z0)], tuple(n / np.linalg.norm(n)), flag, group)


def box(x, z, back=None, **k):
    """four walls: +-x to the sides, z before (KH2's -z = ahead) and `back` behind"""
    b = z if back is None else back
    return [wall(-x, -z, x, -z, **k), wall(x, -z, x, b, **k), wall(x, b, -x, b, **k), wall(-x, b, -x, -z, **k)]


def body():
    """10 x 50 m; a post in the end ahead, on KH2's x = +200; and what is no wall for who walks"""
    return box(500.0, 2500.0) + [
        wall(150, -2500, 200, -2400), wall(200, -2400, 250, -2500),
        wall(300, 0, 500, 0, 800.0, foot=-200.0),                         # a spear that leans in from 2 m up
        wall(-300, -300, 300, -300, group=1 << 8),                        # of a group that is not there in his fight
        wall(-300, 300, 300, 300, flag=0x82),                             # stops blades, not bodies
        ([(-9000, 0, -9000), (9000, 0, -9000), (9000, 0, 9000), (-9000, 0, 9000)], (0, -1, 0), 0x3F1, 0)]


def flat(x0, z0, x1, z1, y, colour=GREY):
    """a level square in the model's own axes"""
    return gf.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], [(x0, y, z0), (x1, y, z0), (x0, y, z1), (x1, y, z1)], [colour] * 4)


def plain(*c):
    return np.full((gf.SIZE, gf.SIZE, len(c)), c, np.uint8)


def pictures():
    stone = plain(40, 60, 90, 255)
    stone[64:, :, 3] = 0
    return [plain(10, 20, 30), stone]


PIECES = [(0, SHADE, flat(-100, 100, 300, 2500, 0.0, (100, 90, 80, 128))),    # 0 the floor
          (1, CLEAR, flat(-100, -100, 100, 100, 40.0, (128, 128, 128, 64))),  # 1 see-through
          (1, FLAG, flat(1000, 1000, 2000, 2000, 300.0)),                     # 2 stone
          (0, FLAG | MOVES, flat(-9000, 9000, 9000, 12000, -900.0)),          # 3 far land that moves
          (0, FLAG, flat(-500, -500, 500, 500, 10.0)),                        # 4 of another group
          (0, FLAG, flat(-3000, -3000, 3000, 3000, -900.0)),                  # 5 the ground under the bridge
          (0, FLAG, flat(-12, -12, 12, 12, -10.0))]                           # 6 of group 62: under the floor
LISTS = ((0, 1, 2, 3, 5), (4,), (6,))


def room(faces=None, camera=None, sky=True, light=True, lists=LISTS):
    eye = camera or box(480.0, 2480.0, flag=CAMERA, top=150.0) + box(1400.0, 2480.0, flag=CAMERA, top=2300.0, foot=-160.0)
    own = [(4, "MAP", tf.model(PIECES, lists)), (7, "MAP", gf.tim(pictures(), [(0.001, 0.0)])), (5, "bb_1", tf.doct([0, 1 << 8, 62 << 8])),
           (6, "ID_b", tf.coct(faces or body())), (11, "CH_b", tf.coct(eye)), (14, "bb_1", tf.light())]
    if light:
        own.append((15, "COL_", tf.coct([([(0, 140, -100), (500, 140, -100), (0, 140, -600)], (0, -1, 0), 1, 0, 2)])))
    if sky:
        own += [(4, "SK0", gf.model([(0, 0x1401, flat(-90000, -90000, 90000, 90000, 50000.0))])), (7, "SK0", gf.tim([plain(200, 100, 50)]))]
    return tf.bar(own)


def dds(a):
    """a DXT5 .dds with all its smaller copies"""
    h, w = a.shape[:2]
    n = max(h, w).bit_length()
    b = b"".join(dxt.dxt5(np.pad(x, ((0, -x.shape[0] % 4), (0, -x.shape[1] % 4), (0, 0)), "edge")) for x in (a[::2 ** k, ::2 ** k] for k in range(n)))
    return b"DDS " + struct.pack("<7I44x", 124, 0xA1007, h, w, w * h, 0, n) + struct.pack("<2I4s5I", 32, 4, b"DXT5", 0, 0, 0, 0, 0) + struct.pack("<5I", 0x401000 | 8, 0, 0, 0, 0) + b


def extract(root, data, hd):
    p = os.path.join(root, *xr.MAP.split("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(data)
    if hd:                                                                # the PC's files: twice as large, a little lighter
        os.makedirs(os.path.dirname(os.path.join(root, *(xr.HD % 0).split("/"))), exist_ok=True)
        for k, a in enumerate(pictures() + [plain(200, 100, 50)]):
            a = np.dstack([a, np.full(a.shape[:2], 255, np.uint8)]) if a.shape[2] == 3 else a.copy()
            a[..., :3] += 5
            with open(os.path.join(root, *(xr.HD % k).split("/")), "wb") as f:
                f.write(dds(np.repeat(np.repeat(a, 2, 0), 2, 1)))
    return root


def found(rows, height=60.0, bit=BODY & 0x10):
    return xr.walls(depthsbake.faces(tf.coct(rows)), bit, height)


class Walls(unittest.TestCase):
    def test_a_long_room_keeps_its_ends_and_its_corners(self):
        self.assertEqual(found(box(770.0, 2600.0)), [[770, 2600], [770, -2600], [-770, -2600], [-770, 2600]])   # from ahead on, to the left

    def test_the_72_distances_alone_would_cut_the_corners(self):
        c = found(box(770.0, 2600.0))
        e = xr.reach(c)
        self.assertEqual((len(e), e[0], e[18], e[36], e[54]), (72, 2600, 770, 2600, 770))
        self.assertAlmostEqual(e[1], 2600 / math.cos(math.radians(5)), delta=0.1)
        a, b = (np.array([math.sin(math.radians(w)), math.cos(math.radians(w))]) * e[w // 5] for w in (15, 20))
        d = b - a
        deep = abs(d[0] * (2600 - a[1]) - d[1] * (770 - a[0])) / math.hypot(*d)
        self.assertAlmostEqual(xr.lost(c, e), deep, delta=0.2)
        self.assertGreater(deep, 50)

    def test_ahead_is_kh2s_backwards_and_left_its_x(self):
        c = found([wall(-300, -900, 500, -900), wall(500, -900, 500, 400), wall(500, 400, -300, 400), wall(-300, 400, -300, -900)])
        self.assertEqual(c, [[500, 900], [500, -400], [-300, -400], [-300, 900]])

    def test_a_post_is_in_it_and_what_is_no_wall_for_who_walks_is_not(self):
        self.assertEqual(found(body()), [[150, 2500], [200, 2400], [250, 2500], [500, 2500], [500, -2500], [-500, -2500], [-500, 2500]])

    def test_walls_that_cross_or_stand_behind_others(self):
        """the ends run on past the sides, and a wall outside is not seen: KH2's gate wall is 68 m wide"""
        rows = [wall(-3000, -1000, 3000, -1000), wall(-3000, 1000, 3000, 1000), wall(400, -5000, 400, 5000), wall(-400, -5000, -400, 5000), wall(900, -500, 900, 500)]
        self.assertEqual(found(rows), [[400, 1000], [400, -1000], [-400, -1000], [-400, 1000]])

    def test_at_another_height(self):
        rows = box(480.0, 2480.0, top=150.0) + box(1400.0, 2480.0, top=2300.0, foot=-160.0)
        self.assertEqual((found(rows, 60)[0], found(rows, 1000)[0]), ([480, 2480], [1400, 2480]))

    def test_a_gap_is_no_room(self):
        for rows in (box(770.0, 2600.0)[:3], box(770.0, 2600.0, flag=0x82)):
            with self.assertRaises(ValueError):
                found(rows)


class Temp(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.root = t.name

    def bake(self, data=None, ps2=True):
        out, lines = os.path.join(self.root, "o"), []
        os.makedirs(out, exist_ok=True)
        return xr.bake(extract(self.root, data or room(), not ps2), out, ps2, lines.append), out, lines


class Entry(Temp):
    def test_the_room_as_a_whole(self):
        e, _, lines = self.bake()
        self.assertEqual((lines, e["source"], e["floor"], len(e["walls"]), len(e["edge"]), e["r"]), ([], "ps2", 0, 7, 72, round(math.hypot(500, 2500))))
        self.assertEqual((e["camera"]["low"][0], e["camera"]["high"][0], e["camera"]["from"], len(e["cam"])), ([480, 2480], [1400, 2480], 160, 72))
        json.dumps(e)

    def test_his_places_are_inside_and_no_stone_stands_in_them(self):
        """he is taken along the bridge while the dragon is beside it: from one end of that way to the other nothing of the room may stop him"""
        e, _, _ = self.bake()
        d, wide = e["dragon"], max(q[0] for q in e["walls"])
        self.assertEqual((d["left"], d["up"], d["ahead"], d["beside"]), (250, 50, [-1800, 1800], "left"))
        self.assertTrue(d["left"] < wide and d["ahead"][1] < 2400)
        self.assertEqual(e["places"], {"boss": [0, 0, 400], "sora": [0, 0, 50]})

    def test_the_stone_that_stops_attacks(self):
        side = wall(500, -1000, 500, 1000, 150.0, flag=0x82)              # a low wall under the invisible one
        far = wall(-100, 3100, 100, 3100, 900.0, flag=STONE)
        e, _, _ = self.bake(room(faces=box(500.0, 2500.0) + [side, far, wall(-100, 0, 100, 0, flag=STONE, group=1 << 8), wall(-100, 0, 100, 0, -10.0, 50.0, flag=STONE)]))
        self.assertEqual(len(e["rock"]), 1)                               # not the invisible walls: the wind goes out over the low one
        p = np.array(e["rock"][0]).reshape(-1, 3)
        self.assertEqual((set(p[:, 0]), p[:, 1].min(), p[:, 1].max(), p[:, 2].min(), p[:, 2].max()), ({500}, 0, 150, -1000, 1000))
        n = np.cross(p[1] - p[0], p[2] - p[0])
        self.assertLess(n[0], 0)                                          # its open side: to the bridge (wall()'s normal there)

    def test_what_stands_in_it_for_the_camera(self):
        """the statues and gate posts of the camera's own mesh; not the low wall, not a tower as high as the high line, not a wide thing"""
        def block(l0, l1, a0, a1, top):
            return [wall(l0, a0, l1, a0, top, flag=CAMERA), wall(l1, a0, l1, a1, top, flag=CAMERA), wall(l1, a1, l0, a1, top, flag=CAMERA), wall(l0, a1, l0, a0, top, flag=CAMERA)]
        eye = box(480.0, 2480.0, flag=CAMERA, top=150.0) + box(1400.0, 2480.0, flag=CAMERA, top=2300.0, foot=-160.0)
        e, _, lines = self.bake(room(camera=eye + block(500, 700, -100, 100, 620.0) + block(-700, -500, 900, 1100, 1900.0) + block(-1300, -500, 0, 100, 600.0)))
        self.assertEqual(lines, [])
        self.assertEqual(e["camera"]["bodies"], [[620, 500, -100, 700, -100, 700, 100, 500, 100]])
        self.assertNotIn("bodies", self.bake()[0]["camera"])
        self.assertEqual(len(e["mesh"]), len(eye) + 12 - 3)                # D-BOSS-600: KH2's own faces, the things' too; not the three 13 m and more to the side (this room is 5 m wide, no eye gets there)
        q = [np.reshape(m, (-1, 3)) for m in e["mesh"]]
        self.assertEqual(sum(set(p[:, 0]) == {480} for p in q), 1)
        p = next(p for p in q if set(p[:, 0]) == {480})
        self.assertLess(np.cross(p[1][[2, 0, 1]] - p[0][[2, 0, 1]], p[2][[2, 0, 1]] - p[0][[2, 0, 1]])[1], 0)   # ahead, left, up: its open side to the bridge

    def test_what_costs_only_itself(self):
        e, _, lines = self.bake(room(camera=box(480.0, 2480.0, flag=CAMERA)[:2], light=False))
        self.assertEqual((sorted({"cam", "camera", "light"} & set(e)), len(lines), len(e["layers"])), ([], 2, 6))

    def test_what_is_not_his_room(self):
        for bad in (b"BAR\x01", room()[:3000], room(sky=False), room(faces=body()[1:]), room(lists=((1, 2, 3, 5), (0, 4), (6,)))):   # (the last: no floor)
            with self.assertRaises((ValueError, struct.error, IndexError, KeyError)):
                self.bake(bad)


class Layers(Temp):
    def test_parts_axes_and_what_is_left_out(self):
        e, _, _ = self.bake()
        got = [(l["part"], l["solid"], l["shade"], len(l["tris"]) // 27, l["u"]) for l in e["layers"]]
        self.assertEqual(got, [("sky", True, False, 2, 0), ("far", True, False, 2, 0.001), ("floor", True, True, 2, 0), ("near", True, False, 2, 0), ("near", True, False, 2, 0),
                               ("near", False, False, 2, 0)])             # neither the other group's piece nor the one under the floor; the ground far below stays
        f = np.array(e["layers"][2]["tris"], float).reshape(-1, 9)
        self.assertEqual((f[:, 0].min(), f[:, 0].max(), set(f[:, 1]), f[:, 2].min(), f[:, 2].max()), (-100, 300, {0}, 100, 2500))   # left, up, ahead = the model's own
        self.assertEqual(set(map(tuple, f[:, 5:])), {(100, 90, 80, 255)})
        self.assertEqual(set(np.array(e["layers"][-1]["tris"], float).reshape(-1, 9)[:, 8]), {128})

    def test_the_drawn_floor_lies_where_the_walls_are(self):
        """model and walls have other axes in the file: a drawn thing at the model's (x, z) stands at KH2's (x, -z)"""
        e, _, _ = self.bake(room(faces=box(500.0, 2500.0, back=300.0)))
        f = np.array(e["layers"][2]["tris"], float).reshape(-1, 9)
        self.assertEqual((max(q[1] for q in e["walls"]), f[:, 2].max()), (2500, 2500))
        self.assertEqual(min(q[1] for q in e["walls"]), -300)

    def test_the_colours_of_who_stands_in_it(self):
        e, _, _ = self.bake()
        self.assertEqual((e["light"]["colours"], len(e["light"]["faces"])), ([[0, 0, 0, 128], [1, 2, 3, 128], [2, 4, 6, 128]], 1))
        n, *p = e["light"]["faces"][0]
        p = np.array(p).reshape(3, 3)
        self.assertEqual((n, sorted(map(tuple, p.tolist()))), (2, [(0, -140, 100), (0, -140, 600), (500, -140, 100)]))
        a, b = p[1] - p[0], p[2] - p[0]
        self.assertGreater(a[2] * b[0] - a[0] * b[2], 0)

    def test_the_discs_pictures_and_the_pcs(self):
        e, out, _ = self.bake()
        self.assertEqual([(p["pic"], p["cut"], p["clear"]) for p in e["pics"]], [("xaldin_0.png", False, False), ("xaldin_1.png", True, True), ("xaldin_2.png", False, False)])
        self.assertEqual(np.asarray(Image.open(os.path.join(out, "xaldin_0.png")))[0, 0].tolist(), [10, 20, 30])
        g, out, _ = self.bake(ps2=False)
        self.assertEqual((g["source"], [p["pic"] for p in g["pics"]]), ("pc", ["xaldin_%d.dds" % k for k in range(3)]))
        with open(os.path.join(out, "xaldin_1.dds"), "rb") as f, open(os.path.join(self.root, *(xr.HD % 1).split("/")), "rb") as h:
            self.assertEqual(f.read(), h.read())
        self.assertEqual({k: v for k, v in e.items() if k not in ("pics", "source")}, {k: v for k, v in g.items() if k not in ("pics", "source")})

    def test_a_disc_build_never_takes_the_pcs_picture(self):
        extract(self.root, room(), True)
        out = os.path.join(self.root, "o")
        os.makedirs(out)
        self.assertTrue(all(p["pic"].endswith(".png") for p in xr.bake(self.root, out, True)["pics"]))


class Real(unittest.TestCase):
    def test_the_bridge(self):
        got = {}
        for ps2, env in ((False, "GMODSORA_XALDIN_KH2"), (True, "GMODSORA_XALDIN_PS2")):
            with self.subTest(env):
                root = os.environ.get(env, "")
                if not os.path.isfile(os.path.join(root, *xr.MAP.split("/"))):
                    self.skipTest(env + " not set")
                with tempfile.TemporaryDirectory() as out:
                    lines = []
                    e = got[ps2] = xr.bake(root, out, ps2, lines.append)
                self.assertEqual(lines, [])
                c = np.array(e["walls"])
                self.assertEqual((len(c), *np.round(c.max(0)).tolist(), *np.round(c.min(0)).tolist()), (18, 770, 2570, -770, -2590))
                self.assertEqual(len(e["pics"]), 49)
                self.assertEqual({p: sum(len(l["tris"]) // 27 for l in e["layers"] if l["part"] == p) for p in ("sky", "far", "floor", "near")},
                                 {"sky": 312, "far": 4842, "floor": 598, "near": 13728})
        if len(got) == 2:
            for e in got.values():
                e.pop("source")
                e["pics"] = [(p["turn"], p["cut"]) for p in e["pics"]]
            self.assertEqual(got[False], got[True])


if __name__ == "__main__":
    unittest.main()
