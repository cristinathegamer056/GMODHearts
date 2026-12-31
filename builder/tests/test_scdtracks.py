"""Sephiroth plan Task 13: a PC sound played as its SCD entry says: tracks at once, waits, volume and pitch curves, KH2's dice.
Made-up banks only (no KH2 bytes). Run from the repo root:
  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_scdtracks.py
"""
import contextlib
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import wave
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SOUNDS = os.path.join(os.path.dirname(HERE), "sorabuild", "sounds")
sys.dont_write_bytecode = True
sys.path[:0] = [SOUNDS, os.path.join(SOUNDS, "mine")]
import build_sounds as bs  # noqa: E402
import scdtracks  # noqa: E402

RATE = 48000


def op(n, fmt="", *v):
    return struct.pack("<H" + fmt, n, *v)


def track(*body, release=0, off=None, end=True):
    """a track as KH2's are: release, volume 1, then body; the key off after `off` ms"""
    b = op(5, "i", release) + op(1, "fi", 1.0, 0) + b"".join(body)
    return b + (op(3, "i", off) + op(0xC) if off is not None else b"") + (op(0) if end else b"")


ON = op(7)
SAW = (b"\x11" * 40 + b"\xff" * 40) * 40      # nibbles of a clip that goes up and down all the time


def scd(sounds, tracks, clips):
    """sounds = [(type, volume, [(track, clip[, weight, slot])])]; clips = [(level, frames, rate[, loop start, loop end])]: a steady level (or its nibbles), mono"""
    hs, ns, nt, na = 0x30, len(sounds), len(tracks), len(clips)
    osnd = hs + 0x20
    otrk = osnd + 4 * ns
    oaud = otrk + 4 * nt
    d, tail = bytearray(oaud + 4 * na), b""

    def put(b):
        nonlocal tail
        at, tail = len(d) + len(tail), tail + b
        return at
    d[:8] = b"SEDBSSCF"
    struct.pack_into("<I", d, 8, 3)
    struct.pack_into("<H", d, 0x0E, hs)
    struct.pack_into("<HHHHII", d, hs, ns, nt, na, 0, otrk, oaud)
    for i, (kind, vol, rows) in enumerate(sounds):
        body = b"".join(struct.pack("<%dH" % len(r), *r) for r in rows)
        struct.pack_into("<I", d, osnd + 4 * i, put(struct.pack("<BBBBHHf4x", len(rows), 0, 0, kind, any(len(clips[r[1]]) > 3 for r in rows), 0, vol) + body))
    for i, t in enumerate(tracks):
        struct.pack_into("<I", d, otrk + 4 * i, put(t))
    for i, (level, frames, rate, *loop) in enumerate(clips):
        ls, le = loop or (0, 0)
        ba = 7 + (frames - 2 + 1) // 2     # one block: 2 samples in its head, two in each byte
        fmt = struct.pack("<HHIIHHH", 2, 1, rate, 0, ba, 4, 8) + struct.pack("<HHhh", frames, 1, 256, 0)
        body, level = (level[:ba - 7].ljust(ba - 7, b"\0"), 0) if isinstance(level, bytes) else (bytes(ba - 7), level)
        block = struct.pack("<Bhhh", 0, 16, level, level) + body
        struct.pack_into("<I", d, oaud + 4 * i, put(struct.pack("<IIIIIIIHH", len(block), 1, rate, 12, ls, le, 0, 0, 0) + fmt + block))
    return bytes(d) + tail


def ms(x, t):
    return float(x[int(t * RATE / 1000), 0])


