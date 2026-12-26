"""KH2's two motions onto the tram as sequences of Sora's models (builder/gmod/leap.py, step leap). Made-up poses, no KH2 data."""
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [os.path.join(REPO, "builder"), HERE]
from gmod import leap  # noqa: E402
from test_gmod_floating import skrp_bytes  # noqa: E402


def read(*p):
    with open(os.path.join(REPO, *p), encoding="utf-8") as f:
        return f.read()


class Sequences(unittest.TestCase):
    def go(self, data, n_bones=5):
        lines = []
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "out"))
            if data is not None:
                with open(leap.path(d), "wb") as f:
                    f.write(data)
            return leap.sequences(d, n_bones, log=lines.append), lines

    def test_both(self):
        got, lines = self.go(skrp_bytes({252: 4, 253: 3}, 5))
        self.assertEqual({n: a.shape for n, a in got.items()}, {"leap": (4, 5, 4, 4), "leapon": (3, 5, 4, 4)})
        self.assertEqual(got["leapon"][1, 2, :3, 3].tolist(), [253, 1, 2])
        self.assertEqual(len(lines), 1)

    def test_none(self):
        self.assertEqual(self.go(None), ({}, []), "an area that is not open: nothing is said")
        for data, n in ((skrp_bytes({252: 4}, 5), 5), (skrp_bytes({252: 4, 253: 3}, 5), 6), (skrp_bytes({252: 4, 253: 3}, 5)[:-50], 5), (b"SK", 5)):
            got, lines = self.go(data, n)
            self.assertEqual(got, {})
            self.assertEqual(len(lines), 1)
            self.assertRegex(lines[0], "^WARNING leap: ")


    def test_roxas_own(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "out"))
            self.assertEqual(leap.roxas_poses(d, 5, log=self.fail), {})
            p, said = os.path.join(d, "out", leap.ROXAS_POSE), []
            for data, n in ((skrp_bytes({252: 4, 253: 3}, 6), 0), (skrp_bytes({252: 4, 253: 3}, 4), 1), (skrp_bytes({252: 4}, 6), 1), (b"SKRP", 1)):
                with open(p, "wb") as f:
                    f.write(data)
                del said[:]
                got = leap.roxas_poses(d, 5, log=said.append)
                self.assertEqual((sorted(got), len(said)), ([] if n else ["leap", "leapon"], n))


class Wired(unittest.TestCase):
    def test_the_game_knows_the_names_and_lengths(self):
        lua = read("addon", "kh2sora", "lua", "kh2sora", "core", "leap.lua")
        for name in leap.SLOTS:
            self.assertRegex(lua, r'mode = "%s"' % name)

    def test_the_step(self):
        """Sora's and Roxas' motion, the Keyblade's half; where the disc's and the PC's file lies is one place"""
        src = read("builder", "sorabuild", "steps", "bakes.py")
        step = src[src.index("def _leap(ctx):"):src.index("def _allies(")]
        for x in ('"252:2", "253:2"', '"252:14", "253:14"', '"252:6"', "SORABAKE_KB_MSET", leap.POSE, "_constraints("):
            self.assertIn(x, step)
        self.assertIn('Step("leap", _leap, outputs=["%s"]' % leap.POSE, src)

    def test_the_build_makes_it_after_the_town_is_fetched_and_only_with_its_file(self):
        ps = read("tools", "Build-KH2.ps1")
        at = ps.index("F_TT000.mset")
        self.assertGreater(at, ps.index("picktown.py\", '--iso'"))
        self.assertRegex(ps, r"\$sbpy, '--config', \$cfgPath, 'leap'\)")
        self.assertRegex(ps, r'WARNING leap: ')

    def test_all_of_soras_models_get_them(self):
        conv = read("builder", "gmod", "compile.py")
        self.assertIn("bosscap.add(seq_s, args.leaps", conv)
        self.assertIn('getattr(args, "leaps", None)', conv, "the forms' too")
        self.assertLess(conv.index("leap.roxas_poses(args.bake"), conv.index("moves, own = roxas.motions(his"))


if __name__ == "__main__":
    unittest.main()
