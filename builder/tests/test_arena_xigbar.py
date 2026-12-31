"""Data Xigbar's room and its shapes: builder/arena/xigbarroom.py. A made-up room file only: its sizes are not KH2's.

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_arena_xigbar.py
With the player's own files (never in git): GMODSORA_GLASS_KH2 = an extract with kh2_fifth/original/map/eh10.map (+ its remastered pictures);
GMODSORA_GLASS_PS2 = the same from the disc.
"""
import json
import math
import os
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
sys.path.insert(0, HERE)
import glassfix as gf  # noqa: E402
import townfix as tf  # noqa: E402
from PIL import Image  # noqa: E402
from arena import depthsbake, xigbarroom as xr  # noqa: E402

BODY, SOLID, FLOOR, CAMERA = 0x172, 0x1F2, 0x3F1, 0x803F1
GREY = (128, 128, 128, 128)
SHADE, CLEAR, FLAG, MOVES = 0x4000, 0x4101, 0x4001, 1 << 1
HIGH = 1000.0


def upright(line, group, flag=BODY, out=False, top=HIGH, foot=0.0):
    """walls along a closed line of KH2's (x, z), counterclockwise as x, z are drawn; they look into it, or out of it (a hole)"""
    rows = []
    for (x0, z0), (x1, z1) in zip(line, line[1:] + line[:1]):
        n = np.array([-(z1 - z0), 0, x1 - x0], float) / math.hypot(x1 - x0, z1 - z0) * (-1 if out else 1)
        rows.append(([(x0, foot, z0), (x1, foot, z1), (x1, -top, z1), (x0, -top, z0)], tuple(n), flag, group << 8))
    return rows


def box(x0, z0, x1, z1):
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


def ground(group, *boxes, y=0.0):
    return [(tf.flat(*b, y=y), tf.UP, FLOOR, group << 8) for b in boxes]


U = [(-400, -300), (400, -300), (400, 300), (200, 300), (200, -100), (-200, -100), (-200, 300), (-400, 300)]


def body():
    """group 2 with 8 the plain floor 4000 x 2000 with two doors, 4 one hole, 7 a hole like a U, 3 a strip beside the middle, 6 a square; 0 the hall round it"""
    p = upright(box(-2000, -1000, 2000, 1000), 2)
    split = lambda f, a, b: ([(a, 0, f[0][0][2]), (b, 0, f[0][0][2]), (b, -HIGH, f[0][0][2]), (a, -HIGH, f[0][0][2])], *f[1:3])   # noqa: E731
    plain = [p[1], p[3]] + [(*split(p[k], *x), g << 8) for k in (0, 2) for x, g in (((-2000, -250), 2), ((-250, 250), 8), ((250, 2000), 2))]
    return (plain + ground(2, (-2000, -1000, 2000, 1000)) +
            upright(box(-800, -900, 800, 900), 4) + upright(box(300, -200, 500, 100), 4, out=True) + upright(box(310, -190, 490, 90), 4, SOLID, top=0.0, foot=80.0) +
            ground(4, (-800, -900, 300, 900), (500, -900, 800, 900), (300, -900, 500, -200), (300, 100, 500, 900)) +
            upright(box(-800, -900, 800, 900), 7) + upright(U, 7, out=True) +
            ground(7, (-800, -900, 800, -300), (-800, 300, 800, 900), (-800, -300, -400, 300), (400, -300, 800, 300), (-200, -100, 200, 300)) +
            upright(box(-1800, -300, 1800, 500), 3) + ground(3, (-1800, -300, 1800, 500)) + upright(box(-600, -600, 600, 600), 6) + ground(6, (-600, -600, 600, 600)) +
            upright(box(-2500, -2500, 2500, 2500), 0, SOLID, top=3000.0) +
            upright(box(-2600, -2600, 2600, 2600), 0, SOLID, out=True, top=3000.0) + upright(box(-9000, -9000, 9000, 9000), 0, SOLID, top=3000.0) +
            upright(box(-2300, -2300, 2300, 2300), 0, BODY, top=3000.0, foot=-1500.0) + upright(box(-700, -700, 700, 700), 1, SOLID))


