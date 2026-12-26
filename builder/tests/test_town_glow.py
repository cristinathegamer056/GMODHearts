"""builder/town/glow.py: which rooms glow, and what in them does (D-TOWN-13). No KH2 data."""
import contextlib
import io
import json
import os
import struct
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import test_town_picture as tp   # noqa: E402
import townfix as fix   # noqa: E402
from gmod import towndata   # noqa: E402
from town import areas, bake, glow, picture   # noqa: E402


def system(rooms, name=b"arif"):
    """03system.bin with a list of rooms: rooms = {(world, room): flags}"""
    worlds = 1 + max(w for w, _ in rooms)
    count = [1 + max([r for w, r in rooms if w == k], default=-1) for k in range(worlds)]
    head, body, at = struct.pack("<II", 1, worlds), b"", 8 + 4 * worlds
    for w, n in enumerate(count):
        head += struct.pack("<HH", n, at + len(body))
        body += b"".join(struct.pack("<I60x", rooms.get((w, r), 0)) for r in range(n))
    arif = head + body
    rows = [(2, b"abcd", b"other"), (2, name, arif)]
    out, at = b"BAR\x01" + struct.pack("<III", len(rows), 0, 0), 16 + 16 * len(rows)
    for t, n, b in rows:
        out += struct.pack("<HH4sII", t, 0, n, at, len(b))
        at += len(b)
    return out + b"".join(b for _t, _n, b in rows)


ROOMS = system({(1, 4): 16, (2, 4): 16, (2, 5): 17, (2, 9): 1})


class Rooms(unittest.TestCase):
    def test_the_flag(self):
        self.assertEqual([glow.on(ROOMS, k) for k in ("tt04", "tt05", "tt09", "tt03")], [True, True, False, False])

    def test_what_cannot_be_told(self):
        for data in (None, b"", b"BAR\x01", ROOMS[:90], ROOMS[:-300], system({(2, 4): 16}, b"xxxx")):
            self.assertIsNone(glow.on(data, "tt05"), data and len(data))
        for key in ("tt77", "t1", "zz04", ""):
            self.assertIsNone(glow.on(ROOMS, key), key)


BRIGHT, PLAIN, DIM = (128, 128, 128, 255), (128, 128, 128, 128), (90, 90, 90, 254)
QUAD = (0, 0, 254, 254)


def table(rows, lists, flags):
    return picture.table("t1", fix.with_picture(rows, lists, flags, tp.IMAGES), (0x1E,))


class Pieces(unittest.TestCase):
    def test_only_the_solid_ones_marked_above_128_that_are_there(self):
        F = tp.FLAG
        rows = [(0, F, gf.quad(*QUAD, 1.0, PLAIN)), (0, F, gf.quad(*QUAD, 2.0, BRIGHT)), (1, F, gf.quad(*QUAD, 3.0, DIM)),
                (2, F | 0x100, gf.quad(*QUAD, 4.0, BRIGHT)), (0, F, gf.quad(*QUAD, 508.0, BRIGHT)), (0, F, gf.quad(*QUAD, 6.0, BRIGHT))]
        t = table(rows, [[0, 1, 2, 3], [4], [5]], [0, 0x1400, 0x1E00])   # (0x14 is not there in free play)
        got = t["glow"]["lists"]
        self.assertEqual(sorted((l["how"], len(l["tris"]) // 27) for l in got), [("cut", 2), ("solid", 4)])
        self.assertEqual({round(z * 25.4 / 10, 1) for l in got if l["how"] == "solid" for z in l["tris"][2::9]} & {1.0, 508.0}, set())
        self.assertEqual(len(t["layers"]), len(table(rows, [[0, 1, 2, 3], [4], [5]], [0, 0x1400, 0x1E00])["layers"]))

    def test_none(self):
        self.assertNotIn("glow", picture.table("t1", tp.area(), (0x1E,)))


class Whole(unittest.TestCase):
    def go(self, sysfile):
        """bake and build of a square with one lamp, in room `tt05` -> its picture for Lua"""
        with tempfile.TemporaryDirectory() as d:
            row = areas.Area("tt05", "Test Square", "p/original/map/t1.map", "p/original/ard/us/t1.ard", "d/t1.map", "d/t1.ard", (0x1E,), (0,))
            rows = [(0, tp.FLAG, gf.quad(*QUAD)), (0, tp.FLAG, gf.quad(*QUAD, 2.0, BRIGHT))]
            files = {row.map: fix.with_picture(rows, [[0, 1]], [0], tp.IMAGES), row.ard: fix.spawns([(0, 0, 0, 0, 0)])}
            if sysfile:
                files[glow.SYSTEM] = sysfile
            for n, b in files.items():
                p = os.path.join(d, "kh2", *n.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(b)
            with contextlib.redirect_stdout(io.StringIO()):
                bake.bake(os.path.join(d, "kh2"), os.path.join(d, "bake", "town"), True, (row,))
            with open(os.path.join(d, "bake", "town", "tt05", "picture.json"), encoding="utf-8") as f:
                j = json.load(f)
            towndata.build(os.path.join(d, "bake"), os.path.join(d, "out"), lambda s: None)
            with open(os.path.join(d, "out", "lua", "kh2sora", "gen", "town_tt05_pic.lua"), encoding="ascii") as f:
                return j, f.read()

    def test_into_the_game_s_table(self):
        j, lua = self.go(ROOMS)
        self.assertIs(j["glow"]["on"], True)
        self.assertRegex(lua, r"glow=\{lists=\{\{mat=\"kh2sora/town/\w+_solid\",tris=\{[-0-9,]+\}\}\},on=true\}")

    def test_a_room_without(self):
        j, lua = self.go(system({(2, 5): 1}))
        self.assertIs(j["glow"]["on"], False)
        self.assertIn("on=false", lua)

    def test_no_list_of_rooms_no_word(self):
        j, lua = self.go(None)
        self.assertNotIn("on", j["glow"])
        self.assertNotRegex(lua, r"on=(true|false)")


if __name__ == "__main__":
    unittest.main()
