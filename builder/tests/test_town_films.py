"""Pictures with frames (TEXA): arena/kh2map.py films, town/picture.py `film`, gmod/towndata.py. All made up: no KH2 bytes."""
import io
import os
import sys
import tempfile
import unittest

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import townfix as fix   # noqa: E402
from arena import kh2map   # noqa: E402
from gmod import towndata   # noqa: E402
from town import picture   # noqa: E402

FLAG = 0x4001
A, B, C, D = (200, 0, 0), (0, 200, 0), (0, 0, 200), (90, 90, 90)
SHOW, OWN, JUMP, STOP = 0, 1, 2, 3
SCRIPT = [(OWN, 0, 0, 0), (SHOW, 10, 10, 0), (SHOW, 6, 6, 1), (OWN, 4, 4, 0), (JUMP, 0, 0, -4)]


def plain(c, n=128):
    return np.full((n, n, 3), c, np.uint8)


def four(*quarters):
    """a picture of four quarters: x-y-, x+y-, x-y+, x+y+"""
    a = np.zeros((128, 128, 3), np.uint8)
    for i, c in enumerate(quarters):
        a[64 * (i // 2):64 * (i // 2) + 64, 64 * (i % 2):64 * (i % 2) + 64] = c
    return a


OWNPIC = four(A, B, C, D)
FRAMES = [plain(B, 64), plain(C, 64)]
UPPER_LEFT = 2 | 2 << 2 | 0 << 4 | 63 << 14 | 0 << 24 | 63 << 34          # stops at its edges, a quarter of it is used


def tim(script=SCRIPT, **k):
    return gf.tim([plain(D), OWNPIC], films={1: (0, 0, FRAMES, script)}, **k)


class Read(unittest.TestCase):
    def test_a_film(self):
        """EXE: a step stays as long as it says, in the unit the picture's movement has (GFR); one of 0 is passed over; the jump is counted from its own place"""
        for own in ({}, {1: 0x13}, {1: 0x14}):
            got = kh2map.films(tim(own=own))
            self.assertEqual(list(got), [1])
            f = got[1]
            self.assertEqual((f.at, f.play), ((0, 0), [(0, 10), (1, 6), (None, 4)]), own)
            self.assertEqual(f.frames.shape, (2, 64, 64, 4))
            self.assertEqual([tuple(x[5, 5]) for x in f.frames], [(*B, 255), (*C, 255)])

    def test_none(self):
        self.assertEqual(kh2map.films(gf.tim([plain(D)])), {})

    def test_what_is_not_that_simple_stands_still_and_is_said(self):
        bad = {"no end": [(SHOW, 5, 5, 0)], "stops": [(SHOW, 5, 5, 0), (STOP, 0, 0, 0)], "by chance": [(SHOW, 5, 50, 0), (JUMP, 0, 0, -1)], "a frame it has not": [(SHOW, 5, 5, 2), (JUMP, 0, 0, -1)],
               "jumps into its middle": [(SHOW, 5, 5, 0), (SHOW, 5, 5, 1), (JUMP, 0, 0, -1)], "no time": [(SHOW, 0, 0, 0), (JUMP, 0, 0, -1)]}
        for why, script in bad.items():
            said = []
            self.assertEqual(kh2map.films(tim(script), said.append), {}, why)
            self.assertEqual(len(said), 1, why)
        said = []
        self.assertEqual(kh2map.films(gf.tim([plain(D)], frames=(0,)), said.append), {})
        self.assertEqual(len(said), 1)


def area(rows=None, clamps=None, images=None, films=None):
    rows = rows or [(0, FLAG, gf.quad(0, 0, 254, 254)), (1, FLAG, gf.quad(0, 0, 254, 254, 2.0)), (1, FLAG | 0x140, gf.quad(0, 0, 254, 254, 3.0))]
    return fix.with_picture(rows, [list(range(len(rows)))], [0], images or [plain(D), OWNPIC], clamps=clamps, films=films or {1: (0, 0, FRAMES, SCRIPT)})


class Table(unittest.TestCase):
    def go(self, data, bigger=lambda n: None):
        self.kept, self.said = {}, []

        def keep(b, ending):
            name = "%d%s" % (len(self.kept), ending)
            self.kept[name] = b
            return name
        return picture.table("t1", data, (), bigger, keep, log=self.said.append)

    def image(self, t, k):
        with Image.open(io.BytesIO(self.kept[t["pics"][k]["file"]])) as im:
            return np.asarray(im.convert("RGB"))

    def test_each_frame_is_a_whole_picture(self):
        t = self.go(area())
        film = t["layers"][1]["film"]
        self.assertEqual([n for _p, n in film], [10, 6, 4])
        self.assertEqual(t["layers"][1]["pic"], film[0][0])                 # who does not know films shows the first
        got = [self.image(t, p) for p, _n in film]
        for a, first in zip(got, (B, C, A)):
            np.testing.assert_array_equal(a, four(first, B, C, D))
        self.assertEqual(t["layers"][2]["film"], film)
        self.assertNotIn("film", t["layers"][0])
        self.assertEqual(self.said, [])

    def test_only_the_used_part(self):
        t = self.go(area(clamps={1: UPPER_LEFT}))
        self.assertEqual([self.image(t, p).shape for p, _n in t["layers"][1]["film"]], [(64, 64, 3)] * 3)
        np.testing.assert_array_equal(self.image(t, t["layers"][1]["film"][1][0]), FRAMES[1])

    def test_frames_beside_the_used_part_change_nothing(self):
        t = self.go(area(clamps={1: UPPER_LEFT}, films={1: (64, 64, FRAMES, SCRIPT)}))
        self.assertNotIn("film", t["layers"][1])

    def test_two_pictures_of_one_look_and_two_films(self):
        rows = [(1, FLAG, gf.quad(0, 0, 254, 254)), (2, FLAG, gf.quad(0, 0, 254, 254, 2.0))]
        t = self.go(area(rows, images=[plain(D), OWNPIC, OWNPIC], films={1: (0, 0, FRAMES, SCRIPT), 2: (0, 0, FRAMES, [(SHOW, 3, 3, 0), (SHOW, 3, 3, 1), (JUMP, 0, 0, -2)])}))
        self.assertEqual([[n for _p, n in l["film"]] for l in t["layers"]], [[10, 6, 4], [3, 3]])

    def test_the_pc_s_own_frames(self):
        """they lie one under the other in the file after their picture's (DATA: all 25 films of the town)"""
        def png(a):
            f = io.BytesIO()
            Image.fromarray(np.asarray(a, np.uint8)).save(f, "PNG")
            return f.getvalue()
        big = {0: png(plain(D, 256)), 1: png(np.repeat(np.repeat(OWNPIC, 2, 0), 2, 1) // 2 * 2 + 4), 2: png(np.concatenate([plain((9, 209, 9)), plain((9, 9, 209))]))}
        t = self.go(area(), big.get)
        film = t["layers"][1]["film"]
        got = [self.image(t, p) for p, _n in film]
        self.assertEqual([a.shape for a in got], [(256, 256, 3)] * 3)
        self.assertEqual([tuple(a[9, 9]) for a in got], [(9, 209, 9), (9, 9, 209), (204, 4, 4)])
        self.assertEqual([tuple(a[200, 200]) for a in got], [(94, 94, 94)] * 3)
        self.assertEqual(self.said, [])

    def test_the_pc_s_frames_with_half_the_alpha(self):
        """DATA: the stars of the Tower's two chambers: some have it in the frames only, some in the picture that stands still as well"""
        def png(a):
            f = io.BytesIO()
            Image.fromarray(a).save(f, "PNG")
            return f.getvalue()

        def see(n, alpha):
            return np.dstack([plain(D, n), np.where(np.abs(np.arange(n) - n // 2) < n // 8, alpha, 0) * np.ones((n, 1), int)]).astype(np.uint8)
        own, frames = see(64, 200), [see(64, 160), see(64, 100)]
        own = np.pad(own, ((0, 64), (0, 64), (0, 0)))
        own[100, 100:102] = (*D, 160), (*D, 100)                       # (the fixture: a frame has only colours of its picture)
        rows = [(1, FLAG | 0x100, gf.quad(0, 0, 254, 254))]
        data = area(rows, clamps={1: UPPER_LEFT}, images=[plain(D), own], films={1: (0, 0, frames, SCRIPT)})
        for half in (1, 2):
            t = self.go(data, {1: png(see(128, 200 // half)), 2: png(np.concatenate([see(128, 80), see(128, 50)]))}.get)
            got = []
            for p, _n in t["layers"][0]["film"]:
                with Image.open(io.BytesIO(self.kept[t["pics"][p]["file"]])) as im:
                    got.append((im.size, np.asarray(im)[..., 3].max()))
            self.assertEqual(got, [((128, 128), 160), ((128, 128), 100), ((128, 128), 200)])
            self.assertEqual(self.said, [])

    def test_the_pc_s_frames_that_do_not_fit(self):
        def png(a):
            f = io.BytesIO()
            Image.fromarray(a).save(f, "PNG")
            return f.getvalue()
        own = png(np.repeat(np.repeat(OWNPIC, 2, 0), 2, 1))
        good = np.concatenate([plain(B), plain(C)])
        for strip in (None, b"no picture", png(good[:, :64]), png(good[:192]), png(np.concatenate([plain(C), plain(B)]))):
            t = self.go(area(), {1: own, 2: strip}.get)
            film = t["layers"][1]["film"]
            self.assertEqual([self.image(t, p).shape for p, _n in film], [(128, 128, 3)] * 3)
            np.testing.assert_array_equal(self.image(t, film[0][0]), four(B, B, C, D))
            self.assertEqual(len(self.said), strip is not None, self.said)

    def test_holes_of_a_later_frame_count(self):
        """solid or with holes: by all it ever shows"""
        a = np.dstack([OWNPIC, np.full((128, 128), 255, np.uint8)])
        a[127, 127, 3] = 0
        hole = np.full((64, 64, 4), a[127, 127], np.uint8)
        t = self.go(area([(1, FLAG, gf.quad(0, 0, 254, 254))], clamps={1: UPPER_LEFT}, images=[plain(D), a], films={1: (0, 0, [hole], [(OWN, 5, 5, 0), (SHOW, 5, 5, 0), (JUMP, 0, 0, -2)])}))
        self.assertEqual(t["layers"][0]["how"], "cut")
        self.assertTrue(all(t["pics"][p]["clear"] for p, _n in t["layers"][0]["film"]))


class Convert(unittest.TestCase):
    def test_materials_and_table(self):
        import json
        with tempfile.TemporaryDirectory() as d:
            src = os.path.join(d, "bake", "town")
            os.makedirs(os.path.join(src, "pics"))
            os.makedirs(os.path.join(src, "t1"))
            t = picture.table("t1", area(), (), keep=lambda b, e: self.put(os.path.join(src, "pics"), b, e))
            for name, x in (("picture", t), ("ground", {"v": 1, "key": "t1", "body": [], "attack": [], "camera": [], "light": [], "entries": [], "exits": []})):
                with open(os.path.join(src, "t1", name + ".json"), "w", encoding="utf-8") as f:
                    json.dump(x, f)
            out = os.path.join(d, "addon")
            self.assertEqual(towndata.build(os.path.join(d, "bake"), out, lambda s: None), ["t1"])
            with open(os.path.join(out, "lua", "kh2sora", "gen", "town_t1_pic.lua"), encoding="ascii") as f:
                text = f.read()
            self.assertRegex(text, r'film=\{\{"kh2sora/town/(\w+)_ss_solid",10\},\{"kh2sora/town/\w+_ss_solid",6\},\{"kh2sora/town/\w+_ss_solid",4\}\},how="solid",mat="kh2sora/town/\1_ss_solid"'.replace("_ss_", "_rr_"))
            mats = os.listdir(os.path.join(out, "materials", "kh2sora", "town"))
            self.assertEqual(sum(n.endswith("_solid.vmt") for n in mats), 4)     # the still picture and three frames
            self.assertEqual(sum(n.endswith("_add.vmt") for n in mats), 3)

    @staticmethod
    def put(d, b, ending):
        import hashlib
        name = hashlib.sha1(b).hexdigest() + ending
        with open(os.path.join(d, name), "wb") as f:
            f.write(b)
        return name


if __name__ == "__main__":
    unittest.main()
