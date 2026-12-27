"""The PC version's sharper faces (gmod/hdtex.py face, gmod/face.py): skin, eyes and mouths together, in several sizes, so that the game paints the one it needs point for point."""
import os
import re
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
from gmod import face, hdtex, msetraw, skrg   # noqa: E402
from hd import roster   # noqa: E402
from test_gmod_hdtex import Case, flat, model, rgba   # noqa: E402

TAB = {"eyes": {"u": 0, "v": 4, "w": 16, "h": 8, "n": 3, "cols": 32, "y": 0}, "mouth": {"u": 4, "v": 20, "w": 8, "h": 8, "n": 2, "cols": 64, "y": 8}}


def strip(w, h, greys):
    return np.concatenate([flat(w, h, g, g, g, 255) for g in greys])


class Face(Case):
    """Case's row "face": 32 x 32, the face on picture 1"""
    def ready(self, skin=128, eyes=(64, 32), mouth=(32, 32)):
        self.put("F", 0, flat(128, 128, 9, 9, 9, 255))
        self.put("F", 1, flat(skin, skin, 100, 100, 100, 255))
        self.put("F", 2, strip(*eyes, (10, 20, 30)))
        self.put("F", 3, strip(*mouth, (40, 50)))
        return model(flat(32, 32, 9, 9, 9, 255), flat(32, 32, 9, 9, 9, 255))

    def face(self, m):
        return hdtex.face("face", m, self.root, TAB, self.said.append)

    def test_three_sizes_each_laid_out_as_the_small_ones(self):
        f = self.face(self.ready())
        self.assertEqual(f["top"], 4)
        self.assertEqual({k: v.shape for k, v in f["atlas"].items()}, {1: (512, 512, 3), 2: (1024, 1024, 3), 4: (2048, 2048, 3)})
        self.assertEqual({k: v.shape for k, v in f["skin"].items()}, {1: (32, 32, 3), 2: (64, 64, 3)}, "the biggest skin is the model's own")
        for k, a in f["atlas"].items():
            self.assertEqual([int(a[4 * k, (16 * i + 8) * k, 0]) for i in range(3)], [10, 20, 30], k)
            self.assertEqual([int(a[12 * k, (8 * i + 4) * k, 0]) for i in range(2)], [40, 50], k)
            self.assertEqual(int(a[12 * k, 20 * k, 0]), 0)
        self.assertEqual(int(f["skin"][1][3, 3, 0]), 100)

    def test_twice_as_big_only(self):
        f = self.face(self.ready(64, (32, 16), (16, 16)))
        self.assertEqual((f["top"], sorted(f["atlas"]), sorted(f["skin"])), (2, [1, 2], [1]))

    def test_none_when_the_skin_is_the_small_one(self):
        self.assertIsNone(hdtex.face("face", self.ready(), None, TAB, self.said.append))
        self.assertIsNone(hdtex.face("x", self.ready(), self.root, TAB, self.said.append), "no face in the list")
        m = self.ready()
        self.put("F", 3, b"nonsense")
        self.assertIsNone(self.face(m))
        self.assertEqual(self.swap(m, "face").textures[1].w, 32, "and the model says so too")

    def test_strips_that_do_not_fit_are_no_face(self):
        """then the skin stays small too: never the sharp skin with the small moving pictures on it"""
        for bad in ({"eyes": (64, 30)}, {"mouth": (16, 32)}, {"mouth": (32, 24)}):
            m = self.ready(**bad)
            self.said.clear()
            out = self.swap(m, "face")
            self.assertEqual([t.w for t in out.textures], [128, 32], bad)
            self.assertTrue(self.said[-1].startswith("sharp pictures: face"), bad)
            self.assertIsNone(self.face(m), bad)
        self.assertEqual([t.w for t in self.swap(self.ready(), "face").textures], [128, 128])

    def test_the_ground_beside_the_face_does_not_come_with_an_eye(self):
        """a strip's picture is a piece of the skin with the ground round it: where no triangle is, it has the face's colour"""
        m = self.ready()
        px = strip(64, 32, (10, 20, 30))
        px[:, :32, :3] = 255
        self.put("F", 2, px)
        m.verts["u"][4:8] = np.array([.25, 1, 1, .25])   # (nothing is drawn left of u 8)
        self.assertLess(int(self.face(m)["atlas"][4][16, 20, 0]), 30)

    def test_the_rows_where_two_pictures_of_a_strip_run_into_each_other(self):
        """DATA: the first and last rows of each have some of their neighbour in them (made bigger as one picture): as thin lines across the face they would be seen"""
        m = self.ready()
        px = strip(64, 32, (100, 100, 100))
        for y in (30, 31, 32, 33):
            px[y, :, :3] = 200
        self.put("F", 2, px)
        a = self.face(m)["atlas"][4][:32, :64 * 2, 0]
        self.assertEqual((int(a.min()), int(a.max())), (100, 100), "the skin's own rows there")

    def test_a_strip_of_another_shade_has_no_edge_on_the_skin(self):
        """DATA: near their edges Sora's eyes are up to 5 of 255 lighter than his cheek: from very near a faint line under his left eye (user's test build, 2026-12-26)"""
        m = self.ready(skin=256, eyes=(128, 64), mouth=(64, 64))   # (8 times as big: room for the middle of an eye)
        self.put("F", 2, strip(128, 64, (105, 105, 105)))
        a = self.face(m)["atlas"][8][:64, :128, 0].astype(int)
        self.assertEqual((a[32, 64], a[0, 64], a[-1, 64], a[32, 0], a[32, -1]), (105, 100, 100, 100, 100))
        self.assertLessEqual(max(abs(np.diff(a, axis=0)).max(), abs(np.diff(a, axis=1)).max()), 1, "no step between two rows or columns")

    def test_what_is_drawn_near_the_edge_stays(self):
        m = self.ready(skin=256, eyes=(128, 64), mouth=(64, 64))
        px = strip(128, 64, (105, 105, 105))
        px[6:10, 20:60, :3] = 20          # a brow close to the upper edge
        self.put("F", 2, px)
        a = self.face(m)["atlas"][8][:64, :128, 0]
        self.assertEqual(np.unique(a[6:10, 20:60]).tolist(), [20])


