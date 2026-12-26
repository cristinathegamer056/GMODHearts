"""builder/town/tram.py: the tram of an area out of KH2's files: its way, its box, its model, its sound; bake and converter. Made-up files, no KH2 data."""
import contextlib
import io
import json
import math
import os
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import objfix as ofix   # noqa: E402
import townfix as fix   # noqa: E402
from gmod import soundfiles, towndata   # noqa: E402
from town import areas, bake, ground, tram   # noqa: E402
import devpaths   # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
LUAJIT = next((p for p in (os.path.join(d, "tools", "luajit", "bin", "luajit.exe") for d in (REPO, devpaths.ROOT)) if os.path.isfile(p)), None)
K = ground.K
WIDE = 900.0
RING = [(WIDE * math.sin(a), -20.0, 1.5 * WIDE * math.cos(a)) for a in np.arange(12) * math.pi / 6]     # KH2's axes; from +z towards +x: a turn to the right
ROW = areas.Area("tt77", "Made-up Square", "pkg/original/map/tt77.map", "pkg/original/ard/us/tt77.ard", "m", "a", (), (0,), (), tram=("F_XX000", "b_01", 7))
PIC = np.full((128, 128, 3), 70, np.uint8)
TOP, SIDE = [(-60, 90, -200), (60, 90, -200), (-60, 90, 200)], (30, 10, 150)     # x to the left, y UP, z ahead


def spawn(points=RING, flags=1, at=(0, 0, 1400), name="b_01", extra=0):
    e = struct.pack("<I6f", 5, *at, 0, 0, 0).ljust(64, b"\0")
    w = struct.pack("<hhBB2x", 3, len(points), flags, 0) + b"".join(struct.pack("<3f", *p) for p in points)
    row = struct.pack("<BBhhhhhh", 1, 0, 4, 1, 0, 1, 0, 0).ljust(0x2C, b"\0") + e + w
    empty = struct.pack("<BBhhhhhh", 1, 0, 4, 1, 0, 0, 0, 0).ljust(0x2C, b"\0") + e
    return (12, name, struct.pack("<2i", 2, 1 + extra) + empty * extra + row)


def model():
    p = TOP + [(60, 90, 200)]
    vif = ofix.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], p, [ofix.GREY] * 4, [4])
    return ofix.model([(0, [(vif, [0])])])


def places(rows=None):
    """BAR type 23: group, ?, command, type, shape, bone, x, y, z, up, across, high; the made-up model's bone has KH2's own axes (x left, y up, z ahead)"""
    rows = rows or [(0, 0, 0, 1, 3, 0, 0, 0, 0, 90, 100, 100), (0, 0, 437, 5, 0, 0, 0, 0, 300, 50, 60, 70), (0, 0, 438, 5, 0, 0, 0, 0, 100, 160, 100, 30), (0, 0, 0, 3, 3, 0, 0, 0, 10, 100, 25, 25),
                    (3, 0, 437, 5, 0, 0, 0, 0, 500, 50, 60, 70), (0, 0, 623, 5, 0, 0, 0, 0, 100, 160, 100, 30), (0, 0, 60, 5, 0, 0, 0, 0, 0, 0, 10, 10)]
    return struct.pack("<4I", len(rows), 1, 0, 0).ljust(0x40, b"\0") + b"".join(struct.pack("<BBhBBhhhhhhh", *r) for r in rows)


def thing(asks=None):
    return fix.bar([(4, "m", model()), (7, "tim_", gf.tim([PIC])), (3, "ai", b"x"), (23, "col", asks or places())])


def solid(x=(-50, 50), y=(-4, 80), z=(-190, 190), bone=0):
    p = [(a, b, c) for a in x for b in y for c in z]
    faces = [([p[0], p[1], p[3]], (-1, 0, 0), 0x1F2, 0), ([p[4], p[6], p[7]], (1, 0, 0), 0x1F2, 0), ([p[2], p[3], p[7]], (0, 1, 0), 0x3F1, 0), ([p[0], p[4], p[5]], (0, -1, 0), 0x1F2, 0)]
    c = bytearray(fix.coct([(q, n, f, g) for q, n, f, g in faces]))
    return fix.bar([(32, "wave", b""), (38, "col_", struct.pack("<4I", 1, 1, bone, 16) + bytes(c))])


