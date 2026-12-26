"""builder/town/picture.py and bake.py: a made-up area with a picture. No KH2 data."""
import contextlib
import io
import json
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import townfix as fix   # noqa: E402
from arena import dxt, kh2map   # noqa: E402
from town import areas, bake, ground, picture   # noqa: E402

FLAG = 0x4001                                                          # no shadow, order 16
UPPER = 2 | 2 << 2 | 0 << 4 | 127 << 14 | 0 << 24 | 63 << 34           # stops at its edges, its upper half is used
AREA = areas.Area("t1", "Test Square", "p/original/map/t1.map", "p/original/ard/us/t1.ard", "d/t1.map", "d/t1.ard", (0x1E,), (0,))


def plain(*c):
    return np.full((128, 128, len(c)), c, np.uint8)


HOLES = plain(200, 100, 0, 255)
HOLES[:32, :32, 3] = 0
IMAGES = [plain(100, 50, 25), HOLES, plain(9, 9, 9)]
ROWS = [(0, FLAG, gf.quad(0, 0, 254, 254)), (1, FLAG, gf.quad(-254, -254, 0, 0, 25.4)), (2, FLAG | 0x100, gf.quad(0, 0, 254, 254, 1.0, (128, 64, 32, 64))),
        (0, FLAG, gf.quad(0, 0, 254, 254, 508.0)), (0, FLAG, gf.quad(9000, 9000, 9254, 9254)), (0, FLAG | 0x140, gf.quad(0, 0, 254, 254, 9.0))]
LISTS, FLAGS = [[0, 1], [2], [3], [4, 5]], [0, 0x1E00, 0x1400, 0]


def area(**k):
    return fix.with_picture(ROWS, LISTS, FLAGS, IMAGES, **k)


class Groups(unittest.TestCase):
    def test_numbers_and_pieces(self):
        self.assertEqual(picture.groups(area()), [(0, [0, 1]), (0x1E, [2]), (0x14, [3]), (0, [4, 5])])

    def test_what_does_not_fit_is_refused(self):
        for lists in ([[0, 1], [2], [3], [4]], [[0, 1], [1, 2], [3], [4, 5]], [[0, 1], [2], [3], [4, 99]]):
            with self.assertRaises(ValueError):
                picture.groups(fix.with_picture(ROWS, lists, FLAGS, IMAGES))
        with self.assertRaises(ValueError):
            picture.groups(fix.with_picture(ROWS, LISTS, FLAGS[:3], IMAGES))


