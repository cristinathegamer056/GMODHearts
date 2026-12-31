"""fx plan task 5 fix round 1: the sound miner also selects the sounds the GMod runtime plays itself (not through an sfx
tool), so the bake has their clips: the Guard spark's effect rows system.11 / 12 / 13 (gen/sounds.lua "effects").
Made-up numbers only (no KH2 bytes). Run from the repo root:
  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_mine_runtime.py
"""
import os
import shutil
import struct
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
MINE = os.path.join(os.path.dirname(HERE), "sorabuild", "sounds", "mine")
sys.dont_write_bytecode = True
sys.path.insert(0, MINE)
import mine_sounds  # noqa: E402

BANK = "se/se000.win32.scd"


def rec(i):
    return {"file": "se/se000/%03d.wav" % i, "rate": 48000, "channels": 1, "volume": 1.0, "_loop_flag": False,
            "scd": "kh2_first/original/" + BANK, "stream": i, "subsong": i + 1, "codec": "adpcm"}


EFFECTS = {"system.11": {"sounds": [BANK + "#8"], "se": 8, "wait": 0.0},
           "system.12": {"sounds": [BANK + "#7"], "se": 7, "wait": 0.0},
           "system.13": {"sounds": [BANK + "#7"], "se": 7, "wait": 0.0},
           "fire_1.0": {"sounds": [BANK + "#9"], "se": 9, "wait": 0.1}}


def made_scd(sounds, streams):
    """a PC sound bank: sounds = the audio stream of each sound, streams = the SCD codec of each (None = an empty slot). An ADPCM stream
    has one 14-byte mono block whose first sample is its own number"""
    hs, ns, na = 0x30, len(sounds), len(streams)
    osnd = hs + 0x20
    otrk = osnd + 4 * ns
    oaud = otrk + 4
    d, tail = bytearray(oaud + 4 * na), b""

    def put(b):
        nonlocal tail
        at, tail = len(d) + len(tail), tail + b
        return at
    d[:8] = b"SEDBSSCF"
    struct.pack_into("<I", d, 8, 3)
    struct.pack_into("<H", d, 0x0E, hs)
    struct.pack_into("<HHHHII", d, hs, ns, 1, na, 0, otrk, oaud)
    for i, a in enumerate(sounds):
        struct.pack_into("<I", d, osnd + 4 * i, put(struct.pack("<BBBBHHf4x", 1, 0, 0, 0, 0, 0, 1.0) + struct.pack("<HH", 0, a)))
    for i, codec in enumerate(streams):
        if codec is not None:
            fmt = struct.pack("<HHIIHHH", 2, 1, 22050, 0, 14, 4, 8) + struct.pack("<HHhh", 8, 1, 256, 0)
            block = struct.pack("<Bhhh7x", 0, 16, i, i)
            struct.pack_into("<I", d, oaud + 4 * i, put(struct.pack("<IIIIIIIHH", len(block), 1, 22050, codec, 0, 0, 0, 0, 0) + fmt + block))
    return bytes(d) + tail


class MoreStreamsThanSounds(unittest.TestCase):
    """the audio table has its own length, the header's third count (n_roxas: 30 sounds, 37 streams, DATA)"""
    SOUNDS, STREAMS = (0, 4, 3), (12, None, 6, 12, 6)

    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.path = os.path.join(self.tmp, "b.scd")
        with open(self.path, "wb") as f:
            f.write(made_scd(self.SOUNDS, self.STREAMS))

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_every_sound_is_found(self):
        import kh2snd
        s = kh2snd.Scd(self.path)
        self.assertEqual(s.streams, [(0, 12), (2, 6), (3, 12), (4, 6)])
        self.assertEqual([s.playable(i) and s.playable(i)[1] for i in range(3)], [0, 4, 3])
        self.assertEqual([s.subsong[a] for a in self.SOUNDS], [1, 4, 3], "vgmstream's numbers: the empty slot has none")

    def test_adpcm_stream_past_the_sound_count(self):
        import mkextra
        ch, rate, ba, coefs, data = mkextra.scd_stream(self.path, 3)
        self.assertEqual((ch, rate, ba, len(data)), (1, 22050, 14, 14))
        self.assertEqual(struct.unpack_from("<h", mkextra.decode_msadpcm(ch, ba, coefs, data))[0], 3)