def way(rows):
    return np.array(rows, float).reshape(-1, 4)


class Way(unittest.TestCase):
    def setUp(self):
        self.t = tram.route(*tram.path(fix.bar([spawn(extra=2)]), "b_01"))
        self.w = way(self.t["way"])

    def test_it_goes_round_along_the_points(self):
        """never farther from the drawn line than KH2 lets it, and near each of its points"""
        pts = ground.gmod(RING)
        for p in pts:
            self.assertLess(np.linalg.norm(self.w[:, :2] - p[:2], axis=1).min(), 100 / K + self.t["step"])
        self.assertLess(np.abs(self.w[:, 2] - pts[0][2]).max(), 1)
        a = np.unwrap(np.arctan2(self.w[:, 1], self.w[:, 0]))
        self.assertAlmostEqual(a[-1] - a[0], -2 * math.pi, delta=0.1)     # KH2: from +z to +x = to the right = Garry's Mod's yaw falls

    def test_even_steps_and_no_seam(self):
        d = np.linalg.norm(np.diff(np.vstack([self.w, self.w[:1]])[:, :3], axis=0), axis=1)
        self.assertLess(np.abs(d / self.t["step"] - 1).max(), 0.15)     # (it loses a little where KH2 brings it back to the line)

    def test_it_looks_where_it_drives(self):
        """a little behind: along the last piece of its way (EXE, script): in a turn to the right it still looks to the left of its way"""
        n = np.roll(self.w, -1, 0) - self.w
        off = (self.w[:, 3] - np.degrees(np.arctan2(n[:, 1], n[:, 0])) + 180) % 360 - 180
        self.assertGreater(np.median(off), 1)
        self.assertGreater(off.min(), -3)
        self.assertLess(off.max(), 12)

    def test_the_same_table_every_time(self):
        self.assertEqual(json.dumps(self.t), json.dumps(tram.route(*tram.path(fix.bar([spawn(extra=2)]), "b_01"))))

    def test_what_is_no_way_round(self):
        for bad in (spawn(RING[:2]), spawn(flags=0), spawn(flags=3), spawn(name="b_02"), spawn([(float("nan"), 0, 0)] * 5), spawn([(1, 0, 1)] * 5), spawn([(9e6 * x, y, z) for x, y, z in RING])):
            with self.assertRaises(ValueError):
                tram.route(*tram.path(fix.bar([bad]), "b_01"))


class Body(unittest.TestCase):
    def test_the_box(self):
        """in the tram's own axes: x ahead, y to the left, z up, from its place on the way"""
        lo, hi = tram.box(solid(), thing())
        np.testing.assert_allclose(lo, np.array((-190 - tram.BACK, -50, -4)) / K, atol=0.01)
        np.testing.assert_allclose(hi, np.array((190 - tram.BACK, 50, 80)) / K, atol=0.01)

    def test_no_box(self):
        for bad in (fix.bar([(32, "wave", b"")]), solid(bone=4), solid(x=(5, 5))):
            with self.assertRaises(ValueError):
                tram.box(bad, thing())

    def test_the_model_stands_as_the_box(self):
        got = tram.lists(fix.bar([(4, "m", model()), (7, "t", gf.tim([PIC]))]), lambda l, t: None)
        p = np.array(got[0]["tris"], float).reshape(-1, 9)[:, :3]
        want = {tuple(np.round(((z - tram.BACK) / K, x / K, y / K), 3)) for x, y, z in TOP}
        self.assertTrue(want <= {tuple(np.round(q, 3)) for q in p}, p)


