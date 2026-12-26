"""The PC version's sharper pictures in the converter (builder/gmod/hdtex.py). Made-up pictures and models; the last class looks at the player's own build when there is one."""
import json
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [REPO, os.path.join(REPO, "builder"), HERE]
import devpaths   # noqa: E402
from arena import dxt   # noqa: E402
from gmod import hdtex, skrg   # noqa: E402
from hd import roster   # noqa: E402
from town import dds   # noqa: E402

WHO = {"x": roster.Row("p", "X", {0: roster.Pic(0)}),
       "half": roster.Row("p", "H", {0: roster.Pic(0, half=True)}),
       "closed": roster.Row("p", "C", {0: roster.Pic(0, closed=((2, 0, 14, 32),))}),
       "page": roster.Row("p", "P", {0: roster.Pic(0, (0, 8, 32, 16))}),
       "face": roster.Row("p", "F", {0: roster.Pic(0), 1: roster.Pic(1)}, roster.Face(1, 2, 3))}


RECTS = [{"w": 16, "h": 8, "n": 3}, {"w": 8, "h": 8, "n": 2}]   # row "face": three pairs of eyes, two mouths


def dds_of(px):
    """(h, w, 4) RGBA -> an uncompressed .dds as KH2's"""
    h, w = px.shape[:2]
    head = b"DDS " + struct.pack("<7I", 124, 0x100F, h, w, w * 4, 0, 1) + bytes(44) + dds.PLAIN
    return head + bytes(128 - len(head)) + np.ascontiguousarray(px[..., (2, 1, 0, 3)]).tobytes()


def flat(w, h, *rgba):
    return np.tile(np.array(rgba, np.uint8), (h, w, 1))


def model(*pics, uv=((0, 0), (1, 0), (1, 1), (0, 1)), attr=0):
    """a square of two triangles for each picture"""
    v = np.zeros(4 * len(pics), skrg.VERT)
    v["n"] = 1
    v["u"], v["v"] = np.array([a for a, _ in uv] * len(pics)), np.array([b for _, b in uv] * len(pics))
    idx = np.concatenate([np.array([0, 1, 2, 0, 2, 3]) + 4 * i for i in range(len(pics))]).astype("<u4")
    infl = np.zeros(4 * len(pics), skrg.INFL)
    infl["p"][:, 3] = 1
    return skrg.Model(1, [skrg.Texture(p.shape[1], p.shape[0], p[..., (2, 1, 0, 3)].tobytes()) for p in pics],
                      [skrg.Group(i, attr, 6 * i, 6) for i in range(len(pics))], v, infl, idx)


def rgba(tx):
    return np.frombuffer(tx.bgra, np.uint8).reshape(tx.h, tx.w, 4)[..., (2, 1, 0, 3)]


