"""builder/town/mobs.py: KH2's own groups of enemies out of an area's lists. Made-up files; GMODSORA_TOWN_KH2 = a work folder with the area files: also the player's own."""
import json
import math
import os
import re
import struct
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import townfix as fix   # noqa: E402
from town import areas, bake, mobs   # noqa: E402

ROW = areas.Area("tt77", "Made-up Square", "m", "a", "m", "a", (), (0, 1, 2), ())
ID = {v: k for k, v in mobs.KINDS.items()}
BOX = (0, 254, -508, 127, 254, 127, 508, math.pi / 2)      # shape, middle, half sizes x y z, turn
OTHER = 5                                                    # an object that is none of ours


def group(kind=2, number=7, things=(), boxes=(BOX,), ways=0):
    """a row of a spawn list; things = [(object, x, y, z, turn, delay, wave)]"""
    e = b"".join(struct.pack("<I6fBBhii4hBB", o, x, y, z, 0, r, 0, 2, 0, 9, 0, 0, 0, delay, 0, 0, wave, 0).ljust(64, b"\0") for o, x, y, z, r, delay, wave in things)
    b = b"".join(struct.pack("<hh9f", s, 0, x, y, z, hx, hy, hz, 0, r, 0).ljust(64, b"\0") for s, x, y, z, hx, hy, hz, r in boxes)
    w = struct.pack("<hhBB2x3f", 3, 1, 0, 0, 1, 2, 3) * ways
    return struct.pack("<BBhhhhhh", kind, 0, number, len(things), len(boxes), ways, 1, 1).ljust(0x2C, b"\0") + e + b + w + bytes(16) + bytes(8)


def lst(name, *rows):
    return (12, name, struct.pack("<2i", 2, len(rows)) + b"".join(rows))


def at(kind, x=0, delay=0, wave=0):
    return (ID.get(kind, OTHER), x, 0, 0, 0, delay, wave)


def go(*parts):
    said = []
    return mobs.table(ROW, fix.bar(list(parts)), said.append).get("mobs"), said


class Table(unittest.TestCase):
    def test_a_group_in_gmods_axes(self):
        """turned as an exit's box and an entry's people (ground.py doors); half sizes: across, along, up"""
        t, said = go(lst("b_00", group(number=225, things=[(ID["dusk"], 254, -127, 508, math.pi / 2, 0, 0)])))
        self.assertEqual(t, [{"id": 225, "set": "b_00", "box": [50, -100, 200, 90, 200, 100, 50], "list": [["dusk", 200, -100, 50, 270, 0]]}])
        self.assertEqual(said, [])

    def test_only_the_visits_sets_and_only_groups_with_a_box(self):
        one = [at("shadow")]
        t, _ = go(lst("m_00", group(things=one)), lst("b_41", group(things=one)), lst("b_21", group(number=9, things=one)), lst("b_40", group(things=one)), lst("b_20", group(number=3, things=one)),
                  lst("b_10", group(kind=1, things=one), group(kind=3, things=one), group(things=one, boxes=()), group(number=2, things=one, ways=2), group(number=4, things=one)))
        self.assertEqual([(g["set"], g["id"]) for g in t], [("b_10", 2), ("b_10", 4), ("b_20", 3), ("b_21", 9)], "in KH2's order of visits, however the file has them")

    def test_more_than_one_box_and_a_round_one(self):
        t, _ = go(lst("b_00", group(things=[at("dusk")], boxes=(BOX, (1, *BOX[1:])))))
        self.assertEqual(t[0]["more"], [t[0]["box"] + [1]])

    def test_kinds_we_have_not(self):
        """left out, with one line for the area; a group of them alone does not come"""
        t, said = go(lst("b_00", group(number=1, things=[at("dusk"), at(None), at("soldier", 9)]), group(number=2, things=[at(None)])))
        self.assertEqual([[m[0] for m in g["list"]] for g in t], [["dusk", "soldier"]])
        self.assertEqual(len(said), 1)
        self.assertIn("2", said[0])

    def test_a_delay_is_the_wait_before_the_next_one(self):
        """EXE: after each one KH2 waits its delay, also after one that we have not"""
        t, _ = go(lst("b_00", group(things=[at("dusk", delay=15), at(None, delay=8), at("dusk", delay=40), at("dusk", delay=99)])))
        self.assertEqual([m[5] for m in t[0]["list"]], [0, 23, 63])

    def test_the_first_wave_only(self):
        """EXE: a later wave comes when few are left; none of ours is in one behind another. A group that begins with wave 1 begins with it"""
        t, said = go(lst("b_00", group(number=1, things=[at("dusk", 1, 5, 1), at("dusk", 2, 5, 0), at("dusk", 3, 0, 0)]), group(number=2, things=[at("soldier", 1, 0, 1)])))
        self.assertEqual([[m[5] for m in g["list"]] for g in t], [[0, 5], [0]])
        self.assertEqual(len(said), 1)

    def test_no_groups(self):
        self.assertEqual(go(), (None, []))
        self.assertEqual(go(lst("b_00")), (None, []))
        self.assertEqual(go((12, "b_00", b"")), (None, []))

    def test_broken(self):
        ok = at("dusk")
        for bad in (group(things=[(ID["dusk"], 9e6, 0, 0, 0, 0, 0)]), group(things=[(ID["dusk"], 0, 0, 0, float("nan"), 0, 0)]), group(things=[ok], boxes=((3, *BOX[1:]),)),
                    group(things=[ok], boxes=((0, 0, 0, 0, 10, 0, 10, 0),)), group(things=[ok], boxes=((*BOX[:7], float("nan")),)), group(things=[ok])[:60]):
            with self.assertRaises((ValueError, struct.error)):
                go(lst("b_00", bad))


