"""The wall of fire of Data Axel's room (builder/arena/wallfx.py). Made-up plays only.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_wallfx.py
With the player's own files (never in git): GMODSORA_WALL_KH2 = an extract with kh2_fifth/original/map/tt20.map (a PC one with its remastered pictures;
GMODSORA_WALL_PS2 = the same from the disc, optional: both must give the same shapes).
"""
import json
import math
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np
from PIL import Image

BUILDER = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
from arena import wallfx  # noqa: E402
from gmod import fxpack  # noqa: E402

REAL, REAL2 = os.environ.get("GMODSORA_WALL_KH2", ""), os.environ.get("GMODSORA_WALL_PS2", "")
ADD, ALPHA, TAKES = (1, 1, 5, 2), (1, 1, 5, 6), (1, 3, 5, 2)
TEX = [0x1000 | 7 << 26 | 7 << 30, 0x1001 | 6 << 26 | 6 << 30]      # two pages: 128 x 128 and 64 x 64


def ring(r=750.0, high=300.0, n=16, turn=0.0, u=0.0, v=0.0, alpha=16448):
    """a round curtain of n quads in KH2's effect space (y down), turned by turn degrees and its picture moved"""
    at = lambda k: (math.radians(360 / n * k + turn), k / n)   # noqa: E731
    out = []
    for k in range(n):
        (a, s), (b, t) = at(k), at(k + 1)
        c = [(a, 0, s, 1), (b, 0, t, 1), (a, high, s, 0), (a, high, s, 0), (b, 0, t, 1), (b, high, t, 0)]
        out += [[r * math.cos(g), -h, r * math.sin(g), 0, 0, 0, p + u, q + v, 0, 0, 20000, 16448, 8000, alpha] for g, h, p, q in c]
    return np.array(out)


def spark(x, up, w=50.0):
    return np.array([[x, -up, 785.0, sx * w, sy * w, 0, 0, 0, 0, 0, 16448, 16448, 8224, 16448] for sx, sy in ((1, 1), (-1, 1), (1, -1), (1, -1), (-1, 1), (-1, -1))])


def gap(corners):
    """the widest hole of a curtain, degrees, seen from the middle: between two places next to each other where its low edge has a corner"""
    v = np.array([r[:3] for r in corners])
    low = v[v[:, 1] < v[:, 1].min() + 5]
    a = np.unique(np.degrees(np.arctan2(low[:, 2], low[:, 0])).round(1) % 360)
    return float(np.diff(np.append(a, a[0] + 360)).max())


LIFE = 5


def play(steps, turn=-364, still=False):
    """as wallfx.play: two curtains and one spark a step that lives LIFE steps -> (steps, births)"""
    frames, births = [], []
    for k in range(steps):
        births.append([k, [spark(k % 7, 100 + 10 * a) for a in range(LIFE)]])
        frames.append([((TEX[0], 23, 0) + ALPHA, ring(turn=turn * k * 360 / 65536, u=-0.046875 * k, v=0.0390625 * k)),
                       ((TEX[1], 23, 0) + (ADD if still else TAKES), ring(r=790, turn=0 if still else 182 * k * 360 / 65536)),
                       ((TEX[0], 43, 33) + ADD, np.concatenate([spark(b % 7, 100 + 10 * (k - b)) for b in range(max(0, k - LIFE + 1), k + 1)]))])
    return frames, births


def pages(small=True):
    rng = np.random.default_rng(3)
    big = [np.repeat(np.repeat(rng.integers(0, 256, (s, s, 4), np.uint8), 2, 0), 2, 1) for s in (128, 64)]
    return [b[::2, ::2] for b in big], big


