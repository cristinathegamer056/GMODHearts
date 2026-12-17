"""builder/kitmark.py: a kit tool rebuilt by Update-Kit (kit.json src hash changed) drops the done markers of its steps.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_kitmark.py
Made-up kit.json / work trees in a temp folder; no KH2 data.
"""
import json
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
import kitmark  # noqa: E402

STEPS = {"sorabake": ["cs_build"], "partybake": ["cs_build"], "hudbake": ["hud_build"], "kh2pick": []}


class KitMark(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp(prefix="kitmark_")
        self.kit = os.path.join(self.d, "kit")
        self.work = os.path.join(self.d, "work")
        os.makedirs(self.kit)
        os.makedirs(os.path.join(self.work, "done"))

    def tearDown(self):
        shutil.rmtree(self.d, ignore_errors=True)

    def kitjson(self, src):
        with open(os.path.join(self.kit, "kit.json"), "w", encoding="utf-8") as f:
            json.dump({"src": src}, f)

    def mark(self, *names):
        for n in names:
            open(os.path.join(self.work, "done", n), "w").close()

    def has(self, n):
        return os.path.exists(os.path.join(self.work, "done", n))

    def test_plan(self):
        self.assertEqual(kitmark.plan({"sorabake": "a", "partybake": "p", "kh2pick": "k"}, {"sorabake": "a"}, STEPS), (
            ["kh2pick", "partybake"], ["cs_build"]))   # no record of a tool = changed; kh2pick drops no step
        self.assertEqual(kitmark.plan({"sorabake": "b"}, {"sorabake": "a"}, {"sorabake": ["cs_build"]}),
                         (["sorabake"], ["cs_build"]))
        self.assertEqual(kitmark.plan({"sorabake": "a"}, {"sorabake": "a"}, {"sorabake": ["cs_build"]}), ([], []))

    def test_first_run_drops_then_keeps(self):
        src = {"sorabake": "a1", "partybake": "p1", "hudbake": "h1", "kh2pick": "k1"}
        self.kitjson(src)
        self.mark("cs_build", "hud_build", "sora_model", "_kh2pick")
        out = kitmark.run(self.kit, self.work, STEPS)
        self.assertFalse(self.has("cs_build"))          # no record yet: re-run once
        self.assertFalse(self.has("hud_build"))
        self.assertTrue(self.has("sora_model"))         # sorabuild itself drops the later steps when cs_build runs
        self.assertTrue(self.has("_kh2pick"))
        self.assertIn("markers dropped: cs_build hud_build", out[-1])
        self.mark("cs_build", "hud_build")
        out = kitmark.run(self.kit, self.work, STEPS)   # same kit: nothing dropped
        self.assertTrue(self.has("cs_build") and self.has("hud_build"))
        self.assertEqual(out, ["kitmark: 0 kit tool(s) changed, markers dropped: none"])

    def test_update_kit_drops_only_its_steps(self):
        self.kitjson({"sorabake": "a1", "partybake": "p1", "hudbake": "h1"})
        kitmark.run(self.kit, self.work, STEPS)
        self.mark("cs_build", "hud_build")
        self.kitjson({"sorabake": "a2", "partybake": "p1", "hudbake": "h1"})   # Update-Kit rebuilt sorabake
        out = kitmark.run(self.kit, self.work, STEPS)
        self.assertFalse(self.has("cs_build"))
        self.assertTrue(self.has("hud_build"))
        self.assertIn("kitmark: kit tool sorabake a1 -> a2", out)

    def test_bad_record_is_no_record(self):
        self.kitjson({"sorabake": "a1"})
        with open(os.path.join(self.work, "done", kitmark.RECORD), "w") as f:
            f.write("not json")
        self.mark("cs_build")
        kitmark.run(self.kit, self.work, {"sorabake": ["cs_build"]})
        self.assertFalse(self.has("cs_build"))

    def test_real_kit_steps_cover_cs_build(self):
        self.assertIn("cs_build", kitmark.sb.KIT_STEPS["sorabake"])


if __name__ == "__main__":
    unittest.main()