def flat(x0, z0, x1, z1, y, colour=GREY):
    """a level piece in KH2's x, z (the model's z runs the other way)"""
    return gf.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], [(x0, y, -z0), (x1, y, -z0), (x0, y, -z1), (x1, y, -z1)], [colour] * 4)


def side(z, half=2500.0, top=4000.0, colour=GREY):
    return gf.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], [(-half, -500, -z), (half, -500, -z), (-half, top, -z), (half, top, -z)], [colour] * 4)


def plain(*c):
    return np.full((gf.SIZE, gf.SIZE, len(c)), c, np.uint8)


def pictures():
    """0 floor, 1 wall, 2 a grating: half of it holes"""
    grating = plain(40, 60, 90, 255)
    grating[64:, :, 3] = 0
    return [plain(10, 20, 30), plain(90, 80, 70), grating]


PIECES = [(1, FLAG, side(2500.0)),                                                      # 0 a wall of the hall, ahead
          (1, FLAG, side(2700.0, 500.0, 2000.0)),                                       # 1 behind it: nobody sees it
          (2, FLAG, side(-2400.0)),                                                     # 2 a grating behind
          (1, FLAG, side(-2700.0)),                                                     # 3 .. and what one sees through it
          (0, CLEAR | MOVES, flat(-900, 1500, 900, 1600, 300.0, (128, 128, 128, 64))),  # 4 see-through, moves
          (1, FLAG, side(-6000.0, 6000.0, 9000.0)),                                     # 5 far
          (0, FLAG, flat(-100, 1500, 100, 1600, 500.0)),                                # 6 of 11, which is not there
          (0, SHADE, flat(-2000, -1000, 2000, 1000, 0.0, (100, 90, 80, 128))),          # 7 plain
          (0, SHADE, flat(-800, -900, 300, 900, 0.0)), (1, FLAG, flat(300, -200, 500, 100, -100.0)),   # 8, 9 holes and what is down there
          (0, SHADE, flat(-800, 300, 800, 900, 0.0)), (0, SHADE, flat(-1800, -300, 1800, 500, 0.0)), (0, SHADE, flat(-600, -600, 600, 600, 0.0))]   # 10 beam, 11 strip, 12 square
BRIDGE = (0, SHADE, flat(-250, 1000, 250, 1800, 0.0))
LISTS = ((0, 1, 2, 3, 4, 5), (6,), (7,), (8, 9), (10,), (11,), (12,))
NUMBERS = (0, 11, 2, 4, 7, 3, 6)


def room(faces=None, camera=None, pieces=PIECES, light=True, lists=LISTS):
    own = [(4, "MAP", tf.model(pieces, lists)), (7, "MAP", gf.tim(pictures(), [(0.001, 0.0)])), (5, "eh_1", tf.doct([n << 8 for n in NUMBERS])),
           (6, "ID_e", tf.coct(faces or body())), (11, "CH_e", tf.coct(camera or upright(box(-3000, -3000, 3000, 3000), 0, CAMERA, foot=100.0, top=3000.0))),
           (4, "SK0", gf.model([(0, 0x1801 | 0x100 | 0x40, flat(-70000, 60000, 70000, 60001, 9000.0)), (0, 0x1401, flat(-90000, -90000, 90000, 90000, 50000.0))])),
           (7, "SK0", gf.tim([plain(200, 100, 50)]))]
    return tf.bar(own + ([(14, "eh_1", tf.light()), (15, "COL_", tf.coct([(tf.flat(-100, -100, 100, 100, -300.0), tf.UP, 1, 0, 2)]))] if light else []))


def pairs(v, n=2):
    return np.reshape(v, (-1, n)).tolist()


class Temp(unittest.TestCase):
    def bake(self, data=None):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        p = os.path.join(t.name, *xr.MAP.split("/"))
        os.makedirs(os.path.dirname(p))
        with open(p, "wb") as f:
            f.write(room() if data is None else data)
        lines = []
        e = xr.bake(t.name, t.name, True, lines.append)
        return e, t.name, lines


