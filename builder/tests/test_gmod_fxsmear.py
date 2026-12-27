"""KH2's effect passes that shift the picture behind them (gmod/fxsmear.py). Made-up effect files only: no KH2 bytes."""
import os
import struct
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.normpath(os.path.join(HERE, ".."))]
from gmod import fxsmear, ppp  # noqa: E402
import test_gmod_ppp as t  # noqa: E402
import test_boss_roster as second  # noqa: E402

KH2 = os.environ.get("GMODSORA_KH2") or ""


def disc_key(at, value, speed, accel, radius):
    return struct.pack("<I5f4x", at, value, speed, accel, radius, radius)


def disc(keys, **kw):
    g = t.sprite(**kw)
    g["commands"][-1] = (fxsmear.DISC, keys, (0x90, 0x60))
    return g


class Smear(unittest.TestCase):
    def test_disc_steps_as_kh2_does(self):
        raw = t.one([disc([disc_key(0, 10, -2, 0.5, 40), disc_key(2 * t.STEP, 1, 0, 0, 40)], place=(1, 2, 3), colour=(128, 128, 128, 64))])
        pax = ppp.Pax(raw)
        e = fxsmear.element(pax, 21)
        first = min(e["d"])
        rows = [e["d"][i] for i in sorted(e["d"])][:3]
        self.assertEqual([len(r) for r in rows], [7, 7, 7])
        self.assertEqual([r[5:] for r in rows], [[40.0, 0.5]] * 3)
        # step 1: the key alone; then speed += accel, value += speed; at its time the next key joins
        shifts = [round((r[3] ** 2 + r[4] ** 2) ** 0.5, 3) for r in rows]
        self.assertEqual(shifts, [10, 8.5, 8.5])                # 10; -1.5; -1.0 + 1
        self.assertEqual([round(r[4], 2) for r in rows][0], 10)     # (0, -value, 0), y down = up in the picture
        self.assertEqual(rows[0][:3], [-1, -2, 3])                  # as the packs have it: not tied to its owner
        self.assertGreaterEqual(first, 1)
        self.assertGreaterEqual(e["n"], max(e["d"]))

    def after(self, over=1, tip=0, a=255):
        """PPP 145 on a flat model of radius 100, drawn half as big. over = key byte 0x15, tip = how far one corner leans"""
        g = t.sprite(place=(1, 2, 3), colour=(255, 255, 255, a))
        key = struct.pack("<Ii3f2B2x", 0, 3, 2.0, 0, 0, 1, over)
        g["commands"][1] = (t.SCALE, [t.v3(0, .5, .5, .5)], (0x50, 0))
        g["commands"][-1] = (fxsmear.AFTER, [key], (0x90, 0x60, 0x70))
        pax = ppp.Pax(t.one([g], models=[t.model(3, [(0, 0, 0), (100, 0, 0), (0, 100, tip), (-100, 0, 0)])]))
        return fxsmear.element(pax, 21)

    def test_the_picture_before(self):
        """PPP 145 (EXE) shows the last picture. Key byte 0x15: its shift counts times how far a corner leans to the
        eye, and a flat disc's corners do not lean: the picture stays in its place"""
        e = self.after()
        self.assertEqual((set(e), e["p"][min(e["p"])]), ({"n", "p"}, [-1, -2, 3, 0, 0, 50.0, 1.0]))
        self.assertEqual(self.after(a=51)["p"][1][6], 0.2)              # its alpha counts to 255 here, not to 128

    def test_the_picture_before_shifted_is_not_written(self):
        self.assertIsNone(self.after(over=0))
        self.assertIsNone(self.after(tip=50))

    def test_nothing_of_the_kind(self):
        self.assertIsNone(fxsmear.element(ppp.Pax(t.one([t.sprite()])), 21))
        self.assertIsNone(fxsmear.element(ppp.Pax(t.one([disc([disc_key(0, 10, 0, 0, 40)], colour=(128, 128, 128, 0))])), 21))

    def test_the_hooks_are_put_back(self):
        was = dict(ppp.DRAWN)
        fxsmear.element(ppp.Pax(t.one([disc([disc_key(0, 10, 0, 0, 40)])])), 21)
        self.assertEqual(was, ppp.DRAWN)

    def test_only_a_round_model_is_a_ball(self):
        class M:
            pass
        import numpy as np
        m = M()
        m.verts = np.array([(100, 0, 0), (-100, 0, 0), (0, 100, 0), (0, -100, 0), (0, 0, 100), (0, 0, -100)])
        self.assertAlmostEqual(fxsmear.radius(m), 100)
        m.verts = np.array([(100, 0, 0), (0, 100, 0), (-100, 0, 0), (0, -100, 0)])
        self.assertIsNone(fxsmear.radius(m))                        # a flat ring

    def test_file(self):
        with tempfile.TemporaryDirectory() as d:
            kh2 = os.path.join(d, "kh2")
            p = os.path.join(kh2, "kh2_sixth", "original", "obj")
            os.makedirs(p)
            with open(os.path.join(p, "P_EX100.a.us"), "wb") as f:
                f.write(t.one([disc([disc_key(0, 10, 0, 0, 40)])]))
            with open(os.path.join(p, "B_EX390.a.us"), "wb") as f:
                f.write(b"broken file")
            log = []
            el = fxsmear.build(d, kh2, log.append)
            self.assertEqual(list(el), ["sora.21"])
            self.assertTrue(any("B_EX390" in x and x.startswith("WARNING") for x in log), log)
            path = os.path.join(d, "lua", "kh2sora", "gen", "fxsmear.lua")
            self.assertTrue(os.path.isfile(path))
            self.assertEqual(fxsmear.build(d, None, log.append), {})
            self.assertFalse(os.path.isfile(path))                  # an earlier one does not stay

    def test_every_boss(self):
        """the bosses' files come from the roster (Axel's heat haze is such a pass); a new one needs no line here"""
        with tempfile.TemporaryDirectory() as d, second.second():
            p = os.path.join(d, "kh2", "kh2_fifth", "original", "obj")
            os.makedirs(p)
            for n in ("B_EX390", "B_EX110_LV99", "B_MADE"):
                with open(os.path.join(p, n + ".a.us"), "wb") as f:
                    f.write(t.one([disc([disc_key(0, 10, 0, 0, 40)])]))
            self.assertEqual(list(fxsmear.build(d, os.path.join(d, "kh2"), lambda *_: None)), ["bex390.21", "bex110.21", "bmade.21"])

    @unittest.skipUnless(KH2, "needs GMODSORA_KH2 = a KH2 extract")
    def test_kh2_files(self):
        with tempfile.TemporaryDirectory() as d:
            el = fxsmear.build(d, KH2, lambda *_: None)
        self.assertEqual(sorted(k for k in el if k.startswith(("sora", "bex"))), ["bex110.12", "bex390.1", "bex390.73", "bex390.75", "sora.1", "sora.110", "sora.111"])
        self.assertEqual(el["sora.1"]["b"][1][3:], [159.82, -120.0, 0.25])


if __name__ == "__main__":
    unittest.main()
