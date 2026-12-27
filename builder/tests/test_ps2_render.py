"""Plan Task 11: the PS2 sound-effect renderer (builder/ps2/render.py) and build_sounds.py --ps2-sfx. Synthetic
fixtures only (ps2fix: op names -> SEB bytes, made-up PS-ADPCM blocks and WDs); no KH2 bytes.

  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_ps2_render.py
"""
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.dirname(HERE)
SB = os.path.join(BUILDER, "sorabuild")
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, HERE)
import ps2fix  # noqa: E402
from ps2 import psvoice, render, seb, wd  # noqa: E402

S = ps2fix.seq
B = ps2fix.adpcm_block
WHERE = "se/se500.win32.scd#0"
FLAT = B(0, 0, 7, [4] * 28)                         # loop start + end + repeat: 16384 forever
SAW = B(0, 0, 7, list(range(8)) * 3 + [8, 10, 12, 14])   # 28-sample period with a large step


def _bytes(p):
    with open(p, "rb") as f:
        return f.read()


def own(block=FLAT):
    return {"own": wd.Wd(ps2fix.make_wd(n_instruments=1, regions=[ps2fix.make_region(0, 0)], samples=block))}


def bank(*tracks, linked=()):
    return seb.SebBank(ps2fix.make_seb([ps2fix.make_sound(list(tracks), linked=linked)], bank=500))


def rend(*tracks, block=FLAT, linked=(), **kw):
    return render.render_sound(bank(*tracks, linked=linked), own(block), 0, WHERE, **kw)


def model_only(test):
    """the driver / SPU2 model alone: no reference-output high-pass, no key-off lead (tested in ReferenceTests)"""
    for name, off in (("HP_A", 1.0), ("KOFF_LEAD", 0)):
        test.addCleanup(setattr, render, name, getattr(render, name))
        setattr(render, name, off)


