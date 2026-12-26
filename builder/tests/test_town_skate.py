"""builder/town/skate.py: KH2's parked skateboards and its rails out of an area's lists. Made-up files; on the player's own: test_town_tt_skate.py."""
import json
import math
import os
import struct
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import townfix as fix   # noqa: E402
from town import areas, ground, skate   # noqa: E402

K = ground.K
ROW = areas.Area("tt77", "Made-up Square", "m", "a", "m", "a", (), (0, 1, 2), ())
SORA, ROXAS = 2074, 1451


BOX = (0, 0, 0, 0, 100, 200, 300, 0)


def group(kind=1, things=(), way=None, flags=2, more=(), boxes=(BOX,)):
    """a row of a spawn list; things = [(object, x, y, z, turn, how it comes, which)], boxes = [(shape, x, y, z, half x, y, z, turn)]"""
    e = b"".join(struct.pack("<I6fBBh", o, x, y, z, 0, r, 0, how, n, 9).ljust(64, b"\0") for o, x, y, z, r, how, n in things)
    w = b"".join(struct.pack("<hhBB2x", 3, len(p), flags, 0) + b"".join(struct.pack("<3f", *q) for q in p) for p in [x for x in (way, *more) if x is not None])
    b = b"".join(struct.pack("<hh9f", s, 0, x, y, z, hx, hy, hz, 0, r, 0).ljust(64, b"\0") for s, x, y, z, hx, hy, hz, r in boxes)
    return struct.pack("<BBhhhhhh", kind, 0, 4, len(things), len(boxes), (way is not None) + len(more), 0, 0).ljust(0x2C, b"\0") + e + b + w


def lst(name, *rows):
    return (12, name, struct.pack("<2i", 2, len(rows)) + b"".join(rows))


def go(*parts, lists=(("m_94",), ("m_99",))):
    return skate.table(ROW, fix.bar(list(parts)), lists)


class Boards(unittest.TestCase):
    def test_place_way_and_deck(self):
        """one for each door he can come in by; not the story's, not a thing that is no board, not a list that is not there in free play; the same place once"""
        t = go(lst("m_94", group(things=[(SORA, 254, -127, 508, math.pi / 2, 1, 0), (SORA, 0, 0, 0, 0, 1, 1), (SORA, 50, 0, 50, 0, 1, 2), (SORA, 900, 0, 0, 0, 1, 0x32), (5, 700, 0, 0, 0, 1, 1), (SORA, 800, 0, 0, 0, 0, 0)])),
               lst("m_96", group(things=[(ROXAS, 0, 0, 900, 0, 1, 0)])))
        self.assertEqual(sorted(t), ["boards"])
        self.assertEqual(t["boards"], [[200, -100, 50, 270, "sora"], [0, 0, 0, 180, "sora"]])

    def test_nobody_arrives_on_one(self):
        """a door's places (ground.py) are its people's, not its parked board's ; a door with nothing else keeps it"""
        ard = fix.bar([lst("m_94", group(things=[(SORA, 254, 0, 508, 0, 1, 0), (84, 0, 0, 0, 0, 1, 0), (SORA, 900, 0, 0, 0, 1, 1)]))])
        self.assertEqual([(e["door"], round(e["at"][1])) for e in ground.doors(ard, (0, 1))[0]], [(0, 0), (1, -354)])

    def test_which_deck(self):
        t = go(lst("m_94", group(things=[(o, 300 * i, 0, 0, 0, 1, 0) for i, o in enumerate(skate.OBJECTS)])))
        self.assertEqual([b[4] for b in t["boards"]], list(skate.OBJECTS.values()))
        from deck import roster
        self.assertEqual(set(skate.OBJECTS.values()), set(roster.DECKS))


class Rails(unittest.TestCase):
    def test_only_those_kh2_grinds_on(self):
        """EXE: a row of kind 10 makes its first way the player's rail"""
        t = go(lst("m_99", group(10, way=[(0, -254, 0), (0, -254, 508)], more=[[(1, 0, 0), (2, 0, 0)]], boxes=[(0, 0, -508, 254, 50.8, 508, 254, math.pi / 4), BOX]),
                          group(10, way=[(0, 0, 0), (0, 0, 508)], boxes=()), group(1, way=[(0, 0, 0), (0, 0, 900)])),
               lst("m_98", group(10, way=[(0, 0, 0), (0, 0, 900)])))
        self.assertEqual(t.pop("rail_at"), [[[100, 0, 200, 45, 100, 20, 200], [0, 0, 0, 0] + [round(x / 2.54, 4) for x in (300, 100, 200)]]])
        self.assertEqual(t, {"rails": [[[0, 0, 100], [200, 0, 100]]]}, "a row without a box: nobody can stand in it")

    def test_broken(self):
        for way in ([(0, 0, 0)], [(0, 0, 0), (0, 0, 0)], [(0, 0, 0), (9e6, 0, 0)], [(0, 0, 0), (float("nan"), 0, 0)]):
            with self.assertRaises(ValueError):
                go(lst("m_99", group(10, way=way)))
        for box in ((1, *BOX[1:]), (0, 0, 0, 0, 100, 0, 100, 0), (0, 9e6, 0, 0, 1, 1, 1, 0), (*BOX[:7], float("nan"))):
            with self.assertRaises(ValueError):
                go(lst("m_99", group(10, way=[(0, 0, 0), (0, 0, 508)], boxes=[box])))
        with self.assertRaises(ValueError):
            go(lst("m_94", group(things=[(SORA, 9e6, 0, 0, 0, 1, 0)])))
        self.assertEqual(go(), {})


class Bake(unittest.TestCase):
    def test_in_the_grounds_table(self):
        """an area whose lists are broken keeps its ground"""
        from unittest import mock
        from town import bake
        said = []
        with mock.patch.dict(skate.LISTS, {"tt77": (("m_94",), ("m_99",))}):
            t = {"v": 1}
            bake.boards(ROW, fix.bar([lst("m_99", group(10, way=[(0, 0, 0), (0, 0, 254)]))]), t, said.append)
            self.assertEqual((t["rails"], len(t["rail_at"]), said), ([[[0, 0, 0], [100, 0, 0]]], 1, []))
            t = {"v": 1}
            bake.boards(ROW, fix.bar([lst("m_99", group(10, way=[(0, 0, 0)]))]), t, said.append)
            self.assertEqual((t, len(said)), ({"v": 1}, 1))
        with open(os.path.join(os.path.dirname(HERE), "town", "bake.py"), encoding="utf-8") as f:
            self.assertIn("boards(a, ard, t, log)", f.read())

    def test_the_converter_hands_them_on(self):
        from gmod import towndata
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "town", "tt04"))
            t = {"v": 1, "key": "tt04", "body": [], "boards": [[1, 2, 3, 90, "sora"]], "rails": [[[0, 0, 0], [100, 0, 0]]]}
            with open(os.path.join(d, "town", "tt04", "ground.json"), "w") as f:
                json.dump(t, f)
            towndata.build(d, os.path.join(d, "out"), log=lambda x: None)
            with open(os.path.join(d, "out", "lua", "kh2sora", "gen", "town_tt04.lua"), encoding="ascii") as f:
                lua = f.read()
        for x in ('boards={{1,2,3,90,"sora"}}', "rails={{{0,0,0},{100,0,0}}}"):
            self.assertIn(x, lua)


if __name__ == "__main__":
    unittest.main()
