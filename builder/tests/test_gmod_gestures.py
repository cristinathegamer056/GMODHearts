"""Gestures for Garry's Mod (builder/gmod/gestures.py): the sequences and gen/gestures.lua out of the step's bake. Made-up bakes, no KH2 data; with
GMODSORA_GESTURE_BAKES=<a PC bake's folder>;<a disc bake's> the player's own two are compared."""
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [os.path.join(REPO, "builder"), HERE]
import devpaths   # noqa: E402
from gesture import roster   # noqa: E402
from gmod import gestures, qc   # noqa: E402
from test_gmod_floating import skrp_bytes   # noqa: E402

LUAJIT = next((p for p in (os.path.join(d, "tools", "luajit", "bin", "luajit.exe") for d in (REPO, devpaths.ROOT)) if os.path.isfile(p)), None)
# made-up lengths in GFR and the one it goes back to; not named = played once
HEADS = {"EHE30102E": (30, 14), "EWI10401E": (20, 8), "EPO00002E": (24, 0), "EPO00006E": (16, 0), "EES99701E": (18, 0)}


def addon_plays(src):
    """what core/gesture.lua makes of a gen/gestures.lua: ([the ids it takes, in the menu's order], {every sequence it ever plays})"""
    code = ("package.path = 'addon/kh2sora/lua/?.lua;' .. package.path local G = require('kh2sora.core.gesture') "
            "local gen = G.check(assert(loadstring(io.read('*a')))()) local ids, seqs = {}, {} "
            "for _, r in ipairs(G.LIST) do if gen[r.id] then ids[#ids + 1] = r.id "
            "for _, g in ipairs({ G.start(r.id, 0), G.leave(G.start(r.id, 0), 0, gen) }) do "
            "for t = 0, 3000 do local s, f, _, p = G.at(g, t, gen) assert(f >= 0 and f <= p.len) seqs[s] = true end end end end "
            "local s = {} for n in pairs(seqs) do s[#s + 1] = n end print(table.concat(ids, ' ')) print(table.concat(s, ' '))")
    r = subprocess.run([LUAJIT, "-e", code], input=src, capture_output=True, text=True, cwd=REPO)
    if r.returncode:
        raise AssertionError(r.stderr)
    ids, seqs = r.stdout.splitlines()
    return ids.split(), set(seqs.split())