class ReferenceTests(unittest.TestCase):
    """plan Task 13: what the reference recordings add (DATA measured proof s6)"""

    def test_highpass_is_the_first_order_dc_blocker(self):
        x = np.zeros((3000, 2), dtype=np.int64)
        x[100:] = 10000                                   # a step: y jumps 10000 then decays by HP_A per sample
        y = render._highpass(x)
        self.assertAlmostEqual(y[100, 0], 10000.0, places=6)
        self.assertAlmostEqual(y[101, 0], 10000.0 * render.HP_A, places=6)
        self.assertAlmostEqual(y[600, 1], 10000.0 * render.HP_A ** 500, places=4)
        self.assertEqual(y[:100].any(), False)
        ref, prev = np.empty(len(x)), 0.0                 # the plain recursion, across the 256-sample blocks
        for i in range(len(x)):
            prev = (x[i, 0] - (x[i - 1, 0] if i else 0)) + render.HP_A * prev
            ref[i] = prev
        self.assertLess(float(np.abs(y[:, 0] - ref).max()), 1e-6)
        self.assertTrue((render._highpass(x, 1.0) == x).all())

    def test_render_output_is_high_passed(self):
        t = S((0, "program", 0), (0, "key_on_key", 60), (40, "end"))
        r = rend(t)
        self.assertGreater(int(r.pcm[1000:2000].max()), 0)
        self.assertLess(int(np.abs(r.pcm[9000:9600]).max()), int(r.pcm[1000:2000].max()) // 4)   # a flat block decays

    def test_koff_lead(self):
        cmds = [(0, "on", 0, None), (0, "on", 1, None), (200, "pitch", 0, 5), (400, "off", 0, None),
                (200, "off", 1, None), (600, "on", 0, None), (800, "off", 0, None)]
        cmds.sort(key=lambda c: c[0])
        got = render._koff_lead(cmds, 200)
        self.assertIn((200, "off", 0, None), got)          # one driver tick earlier
        self.assertIn((0, "off", 1, None), got)            # not before its own key-on (same sample, after it)
        self.assertLess(got.index((0, "on", 1, None)), got.index((0, "off", 1, None)))
        self.assertIn((600, "off", 0, None), got)          # clamps at the re-key at 600
        self.assertEqual([c[0] for c in got], sorted(c[0] for c in got))
        self.assertEqual(render._koff_lead(cmds, 0), cmds)

    def test_koff_lead_shortens_a_gated_note(self):
        self.addCleanup(setattr, render, "HP_A", render.HP_A)
        render.HP_A = 1.0                                   # the lead alone
        t = S((0, "program", 0), (0, "tie_on"), (0, "release_rate", 0), (0, "key_on_key", 60), (96, "end"))
        r = rend(t)
        self.assertEqual(r.last_off, 48000)                 # the sequencer's own time is unchanged
        self.assertGreater(int(np.abs(r.pcm[47700:47790]).max()), 0)
        self.assertEqual(int(np.abs(r.pcm[47820:48000]).max()), 0)   # released one tick early (release_rate 0)


class RenderTests(unittest.TestCase):
    def setUp(self):
        model_only(self)

    def test_single_note_length(self):
        # tie_on: no gate key-off; `end` at tick 96 = driver tick 240 = 48000 keys off; release_rate 0 (linear,
        # shift 0) ends the release in a few samples: length = 1 s + the release
        r = rend(S((0, "program", 0), (0, "tie_on"), (0, "release_rate", 0), (0, "key_on_key", 60), (96, "end")))
        env = psvoice.Envelope(0x00FF, 0x5FC0)
        env.key_on()
        for _ in range(48000):
            env.step()
        env.key_off()
        rel = 0
        while env.state != "off":
            env.step()
            rel += 1
        self.assertFalse(r.loops)
        self.assertEqual(r.pcm.dtype, np.int16)
        self.assertEqual(r.pcm.shape[1], 2)
        self.assertLessEqual(abs(len(r.pcm) - (48000 + rel)), 1)
        self.assertGreater(int(np.abs(r.pcm).max()), 0)
        self.assertEqual(r.last_off, 48000)

    def test_two_tracks_mix(self):
        t = S((0, "program", 0), (0, "key_on_key", 60), (20, "end"))
        one, two = rend(t), rend(t, t)
        p1, p2 = int(one.pcm[2000:4000].max()), int(two.pcm[2000:4000].max())
        self.assertGreater(p1, 0)
        self.assertEqual(p2, min(0x7FFF, 2 * p1))
        four = rend(t, t, t, t)
        self.assertEqual(int(four.pcm.max()), 0x7FFF)       # clamped, not wrapped
        self.assertGreater(int(four.pcm[2000:4000].min()), 0)

    def test_loop_renders_one_pass(self):
        t = S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (4, "key_off_prev"), (4, "jump"))
        r = rend(t)
        sq = seb.Sequencer(seb.parse(bank(t).raw(0), WHERE), WHERE, wds=own())
        self.assertTrue(r.loops)
        self.assertEqual(len(r.pcm), sq.loop_end_sample)
        self.assertEqual((r.loop_start, r.loop_end), (sq.loop_start_sample, sq.loop_end_sample))
        self.assertEqual(r.seam["drift"], 0)               # notes re-keyed each pass: the seam is exact
        self.assertIsNone(r.seam["fade"])

    def test_loop_seam_crossfade(self):
        # a held note over a 4000-sample window; the 28-sample sample loop does not divide it: the seam jumps
        held = S((0, "program", 0), (0, "tie_on"), (0, "key_on_key", 60), (0, "loop_start"), (8, "jump"))
        r = rend(held, block=SAW)
        self.assertEqual((r.loop_start, r.loop_end), (4000, 8000))
        self.assertGreater(r.seam["jump"], render.SEAM_TOL)
        self.assertEqual(r.seam["fade"], "tail %d" % render.XFADE)
        self.assertLessEqual(r.seam["jump_after"], render.SEAM_TOL)
        np.testing.assert_array_equal(r.pcm[r.loop_end - 1], r.pcm[r.loop_start - 1])
        flat = rend(held)                                   # a flat sample: no jump, no fade
        self.assertEqual((flat.seam["jump"], flat.seam["fade"]), (0, None))

    def test_an_endless_sound_as_long_as_asked(self):
        """Sephiroth plan Task 13: the driver plays on (nothing begins again, no seam), and no loop is told"""
        held = S((0, "program", 0), (0, "tie_on"), (0, "key_on_key", 60), (0, "loop_start"), (8, "jump"))
        r, one = rend(held, block=SAW, endless=0.5), rend(held, block=SAW)
        self.assertEqual((r.loops, len(r.pcm)), (False, 24000))
        n = one.loop_end - render.XFADE
        np.testing.assert_array_equal(r.pcm[:n], one.pcm[:n])
        np.testing.assert_array_equal(r.pcm[23000:23028], r.pcm[23028:23056])          # still the 28-sample wave
        self.assertGreater(int(np.abs(r.pcm[-100:].astype(int)).max()), 0)
        keyed = S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (4, "key_off_prev"), (4, "jump"))
        r, one = rend(keyed, endless=0.5), rend(keyed)
        w = one.loop_end - one.loop_start
        np.testing.assert_array_equal(r.pcm[one.loop_start + 3 * w:one.loop_start + 4 * w], one.pcm[one.loop_start:one.loop_end])
        with self.assertRaisesRegex(seb.SebError, "not endless"):
            rend(S((0, "program", 0), (0, "key_on_key", 60), (8, "end")), endless=0.5)

    def test_runaway_cap_errors(self):
        # release_rate 0x1F: shift 31, one step per 2^20 samples, the looping sample never ends
        t = S((0, "program", 0), (0, "release_rate", 0x1F), (0, "key_on_key", 60), (2, "end"))
        with self.assertRaises(seb.SebError) as cm:
            rend(t, max_seconds=0.5)
        self.assertIn("%s: runaway render" % WHERE, str(cm.exception))
        loop = S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (96, "jump"))
        with self.assertRaises(seb.SebError) as cm:
            rend(loop, max_seconds=0.5)                     # the loop window ends past the cap
        self.assertIn("runaway render", str(cm.exception))

    def test_deterministic(self):
        t = S((0, "program", 0), (0, "random", 0, 40), (0, "key_on_key", 60), (4, "key_on_key", 60), (4, "end"))
        a, b = rend(t), rend(t)
        self.assertEqual(a.pcm.tobytes(), b.pcm.tobytes())
        moved = seb.Rng()
        moved.rand(1000)
        c = rend(t, rng=moved)
        self.assertNotEqual(c.pcm.tobytes(), a.pcm.tobytes())   # the generator matters; default = fresh per sound

    def test_pmod_uses_the_previous_voice(self):
        t0 = S((0, "program", 0), (0, "key_on_key", 60), (20, "end"))
        t1 = S((0, "program", 0), (0, "key_on_key", 60), (20, "end"))
        t1m = S((0, "program", 0), (0, "pitch_mod_on"), (0, "key_on_key", 60), (20, "end"))
        plain = rend(t0, t1, block=SAW, linked=(1,))
        mod = rend(t0, t1m, block=SAW, linked=(1,))
        self.assertNotEqual(plain.pcm.tobytes(), mod.pcm.tobytes())
        alone = rend(t1m, block=SAW)                        # voice 0 is never modulated (psx-spx)
        self.assertEqual(alone.pcm.tobytes(), rend(t1, block=SAW).pcm.tobytes())

    def test_noise_is_refused(self):
        # no sound on the disc uses it, so there is no noise generator: say so instead of playing something else
        t = S((0, "program", 0), (0, "noise_on"), (0, "key_on_key", 60), (20, "end"))
        with self.assertRaises(seb.SebError) as cm:
            rend(t)
        self.assertIn("%s: SPU2 noise is not supported" % WHERE, str(cm.exception))
        off = S((0, "program", 0), (0, "noise_clock", 5), (0, "noise_off"), (0, "key_on_key", 60), (20, "end"))
        plain = S((0, "program", 0), (0, "key_on_key", 60), (20, "end"))
        self.assertEqual(rend(off).pcm.tobytes(), rend(plain).pcm.tobytes())

    def test_bad_voice_data_names_the_sound(self):
        t = S((0, "program", 0), (0, "key_on_key", 60), (20, "end"))
        late = B(0, 0, 0, [4] * 28) + B(0, 7, 7, [4] * 28)      # filter 7 does not exist; met while playing
        for data in (B(0, 7, 7, [4] * 28), late):
            with self.assertRaises(seb.SebError) as cm:
                rend(t, block=data)
            self.assertIn("%s: unknown ADPCM filter 7" % WHERE, str(cm.exception))

    def test_effect_only_mix_is_silent_dry(self):
        t = S((0, "program", 0), (0, "output_mix", 1, 1), (0, "key_on_key", 60), (20, "end"))
        self.assertEqual(int(np.abs(rend(t).pcm).max()), 0)

    def test_write_wav_loop_chunk(self):
        tmp = tempfile.mkdtemp()
        try:
            p = os.path.join(tmp, "a.wav")
            pcm = np.arange(20, dtype=np.int16).reshape(10, 2)
            render.write_wav(p, pcm, loop=(3, 10))
            with wave.open(p) as w:
                self.assertEqual((w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()),
                                 (48000, 2, 2, 10))
                self.assertEqual(w.readframes(10), pcm.tobytes())
            d = _bytes(p)
            i = d.index(b"smpl")
            self.assertEqual(struct.unpack_from("<I", d, i + 8 + 28)[0], 1)              # one loop
            self.assertEqual(struct.unpack_from("<II", d, i + 8 + 36 + 8), (3, 9))     # start, inclusive end
            render.write_wav(p, pcm)
            self.assertNotIn(b"smpl", _bytes(p))
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


