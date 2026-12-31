"""The picture of a boss's gun scope (builder/hud/scopepic.py, builder/gmod/huddata.py build_extra). Made-up numbers and pixels.
KH2SORA_SCOPE_AUS = a real B_EX140_LV99.a.us of this PC: that one is read too (else skipped)"""
import json
import os
import shutil
import sys
import tempfile
import unittest

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
import hudfix  # noqa: E402
from gmod import huddata  # noqa: E402
from hud import hudbake, scopepic  # noqa: E402

G = 0x80808080
W = scopepic.WIDE


def row(sg, blend=0, f0=0, f1=9, px=0):
    a = list(hudfix.anim(sg, f0, f1, 0, 0))
    a[8], a[34] = px, blend
    return tuple(a)


def picture(order=(0, 2, 1), xy=(256, 208), two=False):
    """group 0: a dark edge (blend 2) round the middle and a mark; group 1: a cover; group 2: a mark"""
    s = dict(sprites=[(0, 10, 2, 90, 60, 0.0, 0.0, G, G, G, G), (0, 0, 0, 8, 8, 0.0, 0.0, G, G, G, G)],
             parts=[(-300, -353, 0, 352, 0), (300, -353, 0, 352, 0), (-9, -9, 9, 9, 1), (-257, -231, 256, 240, 1), (256, -231, 700, 240, 1)],
             sgroups=[(0, 2), (2, 1), (3, 1), (4, 1)],
             anims=[row(0, 2), row(1), row(2, 1), row(3, 1, px=1024), row(1)],
             agroups=[(0, 2) + (0,) * 9, (2, 2) + (0,) * 9, (4, 1) + (0,) * 9])
    props = [(0, 0, g, 0, *xy) for g in order]
    groups = [(i, 2 if two else 1) for i in range(len(order))] + [(0, 0)]
    page = hudfix.disc_page(256, 256, b"\x01" * 65536, {1: (90, 80, 70, 0x80)})
    z = b"IMGZ" + b"".join(v.to_bytes(4, "little") for v in (256, 16, 1, 0x18, len(page))) + page
    inner = hudfix.bar([(0x1D, "IMGZ", z), (0x1C, "LAYD", hudfix.layd(props, groups, [hudfix.seqd(**s)]))])
    return hudfix.bar([(0x12, "p_ex", b"PAX_"), (0x2E, "pict", inner)])