class Asks(unittest.TestCase):
    def test_where_and_towards_what(self):
        """only the two commands, only groups that are on, the second one's two numbers once; in the tram's own axes"""
        react, aim = tram.asks(thing())
        np.testing.assert_allclose(react, [[1, *np.array((300 - tram.BACK, 0, 50, 60, 70)) / K], [2, *np.array((100 - tram.BACK, 0, 160, 100, 30)) / K]], atol=0.01)
        np.testing.assert_allclose(aim, [(10 - tram.BACK) / K, 0], atol=0.01)

    def test_what_is_wrong_costs_only_the_jump(self):
        one = (0, 0, 437, 5, 0, 0, 0, 0, 300, 50, 60, 70)
        aim = (0, 0, 0, 3, 3, 0, 0, 0, 10, 100, 25, 25)
        for rows in ([one], [aim], [one[:4] + (1,) + one[5:], aim], [one[:5] + (9,) + one[6:], aim], [one[:-1] + (0,), aim]):
            said = []
            t = tram.table(fix.bar([spawn()]), thing(places(rows)), solid(), "b_01", said.append)
            self.assertEqual((sorted(t), len(said)), (["hi", "lo", "step", "way"], 1), rows)


class Sound(unittest.TestCase):
    def test_once(self):
        b = tram.wav(np.full((480, 2), 1000, np.int16), 48000)
        self.assertNotIn(b"smpl", b)
        self.assertEqual(struct.unpack_from("<I", b, b.index(b"data") + 4)[0], 441 * 2)

    def test_how_far(self):
        """EXE: the root of the room's number x 355 cm; a room without one, a world, a file that is not there: 100"""
        rooms = struct.pack("<I", 3) + b"".join(struct.pack("<12h", 20, n, *[0] * 10) for n in (-1, 400, 900))
        info = fix.bar([(0, "xx", rooms), (0, "tt", rooms)])
        for key, n in (("tt00", 100), ("tt01", 400), ("tt02", 900), ("tt03", 100), ("yy01", 100)):
            self.assertAlmostEqual(tram.far(info, key), math.sqrt(n) * 355 / K, delta=0.06)
        self.assertEqual(tram.far(None, "tt01"), tram.far(b"BAR", "tt01"))

    def test_a_loop_in_one_channel(self):
        """what comes before the loop, the loop once, its marks"""
        x = np.zeros((4800, 2), np.int16)
        x[:, 0], x[:, 1] = 1000, 3000
        b = tram.wav(x, 48000, 1200, 4800)
        self.assertEqual(struct.unpack_from("<HHI", b, 20), (1, 1, soundfiles.OUT_RATE))
        at = b.index(b"smpl")
        start, end = struct.unpack_from("<2I", b, at + 8 + 36 + 8)
        self.assertEqual((start, end), (round(1200 * 44100 / 48000), round(4800 * 44100 / 48000) - 1))
        n = struct.unpack_from("<I", b, b.index(b"data") + 4)[0] // 2
        self.assertEqual(n, end + 1)
        self.assertAlmostEqual(np.frombuffer(b, "<i2", 1, b.index(b"data") + 8 + 4000)[0], 2000, delta=2)


