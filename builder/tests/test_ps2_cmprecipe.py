"""builder/ps2/cmprecipe.py: the PS2 sound recipe equals the PC one except where an unproven bank is listed.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_ps2_cmprecipe.py
Recipes here are made up (no KH2 data).
"""
import copy
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SCRIPT = os.path.join(REPO, "builder", "ps2", "cmprecipe.py")

LIST = {"banks": {"se/se000.win32.scd": {"proven": True}, "se/se409.win32.scd": {"proven": False}}}
PC = {
    "version": 1, "note": "pc",
    "sounds": {"se/se000.win32.scd#1": {"file": "se/se000/001.wav", "codec": "adpcm"},
               "se/se409.win32.scd#3": {"file": "se/se409/003.wav", "codec": "adpcm"},
               "se/se777.win32.scd#2": {"file": "se/se777/002.wav", "codec": "adpcm"}},
    "actors": {"0": {"name": "sora"}},
    "effects": {"fire_1.0": {"sounds": ["se/se000.win32.scd#1"], "se": 1, "wait": 0.1},
                "lim_trinity.0": {"sounds": ["se/se409.win32.scd#3"], "se": 409003, "wait": 0.0}},
    "system": {"cursor": {"sound": "se/se000.win32.scd#1", "se": 1}},
    "motions": {"m": {"slots": {}}},
    "hud": {"font_widths": [1, 2, 3], "icon_widths": [4, 5]},
    "scd_sha256": {"a": "b"},
}


def ps2_of(pc):
    r = copy.deepcopy(pc)
    r["note"] = "ps2"
    for k in r["sounds"]:
        r["sounds"][k]["codec"] = "ps2seb"      # values differ by source: only the key sets are compared
    del r["sounds"]["se/se409.win32.scd#3"]     # unproven bank
    del r["sounds"]["se/se777.win32.scd#2"]     # unmapped bank (not in the list): also unproven
    del r["effects"]["lim_trinity.0"]
    r["hud"] = {"font_widths": [1, 2, 9], "icon_widths": []}
    r["scd_sha256"] = {"c": "d"}
    return r


class CmpRecipe(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="cmprecipe_test_")
        self.lst = self.dump("list.json", LIST)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def dump(self, name, obj):
        p = os.path.join(self.tmp, name)
        with open(p, "w", encoding="utf-8") as f:
            json.dump(obj, f)
        return p

    def run_cmp(self, pc, ps2):
        r = subprocess.run([sys.executable, "-I", "-B", SCRIPT, self.dump("pc.json", pc), self.dump("ps2.json", ps2),
                            "--list", self.lst], capture_output=True, text=True, timeout=60)
        return r.returncode, r.stdout + r.stderr

    def test_equal_but_unproven_banks(self):
        rc, log = self.run_cmp(PC, ps2_of(PC))
        self.assertEqual(rc, 0, log)
        for s in ("actors", "effects", "system", "motions"):
            self.assertIn("%s: SAME" % s, log)
        self.assertIn("sounds: SAME keys except 2 of unproven banks", log)
        self.assertIn("se/se409.win32.scd#3", log)
        self.assertIn("se/se777.win32.scd#2", log)
        self.assertIn("lim_trinity.0", log)                    # the listed effects exception
        self.assertIn("effects: 1 row(s) of unproven banks left out", log)
        self.assertIn("hud.font_widths: DIFF (expected: PS2", log)

    def test_identical(self):
        rc, log = self.run_cmp(PC, copy.deepcopy(PC))
        self.assertEqual(rc, 0, log)
        self.assertIn("hud.font_widths: SAME", log)

    def test_actor_differs(self):
        ps2 = ps2_of(PC)
        ps2["actors"]["0"]["name"] = "roxas"
        rc, log = self.run_cmp(PC, ps2)
        self.assertEqual(rc, 1, log)
        self.assertIn("actors: DIFF", log)
        self.assertIn("0", log)

    def test_effect_of_proven_bank_missing(self):
        ps2 = ps2_of(PC)
        del ps2["effects"]["fire_1.0"]
        rc, log = self.run_cmp(PC, ps2)
        self.assertEqual(rc, 1, log)
        self.assertIn("effects: DIFF", log)
        self.assertIn("fire_1.0", log)

    def test_effect_changed(self):
        ps2 = ps2_of(PC)
        ps2["effects"]["fire_1.0"]["wait"] = 0.2
        rc, log = self.run_cmp(PC, ps2)
        self.assertEqual(rc, 1, log)
        self.assertIn("fire_1.0", log)

    def test_proven_sound_key_missing(self):
        ps2 = ps2_of(PC)
        del ps2["sounds"]["se/se000.win32.scd#1"]
        rc, log = self.run_cmp(PC, ps2)
        self.assertEqual(rc, 1, log)
        self.assertIn("sounds: DIFF", log)
        self.assertIn("se/se000.win32.scd#1", log)

    def test_extra_ps2_sound_key(self):
        ps2 = ps2_of(PC)
        ps2["sounds"]["se/se000.win32.scd#9"] = {}
        rc, log = self.run_cmp(PC, ps2)
        self.assertEqual(rc, 1, log)
        self.assertIn("se/se000.win32.scd#9", log)

    def test_missing_section(self):
        ps2 = ps2_of(PC)
        del ps2["motions"]
        rc, log = self.run_cmp(PC, ps2)
        self.assertEqual(rc, 1, log)
        self.assertIn("motions: DIFF", log)


if __name__ == "__main__":
    unittest.main()
