"""Roxas's own clothes for each Drive Form (gmod/roxasforms). A made-up picture and body, laid out like his; the last class looks at the player's own build when there is one."""
import argparse
import os
import re
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [REPO, os.path.join(REPO, "builder"), HERE]
import devpaths   # noqa: E402
from gmod import compile as gc   # noqa: E402
from gmod import hdtex, roxas, roxasforms, skrg, textures   # noqa: E402
from gmod.roxasforms import anti, cloth, common   # noqa: E402

N = cloth.N
# our own rough boxes (u0, v0, u1, v1) round the places in cloth.SEEDS, and a colour (RGB) for each
BOX = {"leg": (21.5, 52, 121, 230, (150, 135, 120)), "shirt": (222, 1, 255, 79, (25, 25, 22)), "shoe_side": (18, 1, 120, 20, (45, 44, 52)), "cuff": (1, 232, 141, 255, (130, 115, 100)),
       "jacket": (138.5, 97, 187, 226, (225, 220, 180)), "shoulder": (20, 21, 120, 50, (225, 220, 180)), "shoe_top": (188, 101, 214, 150, (30, 30, 32)),
       "shirt_collar": (166, 71, 211, 95, (110, 110, 112)), "sleeve": (156, 28, 221, 60, (225, 220, 180)), "shirt_in": (200, 218, 255, 226, (40, 40, 36)),
       "sole": (143, 228, 198, 255, (100, 100, 102)), "back_1": (165, 12, 175, 26, (40, 40, 36)), "collar": (138, 66, 164, 96, (190, 20, 10)), "in_1": (122, 64, 135, 78, (30, 30, 28)),
       "back_2": (180, 11, 205, 25, (40, 40, 36)), "necklace": (124, 45, 150, 60, (190, 192, 190)), "metal_1": (11, 45, 17, 65, (150, 150, 150)), "wrist": (210, 233, 255, 255, (25, 25, 24)),
       "metal_2": (1, 7, 17, 42, (170, 172, 168)), "wrist_in": (134, 2, 143, 16, (25, 25, 24)), "metal_3": (11, 68, 19, 102, (170, 172, 168)), "metal_4": (1, 46, 9, 102, (170, 172, 168)),
       "back": (205, 97, 255.9, 217, (225, 220, 180))}
CUT = ("necklace", "metal_3", "metal_4")


