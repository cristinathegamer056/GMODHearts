"""Where the converter puts the sharper pictures in (gmod/hdtex.py): the files it writes, Roxas's small picture without the stripe, Space Paranoids' suit."""
import os
import struct
import sys
import tempfile
import types
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [REPO, os.path.join(REPO, "builder"), HERE]
import devpaths   # noqa: E402
from arena import dxt   # noqa: E402
from gmod import compile as gc   # noqa: E402
from gmod import costumeglow, costumes, hdtex, roxas, skrg   # noqa: E402


def hd(w, h, kind="dxt1"):
    return hdtex.Hd(w, h, bytes([10, 20, 200, 255]) * (w * h), kind)


class Files(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.d = t.name
        self.src = os.path.join(self.d, "materialsrc", "models", "kh2sora")

    def test_a_big_picture_is_its_own_file_with_smaller_copies(self):
        gc.write_texture(self.d, "a", hd(64, 32))
        with open(os.path.join(self.src, "a.vtf"), "rb") as f:
            b = f.read()
        w, h, flags = struct.unpack_from("<2HI", b, 16)
        self.assertEqual((w, h, struct.unpack_from("<I", b, 52)[0], b[56]), (64, 32, dxt.FORMATS["dxt1"], 7))
        self.assertFalse(flags & (dxt.NOLOD | dxt.CLAMP), "a weak PC's low texture setting may take a smaller copy")
        self.assertFalse(os.path.isfile(os.path.join(self.src, "a.tga")), "vtex has nothing to do")
        gc.write_texture(self.d, "b", hd(64, 32, "dxt5"))
        with open(os.path.join(self.src, "b.vtf"), "rb") as f:
            self.assertEqual(struct.unpack_from("<I", f.read(60), 52)[0], dxt.FORMATS["dxt5"])

    def test_a_small_one_goes_to_vtex_as_before_also_after_a_big_one(self):
        gc.write_texture(self.d, "a", hd(64, 32))
        gc.write_texture(self.d, "a", skrg.Texture(4, 4, bytes(64)))
        self.assertEqual(sorted(os.listdir(self.src)), ["a.tga", "a.txt"])

    def test_compile_takes_the_file_that_is_there(self):
        out, game = os.path.join(self.d, "out"), os.path.join(self.d, "game")
        os.makedirs(game)
        args = types.SimpleNamespace(out=out, work=self.d, game=game, bin=self.d)
        gc.write_texture(self.d, "a", hd(64, 32))
        gc.write_texture(self.d, "b", skrg.Texture(4, 4, bytes(64)))
        ran = []

        def run(cmd, cwd):
            ran.append(os.path.basename(cmd[-1]))
            with open(os.path.join(self.d, "vtf", "b.vtf"), "wb") as f:
                f.write(b"made by vtex")
        with mock.patch.object(gc, "run", run), mock.patch.object(gc, "log", lambda *_: None):
            gc.compile_jobs(args, [{"qcs": [], "models": [], "tex": ["a", "b"]}])
        self.assertEqual(ran, ["b.txt"])
        mats = os.path.join(out, "materials", "models", "kh2sora")
        self.assertEqual(sorted(os.listdir(mats)), ["a.vtf", "b.vtf"])
        with open(os.path.join(mats, "a.vtf"), "rb") as f:
            self.assertEqual(f.read(4), b"VTF\0")


class Stripe(unittest.TestCase):
    """the small picture has the inner side of his sleeve dark, the PC version's has it in the cloth's colour (DATA; user, 2026-12-26: as a black stripe beside
    the checkerboard it is not wanted)"""
    def picture(self):
        px = np.full((256, 256, 4), 255, np.uint8)
        px[..., :3] = (150, 215, 220)          # BGR, the cloth
        px[22:35, 22:72, :3] = (30, 40, 40)    # the sleeve's inner side
        px[36:46, 40:44, :3] = (10, 10, 10)    # a square of the checkerboard
        px[51:112, 20:120, :3] = (20, 25, 28)  # his trousers
        return px

    def test_the_dark_side_gets_the_cloths_colour(self):
        px = self.picture()
        out = np.frombuffer(roxas.no_stripe(skrg.Texture(256, 256, px.tobytes())).bgra, np.uint8).reshape(256, 256, 4)
        self.assertTrue((abs(out[22:35, 22:72, :3].astype(int) - (150, 215, 220)) < 6).all())
        same = np.ones((256, 256), bool)
        same[20:37, 20:74] = same[63:79, 121:136] = False
        self.assertEqual(out[same].tolist(), px[same].tolist())
        self.assertEqual(out[..., 3].tolist(), px[..., 3].tolist())

    def test_the_dark_goes_to_where_the_jackets_inside_is(self):
        """in the small picture that place is grey and black (DATA), in the PC version's the same dark as the sleeve's inner side was"""
        out = np.frombuffer(roxas.no_stripe(skrg.Texture(256, 256, self.picture().tobytes())).bgra, np.uint8).reshape(256, 256, 4)
        self.assertEqual(np.unique(out[63:79, 121:136, :3].reshape(-1, 3), axis=0).tolist(), [[30, 40, 40]])

    def test_another_picture_stays(self):
        for tx in (hd(1024, 1024), skrg.Texture(128, 128, bytes(4 * 128 * 128)), skrg.Texture(256, 256, bytes([150, 215, 220, 255]) * 65536)):
            self.assertIs(roxas.no_stripe(tx), tx)


def patches(*boxes):
    """a model with a square of two triangles for each (u0, v0, u1, v1), in points of the 256 x 256 picture 0"""
    from test_gmod_hdtex import flat, model
    m = model(*[flat(256, 256, 9, 9, 9, 255)] * len(boxes))
    for g in m.groups:
        g.tex = 0
    v = m.verts.copy()
    for i, (a, b, c, d) in enumerate(boxes):
        v["u"][4 * i:4 * i + 4], v["v"][4 * i:4 * i + 4] = np.array([a, c, c, a]) / 256, np.array([b, b, d, d]) / 256
    m.verts = v
    return m


def places(m):
    """the box of each square again"""
    p = np.stack([m.verts["u"], m.verts["v"]], -1).reshape(-1, 4, 2) * 256
    return [tuple(round(float(x), 1) for x in (*q.min(0), *q.max(0))) for q in p]


class Lining(unittest.TestCase):
    """the disc's model takes the inside of his jacket from the very spot of the picture that no_stripe paints light; the PC's from a dark one of its own (DATA)"""
    SHOULDER, SLEEVE, CLOTH = (18, 18, 138, 50), (40, 24, 50, 34), (140, 100, 180, 200)

    def test_the_discs_goes_to_the_pcs_place(self):
        m = patches(self.SHOULDER, (35, 21, 61, 36), self.CLOTH)
        before, out = places(m), roxas.lining(m)
        self.assertEqual([places(out)[i] for i in (0, 2)], [before[i] for i in (0, 2)])
        a, b, c, d = places(out)[1]
        self.assertTrue(122 <= a < c <= 134 and 64 <= b < d <= 77, places(out)[1])
        self.assertEqual(places(m), before, "the model that came in is as it was")

    def test_what_hangs_on_the_shoulder_stays_there(self):
        m = patches(self.SHOULDER, self.SLEEVE)
        m.verts["u"][4], m.verts["v"][4] = m.verts["u"][0], m.verts["v"][0]   # one corner in common on the picture: a piece of it
        self.assertIs(roxas.lining(m), m)

    def test_the_pcs_model_stays(self):
        m = patches(self.SHOULDER, (121, 63, 135, 78), self.CLOTH)
        self.assertIs(roxas.lining(m), m)

    def test_a_real_one_is_dark_inside_and_has_no_stripe(self):
        p = os.path.join(devpaths.BAKE, "out", "forms", "roxas_model.bin")
        if not os.path.isfile(p):
            self.skipTest("no build with Roxas")
        m = roxas.lining(skrg.read(p))
        px = np.frombuffer(roxas.no_stripe(m.textures[0]).bgra, np.uint8).reshape(256, 256, 4)[..., :3].mean(-1)
        inside = hdtex.used(m, 0, 256, 256)[66:76, 123:133]
        self.assertGreater(inside.sum(), 40, "the lining is there, on the disc's and on the PC's model")
        self.assertLess(np.ptp(px[63:79, 121:136]), 1, "one dark colour, no edge")
        self.assertLess(px[63:79, 121:136].max(), 60)
        self.assertGreater(np.percentile(px[21:34, 30:70], 5), 110, "the sleeve's inner side")


class Suit(unittest.TestCase):
    """Space Paranoids: the suit's holes with the glow in them come from the big picture too"""
    def test_all_three_pictures_are_as_big_as_the_suit(self):
        pics = costumes._Pictures("tr")
        line = hd(128, 128, "dxt5")
        glow = skrg.Texture(64, 64, bytes([90, 80, 70, 255]) * 4096)
        stem, = pics.suit(line, glow, lambda: costumeglow.opaque(np.zeros((128, 128, 3))))
        for s in (stem, stem + "m", stem + "f"):
            self.assertEqual((pics.tex[s].w, getattr(pics.tex[s], "kind", None)), (128, "dxt1"), s)

    def test_a_small_suit_as_before(self):
        pics = costumes._Pictures("tr")
        stem, = pics.suit(skrg.Texture(32, 32, bytes(4096)), skrg.Texture(64, 64, bytes(16384)), lambda: costumeglow.opaque(np.zeros((32, 32, 3))))
        self.assertNotIsInstance(pics.tex[stem], hdtex.Hd)


class Everybody(unittest.TestCase):
    """each reader of a model's pictures asks for the sharper ones"""
    def asked(self, do):
        got = []

        def swap(mdl, who, root, log=None):
            got.append((who, root))
            return mdl
        with mock.patch.object(hdtex, "source", lambda bake: "the files of " + bake), mock.patch.object(hdtex, "swap", swap):
            try:
                do()
            except KeyError as e:   # (the made-up model goes no farther)
                self.assertEqual(e.args, ("far enough",))
        return got

    def test_the_skateboards(self):
        from gmod import board
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "out", "board"))
            for k in ("sora", "wi"):
                open(os.path.join(d, "out", "board", k + "_model.bin"), "w").close()
            m = skrg.Model(1, [skrg.Texture(1, 1, bytes(4))], [], np.zeros(0, skrg.VERT), np.zeros(1, skrg.INFL), np.zeros(3, "<u4"))
            with mock.patch.object(skrg, "read", lambda p: m):
                got = self.asked(lambda: board._decks(d, print))
            self.assertEqual(got, [("deck_sora", "the files of " + d), ("deck_wi", "the files of " + d)])

    def test_the_others_in_the_source(self):
        """their functions want a whole build: what is asked for stands here, that it works is seen in a convert"""
        def text(n):
            with open(os.path.join(REPO, "builder", "gmod", n), encoding="utf-8") as f:
                return f.read()
        c = text("compile.py")
        self.assertIn('mdl = hdtex.blades(hdtex.swap(small, "sora", hd, log), hd, log)', c)
        self.assertIn("costumes.try_blades(args, small, gen, worn)", c, "a world's Keyblade is compared with the small picture it was made from")
        self.assertIn('hdtex.swap(skrg.read(os.path.join(bake, "out", f["model"])), name, hdtex.source(bake), log)', c)
        self.assertIn('hdtex.swap(mdl, "roxas", hdtex.source(args.bake), log)', c)
        self.assertIn("roxas.no_stripe(", c)
        self.assertLess(c.index("mdl = roxas.lining(mdl)"), c.index("roxas.no_stripe("))
        self.assertIn('hdtex.swap(a["mdl"], "boss_" + name, hdtex.source(args.bake), log)', text("actor.py"))
        self.assertIn('hdtex.swap(read(path), f"{key}_{body}", hdtex.source(args.bake), c.log)', text("costumes.py"))


if __name__ == "__main__":
    unittest.main()