class Motion(unittest.TestCase):
    def test_turn_and_slide(self):
        frames, _ = play(80)
        m = wallfx.motion([f[0][1] for f in frames])
        self.assertEqual(m["turn"], -364)
        self.assertAlmostEqual(m["u"], -0.046875, 6)
        self.assertAlmostEqual(m["v"], 0.0390625, 6)

    def test_still(self):
        frames, _ = play(80, still=True)
        self.assertEqual(wallfx.motion([f[1][1] for f in frames]), {"turn": 0, "u": 0, "v": 0})

    def test_what_is_no_fixed_shape_is_refused(self):
        rows = [ring(high=300 + k) for k in range(80)]
        with self.assertRaisesRegex(ValueError, "no fixed shape"):
            wallfx.motion(rows)
        rows = [ring(alpha=16448 - 40 * k) for k in range(80)]
        with self.assertRaisesRegex(ValueError, "no fixed shape"):
            wallfx.motion(rows)


class Loop(unittest.TestCase):
    def test_round_without_a_seam(self):
        _, births = play(60)
        got = wallfx.loop(births, 20, 30)
        self.assertEqual(len(got), 30)
        self.assertEqual({len(g) for g in got}, {6 * LIFE})                # never empty, also where it begins again
        ages = lambda g: sorted(int(round((-r[1] - 100) / 10)) for r in g[::6])   # noqa: E731
        for g in got:
            self.assertEqual(ages(g), list(range(LIFE)))
        # what is there in the last step goes on in the first one
        nxt = {(r[0], r[1] - 10) for r in got[-1][::6] if r[1] > -140}
        self.assertTrue(nxt <= {(r[0], r[1]) for r in got[0][::6]})

    def test_too_short(self):
        with self.assertRaises(ValueError):
            wallfx.loop([[k, [spark(0, 0)] * 40] for k in range(90)], 0, 30)


class Pictures(unittest.TestCase):
    def test_the_hd_one_is_found_by_its_looks(self):
        small, big = pages()
        self.assertEqual([wallfx.nearest(s, big[::-1]) for s in small], [1, 0])

    def test_no_such_picture(self):
        small, big = pages()
        self.assertIsNone(wallfx.nearest(small[0], [big[1], 255 - big[0]]))


def bake(root, ps2=False, frames=None, hd=True, file=True):
    kh2, out, lines = os.path.join(root, "kh2"), os.path.join(root, "bake", "wall"), []
    p = os.path.join(kh2, *wallfx.MAP.split("/"))
    small, big = pages()
    if file:
        os.makedirs(os.path.dirname(p))
        with open(p, "wb") as f:
            f.write(b"made up")
        if hd:
            d = os.path.join(kh2, *os.path.dirname(wallfx.HD).split("/"))
            os.makedirs(d)
            for k, b in enumerate(big):
                Image.fromarray(b).save(os.path.join(d, "-%d.dds" % (k + 3)))
    got = frames or play(wallfx.WARM + wallfx.LOOP + 40)
    with mock.patch.object(wallfx, "play", lambda data, steps: (*got, dict(zip(map(wallfx.page, TEX), small)))), mock.patch.object(wallfx, "SHAPES", 2), \
            mock.patch.object(wallfx, "RADIUS", 750):
        r = wallfx.bake(kh2, out, ps2=ps2, log=lines.append)
    return r, out, lines


