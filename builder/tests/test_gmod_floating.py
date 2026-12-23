"""D-BOSS-89: KH2's Game Over motion as a sequence of Sora's models (builder/gmod/floating.py). Made-up poses, no KH2 data."""
import os
import re
import struct
import sys
import tempfile
import unittest

import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "builder"))
from gmod import face, floating, qc  # noqa: E402


def skrp_bytes(slots, n_bones):
    """{slot: poses} -> an SKRP v1: 3 x 4 rows r0 r1 r2 r3 of a row-vector matrix; bone b of pose p at (slot, p, b), bone 1 turned by p"""
    head = 16 + 8 * len(slots)
    off, dirs, body = head, b"", b""
    for s, n in slots.items():
        dirs += struct.pack("<HHI", s, n, off)
        a = np.zeros((n, n_bones, 4, 3), "<f4")
        a[:, :, :3] = np.eye(3)
        for p in range(n):
            c, d = np.cos(p * 0.3), np.sin(p * 0.3)
            a[p, 1, :3] = [[c, d, 0], [-d, c, 0], [0, 0, 1]]
            a[p, :, 3] = [[s, p, b] for b in range(n_bones)]
        body += a.tobytes()
        off += a.nbytes
    return b"SKRP" + struct.pack("<III", 1, len(slots), n_bones) + dirs + body


def bake(slots=None, n_bones=5):
    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, "out"))
    if slots is not None:
        with open(floating.path(d), "wb") as f:
            f.write(skrp_bytes(slots, n_bones))
    return d


class Sequence(unittest.TestCase):
    def run_it(self, d, n_bones=5):
        lines = []
        return floating.sequences(d, n_bones, log=lines.append, n_body=3, palm=1), lines

    def test_his_body_moves_and_the_keyblade_lies_still_in_the_palm(self):
        seqs, lines = self.run_it(bake({252: 4}))
        fr = seqs["floating"]
        self.assertEqual(fr.shape, (4, 5, 4, 4))
        np.testing.assert_allclose(fr[3, 2, :3, 3], (252, 3, 2))
        rel = np.linalg.inv(fr[:, 1])[:, None] @ fr[:, 3:]
        np.testing.assert_allclose(rel, np.broadcast_to(rel[0], rel.shape), atol=1e-4)
        self.assertEqual([x for x in lines if "WARNING" in x], [])

    def test_without_it_one_warning(self):
        for d, n, why in ((bake(), 5, "run Build-KH2 again"), (bake({252: 2}, 4), 5, "bones"), (bake({7: 2}), 5, "slot 252")):
            seqs, lines = self.run_it(d, n)
            self.assertEqual((seqs, len(lines)), ({}, 1))
            self.assertRegex(lines[0], r"^WARNING floating: .*ragdoll")
            self.assertIn(why, lines[0])

    def test_a_damaged_file_costs_only_itself(self):
        good = skrp_bytes({252: 4}, 5)
        for data in (b"", good[:10], good[:20], good[:-100], b"XXXX" + good[4:]):
            d = bake()
            with open(floating.path(d), "wb") as f:
                f.write(data)
            seqs, lines = self.run_it(d)
            self.assertEqual((seqs, len(lines)), ({}, 1))
            self.assertRegex(lines[0], r"^WARNING floating: .*cannot be read")

    def test_his_face(self):
        self.assertEqual(floating.faces(bake()), {})
        self.assertEqual(floating.faces(bake({252: 2})), {"floating": [(0, 300, 87)], "floating_rx": [(0, 300, 10)]})

    def test_a_loop_with_the_long_fade(self):
        t = qc.text("m", "ref.smd", [("idle", "i.smd"), ("floating", "f.smd")])
        self.assertIn('$animation "a_floating" "f.smd" fps 60 loop', t)
        self.assertRegex(t, r'\$sequence "floating_b16" "a_floating" fadein 0\.26')


