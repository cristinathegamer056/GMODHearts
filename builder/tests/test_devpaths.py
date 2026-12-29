"""builder/devpaths.py: the developer's paths come from tools/dev-paths.json, a player's copy uses its own folder.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_devpaths.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

BUILDER = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.append(BUILDER)
import devpaths  # noqa: E402


class DevPaths(unittest.TestCase):
    def test_in_real_gmod(self):
        real = os.path.join(tempfile.gettempdir(), "GarrysMod")
        self.assertTrue(devpaths.in_real_gmod(real, real))
        self.assertTrue(devpaths.in_real_gmod(os.path.join(real, "garrysmod", "addons").upper(), real))
        self.assertTrue(devpaths.in_real_gmod(os.path.join(real, "x", "..", "cfg"), real))
        self.assertFalse(devpaths.in_real_gmod(real + "X", real))
        self.assertFalse(devpaths.in_real_gmod(real, ""))   # a player: no protected install

    def test_player_copy_uses_its_own_folder(self):
        tmp = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(tmp, "builder"))
            shutil.copy(os.path.join(BUILDER, "devpaths.py"), os.path.join(tmp, "builder"))
            env = {k: v for k, v in os.environ.items() if not k.startswith("GMODSORA_")}
            code = "import sys; sys.path.insert(0, sys.argv[1]); import devpaths as d; print(d.DEV, d.ROOT, d.KIT, d.BAKE, sep='|')"
            r = subprocess.run([sys.executable, "-I", "-B", "-c", code, os.path.join(tmp, "builder")], capture_output=True, text=True, env=env)
            dev, root, kit, bake = r.stdout.strip().split("|")
            self.assertEqual(dev, "False")
            self.assertTrue(os.path.samefile(root, tmp))
            self.assertEqual((kit, bake), (os.path.join(root, "kit"), os.path.join(root, "build", "kh2")))
        finally:
            shutil.rmtree(tmp)

    def test_the_named_build_counts_while_it_is_there(self):
        """a default build of an old day had Valor alone, and test_gmod_kbreach failed on it for two weeks"""
        tmp = tempfile.mkdtemp()
        try:
            old, new = os.path.join(tmp, "build", "kh2"), os.path.join(tmp, "build", "big")
            self.assertEqual(devpaths.pick_bake(None, tmp), old)
            self.assertEqual(devpaths.pick_bake(new, tmp), old)      # cleaned away, or not finished
            os.makedirs(os.path.join(new, "out"))
            self.assertEqual(devpaths.pick_bake(new.replace("\\", "/"), tmp), new)
        finally:
            shutil.rmtree(tmp)


if __name__ == "__main__":
    unittest.main()
