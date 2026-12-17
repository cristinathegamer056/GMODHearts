"""builder/gmod/msetraw.py: the motion windows the bake does not keep. Made-up data, plus pins on the user's own extract when a
work tree is there (GMODSORA_BAKE + ".work")."""
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
import devpaths  # noqa: E402
from gmod import msetraw  # noqa: E402

BAKE = devpaths.BAKE


class Synthetic(unittest.TestCase):
    def test_fields(self):
        r = [(27, 0, -1, []), (27, 3, 5, []), (16, 4, 9, []), (17, 6, 9, []), (20, 10, 20, [684]), (20, 20, 30, [685]),
             (26, 0, -1, [683]), (28, 0, 4, [15]), (11, 2, 3, []), (49, 0, 8, []), (41, 2, -1, [])]
        f = [(7, 2, [100, 0]), (9, 8, []), (9, 12, []), (1, 0, [5])]
        self.assertEqual(msetraw.fields(r, f, 40), {
            "nohit": [(0, 39), (3, 5)], "fu1": (4, 9), "fu2": (6, 9), "react": [(10, 20, 684), (20, 30, 685)], "lcmd": 683, "noland": [(0, 8)], "move": (2, 39),
            "t7": [(2, 100)], "t9": [8, 12]})
        self.assertEqual(msetraw.fields([], [], 40), {})

    def test_merge(self):
        m = {"k1": {"frames": 10}, "k2": {"frames": 12}, "k3": {"frames": 1}}
        self.assertEqual(msetraw.merge(m, {"k1": 4, "k2": 8}, {4: {"lcmd": 7}, 12: {"lcmd": 9}}), 1)
        self.assertEqual(m["k1"], {"frames": 10, "lcmd": 7})
        self.assertEqual(m["k2"], {"frames": 12})

    def test_no_extract(self):
        self.assertEqual(msetraw.read(os.path.join(HERE, "no_such_bake"), "P_EX100_KH1F"), {})


class LimitRaw(unittest.TestCase):
    def setUp(self):
        self.m = msetraw.read(BAKE, "P_EX100_KH1F")
        if not self.m:
            self.skipTest("no extract <bake>.work/kh2 with obj/P_EX100_KH1F.mset")

    def test_limit_raw(self):   # DATA P_EX100_KH1F.mset; a different value = stop and report
        m = self.m
        self.assertEqual(m[984]["react"], [(42, 72, 684), (72, 82, 685), (82, 92, 686), (92, 100, 684)])
        self.assertEqual(m[884]["react"], [(120, 136, 702)])
        self.assertEqual(m[888]["react"], [(20, 30, 702)])
        for s in (892, 896, 900):
            self.assertEqual(m[s]["react"], [(24, 34, 702)])
        self.assertEqual(m[904]["react"], [(30, 46, 703)])
        self.assertEqual((m[848]["fu1"], m[848]["fu2"], m[936]["fu1"], m[936]["fu2"]), ((16, 46), (16, 46), (0, 38), (0, 38)))
        self.assertEqual([m[s]["lcmd"] for s in (848, 884, 936, 984)], [698, 701, 704, 683])
        self.assertEqual([m[s]["t9"] for s in (928, 932, 984)], [[8], [27], [28]])
        self.assertEqual([m[s]["t7"] for s in (988, 992)], [[(2, 100)], [(2, 100)]])
        self.assertEqual([m[s]["nohit"] for s in (844, 848, 852, 884, 908, 924, 984, 988)],
                         [[(0, 27)], [(0, 12)], [(0, 48)], [(0, 120)], [(0, 42)], [(0, 23)], [(0, 19)], [(0, 10)]])
        self.assertNotIn("nohit", m[936])
        self.assertEqual([m[s]["noland"] for s in (968, 972, 976, 980, 984)], [[(0, 13)], [(0, 15)], [(0, 11)], [(0, 15)], [(0, 16)]])
        self.assertEqual(m[984]["move"], (19, 100))
        self.assertNotIn("noland", m[988])


if __name__ == "__main__":
    unittest.main()
