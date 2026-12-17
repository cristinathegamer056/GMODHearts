"""Per-Keyblade sound banks (keyblades task 5). Synthetic wavs only."""
import os
import sys
import tempfile
import types
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from gmod import adpcm, kbsounds, soundfiles  # noqa: E402

KK = "se/se500.win32.scd#%d"


def table(have):
    """{key: row} as kh2_sounds.kh.json: have = {bank: {n: volume}}"""
    return {f"se/se{b}.win32.scd#{n}": {"file": f"se/se{b}/{n:03d}.wav", "rate": 48000, "channels": 2, "volume": v}
            for b, ns in have.items() for n, v in ns.items()}


class Plan(unittest.TestCase):
    def test_cues(self):
        files = [{KK % 10: {}, KK % 35: {}, "se/se705.win32.scd#16": {}}, {KK % 35: {}, KK % 52: {}}]
        self.assertEqual(kbsounds.cues(files), [10, 35, 52])

    def test_plan_skips_missing(self):
        p = kbsounds.plan([10, 35], {"00": 500, "10": 501, "r0": 527}, table({500: {10: 1.0, 35: 1.0}, 501: {35: 0.5}, 527: {10: 0.8, 35: 1.0}}))
        self.assertEqual(p, {501: {35: (["sounds/se/se501/035.wav"], 0.5)},
                             527: {10: (["sounds/se/se527/010.wav"], 0.8), 35: (["sounds/se/se527/035.wav"], 1.0)}})

    def test_plan_takes_ps2(self):
        t = table({501: {10: 0.5}})
        t["se/se501.win32.scd#10"]["variants"] = ["se/se501/010_v1.wav", "se/se501/010_v2.wav"]
        p = kbsounds.plan([10], {"10": 501}, t, baked_vol=True)
        self.assertEqual(p, {501: {10: ([f"sounds/se/se501/010{v}.wav" for v in ("", "_v1", "_v2")], 1.0)}})

    def test_plan_no_bank_500(self):
        self.assertEqual(kbsounds.plan([10], {"00": 500, "30": 500}, table({500: {10: 1.0}})), {})


class Write(unittest.TestCase):
    def test_write(self):
        with tempfile.TemporaryDirectory() as d:
            t = np.arange(4800)[:, None] / 48000
            x = np.repeat(0.5 * np.sin(2 * np.pi * 440 * t), 2, axis=1).astype(np.float32)
            soundfiles.write_wav(os.path.join(d, "sounds", "se", "se501", "010.wav"), x, 48000)
            out = os.path.join(d, "kb")
            rows, size = kbsounds.write_banks({501: {10: (["sounds/se/se501/010.wav"], 0.5)}}, d, out)
            with open(os.path.join(out, "se501", "10.wav"), "rb") as f:
                b = f.read()
            y, rate = adpcm.decode(b)
            self.assertEqual((rate, y.shape, size), (44100, (4410, 1), len(b)))
            self.assertEqual(rows, {"501": {10: {"file": "kh2sora/kb/se501/10.wav", "vol": 0.5, "dur": 0.1}}})
            want = soundfiles.resample(x.mean(axis=1, keepdims=True), 48000)
            self.assertLess(float(np.abs(y / 32768.0 - want).max()), 0.02)

    def clip(self, d, name, ch=2, n=4800):
        t = np.arange(n)[:, None] / 48000
        x = np.repeat(0.4 * np.sin(2 * np.pi * 440 * t), ch, axis=1).astype(np.float32)
        soundfiles.write_wav(os.path.join(d, "se501", name), x, 48000)

    def test_takes_stereo(self):
        with tempfile.TemporaryDirectory() as d:
            self.clip(d, "a.wav"); self.clip(d, "b.wav", n=9600); self.clip(d, "c.wav", ch=1)
            pl = {501: {10: (["se501/a.wav", "se501/b.wav"], 1.0), 12: (["se501/c.wav"], 1.0)}}
            rows, _ = kbsounds.write_banks(pl, d, os.path.join(d, "o"), True)
            self.assertEqual(rows["501"], {10: {"file": ")kh2sora/kb/se501/10.wav", "vol": 1.0, "dur": 0.2,
                                               "variants": [")kh2sora/kb/se501/10_v1.wav"]},
                                          12: {"file": "kh2sora/kb/se501/12.wav", "vol": 1.0, "dur": 0.1}})
            with open(os.path.join(d, "o", "se501", "10_v1.wav"), "rb") as f:
                self.assertEqual(adpcm.decode(f.read())[0].shape, (8820, 2))

    def test_bad_clips_left_out(self):
        with tempfile.TemporaryDirectory() as d:
            self.clip(d, "a.wav"); self.clip(d, "none.wav", n=0)
            with open(os.path.join(d, "se501", "bad.wav"), "wb") as f:
                f.write(b"RIFFxxxx")
            pl = {501: {1: (["se501/bad.wav"], 1.0), 2: (["se501/gone.wav"], 1.0), 3: (["se501/none.wav"], 1.0),
                        4: (["se501/a.wav", "se501/bad.wav", "se501/a.wav"], 1.0)}, 502: {1: (["se501/gone.wav"], 1.0)}}
            said = []
            rows, _ = kbsounds.write_banks(pl, d, os.path.join(d, "o"), log=said.append)
            self.assertEqual({b: sorted(r) for b, r in rows.items()}, {"501": [4]})
            self.assertEqual(rows["501"][4]["variants"], ["kh2sora/kb/se501/4_v2.wav"])
            self.assertEqual(len(said), 5)
            self.assertEqual(os.listdir(os.path.join(d, "o")), ["se501"])

    def test_no_kb_sounds_switch(self):
        with tempfile.TemporaryDirectory() as d:
            gen = os.path.join(d, "gen")
            stale = os.path.join(d, "sound", "kh2sora", "kb", "se501", "10.wav")
            os.makedirs(gen)
            os.makedirs(os.path.dirname(stale))
            for p in (stale, os.path.join(gen, "kbsounds.lua")):
                open(p, "w").close()
            args = types.SimpleNamespace(no_kb_sounds=True, bake=d, out=d)
            said = []
            kbsounds.build(args, [{"set": "10", "bank": 501}], gen, said.append)
            self.assertFalse(os.path.exists(os.path.join(gen, "kbsounds.lua")))
            self.assertFalse(os.path.exists(os.path.join(d, "sound", "kh2sora", "kb")))
            self.assertEqual(len(said), 1)

    def test_flag(self):
        from gmod import compile as c
        a = c.arg_parser().parse_args(["--bake", "b", "--game", "g", "--out", "o"])
        self.assertFalse(a.no_kb_sounds)
        self.assertTrue(c.arg_parser().parse_args(["--bake", "b", "--game", "g", "--out", "o", "--no-kb-sounds"]).no_kb_sounds)


if __name__ == "__main__":
    unittest.main()
