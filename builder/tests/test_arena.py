"""The real glass under Roxas: builder/arena (reader, bake, texture files) and builder/gmod/arenadata.py (gen/arena.lua). Made-up room files only.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_arena.py
With the player's own files (never in git): GMODSORA_GLASS_KH2 = an extract with kh2_fifth/original/map/eh21.map (+ its remastered pictures).
"""
import json
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
REPO = os.path.normpath(os.path.join(BUILDER, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, HERE)
import glassfix as gf  # noqa: E402
from PIL import Image  # noqa: E402
from arena import dxt, glassbake, kh2map  # noqa: E402
from gmod import arenadata  # noqa: E402

REAL = os.environ.get("GMODSORA_GLASS_KH2", "")
FIXTURE = os.path.join(REPO, "tests", "fixtures", "arena_ref.lua")


MADE_UP = {"PIECES": 4, "RADIUS": 141.4}   # what the made-up room has instead of KH2's 16 pieces and 1250 cm


def bake(root, ps2=False, known=True, expect=None, **kw):
    """known: the files are the ones of the list (as far as the bake is told)"""
    out, lines = os.path.join(root, "bake", "arena"), []
    gf.extract(os.path.join(root, "kh2"), **kw)
    with mock.patch.multiple(glassbake, **dict(MADE_UP, **(expect or {}))), mock.patch.object(glassbake, "changed", lambda *_: [] if known else ["x"]):
        r = glassbake.bake(os.path.join(root, "kh2"), out, ps2=ps2, log=lines.append)
    gone = [glassbake.TELL + "the file of %s's room was not found in your game, so the fight against %s takes place on the normal map" % (n, n) for n in OTHERS]
    assert [x for x in lines if x in gone] == gone, lines                 # one line for each room that is not there, and nothing else about them
    return r, out, [x for x in lines if x not in gone]


OTHERS = [n.capitalize() for n in glassbake.AREA if n != "roxas"]        # never there here: test_roombake.py, test_depthsbake.py, test_arena_org4.py


class Reader(unittest.TestCase):
    def setUp(self):
        self.parts = {(t, n): b for t, n, b in kh2map.parts(gf.room())}

    def test_model(self):
        c = kh2map.chunks(self.parts[4, "MAP"])
        self.assertEqual([x.tex for x in c], [0, 1, 2, 3, 4])
        self.assertEqual(c[1].pos.shape, (2, 3, 3))
        self.assertEqual(sorted(map(tuple, c[1].pos.reshape(-1, 3).tolist()))[0], (-100.0, 0.0, -100.0))
        self.assertEqual(c[1].uv[0].tolist(), [[0, 0], [1, 0], [0, 1]])
        self.assertEqual(c[1].uv[1].tolist(), [[1, 0], [1, 1], [0, 1]])   # flag 0x30: the other way round

    def test_layers(self):
        c = kh2map.chunks(self.parts[4, "SK0"])
        self.assertEqual([(x.alpha, x.add, x.scroll) for x in c], [(False, False, 0), (True, False, 1), (True, True, 2)])
        self.assertEqual(c[2].rgba[0, 0].tolist(), [84, 84, 84, 32])
        s = kh2map.scrolls(self.parts[7, "SK0"])
        self.assertAlmostEqual(s[0][0], 0.001, 7)
        self.assertAlmostEqual(s[1][1], 0.0005, 7)

    def test_pictures(self):
        got = kh2map.pictures(self.parts[7, "MAP"])
        for a, b in zip(got, gf.images()):
            np.testing.assert_array_equal(a[..., :3], b)
            self.assertEqual(int(a[..., 3].min()), 255)

    def test_pictures_sent_in_their_own_format(self):
        """their rows lie plainly one after the other; what is sent as 32 bit lies in the PS2's own order"""
        rng = np.random.default_rng(1)
        images = [np.repeat(rng.integers(0, 256, (gf.SIZE * gf.SIZE, 1), np.uint8), 3, 1).reshape(gf.SIZE, gf.SIZE, 3),
                  np.repeat(rng.integers(0, 16, (gf.SIZE * gf.SIZE, 1), np.uint8) * 9, 3, 1).reshape(gf.SIZE, gf.SIZE, 3)] * 2
        for own in ({}, {0: 0x13}, {1: 0x14}, {0: 0x13, 1: 0x14}):
            got = kh2map.pictures(gf.tim(images, own=own))
            self.assertEqual(len(got), 4)
            for k, b in enumerate(images):
                np.testing.assert_array_equal(got[k][..., :3], b, "%s, picture %d" % (own, k))
        for own in ({0: 0x02}, {1: 0x1B}):                              # no format we know
            with self.assertRaisesRegex(ValueError, "picture %d: sent as 0x" % next(iter(own))):
                kh2map.pictures(gf.tim(images, own=own))
        t = bytearray(gf.tim(images, own={0: 0x13}))                    # 8 bit pictures cannot be sent as 4 bit
        at = struct.unpack_from("<I", t, 20)[0] + 0x90
        i = t.index(struct.pack("<Q", 0x50), at) - 8
        struct.pack_into("<Q", t, i, 0x14 << 56 | 0x2000 << 32)
        with self.assertRaisesRegex(ValueError, "picture 0: sent as 0x14"):
            kh2map.pictures(bytes(t))

    def test_broken(self):
        for bad in (b"", b"BAR\x01" + bytes(12), gf.room()[:900]):
            with self.assertRaises((ValueError, struct.error, IndexError, KeyError)):
                p = {(t, n): b for t, n, b in kh2map.parts(bad)}
                kh2map.chunks(p[4, "MAP"])


class Bake(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name

    def tearDown(self):
        self.tmp.cleanup()

    def read(self, out):
        with open(os.path.join(out, "arena.json"), encoding="utf-8") as f:
            j = json.load(f)
        return j["roxas"], np.asarray(Image.open(os.path.join(out, j["roxas"]["glass"])).convert("RGB"))

    def test_pieces_lie_right(self):
        with mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            r, out, _ = bake(self.root, ps2=True)
            self.assertEqual(r, "ps2")
            j, a = self.read(out)
        self.assertEqual(a.shape, (256, 256, 3))
        self.assertAlmostEqual(j["r"], 100 * 2 ** .5, 2)          # the farthest corner of the made-up square
        at = lambda x, z: a[int((z / j["r"] + 1) * 128), int((x / j["r"] + 1) * 128)].tolist()   # noqa: E731
        for (x, z), c in zip(((-50, -50), (50, -50), (-50, 50), (50, 50)), gf.COLOURS):
            self.assertLess(np.abs(np.subtract(at(x, z), c)).max(), 3, (x, z))
        self.assertGreater(min(at(-97, -97)), 170)                 # the mark at u = v = 0 of the first piece
        self.assertGreater(min(at(3, 3)), 170)                     # and of the last one
        for d in range(-90, -20, 5):                               # no line between two pieces of one colour's height
            self.assertGreater(max(at(d, -1)), 130)

    def test_pc_takes_the_hd_pictures(self):
        with mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            r, out, _ = bake(self.root, hd=gf.hd_images())
            j, a = self.read(out)
        self.assertEqual((r, j["source"], a.shape[0]), ("pc", "pc", 512))
        self.assertLess(abs(int(a[256 - 90, 256 - 90, 0]) - 200), 3)

    def test_ps2_build_never_takes_the_pc_picture(self):
        """user, 2026-12-22: PS2 builds always use the disc's own glass, also when the player has both"""
        with mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            r, out, _ = bake(self.root, ps2=True, hd=gf.hd_images())
            j, a = self.read(out)
        self.assertEqual((r, j["source"], a.shape[0]), ("ps2", "ps2", 256))
        self.assertLess(abs(int(a[128 - 45, 128 - 45, 0]) - 150), 3)

    def test_glow_reaches_over_the_rim_and_sky(self):
        with mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            _, out, _ = bake(self.root, ps2=True)
            j, _ = self.read(out)
        g = np.asarray(Image.open(os.path.join(out, j["glow"]["pic"])).convert("RGB")).astype(int)
        self.assertGreater(j["glow"]["r"], j["r"] + 40)
        self.assertEqual(int(g[0].max()), 0)                       # nothing at its own edge: no hard line
        self.assertGreater(g[g.shape[0] // 2, g.shape[1] // 2].max(), 40)
        self.assertEqual(j["glow"]["strength"], 0.55)
        ls = j["clouds"]["layers"]
        self.assertEqual([(x["pic"], x["solid"], x["add"], x["u"], x["v"]) for x in ls],
                         [(0, True, False, 0, 0), (1, False, False, 0.001, 0), (1, False, True, 0.0005, 0.0005)])
        self.assertEqual(len(ls[0]["tris"]), 2 * 3 * 7)            # x, y up, z, u, v, light, alpha
        self.assertEqual(ls[2]["tris"][5:7], [167, 64])            # 84 and 32 of 128, as parts of 255
        self.assertEqual(len(j["clouds"]["pics"]), 2)

    def test_the_wall_below(self):
        with mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            _, out, _ = bake(self.root, ps2=True)
            j, _ = self.read(out)
        w = j["wall"]
        self.assertEqual((len(w["pics"]), [(x["pic"], x["solid"], x["add"], x["u"], x["v"]) for x in w["layers"]]), (1, [(0, True, False, 0, 0)]))
        t = np.array(w["layers"][0]["tris"], float).reshape(-1, 7)
        self.assertEqual((len(t), t[:, 1].min(), t[:, 1].max(), t[:, 5].min(), t[:, 6].min()), (6, -50, 0, 255, 255))   # only what is not the floor

    def test_nothing_without_the_file_or_with_a_broken_one(self):
        lines, out = [], os.path.join(self.root, "a")
        os.makedirs(out)
        self.assertEqual(glassbake.bake(self.root, out, log=lines.append), "none")
        self.assertEqual((["Roxas" in x for x in lines], os.path.exists(out)), ([True] + [False] * len(OTHERS), False))   # (the others are the other rooms')
        for bad in (b"BAR\x01", gf.room()[:5000]):
            r, out, lines = bake(self.root, ps2=True, data=bad)
            self.assertEqual((r, len(lines), os.path.exists(out)), ("failed", 1, False))

    def test_pc_without_its_hd_pictures(self):
        r, out, lines = bake(self.root)
        self.assertEqual((r, len(lines), os.path.exists(out)), ("failed", 1, False))

    def test_a_floor_that_is_not_flat_is_not_taken(self):
        r, _, _ = bake(self.root, ps2=True, data=gf.room(floor_y=30.0))
        self.assertEqual(r, "failed")


class OtherCopies(unittest.TestCase):
    """Steam's copy, another print of the disc, a player's own floor: other bytes, but they read well"""
    setUp, tearDown = Bake.setUp, Bake.tearDown

    def run_(self, **kw):
        with mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            r, out, lines = bake(self.root, **kw)
        return r, os.path.isfile(os.path.join(out, "arena.json")), [x for x in lines if x.startswith(glassbake.TELL)]

    def test_other_hash_but_good_is_used_with_one_line(self):
        for kw in ({"hd": gf.hd_images()}, {"ps2": True}, {"hd": gf.hd_images(512)}):   # (a sharper floor of a player is welcome)
            r, there, told = self.run_(known=False, **kw)
            self.assertEqual((r, there, len(told)), ("ps2" if kw.get("ps2") else "pc", True, 1))
            self.assertIn("used", told[0])
        self.assertEqual(self.run_(hd=gf.hd_images())[2], [])        # the files of the list: nothing to say

    def test_what_is_not_kh2s_floor_is_not_used(self):
        hd = gf.hd_images()
        one_small = {k: a[:128, :128] if k == 2 else a for k, a in hd.items()}
        long = {k: a[:128] for k, a in hd.items()}
        odd = {k: a[:200, :200] for k, a in hd.items()}
        for kw in ({"hd": one_small}, {"hd": long}, {"hd": odd}, {"hd": {k: a for k, a in hd.items() if k != 3}}, {"ps2": True, "expect": {"PIECES": 16}},
                   {"ps2": True, "expect": {"RADIUS": 1250}}, {"ps2": True, "data": gf.room()[:5000]}, {"ps2": True, "data": b""}):
            for known in (True, False):
                r, there, told = self.run_(known=known, **kw)
                self.assertEqual((r, there, len(told)), ("failed", False, 1), kw.keys())
                self.assertIn("normal map", told[0])
            for f in os.listdir(os.path.join(self.root, "kh2", "kh2_fifth")):
                if f == "remastered":
                    import shutil
                    shutil.rmtree(os.path.join(self.root, "kh2", "kh2_fifth", f))

    def test_missing(self):
        lines = []
        self.assertEqual(glassbake.bake(self.root, os.path.join(self.root, "a"), log=lines.append), "none")
        self.assertEqual(["Roxas" in x for x in lines], [True] + [False] * len(OTHERS))
        self.assertTrue(lines[0].startswith(glassbake.TELL) and "normal map" in lines[0])

    def test_changed(self):
        rows = [["a/b.bin", 3, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"], ["a/c.bin", 1, "0" * 64]]   # sha256 of "abc"
        os.makedirs(os.path.join(self.root, "a"))
        for n, b in (("b", b"abc"), ("c", b"x")):
            with open(os.path.join(self.root, "a", n + ".bin"), "wb") as f:
                f.write(b)
        with mock.patch.object(glassbake, "_list", lambda ps2: rows):
            self.assertEqual(glassbake.changed(self.root, False), ["a/c.bin"])
            os.remove(os.path.join(self.root, "a", "c.bin"))
            self.assertEqual(glassbake.changed(self.root, False), [])   # missing is not changed: the bake finds that out itself

    def test_the_disc_gives_other_bytes(self):
        class Disc:
            def __enter__(self):
                return self

            def __exit__(self, *_):
                pass
        work = os.path.join(self.root, "w")
        self.assertEqual(glassbake.pick_iso("x", work, lambda _: (Disc(), lambda name: b"another print")), "partly")
        with open(os.path.join(work, "kh2", *glassbake.MAP.split("/")), "rb") as f:
            self.assertEqual(f.read(), b"another print")
        self.assertEqual(glassbake.pick_iso("x", work, lambda _: (Disc(), {}.__getitem__)), "partly")   # not on it at all: no error


class Textures(unittest.TestCase):
    def test_smooth_areas_stay_smooth(self):
        y, x = np.mgrid[0:64, 0:64]
        a = np.stack([x + 60, y * 2 + 40, 120 - x // 2], -1).astype(np.uint8)
        e = np.abs(dxt.undxt1(dxt.dxt1(a), 64, 64).astype(int) - a)
        self.assertLess(e.mean(), 2.2)
        self.assertLess(e.max(), 9)

    def test_flat_and_two_colours(self):
        a = np.zeros((8, 8, 3), np.uint8)
        a[:, 4:] = 255
        a[4:, :2] = 255
        np.testing.assert_array_equal(dxt.undxt1(dxt.dxt1(a), 8, 8), a)

    def test_vtf_has_all_smaller_copies(self):
        with tempfile.TemporaryDirectory() as d:
            for kind, want in (("dxt1", 8 * sum(max(1, s // 4) ** 2 for s in (64, 32, 16, 8, 4, 2, 1))), ("bgr", 3 * sum(s * s for s in (64, 32, 16, 8, 4, 2, 1)))):
                p = os.path.join(d, kind)
                n = dxt.vtf(p, np.full((64, 64, 3), 77, np.uint8), kind)
                with open(p, "rb") as f:
                    b = f.read()
                self.assertEqual((len(b), n), (80 + want, 80 + want))
                self.assertEqual(struct.unpack_from("<4s2I", b), (b"VTF\0", 7, 2))
                self.assertEqual(struct.unpack_from("<2H", b, 16), (64, 64))
                self.assertEqual((struct.unpack_from("<I", b, 52)[0], b[56]), (dxt.FORMATS[kind], 7))


class Convert(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        self.out = os.path.join(self.root, "addon")
        self.lines = []

    def tearDown(self):
        self.tmp.cleanup()

    def mats(self):
        d = os.path.join(self.out, "materials", "kh2sora", "arena")
        return sorted(os.listdir(d)) if os.path.isdir(d) else []

    def test_writes_and_clears(self):
        d = os.path.join(self.out, "materials", "kh2sora", "arena")
        os.makedirs(d)
        open(os.path.join(d, "crown.vtf"), "w").close()            # our own picture, shipped with the mod
        with mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            bake(self.root, ps2=True)
        self.assertEqual(arenadata.build(os.path.join(self.root, "bake"), self.out, log=self.lines.append), "ok")
        self.assertEqual(self.mats(), ["crown.vtf"] + sorted("kh2_roxas_" + n for n in (
            "cloud0.vtf", "cloud0_solid.vmt", "cloud1.vtf", "cloud1_add.vmt", "cloud1_alpha.vmt", "glass.vmt", "glass.vtf", "glow.vmt", "glow.vtf",
            "wall0.vtf", "wall0_solid.vmt")))
        for n in self.mats():                                      # KH2 multiplies and adds in the picture's own numbers, not in linear light
            if n.endswith(".vmt"):
                with open(os.path.join(d, n), encoding="ascii") as f:
                    b = f.read()
                self.assertTrue('"$gammacolorread" "1"' in b and '"$linearwrite" "1"' in b, n)
        with open(os.path.join(self.out, "lua", "kh2sora", "gen", "arena.lua"), encoding="ascii") as f:
            got = f.read()
        with open(FIXTURE, encoding="ascii") as f:
            self.assertEqual(got, f.read())                        # the table tests/test_arenadata.lua reads
        self.assertEqual(arenadata.build(os.path.join(self.root, "nothing"), self.out, log=self.lines.append), "none")
        self.assertEqual((self.mats(), os.path.exists(os.path.join(self.out, "lua", "kh2sora", "gen", "arena.lua"))), (["crown.vtf"], False))
        self.assertEqual(len(self.lines), 2)


    def test_a_locked_old_file_does_not_stop_the_convert(self):
        import types
        from gmod import compile as conv
        said = []
        with mock.patch.object(arenadata, "clear_output", side_effect=PermissionError("in use")), mock.patch.object(conv, "log", said.append):
            r = conv.write_arena(types.SimpleNamespace(bake=self.root, out=self.out))
        self.assertEqual((r, len(said)), ("failed", 1))
        self.assertIn("in use", said[0])

    def test_says_so_before_the_long_part(self):
        with mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            bake(self.root, hd=gf.hd_images())
        real, seen = arenadata._texture, []
        with mock.patch.object(arenadata, "_texture", lambda src, *a: seen.append((os.path.basename(src), len(self.lines))) or real(src, *a)):
            arenadata.build(os.path.join(self.root, "bake"), self.out, log=self.lines.append)
        self.assertEqual(seen[0], ("roxas_glass.png", 1))
        self.assertTrue(self.lines[0].startswith(glassbake.TELL))


class Lists(unittest.TestCase):
    def test_only_the_needed_files(self):
        def rows(n):
            with open(os.path.join(BUILDER, "arena", n), encoding="utf-8") as f:
                return json.load(f)["files"]
        pc, ps2 = rows("kh2_glass.json"), rows("ps2_glass.json")
        others = [a for n, a in glassbake.AREA.items() if n != "roxas"]    # (Data Axel's room: test_boss_axel.py; Sephiroth's: test_boss_sephiroth.py; the four's: test_arena_org4.py)
        self.assertEqual(others, ["/map/%s.map" % m for m in ("tt20", "hb01", "eh15", "bb15", "eh10", "hb33")])
        rx = lambda rows: [r for r in rows if not any(a in r[0] for a in others)]   # noqa: E731
        self.assertEqual([r[0] for r in rx(pc)], [glassbake.MAP] + [glassbake.HD % k for k in range(22)])
        self.assertEqual([(r[0], r[1]) for r in rx(ps2)], [(glassbake.MAP, "000eh/map/jp/eh21.map")])
        self.assertTrue(all(len(r[-1]) == 64 and r[-2] > 0 for r in pc + ps2))
        self.assertEqual([len({r[0] for r in x}) for x in (pc, ps2)], [len(pc), len(ps2)])


    def test_another_rooms_file_is_not_the_platforms(self):
        with tempfile.TemporaryDirectory() as t:
            for m in (glassbake.MAP, glassbake.MAP.replace("eh21", "tt20")):
                p = os.path.join(t, *m.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(b"changed")
            self.assertEqual((glassbake.changed(t, False), glassbake.changed(t, True)), ([glassbake.MAP], [glassbake.MAP]))


@unittest.skipUnless(REAL and os.path.isfile(os.path.join(REAL, *glassbake.MAP.split("/"))), "GMODSORA_GLASS_KH2 not set")
class Real(unittest.TestCase):
    def test_the_room(self):
        with open(os.path.join(REAL, *glassbake.MAP.split("/")), "rb") as f:
            floor = glassbake.floor(f.read())
        self.assertEqual(len(floor.pieces), 16)
        self.assertAlmostEqual(floor.r, glassbake.RADIUS, delta=1)
        self.assertEqual(glassbake.PIECES, 16)


if __name__ == "__main__":
    if "--regen" in sys.argv:
        with tempfile.TemporaryDirectory() as t, mock.patch.object(glassbake, "SIDE", {"pc": 512, "ps2": 256}):
            bake(t, ps2=True)
            arenadata.build(os.path.join(t, "bake"), os.path.join(t, "addon"), log=print)
            with open(os.path.join(t, "addon", "lua", "kh2sora", "gen", "arena.lua"), encoding="ascii") as f, open(FIXTURE, "w", encoding="ascii", newline="\n") as g:
                g.write(f.read())
    else:
        unittest.main()
