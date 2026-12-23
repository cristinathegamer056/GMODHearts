"""The effects of a PS2-disc build (gmod/ppprec.py): made-up effect files only, no KH2 bytes."""
import json
import os
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np  # noqa: E402
import test_gmod_ppp as made  # noqa: E402
from gmod import fxdata, ppp, ppprec  # noqa: E402


def effects(**kw):
    """a file with the elements 21 (bound to bone 9) and 22 (a loop)"""
    d = made.dpd([made.effect(4 * made.STEP, [made.sprite()]), made.effect(4 * made.STEP, [made.sprite(loop=0)], loops=1)],
                 shapes=[made.shape(0, [(10, -1, (128, 128, 128, 128), 0x48)])], **kw)
    raw = bytearray(made.pax(d, rows=((7, 0), (8, 1)), elements=((7, 21), (8, 22)), flags=1))
    raw[0x20 + 0x10 + 6] = 9
    return bytes(raw)


class Record(unittest.TestCase):
    def record(self, files, ids, tails=None, common=None, jobs=1):
        with tempfile.TemporaryDirectory() as t:
            for rel, raw in dict(files, **{ppprec.COMMON: common or made.dpd([])}).items():
                p = os.path.join(t, "kh2_first", "original", *rel.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(raw)
            out, lines = [os.path.join(t, n) for n in ("a.bin", "a.json")], []
            n = ppprec.record(t, *out, {"made": "obj/made"}, {"elements": {"made": ids}, "tails": tails or {}}, jobs=jobs, log=lines.append)
            with open(out[1], encoding="utf-8") as f:
                return n, fxdata.Phf2(out[0]), json.load(f)["effects"], lines

    def test_several_processes_give_the_same(self):
        # (imap with chunks is a plain generator: no next(timeout), every PS2 build went without effects)
        files = {"obj/made": effects(textures=[made.texture()])}
        tails = {"made.21": [3, 4, 5], "made.22": [3, 4]}
        here = os.path.dirname(os.path.dirname(os.path.abspath(ppprec.__file__)))   # first, as fxrec.py does: the processes get this path
        with mock.patch.object(sys, "path", [here] + sys.path):
            one, two = (self.record(files, [22, 21], tails, jobs=j) for j in (1, 2))
        self.assertEqual((one[0], one[2], one[3]), (two[0], two[2], two[3]))
        self.assertGreater(one[0], 4)

    def test_reads_back_as_a_recording(self):
        n, src, doc, lines = self.record({"obj/made": effects(textures=[made.texture()])}, [22, 21])
        self.assertEqual((n, list(src.effects)), (2, ["made.21", "made.22"]))
        _off, frames, bone, flags = src.effects["made.21"]
        self.assertEqual((frames, bone, flags), (9, 9, 1))             # bound to a bone: one empty call first
        self.assertEqual((doc["made.21"]["loops"], doc["made.22"]["loops"], doc["made.22"]["frames"]), (0, 1, ppprec.MOST))
        (b, vs), = src.frames("made.21")[1]
        self.assertEqual((b[:7], b[12:14], b[43]), ((0, 0x17, 1, 1, 1, 5, 2), (1, 1), 6))
        self.assertEqual(vs[0][:8], (1, 2, 3, -1, -1, 0, 0.25, 0))
        w, h, px = fxdata.dds_bgra(src.texture(0))
        self.assertEqual((w, h, px[4 * 7:4 * 7 + 4]), (8, 4, bytes((0, 0, 7, 255))))
        self.assertEqual(len(lines), 1)

    def test_loop_end(self):
        _n, src, doc, _l = self.record({"obj/made": effects(textures=[made.texture()])}, [22], {"made.22": [6]})
        self.assertEqual(list(src.effects), ["made.22~6", "made.22"])       # a tail before its element, as the recorder writes them
        fr = src.frames("made.22~6")
        self.assertEqual([len(f) for f in fr[:7]], [0] * 6 + [1])
        self.assertLess(len(fr), ppprec.MOST)
        self.assertEqual((doc["made.22~6"]["loops"], doc["made.22"]["loops"]), (0, 1))

    def test_pictures(self):
        """the common file fills in what a file lacks; what nobody has is named, and the draw goes without"""
        raw = effects()
        _n, src, _d, lines = self.record({"obj/made": raw}, [21], common=made.dpd([], textures=[made.texture()]))
        self.assertEqual((len(src.textures), src.frames("made.21")[1][0][0][0], len(lines)), (1, 0, 1))
        _n, src, _d, lines = self.record({"obj/made": raw}, [21])
        self.assertEqual((len(src.textures), src.frames("made.21")[1][0][0][0]), (0, ppprec.NO_TEX))
        self.assertIn("not on the disc: obj/made page %d / 0" % made.TBP, lines[0])

    def test_an_unknown_one_is_left_out_with_a_line(self):
        odd = made.dpd([made.effect(made.STEP, [made.sprite()]), made.effect(made.STEP, [made.program([(250, [made.only(0)], (0x40, 0))])])],
                       shapes=[made.shape(0, [(1, -1, (1, 1, 1, 1), 0x48)])])
        n, src, _d, lines = self.record({"obj/made": made.pax(odd, rows=((7, 0), (8, 1)), elements=((7, 21), (8, 22)))}, [21, 22, 23])
        self.assertEqual((n, list(src.effects)), (1, ["made.21"]))
        self.assertEqual(sum("left out" in ln for ln in lines), 2)
        with self.assertRaises(ValueError):
            self.record({}, [21])


class KeepList(unittest.TestCase):
    """what a PS2-disc build plays = what the PC build records (steps/fxrec.py), from the disc's own files"""

    def setUp(self):
        steps = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(ppprec.__file__))), "sorabuild", "steps")
        with mock.patch.object(sys, "path", [steps] + sys.path):
            import fxrec
        self.fxrec, got = fxrec, []
        with tempfile.TemporaryDirectory() as t:
            fxrec.run_ps2("KH2", t, log=lambda s: None, record=lambda kh2, b, j, files, keep, log: got.append((files, keep)))
        (self.files, self.keep), = got

    def test_every_file_is_on_the_list(self):
        """each file's name below <package>/original, and the list unpack.py reads has it (as <name>.a.fm on the disc)"""
        with open(os.path.join(self.fxrec.HERE, "..", "kit", "kh2_files_ps2.json"), encoding="utf-8") as f:
            have = {r[0].split("/original/", 1)[1] for r in json.load(f)["files"]}
        self.assertEqual(set(self.files), set(self.keep["elements"]))
        self.assertLessEqual({self.files[p] for p in self.keep["elements"]}, have)

    def test_roxas(self):
        if "bex390" not in self.keep["elements"]:
            self.skipTest("fxrec.py keeps none of his yet (plan 5 Task 3)")
        k = self.fxrec.KEEP
        self.assertEqual([self.files[p] for p in ("bex390", "rxkbl", "rxkbd")],
                         ["obj/B_EX390.a.us", "obj/W_EX010_ROXAS_LIGHT.a.us", "obj/W_EX010_ROXAS_DARK.a.us"])
        self.assertEqual([self.keep["elements"][p] for p in ("bex390", "rxkbl", "rxkbd")],
                         [k["B_EX390.a.us"], k["W_EX010_ROXAS_LIGHT.a.us"], k["W_EX010_ROXAS_DARK.a.us"]])
        self.assertEqual({18, 40, 64, 65, 83} & set(self.keep["elements"]["bex390"]), {18, 40, 64, 65, 83}, "his hits'")