class ScopeTests(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.kh2, self.hud = os.path.join(self.d, "kh2"), os.path.join(self.d, "bake", "hud")
        os.makedirs(self.hud)

    def put(self, b, hd=None):
        aus, dds = (os.path.join(self.kh2, p) for p in scopepic.FILES["xigbar"])
        os.makedirs(os.path.dirname(aus), exist_ok=True)
        with open(aus, "wb") as f:
            f.write(b)
        if hd:
            os.makedirs(os.path.dirname(dds), exist_ok=True)
            with open(dds, "wb") as f:
                f.write(hudfix.dds32(hd, hd, bytes([1, 2, 3, 255]) * (hd * hd)))

    def json(self):
        with open(os.path.join(self.hud, "scope", "xigbar.json"), encoding="utf-8") as f:
            return json.load(f)

    def test_the_scripts_numbers_name_the_groups(self):
        self.put(picture(), 512)
        self.assertEqual(scopepic.bake(self.kh2, self.hud), ["xigbar"])
        j = self.json()
        self.assertEqual((j["ags"], j["sheets"]["scope"]["scale"], j["sheets"]["scope"]["ps2w"]), ([0, 2, 1], 2, 256))
        self.assertEqual(j["seqs"]["scope"]["sprites"][0][:4], [10, 2, 90, 60])
        self.assertEqual(len(j["seqs"]["scope"]["parts"]), 5, "the PC's own is not touched")
        self.assertEqual(Image.open(os.path.join(self.hud, "scope", "xigbar.png")).getpixel((5, 5)), (3, 2, 1, 255))

    def test_cover(self):
        self.put(picture((0, 2, 0, 2, 1)))
        scopepic.bake(self.kh2, self.hud)
        self.assertEqual(self.json()["cover"], 256, "how far its last picture hides the screen; what flies by does not count")

    def test_the_pcs_colours_are_put_into_the_sheet(self):
        """added light on the PC (D-BOSS-503): texel / 128 x (sprite x tint / 128) / 255, held at white, what scrolls twice: a layer of the sheet for each pair of colours"""
        q = {"sprites": [(0, 0, 1, 1, 0.0, 0.0) + (0x40F050B4,) * 4, (3, 0, 4, 3, 0.001, 0.0) + (0x00808080, G) * 2], "parts": [(0, 0, 9, 9, 0), (0, 0, 9, 9, 1)],
             "sgroups": [(0, 1), (1, 1)], "anims": [row(0, 1), row(1, 1), row(0, 1)], "agroups": [(0, 1), (1, 1), (2, 1)]}
        for i, c in ((0, 0x808080), (1, 0xFFF0C8), (2, 0x10FFFF)):
            a = q["anims"][i] = list(q["anims"][i])
            a[35], a[36] = c, 0x80000000 | c
        im = Image.new("RGBA", (8, 8), (128, 128, 128, 200))
        im.putpixel((3, 0), (64, 64, 64, 255))
        im.putpixel((1, 1), (205, 205, 205, 200))
        got, rows = scopepic.light(im, 1, q, [0, 1, 2])
        self.assertEqual((got.size, rows["n"]), ((8, 24), 3))
        self.assertEqual(rows["at"][0x808080][0xF050B4], 0)
        at = lambda t, s, x, y: got.getpixel((x, y + 8 * rows["at"][t][s]))
        self.assertEqual(at(0x808080, 0xF050B4, 0, 0), (180, 80, 240, 200), "his violet")
        self.assertEqual(at(0x10FFFF, 0xF050B4, 0, 0), (255, 159, 30, 200), "Break's haze: orange")
        self.assertEqual(at(0x10FFFF, 0xF050B4, 1, 1), (255, 255, 48, 200), "its rings, which are lighter: yellow")
        self.assertEqual(at(0xFFF0C8, 0x808080, 3, 0), (157, 226, 255, 255), "a dark line of the white is blue")
        self.assertEqual(at(0xFFF0C8, 0x808080, 5, 0), at(0xFFF0C8, 0x808080, 3, 0), "what scrolls comes round: its first column stands after its last one too")
        self.assertEqual(at(0x808080, 0xF050B4, 6, 6), (128, 128, 128, 200), "what no picture shows is left alone")
        q["anims"][2][34] = 2
        self.assertEqual(scopepic.light(im, 1, q, [0, 1, 2]), (im, None), "not all of it is added light: as all others")

    def test_the_discs_white_is_added_by_the_gs(self):
        """D-BOSS-568: the white of the room change is the same animation and the same strip in both files; the PS2 adds min(255, texel x colour / 128) x strength, once, and it runs. The
        other pictures of the disc are not all added light: they keep the sheet as it is, over it"""
        q = {"sprites": [(0.5, 0.5, 6.5, 2.5, 0.001, 0.0) + (0x00808080, G) * 2, (3, 0, 4, 3, 0.0, 0.0) + (G,) * 4], "parts": [(0, 0, 9, 9, 0), (0, 0, 9, 9, 1)],
             "sgroups": [(0, 1), (1, 1)], "anims": [row(1, 2), row(0, 1)], "agroups": [(0, 1), (1, 1)]}
        a = q["anims"][1] = list(q["anims"][1])
        a[35], a[36] = 0xFFF0C8, 0x80FFF0C8
        im = Image.new("RGBA", (16, 8), (115, 115, 115, 255))
        im.putpixel((3, 0), (163, 163, 163, 255))
        im.putpixel((0, 1), (78, 78, 78, 255))
        got, rows = scopepic.light(im, 1, q, [1], gs=True)
        self.assertEqual((got.size, rows), ((16, 16), {"n": 2, "at": {0xFFF0C8: {0x808080: 1}}, "once": True, "ag": 1}))
        self.assertEqual(got.crop((0, 0, 16, 8)).tobytes(), im.tobytes(), "the sheet of all others")
        self.assertEqual([got.getpixel((x, 8)) for x in (1, 3)], [(180, 216, 229, 255), (255, 255, 255, 255)])
        self.assertEqual(got.getpixel((8, 9)), got.getpixel((0, 9)), "comes round: 8 columns (0 to 7), the first again behind them")
        self.assertEqual(got.getpixel((12, 12)), (115, 115, 115, 255))

    def test_disc_goes_on_to_the_side(self):
        self.put(picture(), 512)
        scopepic.bake(self.kh2, self.hud, True)
        j = self.json()
        q = j["seqs"]["scope"]
        self.assertEqual(j["sheets"]["scope"]["scale"], 1, "the disc's own picture")
        first, n = q["sgroups"][0][:2]
        self.assertEqual(n, 4)
        self.assertEqual([p[:4] for p in q["parts"][first:first + n]], [[-300, -353, 0, 352], [300, -353, 0, 352], [-W, -353, -300, 352], [300, -353, W, 352]])
        s = q["sprites"][q["parts"][first + 2][4]]
        self.assertEqual(s[:4], [10.5, 2.5, 10.5, 59.5], "one line of the sheet: the dark at the picture's own side")
        self.assertEqual([list(g[:2]) for g in q["sgroups"][1:]], [[2, 1], [3, 1], [4, 1]])

    def test_no_file_no_word(self):
        self.assertEqual(scopepic.bake(self.kh2, self.hud), [])
        self.assertFalse(os.path.exists(os.path.join(self.hud, "scope")))

    def test_what_it_does_not_know(self):
        for b in (picture(xy=(1, 2)), picture(two=True), hudfix.bar([(0x12, "p_ex", b"PAX_")])):
            self.put(b)
            with self.assertRaises(ValueError):
                scopepic.bake(self.kh2, self.hud)

    def test_whole_way(self):
        self.put(picture(), 512)
        hudfix.make_extract(self.kh2)
        bake, addon, log = os.path.join(self.d, "bake"), os.path.join(self.d, "addon"), []
        self.assertIsNotNone(hudbake.bake(self.kh2, self.hud))
        self.assertEqual(huddata.build(bake, addon, log.append), "ok")
        gen, pic = os.path.join(addon, "lua", "kh2sora", "gen", "scope", "xigbar.lua"), os.path.join(addon, "materials", "kh2sora", "hud", "scope_xigbar.png")
        with open(gen, encoding="ascii") as f:
            t = f.read()
        self.assertIn("kh2sora/hud/scope_xigbar.png", t)
        self.assertIn("ags={0,2,1}", t.replace(" ", ""))
        self.assertTrue(os.path.isfile(pic))
        self.assertIn("kh2sora: HUD scope pictures 1 (xigbar)", log)
        self.put(picture(two=True))   # unreadable: the HUD stands, the scope is out, an older one is gone
        self.assertIsNotNone(hudbake.bake(self.kh2, self.hud))
        self.assertEqual(huddata.build(bake, addon, log.append), "ok")
        self.assertFalse(os.path.exists(gen) or os.path.exists(pic))
        self.assertTrue(os.path.isfile(os.path.join(addon, "lua", "kh2sora", "gen", "hud.lua")))

    @unittest.skipUnless(os.environ.get("KH2SORA_SCOPE_AUS"), "KH2SORA_SCOPE_AUS not set")
    def test_real(self):
        with open(os.environ["KH2SORA_SCOPE_AUS"], "rb") as f:
            _imgd, _seq, ags = scopepic.read(f.read())
        self.assertEqual(ags, [0, 1, 4, 3, 2])


if __name__ == "__main__":
    unittest.main()
