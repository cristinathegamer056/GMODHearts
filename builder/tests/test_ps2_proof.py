"""Plan Task 12: the proof comparison tool (builder/ps2/proof.py). Synthetic signals only (chirps, sines, noise,
made-up recipes); no KH2 data, renders or recordings.

  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_ps2_proof.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.dirname(HERE)
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
from ps2 import proof, render  # noqa: E402

R = 48000


def chirp(ms, rate=R, f0=200.0, f1=4000.0, amp=0.5, full_ms=None):
    """a linear chirp f0 -> f1 over full_ms (default ms), cut at ms; a short fade-in so the onset is sample-exact"""
    full = (full_ms or ms) / 1000.0
    t = np.arange(int(round(ms * rate / 1000.0))) / rate
    x = amp * np.sin(2 * np.pi * (f0 * t + (f1 - f0) * t * t / (2 * full)))
    x[:16] = np.where(np.abs(x[:16]) < 0.01, 0.01, x[:16])   # first sample above -50 dBFS: no ambiguous onset
    return x


def sil(ms, rate=R):
    return np.zeros(int(round(ms * rate / 1000.0)))


def to16(x):
    return np.clip(np.round(np.asarray(x) * 32767), -32768, 32767).astype(np.int16)


class Wavs:
    def __init__(self):
        self.dir = tempfile.mkdtemp()

    def put(self, name, x, rate=R, stereo=True, loop=None):
        p = os.path.join(self.dir, name)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        pcm = to16(x)
        if stereo:
            pcm = np.stack([pcm, pcm], axis=1)
        render.write_wav(p, pcm, rate=rate, loop=loop)
        return p

    def close(self):
        shutil.rmtree(self.dir, ignore_errors=True)


class SignalTests(unittest.TestCase):
    def setUp(self):
        self.w = Wavs()

    def tearDown(self):
        self.w.close()

    def test_onset_len(self):
        x = np.concatenate([sil(20), chirp(100), sil(30)])
        s, e = proof.onset_len(x, R)
        self.assertEqual(s, 960)
        self.assertLessEqual(abs(e - (960 + 4800)), 2)
        self.assertEqual(proof.onset_len(sil(10), R), (0, 0))
        quiet = np.full(100, 10 ** (-55 / 20.0))                 # below -50 dBFS: silence
        self.assertEqual(proof.onset_len(quiet, R), (0, 0))

    def test_align_lag(self):
        a = chirp(100)
        b = np.concatenate([sil(7), a])
        self.assertEqual(proof.align(a, b), 336)                 # b[n + lag] = a[n]
        self.assertEqual(proof.align(b, a), -336)
        self.assertLessEqual(abs(proof.align(a, np.concatenate([sil(600), a]), max_lag_s=0.5)), 24000)  # bounded

    def test_shifted_copy_passes(self):
        c = chirp(300)
        ren = self.w.put("r.wav", np.concatenate([c, sil(10)]))
        rec = self.w.put("x.wav", np.concatenate([sil(20), sil(7), c, sil(200)]))
        r = proof.compare(ren, rec)
        self.assertTrue(r["ok"], r)
        self.assertGreater(r["corr"], 0.99)
        self.assertLessEqual(abs(r["d_len_ms"]), 1.0)
        self.assertLess(abs(r["rms_db_diff"]), 0.1)
        self.assertFalse(r["rms_flag"])
        self.assertFalse(r["random"])
        self.assertFalse(r["loop"])
        for k in ("len_ms_render", "len_ms_rec", "d_len_ms", "corr", "rms_db_diff", "ok"):
            self.assertIn(k, r)

    def test_other_signal_fails(self):
        rng = np.random.default_rng(1)
        ren = self.w.put("r.wav", chirp(300))
        rec = self.w.put("x.wav", 0.3 * rng.uniform(-1, 1, 14400))
        r = proof.compare(ren, rec)
        self.assertLess(r["corr"], 0.95)
        self.assertFalse(r["ok"])

    def test_shape_same_sound_other_phase(self):
        # plan Task 13: two noise bursts with the same envelope and spectrum but independent phase: waveform corr
        # near 0, envelope corr and band levels close (the diagnostic decision 0005 uses for a phase-only difference)
        rng = np.random.default_rng(3)
        env = np.concatenate([np.linspace(0, 1, 2400), np.linspace(1, 0.1, 12000)])
        a = 0.4 * env * rng.uniform(-1, 1, len(env))
        b = 0.4 * env * rng.uniform(-1, 1, len(env))
        r = proof.compare(self.w.put("a.wav", a), self.w.put("b.wav", b))
        self.assertLess(r["corr"], 0.3)
        self.assertGreater(r["env_corr"], 0.95)
        self.assertLess(r["band_db_max"], 1.5)
        q = proof.compare(self.w.put("c.wav", chirp(300)), self.w.put("d.wav", 0.5 * rng.uniform(-1, 1, 14400)))
        self.assertGreater(q["band_db_max"], 6.0)                     # a chirp vs white noise: other spectrum
        self.assertIn("env_corr", q["takes"][0])

    def test_length_off_by_15ms_fails(self):
        ren = self.w.put("r.wav", chirp(300, full_ms=400))
        rec = self.w.put("x.wav", chirp(315, full_ms=400))
        r = proof.compare(ren, rec)
        self.assertGreater(r["corr"], 0.99)                       # same waveform over the overlap
        self.assertAlmostEqual(r["d_len_ms"], 15.0, delta=0.5)
        self.assertFalse(r["ok"])

    def test_rate_mismatch_raises(self):
        ren = self.w.put("r.wav", chirp(100))
        rec = self.w.put("x.wav", chirp(100, rate=44100), rate=44100)
        with self.assertRaises(ValueError):
            proof.compare(ren, rec)

    def test_voice_resampled(self):
        t22 = np.arange(11025) / 22050.0
        t48 = np.arange(24000) / 48000.0
        ren = self.w.put("v.wav", 0.4 * np.sin(2 * np.pi * 440 * t22), rate=22050, stereo=False)
        rec = self.w.put("x.wav", np.concatenate([0.4 * np.sin(2 * np.pi * 440 * t48), sil(50)]))
        r = proof.compare(ren, rec)
        self.assertTrue(r["ok"], r)
        self.assertLess(abs(r["rms_db_diff"]), 0.2)

    def test_voice_compared_at_the_spu2_play_rate(self):
        # plan Task 13: a 22050 Hz clip is compared as the SPU2 plays it, at 22042.97 Hz (pitch 0x759 truncated)
        self.assertAlmostEqual(proof.play_rate(22050), 0x759 * 48000 / 4096.0)
        self.assertEqual(proof.play_rate(48000), 48000.0)
        rng = np.random.default_rng(5)
        clip = np.convolve(rng.uniform(-0.4, 0.4, 22050), np.ones(3) / 3, "same")      # 1 s of noise at 22050 Hz
        played = proof.resample(clip, proof.play_rate(22050), R)
        ren = self.w.put("vn.wav", clip, rate=22050, stereo=False)
        rec = self.w.put("xn.wav", np.concatenate([played, sil(50)]))
        r = proof.compare(ren, rec)
        self.assertGreater(r["corr"], 0.99, r)
        self.assertTrue(r["ok"])

    def test_resample_length(self):
        self.assertEqual(len(proof.resample(np.zeros(11025), 22050, 48000)), 24000)
        self.assertEqual(len(proof.resample(np.zeros(100), 48000, 48000)), 100)

    def test_rms_flag(self):
        c = chirp(200)
        r = proof.compare(self.w.put("r.wav", c), self.w.put("x.wav", c * 0.8))   # -1.94 dB
        self.assertTrue(r["ok"], r)                               # loudness is not part of ok
        self.assertAlmostEqual(r["rms_db_diff"], 1.94, delta=0.05)
        self.assertTrue(r["rms_flag"])

    def test_loop_compares_one_pass(self):
        # the render is [0, loop_end) with a smpl loop; the recording keeps going (three passes)
        c = chirp(100)
        ren = self.w.put("r.wav", c, loop=(1200, len(c)))
        rec = self.w.put("x.wav", np.concatenate([sil(5), c, c[1200:], c[1200:]]))
        r = proof.compare(ren, rec)
        self.assertTrue(r["loop"])
        self.assertTrue(r["ok"], r)
        self.assertAlmostEqual(r["len_ms_rec"], r["len_ms_render"], delta=0.05)
        short = self.w.put("s.wav", c[:4000])                    # a recording shorter than one pass fails
        self.assertFalse(proof.compare(ren, short)["ok"])

    def test_random_best_take(self):
        a, b, c = chirp(200, f0=300), chirp(200, f0=900), chirp(200, f0=1500)
        t0 = self.w.put("s/001.wav", a)
        t1 = self.w.put("s/001_v1.wav", b)
        t2 = self.w.put("s/001_v2.wav", c)
        rec = self.w.put("x.wav", np.concatenate([sil(3), b]))
        r = proof.compare(t0, rec, variants=[t1, t2])
        self.assertTrue(r["random"])
        self.assertEqual(r["take"], 1)
        self.assertTrue(r["ok"], r)
        self.assertEqual([t["take"] for t in r["takes"]], [0, 1, 2])
        self.assertEqual([t["ok"] for t in r["takes"]], [False, True, False])
        none = proof.compare(t0, self.w.put("y.wav", chirp(200, f0=2500)), variants=[t1, t2])
        self.assertFalse(none["ok"])
        self.assertEqual(len(none["takes"]), 3)

    def test_resample_non_periodic(self):
        # a voice that does not end where it starts (a decaying 440 Hz tone, cut mid-cycle) at 22050 and 44100 Hz
        for src in (22050, 44100):
            n = int(0.25 * src) + 37
            t = np.arange(n) / float(src)
            x = 0.5 * np.exp(-6 * t) * np.sin(2 * np.pi * 440 * t)
            y = proof.resample(x, src, R)
            self.assertEqual(len(y), int(round(n * R / float(src))), src)
            t48 = np.arange(len(y)) / float(R)
            ref = 0.5 * np.exp(-6 * t48) * np.sin(2 * np.pi * 440 * t48)
            mid = slice(len(y) // 10, len(y) * 9 // 10)          # the FFT wrap only touches the ends
            self.assertLess(np.max(np.abs(y[mid] - ref[mid])), 0.01, src)
            ren = self.w.put("v%d.wav" % src, x, rate=src, stereo=False)
            rec = self.w.put("x%d.wav" % src, np.concatenate([sil(3), ref, sil(40)]))
            r = proof.compare(ren, rec)
            self.assertTrue(r["ok"], (src, r))
            self.assertLess(abs(r["rms_db_diff"]), 0.2, src)

    def test_silent_render_fails(self):
        r = proof.compare(self.w.put("r.wav", sil(100)), self.w.put("x.wav", chirp(100)))
        self.assertFalse(r["ok"])
        self.assertIn("silent render", r["note"])

    def test_short_render(self):
        # a render of a few samples: no crash, a short render against a long recording fails on length
        r = proof.compare(self.w.put("r.wav", chirp(1)), self.w.put("x.wav", chirp(100)))
        self.assertFalse(r["ok"])
        self.assertGreater(r["d_len_ms"], 10)
        one = self.w.put("o.wav", np.array([0.5]))
        r = proof.compare(one, self.w.put("y.wav", np.concatenate([sil(1), np.array([0.5])])))
        self.assertEqual(r["d_len_ms"], 0.0)

    def test_silent_recording_fails(self):
        r = proof.compare(self.w.put("r.wav", chirp(100)), self.w.put("x.wav", sil(100)))
        self.assertFalse(r["ok"])
        self.assertIn("silent", r["note"])


# ---------------------------------------------------------------------------------------------------------- pick

SE000, SE500, SE501 = "se/se000.win32.scd", "se/se500.win32.scd", "se/se501.win32.scd"
SE535, SE560, SE729, SE999 = "se/se535.win32.scd", "se/se560.win32.scd", "se/se729.win32.scd", "se/se999.win32.scd"
SORA, DON, GOOF = ("voice/us/battle/hb0_%s.win32.scd" % n for n in ("sora", "donald", "goofy"))


def make_recipe():
    ids = {SE000: [1, 2, 116, 120, 126, 138, 300], SE500: [0, 10, 35, 36], SE501: [3, 35], SE535: [34],
           SE560: [34, 40], SE729: [10, 12] + list(range(16, 31)), SE999: [5, 7, 9],
           SORA: [3, 5], DON: [2], GOOF: [7, 8]}
    sounds = {}
    for rel, xs in ids.items():
        for i in xs:
            stem = rel.split("/")[-1].split(".")[0]
            kind = "voice" if rel.startswith("voice") else "se"
            sounds["%s#%d" % (rel, i)] = {"file": "%s/%s/%03d.wav" % (kind, stem, i), "codec": "ps2seb"}
    eff = {n: {"sounds": [SE000 + "#%d" % i]} for n, i in
           (("fire_1.0", 116), ("blizzard_1.0", 120), ("thunder_1.0", 126), ("reflect_1.0", 138))}
    return {"version": 1, "sounds": sounds, "effects": eff, "actors": {},
            "system": {"cursor": {"sound": SE000 + "#1"}, "decide": {"sound": SE000 + "#2"}}}


def make_list():
    banks = {rel: {"proven": True, "max_id": 400, "excluded_ids": []} for rel in
             (SE000, SE500, SE501, SE535, SE560, SE999, SORA, DON, GOOF)}
    banks[SE729] = {"proven": True, "max_id": 30, "excluded_ids": [20]}   # 20 excluded, 30 >= max_id
    banks["se/se409.win32.scd"] = {"proven": False}
    return {"banks": banks}


class PickTests(unittest.TestCase):
    def setUp(self):
        self.w = Wavs()

    def tearDown(self):
        self.w.close()

    def renders(self, recipe, random=(), loops=()):
        """a sounds dir: mined/kh2_sounds.kh.json + kh2_sfx wavs (loops get a smpl chunk)"""
        tab = {}
        for k, v in recipe["sounds"].items():
            tab[k] = {"file": v["file"]}
            if k in random:
                tab[k]["variants"] = [v["file"][:-4] + "_v1.wav"]
            if k in loops:
                self.w.put("kh2_sfx/" + v["file"], chirp(50), loop=(100, 2400))
        p = os.path.join(self.w.dir, "mined", "kh2_sounds.kh.json")
        os.makedirs(os.path.dirname(p))
        with open(p, "w", encoding="utf-8") as f:
            json.dump({"sounds": tab}, f)
        return self.w.dir

    def test_pick_one_per_bank(self):
        rc = make_recipe()
        keys = proof.pick(rc, make_list())
        banks = {k.split("#")[0] for k in rc["sounds"]}
        for b in banks:
            lowest = min((int(k.split("#")[1]) for k in rc["sounds"] if k.startswith(b + "#")))
            self.assertIn("%s#%d" % (b, lowest), keys, b)
        self.assertEqual(len(keys), len(set(keys)))

    def test_pick_se729_and_named(self):
        keys = set(proof.pick(make_recipe(), make_list()))
        want729 = {SE729 + "#%d" % i for i in range(16, 27) if i != 20}
        self.assertLessEqual(want729, keys)
        self.assertNotIn(SE729 + "#20", keys)                  # excluded id
        self.assertNotIn(SE729 + "#30", keys)                  # >= max_id
        self.assertNotIn(SE729 + "#27", keys)                  # outside 16-26, not the bank's lowest
        named = proof.named(make_recipe())
        self.assertEqual(len([k for c, k in named if c != "voice"]), 13)
        self.assertEqual(len({k for c, k in named if c != "voice"}), 13)
        self.assertEqual(len([k for c, k in named if c == "voice"]), 3)
        self.assertEqual({c for c, _ in named},
                         {"swing", "hit", "guard", "magic", "menu", "keyblade", "party", "voice"})
        self.assertLessEqual({k for _, k in named}, keys)
        self.assertIn(("keyblade", SE501 + "#35"), named)
        self.assertIn(("guard", SE000 + "#138"), named)          # project decision: Reflect and the weapon clank
        self.assertIn(("guard", SE500 + "#10"), named)

    def test_pick_named_missing_raises(self):
        rc = make_recipe()
        del rc["sounds"][SE535 + "#34"]
        with self.assertRaises(ValueError):
            proof.pick(rc, make_list())

    def test_pick_proof_only_key(self):
        # project decision: se500#10 (the weapon clank) is picked even when the GMod recipe does not carry it
        rc = make_recipe()
        del rc["sounds"][SE500 + "#10"]
        self.assertIn(SE500 + "#10", proof.pick(rc, make_list()))

    def test_pick_unproven_bank_left_out(self):
        rc = make_recipe()
        rc["sounds"]["se/se409.win32.scd#0"] = {"file": "se/se409/000.wav"}
        self.assertNotIn("se/se409.win32.scd#0", proof.pick(rc, make_list()))

    def test_pick_random_and_loop(self):
        rc = make_recipe()
        rnd = (SE999 + "#7", SE999 + "#9", SE560 + "#40")
        d = self.renders(rc, random=rnd, loops=(SE999 + "#9", SE000 + "#300"))
        keys = proof.pick(rc, make_list(), renders=d)
        self.assertGreaterEqual(len([k for k in keys if k in rnd]), 2)
        self.assertTrue(set(keys) & {SE999 + "#9", SE000 + "#300"})
        with self.assertRaises(ValueError):                     # renders with no random sounds: cannot meet it
            proof.pick(rc, make_list(), renders=self.renders_again(rc))

    def renders_again(self, rc):
        self.w.close()
        self.w = Wavs()
        return self.renders(rc, loops=(SE000 + "#300",))


class CliTests(unittest.TestCase):
    def setUp(self):
        self.w = Wavs()

    def tearDown(self):
        self.w.close()

    def test_rec_name(self):
        self.assertEqual(proof.rec_name(SE500 + "#35"), "se500_035.wav")
        self.assertEqual(proof.rec_name(SORA + "#3"), "hb0_sora_003.wav")

    def test_compare_cli(self):
        a, b = chirp(200, f0=300), chirp(200, f0=1200)
        tab = {SE500 + "#0": {"file": "se/se500/000.wav"},
               SE500 + "#1": {"file": "se/se500/001.wav", "variants": ["se/se500/001_v1.wav"]},
               SE500 + "#2": {"file": "se/se500/002.wav"}}
        self.w.put("ren/kh2_sfx/se/se500/000.wav", a)
        self.w.put("ren/kh2_sfx/se/se500/001.wav", a)
        self.w.put("ren/kh2_sfx/se/se500/001_v1.wav", b)
        self.w.put("ren/kh2_sfx/se/se500/002.wav", a)
        os.makedirs(os.path.join(self.w.dir, "ren", "mined"))
        with open(os.path.join(self.w.dir, "ren", "mined", "kh2_sounds.kh.json"), "w") as f:
            json.dump({"sounds": tab}, f)
        self.w.put("rec/se500_000.wav", np.concatenate([sil(4), a]))
        self.w.put("rec/se500_001.wav", np.concatenate([sil(9), b]))
        lst = os.path.join(self.w.dir, "list.json")

        def run(keys):
            with open(lst, "w") as f:
                json.dump(keys, f)
            out = os.path.join(self.w.dir, "report.md")
            p = subprocess.run([sys.executable, "-I", os.path.join(BUILDER, "ps2", "proof.py"), "compare",
                                "--renders", os.path.join(self.w.dir, "ren"), "--recs", os.path.join(self.w.dir, "rec"),
                                "--list", lst, "--out", out], capture_output=True, text=True)
            with open(out, encoding="utf-8") as f:
                return p, f.read()

        p, rep = run([SE500 + "#0", SE500 + "#1"])
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("random", rep)
        self.assertIn("2 of 2 ok", rep)
        p, rep = run([SE500 + "#0", SE500 + "#2"])               # #2 has no recording: a failure
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn("not recorded", rep)
        self.w.put("rec/se500_002.wav", a, rate=44100)            # a recording at the wrong rate: a FAIL row, no abort
        p, rep = run([SE500 + "#2", SE500 + "#0"])
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn("1 of 2 ok", rep)
        self.assertIn("error:", rep)
        self.assertIn("44100", rep)

    def test_listen_pairs(self):
        # Step 4: pairs + index.md; ours resampled to 48 kHz only when needed, a loop repeated to the recording's length
        c = chirp(100)
        t22 = np.arange(2205) / 22050.0
        ren = {"a": self.w.put("r/a.wav", c), "l": self.w.put("r/l.wav", c, loop=(1200, len(c))),
               "v": self.w.put("r/v.wav", 0.4 * np.sin(2 * np.pi * 440 * t22), rate=22050, stereo=False)}
        recs = os.path.join(self.w.dir, "rec")
        self.w.put("rec/se500_000.wav", c)
        self.w.put("rec/se500_001.wav", np.concatenate([c, c[1200:], c[1200:]]))
        self.w.put("rec/hb0_sora_005.wav", 0.4 * np.sin(2 * np.pi * 440 * np.arange(4800) / 48000.0))
        rows = []
        for k, f in ((SE500 + "#0", "a"), (SE500 + "#1", "l"), (SORA + "#5", "v")):
            rows.append({"key": k, "result": proof.compare(ren[f], os.path.join(recs, proof.rec_name(k))), "why": ""})
        rows.append({"key": SE500 + "#2", "result": None, "why": "not recorded (se500_002.wav missing)"})
        out = os.path.join(self.w.dir, "listen")
        self.assertEqual(proof.listen(rows, recs, out), 4)
        for stem in ("se500_000", "se500_001", "hb0_sora_005"):
            for side in ("pcsx2", "ours"):
                pcm, rate, _ = proof.read_wav(os.path.join(out, "%s__%s.wav" % (stem, side)))
                self.assertEqual(rate, 48000, stem)
        ours_v, _, _ = proof.read_wav(os.path.join(out, "hb0_sora_005__ours.wav"))
        self.assertEqual(len(ours_v), 4800)
        ours_l, _, _ = proof.read_wav(os.path.join(out, "se500_001__ours.wav"))
        self.assertEqual(len(ours_l), len(c) + 2 * (len(c) - 1200))
        self.assertFalse(os.path.exists(os.path.join(out, "se500_002__ours.wav")))
        with open(os.path.join(out, "index.md"), encoding="utf-8") as f:
            idx = f.read()
        self.assertIn("se500_001__pcsx2 / se500_001__ours", idx)
        self.assertIn("FAIL: not recorded", idx)


if __name__ == "__main__":
    unittest.main()
