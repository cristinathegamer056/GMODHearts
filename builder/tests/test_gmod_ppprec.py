"""The effects of a PS2-disc build (gmod/ppprec.py): made-up effect files only, no KH2 bytes."""
import importlib
import json
import os
import struct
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


def still_ribbon():
    """a file whose element 21 is a ribbon in the world (PPP 241) of an owner who stands still: ages, no way, so no width"""
    k = bytearray(0xA4)
    struct.pack_into("<Ii", k, 0, 0, 0xFFFF)
    k[9], k[0xB], k[0x10], k[0x11], k[0x12], k[0x13], k[0x15] = 1, 8, 1, 1, 2, 1, 1
    struct.pack_into("<f", k, 0xC, 3)
    g = made.sprite(place=(30, 0, 0), extra=[(36, [made.v3(0, 0, 0, 0)], (0x40, 0x30))])
    g["commands"] = g["commands"][:-1] + [(241, [bytes(k)], (0x90, 0x50, 0x60, 0xB0))]
    return made.one([g])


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

    def test_played_with_the_recordings_pictures(self):
        """own(): a trail loses its ages in a recording; our player's frames of the same element, on the pictures the recording numbered"""
        raw = effects(textures=[made.texture()])
        _n, src, _doc, _l = self.record({"obj/made": raw}, [21, 22], {"made.22": [6]})
        pax = ppp.Pax(raw)

        class Rec:   # the PC's: another number for the picture, every age lost, one place a little off
            effects = src.effects

            @staticmethod
            def frames(name, drop=False):
                out = [[((b[0] + 7,) + b[1:], [(v[0] + 0.01,) + v[1:8] + (0,) + v[9:] for v in vs]) for b, vs in f] for f in src.frames(name)]
                return out
        for name, ident, tail in (("made.21", 21, None), ("made.22~6", 22, 6)):
            keep = src.frames(name)
            got = fxdata.Phf2.__new__(fxdata.Phf2)
            got.raw, got.effects, got.same, got.own = b"", {name: src.effects[name]}, {}, {name: ppprec.own(Rec, name, pax, ident, tail)}
            self.assertEqual(got.frames(name), [[((b[0] + 7,) + b[1:], vs) for b, vs in f] for f in keep], name)
            self.assertEqual(got.clamps(name), {(7, (True, True))})

        class Cut(Rec):   # the recorder cut a draw in two: the same corners, the same picture
            second = 0

            @classmethod
            def frames(cls, name):
                return [[p for b, vs in f for p in ((b, vs[:3]), ((b[0] + cls.second,) + b[1:], vs[3:]))] for f in Rec.frames(name)]
        self.assertEqual(ppprec.own(Cut, "made.21", pax, 21), ppprec.own(Rec, "made.21", pax, 21))
        with mock.patch.object(Cut, "second", 1), self.assertRaisesRegex(ValueError, "made.21: frame 1: .* another picture"):
            ppprec.own(Cut, "made.21", pax, 21)

        class Other(Rec):   # not the same file: a batch has fewer corners
            @staticmethod
            def frames(name):
                return [[(b, vs[:3]) for b, vs in f] for f in src.frames(name)]
        with self.assertRaisesRegex(ValueError, "made.21: frame 1"):
            ppprec.own(Other, "made.21", pax, 21)

        class Short(Rec):
            @staticmethod
            def frames(name):
                return src.frames(name)[:-1]
        with self.assertRaisesRegex(ValueError, "made.21: .* frames"):
            ppprec.own(Short, "made.21", pax, 21)

    def test_the_comparison_counts_lost_ages(self):
        """tools/ppp_compare.py: a trail that stays behind for us and "goes with him" in the recording is no silent PASS"""
        tools = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
        if not os.path.isfile(os.path.join(tools, "ppp_compare.py")):
            self.skipTest("not in the public copy")
        with mock.patch.object(sys, "path", [tools] + sys.path):
            c = importlib.import_module("ppp_compare")   # (not in the public copy)
        raw = effects(textures=[made.texture()])
        _n, src, _doc, _l = self.record({"obj/made": raw}, [21])
        pax, frame = ppp.Pax(raw), ppp.Player.frame

        def aged(player):   # our player: every corner hangs where its owner was 3 frames ago
            f = frame(player)
            for _s, rows in f or []:
                rows[:, 8] = 3
            return f
        with mock.patch.dict(c.G, rec=src, pax={"obj/made": pax}), mock.patch.object(c, "trails", lambda _fx: True):
            job = ("made.21", "obj/made", 21, None, 0)
            got = c.one(job)
            self.assertEqual(got[1], "PASS", got)
            with mock.patch.object(ppp.Player, "frame", aged):
                _n, verdict, d = c.one(job)
        n = sum(len(vs) for f in src.frames("made.21") for _b, vs in f)
        self.assertEqual((verdict, d["text"].split(":")[0]), ("AGES", "%d of %d corners" % (n, n)))

    def test_a_still_ribbon_keeps_its_width(self):
        """a disc recording too, and a PC recording's repair (fxtrail.ours): Player.widths. In the file's own play it has none (the thrown Keyblades' 12)"""
        from gmod import fxtrail
        raw = still_ribbon()
        _n, src, _doc, _l = self.record({"obj/made": raw}, [21])
        wide = lambda src: max(abs(c) for f in src.frames("made.21") for _b, vs in f for v in vs for c in v[3:6])   # noqa: E731
        ages = lambda src: max(v[8] for f in src.frames("made.21") for _b, vs in f for v in vs)   # noqa: E731
        self.assertEqual((round(wide(src), 3), ages(src) > 0), (3, True))
        pax, n = ppp.Pax(raw), src.effects["made.21"][1]
        still, _n, _r, _c = ppprec.one(pax, {}, 21)
        want = [[(b, np.array(rows)) for b, rows in f] for f in fxtrail.frames_of(still, n, {})]
        self.assertEqual(max(float(np.abs(rows["o"]).max()) for f in want for _b, rows in f), 0, "as KH2 has it")
        for f in want:
            for _b, rows in f:
                rows["age"] = 0       # as the PC's recorder writes it
        src.own["made.21"] = fxtrail.ours("made.21", want, pax, 21)
        self.assertEqual((round(wide(src), 3), ages(src) > 0), (3, True))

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