class Whole(unittest.TestCase):
    def test_pack_table_pictures(self):
        with tempfile.TemporaryDirectory() as t:
            r, _, lines = bake(t)
            self.assertEqual((r, len(lines)), ("pc", 1), lines)
            out = os.path.join(t, "addon")
            self.assertEqual(wallfx.write(os.path.join(t, "bake"), out, log=lines.append), "ok")
            self.assertFalse(any(x.startswith(wallfx.TELL) for x in lines), lines)   # tools/Setup.ps1 shows those to the player: only what they should know
            els = fxpack.read_pack(os.path.join(out, "data_static", "kh2sora", "fx", "tt20wall.dat"))
            self.assertEqual(list(els), ["tt20wall.0", "tt20wall.1"])
            shape, fire = map(fxpack.decode_element, els.values())
            self.assertEqual((len(shape["frames"]), shape["bound"], shape["half"]), (1, False, True))
            self.assertEqual([(b[0], b[1], len(b[3])) for b in shape["frames"][0]], [("tt20wall0", 1, 96), ("tt20wall1", 2, 96)])
            for b in shape["frames"][0]:                                 # 16 quads each: closed all round, and gap() sees a missing one
                self.assertAlmostEqual(gap(b[3]), 22.5, 0)
                self.assertGreater(gap(b[3][12:]), 40)
            v = shape["frames"][0][0][3][0]
            self.assertAlmostEqual(math.hypot(v[0], v[2]), 750, 0)
            self.assertEqual(v[7:], (156, 128, 62, 255))                 # KH2's own numbers, 128 = full
            self.assertEqual((len(fire["frames"]), fire["loop"]), (2 * wallfx.LOOP, True))
            for k in range(0, len(fire["frames"]), 2):                    # each of KH2's steps for two frames
                self.assertEqual(fire["frames"][k], fire["frames"][k + 1])
                self.assertEqual(fire["frames"][k][0][2] & 1, 1)
            with open(os.path.join(out, "lua", "kh2sora", "gen", "bosswall.lua")) as f:
                text = f.read()
            self.assertIn('v=1', text)
            self.assertIn('pack="tt20wall"', text)
            self.assertIn("r=750", text)
            self.assertIn("len=%d" % (2 * wallfx.LOOP), text)
            for n, side in (("tt20wall0", 256), ("tt20wall1", 128)):
                with open(os.path.join(out, "materials", "kh2sora", "fx", n + ".vtf"), "rb") as f:
                    b = f.read()
                self.assertEqual(struct.unpack_from("<4s3IHHI", b), (b"VTF\0", 7, 2, 80, side, side, 0x2200))
                self.assertEqual(struct.unpack_from("<I", b, 52)[0], 12)
                self.assertEqual(np.frombuffer(b[-side * side * 4:], np.uint8).reshape(side, side, 4)[..., [2, 1, 0, 3]].tolist(), pages()[1][n[-1] == "1"].tolist())

    def test_a_disc_build_takes_the_discs_pictures(self):
        with tempfile.TemporaryDirectory() as t:
            r, out, _ = bake(t, ps2=True)
            self.assertEqual(r, "ps2")
            with Image.open(os.path.join(out, "tt20wall0.png")) as im:
                self.assertEqual(im.size, (128, 128))

    def test_a_pc_without_its_hd_pictures_takes_the_small_ones(self):
        with tempfile.TemporaryDirectory() as t:
            r, out, lines = bake(t, hd=False)
            self.assertEqual((r, len(lines)), ("pc", 2))
            self.assertTrue(lines[0].startswith(wallfx.TELL))
            with Image.open(os.path.join(out, "tt20wall0.png")) as im:
                self.assertEqual(im.size, (128, 128))

    def test_no_file(self):
        with tempfile.TemporaryDirectory() as t:
            old = os.path.join(t, "bake", "wall")
            os.makedirs(old)
            r, out, lines = bake(t, file=False)
            self.assertEqual((r, len(lines), os.path.exists(out)), ("none", 1, False))
            addon = os.path.join(t, "addon")
            for p in wallfx.outputs(addon):                               # an older build's
                os.makedirs(os.path.dirname(p), exist_ok=True)
                open(p, "w").close()
            lines = []
            self.assertEqual(wallfx.write(os.path.join(t, "bake"), addon, log=lines.append), "none")
            self.assertEqual((len(lines), [p for p in wallfx.outputs(addon) if os.path.exists(p)]), (1, []))

    def test_a_broken_file_costs_the_wall_only(self):
        with tempfile.TemporaryDirectory() as t:
            with mock.patch.object(wallfx, "motion", side_effect=ValueError("odd")):
                r, out, lines = bake(t)
            self.assertEqual((r, len(lines), os.path.exists(out)), ("failed", 1, False))
            self.assertIn("odd", lines[0])

    def test_a_table_that_cannot_be_written_leaves_nothing(self):
        with tempfile.TemporaryDirectory() as t:
            bake(t)
            os.remove(os.path.join(t, "bake", "wall", "tt20wall1.png"))
            lines, addon = [], os.path.join(t, "addon")
            self.assertEqual(wallfx.write(os.path.join(t, "bake"), addon, log=lines.append), "failed")
            self.assertTrue(lines[0].startswith("WARNING wall of fire"))
            self.assertEqual([p for p in wallfx.outputs(addon) if os.path.exists(p)], [])

    def test_not_kh2s_wall(self):
        with tempfile.TemporaryDirectory() as t:
            with mock.patch.object(wallfx, "RADIUS", 750):
                frames, births = play(wallfx.WARM + wallfx.LOOP + 40)
                r, _, lines = bake(t, frames=([f[1:] for f in frames], births))
            self.assertEqual((r, len(lines)), ("failed", 1))