def picture(size=1024):
    p = np.zeros((1024, 1024, 4), np.uint8)
    p[..., 3] = 255
    p[..., :3] = 90, 40, 10
    fold = 1 + .15 * np.sin(np.arange(1024) / 23)[:, None, None] * np.cos(np.arange(1024) / 31)[None, :, None]
    for u0, v0, u1, v1, c in BOX.values():
        s = slice(int(v0 * 4) - 2, int(v1 * 4) + 2), slice(max(int(u0 * 4) - 2, 0), int(u1 * 4) + 2)
        p[s][..., :3] = np.clip(np.array(c) * fold[s], 0, 255)
    p[52 * 4:113 * 4, 4:137 * 4, :3] = (32, 32, 24)                     # his dark hips
    for a, b in ((1, 23), (107, 137)):
        p[113 * 4:139 * 4, a * 4:b * 4, :3] = (32, 32, 24)              # and the cut-outs beside the leg
    v, u = np.mgrid[0:1024, 0:1024] / 4
    row = (v >= 149) & (v < 155) & (u > 139) & ~((u > 187) & (u < 205)) & ((np.floor((v - 149) / 3) + np.floor(u / 4)) % 2 == 0)
    band = (v >= 43) & (v < 49) & (u > 21) & (u < 119) & ((np.floor((v - 43) / 3) + np.floor(u / 4)) % 2 == 0)
    p[row | band, :3] = 10
    p[(u > 214) & (v > 233) & (np.floor(u / 9) % 2 == 0), :3] = 220     # the wristband
    p[632:640, 560:740, :3] = 180                                       # his small silver line
    return p[::1024 // size, ::1024 // size]


def skin(size=1024):
    v, u = np.mgrid[0:1024, 0:1024] / 4
    p = np.zeros((1024, 1024, 4), np.uint8)
    p[..., 3] = 255
    p[..., :3] = np.array((170, 115, 25)) * (1 + .2 * np.sin(u))[..., None]          # hair
    face = (u < 120) & (v < 120)
    p[face, :3] = (np.array((225, 155, 112)) * (1 + .1 * np.sin(v / 9))[..., None])[face]
    for x, y in anti.EYES:
        p[np.hypot(u - x, v - y) < 6, :3] = (30, 70, 190)
    return p[::1024 // size, ::1024 // size]


def squares(boxes, fine=6):
    """-> uv (n, 3, 2): each box in fine x fine squares of two triangles"""
    out = []
    for u0, v0, u1, v1, *_ in boxes:
        a, b = np.linspace(u0, u1, fine + 1) / 256, np.linspace(v0, v1, fine + 1) / 256
        for i in range(fine):
            for j in range(fine):
                q = (a[i], b[j]), (a[i + 1], b[j]), (a[i + 1], b[j + 1]), (a[i], b[j + 1])
                out += [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
    return np.array(out)


def body(uv):
    """a leg as a pipe, the height from v: enough for what the drawings ask"""
    u, v = uv[..., 0] * 256, uv[..., 1] * 256
    a = (u - 62) / 131 * 2 * np.pi
    return np.stack([12 + 8 * np.cos(a), 60.43 - (v - 140) / 2.143, 8 * np.sin(a)], -1)


def model(size=1024):
    parts = [(0, 0, squares([b for n, b in BOX.items() if n not in CUT])), (0, skrg.ATTR_ALPHA, squares([BOX[n] for n in CUT])),
             (1, 0, squares([(1, 1, 119, 119)])), (1, skrg.ATTR_ALPHA, squares([(130, 130, 250, 250)]))]
    uv = np.concatenate([p for *_, p in parts])
    v = np.zeros(3 * len(uv), skrg.VERT)
    v["fi"], v["n"], v["u"], v["v"] = np.arange(len(v)), 1, uv[..., 0].ravel(), uv[..., 1].ravel()
    infl = np.zeros(len(v), skrg.INFL)
    infl["p"][:, :3], infl["p"][:, 3] = body(uv).reshape(-1, 3), 1
    groups, at = [], 0
    for t, attr, p in parts:
        groups.append(skrg.Group(t, attr, at, 3 * len(p)))
        at += 3 * len(p)
    tex = [skrg.Texture(size, size, p(size)[..., (2, 1, 0, 3)].tobytes()) for p in (picture, skin)]
    return skrg.Model(n_bones=1, verts=v, infl=infl, idx=np.arange(len(v)), groups=groups, textures=tex)


def rgba(tx):
    return np.frombuffer(tx.bgra, np.uint8).reshape(tx.h, tx.w, 4)[..., (2, 1, 0, 3)].astype(int)


def at(p, u, v):
    return p[int(v * 4), int(u * 4)]


class Drawn(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.said = []
        cls.mdl = model()
        cls.all = roxasforms.pictures(cls.mdl, np.eye(4)[None], cls.said.append)

    def test_every_form_has_its_clothes_and_only_anti_a_head(self):
        self.assertEqual(self.said, [])
        self.assertEqual(sorted(self.all), sorted([(f, 0) for f in roxasforms.SKINS] + [("anti", 1)]))
        for t in self.all.values():
            self.assertEqual((t.w, t.h, t.kind, len(t.bgra)), (N, N, "dxt5", 4 * N * N))

    def test_the_thigh_has_the_forms_colour(self):
        def main(f):
            return at(rgba(self.all[f, 0]), 60, 135)[:3]
        r, g, b = main("valor")
        self.assertGreater(r, 3 * max(g, b))
        r, g, b = main("wisdom")
        self.assertGreater(b, 2 * max(r, g))
        r, g, b = main("master")
        self.assertTrue(r > g > 2 * b)
        self.assertGreater(main("final").min(), 130)
        self.assertLess(main("anti").max(), 70)
        self.assertGreater(main("limit")[0], 5 * main("limit")[1])

    def test_only_the_marks_shine(self):
        for f in ("valor", "wisdom", "master"):
            p = rgba(self.all[f, 0])
            self.assertGreater(p[500:760, 350:430, 3].max(), 120, f)       # the knee
            self.assertEqual(p[60 * 4:110 * 4, 30 * 4:130 * 4, 3].max(), 0, f)   # his hips
        self.assertLess(rgba(self.all["limit", 0])[500:760, 280:430, 3].max(), 60)

    def test_the_cut_outs_stay_cut_out(self):
        m = model()
        px = picture()
        px[45 * 4:60 * 4, 124 * 4:137 * 4, 3] = 0                          # half of the necklace is see-through
        m.textures[0] = skrg.Texture(N, N, px[..., (2, 1, 0, 3)].tobytes())
        with mock.patch.object(roxasforms, "SKINS", ("valor",)):
            p = rgba(roxasforms.pictures(m, np.eye(4)[None])["valor", 0])
        self.assertLess(at(p, 130, 52)[3], 10)
        self.assertGreater(at(p, 143, 52)[3], 245)

    def test_anti_is_dark_all_over_with_yellow_eyes(self):
        p = rgba(self.all["anti", 1])
        for u, v in anti.EYES:
            r, g, b, a = at(p, u, v)
            self.assertTrue(r > 230 and g > 200 and b < 180 and a > 120, (r, g, b, a))
        far = np.ones((N, N), bool)
        v, u = np.mgrid[0:N, 0:N] / 4
        for x, y in anti.EYES:
            far &= np.hypot(u - x, v - y) > 20
        self.assertLess(p[..., :3][far].max(), 100)
        self.assertLess(at(p, 60, 10)[:3].max(), 12)                       # the forehead is black
        self.assertGreater(at(p, 143, 200)[3], 245)                        # hair is no light, but cut out: whole here

    def test_his_small_picture_does_too(self):
        said = []
        with mock.patch.object(roxasforms, "SKINS", ("valor", "limit")):
            got = roxasforms.pictures(model(256), np.eye(4)[None], said.append)
        self.assertEqual(said, [])
        self.assertEqual(sorted(got), [("limit", 0), ("valor", 0)])
        off = np.abs(rgba(got["valor", 0]) - rgba(self.all["valor", 0]))[..., :3].mean()
        self.assertLess(off, 12)

    def test_a_form_that_fails_costs_only_itself(self):
        said = []
        with mock.patch.object(roxasforms, "SKINS", ("valor", "nobody")):
            got = roxasforms.pictures(self.mdl, np.eye(4)[None], said.append)
        self.assertEqual(list(got), [("valor", 0)])
        self.assertEqual(len(said), 1)
        self.assertIn("roxas nobody", said[0])


class Tools(unittest.TestCase):
    def test_lit_is_the_same_in_every_light(self):
        color, glow = np.array([[[200, 40, 60], [112, 0, 64], [250, 200, 20.]]]), np.array([[[0, 0, 0], [84, 0, 48], [150, 120, 12.]]])
        p = cloth.lit(color, glow).astype(float)
        c, a = p[..., :3], p[..., 3:] / 255
        for light in (0, .3, 1):
            want = color * light * (1 - glow.max(-1, keepdims=True) / 255) + glow
            np.testing.assert_allclose(c * (light * (1 - a) + a), want, atol=1.6)

    def test_grow_and_inside(self):
        m = np.zeros((N, N), np.float32)
        m[400:440, 400:440] = 1
        self.assertEqual(cloth.grow(m, 3)[420, 441], 1)
        self.assertEqual(cloth.grow(m, 3)[420, 446], 0)
        self.assertAlmostEqual(float(cloth.inside(m)[420, 448]), 9 / 4)
        self.assertAlmostEqual(float(cloth.inside(m)[420, 404]), -5 / 4)

    def test_the_disc_has_the_jackets_inside_elsewhere(self):
        """DATA P_EX110.mdlx: 18 triangles at u 35 .. 61, v 21 .. 36 on the disc, u 121 .. 136, v 63 .. 79 on the PC"""
        def inside(at):
            uv = squares([b for n, b in BOX.items() if n not in ("in_1", "shoulder")] + [at])
            said = []
            c = cloth.Cloth(picture()[..., :3], uv, body(uv), said.append)
            self.assertEqual([s for s in said if "in_1" in s], [])
            return c.mask["jacket_hem"][int((at[1] + at[3]) * 2), int((at[0] + at[2]) * 2)]
        self.assertEqual(inside((35, 21, 61, 36)), 1)
        self.assertEqual(inside(BOX["in_1"]), 1)

    def test_a_piece_that_is_not_there_costs_only_its_own_colour(self):
        gone, m, said = ("leg", "jacket", "in_1", "wrist"), model(), []
        uv = np.concatenate([squares([b for n, b in BOX.items() if n not in CUT + gone]), squares([BOX[n] for n in CUT])])
        for name, forms in (("nearly all", roxasforms.SKINS),):
            with mock.patch.object(roxasforms, "_triangles", return_value=(uv, body(uv))), mock.patch.object(roxasforms, "SKINS", forms):
                got = roxasforms.pictures(m, np.eye(4)[None], said.append)
            self.assertEqual({f for f, _ in got}, set(forms), said)
        self.assertEqual(sorted(re.search(r"no place of (\w+)", s).group(1) for s in said), sorted(gone))
        p = rgba(got["valor", 0])
        self.assertGreater(at(p, 170, 34)[0], 3 * at(p, 170, 34)[1])       # the sleeve is red all the same

    def test_another_model_has_none_of_it(self):
        uv = squares([(300, 300, 310, 310)])
        with self.assertRaisesRegex(ValueError, "not his clothes"):
            cloth.Cloth(picture()[..., :3], uv, body(uv), lambda _: None)

    def test_a_suit_names_every_piece(self):
        c = cloth.Cloth(picture()[..., :3], squares(BOX.values()), body(squares(BOX.values())), self.fail)
        self.assertEqual(set(common.suit(common.JET, common.BLACK)) | {"metal"}, set(c.mask))


class Convert(unittest.TestCase):
    """compile.py's part"""
    MATS = {"roxas_t0": (0, False), "roxas_t0_a": (0, True), "roxas_t1": (1, False), "roxas_t1_a": (1, True)}

    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.args = argparse.Namespace(work=os.path.join(d.name, "work"), out=os.path.join(d.name, "out"))
        self.dir = gc.blade_mat_dir(self.args.out)
        os.makedirs(self.dir)

    def text(self, name):
        with open(os.path.join(self.dir, name), encoding="ascii") as f:
            return f.read()

    def test_materials_and_pictures(self):
        open(os.path.join(self.dir, "roxas_master_t0.vmt"), "w").close()   # an earlier convert's
        open(os.path.join(self.dir, "roxas_t0.vmt"), "w").close()
        tx = hdtex.Hd(8, 8, bytes(256), "dxt5")
        pics = {("valor", 0): tx, ("anti", 0): tx, ("anti", 1): tx}
        self.assertEqual(gc.outfit_materials(self.args, self.MATS, pics), pics)
        got = ["roxas_valor_t0", "roxas_anti_t0", "roxas_anti_t1"]
        src = os.path.join(self.args.work, "materialsrc", "models", "kh2sora")
        self.assertEqual(sorted(os.listdir(src)), sorted(s + ".vtf" for s in got))
        self.assertEqual(sorted(os.listdir(self.dir)), sorted(["roxas_t0.vmt"] + [s + x for s in got for x in (".vmt", "_a.vmt")]))
        self.assertIn('"models/kh2sora/roxas_anti_t1"', self.text("roxas_anti_t1_a.vmt"))
        self.assertIn("$selfillum", self.text("roxas_valor_t0.vmt"))
        self.assertIn("$alphatest", self.text("roxas_valor_t0_a.vmt"))

    def test_a_picture_that_cannot_be_written_costs_only_that_form(self):
        tx, real, said = hdtex.Hd(8, 8, bytes(256), "dxt5"), gc.write_texture, []

        def write(work, stem, t):
            if stem == "roxas_anti_t1":
                raise OSError("disk full")
            real(work, stem, t)
        with mock.patch.object(gc, "write_texture", write), mock.patch.object(gc, "log", said.append):
            got = gc.outfit_materials(self.args, self.MATS, {("valor", 0): tx, ("anti", 0): tx, ("anti", 1): tx})
        self.assertEqual(list(got), [("valor", 0)])
        self.assertEqual(sorted(os.listdir(self.dir)), ["roxas_valor_t0.vmt", "roxas_valor_t0_a.vmt"])
        self.assertIn("disk full", said[0])

    def test_the_pictures_are_there_before_a_model_names_them(self):
        with open(gc.__file__, encoding="utf-8") as f:
            src = f.read()
        src = src[src.index("def prepare_roxas("):]
        self.assertLess(src.index("roxas_outfits("), src.index("roxas.qc_text("))

    def test_no_roxas_no_outfits(self):
        for n in ("roxas_t0.vtf", "roxas_valor_t0.vtf", "roxas_anti_t1_a.vmt", "boss_roxas_t0.vtf"):
            open(os.path.join(self.dir, n), "w").close()
        gc.remove_roxas(self.args.out)
        self.assertEqual(os.listdir(self.dir), ["boss_roxas_t0.vtf"])

    def test_whatever_goes_wrong_he_keeps_his_own_clothes(self):
        said = []
        with mock.patch.object(gc, "log", said.append), mock.patch.object(roxasforms, "pictures", side_effect=ValueError("no leg")):
            self.assertEqual(gc.roxas_outfits(self.args, model(256), None), {})
        self.assertIn("ValueError: no leg", said[0])

    def test_his_models_have_the_skins(self):
        rows = roxasforms.skins(["roxas_t0"], {("valor", 0)})
        self.assertIn('{ "roxas_valor_t0" }', roxas.qc_text("sora", "body", "x.smd", [0], {}, 1, rows))
        self.assertNotIn("texturegroup", roxas.qc_text("sora", "body", "x.smd", [0], {}, 1))


class Skins(unittest.TestCase):
    MATS = ["roxas_t0", "roxas_t0_a", "roxas_t1"]

    def test_a_row_for_each_form(self):
        rows = roxasforms.skins(self.MATS, {("valor", 0), ("anti", 0), ("anti", 1)})
        self.assertEqual(rows[0], self.MATS)
        self.assertEqual(rows[1], ["roxas_valor_t0", "roxas_valor_t0_a", "roxas_t1"])
        self.assertEqual(rows[2], self.MATS)                               # Wisdom was not made: his own clothes
        self.assertEqual(rows[6], ["roxas_anti_t0", "roxas_anti_t0_a", "roxas_anti_t1"])
        self.assertEqual(len(rows), 7)
        self.assertEqual(roxasforms.texturegroup(rows).count("{ "), 7)

    def test_nothing_made_no_skins(self):
        self.assertEqual(roxasforms.texturegroup(roxasforms.skins(self.MATS, {})), "")

    def test_the_numbers_are_the_forms(self):
        with open(os.path.join(REPO, "addon", "kh2sora", "lua", "kh2sora", "core", "forms.lua"), encoding="utf-8") as f:
            ids = dict(re.findall(r"(\w+) = (\d)", re.search(r"Forms\.ID = \{(.+?)\}", f.read()).group(1)))
        self.assertEqual([int(ids[f]) for f in roxasforms.SKINS], [1, 2, 3, 4, 5, 6])

    def test_the_materials(self):
        solid, cut = textures.vmt("models/kh2sora/x", shines=True), textures.vmt("models/kh2sora/x", True, shines=True)
        self.assertIn('"$selfillum" "1"', solid)
        self.assertNotIn("alphatest", solid)
        self.assertIn("$alphatest", cut)
        self.assertNotIn("selfillum", cut)                                 # its alpha is the cut-out
        self.assertNotIn("selfillum", textures.vmt("models/kh2sora/x"))

    def test_no_picture_files_beside_the_drawings(self):
        self.assertEqual({os.path.splitext(f)[1] for f in os.listdir(os.path.dirname(roxasforms.__file__)) if f != "__pycache__"}, {".py"})


class Real(unittest.TestCase):
    """his own model, from the build in GMODSORA_BAKE and from a disc's in GMODSORA_BAKE_PS2 (they differ: test_the_disc_has_the_jackets_inside_elsewhere)"""
    def check(self, bake):
        f = os.path.join(bake, "out", "forms", "roxas_model.bin")
        m = os.path.join(bake.rstrip("\\/") + ".work", "kh2", "kh2_first", "original", "obj", "P_EX110.mdlx")
        if not (bake and os.path.isfile(f) and os.path.isfile(m)):
            self.skipTest("no build with Roxas")
        with open(m, "rb") as fh:
            bind = roxas.read_bones(fh.read())[1]
        said = []
        got = roxasforms.pictures(skrg.read(f), bind, said.append)
        self.assertEqual((said, len(got)), ([], 7))
        self.assertGreater(at(rgba(got["anti", 1]), *anti.EYES[1])[0], 230)

    def test_pc(self):
        self.check(devpaths.BAKE)

    def test_disc(self):
        self.check(os.environ.get("GMODSORA_BAKE_PS2") or os.path.join(devpaths.ROOT, "build", "kh2-roxas-ps2"))


if __name__ == "__main__":
    unittest.main()
