"""The trail at the end of a boss's start scene (boss/evtrail.py; D-BOSS-162) and what in his room glows (arena/shine.py; D-BOSS-478). Made-up numbers; the player's own files only
where GMODSORA_KH2 names them."""
import glob
import os
import sys
import unittest

import numpy as np

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.normpath(os.path.join(HERE, ".."))]
sys.path.insert(0, os.path.join(HERE, "..", "sorabuild", "sounds", "mine"))
import kh2bin  # noqa: E402
import test_town_glow as rooms  # noqa: E402
from arena import kh2map, landbake, shine  # noqa: E402
from boss import evtrail  # noqa: E402
from gmod import ppp  # noqa: E402
from town import glow  # noqa: E402

KH2 = os.environ.get("GMODSORA_KH2") or ""
SIDES = 8


def cone(turn=0.0):
    """three rings round the way ahead, leaning as the real one: (points, normals, alphas)"""
    p, n, a = [], [], []
    for r, z, alpha in ((1.0, 6.0, 0), (2.0, 4.0, 64), (3.0, 2.0, 128)):
        for k in range(SIDES):
            w = 2 * np.pi * k / SIDES + turn
            p.append([r * np.cos(w), r * np.sin(w), z])
            n.append([-0.8 * np.cos(w), -0.8 * np.sin(w), -0.6])
            a.append(alpha)
    return np.array(p), np.array(n), np.array(a, float)


class Rings(unittest.TestCase):
    def test_a_cone_is_its_rings(self):
        got = evtrail.rings(*cone())
        self.assertEqual(got, {"sides": 8, "across": -0.8, "into": -0.6, "rings": [[1.0, 6.0, 0.0], [2.0, 4.0, 0.5], [3.0, 2.0, 1.0]]})

    def test_what_is_no_cone_is_not_taken(self):
        for what in range(4):
            p, n, a = cone()
            if what == 0:
                p[3, 0] += 0.5
            elif what == 1:
                n[5] = [0, 0, 1]
            elif what == 2:
                a[2] = 90
            else:
                p, n, a = p[:-1], n[:-1], a[:-1]
            with self.subTest(what), self.assertRaises(ValueError):
                evtrail.rings(p, n, a)

    def test_no_such_effect(self):
        self.assertIsNone(evtrail.trail([(0x16, "re_1", b"")]))
        with self.assertRaises(ValueError):
            evtrail.trail([(0x12, "miss", b"PAX_" + bytes(60))])


class Shine(unittest.TestCase):
    def test_every_world_has_its_number(self):
        data = rooms.system({(18, 21): 0x10, (2, 20): 0x11, (4, 1): 1, (5, 15): 1, (4, 33): 0})
        self.assertEqual([glow.on(data, k) for k in ("eh21", "tt20", "hb01", "bb15", "hb33")], [True, True, False, False, False])

    def piece(self, tex, a, clear=False, add=False):
        rgba = np.full((1, 3, 4), 128.0)
        rgba[..., 3] = a
        return kh2map.Chunk(tex, 0, add, False, clear, 0, np.zeros((1, 3, 3)), np.zeros((1, 3, 2)), rgba)

    def test_over_128_and_solid(self):
        """a corner's alpha times the picture's own, 128 = once each: over 128 on the screen (EXE)"""
        c = [self.piece(0, 128), self.piece(1, 128), self.piece(0, 255), self.piece(1, 255, clear=True), self.piece(1, 255, True, True), self.piece(2, 255)]
        self.assertEqual(shine.marked(c, [128, 252, 60]), {1, 2})

    def test_a_layer_of_its_own_and_the_others_as_before(self):
        got = {}
        for on in (False, True):
            by = landbake.Layers()
            for k, a in enumerate((128, 255)):
                by.add("floor", "MAP", self.piece(0, a), [kh2map.Area((0, 0), (1, 1), (True, True))], {}, np.zeros((1, 3, 3)), shine=on and k == 1)
            got[on] = by.rows()
        self.assertEqual(len(got[False]), 1)
        self.assertNotIn("shine", got[False][0])
        self.assertEqual([r.get("shine") for r in got[True]], [None, True])


@unittest.skipUnless(KH2, "GMODSORA_KH2 names no work folder")
class Real(unittest.TestCase):
    def test_all_seven(self):
        seen = []
        for m in ("EH21_MS101", "TT20_MS603_RE", "HB01_MS601", "EH15_MS104", "BB15_MS203_RE", "EH10_MS102", "HB33_FM_LAR"):
            for p in glob.glob(os.path.join(KH2, "**", "msn", "us", m + ".bar"), recursive=True)[:1]:
                with open(p, "rb") as f:
                    seen.append(evtrail.trail(kh2bin.bar(f.read())))
        self.assertTrue(seen)
        t = seen[0]
        self.assertTrue(all(x == t for x in seen))
        self.assertEqual((t["sides"], len(t["rings"]), len(t["steps"])), (64, 12, 24))
        self.assertEqual([r[2] for r in t["rings"]][:5], [0, 0.25, 0.5, 0.75, 1])
        self.assertEqual([s[1] for s in t["steps"]], [0.875] * 16 + [0.6016] * 2 + [0.3672] * 2 + [0.1641] * 2 + [0] * 2)
        self.assertAlmostEqual(t["steps"][0][0], -20 * 0.00568101, 4)


if __name__ == "__main__":
    unittest.main()