class RoxasOwn(unittest.TestCase):
    def run_it(self, data, n_bones=5):
        d, lines = bake(), []
        if data is not None:
            with open(os.path.join(d, "out", floating.ROXAS_POSE), "wb") as f:
                f.write(data)
        return floating.roxas_pose(d, n_bones, log=lines.append), lines

    def test_it_is_read(self):
        fr, lines = self.run_it(skrp_bytes({252: 4}, 6))
        self.assertEqual((fr.shape, lines), ((4, 6, 4, 4), []))
        np.testing.assert_allclose(fr[2, 3, :3, 3], (252, 2, 3))

    def test_an_older_bake_or_a_bad_file_leaves_the_physics(self):
        fr, lines = self.run_it(None)
        self.assertIsNone(fr)
        self.assertRegex(lines[0], r"^roxas: no .*only swing")
        good = skrp_bytes({252: 4}, 5)
        for data in (b"", good[:-50], skrp_bytes({252: 2}, 4), skrp_bytes({7: 2}, 5)):
            fr, lines = self.run_it(data)
            self.assertEqual((fr, len(lines)), (None, 1))
            self.assertRegex(lines[0], r"^WARNING roxas: ")


class Wired(unittest.TestCase):
    def test_names_of_both_sides(self):
        with open(os.path.join(REPO, "addon", "kh2sora", "lua", "kh2sora", "core", "floating.lua"), encoding="utf-8") as f:
            lua = f.read()
        self.assertIn('Floating.SEQ, Floating.FADED, Floating.LEN = "%s", "%s_b16", 300' % (floating.NAME, floating.NAME), lua)

    def test_roxas_own_motion(self):
        """his hair and clothes: his own motion there, from both builds, into the model that has his other ones"""
        def read(*p):
            with open(os.path.join(REPO, *p), encoding="utf-8-sig") as f:
                return f.read()
        self.assertIn('Floating.ROXAS_FACE = "%s"' % floating.ROXAS_NAME, read("addon", "kh2sora", "lua", "kh2sora", "core", "floating.lua"))
        src = read("builder", "sorabuild", "steps", "bakes.py")
        step = src[src.index("def _floating(ctx):"):src.index("def _allies(")]
        self.assertIn(floating.ROXAS_POSE, step)
        self.assertIn("dict(ROXAS, SORABAKE_MSET=flat", step)
        self.assertLess(step.index('"252:2"'), step.index('"252:14"'))
        self.assertIn('"out\\${s}_roxas_pose.bin"', read("tools", "Build-KH2.ps1"))
        conv = read("builder", "gmod", "compile.py")
        self.assertLess(conv.index("floating.roxas_pose(args.bake"), conv.index("moves, own = roxas.motions(his"))

    def test_convert_uses_it(self):
        with open(os.path.join(REPO, "builder", "gmod", "compile.py"), encoding="utf-8") as f:
            src = f.read()
        at = src.index("floating.sequences(bake")
        self.assertLess(src.index("seq_s = {name: source_mats"), at)
        self.assertLess(at, src.index("jobs = [prepare_models(args, \"sora\""))
        with open(face.__file__, encoding="utf-8") as f:
            self.assertIn("**floating.faces(bake)", f.read())

    def test_both_builds_have_the_file(self):
        for n in ("kh2_files.json", "kh2_files_ps2.json"):
            with open(os.path.join(REPO, "builder", "sorabuild", "kit", n), encoding="utf-8") as f:
                self.assertRegex(f.read(), r"obj/GAMEOVER\.mset")

    def test_the_build_copies_it(self):
        with open(os.path.join(REPO, "tools", "Build-KH2.ps1"), encoding="utf-8-sig") as f:
            src = f.read()
        self.assertEqual(floating.POSE, "floating_pose.bin")
        self.assertEqual(len(re.findall(r"foreach \(\$s in \$OptSteps\)", src)), 2)
        self.assertIn('"out\\${s}_pose.bin"', src)


if __name__ == "__main__":
    unittest.main()