class Lines(unittest.TestCase):
    def test_walls_in_any_order_make_closed_lines_with_corners_only(self):
        sq = [(0, 0), (5, 0), (10, 0), (10, 10), (0, 10)]                    # (5, 0): nothing turns there
        small = [(2, 2), (2, 4), (4, 4), (4, 2)]
        walls = [(a, b) for q in (small, sq) for a, b in zip(q, q[1:] + q[:1])]
        walls = [w[::-1] if i % 2 else w for i, w in enumerate(walls)][::-1]
        big, hole = xr.loops(walls)
        self.assertEqual((sorted(map(tuple, big.tolist())), len(hole)), ([(0, 0), (0, 10), (10, 0), (10, 10)], 4))
        for q in (big, hole):                                               # counterclockwise from above: ahead x left
            self.assertGreater(xr._area(q), 0)

    def test_a_gap_is_told(self):
        for walls in ([], [((0, 0), (9, 0)), ((9, 0), (9, 9)), ((9, 9), (0, 9))]):
            with self.assertRaisesRegex(ValueError, "gap"):
                xr.loops(walls)

    def test_places_for_eight(self):
        line = [-600, -300, -600, 300, 600, 300, 600, -300]
        s = {"line": line, "holes": [[-100, -50, -100, 50, 100, 50, 100, -50]], "sora": [0, 0, -200], "boss": [0, 200, 200], "friends": [[-100, 0, -250], [100, 0, -250]]}
        got = xr.party(s)
        self.assertEqual(got[:3], [[0, 0, -200], [-100, 0, -250], [100, 0, -250]])
        self.assertEqual(len(got), 8)
        p = np.array(got, float)[:, (0, 2)]
        self.assertGreaterEqual(min(np.hypot(*(a - b)) for i, a in enumerate(p) for b in p[:i]), xr.GAP)
        self.assertTrue((np.abs(p[:, 0]) <= 550).all() and (p[:, 1] >= -250).all() and (p[:, 1] <= -100).all())   # 50 from the walls and the hole, none before Sora
        with self.assertRaisesRegex(ValueError, "no room"):
            xr.party(dict(s, line=[-160, -300, -160, 300, 160, 300, 160, -300]))
        with self.assertRaisesRegex(ValueError, "in a wall"):
            xr.party(dict(s, sora=[0, 0, 0]))