class Case(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.root = t.name
        self.said = []
        for p in (mock.patch.dict(roster.WHO, WHO), mock.patch.object(hdtex, "rects", lambda root, row: RECTS)):
            p.start()
            self.addCleanup(p.stop)

    def put(self, obj, n, px):
        p = os.path.join(self.root, *roster.path(roster.Row("p", obj, {}), n).split("/"))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(px if isinstance(px, bytes) else dds_of(px))

    def swap(self, m, who):
        return hdtex.swap(m, who, self.root, self.said.append)


class Source(unittest.TestCase):
    def test_only_a_build_from_the_pc_version(self):
        """nothing for a disc, even when the files lie there"""
        with tempfile.TemporaryDirectory() as d:
            bake = os.path.join(d, "b")
            os.makedirs(bake)
            os.makedirs(bake + ".work/kh2")
            for text, want in (("source: PC epic 12\n", os.path.normpath(bake) + ".work/kh2"), ("source: PS2 SLPM-66675\n", None), ("", None)):
                with open(os.path.join(bake, "build-info.txt"), "w") as f:
                    f.write(text)
                got = hdtex.source(bake)
                self.assertEqual(got and os.path.normpath(got), want and os.path.normpath(want), text)
            self.assertIsNone(hdtex.source(os.path.join(d, "none")))


class Swap(Case):
    def test_the_big_picture_takes_the_small_ones_place(self):
        self.put("X", 0, flat(128, 64, 200, 10, 20, 255))
        m = model(flat(32, 16, 190, 10, 20, 255))
        out = self.swap(m, "x")
        self.assertEqual((out.textures[0].w, out.textures[0].h), (128, 64))
        self.assertEqual(rgba(out.textures[0])[5, 5].tolist(), [200, 10, 20, 255])
        self.assertEqual(m.textures[0].w, 32, "the model that came in is as it was")
        self.assertEqual(self.said, [])

    def test_without_a_source_nothing_changes(self):
        self.put("X", 0, flat(128, 64, 200, 10, 20, 255))
        m = model(flat(32, 16, 190, 10, 20, 255))
        self.assertIs(hdtex.swap(m, "x", None, self.said.append), m)
        self.assertIs(self.swap(m, "somebody else"), m)

    def test_a_missing_or_broken_file_keeps_the_small_picture(self):
        m = model(flat(32, 16, 190, 10, 20, 255))
        self.assertEqual(self.swap(m, "x").textures[0].w, 32)
        self.put("X", 0, b"DDS nonsense")
        self.assertEqual(self.swap(m, "x").textures[0].w, 32)
        self.put("X", 0, flat(24, 16, 1, 1, 1, 255))   # no power of two
        self.assertEqual(self.swap(m, "x").textures[0].w, 32)
        self.put("X", 0, flat(16, 8, 1, 1, 1, 255))    # smaller than the small one
        self.assertEqual(self.swap(m, "x").textures[0].w, 32)
        self.assertEqual([s.split(":")[0] for s in self.said], ["sharp pictures"] * 4)

    def test_half_see_through_is_doubled(self):
        px = flat(64, 64, 9, 9, 9, 128)
        px[:, :32, 3] = 30
        self.put("H", 0, px)
        a = rgba(self.swap(model(flat(32, 32, 9, 9, 9, 255), attr=1), "half").textures[0])[..., 3]
        self.assertEqual((int(a[0, 0]), int(a[0, 63])), (60, 255))

    def test_holes_that_only_the_big_picture_has_are_closed(self):
        """Space Paranoids, Limit Form: his yellow soles and blue belt are holes for the glow in the PC version (user's test build, 2026-12-26: patches of red, white and blue)"""
        big = flat(128, 128, 0, 0, 0, 255)
        big[:, 14:50, 3] = 0            # a sole, a strip of holes
        big[:, 80:96, 3] = 0            # a line of the suit: a hole in both
        big[60:64, 14:50] = (250, 250, 250, 255)     # drawn over the sole
        self.put("C", 0, big)
        small = flat(32, 32, 9, 9, 9, 255)
        small[:, 4:12] = (240, 180, 10, 255)
        small[:, 20:24, 3] = 0
        out = rgba(self.swap(model(small, attr=1), "closed").textures[0])
        self.assertEqual(out[30, 30].tolist(), [240, 180, 10, 255])
        self.assertEqual([out[30, x].tolist() for x in (14, 16, 47, 49)], [[240, 180, 10, 255]] * 4, "up to its edge in the sole's own colour")
        self.assertEqual(out[62, 30].tolist(), [250, 250, 250, 255])
        self.assertEqual((out[30, 88, 3], out[30, 12].tolist()), (0, [0, 0, 0, 255]), "the others stay")
        small[:, 4:12, 3] = 0           # a hole in the small one as well: nothing to take a colour from
        self.assertEqual(rgba(self.swap(model(small, attr=1), "closed").textures[0])[30, 30, 3], 0)

    def test_a_part_of_a_page_goes_to_its_place(self):
        self.put("P", 0, flat(128, 64, 0, 200, 0, 255))
        out = rgba(self.swap(model(flat(32, 32, 200, 0, 0, 255)), "page").textures[0])
        self.assertEqual(out.shape, (128, 128, 4))
        self.assertEqual([out[y, 60, :2].tolist() for y in (10, 40, 90, 110)], [[200, 0], [0, 200], [0, 200], [200, 0]])

    def test_what_no_triangle_uses_takes_the_nearest_used_colour(self):
        """KH2's big pictures have a plain ground between the pieces: in the smaller copies it would creep over the seams"""
        px = flat(64, 64, 90, 40, 0, 255)
        px[:, :32] = (240, 240, 240, 255)
        self.put("X", 0, px)
        t = self.swap(model(flat(32, 32, 240, 240, 240, 255), uv=((0, 0), (.5, 0), (.5, 1), (0, 1))), "x").textures[0]
        self.assertTrue((abs(rgba(t)[..., :3].astype(int) - 240) < 3).all())
        px[10:20, 5:9, :3] = (7, 8, 9)
        self.put("X", 0, px)
        t = self.swap(model(flat(32, 32, 240, 240, 240, 255), uv=((0, 0), (.5, 0), (.5, 1), (0, 1))), "x").textures[0]
        self.assertEqual(rgba(t)[:, :32].tolist(), px[:, :32].tolist(), "what is used stays to the last bit")

    def test_beside_a_piece_goes_on_what_lies_at_its_edge(self):
        """between two points of a picture the game mixes them: a piece's last point with the first beside it. That one had the mean of a whole region: a dark thin line on Sora's
        left cheek beside his nose, seen from very near (user's test build, 2026-12-26)"""
        px = np.full((64, 64, 3), 20, np.uint8)
        px[:, 24:32] = 200
        px[40:, 24:32] = 90
        keep = np.zeros((64, 64), bool)
        keep[:, :32] = True
        out = hdtex.pad(px, keep)
        self.assertEqual(out[:, :32].tolist(), px[:, :32].tolist())
        self.assertTrue((out[:27, 32:44] == 200).all(), out[10, 28:50, 0].tolist())
        self.assertTrue((out[53:, 32:44] == 90).all())
        lone = np.zeros((64, 64), bool)
        lone[0, 0] = lone[63, 63] = True       # corners of the picture
        self.assertTrue((hdtex.pad(px, lone)[1:9, 1:9] == 20).all())

    def test_the_kind(self):
        """see-through ones keep eight bits of it, the others need none"""
        self.put("X", 0, flat(64, 64, 9, 9, 9, 255))
        self.assertEqual(self.swap(model(flat(32, 32, 9, 9, 9, 255)), "x").textures[0].kind, "dxt1")
        px = flat(64, 64, 9, 9, 9, 255)
        px[:8, :8, 3] = 0
        self.put("X", 0, px)
        self.assertEqual(self.swap(model(flat(32, 32, 9, 9, 9, 255), attr=1), "x").textures[0].kind, "dxt5")
        self.assertEqual(self.swap(model(flat(32, 32, 9, 9, 9, 255)), "x").textures[0].kind, "dxt1", "nothing see-through is drawn with it")

    def test_a_face_is_all_new_or_all_old(self):
        small = [flat(32, 32, 9, 9, 9, 255), flat(32, 32, 9, 9, 9, 255)]
        for n in (0, 1, 2):
            self.put("F", n, flat(*((64, 96) if n == 2 else (128, 128)), 9, 9, 9, 255))
        out = self.swap(model(*small), "face")
        self.assertEqual([t.w for t in out.textures], [128, 32], "no mouths: the skin stays too")
        self.put("F", 3, flat(32, 64, 9, 9, 9, 255))
        self.assertEqual([t.w for t in self.swap(model(*small), "face").textures], [128, 128])


class Blades(Case):
    def test_each_keyblade_its_own(self):
        with mock.patch.dict(roster.WHO, {"kb_00": roster.Row("p", "K0", {0: roster.Pic(0)}), "kb_30": roster.Row("p", "K30", {0: roster.Pic(0)})}):
            self.put("K0", 0, flat(64, 32, 1, 1, 1, 255))
            self.put("K30", 0, flat(128, 64, 1, 1, 1, 255))
            m = model(*[flat(32, 16, 1, 1, 1, 255)] * 4)
            for g, a in zip(m.groups, (0, 0x1000100, 0x2000100, 0x3000100)):   # body, the Kingdom Key (alt 1), Star Seeker (2), Oathkeeper (3)
                g.attr = a
            out = hdtex.blades(m, self.root, self.said.append)
            self.assertEqual([t.w for t in out.textures], [32, 64, 128, 32])


@unittest.skipUnless(hdtex.source(devpaths.BAKE) and os.path.isfile(os.path.join(hdtex.source(devpaths.BAKE), *roster.files("sora")[0].split("/"))), "no build of the PC version with the pictures")
class Real(unittest.TestCase):
    def test_every_picture_shows_the_same_as_the_small_one(self):
        """the same layout: brought to the small one's size they are alike (DATA). The coats' chains and rings are drawn anew, in the same places (looked at);
        all seven suits of Space Paranoids have normal Sora's holes for the glow, Final's own are gone (DATA: so it is in the PC version)"""
        root, out, said = hdtex.source(devpaths.BAKE), os.path.join(devpaths.BAKE, "out"), []
        rows = {**{b: "forms/%s_model.bin" % b for b in ("valor", "wisdom", "limit", "master", "final", "anti", "roxas")}, "boss_axel": "boss/axel/model.bin",
                "boss_roxas": "boss/roxas/model.bin", "boss_roxas_light": "boss/roxas/ally_light_model.bin", "boss_roxas_dark": "boss/roxas/ally_dark_model.bin",
                **{k + b: "outfits/%s%s_model.bin" % (k, b) for k in ("xm_", "tr_") for b in ("sora", "valor", "wisdom", "limit", "master", "final", "anti")}, **{"deck_" + d: "board/%s_model.bin" % d for d in ("sora", "tr")}}
        base = skrg.read(os.path.join(out, "sora_model.bin"))
        both = [("sora", base, hdtex.blades(hdtex.swap(base, "sora", root, said.append), root, said.append))]
        for who, p in rows.items():
            m = skrg.read(os.path.join(out, *p.split("/")))
            both.append((who, m, hdtex.swap(m, who, root, said.append)))
        self.assertEqual(said, [])
        n = 0
        for who, small, great in both:
            for t, (a, b) in enumerate(zip(small.textures, great.textures)):
                if a is b:
                    continue
                n += 1
                a, b, keep = rgba(a).astype(float), rgba(b), hdtex.used(small, t, a.w, a.h)
                b = np.asarray(hdtex.Image.fromarray(b).resize((a.shape[1], a.shape[0]), hdtex.Image.BOX)).astype(float)
                see = keep & (a[..., 3] > 200)
                self.assertLess(abs(a - b)[..., :3].mean(-1)[see].mean(), 45 if (who, t) in (("boss_axel", 2), ("boss_roxas", 0)) else 20, (who, t))
                self.assertLess(abs(a - b)[..., 3][keep].mean(), 40 if (who, t) in (("boss_axel", 2), ("boss_roxas", 0), ("tr_final", 0)) else 14, (who, t, "see-through"))
                if a.shape[:2] == b.shape[:2] and any(g.tex == t and g.attr & skrg.ATTR_ALPHA for g in small.groups):
                    new = int((keep & (a[..., 3] > 200) & (b[..., 3] < 60)).sum())
                    # all lines of Final's suit are holes there, as normal Sora's: so it is in the PC version, and they glow white on white
                    self.assertLess(new, 450 if who.startswith("boss") else 1700 if who == "tr_final" else 200, (who, t, "a hole that the small picture has not"))
        self.assertGreater(n, 60)

    def test_limits_soles_and_belt_in_space_paranoids(self):
        root = hdtex.source(devpaths.BAKE)
        m = skrg.read(os.path.join(devpaths.BAKE, "out", "outfits", "tr_limit_model.bin"))
        old, new = rgba(m.textures[0]), rgba(hdtex.swap(m, "tr_limit", root).textures[0])
        for (x, y), what in (((27, 200), "sole"), ((27, 160), "sole"), ((10, 243), "sole"), ((80, 242), "belt")):
            a, b = old[y, x].astype(int), new[4 * y:4 * y + 4, 4 * x:4 * x + 4].reshape(-1, 4).mean(0)
            self.assertEqual(b[3], 255, what)
            self.assertLess(abs(a - b)[:3].max(), 20, (what, a.tolist(), b.tolist()))
        self.assertEqual(new[4 * 229 + 2, 4 * 80, 3], 0, "the line on his chest glows as before")


if __name__ == "__main__":
    unittest.main()
