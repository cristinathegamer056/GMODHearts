"""Plan Task 6: the PS2 bank reader behind the miner's SCD interface (sounds/mine/ps2snd.py) and the PS2 voices.

Synthetic PS2 extract only (ps2fix builders; no KH2 bytes). Run from the repo root:
  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_ps2_miner.py
"""
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import wave
from contextlib import redirect_stdout

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.dirname(HERE)
SB = os.path.join(BUILDER, "sorabuild")
MINE = os.path.join(SB, "sounds", "mine")
KIT = devpaths.KIT
VGM = os.path.join(KIT, "vgmstream", "vgmstream-cli.exe")
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
sys.path.insert(0, MINE)
import ps2fix  # noqa: E402
import kh2snd  # noqa: E402
import kh2bin  # noqa: E402
import ps2snd  # noqa: E402
from ps2.seb import SebError  # noqa: E402  (builder/ on sys.path via ps2snd)

SE = "se/se500.win32.scd"
VOICE = "voice/us/battle/hb0_test.win32.scd"
SUMMON = "voice/us/battle/sum_test.win32.scd"
UNPROVEN = "se/se409.win32.scd"
CAPPED = "se/se729.win32.scd"


def _sha(d):
    return hashlib.sha256(d).hexdigest()


def _put(root, rel, data):
    p = os.path.join(root, *rel.split("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(data)
    return rel


def make_extract(root):
    """A synthetic PS2 extract in the PC layout + its kit list. -> (kit list path, {name: source rel})"""
    one_shot = ps2fix.make_sound([ps2fix.seq((0, "program", 0), (0, "key_on_key", 60), (8, "end"))], wd=7)
    looping = ps2fix.make_sound([ps2fix.seq((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60),
                                            (8, "jump"))], wd=7)                      # Task 10: _loop_flag True
    seb = ps2fix.make_seb([one_shot, None, looping], bank=500)
    wd = ps2fix.make_wd(bank=7)
    vag = [ps2fix.make_vag(b"\0" * 16 * (20 + i), rate=22050) for i in range(4)]
    vsb = ps2fix.make_vsb([vag[0], vag[1], None, vag[3]])
    summon = ps2fix.make_vsb([ps2fix.make_vag(b"\0" * 64, rate=48000), None])
    bar = ps2fix.make_bar([(1, b"mdl\0", b"\0" * 32), (34, b"voic", summon)])
    silent = ps2fix.make_sound([ps2fix.seq((0, "end"))], wd=8)
    capped = ps2fix.make_seb([silent, None, silent, silent], bank=729)
    src = {"seb": _put(root, "kh2_first/original/se/se500.seb", seb),
           "wd": _put(root, "kh2_first/original/se/wave0007.wd", wd),
           "vsb": _put(root, "kh2_sixth/original/voice/us/battle/hb0_test.vsb", vsb),
           "bar": _put(root, "kh2_first/original/obj/P_TEST.a.us", bar),
           "capped": _put(root, "kh2_first/original/se/se729.seb", capped),
           "capwd": _put(root, "kh2_first/original/se/wave0008.wd", ps2fix.make_wd(bank=8))}
    banks = {
        SE: {"kind": "se", "proven": True, "max_id": 3, "excluded_ids": [], "count": 3,
             "seb": {"file": "se/se500.seb"}, "wd": {"file": "se/wave0007.wd"}},
        VOICE: {"kind": "voice", "proven": True, "max_id": 4, "excluded_ids": [], "count": 4,
                "vsb": {"file": "voice/us/battle/hb0_test.vsb"}},
        SUMMON: {"kind": "voice", "proven": True, "max_id": 2, "excluded_ids": [], "count": 2,
                 "vsb": {"file": "obj/P_TEST.a.us", "bar_type": 34}},
        UNPROVEN: {"kind": "se", "proven": False, "max_id": None, "excluded_ids": [], "count": None, "pc_count": 2},
        CAPPED: {"kind": "se", "proven": True, "max_id": 3, "excluded_ids": [1], "count": 4, "pc_count": 6,
                 "seb": {"file": "se/se729.seb"}, "wd": {"file": "se/wave0008.wd"}},
    }
    with open(os.path.join(root, "ps2_banks.json"), "w", encoding="utf-8") as f:
        json.dump(banks, f, indent=1, sort_keys=True)
    rows = []
    for rel in src.values():
        with open(os.path.join(root, *rel.split("/")), "rb") as f:
            d = f.read()
        rows.append([rel, "KH2/" + rel.split("/original/", 1)[1], len(d), _sha(d)])
    kit = os.path.join(root, "..", "kh2_files_ps2.json")
    with open(kit, "w", encoding="utf-8") as f:
        json.dump({"files": rows[3:4], "sources": rows[:3] + rows[4:], "banks": banks}, f)
    return os.path.abspath(kit), src


class Ps2MinerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.root = os.path.join(self.tmp, "kh2")
        os.makedirs(self.root)
        self.kit, self.src = make_extract(self.root)
        self.out = io.StringIO()

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def cache(self):
        return ps2snd.Ps2Cache(self.root, kit_list=self.kit, log=lambda m: self.out.write(m + "\n"))

    def test_open_cache_dispatch(self):
        pc = os.path.join(self.tmp, "pc")
        os.makedirs(pc)
        self.assertIsInstance(kh2snd.open_cache(pc), kh2snd.ScdCache)
        self.assertIsInstance(kh2snd.open_cache(self.root), ps2snd.Ps2Cache)

    def test_sound_record_ps2(self):
        c = self.cache()
        r = kh2snd.sound_record(c, SE + "#0")
        self.assertEqual((r["codec"], r["rate"], r["channels"], r["volume"]), ("ps2seb", 48000, 2, 1.0))
        self.assertEqual(r["scd"], self.src["seb"])
        self.assertEqual((r["file"], r["stream"], r["subsong"], r["_loop_flag"]), ("se/se500/000.wav", 0, 1, False))
        self.assertIsNone(kh2snd.sound_record(c, SE + "#1"))
        r2 = kh2snd.sound_record(c, SE + "#2")
        self.assertEqual(r2["file"], "se/se500/002.wav")
        self.assertFalse(r2["_loop_flag"])           # P3: the miner never parses an SE body (set at render)

    def test_slot_wds_join_the_sources(self):
        # project decision: a bank whose sounds use program_slot lists wave0000/0001 (bankmap slot_wd): the sha256
        # gate covers them and the renderer loads them
        banks = json.load(open(os.path.join(self.root, "ps2_banks.json"), encoding="utf-8"))
        _put(self.root, "kh2_first/original/se/wave0000.wd", ps2fix.make_wd(bank=0))
        banks[SE]["slot_wd"] = [{"file": "se/wave0000.wd", "slot": 2}]
        with open(os.path.join(self.root, "ps2_banks.json"), "w", encoding="utf-8") as f:
            json.dump(banks, f)
        c = self.cache()
        self.assertEqual(c.sources(SE), [self.src["seb"], self.src["wd"], "kh2_first/original/se/wave0000.wd"])
        w = c.sound_wds(SE, 0)
        self.assertEqual(sorted(w), ["own", "se/wave0000.wd"])
        self.assertEqual((w["own"].bank_id, w["se/wave0000.wd"].bank_id), (7, 0))

    def test_loop_flag_from_render(self):
        b = self.cache().get(SE)[1]
        self.assertTrue(ps2snd.loop_flag_from_render(b.seb.raw(2), SE + "#2"))     # ends in an endless jump
        self.assertFalse(ps2snd.loop_flag_from_render(b.seb.raw(0), SE + "#0"))

    def test_miner_never_parses_se_bodies(self):
        # P3: with -PS2Sfx off no SE body is parsed: an unknown opcode in one does not stop the miner
        bad = ps2fix.make_sound([bytes([0, 0x01])], wd=7)
        _put(self.root, self.src["seb"], ps2fix.make_seb([bad, None, bad], bank=500))
        c = self.cache()
        self.assertEqual(kh2snd.sound_record(c, SE + "#0")["_loop_flag"], False)
        sys.path.insert(0, MINE)
        import mine_sounds
        self.assertIn(SE + "#2", mine_sounds.full_table(self.root, c))
        with self.assertRaises(SebError):
            ps2snd.loop_flag_from_render(c.get(SE)[1].seb.raw(0), SE + "#0")     # it fails at render instead

    def test_vsb_empty_slots_keep_ids(self):
        k = kh2bin.Kh2(self.root)
        with redirect_stdout(self.out):
            self.assertEqual(kh2bin.voice_cues(k, "hb0_test"), {0: 0, 1: 1, 2: None, 3: 3})
        r = kh2snd.sound_record(self.cache(), VOICE + "#3")
        self.assertTrue(r["file"].endswith("/003.wav"))
        self.assertEqual(r["file"], "voice/us/battle/hb0_test/003.wav")
        self.assertEqual((r["codec"], r["rate"], r["channels"], r["volume"], r["stream"], r["subsong"]),
                         ("ps2vag", 22050, 1, 1.0, 3, 4))
        self.assertEqual(r["scd"], self.src["vsb"])

    def test_summon_type34_keeps_rate(self):
        r = kh2snd.sound_record(self.cache(), SUMMON + "#0")
        self.assertEqual((r["rate"], r["channels"], r["scd"]), (48000, 1, self.src["bar"]))
        self.assertIsNone(kh2snd.sound_record(self.cache(), SUMMON + "#1"))

    def test_unproven_bank_absent(self):
        c = self.cache()
        self.assertEqual(c.get(UNPROVEN), (None, None))
        self.assertEqual(c.get("se/se999.win32.scd"), (None, None))  # not in the map at all
        self.assertIsNone(kh2snd.sound_record(c, UNPROVEN + "#0"))
        c.get(UNPROVEN)
        self.assertEqual(self.out.getvalue().count("ps2 bank not used (unproven): " + UNPROVEN), 1)

    def test_max_id_and_excluded_absent_and_listed(self):
        """project decision: ids >= max_id or in excluded_ids are absent on the PS2 path and listed"""
        c = self.cache()
        _, b = c.get(CAPPED)
        self.assertEqual(b.snd_offs, [1, 0, 1, 0])
        self.assertTrue(b.playable(0))
        self.assertIsNone(kh2snd.sound_record(c, CAPPED + "#1"))
        self.assertIsNone(kh2snd.sound_record(c, CAPPED + "#3"))
        log = self.out.getvalue()
        self.assertIn("ps2 sound left out (excluded id): %s#1" % CAPPED, log)
        self.assertIn("ps2 sound left out (id >= max_id 3): %s#3" % CAPPED, log)
        self.assertEqual(sorted(c.left), [CAPPED + "#1", CAPPED + "#3"])
        self.assertIsNone(kh2snd.sound_record(c, CAPPED + "#6"))  # past the PC bank too: not a loss, not listed
        self.assertIsNone(kh2snd.sound_record(c, VOICE + "#4"))
        self.assertEqual(sorted(c.left), [CAPPED + "#1", CAPPED + "#3"])

    def test_voice_reference_left_out_listed(self):
        c = self.cache()
        _, b = c.get(VOICE)
        b.excluded.add(2)  # as if the PC had cue 2 and the PS2 slot is empty (pattern differs)
        cues = ps2snd.voice_cues(c, "hb0_test")
        self.assertIsNone(cues[2])
        self.assertTrue(cues.leave_out(2))
        self.assertFalse(cues.leave_out(1))
        self.assertEqual(c.left, {VOICE + "#2": "excluded id"})

    def test_ps2_left_out_lists_referenced_keys(self):
        import mine_sounds
        c = self.cache()
        tables = {"actors": {"a": {"slots": {"0": {"triggers": [{"sounds": [SE + "#0", CAPPED + "#3"]}]}}}}}
        lines = []
        mine_sounds.ps2_left_out(c, {SE + "#0": {}}, tables, {"e": {"sounds": [UNPROVEN + "#4"]}}, {}, log=lines.append)
        self.assertEqual(sorted(c.left), sorted([CAPPED + "#3", UNPROVEN + "#4"]))
        self.assertIn("ps2: 2 sound references left out", lines[-1])

    def test_phantoms_are_the_bank_level_losses(self):
        """fix round 1: every id the PS2 path drops (P4 why) is a phantom the trace offers the sfx tools"""
        ph = self.cache().phantoms()
        self.assertEqual({k: v[0] for k, v in ph.items()},
                         {CAPPED + "#1": "excluded id", CAPPED + "#3": "id >= max_id 3", CAPPED + "#4": "id >= max_id 3",
                          CAPPED + "#5": "id >= max_id 3", UNPROVEN + "#0": "unproven bank",
                          UNPROVEN + "#1": "unproven bank"})
        self.assertEqual(ph[CAPPED + "#1"][1], {"file": "se/se729/001.wav", "rate": 48000, "channels": 2, "volume": 1.0})

    def test_bank_summary_logged_once(self):
        c = self.cache()
        c.bank_summary()
        c.bank_summary()
        log = self.out.getvalue()
        self.assertEqual(log.count("ps2 bank %s: 4 ids absent on the PS2 path" % CAPPED), 1)
        self.assertIn("excluded [1]", log)
        self.assertIn("ids 3..5 >= max_id 3", log)
        self.assertNotIn("ps2 bank %s:" % SE, log)

    def test_tool_only_lookups_listed(self):
        """fix round 1: a sound only an sfx tool asks for (not named in the mined sections) that the PS2 path drops
        (excluded id, id >= max_id) is left out of the recipe and listed"""
        import mine_sounds
        seen = {}

        def fake_trace(work, full, *a):
            seen.update(full)
            return ["se/se500/000.wav", "se/se729/001.wav", "se/se729/003.wav", "se/se500/002.wav"]

        old = mine_sounds.trace, mine_sounds.LVUP_WAV
        mine_sounds.trace, mine_sounds.LVUP_WAV = fake_trace, "se/se500/002.wav"
        try:
            c = self.cache()
            lines = []
            sounds, sha = mine_sounds.mine(self.root, {"actors": {}, "motions": {}}, {}, {}, "t", "s",
                                           os.path.join(self.tmp, "w"), cache=c, log=lines.append)
        finally:
            mine_sounds.trace, mine_sounds.LVUP_WAV = old
        self.assertIn(CAPPED + "#1", seen)   # the tools were offered the phantoms
        self.assertEqual(list(sounds), [SE + "#0", SE + "#2"])
        self.assertEqual(c.left[CAPPED + "#1"], "excluded id")
        self.assertEqual(c.left[CAPPED + "#3"], "id >= max_id 3")
        self.assertIn("ps2 sound left out (excluded id): %s#1" % CAPPED, self.out.getvalue())
        self.assertIn("ps2: 2 sound references left out", lines[-1])

    def test_listed_sha_from_kit_list(self):
        """project decision: the gate's sha256 comes from kh2_files_ps2.json, not from the files"""
        c = self.cache()
        self.assertEqual(sorted(c.sources(SE)), sorted([self.src["seb"], self.src["wd"]]))
        with open(os.path.join(self.root, *self.src["seb"].split("/")), "rb") as f:
            want = _sha(f.read())
        self.assertEqual(c.listed_sha(self.src["seb"]), want)
        with self.assertRaises(SystemExit):
            c.listed_sha("kh2_first/original/se/nothing.seb")

    def test_banks_differ_from_kit_list(self):
        with open(self.kit, encoding="utf-8") as f:
            lst = json.load(f)
        lst["banks"][SE]["max_id"] = 2
        with open(self.kit, "w", encoding="utf-8") as f:
            json.dump(lst, f)
        with self.assertRaises(SystemExit):
            self.cache().listed_sha(self.src["seb"])

    def test_proven_bank_without_source_fails(self):
        os.remove(os.path.join(self.root, *self.src["vsb"].split("/")))
        with self.assertRaises(SystemExit):
            self.cache().get(VOICE)

    def test_a_bank_number_of_four_digits(self):
        """se3315, the event sounds of the Organization's scenes (D-BOSS-607)"""
        rel = "se/se3315.win32.scd"
        seb = _put(self.root, "kh2_first/original/se/se3315.seb", ps2fix.make_seb([ps2fix.make_sound([ps2fix.seq((0, "end"))], wd=8)], bank=3315))
        c = self.cache()
        c.banks[rel] = {"kind": "se", "proven": True, "max_id": 1, "excluded_ids": [], "count": 1, "seb": {"file": seb.split("/original/")[1], "ps2": "KH2/se/se3315.seb"},
                        "wd": {"file": "se/wave0008.wd", "ps2": "KH2/se/wave0008.wd"}}
        self.assertEqual(c.get(rel)[1].seb.bank, 3315)

    def test_seb_bank_of(self):
        self.assertEqual(ps2snd.seb_bank_of(ps2fix.make_seb([b"\x01\0\0"], bank=526)), 526)
        self.assertIsNone(ps2snd.seb_bank_of(b"ORIGIN\0\0" + b"\0" * 40))

    def test_full_table_through_cache(self):
        sys.path.insert(0, MINE)
        import mine_sounds
        full = mine_sounds.full_table(self.root, self.cache())
        self.assertEqual(sorted(full), sorted([SE + "#0", SE + "#2", VOICE + "#0", VOICE + "#1", VOICE + "#3",
                                               SUMMON + "#0", CAPPED + "#0", CAPPED + "#2"]))
        self.assertEqual(self.out.getvalue().count("left out"), 0)  # the full table lists nothing

    def test_icon_widths_optional(self):
        import mine_misc
        self.assertEqual(mine_misc.hud_icon_widths(None, ps2=True, log=lambda m: self.out.write(m + "\n")), [])
        self.assertIn("hud: PS2 source, icon_widths left out (GMod does not use them)", self.out.getvalue())

    def test_kbhitse_reads_ps2_bank_at_8(self):
        sys.path.insert(0, os.path.join(SB, "fx"))
        import kbhitse
        _put(self.root, "kh2_first/original/obj/W_EX010_P0.a.us",
             ps2fix.make_bar([(31, b"se\0\0", ps2fix.make_seb([b"\x01\0\0"], bank=526))]))
        self.assertEqual(kbhitse.set_banks(self.root), {"p0": 526})

    def test_voice_gain_scales_pcm(self):
        # plan Task 13: VOICE_GAIN is applied to the decoded voice wav (rounded, clipped), rate and header kept
        import struct
        sys.path.insert(0, os.path.join(SB, "sounds"))
        import build_sounds
        w = os.path.join(self.tmp, "v.wav")
        with wave.open(w, "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(22050)
            f.writeframes(struct.pack("<5h", 0, 1000, -1001, 30000, -32768))
        build_sounds.scale_wav(w, 0.5)
        with wave.open(w) as f:
            self.assertEqual((f.getframerate(), f.getnchannels(), f.getnframes()), (22050, 1, 5))
            self.assertEqual(struct.unpack("<5h", f.readframes(5)), (0, 500, -500, 15000, -16384))
        build_sounds.scale_wav(w, 4.0)
        with wave.open(w) as f:
            self.assertEqual(struct.unpack("<5h", f.readframes(5)), (0, 2000, -2000, 32767, -32768))
        # the high-pass, stereo interleaved, a = 0.995 ** (48000 / 24000) = 0.990025 at 24 kHz
        with wave.open(w, "wb") as f:
            f.setnchannels(2)
            f.setsampwidth(2)
            f.setframerate(24000)
            f.writeframes(struct.pack("<6h", 1000, -2000, 1000, -2000, 1000, -2000))
        build_sounds.scale_wav(w, 1.0, 0.995)
        a = 0.995 ** 2
        with wave.open(w) as f:
            self.assertEqual(struct.unpack("<6h", f.readframes(3)),
                             (1000, -2000, round(1000 * a), round(-2000 * a), round(1000 * a * a), round(-2000 * a * a)))

    def test_voice_gain_by_the_clips_own_volume(self):
        # D-BOSS-499: a VAG's u32 at +0x1C holds the clip's volume (low 7 bits). The four new bosses' lines get it, at the level the PS2 plays a fight's lines at; everybody else keeps VOICE_GAIN
        import math
        import struct
        sys.path.insert(0, os.path.join(SB, "sounds"))
        import build_sounds as b

        def vag(v):
            return b"VAGp" + b"\0" * 24 + struct.pack(">I", v) + b"\0" * 32
        for who in ("n_roxas", "n_axel_re", "sephiroth", "hb0_sora", "genie"):
            self.assertEqual(b.voice_gain("voice/us/battle/%s/003.wav" % who, vag(0x1E4)), b.VOICE_GAIN)
        for who in ("n_berserker", "n_dragoon", "n_sniper", "n_larxene"):
            loud, soft, none = (b.voice_gain("voice/us/battle/%s/003.wav" % who, vag(v)) for v in (0x1FF, 0x1C6, 0))
            self.assertAlmostEqual(loud / soft, 127 / 70)
            self.assertTrue(6.0 < 20 * math.log10(loud / b.VOICE_GAIN) < 6.5, loud)  # (FOOTAGE: his own fights on the PS2)
            self.assertLess(loud, 1.0)          # nothing clips
            self.assertEqual(none, b.VOICE_GAIN)    # no volume in it: as before

    def test_voice_gauss_tone(self):
        # plan Task 13: gauss_wav gives a 22050 Hz voice the SPU2 interpolation's tone: 500 Hz kept, 8 kHz about -7 dB
        import numpy as np
        sys.path.insert(0, os.path.join(SB, "sounds"))
        import build_sounds
        t = np.arange(22050) / 22050.0
        for hz, lo, hi in ((500, -0.2, 0.05), (8000, -7.6, -6.5)):
            w = os.path.join(self.tmp, "g%d.wav" % hz)
            with wave.open(w, "wb") as f:
                f.setnchannels(1)
                f.setsampwidth(2)
                f.setframerate(22050)
                f.writeframes(np.round(10000 * np.sin(2 * np.pi * hz * t)).astype("<i2").tobytes())
            build_sounds.gauss_wav(w)
            with wave.open(w) as f:
                self.assertEqual((f.getframerate(), f.getnframes()), (22050, 22050))
                y = np.frombuffer(f.readframes(22050), dtype="<i2").astype(float)[1000:-1000]
            db = 20 * np.log10(np.sqrt(2 * np.mean(y * y)) / 10000)
            self.assertTrue(lo <= db <= hi, (hz, db))

    def test_voice_post_one_pass_and_short_clip(self):
        # fix round 2 (reviewer): the tone, high-pass and gain in one float pass, rounded once; a clip shorter than
        # the 63-tap FIR keeps its length
        import numpy as np
        sys.path.insert(0, os.path.join(SB, "sounds"))
        import build_sounds
        from ps2 import pitch, render
        x = (np.random.default_rng(2).uniform(-1, 1, 3000) * 12000).round()
        for n in (3000, 20):
            w = os.path.join(self.tmp, "p%d.wav" % n)
            with wave.open(w, "wb") as f:
                f.setnchannels(1)
                f.setsampwidth(2)
                f.setframerate(22050)
                f.writeframes(x[:n].astype("<i2").tobytes())
            build_sounds.voice_post(w, 0.3236, 0.995, True)
            with wave.open(w) as f:
                self.assertEqual(f.getnframes(), n)
                got = np.frombuffer(f.readframes(n), dtype="<i2")
            h = pitch.gauss_fir(pitch.voice_pitch(22050))
            y = np.convolve(x[:n], h, "full")[len(h) // 2:len(h) // 2 + n]
            y = render._highpass(y[:, None], 0.995 ** (48000 / 22050.0))[:, 0]
            np.testing.assert_array_equal(got, np.clip(np.round(y * 0.3236), -32768, 32767).astype("<i2"))

    @unittest.skipUnless(os.path.isfile(VGM), "kit vgmstream-cli missing")
    def test_build_sounds_ps2vag(self):
        recipe = {"version": 1, "note": "", "actors": {}, "effects": {}, "system": {}, "motions": {},
                  "hud": {"font_widths": [], "icon_widths": []}, "sounds": {}}
        c = self.cache()
        for key in (VOICE + "#0", VOICE + "#3", SE + "#0"):
            r = kh2snd.sound_record(c, key)
            r.pop("_loop_flag")
            recipe["sounds"][key] = r
        recipe["scd_sha256"] = {s: c.listed_sha(s) for k in recipe["sounds"] for s in c.sources(k.split("#")[0])}
        rp = os.path.join(self.tmp, "recipe.json")
        with open(rp, "w", encoding="utf-8") as f:
            json.dump(recipe, f)
        out = os.path.join(self.tmp, "sounds")
        p = subprocess.run([sys.executable, "-E", "-P", os.path.join(SB, "sounds", "build_sounds.py"), "--recipe", rp,
                            "--kh2", self.root, "--out", out, "--vgmstream", VGM, "--jobs", "1"],
                           capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        for n in ("000", "003"):
            with wave.open(os.path.join(out, "kh2_sfx", "voice", "us", "battle", "hb0_test", n + ".wav")) as w:
                self.assertEqual((w.getframerate(), w.getnchannels()), (22050, 1))
        self.assertFalse(os.path.exists(os.path.join(out, "kh2_sfx", "se", "se500", "000.wav")))
        self.assertIn("ps2 sound effects: 1 skipped (--ps2-sfx off)", p.stdout)
        self.assertFalse(os.path.exists(out + ".ps2vag"))    # --ps2-sfx: test_ps2_render.py (Task 11)


class FakeCtx:
    """just enough of sb.Ctx for steps/sounds.mine / build"""
    def __init__(self, tmp, cfg):
        self.cfg, self.work, self.out, self.kh2, self.tools = cfg, tmp, tmp, os.path.join(tmp, "kh2"), SB
        self.snd_mode, self.calls = "recipe", []

    def workp(self, rel):
        return os.path.join(self.work, *rel.split("/"))

    def need(self, p):
        pass

    def copy(self, a, b):
        pass

    def log(self, m):
        pass

    def sndroot(self):
        return self.workp("sounds")

    def py(self, script, *args):
        self.calls.append((os.path.basename(script), list(args)))
        if "--out" in args:
            with open(args[list(args).index("--out") + 1], "w") as f:
                f.write("{}")


class StepTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        sys.path.insert(0, SB)
        sys.path.insert(0, os.path.join(SB, "steps"))
        import sb  # noqa: F401
        import sounds
        self.sounds = sounds

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_mine_src_has_ps2_modules(self):
        self.assertIn("sounds/mine/ps2snd.py", self.sounds.MINE_SRC)
        for n in ("kit/kh2_files_ps2.json", "../ps2/seb.py", "../ps2/vsb.py", "../ps2/render.py"):
            self.assertIn(n, self.sounds.MINE_SRC_PS2)
        for n in self.sounds.MINE_SRC + self.sounds.MINE_SRC_PS2:
            self.assertTrue(os.path.isfile(os.path.join(SB, n)), n)

    def test_pc_miner_does_not_load_ps2_or_numpy(self):
        # final review minor: the PC miner and kbhitse import builder/ps2 (and numpy) only on the PS2 branch
        import subprocess
        code = ("import sys; sys.path[:0] = [%r, %r, %r]; import kbhitse, mine_recipe, kh2snd, mine_sounds; "
                "print(sorted(m for m in sys.modules if m == 'numpy' or m == 'ps2' or m.startswith('ps2.')))"
                % (os.path.join(SB, "fx"), os.path.join(SB, "sounds", "mine"), SB))
        r = subprocess.run([sys.executable, "-I", "-c", code], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.strip(), "[]")

    def test_pc_mine_tag_ignores_ps2_only_files(self):
        # final review minor: a PS2-only or dev-only file (proof, trigger tools, the PS2 list) does not re-mine a PC tree
        import glob
        listed = set(self.sounds.MINE_SRC) | set(self.sounds.MINE_SRC_PS2)
        for p in glob.glob(os.path.join(SB, "..", "ps2", "*.py")):
            n = "../ps2/" + os.path.basename(p)
            self.assertNotIn(n, self.sounds.MINE_SRC)
            if os.path.basename(p) in ("proof.py", "recproof.py", "sndtrig.py", "pine.py"):
                self.assertNotIn(n, listed)
        pc, ps2 = FakeCtx(self.tmp, {}), FakeCtx(self.tmp, {"source": "ps2"})
        self.assertNotEqual(self.sounds.mine_tag(pc), self.sounds.mine_tag(ps2))   # the PS2 tag adds MINE_SRC_PS2

    def test_mine_ps2_without_exe(self):
        ctx = FakeCtx(self.tmp, {"source": "ps2"})
        self.sounds.mine(ctx)
        script, args = ctx.calls[0]
        self.assertEqual(script, "mine_recipe.py")
        self.assertIn("--ps2", args)
        self.assertNotIn("--exe", args)

    def test_mine_pc_still_needs_exe(self):
        with self.assertRaises(SystemExit):
            self.sounds.mine(FakeCtx(self.tmp, {}))

    def test_build_passes_ps2_sfx(self):
        ctx = FakeCtx(self.tmp, {"source": "ps2", "ps2_sfx": True})
        with open(self.sounds.recipe_path(ctx), "w") as f:
            f.write("{}")
        self.sounds.build(ctx)
        self.assertIn("--ps2-sfx", ctx.calls[0][1])
        self.assertTrue(self.sounds.mode_tag(ctx).endswith(" ps2sfx"))
        ctx2 = FakeCtx(self.tmp, {})
        self.sounds.build(ctx2)
        self.assertNotIn("--ps2-sfx", ctx2.calls[0][1])

    def test_sfx_switch_reruns_sounds_build(self):
        # Task 13 Step 5 (reviewer minor): the ps2_sfx state is part of sounds_build's done marker (sounds_mode.txt),
        # so a work tree built with -NoPS2Sfx and rebuilt with the default (or the other way) re-runs the step
        off = FakeCtx(self.tmp, {"source": "ps2"})
        with open(self.sounds.recipe_path(off), "w") as f:
            f.write("{}")
        self.sounds.build(off)                                   # -NoPS2Sfx build
        on = FakeCtx(self.tmp, {"source": "ps2", "ps2_sfx": True})
        self.assertFalse(self.sounds.stale(off))
        self.assertTrue(self.sounds.stale(on))                   # default build now: re-run
        self.sounds.build(on)
        self.assertFalse(self.sounds.stale(on))
        self.assertTrue(self.sounds.stale(off))                  # and back

    def test_check_inputs_ps2_skips_exe(self):
        import sb
        kh2 = os.path.join(self.tmp, "kh2")
        _put(kh2, "kh2_first/original/00battle.bin", b"made up")
        cfg = {"kh2": kh2, "fx": "fxrec", "sounds": "recipe", "openkh": self.tmp, "dotnet": self.tmp,
               "fxcache": self.tmp}
        with open(os.path.join(self.tmp, "OpenKh.Kh2.dll"), "wb") as f:
            f.write(b"x")
        with self.assertRaises(SystemExit) as e:
            sb.check_inputs(dict(cfg))
        self.assertIn("kh2exe", str(e.exception))
        sb.check_inputs(dict(cfg, source="ps2"))
        with self.assertRaises(SystemExit):
            sb.check_inputs(dict(cfg, source="ps3"))


if __name__ == "__main__":
    unittest.main()
