"""A form's lasting light as a closed round (gmod/fxround.py): made-up effect files only, no KH2 bytes."""
import os
import struct
import sys
import unittest
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np  # noqa: E402
import test_gmod_ppp as made  # noqa: E402
from gmod import fxdata, fxround, ppp, ppprec  # noqa: E402

LIFE = 10       # frames a ball is seen


def balls(every=3, own=False):
    """a loop that has no end: a ball at a place by the dice every `every` steps, each lives 5 steps. own = the source is drawn too, for ever"""
    source = [(172, [struct.pack("<IiiBB2x", 0, 1, 0x40, every, 1)], (0x40, 0x90))]
    if own:
        source = made.sprite()["commands"] + source
    ball = made.sprite(extra=[(75, [struct.pack("<Ii3fB3x", 0, 0x40, 100, 50, 20, 0)], (0xB0,))])["commands"]
    d = made.dpd([made.effect(4 * made.STEP, [made.program(source), made.program(ball, start=made.NEVER, end=5 * made.STEP)], loops=1)],
                 shapes=[made.shape(0, [(10, -1, (128, 128, 128, 128), 0x48)])], textures=[made.texture()])
    return ppp.Pax(made.pax(d))


def places(frame):
    return sorted({tuple(np.round(r[k, :3], 3).tolist()) for s, r in frame or [] for k in range(len(r))})


class Round(unittest.TestCase):
    def test_every_ball_goes_its_whole_way(self):
        """frames 0 to 23 as KH2 plays them; then those born before 24 play on to their end, beside the ones the round begins with: nothing jumps at the turn"""
        pax = balls()
        frames, pushes = fxround.closed(pax, 21, 24)
        whole = ppp.Player(pax.effect(21), element=pax.element(21))
        full = [places(whole.frame()) for _ in range(80)]
        got = [places(f) for f in frames]
        n = len(frames)
        self.assertEqual(got[:24], full[:24])
        self.assertTrue(24 < n <= 24 + LIFE, n)
        first = {}                    # a place -> the frame it is first seen in (the dice give no place twice)
        for k, ps in enumerate(full):
            for p in ps:
                first.setdefault(p, k)
        for k in range(24, n):
            old = [p for p in full[k] if first[p] < 24]
            self.assertEqual(got[k], sorted(old + full[k - 24]), k)
        self.assertEqual([p for p in full[n] if first[p] < 24], [], "at the turn everything in the picture is of the round's own beginning")
        self.assertGreater(len(full[n - 24]), 0)
        self.assertEqual(len(pushes), n)

    def test_what_never_ends_cannot_be_closed(self):
        with self.assertRaisesRegex(ValueError, "never ends"):
            fxround.closed(balls(own=True), 21, 24)
        with self.assertRaisesRegex(ValueError, "beats"):
            fxround.closed(balls(), 21, 20)       # a ball every 6 frames: 20 would change the beat at the turn

    def test_body(self):
        """packed as a recording is, on the recording's pictures; its number of frames goes with it"""
        pax = balls()
        class Rec:      # noqa: E306
            effects = {"made.21": (0, 600, 7, 1)}
            own = {}

            @staticmethod
            def frames(name):
                pl = ppp.Player(pax.effect(21), element=pax.element(21))
                return [[((5,) + tuple(s[1:]), [tuple(v) for v in r]) for s, r in pl.frame()] for _ in range(600)]
        n, push = fxround.take(Rec, "made.21", pax, 21, 24)
        self.assertEqual(Rec.effects["made.21"], (0, n, 7, 1))
        got = fxdata.Phf2.__new__(fxdata.Phf2)
        got.raw, got.effects, got.same, got.own = b"", Rec.effects, {}, Rec.own
        fr = got.frames("made.21")
        self.assertEqual(len(fr), n)
        self.assertEqual({b[0] for f in fr for b, _vs in f}, {5})
        want = fxround.closed(pax, 21, 24)[0]
        self.assertEqual([sum(len(vs) for _b, vs in f) for f in fr], [sum(len(r) for _s, r in f) for f in want])
        self.assertEqual(len(push), n)


class InTheConvert(unittest.TestCase):
    def test_the_index_says_how_it_goes_round(self):
        """gen/fxdrive.lua forms.<form>.round = {element = frames}; one that cannot be made stays as recorded, a WARNING"""
        import test_gmod_fxdata as t
        for fails in (False, True):
            def take(src, name, pax, ident, frames):
                if fails:
                    raise ValueError("not to be closed")
                src.own[name] = ppprec.pack(list(src._bytes(name, 2)))
                src.effects[name] = (src.effects[name][0], 2) + src.effects[name][2:]
                return 2, [None, None]
            fx = t.form_effects()
            fx["final.100"] = ([fx["final.20"][0][0]] * 200, {"loops": 1, "bone": 16384, "flags": 1})
            bake = t.make_bake(os.path.join(self.tmp(), "bake"), fx)
            t.write_recipe(bake, json_loops={"final.100": 1})
            with mock.patch.object(fxround, "take", take), mock.patch.object(fxdata, "in_extract", lambda kh2, rel: b"x"), mock.patch("gmod.ppp.Pax", lambda raw: "pax"), \
                    mock.patch.object(fxdata.fxpush, "pushes", lambda *a, **k: {}), mock.patch("gmod.fxtrail.repair", lambda *a, **k: None), mock.patch("gmod.fxsmear.build", lambda *a: None), \
                    mock.patch.object(fxdata, "kh2_effect_file", lambda kh2: None):
                _r, gen, msgs = t.run_build(bake, self.tmp(), kh2="kh2")
            index = t.read_index(gen)
            self.assertEqual(index["forms"]["final"].get("round"), None if fails else {"final.100": fxround.ROUND["final.100"]})
            self.assertEqual(len([m for m in msgs if "WARNING" in m and "final.100" in m]), int(fails), msgs)
            e = t.pack_elems(gen, "final")["final.100"]
            self.assertEqual(len(e["frames"]), fxdata.FORM_FRAME_CAP if fails else 2)

    def test_whose_file(self):
        """a recording without its .json: the form's own file by the element's name, not Final's for all"""
        asked = []
        with mock.patch.dict(fxround.ROUND, {"wisdom.100": 180, "valor.1": 60}), mock.patch.object(fxdata, "in_extract", lambda kh2, rel: asked.append(rel)):
            fxdata.round_off(None, "kh2", {"valor.1": {"file": "obj/other"}}, {"final.100": 1, "wisdom.100": 1, "valor.1": 1}, lambda s: None)
        self.assertEqual(asked, ["obj/P_EX100_ULTF.a.us", "obj/P_EX100_MAGF.a.us", "obj/other"])

    def tmp(self):
        import tempfile
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        return t.name


if __name__ == "__main__":
    unittest.main()
