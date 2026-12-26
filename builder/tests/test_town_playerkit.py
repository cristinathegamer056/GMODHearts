"""The town's builder code with the Python a PLAYER has: build/playerkit lacks parts of the developer's kit (playerkit.json: no FreeType, no WebP ..), and what is missing there fails
quietly, for the town never stops a build. So its tests run once more in there."""
import glob
import os
import re
import subprocess
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import devpaths   # noqa: E402

PYTHON = os.path.join(devpaths.ROOT, "build", "playerkit", "python", "python.exe")
OTHER = ("townreal", "checkarea", "nameart", "test_town_playerkit")       # tests on a player's own files, and developers' tools


def tests():
    out = []
    for p in sorted(glob.glob(os.path.join(HERE, "test_town_*.py")) + [os.path.join(HERE, "test_gmod_towndata.py")]):
        with open(p, encoding="utf-8") as f:
            s = f.read()
        if not any(re.search(r"^\s*(import|from) .*\b%s\b" % n, s, re.M) for n in OTHER) and os.path.basename(p) != os.path.basename(__file__):
            out.append(os.path.basename(p)[:-3])
    return out


@unittest.skipUnless(os.path.isfile(PYTHON), "no player kit here (tools/Make-PlayerKit.ps1)")
class PlayerKit(unittest.TestCase):
    def test_it_is_a_player_s(self):
        r = subprocess.run([PYTHON, "-I", "-B", "-c", "from PIL import _imagingft"], capture_output=True)
        self.assertNotEqual(r.returncode, 0, "it has FreeType now: playerkit.json says no")

    def test_every_file_of_the_town_loads(self):
        names = ["town." + os.path.basename(p)[:-3] for p in glob.glob(os.path.join(HERE, "..", "town", "*.py")) if not p.endswith("__init__.py")] + ["gmod.towndata"]
        code = "import sys, importlib; sys.path.insert(0, sys.argv[1]); [importlib.import_module(n) for n in sys.argv[2:]]"
        r = subprocess.run([PYTHON, "-I", "-B", "-c", code, os.path.dirname(HERE), *names], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr[-2000:])

    def test_the_tests_of_the_town(self):
        which = tests()
        self.assertTrue({"test_town_plate", "test_town_picture", "test_town_pick", "test_gmod_towndata"} <= set(which), which)
        code = "import sys, unittest; sys.path[:0] = sys.argv[1:3]; unittest.main(module=None, argv=['x', *sys.argv[3:]])"
        r = subprocess.run([PYTHON, "-I", "-B", "-c", code, HERE, os.path.dirname(HERE), *which], capture_output=True, text=True, encoding="utf-8", errors="replace")
        self.assertEqual(r.returncode, 0, "\n".join(l for l in r.stderr.splitlines() if re.match(r"(ERROR|FAIL|Ran|FAILED|\w*Error)", l)))


if __name__ == "__main__":
    unittest.main()