class Made(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.bake, self.said = t.name, []
        self.gen = os.path.join(t.name, "gen")
        os.makedirs(os.path.join(t.name, "out", "gestures"))
        os.makedirs(self.gen)
        self.rows = {f: {"slot": s, "frames": HEADS.get(f, (12, 12))[0], "back": HEADS.get(f, (12, 12))[1]} for f, s in roster.SLOT.items()}
        self.save()

    def save(self, poses=None):
        self.put("motions.json", json.dumps({"v": 1, "motions": self.rows}).encode())
        self.put("pose.bin", poses or skrp_bytes({r["slot"]: r["frames"] + 1 for r in self.rows.values()}, 6))

    def put(self, name, b):
        with open(os.path.join(self.bake, "out", "gestures", name), "wb") as f:
            f.write(b)

    def load(self, n=6):
        return gestures.load(self.bake, n, self.said.append)

    def lua(self):
        p = os.path.join(self.gen, "gestures.lua")
        if not os.path.isfile(p):
            return None
        with open(p, encoding="ascii") as f:
            return f.read()


class Parts(Made):
    def parts(self, k):
        return self.load()[1][k]["parts"]

    def test_all_twelve(self):
        seqs, t = self.load()
        self.assertEqual((list(t), self.said[1:]), (list(roster.GESTURES), []))
        self.assertEqual({p[0] for g in t.values() for p in g["parts"]}, set(seqs) - set(roster.SCENE))
        for g in t.values():
            for name, length, loop in g["parts"]:
                self.assertEqual(len(seqs[name]), length + 1, name)
                self.assertTrue(loop is False or 0 <= loop < length, "never len: a remainder by 0")
            self.assertTrue(all(p[2] is False for p in g["parts"][:-2]), "only the last or the middle one goes on")

    def test_his_scenes_with_the_organization(self):
        """sequences alone, no row of the table; a file that is not there costs only itself (D-BOSS-604)"""
        seqs, t = self.load()
        self.assertEqual([len(seqs[n]) for n in roster.SCENE], [self.rows[f]["frames"] + 1 for f in roster.SCENE.values()])
        self.assertFalse({p[0] for g in t.values() for p in g["parts"]} & set(roster.SCENE))
        del self.rows["EEX00016A"]
        self.save()
        self.assertEqual({n for n in self.load()[0] if n in roster.SCENE}, {"gs_scene_stand"})

    def test_once(self):
        self.assertEqual(self.parts("wave"), [["gs_wave", 12, False]])

    def test_its_loop_point_cuts_it_in_two(self):
        seqs, t = self.load()
        self.assertEqual(t["cheer"]["parts"], [["gs_cheer_in", 14, False], ["gs_cheer_loop", 16, 0]])
        s = roster.SLOT["EHE30102E"]
        self.assertEqual(seqs["gs_cheer_in"][[0, -1], 2, 1, 3].tolist(), [0, 14])
        self.assertEqual(seqs["gs_cheer_loop"][[0, -1], 2, :3, 3].tolist(), [[s, 14, 2], [s, 30, 2]])

    def test_whole_loops(self):
        self.assertEqual(self.parts("sit"), [["gs_sit", 18, 0]])
        self.assertEqual(self.parts("breath"), [["gs_breath_in", 12, False], ["gs_breath_loop", 24, 0], ["gs_breath_out", 12, False]])
        self.assertEqual([p[0] for p in self.parts("crouch")], ["gs_crouch_in", "gs_crouch_loop", "gs_crouch_out"])

    def test_he_stays_in_the_last_pose(self):
        """KH2 goes back to the motion's end: he stands still. One GFR of it goes round"""
        self.assertEqual(self.parts("look"), [["gs_look", 12, 11]])
        self.assertEqual(self.parts("think"), [["gs_think_in", 12, False], ["gs_think_loop", 12, 11]])

    def test_another_loop_than_the_roster_says(self):
        """a changed file: the middle part of `breath` that ends would hang there; wave that goes round would never end"""
        self.rows["EPO00002E"]["back"] = 24
        self.rows["EWI11104E"]["back"] = 0
        self.save()
        self.assertEqual(sorted(set(roster.GESTURES) - set(self.load()[1])), ["breath", "wave"])


class Left(Made):
    def test_an_old_bake(self):
        for f in ("pose.bin", "motions.json"):
            os.remove(os.path.join(self.bake, "out", "gestures", f))
        self.put("../../gen/gestures.lua", b"an earlier convert's")
        got = self.load()
        self.assertEqual(got, ({}, {}))
        gestures.write(got[1], self.gen, self.said.append)
        self.assertIsNone(self.lua())
        self.assertEqual(len(self.said), 1)
        self.assertNotIn("WARNING", self.said[0])

    def test_one_file_missing_costs_its_gesture(self):
        del self.rows["EPO00004E"], self.rows["EMU10103E"]
        self.save()
        seqs, t = self.load()
        self.assertEqual(set(roster.GESTURES) - set(t), {"breath", "hi"})
        self.assertFalse([n for n in seqs if n.startswith(("gs_breath", "gs_hi"))])
        self.assertEqual(len([s for s in self.said if s.startswith("WARNING gestures: ")]), 1)
        self.assertRegex(self.said[0], "hi, breath")

    def test_what_does_not_fit(self):
        whole = skrp_bytes({r["slot"]: r["frames"] + 1 for r in self.rows.values()}, 6)
        for poses, n in ((whole, 9), (b"SKRP", 6), (whole[:200], 6), (skrp_bytes({r["slot"]: r["frames"] + 2 for r in self.rows.values()}, 6), 6)):
            self.save(poses)
            del self.said[:]
            self.assertEqual(self.load(n), ({}, {}))
            self.assertEqual([s[:18] for s in self.said], ["WARNING gestures: "])
        self.save()
        self.put("motions.json", b'{"v": 2}')
        self.assertEqual(self.load(), ({}, {}))


class Out(Made):
    def test_the_table(self):
        gestures.write(self.load()[1], self.gen, self.said.append)
        src = self.lua()
        self.assertIn("never commit", src.splitlines()[0])
        if not LUAJIT:
            self.skipTest("no luajit")
        code = ("local t = assert(loadstring(io.read('*a')))() local n = 0 for _ in pairs(t) do n = n + 1 end local p = t.cheer.parts "
                "print(n, p[1].seq, p[1].len, p[1].loop, p[2].seq, p[2].len, p[2].loop, t.cheer.blend_in, t.wave.blend_out)")
        r = subprocess.run([LUAJIT, "-e", code], input=src, capture_output=True, text=True)
        self.assertEqual((r.stdout.split(), r.stderr), ("12 gs_cheer_in 14 false gs_cheer_loop 16 0 16 8".split(), ""))

    def test_the_addon_reads_it(self):
        """core/gesture.lua itself takes every row of the table as the convert writes it, and plays the compiled sequences from it"""
        if not LUAJIT:
            self.skipTest("no luajit")
        seqs, t = self.load()
        gestures.write(t, self.gen, self.said.append)
        self.assertEqual(addon_plays(self.lua()), (list(roster.GESTURES), set(seqs) - set(roster.SCENE)))

    def test_thirty_a_second(self):
        seqs, _t = self.load()
        half = gestures.halved(seqs["gs_cheer_loop"])
        self.assertEqual(half[:, 2, 1, 3].tolist(), list(range(14, 31, 2)))
        names = ["idle", "gs_wave", "gs_cheer_in", "gs_cheer_loop", "gs_sit", "gs_think_loop"]
        t = qc.text("a.mdl", "a.smd", [(n, n + ".smd") for n in names])
        fps = dict(re.findall(r'\$animation "a_(\w+)" "\w+\.smd" fps (\d+)', t))
        self.assertEqual(fps, {"idle": "60", **dict.fromkeys(names[1:], "30")})
        self.assertEqual(re.findall(r'"a_(\w+)" "\w+\.smd" fps \d+ loop', t), ["idle", "gs_cheer_loop", "gs_sit"], "he stays = no loop: its ends differ")
        self.assertIn('$sequence "gs_wave_b8" ', t)

    def test_the_convert_asks_for_them(self):
        with open(os.path.join(REPO, "builder", "gmod", "compile.py"), encoding="utf-8") as f:
            src = f.read()
        for x in ("gestures.load(bake, pose.n_bones", "gestures.write(", "gestures.halved("):
            self.assertIn(x, src)


REAL = [p for p in os.environ.get("GMODSORA_GESTURE_BAKES", "").split(";") if p]


@unittest.skipUnless(len(REAL) == 2, "GMODSORA_GESTURE_BAKES: two bakes of the player's own")
class Real(unittest.TestCase):
    def test_pc_and_disc(self):
        got = [gestures.load(p, 240, lambda s: None) for p in REAL]
        self.assertEqual(got[0][1], got[1][1])
        self.assertEqual(list(got[0][1]), list(roster.GESTURES))
        for n, a in got[0][0].items():
            np.testing.assert_array_equal(a, got[1][0][n], n)
            self.assertEqual(len(a) % 2, 1, n)
        if LUAJIT:
            with tempfile.TemporaryDirectory() as d:
                gestures.write(got[0][1], d, lambda s: None)
                with open(os.path.join(d, "gestures.lua"), encoding="ascii") as f:
                    self.assertEqual(addon_plays(f.read()), (list(roster.GESTURES), set(got[0][0])))

    def test_the_parts_fit(self):
        seqs, t = gestures.load(REAL[0], 240, lambda s: None)

        def far(a, b):
            return np.linalg.norm(a[:228, :3, 3] - b[:228, :3, 3], axis=1).max()
        for gid, g in t.items():
            for a, b in zip(g["parts"], g["parts"][1:]):   # DATA: think's two files differ by up to 2.65 cm at ten small bones (146 to 155), all others fit
                self.assertLess(far(seqs[a[0]][-1], seqs[b[0]][0]), 2.7 if gid == "think" else 0.5, a[0])
            for name, _length, loop in g["parts"]:
                if loop is not False:
                    self.assertLess(far(seqs[name][-1], seqs[name][loop]), 0.5, name)


if __name__ == "__main__":
    unittest.main()