class Takes(unittest.TestCase):
    def takes(self, sounds, tracks, clips, i=0, **k):
        return scdtracks.takes(scd(sounds, tracks, clips), i, **k)

    def test_all_tracks_of_a_sound_are_heard_each_after_its_wait(self):
        (x,), g = self.takes([(1, 1.0, [(0, 0), (1, 1)])], [track(ON, off=100), track(op(3, "i", 40), ON, off=100)], [(1000, 4800, RATE), (500, 4800, RATE)])
        self.assertEqual((g, len(x)), (1.0, int(0.140 * RATE)))
        for t, want in ((20, 1000), (60, 1500), (120, 500)):
            self.assertAlmostEqual(ms(x, t) * 32768, want, delta=2)

    def test_volume_goes_from_value_to_value(self):
        (x,), _ = self.takes([(1, 1.0, [(0, 0)])], [track(op(1, "fi", 0.5, 0), op(1, "fi", 0.1, 50), ON, op(3, "i", 80), op(1, "fi", 0.9, 0), off=20)], [(10000, 4800, RATE)])
        for t, want in ((1, 4920), (25, 3000), (70, 1000), (90, 9000)):
            self.assertAlmostEqual(ms(x, t) * 32768, want, delta=20)

    def test_pitch_and_the_clips_own_rate_make_it_shorter_or_longer(self):
        def n(rate, *p):
            return len(self.takes([(1, 1.0, [(0, 0)])], [track(*p, ON, off=1000)], [(1000, 4800, rate)])[0][0])
        self.assertAlmostEqual(n(RATE), 4800, delta=2)
        self.assertAlmostEqual(n(24000), 9600, delta=2)
        self.assertAlmostEqual(n(RATE, op(2, "fi", 2.0, 0)), 2400, delta=2)

    def test_a_key_off_lets_it_fade_over_its_release(self):
        (x,), _ = self.takes([(1, 1.0, [(0, 0)])], [track(ON, off=50, release=20)], [(10000, 9600, RATE)])
        self.assertAlmostEqual(len(x), 0.070 * RATE, delta=2)
        self.assertAlmostEqual(ms(x, 60) * 32768, 5000, delta=60)

    def test_random_pitch_gives_four_takes_within_its_range(self):
        x, _ = self.takes([(1, 1.0, [(0, 0)])], [track(op(9, "ff", 1.25, 0.8), ON, off=1000)], [(1000, 4800, RATE)])
        n = [len(t) for t in x]
        self.assertEqual((len(n), len(set(n))), (4, 4))
        self.assertTrue(4800 / 1.25 - 2 <= min(n) < 4800 < max(n) <= 4800 / 0.8 + 2, n)

    def test_kh2s_dice_as_often_as_their_weights_say(self):
        """type 12: each row's number is the end of its share of 100; rows of one slot are heard together"""
        rows = [(0, 0, 40, 0), (0, 1, 40, 0), (0, 2, 60, 1), (0, 3, 100, 2)]
        x, _ = self.takes([(12, 1.0, rows)], [track(ON, off=100)], [(1000, 480, RATE), (500, 480, RATE), (3000, 480, RATE), (4000, 480, RATE)])
        self.assertEqual(sorted(round(ms(t, 5) * 32768) for t in x), [1500, 1500, 3000, 4000, 4000])

    def test_a_row_of_clips_in_turn_gives_one_take_each(self):
        x, _ = self.takes([(13, 1.0, [(0, 0, 0, 0), (0, 1, 0, 1)])], [track(ON, off=100)], [(1000, 480, RATE), (500, 480, RATE)])
        self.assertEqual([round(ms(t, 5) * 32768) for t in x], [1000, 500])

    def test_too_loud_together_is_turned_down_and_told(self):
        (x,), g = self.takes([(1, 0.4, [(0, 0), (0, 0)])], [track(ON, off=100)], [(30000, 480, RATE)])
        self.assertAlmostEqual(g, 60000 / 32767, delta=0.001)
        self.assertAlmostEqual(ms(x, 5), 1.0, delta=0.001)

    def test_an_endless_sound_goes_on_in_its_loop_as_long_as_asked(self):
        """KH2's start once, then only the loop: 40 ms of it again and again"""
        tr = track(ON, op(3, "i", 60), op(0xD, "ii", 0, 0), op(3, "i", 40), op(0xE), end=False)
        d = scd([(1, 1.0, [(0, 0)])], [tr], [(1000, 4800, RATE, 2880, 4800)])
        (x,), _ = scdtracks.takes(d, 0, seconds=0.5)
        self.assertEqual(len(x), 24000)
        self.assertAlmostEqual(ms(x, 490) * 32768, 1000, delta=2)
        with self.assertRaisesRegex(ValueError, "endless"):
            scdtracks.takes(d, 0)
        with self.assertRaisesRegex(ValueError, "not endless"):
            self.takes([(1, 1.0, [(0, 0)])], [track(ON, off=100)], [(1000, 480, RATE)], seconds=1)

    def test_the_dice_of_a_single_take_stay_in_their_range_too(self):
        (x, _), _g = self.takes([(13, 1.0, [(0, 0, 0, 0), (0, 0, 0, 1)])], [track(op(9, "ff", 1.25, 0.8), ON, off=1000)], [(1000, 4800, RATE)])
        self.assertTrue(4800 / 1.25 - 2 <= len(x) <= 4800 / 0.8 + 2, len(x))

    def test_random_volume_stays_within_its_range(self):
        """command 8 {loudest, quietest} (PUBLIC, VFXEditor's name): se266 64"""
        x, _ = self.takes([(1, 1.0, [(0, 0)])], [track(op(8, "ff", 1.0, 0.5), ON, off=100)], [(10000, 480, RATE)])
        v = [ms(t, 5) * 32768 for t in x]
        self.assertEqual((len(v), len({round(q) for q in v})), (4, 4))
        self.assertTrue(4998 <= min(v) < 7500 < max(v) <= 10002, v)
        self.assertTrue(self.needs([(0, 0)], track(op(8, "ff", 1.0, 0.5), ON, off=100)))

    def test_command_0x24_stops_the_clip_at_once(self):
        """se322 29: after its volume has gone down to nothing, in the key off's place"""
        (x,), _ = self.takes([(1, 1.0, [(0, 0)])], [track(ON, op(3, "i", 50), op(0x24), release=66)], [(10000, 9600, RATE)])
        self.assertAlmostEqual(len(x), 0.050 * RATE, delta=2)
        self.assertAlmostEqual(ms(x, 45) * 32768, 10000, delta=2)

    def needs(self, rows, *tracks, kind=1, clips=((1000, 4800, RATE), (500, 4800, RATE, 2880, 4800))):
        return scdtracks.needs(scd([(kind, 1.0, rows)], tracks, list(clips)), 0)

    def test_one_clip_from_its_start_at_full_volume_needs_no_track(self):
        self.assertFalse(self.needs([(0, 0)], track(op(2, "fi", 1.0, 0), op(1, "fi", 1.0, 40), op(6, "fi", 0.0, 0), ON, off=100, release=66)))
        self.assertFalse(self.needs([(0, 0)], track(ON, off=99)), "KH2 writes a clip's length in whole ms")

    def test_what_the_first_clip_alone_does_not_tell_needs_its_tracks(self):
        plain = track(ON, off=100)
        for name, rows, t, kind in (("two at once", [(0, 0), (0, 0)], plain, 1), ("dice", [(0, 0, 50, 0), (0, 0, 100, 1)], plain, 12), ("a wait", [(0, 0)], track(op(3, "i", 40), ON, off=100), 1),
                                    ("random pitch", [(0, 0)], track(op(9, "ff", 1.1, 0.9), ON, off=100), 1), ("a volume", [(0, 0)], track(op(1, "fi", 0.5, 0), ON, off=100), 1),
                                    ("a pitch", [(0, 0)], track(op(2, "fi", 0.9, 0), ON, off=100), 1), ("cut off early", [(0, 0)], track(ON, off=50), 1)):
            self.assertTrue(self.needs(rows, t, kind=kind), name)

    def test_a_track_for_the_speakers_behind_is_not_heard(self):
        """pan -2: the late, quiet copy in se000 19 and 23, se393 34, 36 and 38. Two speakers do not play it (FOOTAGE, D-BOSS-330), nor does the disc have it"""
        back = track(op(3, "i", 40), op(6, "fi", -2.0, 0), ON, off=100)
        rows, clips = [(0, 0), (1, 0)], [(1000, 4800, RATE)]
        self.assertFalse(self.needs(rows, track(op(6, "fi", 0.0, 0), ON, off=100), back))
        (x,), _ = self.takes([(1, 1.0, rows)], [track(op(3, "i", 20), ON, off=100), back], clips)
        self.assertEqual(len(x), int(0.120 * RATE))
        self.assertAlmostEqual(ms(x, 80) * 32768, 1000, delta=2)
        self.assertEqual(len(self.takes([(1, 1.0, [(0, 0)])], [back], clips)[0][0]), int(0.140 * RATE), "alone it is the sound")

    def test_an_endless_sound_is_no_question_of_needs(self):
        """how long it is to be is asked first (mine_sounds.LONG); without that the clip stays as it is"""
        self.assertFalse(self.needs([(0, 1)], track(ON, op(3, "i", 60), op(0xD, "ii", 0, 0), op(3, "i", 40), op(0xE), end=False)))

    def test_what_it_does_not_know_is_an_error(self):
        with self.assertRaisesRegex(ValueError, "0x99"):
            self.takes([(1, 1.0, [(0, 0)])], [track(op(0x99), ON, off=1)], [(1, 48, RATE)])


