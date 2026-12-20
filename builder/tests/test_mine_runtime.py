"""fx plan task 5 fix round 1: the sound miner also selects the sounds the GMod runtime plays itself (not through an sfx
tool), so the bake has their clips: the Guard spark's effect rows system.11 / 12 / 13 (gen/sounds.lua "effects").
Made-up numbers only (no KH2 bytes). Run from the repo root:
  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_mine_runtime.py
"""
import os
import shutil
import sys
import tempfile
import unittest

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


class RuntimeSounds(unittest.TestCase):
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
            old = mine_sounds.trace, mine_sounds.full_table, mine_sounds.LVUP_WAV
            mine_sounds.trace = lambda *a: ["se/se000/009.wav", "se/se000/007.wav"]
            mine_sounds.full_table = lambda kh2, cache: full
            mine_sounds.LVUP_WAV = "se/se000/001.wav"
            try:
                sounds, _ = mine_sounds.mine(tmp, {"actors": {"15": {"hits": {"1": {"sounds": [BANK + "#10"]}}}}, "motions": {}}, EFFECTS, {}, "t", "s",
                                             os.path.join(tmp, "w"), cache=type("C", (), {"c": {}})(), log=lambda m: None)
            finally:
                mine_sounds.trace, mine_sounds.full_table, mine_sounds.LVUP_WAV = old
            self.assertEqual(list(sounds), [BANK + "#9", BANK + "#7", BANK + "#1", BANK + "#8", BANK + "#10"])
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_wall_clank_is_a_recipe_sound(self):
        """fx task 6 M4: se500 #10 (the Keyblade wall rebound's clank) is selected even when no tool traces it, and is no
        longer dropped as a tool extra, so gen/sounds.lua gets effects.wall"""
        key = "se/se500.win32.scd#10"
        self.assertEqual(mine_sounds.RUNTIME_KEYS, (key,))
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


if __name__ == "__main__":
    unittest.main()