class Bake(unittest.TestCase):
    def test_in_the_grounds_table(self):
        """an area whose lists are broken keeps its ground, with a line"""
        said, t = [], {"v": 1}
        bake.enemies(ROW, fix.bar([lst("b_00", group(things=[at("dusk")]))]), t, said.append)
        self.assertEqual((len(t["mobs"]), said), (1, []))
        t = {"v": 1}
        bake.enemies(ROW, fix.bar([lst("b_00", group(things=[(ID["dusk"], 9e6, 0, 0, 0, 0, 0)]))]), t, said.append)
        self.assertEqual((t, len(said)), ({"v": 1}, 1))
        with open(os.path.join(os.path.dirname(HERE), "town", "bake.py"), encoding="utf-8") as f:
            self.assertIn("enemies(a, ard, t, log)", f.read())

    def convert(self, d, *groups):
        """-> {file in gen: its text}"""
        from gmod import towndata
        os.makedirs(os.path.join(d, "town", "tt04"), exist_ok=True)
        with open(os.path.join(d, "town", "tt04", "ground.json"), "w") as f:
            json.dump({"v": 1, "key": "tt04", "body": [], **({"mobs": groups} if groups else {})}, f)
        self.assertEqual(towndata.build(d, os.path.join(d, "out"), log=lambda x: None), ["tt04"])
        out, gen = {}, os.path.join(d, "out", "lua", "kh2sora", "gen")
        for at, _, names in os.walk(gen):
            for n in names:
                with open(os.path.join(at, n), encoding="ascii") as f:
                    out[os.path.relpath(os.path.join(at, n), gen).replace(os.sep, "/")] = f.read()
        return out

    ROW = {"id": 7, "set": "b_00", "box": [1, 2, 3, 90, 4, 5, 6], "more": [[1, 2, 3, 90, 4, 5, 6, 1]], "list": [["dusk", 1, 2, 3, 90, 15]]}

    def test_the_converter_gives_them_a_file_of_their_own(self):
        """the ground's file is the same with and without them: its hash decides who stands on the server's ground, and a friend's build of 1.5.0 has none. Not named town_*.lua: Setup.ps1 counts those"""
        with tempfile.TemporaryDirectory() as d:
            some = self.convert(d, self.ROW)
            self.assertIn('mobs={{box={1,2,3,90,4,5,6},id=7,list={{"dusk",1,2,3,90,15}},more={{1,2,3,90,4,5,6,1}},set="b_00"}}', some.pop("mobs/tt04.lua"))
            self.assertEqual(list(some), ["town_tt04.lua"])
            self.assertEqual(self.convert(d), some, "and the next build without any leaves no old file")

    def test_their_file_cannot_be_written(self):
        """held by another program: the ground is made all the same"""
        from gmod import towndata
        put = towndata._put
        self.addCleanup(setattr, towndata, "_put", put)

        def held(out, name, t):
            if name != "town_tt04.lua":
                raise PermissionError(13, "held")
            put(out, name, t)
        towndata._put = held
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(list(self.convert(d, self.ROW)), ["town_tt04.lua"])