class RuntimeSounds(unittest.TestCase):
    """which sounds; how a bank's sounds are played (TRACK_BANKS) is asked of the real bank: test_scdtracks.py"""
    def setUp(self):
        p = mock.patch.object(mine_sounds, "TRACK_BANKS", ())
        p.start()
        self.addCleanup(p.stop)

    def test_effect_rows_named(self):
        self.assertEqual(mine_sounds.RUNTIME_EFFECTS[:3], ("system.11", "system.12", "system.13"))   # the rest: test_gmod_items.py
        for n in ("valor.15", "valor.17", "master.20", "master.29", "master.31"):   # swings' effects no sfx tool asks for (s9)
            self.assertIn(n, mine_sounds.RUNTIME_EFFECTS)
        self.assertEqual(mine_sounds.RUNTIME_EFFECTS[-5:], ("anti.0", "anti.100", "anti.17", "anti.20", "anti.21"))

    def test_quick_run_sound_selected(self):
        """Quick Run's effect sound (gen/sounds.lua effects.qrun, cl_shots.lua): no sfx tool asks for it, so the recipe named
        it but the bake had no clip. Base and Wisdom share one sound: one wav"""
        eff = {"sora.110": {"sounds": [BANK + "#8"]}, "wisdom.110": {"sounds": [BANK + "#8"]}}
        self.assertEqual(mine_sounds.runtime_wavs(eff, {BANK + "#8": rec(8)}), ["se/se000/008.wav"])

    def test_roxas_voice_selected(self):
        """the Roxas skin: every clip of his rows (the tools ask for 21 only: he was silent at his death and his finishers)"""
        rows = {"2": {"choices": [{"vsb": 14, "sound": BANK + "#8"}, {"vsb": 13, "sound": BANK + "#7"}]},
                "3": {"choices": [{"vsb": -3}, {"vsb": 31, "sound": BANK + "#99"}]}, "33": {"choices": [{"vsb": 13, "sound": BANK + "#7"}]}}
        full = {BANK + "#%d" % i: rec(i) for i in (7, 8, 9)}
        self.assertEqual(mine_sounds.voice_wavs({"20": {"vtbl": rows}, "1": {"vtbl": {"0": {"choices": [{"sound": BANK + "#9"}]}}}}, full),
                         ["se/se000/007.wav", "se/se000/008.wav"])
        self.assertEqual(mine_sounds.voice_wavs({}, full), [])

    def test_anti_hits_selected(self):
        """Anti Form's hits have a bank of their own (503): no sfx tool asks for it. Each clip once, by cue; a sound KH2 has not got
        gives nothing; another actor's hits are the tools' business"""
        hits = {"456": {"sounds": [BANK + "#9"]}, "457": {"sounds": [BANK + "#7"]}, "458": {"sounds": [BANK + "#9"]},
                "459": {"sounds": [BANK + "#99"]}, "460": {"sounds": []}}
        full = {BANK + "#%d" % i: rec(i) for i in (7, 8, 9)}
        self.assertEqual(mine_sounds.hit_wavs({"15": {"hits": hits}, "10": {"hits": {"1": {"sounds": [BANK + "#8"]}}}}, full),
                         ["se/se000/007.wav", "se/se000/009.wav"])
        self.assertEqual(mine_sounds.hit_wavs({}, full), [])

    def test_quick_run_sound_selected(self):
        """Quick Run's effect sound (gen/sounds.lua effects.qrun, cl_shots.lua): no sfx tool asks for it, so the recipe named
        it but the bake had no clip. Base and Wisdom share one sound: one wav"""
        eff = {"sora.110": {"sounds": [BANK + "#8"]}, "wisdom.110": {"sounds": [BANK + "#8"]}}
        self.assertEqual(mine_sounds.runtime_wavs(eff, {BANK + "#8": rec(8)}), ["se/se000/008.wav"])

    def test_runtime_wavs(self):
        full = {BANK + "#%d" % i: rec(i) for i in (1, 7, 8, 9)}
        # each wav once, in row order; rows the tools ask for (fire_1.0) are not added here
        self.assertEqual(mine_sounds.runtime_wavs(EFFECTS, full), ["se/se000/008.wav", "se/se000/007.wav"])

    def test_runtime_wavs_missing(self):
        """a row without a sound, a row KH2 has not got, or a sound not in the bank: no wav, no error"""
        eff = {"system.11": {"sounds": [], "se": -1}, "system.12": {"sounds": [BANK + "#99"]}}
        self.assertEqual(mine_sounds.runtime_wavs(eff, {BANK + "#1": rec(1)}), [])

    def test_mine_selects_them(self):
        """mine(): the traced wavs + the runtime ones -> the recipe sounds (once each, after the traced order)"""
        tmp = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(tmp, "kh2_first", "original", "se"))
            with open(os.path.join(tmp, "kh2_first", "original", BANK), "wb") as f:
                f.write(b"x")
            full = {BANK + "#%d" % i: rec(i) for i in (1, 7, 8, 9, 10)}
            full["se/se500.win32.scd#14"] = dict(rec(14), file="se/se500/014.wav")
            old = mine_sounds.trace, mine_sounds.full_table, mine_sounds.LVUP_WAV
            mine_sounds.trace = lambda *a: ["se/se000/009.wav", "se/se000/007.wav"]
            mine_sounds.full_table = lambda kh2, cache: full
            mine_sounds.LVUP_WAV = "se/se000/001.wav"
            try:
                sounds, _ = mine_sounds.mine(tmp, {"actors": {"15": {"hits": {"1": {"sounds": [BANK + "#10"]}}}}, "motions": {}}, EFFECTS, {}, "t", "s",
                                             os.path.join(tmp, "w"), cache=type("C", (), {"c": {}})(), log=lambda m: None)
            finally:
                mine_sounds.trace, mine_sounds.full_table, mine_sounds.LVUP_WAV = old
            self.assertEqual(list(sounds), [BANK + "#9", BANK + "#7", BANK + "#1", BANK + "#8", BANK + "#10", "se/se500.win32.scd#14"])
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_boss_banks_selected(self):
        """plan 5 Task 7: every playable sound of a boss's own banks (no sfx tool knows him), by bank and cue"""
        self.assertEqual(mine_sounds.RUNTIME_BANKS, tuple(k for b in mine_sounds.roster.BOSSES.values()
                                                          for k in ("se/se%d.win32.scd" % mine_sounds.SE_BANK[b.obj], "voice/us/battle/%s.win32.scd" % b.voice)))
        self.assertEqual(mine_sounds.RUNTIME_BANKS[:2], ("se/se393.win32.scd", "voice/us/battle/n_roxas.win32.scd"))
        full = {BANK + "#1": rec(1)}
        for b, i in (("se/se393", 84), ("se/se393", 9), ("voice/us/battle/n_roxas", 9), ("se/se3930", 1)):
            full[b + ".win32.scd#%d" % i] = {"file": "%s/%03d.wav" % (b, i)}
        self.assertEqual(mine_sounds.bank_wavs(full), ["se/se393/009.wav", "se/se393/084.wav", "voice/us/battle/n_roxas/009.wav"])
        self.assertEqual(mine_sounds.bank_wavs({}), [], "a PS2 bank map without them: nothing, no error")

    def test_the_thrown_blades_hit_sound(self):
        """Data Axel plan Task 19: Burst Frontier's blade (DATA 00battle atkp 2033 / 2034, sound 500014) sounds from the bank of the Keyblade that flies
        (EXE): cue 14 of the Kingdom Key's bank and of every bank the tools take the hit cue 12 from (kbhitse.py), once each, by bank"""
        self.assertEqual(mine_sounds.blade_cues(), [11, 14], "11: the Large Body's and the Rapid Thruster's commands (atkp 148, 603)")
        def clip(b, i):
            return "se/se%d.win32.scd#%d" % (b, i), {"file": "se/se%d/%03d.wav" % (b, i)}
        full = dict(clip(b, i) for b in (500, 501, 503, 535, 588) for i in (10, 12, 14) if (b, i) != (588, 14))
        full.update([clip(502, 12)])
        order = ["se/se503/012.wav", "se/se501/012.wav", "se/se502/012.wav", "se/se588/012.wav", "se/se535/010.wav", "se/se503/014.wav"]
        self.assertEqual(mine_sounds.blade_wavs(order, full), ["se/se500/014.wav", "se/se501/014.wav", "se/se503/014.wav"], "535 has no hit cue here; 502, 588 lack it")
        self.assertEqual(mine_sounds.blade_wavs([], {}), [])

    def test_a_boss_without_a_bank_number_is_named(self):
        """his voice is still taken, and the miner's log says whose sounds are missing"""
        roster = mock.patch.dict(mine_sounds.roster.BOSSES, made=mine_sounds.roster.BOSSES["roxas"]._replace(obj="B_MADE"))
        self.assertEqual(mine_sounds.bank_gaps(), [])
        lines, tmp = [], tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(tmp, "kh2_first", "original", "se"))
            with open(os.path.join(tmp, "kh2_first", "original", BANK), "wb") as f:
                f.write(b"x")
            with roster, mock.patch.multiple(mine_sounds, trace=lambda *a, **k: [], full_table=lambda kh2, cache: {BANK + "#1": rec(1)}, LVUP_WAV="se/se000/001.wav"):
                mine_sounds.mine(tmp, {"actors": {}, "motions": {}}, EFFECTS, {}, "t", "s", os.path.join(tmp, "w"), cache=type("C", (), {"c": {}})(), log=lines.append)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
        warned = [ln for ln in lines if "WARNING" in ln]
        self.assertEqual(len(warned), 1, lines)
        self.assertRegex(warned[0], r"^WARNING boss made: .*SE_BANK.*B_MADE")

    def test_wall_clank_is_a_recipe_sound(self):
        """fx task 6 M4: se500 #10 (the Keyblade wall rebound's clank) is selected even when no tool traces it, and is no
        longer dropped as a tool extra, so gen/sounds.lua gets effects.wall"""
        key = "se/se500.win32.scd#10"
        self.assertEqual(mine_sounds.RUNTIME_KEYS[0], key)
        self.assertEqual(mine_sounds.RUNTIME_KEYS[1:8], tuple("se/se000.win32.scd#%d" % n for n in (105, 106, 109, 110, 111, 112, 113)), "the enemies' coming, leaving, end")
        self.assertNotIn(key, mine_sounds.TOOL_EXTRA)
        r = rec(10)
        r.update(file="se/se500/010.wav", scd="kh2_first/original/se/se500.win32.scd")
        full = {BANK + "#1": rec(1), key: r}
        tmp = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(tmp, "kh2_first", "original", "se"))
            for b in ("se000", "se500"):
                with open(os.path.join(tmp, "kh2_first", "original", "se", b + ".win32.scd"), "wb") as f:
                    f.write(b"x")
            old = mine_sounds.trace, mine_sounds.full_table, mine_sounds.LVUP_WAV
            mine_sounds.trace = lambda *a: ["se/se000/001.wav"]
            mine_sounds.full_table = lambda kh2, cache: full
            mine_sounds.LVUP_WAV = "se/se000/001.wav"
            try:
                sounds, _ = mine_sounds.mine(tmp, {"actors": {}, "motions": {}}, {}, {}, "t", "s",
                                             os.path.join(tmp, "w"), cache=type("C", (), {"c": {}})(), log=lambda m: None)
            finally:
                mine_sounds.trace, mine_sounds.full_table, mine_sounds.LVUP_WAV = old
            self.assertIn(key, sounds)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_system_rows_are_recipe_sounds(self):
        """plan 3 Task 7: every "system" row's sound gets a clip even when no tool traces it (boss_finish = se000 #23: the
        recipe had the row, the bake had no wav, so the client played nothing)"""
        full = {BANK + "#%d" % i: rec(i) for i in (1, 23)}
        tmp = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(tmp, "kh2_first", "original", "se"))
            with open(os.path.join(tmp, "kh2_first", "original", BANK), "wb") as f:
                f.write(b"x")
            old = mine_sounds.trace, mine_sounds.full_table, mine_sounds.LVUP_WAV
            mine_sounds.trace = lambda *a: ["se/se000/001.wav"]
            mine_sounds.full_table = lambda kh2, cache: full
            mine_sounds.LVUP_WAV = "se/se000/001.wav"
            system = {"cursor": {"sound": BANK + "#1", "se": 1}, "boss_finish": {"sound": BANK + "#23", "se": 23}}
            try:
                sounds, _ = mine_sounds.mine(tmp, {"actors": {}, "motions": {}}, {}, system, "t", "s",
                                             os.path.join(tmp, "w"), cache=type("C", (), {"c": {}})(), log=lambda m: None)
            finally:
                mine_sounds.trace, mine_sounds.full_table, mine_sounds.LVUP_WAV = old
            self.assertIn(BANK + "#23", sounds)
            self.assertEqual(list(sounds).count(BANK + "#1"), 1)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    unittest.main()