class Written(unittest.TestCase):
    def test_the_files_and_the_row(self):
        with tempfile.TemporaryDirectory() as d:
            a = {k: np.full((512 * k, 512 * k, 3), k, np.uint8) for k in (1, 2, 4)}
            f = {"top": 4, "atlas": a, "skin": {1: np.zeros((32, 32, 3), np.uint8), 2: np.zeros((64, 64, 3), np.uint8)}}
            seen = {}
            row = face.write_sharp(d, "sora", f, seen)
            self.assertEqual(row, {"hd": 4, "pic": "sora", "sk": "sora"})
            self.assertEqual(sorted(x for x in os.listdir(d) if x.endswith(".vtf")), ["sora.vtf", "sora_2.vtf", "sora_4.vtf", "sora_skin1.vtf", "sora_skin2.vtf"])
            for x in os.listdir(d):
                if x.endswith(".vmt"):
                    with open(os.path.join(d, x)) as g:
                        t = g.read()
                    self.assertIn('"kh2sora/face/%s"' % x[:-4], t)
                    self.assertIn('"$ignorez" "1"', t)
            with open(os.path.join(d, "sora_4.vtf"), "rb") as g:
                b = g.read(80)
            self.assertEqual((struct.unpack_from("<2H", b, 16), struct.unpack_from("<I", b, 52)[0]), ((2048, 2048), 13), "the biggest: 4 bits a point")
            self.assertTrue(struct.unpack_from("<I", b, 20)[0] & 0x200, "never a smaller copy of it")
            again = face.write_sharp(d, "valor", f, seen)
            self.assertEqual(again, {"hd": 4, "pic": "sora", "sk": "sora"}, "equal ones once")
            self.assertEqual(len(os.listdir(d)), 10)
            near = dict(f, atlas={k: v + np.uint8(1) for k, v in a.items()})
            self.assertEqual(face.write_sharp(d, "limit", near, seen)["pic"], "sora", "one of 255 apart: the forms' own skins are (DATA)")
            far = dict(f, atlas={k: v + np.uint8(9) for k, v in a.items()})
            self.assertEqual(face.write_sharp(d, "final", far, seen), {"hd": 4, "pic": "final", "sk": "sora"})

    def test_the_games_table(self):
        b = {k: 1 for k in ("u", "v", "w", "h", "cols", "y", "n", "dfl")} | {"slot": {}, "script": []}
        t = face.lua_text({"sora": {"eyes": b, "mouth": b, "motion": {}, "hd": 4, "pic": "sora", "sk": "sora"}, "cos_xm_final": {"as": "cos_xm_sora", "skin": "s", "pic": "p", "sw": 256, "sh": 128, "hd": 2, "sk": "q"}})
        self.assertIn('sora = { pic = "sora", hd = 4, sk = "sora",', t)
        self.assertIn('cos_xm_final = { as = "cos_xm_sora", skin = "s", pic = "p", sw = 256, sh = 128, hd = 2, sk = "q" },', t)