@unittest.skipUnless(os.environ.get("GMODSORA_TOWN_KH2"), "SKIP: no GMODSORA_TOWN_KH2 (a work folder with KH2's area files)")
class Real(unittest.TestCase):
    def test_every_area(self):
        """each file can be read; the Sandlot has one group of three Dusks; a group's own box is not far from it"""
        seen = {}
        for a in areas.ALL.values():
            p = os.path.join(os.environ["GMODSORA_TOWN_KH2"], *a.ard.split("/"))
            if os.path.isfile(p):
                with open(p, "rb") as f:
                    seen[a.key] = mobs.table(a, f.read(), lambda x: None).get("mobs", [])
        lack = [a.key for a in areas.ALL.values() if a.key not in seen]
        if lack:
            print("SKIP: this folder has not the areas", *lack)
        self.assertEqual([[m[0] for m in g["list"]] for g in seen["tt04"]], [["dusk"] * 3, ["dancer", "dusk", "dusk"]])
        # KH2's cost of each kind out of core/mobrows.lua; 50 = the limit at the start. These groups are over it by themselves: they come in parts (D-MOB-89). Another one: look at it first
        with open(os.path.join(os.path.dirname(os.path.dirname(HERE)), "addon", "kh2sora", "lua", "kh2sora", "core", "mobrows.lua"), encoding="utf-8") as f:
            cost = {k: int(n) for k, n in re.findall(r"^\t(\w+) = \{ label.*? cost = (\d+)", f.read(), re.M)}
        self.assertEqual(set(cost) - set(ID), {"largebody", "hookbat", "knocker", "thruster"}, "none of them stands in the town (DATA)")
        sums = {(key, g["set"], g["id"]): sum(cost[m[0]] for m in g["list"]) for key, groups in seen.items() for g in groups}
        over = {("tt15", "b_20", 142): 52, ("tt10", "b_21", 352): 52, ("tt17", "b_21", 153): 52, ("tt37", "b_21", 158): 52, ("tt19", "b_21", 195): 60, ("tt31", "b_21", 149): 60,
                ("tt38", "b_21", 85): 60}
        self.assertEqual({k: n for k, n in sums.items() if n > 50}, {k: n for k, n in over.items() if k[0] in seen})
        # the Armored Knights: the Tunnelway and the Tower's second flight, in the last early set
        knights = {k: sum(m[0] == "knight" for m in g["list"]) for key, groups in seen.items() for g in groups for k in [(key, g["set"], g["id"])]}
        self.assertEqual({k: n for k, n in knights.items() if n}, {k: n for k, n in {("tt36", "b_20", 175): 7, ("tt36", "b_20", 176): 4, ("tt38", "b_20", 41): 6}.items() if k[0] in seen})
        for key, groups in seen.items():
            self.assertEqual(len({(g["set"], g["id"]) for g in groups}), len(groups), key)
            for g in groups:
                for m in g["list"]:
                    self.assertLess(min(math.dist(m[1:4], b[:3]) for b in [g["box"], *g.get("more", ())]), 1000, (key, g["id"]))


if __name__ == "__main__":
    unittest.main()