@unittest.skipUnless(REAL, "GMODSORA_WALL_KH2 not set")
class Real(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.got = {}
        for name, kh2 in (("pc", REAL), ("ps2", REAL2)):
            if kh2:
                lines, out = [], os.path.join(cls.tmp.name, name)
                r = wallfx.bake(kh2, os.path.join(out, "wall"), ps2=name == "ps2", log=lines.append)
                w = wallfx.write(out, out, log=lines.append)
                cls.got[name] = (r, w, out, lines)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def els(self, name="pc"):
        return [fxpack.decode_element(p) for p in fxpack.read_pack(os.path.join(self.got[name][2], "data_static", "kh2sora", "fx", "tt20wall.dat")).values()]

    def test_built(self):
        for name, (r, w, _, lines) in self.got.items():
            self.assertEqual((r, w, len(lines)), (name, "ok", 2), lines)

    def test_closed_all_round_and_kh2s_size(self):
        shape, fire = self.els()
        bs = shape["frames"][0]
        self.assertEqual([b[1] for b in bs], [1, 0, 1, 0, 2, 0])
        self.assertTrue(7000 < sum(len(b[3]) for b in bs) + 312 < 7700)
        for b in bs[:5]:
            v = np.array([r[:3] for r in b[3]])
            self.assertTrue(746 < np.hypot(v[:, 0], v[:, 2]).min() and np.hypot(v[:, 0], v[:, 2]).max() < 749)
            self.assertLess(gap(b[3]), 8)
        top = max(r[1] for r in bs[0][3])
        self.assertTrue(1070 < top < 1085)
        rim = np.array([r[:3] for r in bs[5][3]])
        r = np.hypot(rim[:, 0], rim[:, 2])
        self.assertTrue(608 < r.min() < 610 and 812 < r.max() < 814 and np.ptp(rim[:, 1]) < 0.1)
        for f in fire["frames"]:
            self.assertGreaterEqual(len(f[0][3]), 250)

    def test_the_disc_has_the_same_shapes(self):
        if "ps2" not in self.got:
            self.skipTest("GMODSORA_WALL_PS2 not set")
        def read(name, *at):
            with open(os.path.join(self.got[name][2], *at), "rb") as f:
                return f.read()
        self.assertEqual(*(read(n, "data_static", "kh2sora", "fx", "tt20wall.dat") for n in ("pc", "ps2")))
        self.assertEqual(*(read(n, "lua", "kh2sora", "gen", "bosswall.lua") for n in ("pc", "ps2")))
        for k in range(4):                                                # the PC's pictures are twice as large
            w, h = (struct.unpack_from("<HH", read(n, "materials", "kh2sora", "fx", "tt20wall%d.vtf" % k), 16) for n in ("pc", "ps2"))
            self.assertEqual(w, (2 * h[0], 2 * h[1]))

    def test_moves_as_kh2s_own_play(self):
        with open(os.path.join(self.got["pc"][2], "wall", "wall.json")) as f:
            self.assertEqual([x["turn"] for x in json.load(f)["layers"]], [-509, 0, -364, 182, -546, 0])   # DATA map/tt20.map: 509, 364, -182, 546 of the programs' AngleLoop, about an axis that points down


if __name__ == "__main__":
    unittest.main()