BAKE = devpaths.BAKE
@unittest.skipUnless(hdtex.source(BAKE) and os.path.isfile(os.path.join(hdtex.source(BAKE), *roster.files("sora")[0].split("/"))), "no build of the PC version with the pictures")
class Real(unittest.TestCase):
    def test_all_faces(self):
        """every body with a moving face has a sharp one, and its pictures show the same expressions as the small ones, number by number (DATA)"""
        root = hdtex.source(BAKE)
        kh2 = msetraw._kh2bin().Kh2(root)
        rows = {**{b: "forms/%s_model.bin" % b for b in ("valor", "wisdom", "limit", "master", "final", "roxas")}, "sora": "sora_model.bin", "boss_axel": "boss/axel/model.bin",
                "xm_sora": "outfits/xm_sora_model.bin", "tr_sora": "outfits/tr_sora_model.bin", "tr_final": "outfits/tr_final_model.bin"}
        if os.path.isfile(os.path.join(BAKE, "out", "boss", "sephiroth", "model.bin")):
            rows["boss_sephiroth"] = "boss/sephiroth/model.bin"
        for who, p in rows.items():
            path, row = os.path.join(BAKE, "out", *p.split("/")), roster.WHO[who]
            tab, small, _ = face.body(kh2, row.obj, face.skin_of(path, row.face.tex), row.face.tex)
            f = hdtex.face(who, skrg.read(path), root, tab, print)
            self.assertEqual(f["top"], 2 if who.startswith("xm") or who == "boss_sephiroth" else 4, who)
            for n in ("eyes", "mouth"):
                b = tab[n]
                def cut(px, i):
                    x, y = i % b["cols"] * b["w"], b["y"] + i // b["cols"] * b["h"]
                    return px[y:y + b["h"], x:x + b["w"]].astype(float)
                olds, news = (np.stack([cut(px, i) for i in range(b["n"])]) for px in (small, f["atlas"][1]))
                olds, news = olds - olds.mean(0), news - news.mean(0)   # what makes each different from the others: the skin round it is another shade
                e = np.array([[abs(a - x).mean() for x in news] for a in olds])
                self.assertGreaterEqual((e.argmin(1) == np.arange(b["n"])).mean(), .5, (who, n))   # (some are nearly alike)
                self.assertTrue((e.diagonal() < 2 * e.min(1) + .5).all(), (who, n))   # (some were drawn anew: Roxas' mouth 15)
            self.edges(who, path, row, tab, f, root)

    def edges(self, who, path, row, tab, f, root):
        """over the strip's border, as it is painted on the skin, the colour goes on: no step but those that are drawn (they are in the file as well)"""
        m = skrg.read(path)
        tx = hdtex.swap(m, who, root).textures[row.face.tex]
        skin, keep, top = rgba(tx)[..., :3].astype(int), hdtex.used(m, row.face.tex, tx.w, tx.h), f["top"]
        def steps(off, plain):
            s = np.where(plain, np.diff(off, axis=0), 0)
            return abs(s[:, :s.shape[1] // 8 * 8].reshape(len(s), -1, 8).mean(-1))   # eight points side by side: a line, not a grain
        for n, file in zip(("eyes", "mouth"), row.face[1:]):
            b = tab[n]
            h, w = b["h"] * top, b["w"] * top
            raw = hdtex.read(root, row, file)[..., :3].astype(int)
            at = slice(b["v"] * top, b["v"] * top + h), slice(b["u"] * top, b["u"] * top + w)
            for i in range(b["n"]):
                x, y = i % b["cols"] * w, (b["y"] + i // b["cols"] * b["h"]) * top
                off = (f["atlas"][top][y:y + h, x:x + w].astype(int) - skin[at]).mean(-1)
                was = (raw[i * h:(i + 1) * h] - skin[at]).mean(-1)
                off[~keep[at]] = was[~keep[at]] = 0
                for side, turn in enumerate((lambda a: a, lambda a: a[::-1], lambda a: a.T, lambda a: a.T[::-1])):   # from each border inwards
                    if side == 2 and (who, n) == ("boss_sephiroth", "mouth"):
                        continue   # half a face, the other half is its mirror: his lips go on over the middle
                    a, z = turn(off)[:16], turn(was)[:16]
                    plain = abs(a).max(0) < 14
                    z = z.copy()
                    z[:4] = z[4]      # (where the file's pictures run into each other nothing is drawn)
                    self.assertLess((steps(a, plain) - steps(z, plain)).max(), 2, (who, n, i))


if __name__ == "__main__":
    unittest.main()
