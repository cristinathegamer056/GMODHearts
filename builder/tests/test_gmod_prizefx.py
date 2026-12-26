"""KH2's Drive orbs (gmod/prizefx.py): made-up effect files only, no KH2 bytes."""
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_gmod_fxdata as rec  # noqa: E402
import test_gmod_ppp as made  # noqa: E402
from gmod import fxdata, ppp, prizefx  # noqa: E402

BRIGHT, DIM = (200, 128, 64, 128), (100, 64, 32, 128)


def key(drive=(3, 3), sizes=(0.5, 2.0), rows=11):
    """the key of command 203: nine kinds, then what is no prize"""
    k = struct.pack("<I", 0)
    for i in range(rows):
        shape, size = (drive[i - 7], sizes[i - 7]) if i in (7, 8) else (0, 1.0)
        k += struct.pack("<i4Bf", shape, 128, 128, 128, 128, size)
    return k


def prize(k=None, cid=prizefx.COMMAND, length=0x200):
    shapes = [made.shape(i, [(length, 0, BRIGHT, 0x44), (length, -1, DIM, 0x48)]) for i in range(4)]
    d = made.dpd([made.effect(10 * made.STEP, [made.program([(cid, [k or key()], (0, 0))])], loops=1)], textures=[made.texture()], shapes=shapes)
    return made.pax(d, elements=((7, 0),))


def system():
    """element 6 = a loop of ten steps that shows a square, tied to bone word 0x4001; 1 = the same picture, in the recording"""
    d = made.dpd([made.effect(10 * made.STEP, [made.sprite(loop=0, end=3 * made.STEP)], loops=1)], textures=[made.texture()],
                 shapes=[made.shape(0, [(0x200, -1, (128, 128, 128, 128), 0x48)])])
    raw = bytearray(made.pax(d, elements=((7, 6),), flags=1))
    raw[0x20 + 0x10 + 6:0x20 + 0x10 + 8] = struct.pack("<H", 0x4001)
    return bytes(raw)


class Drive(unittest.TestCase):
    def build(self, files, hd=None):
        """the whole step: a recording without the orbs + the files -> gen/fx.lua, the log, the pictures written"""
        with tempfile.TemporaryDirectory() as t:
            bake, out = rec.make_bake(t), os.path.join(t, "out")
            kh2 = os.path.join(t, "kh2")
            for rel, raw in files.items():
                p = os.path.join(kh2, "kh2_first", "original", *rel.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(raw)
            if hd:
                p = os.path.join(kh2, "kh2_first", "remastered", "obj", "PRIZE.mdlx")
                os.makedirs(p)
                with open(os.path.join(p, "-0.dds"), "wb") as f:
                    f.write(hd)
            lines = []
            self.assertEqual(fxdata.build(bake, out, os.path.join(t, "work"), kh2=kh2, log=lines.append), "ok")
            tga = os.path.join(t, "work", "materialsrc", "kh2sora", "fx")
            pics = {}
            for n in os.listdir(tga):
                if n.endswith(".tga"):
                    with open(os.path.join(tga, n), "rb") as f:
                        pics[n[:-4]] = f.read()
            return rec.lua_dump(os.path.join(out, "lua", "kh2sora", "gen", "fx.lua"))["elements"], lines, pics

    def test_the_orb(self):
        els, _lines, pics = self.build({prizefx.PRIZE: prize()})
        e = els["orb"]
        self.assertEqual((e["small"], e["big"], len(e["frames"])), (0.5, 2, 4))     # two frames of the shape, each for two calls of 60 a second
        (b,), (b1,), (b2,) = (e["frames"][i]["batches"] for i in (0, 1, 2))
        self.assertEqual((b["blend"], b["flags"], b1["verts"]), (1, 1, b["verts"]))
        self.assertEqual(b2["blend"], 0)
        self.assertEqual(b["verts"][:5], [0, 0, 0, -1, 1])          # around its middle, up = up
        self.assertEqual(b["verts"][7:11], [200, 128, 64, 255])     # KH2's own numbers: 128 = full, up to twice as bright
        self.assertNotIn("bound", e)
        self.assertIn(b["tex"], pics)

    def test_the_hd_picture_wins(self):
        _e, _l, mine = self.build({prizefx.PRIZE: prize()})
        els, _l, pics = self.build({prizefx.PRIZE: prize()}, hd=self.hd())
        tex = els["orb"]["frames"][0]["batches"][0]["tex"]
        self.assertNotEqual(pics[tex], mine[tex])

    @staticmethod
    def hd(k=2):
        """a picture of the page's shape, k times its size"""
        w, h = ppp.tex_key(made.TEX0)[2:]
        return rec.dds32(w * k, h * k, bytes((1, 2, 3, 255)) * (w * h * k * k))

    def test_a_damaged_hd_picture_costs_only_itself(self):
        """it was opened only later, where it took all of Sora's effects with it"""
        good, no = self.hd(), self.build({prizefx.PRIZE: prize()})[2]
        for name, bad in (("no DDS", b"rubbish" * 40), ("cut short", good[:200]), ("only its head", good[:90]), ("empty", b" "), ("0 x 0", rec.dds32(0, 0, b"")),
                          ("another shape", rec.dds32(4, 4, bytes(64)))):
            with self.subTest(name):
                els, lines, pics = self.build({prizefx.PRIZE: prize()}, hd=bad)
                tex = els["orb"]["frames"][0]["batches"][0]["tex"]
                self.assertEqual(pics[tex], no[tex], "the file's own picture")
                self.assertIn("hit", els)
                self.assertEqual(sum("WARNING" in ln and "HD picture" in ln for ln in lines), 1, lines)

    def test_the_glow_on_him(self):
        els, _l, _p = self.build({prizefx.PRIZE: prize(), prizefx.SYSTEM: system()})
        small, big = els["orbglow"], els["orbglow_big"]
        self.assertTrue(small["bound"] and big["bound"])
        self.assertEqual(len(big["frames"]) - len(small["frames"]), 30)         # it goes on 30 frames longer, then ends the same way
        self.assertGreater(len(small["frames"]), 30)
        self.assertLess(len(small["frames"]), 60)

    def test_what_is_missing_is_left_out(self):
        with mock.patch.object(prizefx, "orb", side_effect=TypeError("anything")):
            els, lines, _p = self.build({prizefx.PRIZE: prize()})
            self.assertIn("hit", els)
            self.assertEqual(sum("WARNING" in ln and "Drive orbs" in ln for ln in lines), 1, lines)
        for files, there, says in (({}, set(), "Drive orbs"), ({prizefx.PRIZE: prize(cid=142)}, set(), "Drive orbs"), ({prizefx.PRIZE: prize(key(drive=(3, 2)))}, set(), "Drive orbs"),
                                   ({prizefx.PRIZE: prize()}, {"orb"}, "takes a Drive orb")):
            els, lines, _p = self.build(files)
            self.assertEqual({k for k in els if k.startswith("orb")}, there)
            self.assertEqual(sum("WARNING" in ln and says in ln for ln in lines), 1, lines)
            self.assertIn("hit", els)       # the rest is there

    def test_kinds(self):
        ks = prizefx.kinds(ppp.Pax(prize()))
        self.assertEqual((len(ks), ks[7], ks[8]), (9, (3, bytes((128,) * 4), 0.5), (3, bytes((128,) * 4), 2.0)))


if __name__ == "__main__":
    unittest.main()
