"""Ground abilities stage B, builder side: Sora's body attack shapes (P_EX100.mdlx type-23 rows) and the body mset's own
hit windows (range trigger 10) -> <bake>/out/sora_bodyvol.json (Build-KH2 step gmod_bodyvol) -> gen/bodyvol.lua.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_bodyvol.py
Only made-up numbers here (no KH2 data).
"""
import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
REPO = os.path.normpath(os.path.join(BUILDER, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
import numpy as np  # noqa: E402
import devpaths  # noqa: E402
from gmod import bodyvol, combatdata  # noqa: E402

BAKE = devpaths.BAKE
HAVE = all(os.path.isfile(os.path.join(BAKE, "out", n)) for n in ("sora_bodyvol.json", "sora_pose.bin", "sora_hits.bin"))



class FakePose:
    """skrp.Pose stand-in: every bone at rest but bone 2, moved by (0, 100 + g, 0) and turned 90 deg about y (z -> +x)"""
    def __init__(self, frames):
        self.m = np.tile(np.eye(4), (frames + 1, 4, 1, 1))
        for g in range(frames + 1):
            self.m[g, 2] = [[0, 0, 1, 0], [0, 1, 0, 100 + g], [-1, 0, 0, 0], [0, 0, 0, 1]]

    def slot(self, s):
        return self.m


# made-up `sorabake colrows` / `sorabake bodywins` output (the format of builder/sorabuild/cs/sorabake/Program.cs)
COLROWS = """row 0: group 0 parts 0 arg 0 type 4 shape 3 bone 16384 pos (0 0 0) ph 11 r 22 h 22
row 1: group 7 parts 0 arg 0 type 6 shape 3 bone 50 pos (1 -2 3) ph 0 r 40 h 40
row 2: group 9 parts 1 arg 2 type 6 shape 0 bone 16384 pos (0 0 -5) ph 30 r 200 h 90
row 3: group 9 parts 0 arg 0 type 1 shape 3 bone 16384 pos (0 0 0) ph 10 r 20 h 20
row 4: group 4 parts 0 arg 0 type 6 shape 3 bone 12 pos (0 0 0) ph 0 r 15 h 15
"""
BODYWINS = """sorabake config: something on stderr
slot 8 A999: [0..-1 atkp 77 g7]
slot 660 A314: [10..20 atkp 500 g9] [21..24 atkp 501 g9] [5..30 atkp 60 g7]
slot 664 A315: [3..9 atkp 502 g-1]
"""


class Parse(unittest.TestCase):
    def test_colrows(self):
        rows = bodyvol.parse_colrows(COLROWS)
        self.assertEqual(len(rows), 5)
        self.assertEqual(rows[2], {"row": 2, "group": 9, "parts": 1, "arg": 2, "type": 6, "shape": 0, "bone": 16384,
                                   "x": 0, "y": 0, "z": -5, "ph": 30, "r": 200, "h": 90})
        self.assertEqual(rows[1]["y"], -2)

    def test_colrows_bad_line(self):
        with self.assertRaises(ValueError):
            bodyvol.parse_colrows("row 0: group x\n")
        with self.assertRaises(ValueError):
            bodyvol.parse_colrows("")   # no row at all = a broken read, not an empty table

    def test_bodywins(self):
        w = bodyvol.parse_bodywins(BODYWINS)
        self.assertEqual(w, {8: [[0, -1, 77, 7]], 660: [[10, 20, 500, 9], [21, 24, 501, 9], [5, 30, 60, 7]],
                             664: [[3, 9, 502, -1]]})

    def test_bake_json(self):
        j = bodyvol.bake_json(COLROWS, BODYWINS, "P_EX100")
        self.assertEqual(j["model"], "P_EX100")
        self.assertEqual(j["version"], 1)
        self.assertEqual(len(j["rows"]), 5)
        self.assertEqual(j["wins"]["660"][0], [10, 20, 500, 9])   # JSON keys are strings


def write_bake(d, j):
    os.makedirs(os.path.join(d, "out"))
    with open(os.path.join(d, "out", "sora_bodyvol.json"), "w", encoding="utf-8") as f:
        json.dump(j, f)


class Gen(unittest.TestCase):
    def test_build(self):
        with tempfile.TemporaryDirectory() as d:
            write_bake(d, bodyvol.bake_json(COLROWS, BODYWINS, "P_EX100"))
            t = combatdata.build_bodyvol(d, slots=(660,))
        # key = the KH2 motion name of the slot (slot 660 = motion 165 = a314, combatdata.motion_name)
        self.assertEqual(t["motion"], {"a314": {"slot": 660, "win": [[10, 20, 500, 9], [21, 24, 501, 9], [5, 30, 60, 7]]}})
        # only the attack rows (type 6) of the groups those windows name; type-1 row 3 of group 9 is left out
        self.assertEqual(sorted(t["shape"]), [7, 9])
        self.assertEqual(t["shape"][9], [{"row": 2, "shape": 0, "bone": 16384, "pos": [0, 0, -5], "ph": 30, "r": 200,
                                          "h": 90}])
        self.assertEqual(t["shape"][7][0]["bone"], 50)

    def test_missing_group_raises(self):
        j = bodyvol.bake_json(COLROWS, "slot 660 A314: [1..2 atkp 5 g8]\n", "P_EX100")
        with tempfile.TemporaryDirectory() as d:
            write_bake(d, j)
            with self.assertRaises(ValueError):
                combatdata.build_bodyvol(d, slots=(660,))

    def test_missing_slot_raises(self):
        with tempfile.TemporaryDirectory() as d:
            write_bake(d, bodyvol.bake_json(COLROWS, BODYWINS, "P_EX100"))
            with self.assertRaises(ValueError):
                combatdata.build_bodyvol(d, slots=(668,))

    def test_no_bake_file(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertIsNone(combatdata.build_bodyvol(d))

    def test_stage_b_slots(self):
        # Explosion A315 (motion 166) and Vicinity Break A319 (motion 170): DATA ptya motion ids, research R1
        # stage C: Finishing Leap A316 (167), Counterguard A320 (171), Magnet Burst A346 (197)
        self.assertEqual(combatdata.BODY_SLOTS, (664, 680, 668, 684, 788))
        self.assertEqual([combatdata.motion_name(s // 4) for s in combatdata.BODY_SLOTS], ["a315", "a319", "a316", "a320", "a346"])

    def test_lua_text(self):
        with tempfile.TemporaryDirectory() as d:
            write_bake(d, bodyvol.bake_json(COLROWS, BODYWINS, "P_EX100"))
            t = combatdata.build_bodyvol(d, slots=(660,))
            p = os.path.join(d, "bodyvol.lua")
            combatdata.write_lua(t, p, "x")
            with open(p, encoding="ascii") as f:
                txt = f.read()
        self.assertIn('motion={["a314"]={["slot"]=660,["win"]={{10,20,500,9},{21,24,501,9},{5,30,60,7}}}},', txt)
        self.assertIn('[9]={{["bone"]=16384,["h"]=90,["ph"]=30,["pos"]={0,0,-5},["r"]=200,["row"]=2,["shape"]=0}}', txt)


class Raw(unittest.TestCase):   # anti task 1b: the same JSON from the KH2 files, range 33 too
    def test_raw_json(self):
        bodyvol.raw_json.__globals__["sys"].path.insert(0, os.path.join(BUILDER, "sorabuild", "sounds", "mine"))
        import kh2bin
        from gmod import kbreach
        from unittest import mock
        rng = [(27, 0, 5, []), (10, 6, 13, [457, 7]), (33, 17, 37, [531, 7, 1]), (10, 0, -1, [9])]
        with mock.patch.object(kbreach, "col_rows", lambda p: [(7, 6, 3, 18, 4, 0, 0, 0, 60, 60)]), \
                mock.patch.object(kh2bin, "mset", lambda d: [(608, "F301", None, b"t"), (4, "F001", None, None)]), \
                mock.patch.object(kh2bin, "triggers", lambda t: (rng, [])), \
                mock.patch.object(kh2bin, "Kh2", lambda root: mock.Mock(find=lambda p: p, read=lambda p: b"")):
            j = bodyvol.raw_json("x", "P_EX100_HTLF")
        self.assertEqual(j["wins"], {"608": [[6, 13, 457, 7], [17, 37, 531, 7]]})
        self.assertEqual(j["rows"], [{"row": 0, "group": 7, "type": 6, "shape": 3, "bone": 18, "x": 4, "y": 0, "z": 0, "ph": 0, "r": 60, "h": 60}])

    def test_usage(self):
        with self.assertRaises(SystemExit):
            bodyvol.main(["--raw", "x", "y"])


class FormGen(unittest.TestCase):   # anti task 2: gen/<form>_bodyvol.lua by the form's own sequence names
    def test_names(self):
        with tempfile.TemporaryDirectory() as d:
            j = bodyvol.bake_json(Track.COL, "slot 160 F212: [0..2 atkp 454 g3]\nslot 692 F9: [1..2 atkp 5 g9]\n", "P_EX100_HTLF")
            os.makedirs(os.path.join(d, "out", "forms"))
            with open(os.path.join(d, "out", "forms", "anti_bodyvol.json"), "w", encoding="utf-8") as f:
                json.dump(j, f)
            args = ("anti", "forms/anti_bodyvol.json", {"airrecover": 160, "idle": 0}, FakePose(30))
            t = combatdata.write_form_bodyvol(d, d, *args)
            self.assertEqual(t["motion"], {"airrecover": {"slot": 160, "win": [[0, 2, 454, 3]]}})
            self.assertEqual(sorted(t["track"]["airrecover"][0]), [0, 1, 2])
            self.assertEqual(list(t["shape"]), [3], "only the groups his named motions use")
            self.assertTrue(os.path.isfile(os.path.join(d, "anti_bodyvol.lua")))
            with self.assertRaises(SystemExit):
                combatdata.write_form_bodyvol(d, d, "anti", "forms/anti_bodyvol.json", {"idle": 0}, FakePose(3))


class Track(unittest.TestCase):   # abilities_b task 4: shapes on a body bone get their centre per GFR
    COL = ("row 0: group 3 parts 0 arg 0 type 6 shape 3 bone 2 pos (0 0 10) ph 5 r 40 h 40\n"
           "row 1: group 9 parts 0 arg 0 type 6 shape 0 bone 16384 pos (0 0 0) ph 30 r 200 h 90\n")

    def build(self, wins, frames, slots=(684,), pose=True):
        with tempfile.TemporaryDirectory() as d:
            write_bake(d, bodyvol.bake_json(self.COL, wins, "P_EX100"))
            return combatdata.build_bodyvol(d, slots, FakePose(frames) if pose else None)

    def test_track_synthetic(self):
        t = self.build("slot 684 A320: [20..28 atkp 1581 g3] [2..4 atkp 5 g9]\n", 56)
        self.assertEqual(list(t["track"]), ["a320"])
        self.assertEqual(list(t["track"]["a320"]), [0])   # the entity row 1 has none
        tr = t["track"]["a320"][0]
        self.assertEqual(sorted(tr), list(range(20, 29)))
        self.assertEqual(tr[20], [10.0, 125.0, 0.0])       # (0, 0 + 5, 10) turned and moved by the bone
        self.assertEqual(tr[28], [10.0, 133.0, 0.0])

    def test_ph_is_up_in_the_world_not_along_the_bone(self):
        """EXE (Epic EXE): the centre = bone matrix * (x, y, z), THEN PositionHeight straight up (world Y). A bone
        lying on its side (its y axis along world x) must not carry ph sideways."""
        class Tilted:
            def slot(self, _s):
                m = np.array([[0.0, 1, 0, 0], [-1, 0, 0, 90], [0, 0, 1, 0], [0, 0, 0, 1]])
                return [{2: m} for _ in range(10)]
        with tempfile.TemporaryDirectory() as d:
            write_bake(d, bodyvol.bake_json("row 0: group 3 parts 0 arg 0 type 6 shape 0 bone 2 pos (7 4 0) ph 100 r 260 h 150\n",
                                            "slot 684 A320: [1..2 atkp 1581 g3]\n", "P_EX100"))
            t = combatdata.build_bodyvol(d, (684,), Tilted())
        self.assertEqual(t["track"]["a320"][0][1], [4.0, 183.0, 0.0])   # (7, 4, 0) -> (4, 90 - 7, 0), then + 100 up

    def test_track_open_end_and_two_windows(self):
        t = self.build("slot 684 A320: [28..-1 atkp 1581 g3] [3..4 atkp 7 g3]\n", 30)
        self.assertEqual(sorted(t["track"]["a320"][0]), [3, 4, 28, 29, 30])

    def test_track_past_the_end(self):   # a window that ends after the motion: no pose there
        self.assertEqual(sorted(self.build("slot 684 A320: [29..40 atkp 1581 g3]\n", 30)["track"]["a320"][0]), [29, 30])

    def test_no_pose_no_track(self):
        w = "slot 684 A320: [20..28 atkp 1581 g3]\n"
        t = self.build(w, 56, pose=False)
        self.assertEqual(sorted(t), ["motion", "shape"])
        self.assertEqual(sorted(self.build("slot 684 A320: [2..4 atkp 5 g9]\n", 56)), ["motion", "shape"])   # nothing to track


@unittest.skipUnless(HAVE, "no bake with sora_bodyvol.json (tools/Build-KH2.ps1)")
class TrackBake(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from gmod import skrp
        cls.pose = skrp.Pose(os.path.join(BAKE, "out", "sora_pose.bin"))

    def test_track_frame_matches_blade(self):
        """bone 228 = the Keyblade's bone 0: its origin is gen/blade.lua's grip (sorabake HitBake), so the frames are one"""
        seg = combatdata.blade(os.path.join(BAKE, "out", "sora_hits.bin"), {"a300": 604})["a300"]["seg"]
        mats = self.pose.slot(604)
        for g in (15, 19, 23):
            for a, b in zip(combatdata.bone_point(mats, g, 228, (0, 0, 0)), seg[g][:3]):
                self.assertAlmostEqual(a, b, delta=0.5, msg=f"GFR {g}")

    def test_track_bone67(self):   # stage C's Counterguard (slot 684): the sphere on body bone 67
        t = combatdata.build_bodyvol(BAKE, (684,), self.pose)
        tr = t["track"]["a320"][17]
        self.assertEqual(sorted(tr), list(range(20, 29)))
        for a, b in zip(tr[20], (-8.997, 84.004, 1.452)):   # DATA, read 2026-12-15 (the waist)
            self.assertAlmostEqual(a, b, delta=0.1)
        for g, (x, y, z) in tr.items():
            self.assertTrue(0 <= y <= 250 and (x * x + z * z) ** 0.5 <= 150, (g, x, y, z))

    def test_bodyvol_b(self):   # DATA P_EX100.mset / .mdlx, read 2026-12-15
        t = combatdata.build_bodyvol(BAKE, pose=self.pose)
        self.assertEqual(t["motion"]["a315"]["win"], [[32, 57, 911, 19], [57, 64, 912, 19], [32, 64, 124, 6]])
        self.assertEqual(t["motion"]["a319"]["win"], [[20, 30, 1869, 21], [14, 32, 406, 6]])
        self.assertEqual(t["shape"][19], [{"row": 31, "shape": 0, "bone": 16384, "pos": [0, 0, 0], "ph": 120, "r": 350, "h": 180}])
        self.assertEqual(t["shape"][21], [{"row": 33, "shape": 0, "bone": 16384, "pos": [0, 0, 0], "ph": 60, "r": 450, "h": 150}])
        self.assertEqual({n: list(t["track"][n]) for n in ("a315", "a319")}, {"a315": [18], "a319": [18]})   # group 6 (bone 2) only

    def test_bodyvol_c(self):   # DATA P_EX100.mset / .mdlx, read 2026-12-16
        t = combatdata.build_bodyvol(BAKE, pose=self.pose)
        self.assertEqual(t["motion"]["a316"]["win"], [[34, 38, 854, 18], [24, 38, 124, 6]])
        self.assertEqual(t["motion"]["a320"]["win"], [[20, 28, 1581, 3], [0, 20, 124, 6]])
        self.assertEqual(t["motion"]["a346"]["win"], [[16, 56, 1900, 22], [64, 70, 1903, 3], [20, 70, 406, 6], [20, 56, 1901, 23]])
        self.assertEqual({g: (t["shape"][g][0]["shape"], t["shape"][g][0]["bone"], t["shape"][g][0]["ph"], t["shape"][g][0]["r"], t["shape"][g][0]["h"])
                          for g in (3, 18, 22, 23)},
                         {3: (3, 67, 0, 400, 400), 18: (0, 16384, 120, 350, 180), 22: (0, 16384, 80, 750, 450), 23: (0, 16384, 90, 130, 160)})
        for g, w in {64: (-0.621, 142.35, 0.162), 70: (-0.248, 139.964, 1.261)}.items():   # the burst's sphere (bone 67)
            for a, b in zip(t["track"]["a346"][17][g], w):
                self.assertAlmostEqual(a, b, delta=0.1)


class Wiring(unittest.TestCase):
    def read(self, *p):
        with open(os.path.join(REPO, *p), encoding="utf-8") as f:
            return f.read()

    def test_build_kh2_copies_it(self):
        src = self.read("tools", "Build-KH2.ps1")
        self.assertIn("'gmod_bodyvol'", src)
        self.assertIn("'sora_bodyvol.json'", src)

    def test_compile_writes_it(self):
        self.assertIn("combatdata.write_bodyvol(", self.read("builder", "gmod", "compile.py"))
        self.assertIn("combatdata.write_bodyvol(bake, gen, pose=pose, frames=slot_frames)", self.read("builder", "gmod", "compile.py"))

    def test_write_bodyvol_no_bake(self):
        with tempfile.TemporaryDirectory() as d:
            gen = os.path.join(d, "gen")
            os.makedirs(gen)
            stale = os.path.join(gen, "bodyvol.lua")
            with open(stale, "w") as f:
                f.write("old")
            self.assertIsNone(combatdata.write_bodyvol(d, gen))
            self.assertFalse(os.path.exists(stale))   # an older bake: no file (a stale one is removed)
            write_bake(d, bodyvol.bake_json(COLROWS, BODYWINS, "P_EX100"))
            t = combatdata.write_bodyvol(d, gen, slots=(660,))
            self.assertEqual(sorted(t["motion"]), ["a314"])
            self.assertTrue(os.path.isfile(stale))


if __name__ == "__main__":
    unittest.main()