class Whole(unittest.TestCase):
    """the bake and the converter"""
    def go(self, files=(), ps2=False, row=ROW):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        have = {ROW.map: fix.with_picture([(0, 0x4001, gf.quad(0, 0, 254, 254))], [[0]], [0], [PIC]), ROW.ard: fix.bar([(12, "m_00", struct.pack("<2i", 2, 0)), spawn()]),
                ROW.obj(".mdlx"): thing(), ROW.obj(".a.us"): solid()}
        have.update(files)
        for rel, b in have.items():
            if b is not None:
                p = os.path.join(d.name, "kh2", *rel.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(b)
        said, out = io.StringIO(), os.path.join(d.name, "addon")
        with contextlib.redirect_stdout(said), mock.patch.object(ground, "table", side_effect=lambda *a: ({"v": 1, "body": [], "attack": [], "camera": [], "light": [], "entries": [], "exits": []}, 0)), \
                mock.patch.object(areas, "AREAS", {row.key: row}):
            self.assertEqual(bake.bake(os.path.join(d.name, "kh2"), os.path.join(d.name, "bake", "town"), ps2, (row,)), [row.key], said.getvalue())
            towndata.build(os.path.join(d.name, "bake"), out)

        def load(name):
            with open(os.path.join(d.name, "bake", "town", row.key, name), encoding="utf-8") as f:
                return json.load(f)
        return load("ground.json"), load("picture.json"), said.getvalue(), out

    def test_the_ground_has_its_way_and_box_the_picture_its_model(self):
        for ps2 in (False, True):
            g, p, said, out = self.go(ps2=ps2)
            self.assertEqual(sorted(g["tram"]), ["aim", "hi", "lo", "react", "step", "way"], said)
            self.assertEqual(p["objects"]["tram"], {"model": 0}, said)
            self.assertEqual(p["objects"]["things"], [])
            self.assertNotIn("Twilight Town: ", said)
            gen = os.path.join(out, *towndata.GEN).replace("\\", "/")
            if LUAJIT is None:     # (a player's copy has none: tools/Get-LuaJit.ps1)
                continue
            r = subprocess.run([LUAJIT, "-e", """package.path = 'addon/kh2sora/lua/?.lua;' .. package.path
                local T, O = require('kh2sora.core.towntram'), require('kh2sora.core.townobj')
                local g, p = dofile('%s/town_tt77.lua'), dofile('%s/town_tt77_pic.lua')
                assert(T.check(g.tram)) assert(O.check(p.objects)) assert(p.objects.tram.model == 1) print('fine')""" % (gen, gen)], capture_output=True, text=True, cwd=REPO)
            self.assertEqual(r.stdout.strip(), "fine", r.stderr)

    def test_what_is_missing_costs_only_the_tram(self):
        for files in ({ROW.obj(".a.us"): None}, {ROW.obj(".mdlx"): None}, {ROW.obj(".a.us"): b"BAR"}, {ROW.ard: fix.bar([(12, "m_00", struct.pack("<2i", 2, 0))])}):
            g, p, said, _ = self.go(files)
            self.assertNotIn("tram", g)
            self.assertNotIn("objects", p)
            self.assertEqual(said.count("Twilight Town: the tram of Made-up Square is not in this build"), 1, said)
        g, p, said, _ = self.go(row=ROW._replace(tram=()))
        self.assertNotIn("tram", g)
        self.assertNotIn("Twilight Town: ", said)

    def test_a_broken_model_leaves_the_solid(self):
        """the same solid on all PCs, whatever one's pictures do: nobody may be stopped by a tram that another one does not have"""
        g, p, said, _ = self.go({ROW.obj(".mdlx"): fix.bar([(4, "m", model()), (7, "tim_", b"")])})
        self.assertIn("tram", g, said)
        self.assertNotIn("objects", p)

    def test_the_sound_is_carried(self):
        with mock.patch.object(tram, "sound", return_value=b"RIFF"):
            _, p, _, out = self.go()
        self.assertEqual(p["objects"]["tram"], {"model": 0, "sound": True, "jump": True, "jumpon": True, "far": tram.far(None, "tt77")})
        with open(os.path.join(out, *towndata.GEN, "town_tt77_pic.lua"), encoding="utf-8") as f:
            text = f.read()
        self.assertIn("far", text)
        for n in ("tram", "jump", "jumpon"):
            with open(os.path.join(out, "sound", "kh2sora_town", "tt77_%s.wav" % n), "rb") as f:
                self.assertEqual(f.read(), b"RIFF")
            self.assertIn("kh2sora_town/tt77_%s.wav" % n, text)
        towndata.clear_output(out)
        self.assertEqual(os.listdir(os.path.join(out, "sound", "kh2sora_town")), [])


class Names(unittest.TestCase):
    def test_the_files_of_the_tram_belong_to_its_area(self):
        self.assertTrue(ROW.owns(ROW.obj(".mdlx")))
        self.assertTrue(ROW.owns(ROW.obj(".mdlx", "remastered") + "/-0.dds"))
        self.assertTrue(ROW.owns(ROW.map) and ROW.owns(ROW.hd(3)))
        self.assertFalse(ROW.owns("pkg/original/obj/F_XX0001.mdlx"))
        self.assertFalse(ROW._replace(tram=()).owns(ROW.obj(".mdlx")))

    def test_only_tram_common_has_one(self):
        self.assertEqual([a.key for a in areas.ALL.values() if a.tram], ["tt07"])


if __name__ == "__main__":
    unittest.main()
