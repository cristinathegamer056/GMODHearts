"""builder/town/plate.py and what towndata.py makes of it: the picture of a place's name in the disc's area files. Made-up pictures; the player's own disc files when they are here."""
import io
import json
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from gmod import towndata   # noqa: E402
from hud import kh2hud   # noqa: E402
from town import areas, bake, plate   # noqa: E402

READ = plate.read
A, B = 0x00808080, 0x64808080
DARK, LIGHT = 0x80000000, 0x80808080


def seqd(words, phases=((50, 69, A, B), (70, 139, B, B), (140, 159, B, A)), turn=0.0):
    """words = [(left, top, right, bottom in the page, middle x, y)]: each with its shadow 2 lower right"""
    sp, pa, sg, an = b"", b"", b"", b""
    for i, (l, t, r, b, _x, _y) in enumerate(words):
        for k, c in enumerate((LIGHT, DARK)):
            sp += kh2hud.SPRITE.pack(0, l, t, r, b, 0, 0, c, c, c, c)
            w, h = (r - l) // 2, (b - t) // 2
            pa += kh2hud.PART.pack(-w, -h, w, h, 2 * i + k)
            sg += kh2hud.SGROUP.pack(2 * i + k, 1)
    n = 0
    for f0, f1, c0, c1 in phases:
        for k in (1, 0):
            for i, (*_, x, y) in enumerate(words):
                x2, y2 = x + 2 * k, y + 2 * k
                an += kh2hud.ANIM.pack(0, 2 * i + k, f0, f1, 0, 0, 0, 0, x2, x2, y2, y2, turn, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, c0, c1)
                n += 1
    ag = kh2hud.AGROUP.pack(0, n, 1, 1007, 0, 0, 0, 0, 0, 0, 0)
    parts, at, head = (sp, pa, sg, an, ag), 48, b""
    for p, st in zip(parts, (kh2hud.SPRITE, kh2hud.PART, kh2hud.SGROUP, kh2hud.ANIM, kh2hud.AGROUP)):
        head += struct.pack("<2I", len(p) // st.size, at)
        at += len(p)
    return b"SEQD" + struct.pack("<I", 0x100) + head + b"".join(parts)


def imgd(w, h):
    b = bytearray(0x40)
    b[:4] = b"IMGD"
    struct.pack_into("<HH", b, 0x1C, w, h)
    return bytes(b)


def strength(blocks, w, h):
    """what a graphics card reads out of the strength part of DXT5 blocks (PUBLIC)"""
    out = np.zeros((h, w), int)
    for i in range(w * h // 16):
        a, b = blocks[16 * i], blocks[16 * i + 1]
        bits = int.from_bytes(blocks[16 * i + 2:16 * i + 8], "little")
        steps = [a, b] + ([((7 - k) * a + k * b) / 7 for k in range(1, 7)] if a > b else [((5 - k) * a + k * b) / 5 for k in range(1, 5)] + [0, 255])
        x, y = i % (w // 4) * 4, i // (w // 4) * 4
        for k in range(16):
            out[y + k // 4, x + k % 4] = round(steps[bits >> 3 * k & 7])
    return out


def bar(parts):
    at, head, body = 16 + 16 * len(parts), b"", b""
    for t, b in parts:
        head += struct.pack("<HH4sII", t, 0, b"tt_1", at + len(body), len(b))
        body += b
    return b"BAR\x01" + struct.pack("<I", len(parts)) + b"\0" * 8 + head + body


WORDS = [(0, 114, 128, 128, 256, 249), (356, 0, 512, 76, 256, 190)]


class Plate(unittest.TestCase):
    def read(self, data):
        a = np.zeros((128, 512, 4), np.uint8)
        a[0:76, 356:512] = a[114:128, 0:128] = 200, 200, 200, 90
        return READ(data, picture=lambda b: Image.fromarray(a))

    def test_reads(self):
        t, im = self.read(bar([(4, b"x"), (24, imgd(512, 128)), (25, seqd(WORDS))]))
        self.assertEqual((t["w"], t["h"], t["times"], t["most"]), (512, 128, [50, 69, 139, 159], 100 / 128))
        self.assertEqual(len(t["quads"]), 4)
        self.assertEqual([q[8] for q in t["quads"]], [True, True, False, False])           # shadows first
        self.assertEqual(t["quads"][3], [178, 152, 334, 228, 356, 0, 512, 76, False])
        self.assertEqual(t["quads"][1][:4], [180, 154, 336, 230])
        a = np.asarray(im)
        self.assertTrue((a[..., :3] == 255).all())                                         # no dark rim where nothing is
        self.assertEqual(int(a[10, 400, 3]), 90)

    def test_none_on_the_pc(self):
        self.assertIsNone(self.read(bar([(4, b"x"), (10, b"rada")])))

    def test_another_kind_of_plate_is_refused(self):
        for bad in (seqd(WORDS, turn=1.0), seqd(WORDS, phases=((50, 69, A, B),)), seqd(WORDS, phases=((50, 69, A, B), (90, 139, B, B), (140, 159, B, A))), b"SEQD", seqd([])):
            with self.assertRaises(Exception):
                self.read(bar([(24, imgd(512, 128)), (25, bad)]))

    def test_the_pcs(self):
        """a stand-in of 64 x 32 in the file, the picture is the large one: only its ink is kept, at the same place on the screen"""
        a = np.zeros((512, 1024, 4), np.uint8)
        a[180:300, 304:748] = 255
        t, im = plate.trim(*READ(bar([(24, imgd(64, 32)), (25, seqd([(0, 0, 64, 32, 256, 208)]))]), picture=lambda b: Image.fromarray(a)))
        dark, q = t["quads"]
        self.assertEqual((dark[8], q[8], dark[0] - q[0]), (True, False, 2))
        # (the made-up part is 64 x 32 units large: 1/16 of a unit to a pixel)
        for got, want in zip(q[:4], (224 + 302 / 16, 192 + 178 / 16, 224 + 750 / 16, 192 + 302 / 16)):
            self.assertAlmostEqual(got, want, 3)
        self.assertEqual(q[4:8], [302, 178, 750, 302])
        with self.assertRaises(ValueError):
            plate.trim(t, Image.new("RGBA", im.size))

    def test_each_line_by_itself(self):
        a = np.zeros((100, 200, 4), np.uint8)
        a[10:30, 20:180] = a[33:40, 90:100] = a[50:60, 0:30] = 255                 # 3 empty rows are no gap, 10 are
        t, _ = plate.trim({"w": 200, "h": 100, "quads": [[0, 0, 400, 200, 0, 0, 200, 100, False]]}, Image.fromarray(a))
        self.assertEqual([q[4:8] for q in t["quads"]], [[18, 8, 182, 42], [-2, 48, 32, 62]])
        self.assertEqual(t["quads"][0][:4], [36, 16, 364, 84])

    def test_packed(self):
        rng = np.random.default_rng(1)
        soft = np.clip(np.add.outer(np.arange(64), np.arange(64)) * 9 - 300, 0, 255)
        for a, most in ((soft, 20), (np.full((8, 8), 90), 0), (rng.integers(0, 2, (16, 16)) * 255, 0), (np.zeros((4, 4), int), 0)):
            im = Image.fromarray(np.dstack([np.full(a.shape + (3,), 255), a]).astype(np.uint8), "RGBA")
            b = plate.dxt5(im)
            self.assertEqual(len(b), a.size)
            self.assertLessEqual(int(np.abs(strength(b, a.shape[1], a.shape[0]) - a).max()), most)

    def test_many_on_a_page(self):
        rng = np.random.default_rng(2)

        def one(w, h):
            im = Image.fromarray(np.dstack([np.full((h, w, 3), 255), rng.integers(1, 255, (h, w))]).astype(np.uint8), "RGBA")
            return {"quads": [[0, 0, 9, 9, 0, 0, w, h, k] for k in (True, False)]}, im
        some = {"k%02d" % i: one(300 + i, 150 + i) for i in range(30)}
        some["same"] = some["k07"]
        pages = plate.pack(some)
        at = {u: (n, r) for n, (_, where) in enumerate(pages) for u, r in where.items()}
        self.assertEqual(sorted(at), sorted((k, i) for k in some for i in (0, 1)))
        for page, _ in pages:
            self.assertEqual((page.width, page.height & page.height - 1), (1024, 0))
        for (k, _i), (n, r) in at.items():
            part, im, e = np.asarray(pages[n][0].crop(r))[..., 3].copy(), some[k][1], plate.EDGE
            self.assertEqual(part.shape[::-1], im.size)
            self.assertTrue((part[e:-e, e:-e] == np.asarray(im)[e:-e, e:-e, 3]).all(), k)      # nothing of another lies over it, and nothing round it
            part[e:-e, e:-e] = 0
            self.assertEqual(part.max(), 0, k)
        self.assertEqual(at["same", 0], at["k07", 1])
        self.assertEqual(plate.pack({}), [])

    def test_a_line_at_the_page_s_border(self):
        """its empty pixels are there all the same, and nothing of a neighbour's in them"""
        a = np.zeros((20, 40, 4), np.uint8)
        a[...] = 255
        t, im = plate.trim({"w": 40, "h": 20, "quads": [[100, 50, 120, 70, 0, 0, 20, 20, False], [0, 0, 20, 20, 20, 0, 40, 20, False]]}, Image.fromarray(a))
        self.assertEqual(t["quads"][0], [98, 48, 122, 72, -2, -2, 22, 22, False])
        (page, where), = plate.pack({"k": (t, im)})
        for i in (0, 1):
            p = np.asarray(page.crop(where["k", i]))[..., 3]
            self.assertEqual(p.shape, (24, 24))
            self.assertEqual((p[2:-2, 2:-2].min(), p[:2].max(), p[-2:].max(), p[:, :2].max(), p[:, -2:].max()), (255, 0, 0, 0, 0))

    def test_a_larger_picture(self):
        """an addon for KH2 with bigger pictures: the same place on the screen, KH2's own size"""
        def one(k):
            a = np.zeros((512 * k, 1024 * k, 4), np.uint8)
            a[180 * k:300 * k, 304 * k:748 * k] = 255
            return plate.trim({"w": 64, "h": 32, "quads": [[0, 0, 512, 256, 0, 0, 64, 32, False]]}, Image.fromarray(a))
        (small, _), (large, im) = one(1), one(4)
        self.assertEqual(im.size, (1024, 512))
        self.assertTrue((np.asarray(im)[..., :3] == 255).all())        # no black where nothing is: a dark rim in the game
        for v, w in zip(large["quads"][0][:8], small["quads"][0][:8]):
            self.assertAlmostEqual(v, w, delta=3)

    def test_one_bad_picture_costs_only_itself(self):
        im = Image.new("RGBA", (3000, 40), (255, 255, 255, 255))
        good, wide = ({"quads": [[0, 0, 9, 9, 0, 0, w, 40, False]]} for w in (50, 3000))
        said = []
        pages = plate.pack({"a": (good, im), "wide": (wide, im), "bad": ({"quads": [[0, 0, 9, 9]]}, im)}, bad=lambda k, e: said.append(k))
        where = {u: r for _, w in pages for u, r in w.items()}
        self.assertTrue(all((np.asarray(p)[..., :3] == 255).all() for p, _ in pages))
        self.assertEqual((sorted(where), said), ([("a", 0), ("wide", 0)], ["bad"]))
        self.assertEqual(where["wide", 0][2] - where["wide", 0][0], 1024)

    def test_the_converter(self):
        lines = []
        with tempfile.TemporaryDirectory() as d:
            src, out = os.path.join(d, "bake", "town"), os.path.join(d, "out")
            for k in ("tt12", "tt13", "tt10"):
                os.makedirs(os.path.join(src, k))
                with open(os.path.join(src, k, "ground.json"), "w") as f:
                    json.dump({"v": 1, "body": [["g", 0, 0, 0, 9, 0, 0, 0, 9, 0]]}, f)
            t, im = self.read(bar([(24, imgd(512, 128)), (25, seqd(WORDS))]))
            for k in ("tt12", "tt10"):
                plate.write(os.path.join(src, k), *plate.trim(t, im))
            with open(os.path.join(src, "tt10", plate.PICTURE), "wb") as f:
                f.write(b"half")
            with mock.patch.object(towndata.areas, "AREAS", {k: areas.ALL[k] for k in ("tt10", "tt12", "tt13")}):
                self.assertEqual(towndata.build(os.path.join(d, "bake"), out, lines.append), ["tt10", "tt12", "tt13"])
                gen, mats = os.path.join(out, *towndata.GEN), os.path.join(out, *towndata.MATS)
                with io.open(os.path.join(gen, "town_names.lua"), encoding="ascii") as f:
                    s = f.read()
                self.assertIn("plate_1", s)
                self.assertNotIn("tt10", s)                                                # its picture is broken: that one only
                self.assertEqual(sorted(os.listdir(mats)), ["plate_1.vmt", "plate_1.vtf"])
                self.assertLess(os.path.getsize(os.path.join(mats, "plate_1.vtf")), 1024 * 128 + 200)
                with open(os.path.join(mats, "plate_1.vmt")) as f:
                    v = f.read()
                self.assertIn('"$vertexalpha" "1"', v)
                self.assertIn('"$ignorez" "1"', v)
                for k in ("tt10", "tt12"):
                    os.remove(os.path.join(src, k, plate.TABLE))
                towndata.build(os.path.join(d, "bake"), out, lines.append)
                self.assertFalse(os.path.exists(os.path.join(gen, "town_names.lua")))      # an old one goes
                self.assertEqual(os.listdir(mats), [])

    def test_the_bake_puts_it_beside_the_ground(self):
        ground = {"v": 1, "body": [], "attack": [], "camera": [], "entries": [], "exits": []}
        large = np.zeros((512, 1024, 4), np.uint8)
        large[200:300, 300:700] = 255
        one = seqd([(0, 0, 64, 32, 256, 208)])
        for ps2, end, there, want in ((True, seqd(WORDS), True, {"plate.json"}), (True, seqd(WORDS, turn=1.0), True, set()),       # a kind it does not know: the area is made all the same
                                      (False, one, True, {"plate.json"}), (False, one, False, set())):   # a PC game without that file
            data = bar([(24, imgd(512, 128) if ps2 else imgd(64, 32)), (25, end)])
            with tempfile.TemporaryDirectory() as d, mock.patch.object(bake, "_read", lambda *_: data), mock.patch.object(bake.ground, "table", lambda *_: (ground, 0)), \
                    mock.patch.object(bake.picture, "table", side_effect=ValueError("none here")), \
                    mock.patch.object(bake.plate, "read", (lambda b: self.read(b)) if ps2 else plate.read):
                if there:
                    small, p = (os.path.join(d, *n.split("/")) for n in areas.ALL["tt12"].telop())
                    for n in (small, p):
                        os.makedirs(os.path.dirname(n))
                    Image.fromarray(large).save(p)
                    with open(small, "wb") as f:
                        f.write(data)
                bake._area(areas.ALL["tt12"], d, d, ps2)
                got = os.listdir(os.path.join(d, "tt12"))
            self.assertIn("ground.json", got)
            self.assertEqual({n for n in got if n.startswith("plate") and n.endswith("json")}, want)


class Real(unittest.TestCase):
    """the player's own disc: every area of the town has one (GMODSORA_TOWN_DISC = a work folder's kh2)"""
    FILES = os.environ.get("GMODSORA_TOWN_DISC")

    @unittest.skipUnless(FILES and os.path.isdir(FILES), "no disc files here (GMODSORA_TOWN_DISC)")
    def test_all(self):
        n = 0
        for a in towndata.areas.ALL.values():
            p = os.path.join(self.FILES, *a.map.split("/"))
            if os.path.isfile(p):
                with open(p, "rb") as f:
                    t, im = plate.read(f.read())
                n += 1
                self.assertEqual((t["times"], im.size), ([50, 69, 139, 159], (512, 128)), a.key)
        self.assertGreater(n, 0)


if __name__ == "__main__":
    unittest.main()