class Shapes(Temp):
    @classmethod
    def setUpClass(cls):
        t = tempfile.TemporaryDirectory()
        cls.addClassCleanup(t.cleanup)
        p = os.path.join(t.name, *xr.MAP.split("/"))
        os.makedirs(os.path.dirname(p))
        with open(p, "wb") as f:
            f.write(room())
        cls.lines, cls.out = [], t.name
        cls.e = xr.bake(t.name, t.name, True, cls.lines.append)
        cls.s = cls.e["shapes"]

    def test_all_five(self):
        self.assertEqual(self.lines, [])
        self.assertEqual([(n, s["bg"], s["shown"]) for n, s in self.s.items()],
                         [("plain", 2, [0, 2, 8, 10, 62]), ("holes", 4, [0, 4, 10, 62]), ("beam", 7, [0, 7, 10, 62]), ("strip", 3, [0, 3, 10, 62]), ("square", 6, [0, 6, 10, 62])])
        self.assertEqual((self.e["source"], self.e["r"], self.e["middle"], self.e["back"]), ("ps2", round(max(self.s["plain"]["edge"])), [0, 0], [0, 0, 0]))
        json.dumps(self.e)                                                   # plain numbers only

    def test_edges_and_holes(self):
        """left = -x"""
        get = lambda n: (sorted(pairs(self.s[n]["line"])), [sorted(pairs(h)) for h in self.s[n]["holes"]])   # noqa: E731
        rect = lambda a, b, c, d: sorted([[a, b], [a, d], [c, b], [c, d]])   # noqa: E731
        self.assertEqual(get("plain"), (rect(-2000, -1000, 2000, 1000), []))
        self.assertEqual(get("holes"), (rect(-800, -900, 800, 900), [rect(-500, -200, -300, 100)]))
        self.assertEqual(get("strip"), (rect(-1800, -300, 1800, 500), []))
        self.assertEqual(get("beam")[1], [sorted([-x, z] for x, z in U)])
        self.assertEqual({n: len(s["walls"]) for n, s in self.s.items()}, {"plain": 8, "holes": 8, "beam": 12, "strip": 4, "square": 4})
        self.assertEqual({s["high"] for s in self.s.values()}, {1000})

    def test_72_distances(self):
        s = self.s["strip"]["edge"]
        self.assertEqual((len(s), s[0], s[18], s[36], s[54]), (72, 500, 1800, 300, 1800))   # ahead, left, behind, right
        self.assertAlmostEqual(self.s["square"]["edge"][5], 600 / math.cos(math.radians(25)), delta=0.06)

    def test_walls_look_to_where_one_walks(self):
        for n, s in self.s.items():
            line, holes = np.reshape(s["line"], (-1, 2)), [np.reshape(h, (-1, 2)) for h in s["holes"]]
            for w in s["walls"]:
                p = np.array(w, float).reshape(-1, 3)[:, [2, 0, 1]]          # ahead, left, up: right-handed
                k = np.cross(p[1] - p[0], p[2] - p[0])
                q = p.mean(0) + k / np.linalg.norm(k)
                self.assertTrue(xr.inside(line, q[[1, 0]]) and not any(xr.inside(h, q[[1, 0]]) for h in holes), (n, w))

    def test_the_floor_is_what_the_walls_enclose(self):
        for s in self.s.values():
            pieces = [np.reshape(q, (-1, 2)).astype(float) for q in s["floor"]]
            self.assertTrue(all(xr._area(q) > 0 for q in pieces))
            self.assertAlmostEqual(sum(map(xr._area, pieces)), xr._area(np.reshape(s["line"], (-1, 2))) - sum(xr._area(np.reshape(h, (-1, 2))) for h in s["holes"]))

    def test_places(self):
        self.assertEqual((self.s["strip"]["sora"], self.s["strip"]["boss"]), ([1200, 0, 150], [-1200, 200, 150]))   # KH2's x -1200 is on the left
        self.assertEqual((self.s["plain"]["after"], self.e["scope"]), ([0, 250, 0], {"rifle": [0, 0, 550], "ledge": [0, 800, 1900]}))
        for s in self.s.values():
            self.assertEqual((s["party"][0], s["party"][1:3], len(s["party"])), (s["sora"], s["friends"], 8))

    def test_what_stops_attacks(self):
        """the hall's walls that look at the fight; not the unseen ones, not their backs, not what is far; a hole's own sides with its shape"""
        r = [np.reshape(f, (-1, 3)) for f in self.e["rock"]]
        self.assertEqual([sorted({abs(v) for v in f[:, (0, 2)].ravel()}) for f in r], [[2500]] * 4)
        self.assertEqual({n: len(s["rock"]) for n, s in self.s.items()}, {"plain": 0, "holes": 4, "beam": 0, "strip": 0, "square": 0})

    def test_a_broken_shape_costs_itself_the_plain_floor_the_room(self):
        gone = lambda g: [f for i, f in enumerate(body()) if not (f[3] == g << 8 and f[2] == BODY and f[1][0] == 1)]   # noqa: E731
        e, _, lines = self.bake(room(faces=gone(3)))
        self.assertEqual((list(e["shapes"]), len(lines)), (["plain", "holes", "beam", "square"], 1))
        self.assertIn("strip", lines[0])
        with self.assertRaisesRegex(ValueError, "gap"):
            self.bake(room(faces=gone(2)))
        bad = [f for f in body() if not (f[3] == 6 << 8 and f[2] == FLOOR)]
        for floor, why in ((ground(6, (-600, -600, 600, 0)), "do not fit"), (ground(6, (-600, -600, 600, 600), y=-40.0), "height 0")):
            e, _, lines = self.bake(room(faces=bad + floor))
            self.assertNotIn("square", e["shapes"])
            self.assertIn(why, lines[0])

    # ---- the drawing
    def test_layers(self):
        got = [(l["part"], l["solid"], l["add"], l["shade"], len(l["tris"]) // 27, l["u"]) for l in self.e["layers"]]
        self.assertEqual(sorted(got), sorted([("sky", True, False, False, 2, 0), ("sky", False, True, False, 2, 0),
                                              ("near", True, False, False, 4, 0),       # the wall ahead and the one behind the grating; not what is hidden
                                              ("near", True, False, False, 2, 0),       # the grating
                                              ("near", False, False, False, 2, 0.001), ("far", True, False, False, 2, 0)]))
        self.assertEqual([[(l["part"], l["shade"], len(l["tris"]) // 27) for l in s["layers"]] for s in self.s.values()],
                         [[("floor", True, 2)], [("floor", True, 2), ("near", False, 2)], [("floor", True, 2)], [("floor", True, 2)], [("floor", True, 2)]])

    def test_the_bridges_of_the_scenes(self):
        """D-BOSS-683: number 1 is drawn before and after the fight alone"""
        self.assertNotIn("story", self.e)                                      # (a room without them)
        with mock.patch.object(sys.modules[__name__], "NUMBERS", NUMBERS + (1,)):
            e, _, lines = self.bake(room(pieces=PIECES + [BRIDGE], lists=LISTS + ((13,),)))
        self.assertEqual((lines, [(l["part"], l["solid"], len(l["tris"]) // 27) for l in e["story"]]), ([], [("near", True, 2)]))
        t = np.reshape(e["story"][0]["tris"], (-1, 9))
        self.assertEqual((t[:, 0].min(), t[:, 0].max(), t[:, 2].min(), t[:, 2].max()), (-250, 250, 1000, 1800))
        self.assertEqual([len(e[k]) for k in ("layers", "shapes")], [len(self.e[k]) for k in ("layers", "shapes")])

    def test_a_shape_is_drawn_where_its_walls_are(self):
        t = np.reshape(self.s["holes"]["layers"][1]["tris"], (-1, 9))        # down in the hole
        self.assertEqual((t[:, 0].min(), t[:, 0].max(), t[:, 2].min(), t[:, 2].max()), (-500, -300, -200, 100))

    def test_pictures(self):
        rows = self.e["pics"]
        self.assertEqual([p["cut"] for p in rows].count(True), 1)
        self.assertTrue(all(0 <= l["pic"] < len(rows) for l in self.e["layers"] + [l for s in self.s.values() for l in s["layers"]]))
        k = self.s["plain"]["layers"][0]["pic"]
        self.assertEqual(np.asarray(Image.open(os.path.join(self.out, rows[k]["pic"])))[0, 0].tolist(), [10, 20, 30])

    def test_light_haze_and_camera(self):
        self.assertEqual((self.e["light"]["colours"][2], self.e["light"]["faces"][0][0], len(self.e["cam"]), self.e["cam"][0]), ([2, 4, 6, 128], 2, 72, 3000))
        self.assertEqual(self.e["haze"], {"rgb": [10, 20, 30], "near": 254, "far": 2540, "ends": [100, 200]})
        wall = upright(box(-3000, -3000, 3000, 3000), 0, CAMERA, foot=100.0, top=3000.0)
        door = [([(a, y, z) for a, y, z in zip(x, (100, 100, -3000, -3000), (-3000,) * 4)], (0, 0, 1), CAMERA, 0) for x in ((-3000, -90, -90, -3000), (90, 3000, 3000, 90))]
        e, _, lines = self.bake(room(camera=wall[1:] + door))
        self.assertEqual((e["cam"][36], lines), (e["cam"][35], []))           # an open door is as far as what is beside it
        self.assertNotIn("mesh", e)                                            # no wall so near that an eye gets to it: `cam` does
        lean = [([(-500, -500, 500, 500), (0, -900, -900, 0), (900, 1300, 1300, 900)], (0, -.4, -.9), CAMERA, 0),                    # reached: it leans away
                ([(-500, -500, 500, 500), (0, -900, -900, 0), (9000, 9000, 9000, 9000)], (0, 0, -1), CAMERA, 0),                   # nobody's eye gets there
                ([(-500, 500, 500, -500), (0, 0, 0, 0), (-500, -500, 500, 500)], (0, -1, 0), CAMERA, 6 << 8)]                            # the square's own floor
        lean = [([(x, y, z) for x, y, z in zip(*p)], n, f, g) for p, n, f, g in lean]
        e, _, lines = self.bake(room(camera=wall + lean))
        self.assertEqual((len(e["mesh"]), len(e["shapes"]["square"]["mesh"]), len(e["shapes"]["plain"]["mesh"]), lines), (1, 1, 0, []))
        q = np.reshape(e["mesh"][0], (-1, 3))
        self.assertEqual({tuple(p) for p in q.tolist()}, {(500, 0, 900), (-500, 0, 900), (500, 900, 1300), (-500, 900, 1300)})
        self.assertLess(np.cross(q[2] - q[0], q[3] - q[1])[2], 0)              # its corners' turn tells the open side: toward the middle
        e, _, lines = self.bake(room(camera=wall[:3]))
        self.assertEqual(("cam" in e, len(lines), len(e["shapes"])), (False, 1, 5))


class Seen(unittest.TestCase):
    def test_hidden_seen_through_and_behind_the_eye(self):
        quad = lambda z, h: [[(-h, -h, z), (h, -h, z), (h, h, z)], [(-h, -h, z), (h, h, z), (-h, h, z)]]   # noqa: E731
        pos = np.array(quad(100, 50) + quad(200, 40) + quad(300, 400) + quad(-100, 10) + quad(90, 5), float)
        own = np.repeat([7, 8, 9, 10, 11], 2)
        hides = np.repeat([True, True, True, True, False], 2)
        self.assertEqual(xr.seen(pos, own, hides, [(0, 0, 0)], 64), {7, 9, 10, 11})
        self.assertEqual(xr.seen(pos, own, ~np.isin(own, (7, 11)), [(0, 0, 0)], 64), {7, 8, 9, 10, 11})


class Eyes(unittest.TestCase):
    def test_what_only_a_camera_beyond_the_floor_sees_stays(self):
        """the player's camera is out there when he stands at the edge (DATA: a slab at the hall's side was missing)"""
        line = [-1000, -500, -1000, 500, 1000, 500, 1000, -500]
        quad = lambda x, z0, z1: [[(x, 0, z0), (x, 900, z0), (x, 900, z1)], [(x, 0, z0), (x, 900, z1), (x, 0, z1)]]   # noqa: E731
        wall = lambda z: [[(-3000, -100, z), (-3000, 2000, z), (3000, 2000, z)], [(-3000, -100, z), (3000, 2000, z), (3000, -100, z)]]   # noqa: E731
        pos = np.array(quad(1500, 700, 900) + wall(520) + wall(1100), float)   # the slab, a wall that hides it from everywhere over the floor and one from the ledge
        own, hides = np.repeat([0, 1, 2], 2), np.ones(6, bool)
        over = [e for e in xr.eyes(line) if abs(e[0]) <= 1000 and abs(e[2]) <= 500]
        self.assertNotIn(0, xr.seen(pos, own, hides, over + [xr.place(xr.LEDGE)]))
        self.assertIn(0, xr.seen(pos, own, hides, xr.eyes(line)))


class Real(unittest.TestCase):
    def test_the_room(self):
        got = {}
        for ps2, env in ((False, "GMODSORA_GLASS_KH2"), (True, "GMODSORA_GLASS_PS2")):
            root = os.environ.get(env, "")
            with self.subTest(env):
                if not os.path.isfile(os.path.join(root, *xr.MAP.split("/"))):
                    self.skipTest(env + " not set, or without Xigbar's room")
                with tempfile.TemporaryDirectory() as out:
                    lines = []
                    e = got[ps2] = xr.bake(root, out, ps2, lines.append)
                self.assertEqual((lines, list(e["shapes"])), ([], list(xr.SHAPES)))
                self.assertEqual([len(s["holes"]) for s in e["shapes"].values()], [0, 4, 1, 0, 0])
                self.assertEqual(sum(len(l["tris"]) // 27 for l in e["layers"] if l["part"] == "sky"), 780)
                self.assertTrue({"cam", "light", "haze", "story"} <= set(e))
        if len(got) == 2:                                                    # the same room, but for the pictures
            for e in got.values():
                e.pop("source")
                e["pics"] = [(p["turn"], p["cut"]) for p in e["pics"]]
            self.assertEqual(got[False], got[True])


if __name__ == "__main__":
    unittest.main()
