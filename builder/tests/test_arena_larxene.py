"""Larxene's room (builder/arena/larxeneroom.py): its floor, sky, pillars, walls and places. Made-up room files only.

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_arena_larxene.py
With the player's own files (never in git): GMODSORA_LARXENE_KH2 = an extract with kh2_fifth/original/map/hb33.map (+ its remastered pictures);
GMODSORA_LARXENE_PS2 = the same from the disc.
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
sys.dont_write_bytecode = True
sys.path[:0] = [os.path.normpath(os.path.join(HERE, "..")), HERE]
import glassfix as gf  # noqa: E402
import objfix as ofix  # noqa: E402
import test_depthsbake as deep  # noqa: E402
import townfix as tf  # noqa: E402
from PIL import Image  # noqa: E402
from arena import larxeneroom as room  # noqa: E402

plain = deep.plain
S = math.sqrt(0.5)
FLOOR, SOLID, CLEAR, MOVES = 0x4000, 0x4001, 0x101, 1 << 1     # flags of a piece: shadows lie on it; not; see-through (order 0); its picture moves
BODY, SHOT, CAMERA = 0x172, 0x82, 0x3F0
HOLED = plain(40, 60, 90, 255)
HOLED[64:, :, 3] = 0


def ring(r, flag, group, n=24, top=2000.0):
    """n upright faces round the middle, corners r away, the first one on the x axis"""
    p = [(r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n)) for k in range(n)]
    out = []
    for (a, b), (c, d) in zip(p, p[1:] + p[:1]):
        m = np.array([-(a + c), 0, -(b + d)])
        out.append(([(a, 30, b), (c, 30, d), (c, -top, d), (a, -top, b)], tuple(m / np.linalg.norm(m)), flag, group << 8))
    return out


def body():
    shot = ([(-50, 0, 850), (50, 0, 850), (50, -600, 850), (-50, -600, 850)], (0, 0, -1), SHOT, 1 << 8)
    return ring(800, BODY, 1) + ring(500, BODY, 2) + [shot]     # group 2 is another fight's


def flat(x0, z0, x1, z1, y, colour=(128, 128, 128, 128)):
    return gf.quad(x0, z0, x1, z1, y, colour)


PIECES = [(0, CLEAR | 1 << 10 | MOVES, flat(-3000, -3000, 3000, 3000, 2500.0, (80, 80, 80, 64))),   # 0 a cloud, order 1
          (1, CLEAR, flat(-3500, -3500, 3500, 3500, 2600.0)),                                       # 1 one behind it, order 0, later in the file
          (0, SOLID, flat(-4000, -4000, 4000, 4000, 4000.0)),                                       # 2 the dome
          (1, FLOOR, flat(-700, 100, 700, 800, 0.0, (90, 80, 70, 128))),                            # 3 his floor
          (0, FLOOR, flat(-1000, -1000, 1000, 1000, 0.0))]                                          # 4 the floor of another fight


def pillar(scroll=1):
    """a solid side whose corners have x 0 .. 10, z -20, up 0 .. 600, and a see-through one round it, whose picture moves"""
    side = ofix.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], [(0, 0, -20), (10, 0, -20), (0, 600, -20), (10, 600, -20)], [(60, 60, 60, 128)] * 4, [4])
    return ofix.model([(1, [(side, [0])]), (0, [(side, [0])])], attr=[0, 1 | 1 << 21 | scroll << 22])


def places(**k):
    row = lambda x, z, yaw, group=1: ofix.at(x, 0, z, yaw=yaw, motion=-1, group=group, **k)   # noqa: E731
    return ofix.places(row(0, 900, 0), row(-900, 0, -math.pi / 2), row(0, 1100, 0, 2))


def data(pieces=None, lists=((0, 1, 2), (3,), (4,)), faces=None, camera=None, things=None):
    own = [(4, "MAP", tf.model(pieces or PIECES, lists)), (7, "MAP", gf.tim([plain(10, 20, 30, 255), HOLED], [(0.001, 0.002)])), (5, "hb_3", tf.doct([0, 1 << 8, 2 << 8])),
           (6, "ID_h", tf.coct(faces or body())), (11, "CH_h", tf.coct(camera or ring(1200, CAMERA, 1)))]
    m, at = things or (pillar(), places())
    return tf.bar(own + [(21, "out", at), (4, "BOB", m), (7, "BOB", gf.tim([HOLED, plain(200, 190, 180, 255)], [(0.003, 0.0)])), (30, "BOB", b"")])


def extract(root, b=None, hd=False):
    p = os.path.join(root, *room.MAP.split("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(data() if b is None else b)
    if hd:                                                             # the PC's files: numbered through both picture parts, twice as large
        os.makedirs(os.path.join(root, *os.path.dirname(room.HD).split("/")), exist_ok=True)
        for k, a in enumerate([plain(10, 20, 30, 255), HOLED, HOLED, plain(200, 190, 180, 255)]):
            with open(os.path.join(root, *(room.HD % k).split("/")), "wb") as f:
                f.write(deep.dds(np.repeat(np.repeat(a, 2, 0), 2, 1)))
    return root


class Temp(unittest.TestCase):
    def bake(self, b=None, ps2=True):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        out, lines = os.path.join(t.name, "o"), []
        os.makedirs(out)
        e = room.bake(extract(t.name, b, not ps2), out, ps2, lines.append)
        json.dumps(e, allow_nan=False)
        return e, out, lines

    def corners(self, l):
        return np.array(l["tris"], float).reshape(-1, 9)


class Walls(Temp):
    def test_the_edge_is_the_wall_of_her_group_seen_from_the_middle(self):
        e, _, lines = self.bake()
        self.assertEqual((len(e["edge"]), len(e["cam"]), e["middle"], e["r"], lines), (72, 72, [0, 0], 800, []))
        side = 800 * math.cos(math.radians(7.5))                       # 24 sides: the corners lie every 15 degrees
        for k in range(72):
            self.assertAlmostEqual(e["edge"][k], side / math.cos(math.radians(5 * k % 15 - 7.5)), delta=0.11)

    def test_straight_ahead_is_from_soras_place_to_hers(self):
        """a wall that stands only on KH2's (-1, -1) is ahead, one on (+1, -1) is to the left"""
        def across(x, z, d):                                           # a face at distance d in the direction x, z
            c, w = np.array([x, z]) * d, np.array([-z, x]) * 60
            a, b = c - w, c + w
            return ([(a[0], 30, a[1]), (b[0], 30, b[1]), (b[0], -900, b[1]), (a[0], -900, a[1])], (-x, 0, -z), BODY, 1 << 8)
        e, _, _ = self.bake(data(faces=ring(800, BODY, 1) + [across(-S, -S, 600), across(S, -S, 500)]))
        self.assertEqual((e["edge"][0], e["edge"][18]), (600, 500))
        self.assertGreater(min(e["edge"][36], e["edge"][54]), 790)

    def test_her_places(self):
        """DATA ard/us/hb33.ard b_81: she (-138, -138), Sora (110, 110), as [left, up, ahead]"""
        p = self.bake()[0]["places"]
        self.assertEqual((p["boss"][:2], p["sora"][:2]), ([0, 0], [0, 0]))
        self.assertAlmostEqual(p["boss"][2], 138 * math.sqrt(2), delta=0.06)
        self.assertAlmostEqual(p["sora"][2], -110 * math.sqrt(2), delta=0.06)

    def test_what_stops_attacks(self):
        rock = self.bake()[0]["rock"]
        self.assertEqual(len(rock), 1)
        p = np.array(rock[0]).reshape(-1, 3)
        self.assertEqual((p[:, 1].min(), p[:, 1].max()), (0, 600))
        np.testing.assert_allclose(p[:, (0, 2)].mean(0), [-850 * S, -850 * S], atol=0.1)     # KH2's z ahead is behind and to the right
        n = np.cross(p[1][[2, 0, 1]] - p[0][[2, 0, 1]], p[2][[2, 0, 1]] - p[0][[2, 0, 1]])   # ahead, left, up: it looks at the middle
        self.assertTrue(n[0] > 0 and n[1] > 0)

    def test_a_gap_is_no_room_but_the_cameras_wall_costs_only_itself(self):
        with self.assertRaisesRegex(ValueError, "gap"):
            self.bake(data(faces=ring(800, BODY, 1)[1:]))
        e, _, lines = self.bake(data(camera=ring(1200, CAMERA, 1)[1:]))
        self.assertEqual(("cam" in e, len(lines)), (False, 1))