class Layers(unittest.TestCase):
    def setUp(self):
        self.t = picture.table("t1", area(), (0x1E,))

    def layer(self, how, cell=None):
        got = [l for l in self.t["layers"] if l["how"] == how and cell in (None, l["cell"])]
        self.assertEqual(len(got), 1)
        return got[0]

    def test_only_what_is_there(self):
        self.assertEqual(sorted((l["cell"], l["how"]) for l in self.t["layers"]),
                         [("30", "alpha"), ("far", "solid"), ("q1", "cut"), ("q4", "add"), ("q4", "solid")])
        self.assertEqual([l["how"] for l in self.t["layers"]][-2:], ["alpha", "add"])    # see-through ones after the others
        self.assertFalse([1 for l in self.t["layers"] for z in l["tris"][2::9] if z > 190])   # (the barrier of group 0x14)

    def test_places_as_the_ground_s(self):
        """the model's x, y up, z = the collision's x, -y, -z: a corner at x 254, z 254 lies at GMod x -100, y -100"""
        t = np.array(self.layer("cut")["tris"]).reshape(-1, 9)
        self.assertTrue(np.allclose(t[:, :3].min(0), (0, 0, 10)))
        self.assertTrue(np.allclose(t[:, :3].max(0), (100, 100, 10)))

    def test_colours(self):
        t = np.array(self.layer("alpha")["tris"]).reshape(-1, 9)
        self.assertEqual(t[0, 5:].tolist(), [255, 128, 64, 128])

    def test_pictures(self):
        rows = self.t["pics"]
        self.assertEqual([r["clear"] for r in rows], [False, True, False, False])
        self.assertEqual({(r["w"], r["h"]) for r in rows}, {(128, 128)})
        self.assertEqual({r["file"][-4:] for r in rows}, {".png"})
        self.assertTrue(all(all(r["turn"]) for r in rows))

    def test_the_used_part_of_a_picture(self):
        a = plain(1, 2, 3, 255)
        a[64:] = (0, 0, 0, 0)                                          # the lower half is another's: no holes in ours
        got = []
        t = picture.table("t1", fix.with_picture([(0, FLAG, gf.quad(0, 0, 254, 254))], [[0]], [0], [a], clamps={0: UPPER}), (), keep=lambda b, e: got.append(b) or "x" + e)
        self.assertEqual({k: t["pics"][0][k] for k in ("w", "h", "clear", "turn")}, {"w": 128, "h": 64, "clear": False, "turn": [False, False]})
        self.assertEqual(Image.open(io.BytesIO(got[0])).size, (128, 64))
        self.assertAlmostEqual(max(t["layers"][0]["tris"][4::9]), 2)   # v counts in the used part

    def test_a_used_part_whose_side_is_no_power_of_two(self):
        """DATA: 96 of 128 rows and the like in six areas, all stop at their edge: the edge goes on up to the next power of two, so nothing looks different"""
        a = plain(1, 2, 3)
        a[80:96] = 90
        a[96:] = 7                                                     # another's
        part = 2 | 2 << 2 | 0 << 4 | 127 << 14 | 0 << 24 | 95 << 34
        one = [(0, FLAG, gf.quad(0, 0, 254, 254))]
        f = io.BytesIO()
        Image.fromarray(np.repeat(np.repeat(a[:96], 4, 0), 4, 1)).save(f, "PNG")
        for big, size, end in ((None, (128, 128), ".png"), (f.getvalue(), (512, 512), ".png")):
            got = []
            t = picture.table("t1", fix.with_picture(one, [[0]], [0], [a], clamps={0: part}), (), lambda n: big if n == 0 else None, lambda b, e: got.append((b, e)) or "x" + e)
            im = np.asarray(Image.open(io.BytesIO(got[0][0])).convert("RGB"))
            self.assertEqual((im.shape[1::-1], got[0][1], (t["pics"][0]["w"], t["pics"][0]["h"])), (size, end, size))
            k = size[0] // 128
            self.assertEqual((im[79 * k, 0].tolist(), im[95 * k, 5].tolist(), im[-1, -1].tolist()), ([1, 2, 3], [90] * 3, [90] * 3))
            self.assertAlmostEqual(max(t["layers"][0]["tris"][4::9]), 1)   # v 1 of the picture's 128 rows: 1 of the new one's 128, behind the edge as before

    def test_a_second_number_beside_the_picture_s(self):
        """a piece's picture has 16 bits, the 16 above are something else (DATA: 1 in five areas)"""
        rows = [(p | 0x10000, f, q) for p, f, q in ROWS]
        self.assertEqual(json.dumps(picture.table("t1", fix.with_picture(rows, LISTS, FLAGS, IMAGES), (0x1E,))), json.dumps(self.t))

    def test_a_picture_that_is_sent_shorter_than_its_frame(self):
        a = plain(1, 2, 3)
        a[:16, :16] = 90
        rows, first = [(0, FLAG, gf.quad(0, 0, 254, 254))], lambda b, e: got.append(b) or "x" + e
        whole, short = (fix.with_picture(rows, [[0]], [0], [a, a], clamps={0: UPPER}, **k) for k in ({}, {"sent": {0: 64}}))
        for data in (whole, short):
            got = []
            picture.table("t1", data, (), keep=first)
            im = np.asarray(Image.open(io.BytesIO(got[0])))
            self.assertEqual((im.shape, im[0, 0].tolist(), im[63, 127].tolist()), ((64, 128, 3), [90] * 3, [1, 2, 3]))
        with self.assertRaisesRegex(ValueError, "picture 0: .* of what is used"):          # the model uses what is not there
            picture.table("t1", fix.with_picture(rows, [[0]], [0], [a, a], sent={0: 64}), ())

    def test_a_long_list_is_split(self):
        with mock.patch.object(picture, "MOST", 1):
            t = picture.table("t1", area(), (0x1E,))
        self.assertEqual({len(l["tris"]) for l in t["layers"]}, {27})
        self.assertEqual(sum(len(l["tris"]) for l in t["layers"]), sum(len(l["tris"]) for l in self.t["layers"]))

    def test_no_list_is_longer_than_a_mesh_takes(self):
        self.assertEqual(3 * picture.MOST, 65535)
        got = picture._split(np.zeros((2 * picture.MOST + 1, 27)))
        self.assertEqual([len(t) for t in got], [picture.MOST, picture.MOST, 1])

    def see_through(self, rows):
        """[(picture, order, quad)] -> [(picture, order, how many triangles)] in the order of drawing"""
        t = picture.table("t1", fix.with_picture([(p, 0x101 | o << 10, q) for p, o, q in rows], [[i] for i in range(len(rows))], [0] * len(rows), IMAGES), ())
        return [(t["pics"][l["pic"]]["file"], l["order"], len(l["tris"]) // 27) for l in t["layers"]], t

    def test_see_through_pieces_keep_kh2_s_order(self):
        def q(x, y):
            return gf.quad(x, 0, x + 254, 254, y)
        name = {p: self.see_through([(p, 16, q(0, 1))])[0][0][0] for p in (0, 1, 2)}
        got, _ = self.see_through([(0, 16, q(0, 1)), (1, 16, q(0, 2)), (0, 16, q(0, 3))])                 # A, B over it, A over both
        self.assertEqual(got, [(name[0], 16, 2), (name[1], 16, 2), (name[0], 16, 2)])
        got, _ = self.see_through([(0, 16, q(0, 1)), (0, 16, q(0, 2)), (1, 16, q(0, 3))])                 # A, A, B: neighbours are one list
        self.assertEqual(got, [(name[0], 16, 4), (name[1], 16, 2)])
        got, _ = self.see_through([(0, 18, q(0, 1)), (1, 16, q(0, 2)), (2, 17, q(0, 3))])                 # the file's own numbers come first
        self.assertEqual([g[1] for g in got], [16, 17, 18])

    def test_the_order_goes_through_all_cells(self):
        rows = [(0, 0x4101, gf.quad(0, 0, 254, 254, 1.0)), (1, 0x4101, gf.quad(0, 0, 254, 254, 2.0)), (0, 0x4101, gf.quad(0, 0, 254, 254, 3.0))]
        t = picture.table("t1", fix.with_picture(rows, [[0], [1], [2]], [0, 0x1E00, 0], IMAGES), (0x1E,))
        self.assertEqual([l["cell"] for l in t["layers"]], ["q4", "30", "q4"])

    def test_the_same_twice(self):
        self.assertEqual(json.dumps(self.t), json.dumps(picture.table("t1", area(), (0x1E,))))

    def test_added_light_may_change_places_with_added_light(self):
        """light upon light is the same sum in any order: such lists are one for each picture, unless something one looks through, or the shadows, come between"""
        def at(p, kind, order, y):                      # kind: 0x100 looked through, 0x140 added light; + 1: no shadow on it
            return p, kind | order << 10 | 1, gf.quad(0, 0, 254, 254, y)
        rows = [at(0, 0x140, 1, 1), at(1, 0x140, 2, 2), at(0, 0x140, 3, 3), at(1, 0x140, 3, 4), at(0, 0x100, 4, 5), at(1, 0x140, 5, 6), at(0, 0x140, 6, 7), at(1, 0x140, 7, 8)]

        def lists(rows, groups=None, flags=(0,)):
            t = picture.table("t1", fix.with_picture(rows, groups or [list(range(len(rows)))], list(flags), IMAGES), (1,))
            return [(l["how"], l["pic"], l["cell"], [round(v * ground.K) for v in l["tris"][2::54]]) for l in t["layers"]], t["shade"]["after"]
        got, _ = lists(rows)
        self.assertEqual([g[:2] + g[3:] for g in got], [("add", 0, [1, 3]), ("add", 1, [2, 4]), ("alpha", 0, [5]), ("add", 1, [6, 8]), ("add", 0, [7])])
        got, _ = lists(rows[:4], [[0, 1], [2, 3]], (0, 1 << 8))                # two groups are two cells: one may be behind him
        self.assertEqual(len(got), 4)
        street = [at(0, 0x140, 1, 1), (1, 0x140 | 2 << 10, gf.quad(0, 0, 254, 254, 2)), at(0, 0x140, 3, 3)]                # the shadows lie after the second one
        got, after = lists(street)
        self.assertEqual((len(got), after), (3, 2))

    def test_pictures_that_move(self):
        """UVSC: rounds of the used part a GFR (EXE: the part's own size cancels out), only where the picture goes round (EXE)"""
        round_, half = 3 | 3 << 2 | 127 << 4 | 127 << 24, 3 | 3 << 2 | 63 << 4 | 63 << 24                   # as large as it is, and its quarter
        rows = [(p, 0x101 | 16 << 10 | n << 1, gf.quad(0, 0, 254, 254, y)) for y, (p, n) in enumerate([(0, 1), (0, 1), (0, 2), (0, 0), (1, 1), (2, 1), (0, 3)])]
        t = picture.table("t1", fix.with_picture(rows, [list(range(7))], [0], IMAGES, scrolls=[(0, -.004), (.001, 0)], clamps={0: round_, 1: half, 2: UPPER}), ())
        got = [([round(v, 6) for v in l["move"]] if "move" in l else None, len(l["tris"]) // 27) for l in t["layers"]]
        self.assertEqual(got, [([0, -.004], 4), ([.001, 0], 2), (None, 2), ([0, -.004], 2), (None, 2), (None, 2)])       # the last names one that is not there

    def test_a_speed_that_is_no_number_stands_still(self):
        """a changed file: the picture is there and does not move, in the houses and in the sky, and it is said; the table can be written"""
        bad = [(float("nan"), .1), (.1, float("inf")), (0, .25)]
        rows = [(0, FLAG | n << 1, gf.quad(0, 0, 254, 254, y)) for y, n in enumerate((1, 2, 3))]
        sky = [(0, 0x4001 | n << 1, gf.quad(-9000, -9000, 9000, 9000, 25400.0 + n)) for n in (1, 2, 3)], [np.full((128, 128, 3), 8, np.uint8)], bad
        said = []
        t = picture.table("t1", fix.with_picture(rows, [[0, 1, 2]], [0], IMAGES, sky, scrolls=bad), (), log=said.append)
        self.assertEqual([(l.get("move"), len(l["tris"]) // 27) for l in t["layers"]], [(None, 4), ([0, .25], 2)])
        self.assertEqual(sorted(l["move"] for l in t["sky"]), [[0, 0], [0, 0], [0, .25]])
        json.dumps(t, allow_nan=False)
        self.assertEqual(sum("no number" in x for x in said), 4, said)

    def test_solid_ones_that_move_are_lists_of_their_own(self):
        rows = [(0, FLAG | n << 1, gf.quad(0, 0, 254, 254, y)) for y, n in enumerate((1, 0, 2, 1))]
        t = picture.table("t1", fix.with_picture(rows, [[0, 1, 2, 3]], [0], IMAGES, scrolls=[(0, .1), (.2, 0)]), ())
        self.assertEqual([(l.get("move") is not None, len(l["tris"]) // 27) for l in t["layers"]], [(True, 4), (False, 2), (True, 2)])

    def test_colours_over_128(self):
        """KH2's 128 = the picture as it is, up to 255 = twice as bright: such a list keeps KH2's own numbers and says so"""
        rows = [(0, FLAG, gf.quad(0, 0, 254, 254, 1.0, (184, 128, 64, 128))), (0, FLAG, gf.quad(0, 0, 254, 254, 2.0)), (2, FLAG | 0x100, gf.quad(0, 0, 254, 254, 3.0, (128, 128, 129, 64)))]
        t = picture.table("t1", fix.with_picture(rows, [[0, 1, 2]], [0], IMAGES), ())
        self.assertEqual([(l["how"], l["bright"], l["tris"][5:9]) for l in t["layers"]], [("solid", True, [184, 128, 64, 255]), ("alpha", True, [128, 128, 129, 128])])
        self.assertEqual(t["layers"][0]["tris"][-4:], [128, 128, 128, 255])
        self.assertFalse([l for l in self.t["layers"] if set(l) != {"cell", "pic", "how", "order", "tris"}])                 # nothing new where nothing is bright or moves

    def test_haze_and_light(self):
        self.assertEqual(self.t["light"][15], [15, 30, 45, 128])
        self.assertEqual({k: round(v) for k, v in self.t["fog"].items() if k != "ends"}, {"r": 10, "g": 20, "b": 30, "near": 100, "far": 1000})
        self.assertEqual(self.t["fog"]["ends"], [100, 200])

    def test_sky(self):
        rows = [(1, 0xC100 | 1 << 1 | 1, gf.quad(-9000, -9000, 9000, 9000, 25400.0)), (0, FLAG, gf.quad(-9000, -9000, 9000, 9000, 25400.0))]
        t = picture.table("t1", area(sky=(rows, [plain(1, 1, 1), plain(2, 2, 2)], [(0.001, 0.002)])), (0x1E,))
        self.assertEqual([(l["how"], [round(v, 6) for v in l["move"]]) for l in t["sky"]], [("solid", [0, 0]), ("alpha", [0.001, 0.002])])
        self.assertAlmostEqual(max(t["sky"][0]["tris"][2::9]), 100)    # 254 m = 10000 u, a hundredth of it

    def test_the_sky_s_solid_pieces_from_far_to_near(self):
        """they are drawn without depth: the near ground after the dome that goes on under it, whatever the file's order is"""
        rows = [(0, FLAG, gf.quad(-900, -900, 900, 900, -254.0)), (1, FLAG, gf.quad(-9000, -9000, 9000, 9000, 25400.0)), (2, FLAG, gf.quad(-9000, -9000, 9000, 9000, -2540.0))]
        t = picture.table("t1", area(sky=(rows, [plain(1, 1, 1), plain(2, 2, 2), plain(3, 3, 3)], ())), (0x1E,))
        self.assertEqual([t["pics"][l["pic"]]["file"] for l in t["sky"]], [self.name(k) for k in (2, 3, 1)])

    def test_the_sky_s_see_through_ones_by_kh2_s_numbers(self):
        rows = [(2, 0x8D01, gf.quad(-9, -9, 9, 9, 25400.0)), (1, 0x8541, gf.quad(-9, -9, 9, 9, 25400.0)), (0, 0x8101, gf.quad(-900, -900, 900, 900, 2540.0)), (0, FLAG, gf.quad(-9, -9, 9, 9, 9.0))]
        t = picture.table("t1", area(sky=(rows, [plain(1, 1, 1), plain(2, 2, 2), plain(3, 3, 3)], ())), (0x1E,))
        self.assertEqual([(l["how"], t["pics"][l["pic"]]["file"]) for l in t["sky"]],
                         [("solid", self.name(1)), ("alpha", self.name(1)), ("add", self.name(2)), ("alpha", self.name(3))])

    def test_a_second_sky_after_the_first(self):
        """SK1: rows of its own after all of SK0's, whatever their distance or number; its bigger pictures are counted after SK0's"""
        asked = []
        first = ([(0, FLAG, gf.quad(-9, -9, 9, 9, 25400.0)), (1, 0x8101, gf.quad(-9, -9, 9, 9, 2540.0))], [plain(1, 1, 1), plain(2, 2, 2)], ())
        second = ([(0, 0x8101, gf.quad(-9, -9, 9, 9, 99.0)), (1, FLAG, gf.quad(-9, -9, 9, 9, 254000.0))], [plain(3, 3, 3), plain(4, 4, 4)], ())
        t = picture.table("t1", area(sky=first, sky1=second), (0x1E,), lambda n: asked.append(n))
        self.assertEqual([(l["how"], l.get("second")) for l in t["sky"]], [("solid", None), ("alpha", None), ("solid", True), ("alpha", True)])
        self.assertEqual([t["pics"][l["pic"]]["file"] for l in t["sky"]], [self.name(k) for k in (1, 2, 4, 3)])
        self.assertEqual(sorted(set(asked)), list(range(len(IMAGES) + 4)))
        self.assertEqual(picture.table("t1", area(sky=first), (0x1E,))["sky"], t["sky"][:2])

    def test_a_broken_second_sky_costs_only_itself(self):
        t = picture.table("t1", area(sky1=([(7, FLAG, gf.quad(-9, -9, 9, 9))], [plain(1, 1, 1)], ())), (0x1E,))
        self.assertEqual([l.get("second") for l in t["sky"]], [None])

    def test_a_solid_sky_piece_s_alpha_is_its_brightness(self):
        rows = [(0, FLAG, gf.quad(-9000, -9000, 9000, 9000, 25400.0, (64, 64, 64, 255))), (1, FLAG, gf.quad(-9, -9, 9, 9, 9.0)), (2, 0x8101, gf.quad(-9, -9, 9, 9, 25400.0, (128, 128, 128, 64)))]
        t = picture.table("t1", area(sky=(rows, [plain(1, 1, 1), plain(2, 2, 2), plain(3, 3, 3)], ())), (0x1E,))
        self.assertEqual([(l["how"], l["times"]) for l in t["sky"]], [("solid", 1.9922), ("solid", 1), ("alpha", 1)])
        self.assertEqual(t["sky"][0]["tris"][5:8], [128, 128, 128])     # the corners stay as they are: 255 is the most a corner of Garry's Mod takes

    def name(self, k):
        t = picture.table("t1", area(sky=([(0, FLAG, gf.quad(-9, -9, 9, 9))], [plain(k, k, k)], ())), (0x1E,))
        return t["pics"][t["sky"][0]["pic"]]["file"]

    def test_a_broken_sky_costs_only_the_sky(self):
        t = picture.table("t1", area(sky=([(7, FLAG, gf.quad(-9, -9, 9, 9))], [plain(1, 1, 1)], ())), (0x1E,))
        self.assertEqual((t["sky"], len(t["layers"])), ([], len(self.t["layers"])))


class Shade(unittest.TestCase):
    """where KH2 lays the figures' shadows: the pieces whose flags have not bit 0"""
    ON = 0x4000

    def go(self, rows, lists, flags, **k):
        return picture.table("t1", fix.with_picture(rows, lists, flags, IMAGES, **k), (0x1E,))

    def test_which_pieces(self):
        rows = [(0, self.ON, gf.quad(0, 0, 254, 254)), (0, FLAG, gf.quad(0, 0, 254, 254, 25.4)), (0, self.ON, gf.quad(0, 0, 254, 254, 50.8)), (0, self.ON, gf.quad(0, 0, 254, 254, 76.2)),
                (0, self.ON, gf.quad(90000, 0, 90254, 254))]
        t = self.go(rows, [[0, 1], [2], [3], [4]], [0, 0x31E00, 0x1400, 0])["shade"]
        self.assertEqual([(f[0], f[3]) for f in t["faces"]], [(0, 0), (0, 0), (3, 20), (3, 20)])   # its group's level, its height; not: bit 0, a barrier, far away
        self.assertEqual({len(f) for f in t["faces"]}, {10})
        self.assertEqual((min(min(f[1::3]) for f in t["faces"]), max(max(f[1::3]) for f in t["faces"])), (-100, 0))

    def test_none(self):
        self.assertEqual(picture.table("t1", area(), (0x1E,))["shade"]["faces"], [])

    def test_a_wall_takes_none(self):
        """seen from straight above it has no width"""
        self.assertEqual(picture._lying(np.array([[[0, 0, 0], [9, 0, 0], [9, 0, 9.0]], [[0, 0, 0], [9, 0, 0], [9, 9, 0.0]]])).tolist(), [False, True])

    def test_after_the_patches_on_the_ground(self):
        """a see-through patch that takes shadows lies on solid ground: it is no face of its own, but the shadows come after it, and before all other see-through things"""
        q = lambda y: gf.quad(0, 0, 254, 254, y)
        rows = [(0, self.ON, q(0)), (1, FLAG, q(0)), (2, self.ON | 0x100, q(1)), (0, FLAG | 0x100, q(2)), (0, FLAG | 0x140, q(3))]
        t = self.go(rows, [[0, 1, 2, 3, 4]], [0])
        self.assertEqual([l["how"] for l in t["layers"]], ["solid", "cut", "alpha", "alpha", "add"])
        self.assertEqual((t["shade"]["after"], len(t["shade"]["faces"])), (3, 2))
        t = self.go([rows[0], rows[1], rows[3]], [[0, 1, 2]], [0])
        self.assertEqual(t["shade"]["after"], 2)

    def test_the_figures_levels(self):
        """the second byte of a light face, in the order of ground.json's light"""
        self.assertEqual(picture.table("t1", area(), (0x1E,))["shade"]["levels"], [0])
        faces = [(fix.flat(0, 0, 254, 254), fix.UP, 0, 0, 0x0305), (fix.flat(0, 0, 254, 254), fix.UP, 0, 0x1400, 0x0209), (fix.flat(0, 0, 254, 254), fix.UP, 0, 0, 0x0001)]
        parts = kh2map.parts(area())
        data = fix.bar([(k, n, fix.coct(faces) if k == 15 else b) for k, n, b in parts])
        t, g = picture.table("t1", data, (0x1E,)), ground.sets(ground.read(data), (0x1E,))["light"]
        self.assertEqual(([f.colour for f in g], t["shade"]["levels"]), ([5, 1], [3, 0]))


class Bigger(unittest.TestCase):
    def go(self, sizes):
        asked, kept = [], []

        def bigger(n):
            asked.append(n)
            if n not in sizes:
                return None
            f = io.BytesIO()
            Image.new("RGB", sizes[n], ((100, 50, 25), (200, 100, 0))[n]).save(f, "PNG")
            return f.getvalue()
        t = picture.table("t1", area(), (0x1E,), bigger, lambda b, e: kept.append(b) or "%d%s" % (len(kept), e))
        return t, asked

    def test_the_pc_s_own(self):
        t, asked = self.go({0: (512, 512), 1: (256, 256)})
        self.assertEqual(sorted(asked), [0, 1, 2, 3])                  # 3 = the sky's first: counted on through the file
        self.assertEqual([(r["w"], r["file"][-4:]) for r in t["pics"]], [(512, ".dds"), (256, ".dds"), (128, ".png"), (128, ".png")])
        self.assertTrue(t["pics"][1]["clear"])

    def test_after_a_picture_with_frames(self):
        """the frames have a file of their own, right after their picture's: all that follow are one farther on, the sky's too"""
        for frames, want in (((1,), [0, 1, 3, 4]), ((0, 1), [0, 2, 4, 5]), ((2,), [0, 1, 2, 4]), ((1, 0), [0, 2, 4, 5])):
            asked = []
            picture.table("t1", area(frames=frames), (0x1E,), lambda n: asked.append(n))
            self.assertEqual(sorted(asked), want, frames)

    def test_what_only_looks_like_frames(self):
        """the four letters among a picture's own bytes, or for a picture that is not there"""
        n = len(IMAGES)
        for junk in (b"TEXA", b"TEXA" + struct.pack("<I2H", 8, n + 1, 0) + bytes(90), b"TEXA" + struct.pack("<I2H", 8, n, n) + bytes(90), b"TEXA" + struct.pack("<I2H", 1 << 30, n, 0) + bytes(90)):
            asked = []
            picture.table("t1", area(junk=junk), (0x1E,), lambda k: asked.append(k))
            self.assertEqual(sorted(asked), [0, 1, 2, 3])

    def test_another_picture_is_not_used(self):
        """a game file of another edition: what is there must look like the area file's own"""
        def big(k, c):
            f = io.BytesIO()
            Image.new("RGBA", (256, 256), c).save(f, "PNG")
            return lambda n: f.getvalue() if n == k else None
        for c, end in (((104, 46, 30, 255), ".dds"), ((25, 50, 250, 255), ".png"), ((100, 50, 25, 90), ".dds")):
            said = []
            t = picture.table("t1", area(), (0x1E,), big(0, c), log=said.append)
            self.assertEqual(t["pics"][0]["file"][-4:], end, c)
            self.assertEqual(len(said), end == ".png")
            for l in said:
                self.assertRegex(l, r"^the PC's picture 0 is not used: colours \d+\.\d, see-through \d+\.\d of 255 away")

    def test_colours_that_nobody_sees_do_not_count(self):
        a = plain(9, 9, 9, 0)
        a[:64] = (200, 100, 0, 255)
        b = np.zeros((256, 256, 4), np.uint8)
        b[:] = (0, 0, 255, 0)
        b[:128] = (200, 100, 0, 255)
        f = io.BytesIO()
        Image.fromarray(b).save(f, "PNG")
        t = picture.table("t1", fix.with_picture([(0, FLAG, gf.quad(0, 0, 254, 254))], [[0]], [0], [a]), (), lambda n: f.getvalue() if n == 0 else None)
        self.assertEqual(t["pics"][0]["file"][-4:], ".dds")

    def test_see_through_in_another_measure(self):
        """DATA: some of the PC's pictures count 128 as whole, as the PS2 does: holes would come where none are, so their limit is halved (HalfAlpha). Only where the area's own
        has see-through pixels"""
        a = plain(200, 100, 0, 255)
        a[:64, :, 3] = 0
        for own, whole, alpha in ((a, 255, None), (a, 128, "half"), (plain(200, 100, 0), 128, None)):
            b = np.zeros((256, 256, 4), np.uint8)
            b[:] = (200, 100, 0, whole)
            if own is a:
                b[:128, :, 3] = 0
            f = io.BytesIO()
            Image.fromarray(b).save(f, "PNG")
            t = picture.table("t1", fix.with_picture([(0, FLAG, gf.quad(0, 0, 254, 254))], [[0]], [0], [own]), (), lambda n: f.getvalue() if n == 0 else None)
            self.assertEqual((t["pics"][0]["file"][-4:], t["pics"][0].get("alpha")), (".dds", alpha), whole)

    def test_a_size_that_does_not_fit_is_told(self):
        f = io.BytesIO()
        Image.new("RGB", (192, 192), (100, 50, 25)).save(f, "PNG")
        for big, why in ((f.getvalue(), "192 x 192 for 128 x 128"), (b"no picture", "cannot be read")):
            said = []
            picture.table("t1", area(), (0x1E,), lambda n: big if n == 0 else None, log=said.append)
            self.assertEqual(len(said), 1)
            self.assertRegex(said[0], "^the PC's picture 0 is not used: .*" + why)

    def test_an_odd_one_is_not_used(self):
        """another shape, smaller, no power of two, no whole multiple, too large: the area file's own then"""
        for size in ((512, 256), (64, 64), (1000, 1000), (192, 192), (8192, 8192)):
            t, _ = self.go({0: size})
            self.assertEqual([r["file"][-4:] for r in t["pics"]], [".png"] * 4, size)

    def test_a_broken_one_is_not_used(self):
        f = io.BytesIO()
        Image.fromarray(np.random.default_rng(1).integers(0, 255, (256, 256, 3), dtype=np.uint8)).save(f, "PNG")
        for b in (b"no picture", b"", f.getvalue()[:len(f.getvalue()) // 2]):           # the last one opens, but it is cut off
            t = picture.table("t1", area(), (0x1E,), lambda n: b)
            self.assertEqual([r["file"][-4:] for r in t["pics"]], [".png"] * 4)


class HalfAlpha(unittest.TestCase):
    """some of the PC's own files keep KH2's own alpha, 128 = full, where the area file's is counted to 255: refused as they are, right when it is doubled"""
    FLAT = np.full((128, 128), 176, np.uint8)
    HOLED = np.where(np.arange(128) < 48, 0, FLAT).astype(np.uint8)

    def go(self, own, big, clear=0, colour=90, change=lambda a: a):
        """own = the area file's alpha; the PC's file: `big` of 255 parts of it, twice as large"""
        small = np.dstack([np.full((128, 128, 3), 90, np.uint8), own])
        a = np.dstack([np.full((128, 128, 3), colour, np.uint8), change((own // big))]).repeat(2, 0).repeat(2, 1)
        f, kept, said = io.BytesIO(), {}, []
        Image.fromarray(a).save(f, "PNG")

        def keep(b, ending):
            name = "x%d" % len(kept) + ending
            kept[name] = b
            return name
        t = picture.table("t1", fix.with_picture([(0, FLAG | clear, gf.quad(0, 0, 254, 254))], [[0]], [0], [small]), (), lambda n: f.getvalue() if n == 0 else None, keep, log=said.append)
        return t["pics"][0], t["layers"][0]["how"], kept, f.getvalue(), " ".join(said)

    def test_without_a_hole_it_is_drawn_whole(self):
        p, how, kept, big, said = self.go(self.FLAT, 2)
        self.assertEqual((p.get("alpha"), p["w"], how, p["clear"]), ("whole", 256, "cut", True), said)
        self.assertEqual(kept[p["file"]], big)                          # as it is, packed as it came

    def test_a_few_dark_points_are_no_holes_when_the_own_one_has_none(self):
        def points(a):
            a[:, 0] = 40
            return a
        self.assertEqual(self.go(self.FLAT, 2, change=points)[0].get("alpha"), "whole")

    def test_with_holes_they_begin_at_half_the_limit(self):
        p, how, kept, big, _ = self.go(self.HOLED, 2)
        self.assertEqual((p.get("alpha"), p["w"], how), ("half", 256, "cut"))
        self.assertEqual(kept[p["file"]], big)

    def test_where_one_looks_through_it_is_doubled(self):
        for own in (self.FLAT, self.HOLED):
            p, how, kept, _big, _ = self.go(own, 2, 0x100)
            self.assertEqual((p.get("alpha"), p["w"], how), (None, 256, "alpha"))
            with Image.open(io.BytesIO(kept[p["file"]])) as im:
                self.assertEqual(np.unique(np.asarray(im)[..., 3]).tolist(), np.unique(own).tolist())

    def test_a_small_shape_is_doubled_too(self):
        """a star on an empty picture: over all of it half the alpha is no great difference, but on the star it is"""
        star = np.where(np.abs(np.arange(128) - 64) < 14, self.FLAT, 0).astype(np.uint8)
        p, how, kept, _big, said = self.go(star, 2, 0x100)
        self.assertEqual((p["w"], how, said), (256, "alpha", ""))
        with Image.open(io.BytesIO(kept[p["file"]])) as im:
            self.assertEqual(np.asarray(im)[..., 3].max(), star.max())
        faint = np.where(star > 0, 12, 0).astype(np.uint8)               # too faint to tell: as it is
        p, _how, kept, big, _said = self.go(faint, 2, 0x100)
        self.assertEqual(kept[p["file"]], big)

    def test_a_packed_one_gets_only_another_alpha(self):
        """a DXT5 of the PC's: the colours stay to the last bit, with all its smaller copies"""
        a = np.dstack([np.full((256, 256, 3), 90, np.uint8), self.HOLED.repeat(2, 0).repeat(2, 1) // 2])
        a[..., 0] += np.arange(256, dtype=np.uint8)[:, None] // 32
        body, x = b"", a
        while True:
            body += dxt._body(x, "dxt5")
            if max(x.shape[:2]) == 1:
                break
            x = dxt.smaller(x)
        head = bytearray(128)
        head[:4], head[84:88] = b"DDS ", b"DXT5"
        for at, v in ((4, 124), (8, 0x21007), (12, 256), (16, 256), (28, 9), (76, 32), (80, 4), (108, 0x400000 | 0x1008)):
            struct.pack_into("<I", head, at, v)
        big, kept = bytes(head) + body, {}

        def keep(b, ending):
            kept["x%d" % len(kept) + ending] = b
            return "x%d" % (len(kept) - 1) + ending
        own = np.dstack([np.full((128, 128, 3), 90, np.uint8), self.HOLED])
        t = picture.table("t1", fix.with_picture([(0, FLAG | 0x100, gf.quad(0, 0, 254, 254))], [[0]], [0], [own]), (), lambda n: big if n == 0 else None, keep)
        p = t["pics"][0]
        self.assertEqual((p["w"], p["file"][-4:], p.get("alpha")), (256, ".dds", None))
        got = kept[p["file"]]
        self.assertEqual((got[:128], len(got)), (big[:128], len(big)))
        v, w = (np.frombuffer(b[128:], "<u4").reshape(-1, 4) for b in (big, got))
        np.testing.assert_array_equal(v[:, 2:], w[:, 2:])
        with Image.open(io.BytesIO(got)) as im:
            self.assertEqual(np.unique(np.asarray(im)[..., 3]).tolist(), [0, 176])

    def test_a_shape_whose_doubled_holes_do_not_fit_stays_as_it_is(self):
        """half the alpha, as it seems, but its holes lie elsewhere: under the limit without doubling, so it is taken as it came, and not refused"""
        star = np.where(np.abs(np.arange(128) - 64) < 14, self.FLAT, 0).astype(np.uint8)
        p, _how, kept, big, said = self.go(star, 2, 0x100, change=lambda a: np.roll(a, 2, 1))
        self.assertEqual((p["w"], said), (256, ""))
        self.assertEqual(kept[p["file"]], big)

    def test_looked_at_once(self):
        calls, real = [], picture._Pictures.unlike

        def unlike(a, big):
            calls.append(1)
            return real(a, big)
        with mock.patch.object(picture._Pictures, "unlike", staticmethod(unlike)):
            self.go(np.where(np.abs(np.arange(128) - 64) < 14, self.FLAT, 0).astype(np.uint8), 2, 0x100)
        self.assertEqual(len(calls), 2)                                 # as it is, and doubled

    def test_who_stays_out(self):
        other = np.roll(self.HOLED, 40, 1)
        few = self.HOLED.copy()
        few[:, 48:50] = 0
        for name, a in (("another colour", dict(own=self.FLAT, big=2, colour=190)), ("a quarter", dict(own=self.FLAT, big=5)), ("other holes", dict(own=self.HOLED, big=2, change=lambda _a: other // 2)),
                        ("holes a little larger", dict(own=self.HOLED, big=2, change=lambda _a: few // 2))):
            with self.subTest(name):
                p, *_, said = self.go(**a)
                self.assertEqual((p["w"], "alpha" in p), (128, False))
                self.assertIn("the PC's picture 0 is not used", said)
        self.assertEqual(self.go(self.FLAT, 1)[0].get("alpha"), None)    # one that fits is taken as ever


class Bake(unittest.TestCase):
    def go(self, files, rows=(AREA,), ps2=False):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        for rel, b in files.items():
            p = os.path.join(d.name, "kh2", rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(b)
        out, said = os.path.join(d.name, "town"), io.StringIO()
        with contextlib.redirect_stdout(said):
            bake.bake(os.path.join(d.name, "kh2"), out, ps2, rows)
        return out, said.getvalue()

    def test_two_areas_share_their_pictures(self):
        two = AREA._replace(key="t2", map="p/original/map/t2.map")
        ard = fix.spawns([(0, 0, 0, 0, 0)])
        out, said = self.go({AREA.map: area(), two.map: area(), AREA.ard: ard}, (AREA, two))
        self.assertEqual(sorted(os.listdir(out)), ["made.json", "pics", "t1", "t2"], said)
        self.assertEqual(len(os.listdir(os.path.join(out, "pics"))), 4)

    def test_ground_without_a_picture_stays(self):
        ard, broken = fix.spawns([(0, 0, 0, 0, 0)]), fix.with_picture(ROWS, [[0]], FLAGS, IMAGES)
        out, said = self.go({AREA.map: broken, AREA.ard: ard})
        self.assertEqual(sorted(os.listdir(out)), ["made.json", "t1"])
        self.assertEqual(os.listdir(os.path.join(out, "t1")), ["ground.json"])
        self.assertIn("Twilight Town: the Test Square has no pictures in this build: it is shown in plain colours\n", said)

    def test_a_broken_table_costs_one_area(self):
        """a number JSON has no word for, whatever put it there: no half file, and the other area's pictures stay; half a file on the drive ends nothing either"""
        two, ard, real = AREA._replace(key="t2", map="p/original/map/t2.map"), fix.spawns([(0, 0, 0, 0, 0)]), picture.table

        def table(key, *a, **k):
            t = real(key, *a, **k)
            if key == "t1":
                t["sky"].append({"move": [float("inf"), 0]})
            return t
        with mock.patch.object(bake.picture, "table", table):
            out, said = self.go({AREA.map: area(), two.map: area(), AREA.ard: ard}, (AREA, two))
        self.assertEqual(os.listdir(os.path.join(out, "t1")), ["ground.json"], said)
        self.assertEqual(len(os.listdir(os.path.join(out, "pics"))), 4)
        self.assertEqual(said.count("has no pictures in this build"), 1)
        with open(os.path.join(out, "t1", "picture.json"), "w") as f:
            f.write('{"pics": [')
        with contextlib.redirect_stdout(io.StringIO()):
            bake._tidy(out, ["t1", "t2"])
        self.assertEqual(len(os.listdir(os.path.join(out, "pics"))), 4)

    def test_a_disc_build_never_takes_a_bigger_one(self):
        f = io.BytesIO()
        Image.new("RGB", (512, 512), (100, 50, 25)).save(f, "PNG")
        files = {AREA.map: area(), AREA.ard: fix.spawns([(0, 0, 0, 0, 0)]), AREA.hd(0): f.getvalue()}
        for ps2, end in ((True, ".png"), (False, ".dds")):
            out, _ = self.go(files, ps2=ps2)
            with open(os.path.join(out, "t1", "picture.json"), encoding="utf-8") as g:
                self.assertEqual(json.load(g)["pics"][0]["file"][-4:], end)

    def test_a_picture_that_cannot_be_deleted_ends_nothing(self):
        with tempfile.TemporaryDirectory() as out, mock.patch.object(bake.os, "remove", side_effect=PermissionError("in use")), contextlib.redirect_stdout(io.StringIO()) as said:
            os.makedirs(os.path.join(out, "pics"))
            open(os.path.join(out, "pics", "old.png"), "wb").close()
            bake._tidy(out, [])
        self.assertIn("old.png", said.getvalue())

    def test_hd_names(self):
        self.assertEqual(AREA.hd(12), "p/remastered/map/t1.map/-12.dds")


CLOSED = ["tt%02d" % n for n in (9, 17, 19, 21, 22, 23, 26, 29, 30, 31, 36, 37, 38, 39)]        # no sky to be seen in them (DATA)


@unittest.skipUnless(os.path.isdir(os.path.join(os.environ.get("GMODSORA_BAKE", ""), "town")), "GMODSORA_BAKE is not set, or a build older than the town")
class Real(unittest.TestCase):
    def test_every_area(self):
        for key in areas.AREAS:
            with open(os.path.join(os.environ["GMODSORA_BAKE"], "town", key, "picture.json"), encoding="utf-8") as f:
                t = json.load(f)
            self.assertGreater(len(t["layers"]), 100)
            self.assertTrue(t["fog"] and len(t["light"]) == 16, key)
            self.assertEqual(bool(t["sky"]), key not in CLOSED, key)
            s = t["shade"]
            self.assertTrue(len(s["faces"]) >= 40 and 0 < s["after"] < len(t["layers"]), key)       # DATA: 40 (White Room) to 4464 (Tram Common)
            with open(os.path.join(os.environ["GMODSORA_BAKE"], "town", key, "ground.json"), encoding="utf-8") as f:
                self.assertEqual(len(s["levels"]), len(json.load(f)["light"]), key)           # one for each; none where the area has no light part: all of it is the street (level 0)
            self.assertTrue({f[0] for f in s["faces"]} <= {0, 1, 2, 3, 4, 5, 6, 7}, key)
            for p in t["pics"]:
                self.assertTrue(p["w"] & p["w"] - 1 == 0 and p["h"] & p["h"] - 1 == 0, p)


if __name__ == "__main__":
    unittest.main()