RAND = S((0, "program", 0), (0, "random", 0, 40), (0, "key_on_key", 60), (4, "key_on_key", 60), (4, "end"))
# a loop whose first note (before the loop) has a random pitch: every take loops over the same window
RLOOP = S((0, "program", 0), (0, "random", 0, 40), (0, "key_on_key", 60), (4, "random_off", 0), (0, "loop_start"),
          (0, "key_on_key", 60), (8, "jump"))


class VariantTests(unittest.TestCase):
    """Follow-up (random variations): sounds that draw from the driver Rng get extra takes"""

    def test_draws_counted(self):
        self.assertGreater(rend(RAND).draws, 0)
        self.assertEqual(rend(S((0, "program", 0), (0, "key_on_key", 60), (8, "end"))).draws, 0)

    def test_takes_follow_on_from_the_state_take0_left(self):
        b = bank(RAND)
        takes = render.render_takes(b, own(), 0, WHERE)
        self.assertEqual(len(takes), render.VARIANT_TAKES)
        self.assertEqual(takes[0].pcm.tobytes(), rend(RAND).pcm.tobytes())       # take 0 = today's render
        for k in range(1, len(takes)):
            again = render.render_sound(b, own(), 0, WHERE, rng=seb.Rng(takes[k - 1].rng_end))
            self.assertEqual(takes[k].pcm.tobytes(), again.pcm.tobytes())
        self.assertEqual(len({t.pcm.tobytes() for t in takes}), len(takes))

    def test_no_draws_one_take(self):
        takes = render.render_takes(bank(S((0, "program", 0), (0, "key_on_key", 60), (8, "end"))), own(), 0, WHERE)
        self.assertEqual(len(takes), 1)

    def test_duplicate_takes_dropped(self):
        # track 0 draws (random pitch at a note-on with no program: nothing plays), track 1 plays a plain note
        t0 = S((0, "random", 0, 40), (0, "key_on_key", 60), (8, "end"))
        t1 = S((0, "program", 0), (0, "key_on_key", 60), (8, "end"))
        takes = render.render_takes(bank(t0, t1), own(), 0, WHERE)
        self.assertGreater(takes[0].draws, 0)
        self.assertEqual(len(takes), 1)


class BuildSoundsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.root = os.path.join(self.tmp, "kh2")
        os.makedirs(self.root)
        import test_ps2_miner
        self.kit, self.src = test_ps2_miner.make_extract(self.root)
        import ps2snd
        import kh2snd
        self.ps2snd, self.kh2snd = ps2snd, kh2snd

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def make_recipe(self):
        """audible fixture: se500 #0 a plain note, #1 random pitch (variants), #2 a loop; se729 (a second bank, so
        --jobs 2 takes the pool path) #0 a plain note, #2 a loop whose first note draws (a looping sound with variants).
        Files replaced after make_extract, so the sha256 gate is fed the files' own hashes. -> recipe path"""
        import hashlib
        one = ps2fix.make_sound([S((0, "program", 0), (0, "key_on_key", 60), (8, "end"))], wd=7)
        loop = ps2fix.make_sound([S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (8, "jump"))], wd=7)
        with open(os.path.join(self.root, *self.src["seb"].split("/")), "wb") as f:
            f.write(ps2fix.make_seb([one, ps2fix.make_sound([RAND], wd=7), loop], bank=500))
        with open(os.path.join(self.root, *self.src["wd"].split("/")), "wb") as f:
            f.write(ps2fix.make_wd(bank=7, n_instruments=1, regions=[ps2fix.make_region(0, 0)], samples=SAW))
        one8 = ps2fix.make_sound([S((0, "program", 0), (0, "key_on_key", 64), (8, "end"))], wd=8)
        with open(os.path.join(self.root, *self.src["capped"].split("/")), "wb") as f:
            f.write(ps2fix.make_seb([one8, None, ps2fix.make_sound([RLOOP], wd=8)], bank=729))
        with open(os.path.join(self.root, *self.src["capwd"].split("/")), "wb") as f:
            f.write(ps2fix.make_wd(bank=8, n_instruments=1, regions=[ps2fix.make_region(0, 0)], samples=SAW))
        c = self.ps2snd.Ps2Cache(self.root, kit_list=self.kit, log=lambda m: None)
        se = "se/se500.win32.scd"
        recipe = {"version": 1, "note": "", "actors": {}, "effects": {}, "system": {"beep": {"sound": se + "#2"}},
                  "motions": {}, "hud": {"font_widths": [], "icon_widths": []}, "sounds": {}}
        for key in (se + "#0", se + "#1", se + "#2", "se/se729.win32.scd#0", "se/se729.win32.scd#2"):
            r = self.kh2snd.sound_record(c, key)
            r.pop("_loop_flag")
            recipe["sounds"][key] = r
        recipe["scd_sha256"] = {s: hashlib.sha256(_bytes(os.path.join(self.root, *s.split("/")))).hexdigest()
                                for k in recipe["sounds"] for s in c.sources(k.split("#")[0])}
        rp = os.path.join(self.tmp, "recipe.json")
        with open(rp, "w", encoding="utf-8") as f:
            json.dump(recipe, f)
        return rp

    def build(self, rp, out, jobs):
        return subprocess.run([sys.executable, "-E", "-P", os.path.join(SB, "sounds", "build_sounds.py"),
                               "--recipe", rp, "--kh2", self.root, "--out", out, "--jobs", str(jobs), "--ps2-sfx"],
                              capture_output=True, text=True)

    def test_build_sounds_ps2seb(self):
        se = "se/se500.win32.scd"
        out = os.path.join(self.tmp, "sounds")
        p = self.build(self.make_recipe(), out, 1)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        for n in ("000", "002"):
            with wave.open(os.path.join(out, "kh2_sfx", "se", "se500", n + ".wav")) as w:
                self.assertEqual((w.getframerate(), w.getnchannels(), w.getsampwidth()), (48000, 2, 2))
                self.assertGreater(w.getnframes(), 0)
        self.assertIn("ps2 sound effects: 5 rendered", p.stdout)
        self.assertIn("ps2 loop %s#2" % se, p.stdout)
        tab = json.loads(_bytes(os.path.join(out, "mined", "kh2_sounds.kh.json")))["sounds"]
        self.assertTrue(tab[se + "#2"].get("loop"))           # a system sound that loops (PC rule LOOP_ONLY_SYSTEM)
        self.assertNotIn("loop", tab[se + "#0"])
        self.assertEqual(list(tab[se + "#2"]), ["file", "rate", "channels", "volume", "loop"])
        # random variations: only #1 draws; take 0 keeps its name, takes 1.. are NNN_vK.wav, listed in the table
        want = ["se/se500/001_v%d.wav" % k for k in range(1, render.VARIANT_TAKES)]
        self.assertEqual(tab[se + "#1"]["variants"], want)
        self.assertEqual(list(tab[se + "#1"]), ["file", "rate", "channels", "volume", "variants"])
        self.assertNotIn("variants", tab[se + "#0"])
        for f in want:
            with wave.open(os.path.join(out, "kh2_sfx", *f.split("/"))) as w:
                self.assertEqual((w.getframerate(), w.getnchannels()), (48000, 2))
        self.assertFalse(os.path.exists(os.path.join(out, "kh2_sfx", "se", "se500", "000_v1.wav")))
        self.assertIn("ps2 variants: 2 sounds draw from the driver random generator, %d extra takes"
                      % (2 * (render.VARIANT_TAKES - 1)), p.stdout)
        self.assertIn(b"smpl", _bytes(os.path.join(out, "kh2_sfx", "se", "se500", "002.wav")))
        self.assertNotIn(b"smpl", _bytes(os.path.join(out, "kh2_sfx", "se", "se500", "000.wav")))

    def test_which_loops_keep_their_mark(self):
        """a system sound's and, as on the PC (mine_sounds RUNTIME_BANKS, plan 5 Task 7), a boss's own bank's: se393 #63"""
        from unittest import mock
        with mock.patch.object(sys, "path", [os.path.join(SB, "sounds"), os.path.join(SB, "sounds", "mine")] + sys.path):
            import build_sounds
            import mine_sounds
        boss, sys_keys = "se/se393.win32.scd", {"se/se000.win32.scd#1"}
        with mock.patch.object(mine_sounds, "RUNTIME_BANKS", (boss,)):
            got = [build_sounds.keeps_loop(k, sys_keys) for k in ("se/se000.win32.scd#1", boss + "#63", "se/se500.win32.scd#2", "se/se3930.win32.scd#1")]
        self.assertEqual(got, [True, True, False, False])

    def test_proof_extra_renders_a_missing_key(self):
        # plan Task 13 (project decision): a proof key the build's table lacks is rendered by proof.render_extra with the
        # build's renderer, bytes equal to the build's own render, and compare finds it through --extra
        from ps2 import proof
        se = "se/se500.win32.scd"
        out = os.path.join(self.tmp, "sounds")
        p = self.build(self.make_recipe(), out, 1)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        tp = os.path.join(out, "mined", "kh2_sounds.kh.json")
        full = json.loads(_bytes(tp))
        cut = dict(full, sounds={k: v for k, v in full["sounds"].items() if k != se + "#1"})
        with open(tp, "w", encoding="utf-8") as f:
            json.dump(cut, f)
        ex = os.path.join(self.tmp, "extra")
        res = proof.render_extra(self.root, [se + "#0", se + "#1", se + "#9"], out, ex, log=lambda m: None)
        self.assertEqual(res[se + "#1"], "se/se500/001.wav")
        self.assertTrue(res[se + "#9"].startswith("error"))           # not a playable sound
        self.assertNotIn(se + "#0", res)                              # the build has it
        xt = json.loads(_bytes(os.path.join(ex, "mined", "kh2_sounds.kh.json")))["sounds"]
        self.assertEqual(xt[se + "#1"]["variants"], full["sounds"][se + "#1"]["variants"])
        for f in [xt[se + "#1"]["file"]] + xt[se + "#1"]["variants"]:
            self.assertEqual(_bytes(os.path.join(ex, "kh2_sfx", *f.split("/"))),
                             _bytes(os.path.join(out, "kh2_sfx", *f.split("/"))))
        recs = os.path.join(self.tmp, "recs")
        os.makedirs(recs)
        shutil.copy(os.path.join(out, "kh2_sfx", "se", "se500", "001_v2.wav"), os.path.join(recs, "se500_001.wav"))
        rows = proof.run_compare(out, recs, [se + "#1"], extra=ex)
        self.assertTrue(rows[0][1]["ok"], rows)
        self.assertEqual(rows[0][1]["take"], 2)
        self.assertEqual(proof.run_compare(out, recs, [se + "#1"])[0][2], "not rendered (not in the sounds table)")

    def test_proof_extra_seeded_take(self):
        # plan Task 13: a random sound is also rendered from the generator state recproof read before the request,
        # and compare counts it as a take ("seeded")
        from ps2 import proof
        from ps2 import seb as seb_mod
        sys.path.insert(0, os.path.join(SB, "sounds", "mine"))
        import ps2snd
        se = "se/se500.win32.scd"
        out = os.path.join(self.tmp, "sounds")
        p = self.build(self.make_recipe(), out, 1)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        log = os.path.join(self.tmp, "rec_log.json")
        with open(log, "w", encoding="utf-8") as f:
            json.dump({se + "#1": {"kind": "se", "rng": "0badf00d"}, se + "#0": {"kind": "se", "rng": "12345678"}}, f)
        ex = os.path.join(self.tmp, "extra")
        proof.render_extra(self.root, [se + "#0", se + "#1"], out, ex, log=lambda m: None, rec_log=log)
        xt = json.loads(_bytes(os.path.join(ex, "mined", "kh2_sounds.kh.json")))["sounds"]
        self.assertEqual(xt[se + "#1"], {"seeded": "se/se500/001_seeded.wav"})
        c = ps2snd.Ps2Cache(self.root, log=lambda m: None)
        _, bank = c.get(se)
        r = render.render_sound(bank.seb, c.sound_wds(se, 1), 1, se + "#1", rng=seb_mod.Rng(0x0BADF00D))
        recs = os.path.join(self.tmp, "recs")
        os.makedirs(recs)
        render.write_wav(os.path.join(recs, "se500_001.wav"), r.pcm)
        self.assertEqual(_bytes(os.path.join(recs, "se500_001.wav")),
                         _bytes(os.path.join(ex, "kh2_sfx", "se", "se500", "001_seeded.wav")))
        row = proof.run_compare(out, recs, [se + "#1"], extra=ex)[0][1]
        self.assertEqual(row["take"], row["seeded_take"])
        self.assertGreater(row["corr"], 0.9999)
        self.assertIn("best take seeded", proof.report([(se + "#1", row, "")])[0])

    def test_looping_sound_with_variants(self):
        # se729 #2: a loop whose first note draws: every take is its own wav, each with the smpl loop over one window
        se = "se/se729.win32.scd"
        out = os.path.join(self.tmp, "sounds")
        p = self.build(self.make_recipe(), out, 1)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        tab = json.loads(_bytes(os.path.join(out, "mined", "kh2_sounds.kh.json")))["sounds"]
        want = ["se/se729/002_v%d.wav" % k for k in range(1, render.VARIANT_TAKES)]
        self.assertEqual(tab[se + "#2"]["variants"], want)
        self.assertIn("ps2 loop %s#2" % se, p.stdout)
        files = ["se/se729/002.wav"] + want
        loops = [_smpl(_bytes(os.path.join(out, "kh2_sfx", *f.split("/")))) for f in files]
        self.assertTrue(all(lp is not None for lp in loops), loops)
        self.assertEqual(len(set(loops)), 1, loops)               # same window in every take
        pcm = {_bytes(os.path.join(out, "kh2_sfx", *f.split("/"))) for f in files}
        self.assertEqual(len(pcm), len(files))                    # the takes differ

    def test_pool_same_bytes(self):
        # two banks: --jobs 2 runs the multiprocessing pool; its output must equal --jobs 1 byte for byte
        rp = self.make_recipe()
        o1, o2 = os.path.join(self.tmp, "one"), os.path.join(self.tmp, "two")
        p1, p2 = self.build(rp, o1, 1), self.build(rp, o2, 2)
        self.assertEqual(p1.returncode, 0, p1.stdout + p1.stderr)
        self.assertEqual(p2.returncode, 0, p2.stdout + p2.stderr)
        t1, t2 = _tree(o1), _tree(o2)
        self.assertGreater(len(t1), 10)
        self.assertEqual(sorted(t1), sorted(t2))
        for f in t1:
            self.assertEqual(t1[f], t2[f], f)
        self.assertIn("ps2 sound effects: 5 rendered", p2.stdout)

    def test_stale_takes_cleared(self):
        # kh2_sfx is never cleared: a rebuild removes takes no longer made (a sound with fewer or no takes now)
        out = os.path.join(self.tmp, "sounds")
        d = os.path.join(out, "kh2_sfx", "se", "se500")
        os.makedirs(d)
        stale = ["000_v1.wav", "001_v9.wav", "002_v2.wav"]
        for n in stale + ["000_v1.txt", "000_vx.wav"]:      # the last two are not takes: left alone
            with open(os.path.join(d, n), "wb") as f:
                f.write(b"old")
        p = self.build(self.make_recipe(), out, 1)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        for n in stale:
            self.assertFalse(os.path.exists(os.path.join(d, n)), n)
        for n in ("000_v1.txt", "000_vx.wav"):
            self.assertTrue(os.path.exists(os.path.join(d, n)), n)
        for k in range(1, render.VARIANT_TAKES):
            self.assertNotEqual(_bytes(os.path.join(d, "001_v%d.wav" % k)), b"old")


def _smpl(d):
    """(start, end) of the first smpl loop of a wav, or None"""
    i = d.find(b"smpl")
    if i < 0:
        return None
    return struct.unpack_from("<II", d, i + 8 + 36 + 8)


def _tree(root):
    out = {}
    for dp, _, fs in os.walk(root):
        for n in fs:
            p = os.path.join(dp, n)
            out[os.path.relpath(p, root)] = _bytes(p)
    return out


if __name__ == "__main__":
    unittest.main()