class Draws(unittest.TestCase):
    def frame(self, *texs):
        return [((t, 0x17, 1, 1, 1, 5, 2), np.zeros((3, 14))) for t in texs]

    def test_no_picture_takes_the_page_before(self):
        a, b = made.TEX0, made.TEX0 + 1
        ka, kb = ppp.tex_key(a), ppp.tex_key(b)
        self.assertEqual(ppprec.last_page(self.frame(a, None, b, None), None, False), ([ka, ka, kb, kb], kb))
        self.assertEqual(ppprec.last_page(self.frame(None, a), kb, False), ([kb, ka], ka))
        self.assertEqual(ppprec.last_page(self.frame(None, a), None, False), ([ka, ka], ka))
        self.assertEqual(ppprec.last_page(self.frame(None, a, None), kb, True), ([None, ka, ka], ka))

    def test_what_stays_out(self):
        f = self.frame(made.TEX0) + [((made.TEX0, 0x17, 1 | ppp.LEFT_OUT, 1, 1, 5, 2), np.zeros((3, 14))), ((None, 0x17, 1, 1, 1, 5, 2), np.zeros((0, 14)))]
        raw = ppprec.frame_bytes(f, [0, 0, None], ppprec.NO_TEX)
        self.assertEqual((raw[:4], len(raw)), (b"\1\0\0\0", 4 + fxdata.BATCH.size + 3 * fxdata.VERT.size))

    def test_over_everything(self):
        """the depth word as the PC recording has it: 8 = ALWAYS for a draw with ppp.OVER"""
        raw = ppprec.frame_bytes([((None, 0x17, 1 | f, 1, 1, 5, 2), np.zeros((3, 14))) for f in (0, ppp.OVER)], [None, None], ppprec.NO_TEX)
        at = [fxdata.BATCH.unpack_from(raw, 4 + k * (fxdata.BATCH.size + 3 * fxdata.VERT.size)) for k in (0, 1)]
        self.assertEqual([(b[2], b[9]) for b in at], [(1, 0), (1, 8)])

    def test_upright(self):
        axes = (1, 0, 0, 0, 2, 0, 0, 0, 3)
        raw = ppprec.frame_bytes([((None, 0x17, 5, 1, 1, 5, 2, axes), np.zeros((3, 14)))], [None], ppprec.SCREEN_TEX)
        b = fxdata.BATCH.unpack_from(raw, 4)
        self.assertEqual((b[0], b[2], b[33:42]), (ppprec.SCREEN_TEX, 5, axes))


if __name__ == "__main__":
    unittest.main()
