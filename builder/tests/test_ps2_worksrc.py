"""builder/ps2/worksrc.py: a work tree records which KH2 source made it; Build-KH2 refuses to reuse it for the other one.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_ps2_worksrc.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SCRIPT = os.path.join(REPO, "builder", "ps2", "worksrc.py")
PC = "source: PC Epic F9758C7782C4DD03C5BF8A4BCCE9D897CB21CD62"
PC_STEAM = "source: PC Steam 2548F1191FE6587A34947952763CE6BB4F3B5C1A"
PS2 = "source: PS2 SLPM-66675 VER 1.01 c748c4a2ed013179b22eb6178c3ad6dbc8a71641"


def run(work, line):
    r = subprocess.run([sys.executable, "-I", "-B", SCRIPT, "check", work, line], capture_output=True, text=True, timeout=60)
    return r.returncode, r.stdout + r.stderr


class WorkSrc(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="worksrc_test_")
        self.work = os.path.join(self.tmp, "kh2.work")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def src(self):
        with open(os.path.join(self.work, "source.txt"), encoding="utf-8") as f:
            return f.read().strip()

    def test_new_tree_written(self):
        rc, log = run(self.work, PS2)
        self.assertEqual(rc, 0, log)
        self.assertEqual(self.src(), PS2)

    def test_new_tree_line_without_prefix(self):
        rc, log = run(self.work, PS2[len("source: "):])
        self.assertEqual(rc, 0, log)
        self.assertEqual(self.src(), PS2)

    def test_same_source_ok(self):
        self.assertEqual(run(self.work, PC)[0], 0)
        rc, log = run(self.work, PC)
        self.assertEqual(rc, 0, log)
        self.assertEqual(self.src(), PC)
        rc, log = run(self.work, PC_STEAM)   # same kind (PC): the extract is checked against the same list either way
        self.assertEqual(rc, 0, log)
        self.assertEqual(self.src(), PC_STEAM)

    def test_pc_tree_refused_on_ps2(self):
        self.assertEqual(run(self.work, PC)[0], 0)
        rc, log = run(self.work, PS2)
        self.assertEqual(rc, 2, log)
        self.assertIn("work tree %s was made from %s; use another -Work/-Out" % (self.work, PC[len("source: "):]), log)
        self.assertEqual(self.src(), PC)

    def test_old_pc_tree_by_kh2pick_marker(self):
        os.makedirs(os.path.join(self.work, "done"))
        with open(os.path.join(self.work, "done", "_kh2pick"), "w") as f:
            f.write("abc\n")
        rc, log = run(self.work, PS2)
        self.assertEqual(rc, 2, log)
        self.assertIn("work tree %s was made from PC" % self.work, log)
        self.assertFalse(os.path.exists(os.path.join(self.work, "source.txt")))
        rc, log = run(self.work, PC)        # the same old tree on PC: fine, and now recorded
        self.assertEqual(rc, 0, log)
        self.assertEqual(self.src(), PC)

    def test_ps2_tree_refused_on_pc(self):
        self.assertEqual(run(self.work, PS2)[0], 0)
        rc, log = run(self.work, PC)
        self.assertEqual(rc, 2, log)
        self.assertIn("was made from PS2 SLPM-66675", log)
        self.assertEqual(self.src(), PS2)

    def test_ps2_tree_by_unpack_marker(self):
        os.makedirs(os.path.join(self.work, "done"))
        with open(os.path.join(self.work, "done", "_ps2unpack"), "w") as f:
            f.write("abc\n")
        rc, log = run(self.work, PC)
        self.assertEqual(rc, 2, log)
        self.assertIn("was made from PS2", log)

    def test_bad_line(self):
        rc, log = run(self.work, "source: GameCube")
        self.assertEqual(rc, 2, log)
        self.assertFalse(os.path.exists(self.work))


if __name__ == "__main__":
    unittest.main()
