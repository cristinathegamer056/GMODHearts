"""builder/gmod/musicdata.py: the cut music files of a bake -> the addon's sound/kh2sora_music + gen/music.lua. No KH2 data here.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_musicdata.py
"""
import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from gmod import musicdata  # noqa: E402

TRACK = {"rate": 48000, "loop_start": 3000, "loop_len": 7000, "intro_len": 10000}


class MusicData(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.bake, self.out = (os.path.join(self.tmp.name, n) for n in ("bake", "addon"))
        self.src = os.path.join(self.bake, "music")
        os.makedirs(self.src)
        for n in ("052", "053"):
            for p in "il":
                with open(os.path.join(self.src, f"{n}_{p}.ogg"), "wb") as f:
                    f.write(b"OggS" + n.encode() + p.encode())
        self.j = {"v": 1, "sets": [{"id": "tt", "name": "Twilight Town", "field": "052", "battle": "053"}],
                  "tracks": {"052": dict(TRACK), "053": dict(TRACK)}}
        self.dst = os.path.join(self.out, "sound", "kh2sora_music")
        self.gen = os.path.join(self.out, "lua", "kh2sora", "gen", "music.lua")

    def tearDown(self):
        self.tmp.cleanup()

    def build(self):
        with open(os.path.join(self.src, "music.json"), "w", encoding="utf-8") as f:
            json.dump(self.j, f)
        lines = []
        return musicdata.build(self.bake, self.out, log=lines.append), lines

    def test_writes_files_and_table(self):
        r, lines = self.build()
        self.assertEqual((r, len(lines)), ("ok", 1))
        self.assertEqual(sorted(os.listdir(self.dst)), ["052_i.ogg", "052_l.ogg", "053_i.ogg", "053_l.ogg"])
        with open(self.gen, encoding="ascii") as f:
            t = f.read()
        self.assertIn('sets={{battle="053",field="052",id="tt",name="Twilight Town"}},', t)
        self.assertIn('["052"]={intro="sound/kh2sora_music/052_i.ogg",loop="sound/kh2sora_music/052_l.ogg",'
                      "loop_len=7000,loop_start=3000,rate=48000}", t)

    def test_a_disc_build_says_its_songs_carry_the_games_volume(self):
        from ps2 import bgm
        for source, want in (("source: PC Epic F9758C77", None), ("source: PS2 SLPM-66675 VER 1.01 c748c4a2", "level=0.75,\n")):
            with open(os.path.join(self.bake, "build-info.txt"), "w", encoding="utf-8") as f:
                f.write(source + "\nmore\n")
            self.build()
            with open(self.gen, encoding="ascii") as f:
                t = f.read()
            self.assertEqual("level=" in t, want is not None, source)
            self.assertIn(want or "", t)
        self.assertEqual(musicdata.PS2_LEVEL, bgm.LEVEL / 0x4000)               # what bgm.py renders them at

    def test_no_music_removes_the_old_one(self):
        self.build()
        os.makedirs(os.path.join(self.out, "sound", "kh2sora"))
        os.remove(os.path.join(self.src, "music.json"))
        lines = []
        self.assertEqual(musicdata.build(self.bake, self.out, log=lines.append), "no music")
        self.assertEqual(len(lines), 1)
        self.assertFalse(os.path.exists(self.dst) or os.path.exists(self.gen))
        self.assertTrue(os.path.isdir(os.path.join(self.out, "sound", "kh2sora")))   # the sound effects' folder is not ours

    def test_a_loop_from_the_first_sample(self):
        self.j["tracks"]["052"].update(loop_start=0)                   # a player's changed music may loop from its start
        self.assertEqual(self.build()[0], "ok")

    def test_bad_data_is_refused(self):
        for change in (lambda j: j["sets"][0].update(field="../x"), lambda j: j["sets"][0].update(battle="099"),
                       lambda j: j["tracks"]["052"].update(loop_len=0), lambda j: j.update(sets=[])):
            good = json.loads(json.dumps(self.j))
            change(self.j)
            with self.assertRaises(ValueError):
                self.build()
            self.j = good
        os.remove(os.path.join(self.src, "053_l.ogg"))
        with self.assertRaises(OSError):
            self.build()
        self.assertFalse(os.path.exists(self.gen))                     # the table comes last: never a table without its files


if __name__ == "__main__":
    unittest.main()
