"""KH2 items in the build (items plan task 1): motion A110, the system effects 0..4 and their sounds. Run from the repo root:
<kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_items.py
Made-up numbers in the fixtures (no KH2 data); the tests on the user's bake are skipped without one."""
import json
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
sys.path.insert(0, BUILDER)
from gmod import combatdata, compile as gcompile, forms, fxdata, sounddata  # noqa: E402
sys.path.insert(0, os.path.join(BUILDER, "sorabuild", "steps"))
sys.path.insert(0, os.path.join(BUILDER, "sorabuild", "sounds", "mine"))
import devpaths  # noqa: E402
import fxrec  # noqa: E402
import mine_sounds  # noqa: E402
import test_gmod_sounds as snds  # noqa: E402
BAKE = devpaths.BAKE
MOTION = os.path.join(BAKE, "out", "sora_motion.bin")
RECIPE = os.path.join(BAKE, "sounds", "sounds_recipe.json")


class Items(unittest.TestCase):
    def test_slot(self):
        self.assertEqual(gcompile.load_slots().get("item"), 38)   # DATA P_EX100.mset A110

    def test_final_gets_its_own_variant(self):
        """Final Form's mset has A110 in slot 36 (E110), the others in 38"""
        s = gcompile.load_slots()
        self.assertEqual(forms.pick_slots(s, {0, 36})["item"], 36)
        self.assertEqual(forms.pick_slots(s, {0, 38})["item"], 38)

    def test_effects_recorded_and_packed(self):
        self.assertEqual(fxrec.keep_list()["00effect.bar:system"], [0, 1, 2, 3, 4, 11, 12, 13])
        for n in range(5):
            self.assertEqual(fxdata.ELEMENTS[f"sys{n}"], f"system.{n}")

    def test_sounds_mined(self):
        for n in range(5):
            self.assertIn(f"system.{n}", mine_sounds.RUNTIME_EFFECTS)

    def test_effect_sounds(self):
        r, t, s = snds.fixture()
        se = lambda i: f"se/se000.win32.scd#{i}"
        r["effects"] = {f"system.{n}": {"sounds": [se(60 + n)], "wait": 0.1} for n in range(5)}
        for n in (0, 1, 2, 3):   # 64 is not in the bank (an older build): no row, no warning
            t[se(60 + n)] = snds.snd(se(60 + n))
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual(d["effects"], {f"sys{n}": se(60 + n) for n in range(4)})
        self.assertIn(se(62), d["files"])


class ItemsBake(unittest.TestCase):
    @unittest.skipUnless(os.path.isfile(MOTION), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_a110(self):
        """core/params.lua itemFrames / itemUse / itemFreeFrom"""
        m = combatdata.skrm_slots(MOTION)
        self.assertEqual(m[38]["frames"], 50)
        self.assertIn((18, 6), [x[:2] for x in m[38]["ft"]])   # frame trigger 6 = the item is used
        self.assertEqual(combatdata.ranges(m, 38, []), {"frames": 50, "free_from": 36, "rc": [(26, 49)]})  # rc = range 14: a Revert is taken from 26

    @unittest.skipUnless(os.path.isfile(MOTION), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_no_root_motion(self):
        from gmod import rootmotion
        self.assertNotIn("item", rootmotion.build(MOTION, gcompile.load_slots()))

    @unittest.skipUnless(os.path.isfile(RECIPE), "no bake sound data (tools/Build-KH2.ps1)")
    def test_se(self):
        """core/items.lua SE_WAIT: element 0 at once, 1..4 six GFR later"""
        with open(RECIPE, encoding="utf-8") as f:
            eff = json.load(f)["effects"]
        for n in range(5):
            row = eff[f"system.{n}"]
            self.assertEqual(row["sounds"][0].split("#")[1], str(100 + n))
            self.assertEqual(sounddata.wait_gfr(row.get("wait")), 0 if n == 0 else 6)


if __name__ == "__main__":
    unittest.main()