class Whole(unittest.TestCase):
    """an element of a boss's row `whole`: a ribbon of the kind the recorder cannot place, drawn by our player in both builds"""

    def setUp(self):
        self.raw = made.Play().ribbon(_09=2, _11=1)
        self.pax = ppp.Pax(self.raw)

    def drawn(self, body, n):
        from gmod import fxtrail
        return [(b[0], b[2], len(rows), int(fxtrail.rows_of(rows)[:, 8].max())) for f in fxtrail.frames_of(body, n, {}) for b, rows in f]

    def test_only_when_asked(self):
        for whole, want in ((False, []), (True, [(ppprec.NO_TEX, 9, 12, 4)])):
            body, n, _raw, _cut = ppprec.one(self.pax, {}, 21, whole=whole)
            self.assertEqual(self.drawn(body, n)[:1], want)

    def test_on_the_recordings_picture(self):
        """a PC recording holds a scrap of it or nothing: the scrap tells the picture's number"""
        class Src:
            def __init__(self, frames):
                self.f = frames

            def frames(self, name):
                return self.f
        n = ppprec.one(self.pax, {}, 21)[1]
        with mock.patch.object(ppp.Player, "frame", self.pictured(ppp.Player.frame)):
            scrap = [[]] * (n - 1) + [[((42,) + (0,) * 43, [(0,) * 14] * 3)]]
            self.assertEqual({d[0] for d in self.drawn(ppprec.whole(Src(scrap), "made.21", self.pax, 21), n)}, {42})
            for bad, why in (([[]] * n, "no picture"), (scrap[1:], "frames")):
                with self.assertRaisesRegex(ValueError, why):
                    ppprec.whole(Src(bad), "made.21", self.pax, 21)

    def test_two_pictures_are_refused(self):
        """our player uses two: the scrap's one number would go to both"""
        n = ppprec.one(self.pax, {}, 21)[1]
        src = mock.Mock(frames=lambda _n: [[]] * (n - 1) + [[((42,) + (0,) * 43, [(0,) * 14] * 3)]])
        with mock.patch.object(ppp.Player, "frame", self.pictured(ppp.Player.frame, made.TEX0 + 1)), self.assertRaisesRegex(ValueError, "2 pictures of its own"):
            ppprec.whole(src, "made.21", self.pax, 21)

    @staticmethod
    def pictured(play, *more):
        """every draw on the made-up page; more: drawn once more on each of these"""
        def frame(pl):
            f = play(pl)
            return f and [((t,) + tuple(s[1:]), rows) for t in (made.TEX0, *more) for s, rows in f]
        return frame

    def test_the_rows_name_them(self):
        from boss import roster
        self.assertEqual({b: r.whole for b, r in roster.BOSSES.items() if r.whole}, {"sephiroth": (44,)})
        self.assertEqual(roster.SORA_WHOLE, {"obj/P_EX100_HTLF.a.us": (17,)})
        self.assertEqual([roster.whole(rel) for rel in ("obj/N_HB630.a.us", "obj/B_EX390.a.us", "obj/P_EX100.a.us", "obj/P_EX100_HTLF.a.us")], [(44,), (), (), (17,)])

    def test_the_convert_plays_them(self):
        """a recorded element of any file with such a row, a boss's or Sora's; one that cannot be is said and keeps the recording's"""
        from boss import roster
        src, lines, asked = mock.Mock(effects=dict.fromkeys(["made.21", "made.21~6", "made.22", "bad.21", "gone.21"]), own={}), [], []

        def whole(_src, name, _pax, ident, tail=None):
            asked.append((name, ident, tail))
            if name.startswith("bad"):
                raise ValueError("2 pictures")
            return "ours"
        rows = {n: {"file": "obj/" + n.split(".")[0]} for n in src.effects}
        with mock.patch.object(roster, "whole", lambda rel: (21,)), mock.patch.object(ppprec, "whole", whole), \
                mock.patch.object(fxdata, "in_extract", lambda _kh2, rel: None if rel == "obj/gone" else self.raw):
            fxdata.play_whole(src, "kh2", rows, lines.append)
        self.assertEqual(asked, [("made.21", 21, None), ("made.21~6", 21, 6), ("bad.21", 21, None)])
        self.assertEqual(src.own, {"made.21": "ours", "made.21~6": "ours"})
        self.assertEqual([(s.startswith("WARNING fx: "), n in s) for s, n in zip(lines, ("bad.21", "gone.21"))], [(True, True)] * 2)
        self.assertEqual(len(lines), 2)

    def test_a_disc_build_asks_the_rows(self):
        from boss import roster
        with tempfile.TemporaryDirectory() as t, mock.patch.object(roster, "whole", lambda rel: (21,) if rel == "obj/made" else ()):
            for rel, raw in (("obj/made", self.raw), ("obj/other", self.raw), (ppprec.COMMON, made.dpd([]))):
                p = os.path.join(t, "kh2_first", "original", *rel.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(raw)
            b = os.path.join(t, "a.bin")
            ppprec.record(t, b, b + ".json", {"made": "obj/made", "other": "obj/other"}, {"elements": {"made": [21], "other": [21]}, "tails": {}}, jobs=1, log=lambda s: None)
            src = fxdata.Phf2(b)
            self.assertEqual([any(src.frames(n)) for n in ("made.21", "other.21")], [True, False])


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