class Layers(Temp):
    def test_order_parts_and_what_is_not_there(self):
        e = self.bake()[0]
        got = [(l["part"], l["solid"], l["shade"], len(l["tris"]) // 27, l["u"], l["v"]) for l in e["layers"]]
        self.assertEqual(got, [("sky", True, False, 2, 0, 0), ("sky", False, False, 2, 0, 0), ("sky", False, False, 2, 0.001, 0.002), ("floor", True, True, 2, 0, 0),
                               ("near", True, False, 4, 0, 0), ("near", False, False, 4, 0.003, 0)])
        self.assertEqual((e["back"], e["source"]), ([0, 0, 0], "ps2"))
        self.assertNotIn("light", e)

    def test_axes_and_colours(self):
        """the model's z is KH2's backwards: the floor's corner (700, 800) lies at KH2's (700, -800)"""
        f = self.corners(self.bake()[0]["layers"][3])
        want = {(round(x * S - z * S, 1), 0.0, round(-x * S - z * S, 1)) for x in (-700, 700) for z in (-100, -800)}
        self.assertEqual({tuple(p) for p in np.round(f[:, :3], 1) + 0.0}, want)
        self.assertEqual({tuple(c) for c in f[:, 5:]}, {(90, 80, 70, 255)})
        self.assertEqual(set(self.corners(self.bake()[0]["layers"][2])[:, 8]), {128})     # 64 of 128

    def test_the_pillars_stand_turned_in_their_places(self):
        """the model's z -20 is KH2's +20: the outer side of each"""
        p = self.corners(self.bake()[0]["layers"][4])[:, :3]
        kh2 = [(0, 920), (10, 920), (-920, 0), (-920, 10)]
        self.assertEqual({tuple(q) for q in np.round(p[:, (0, 2)]) + 0.0}, {(round(x * S - z * S) + 0.0, round(-x * S - z * S) + 0.0) for x, z in kh2})
        self.assertEqual((p[:, 1].min(), p[:, 1].max()), (0, 600))

    def test_what_kh2_lets_one_see_through(self):
        """the first bit of a place (EXE): all layers of that thing name its places, [left, ahead, low, high] in cm; without the bit nothing does"""
        self.assertFalse([l for l in self.bake()[0]["layers"] if "spots" in l])
        e = self.bake(data(things=(pillar(), places(look=1))))[0]
        want = [[round(-900 * S, 1), round(-900 * S, 1), 0, 600], [round(-900 * S, 1), round(900 * S, 1), 0, 600]]
        self.assertEqual([l.get("spots") for l in e["layers"]], [None] * 4 + [want] * 2)
        mixed = ofix.places(ofix.at(0, 0, 900, motion=-1, group=1, look=1), ofix.at(-900, 0, 0, yaw=-math.pi / 2, motion=-1, group=1))
        self.assertFalse([l for l in self.bake(data(things=(pillar(), mixed)))[0]["layers"] if "spots" in l])     # some of them: not known what then (DATA: hers all have it)

    def test_pictures_from_the_disc(self):
        e, out, _ = self.bake()
        self.assertEqual(sorted(os.listdir(out)), sorted(p["pic"] for p in e["pics"]))
        self.assertEqual(len(e["pics"]), 3)                            # the holed one is in both parts of the file: once is enough
        im = lambda i: np.asarray(Image.open(os.path.join(out, e["pics"][e["layers"][i]["pic"]]["pic"])))   # noqa: E731
        self.assertEqual((im(0)[0, 0].tolist(), im(4)[0, 0].tolist(), im(3).shape[2]), ([10, 20, 30], [200, 190, 180], 4))
        self.assertEqual([e["pics"][e["layers"][i]["pic"]]["cut"] for i in (0, 3, 4)], [False, True, False])

    def test_the_pcs_own_blocks_are_kept(self):
        e, out, _ = self.bake(ps2=False)
        self.assertEqual((e["source"], len(e["pics"]), {os.path.splitext(p["pic"])[1] for p in e["pics"]}), ("pc", 3, {".dds"}))
        with Image.open(os.path.join(out, e["pics"][e["layers"][4]["pic"]]["pic"])) as im:
            self.assertEqual((im.size, max(abs(a - b) for a, b in zip(im.convert("RGB").getpixel((0, 0)), (200, 190, 180))) < 9), ((256, 256), True))

    def test_a_missing_picture_of_a_pillar_costs_only_the_pillars(self):
        with tempfile.TemporaryDirectory() as t:
            extract(t, hd=True)
            os.remove(os.path.join(t, *(room.HD % 3).split("/")))
            out, lines = os.path.join(t, "o"), []
            os.makedirs(out)
            e = room.bake(t, out, log=lines.append)
            self.assertEqual((len(e["layers"]), len(lines), sorted(os.listdir(out))), (4, 1, sorted(p["pic"] for p in e["pics"])))

    def test_what_is_not_her_room(self):
        tilted = ofix.places(((0, 0, 900), (0.5, 0, 0), (1, 1, 1), 0, 1, -1, 0, 0))
        for name, bad in (("no floor", data(lists=((0, 1, 2), (), (3, 4)))), ("no sky", data(lists=((), (3,), (0, 1, 2, 4)))), ("cut off", data()[:4000]), ("no room", b"BAR\x01")):
            with self.subTest(name), self.assertRaises((ValueError, struct.error, IndexError, KeyError)):
                self.bake(bad)
        for name, things in (("tilted", (pillar(), tilted)), ("another movement", (pillar(scroll=9), places()))):
            with self.subTest(name):                                   # the pillars cost only themselves
                e, _, lines = self.bake(data(things=things))
                self.assertEqual(([l["part"] for l in e["layers"]], len(lines)), (["sky"] * 3 + ["floor"], 1))


class Real(Temp):
    def look(self, var, ps2):
        root = os.environ.get(var)
        if not root:
            self.skipTest("%s is not set" % var)
        with tempfile.TemporaryDirectory() as out:
            lines = []
            e = room.bake(root, out, ps2, lines.append)
            self.assertEqual((lines, sorted(os.listdir(out))), ([], sorted(p["pic"] for p in e["pics"])))
        self.assertTrue(835 < min(e["edge"]) and max(e["edge"]) < 855 and 1240 < min(e["cam"]))
        self.assertEqual({l["part"] for l in e["layers"]}, {"sky", "floor", "near"})
        f = np.concatenate([self.corners(l) for l in e["layers"] if l["part"] == "floor"])
        self.assertEqual(set(f[:, 1]), {0})
        self.assertAlmostEqual(np.hypot(f[:, 0], f[:, 2]).max(), 800.5, delta=2)
        self.assertEqual([len(l["spots"]) for l in e["layers"] if "spots" in l], [4] * 4)     # the pillars, not the shafts under them
        self.assertEqual({tuple(q[2:]) for l in e["layers"] for q in l.get("spots", ())}, {(0, 600)})

    def test_pc(self):
        self.look("GMODSORA_LARXENE_KH2", False)

    def test_disc(self):
        self.look("GMODSORA_LARXENE_PS2", True)


if __name__ == "__main__":
    unittest.main()