class Build(unittest.TestCase):
    """from the miner's choice of banks to the clips and their list"""
    BANK = "se/se363.win32.scd"

    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.kh2 = os.path.join(self.tmp, "kh2")
        self.put(self.BANK)

    def put(self, bank):
        p = os.path.join(self.kh2, "kh2_sixth", "original", *bank.split("/"))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        loop = track(ON, op(3, "i", 60), op(0xD, "ii", 0, 0), op(3, "i", 40), op(0xE), end=False)
        sounds = [(1, 0.5, [(0, 0), (0, 0)]), (1, 0.5, [(1, 0)])] + [(1, 0.5, [(0, 1)])] * 25 + [(1, 1.0, [(2, 2)])] + [(1, 1.0, [(2, 3)]), (1, 1.0, [(3, 3)])]
        with open(p, "wb") as f:
            f.write(scd(sounds, [track(ON, off=100), track(op(9, "ff", 1.1, 0.9), ON, off=100), loop, track(op(9, "ff", 1.05, 0.95), end=False) + loop], [(20000, 480, RATE), (500, 480, RATE), (1000, 4800, RATE, 2880, 4800), (SAW, 4800, RATE, 2880, 4800)]))

    def mine(self):
        import kh2snd
        import mine_sounds
        with mock.patch.multiple(mine_sounds, trace=lambda *a, **k: [], LVUP_WAV=self.BANK[:-10] + "/000.wav"):
            return mine_sounds.mine(self.kh2, {"actors": {}, "motions": {}}, {}, {}, "t", "s", os.path.join(self.tmp, "w"), cache=kh2snd.ScdCache(self.kh2), log=lambda m: None)

    def test_the_banks_played_by_their_tracks(self):
        import mine_sounds
        self.assertEqual(mine_sounds.TRACK_BANKS, tuple("se/se%s.win32.scd" % n for n in ("363", "393", "262", "000", "201", "214", "200", "236", "202", "205", "288", "252", "282", "255", "268", "269",
                                                                                                "322", "266", "320", "392", "3315")), "Sephiroth's, Roxas', Axel's, the one for all, the twelve enemies', and Saix's, Xaldin's, Xigbar's, Larxene's, their arrivals and farewells")
        self.assertLessEqual({"se/se%d.win32.scd" % n for n in mine_sounds.SE_BANK.values()}, set(mine_sounds.TRACK_BANKS), "whoever fights is heard KH2's way")
        self.assertEqual(list(mine_sounds.LONG), [self.BANK + "#27", "se/se393.win32.scd#63"])
        self.assertGreater(mine_sounds.LONG[self.BANK + "#27"], 763 / 60 + 0.5, "Meteor's sound lives 763 GFR (his script, run offline) and goes out in 0.5 s")
        got, _ = self.mine()
        self.assertEqual({k: v["codec"] for k, v in got.items() if int(k.split("#")[1]) < 3}, {self.BANK + "#0": "scdtracks", self.BANK + "#1": "scdtracks", self.BANK + "#2": "adpcm"})
        self.assertEqual((got[self.BANK + "#0"]["rate"], got[self.BANK + "#27"]["long"], got[self.BANK + "#27"]["codec"]), (RATE, mine_sounds.LONG[self.BANK + "#27"], "scdtracks"))
        self.assertFalse(got[self.BANK + "#27"].get("loop"), "it is made as long as it is needed")

    def test_an_endless_sound_of_no_written_length_stays_its_clip(self):
        """se000's low HP beep and Magnet's: the game plays the clip itself, again where it has to"""
        import mine_sounds
        with mock.patch.object(mine_sounds, "LONG", {}):
            got, _ = self.mine()
        self.assertEqual((got[self.BANK + "#27"]["codec"], got[self.BANK + "#27"]["loop"]), ("adpcm", True))

    def test_an_endless_sound_with_a_random_pitch_gets_takes_as_long_as_its_clip(self):
        """D-BOSS-542: one pitch for the whole sound. All takes are as long as the clip and stay endless, so the client starts any of them again after the same time"""
        import mine_sounds
        self.assertEqual(mine_sounds.ENDLESS_DICE, ("se/se320.win32.scd#25", "se/se392.win32.scd#36"), "of the four new bosses; the enemies' 236 22 and 282 32 stay as they were heard")
        k, plain = self.BANK + "#29", self.BANK + "#28"
        with mock.patch.object(mine_sounds, "ENDLESS_DICE", (k,)):
            got, _ = self.mine()
        self.assertEqual([(got[x]["codec"], got[x]["loop"], "long" in got[x]) for x in (k, plain)], [("scdtracks", True, False), ("adpcm", True, False)])
        out, snd = os.path.join(self.tmp, "o"), {k: {f: got[k][f] for f in ("file", "volume", "channels", "loop")}}
        self.assertEqual(bs.play_tracks(self.kh2, {k: got[k]}, out, snd, 1), 1)
        self.assertEqual((len(snd[k]["variants"]), snd[k]["loop"], snd[k]["volume"]), (3, True, got[k]["volume"]))
        import wave
        seen = set()
        for f in [snd[k]["file"]] + snd[k]["variants"]:
            with wave.open(os.path.join(out, "kh2_sfx", f)) as w:
                self.assertEqual((w.getnframes(), w.getframerate()), (4800, RATE), "0.1 s, as the clip")
                seen.add(w.readframes(4800))
        self.assertEqual(len(seen), 4)

    def test_several_banks_at_once_give_the_same_as_one_after_the_other(self):
        self.put("se/se393.win32.scd")
        got, _ = self.mine()
        self.assertEqual(len({k.split("#")[0] for k, v in got.items() if v["codec"] == "scdtracks"}), 2)
        res = []
        for jobs in (1, 2):
            out, snd = os.path.join(self.tmp, "out%d" % jobs), {k: {f: v[f] for f in ("file", "volume", "channels")} for k, v in got.items()}
            n = bs.play_tracks(self.kh2, got, out, snd, jobs)
            files = {}
            for d, _s, fs in os.walk(out):
                for f in fs:
                    with open(os.path.join(d, f), "rb") as h:
                        files[os.path.relpath(os.path.join(d, f), out)] = h.read()
            res.append((n, snd, files))
        self.assertEqual(res[0][0], sum(v["codec"] == "scdtracks" for v in got.values()))
        self.assertTrue(res[0][2])
        self.assertEqual(res[0], res[1])

    def recipe(self, got, sha):
        rp = os.path.join(self.tmp, "r.json")
        with open(rp, "w", encoding="utf-8") as f:
            json.dump({"version": 1, "actors": {}, "effects": {}, "system": {}, "motions": {}, "hud": {"font_widths": [], "icon_widths": []}, "sounds": got, "scd_sha256": sha}, f)
        return rp, os.path.join(self.tmp, "out")

    def test_it_runs_as_setup_starts_it(self):
        """a process of its own with -E -P (sb.py py()): Python then leaves the script's own folder out of its path"""
        self.put("se/se393.win32.scd")
        got, sha = self.mine()
        two = [b + "#0" for b in (self.BANK, "se/se393.win32.scd")]     # (two banks: worker processes)
        rp, out = self.recipe({k: got[k] for k in two}, sha)
        r = subprocess.run([sys.executable, "-E", "-P", os.path.join(SOUNDS, "build_sounds.py"), "--recipe", rp, "--kh2", self.kh2, "--out", out, "--jobs", "2"],
                           capture_output=True, text=True, cwd=self.tmp)
        self.assertEqual(r.returncode, 0, r.stderr)
        for k in two:
            with wave.open(os.path.join(out, "kh2_sfx", got[k]["file"])) as w:
                self.assertEqual((w.getframerate(), w.getnframes()), (RATE, 480))

    def test_a_change_of_its_code_makes_the_sounds_again(self):
        """Setup over an older version: steps/sounds.py compares what these files hold"""
        sb = os.path.dirname(SOUNDS)
        with mock.patch.object(sys, "path", [sb, os.path.join(sb, "steps")] + sys.path):
            import sounds
        self.assertIn("sounds/scdtracks.py", sounds.MINE_SRC)

    def test_the_clips_and_the_list(self):
        got, sha = self.mine()
        rp, out = self.recipe(got, sha)
        old = os.path.join(out, "kh2_sfx", "se", "se363")
        os.makedirs(old)
        open(os.path.join(old, "000_v3.wav"), "w").close()          # an earlier build's
        with mock.patch.object(sys, "argv", ["x", "--recipe", rp, "--kh2", self.kh2, "--out", out, "--jobs", "1"]), contextlib.redirect_stdout(io.StringIO()) as said:
            bs.main()
        with open(os.path.join(out, "mined", "kh2_sounds.kh.json"), encoding="utf-8") as f:
            tab = json.load(f)["sounds"]
        a, b, c = (tab[self.BANK + "#%d" % i] for i in (0, 1, 27))
        self.assertAlmostEqual(a["volume"], 0.5 * 40000 / 32767, 3)
        self.assertEqual((a.get("variants"), b["variants"], c.get("variants")), (None, ["se/se363/001_v%d.wav" % k for k in (1, 2, 3)], None))
        self.assertEqual((a["channels"], b["volume"]), (1, 0.5))
        self.assertEqual(sorted(f for f in os.listdir(old) if f[:3] in ("000", "001")), ["000.wav", "001.wav", "001_v1.wav", "001_v2.wav", "001_v3.wav"])
        with wave.open(os.path.join(old, "027.wav")) as w:
            self.assertEqual(w.getnframes() / w.getframerate(), got[self.BANK + "#27"]["long"])
        self.assertIn("pc sounds by their tracks: 3 ", said.getvalue())


if __name__ == "__main__":
    unittest.main()
