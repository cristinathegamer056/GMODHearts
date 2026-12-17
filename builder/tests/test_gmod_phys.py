"""Ragdoll collision pieces (plan Task 1). Synthetic stick figure only, no KH2 data.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_phys.py
"""
import os
import re
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from gmod import phys, smd  # noqa: E402

BONES = ["b000", "b067", "b012", "b015", "b023"]   # root, upper, lower, leaf, twist
POS = np.array([[0, 0, 0], [0, 0, 20], [0, 0, 40], [0, 0, 60], [0, 0, 50.0]])
CHILD = {"b000": "b067", "b067": "b012", "b012": "b015", "b015": None}


def segs():
    return phys.segments(POS, BONES, CHILD)


def cloud(a, b, r, n=40, seed=0):
    rng = np.random.RandomState(seed)
    t = rng.rand(n)[:, None]
    ang = rng.rand(n) * 6.28
    off = r * np.stack([np.cos(ang), np.sin(ang), np.zeros(n)], axis=1)
    return np.asarray(a) + t * (np.asarray(b) - np.asarray(a)) + off


class PhysTest(unittest.TestCase):
    def test_assign_nearest_segment(self):
        s = segs()
        keys = list(s)
        twist_verts = POS[4] + np.array([[2, 0, 0], [0, 2, 1], [-2, 0, -1.0]])   # on the lower segment
        got = [keys[i] for i in phys.assign(twist_verts, s)]
        self.assertEqual(got, ["b012"] * 3)
        self.assertNotIn("b023", s)

    def test_assign_leaf_gets_vertices_past_its_joint(self):
        s = segs()
        keys = list(s)
        past = POS[3] + np.array([[0, 0, 3.0], [1, 0, 6], [0, -1, 2]])   # beyond the leaf joint b015
        self.assertEqual([keys[i] for i in phys.assign(past, s)], ["b015"] * 3)
        inside = POS[2] + np.array([[2, 0, 10.0]])                       # inside b012's segment, off axis
        self.assertEqual([keys[i] for i in phys.assign(inside, s)], ["b012"])

    def test_prism_closed_convex(self):
        s = segs()
        for name, (a, b) in s.items():
            pts = cloud(a, b if b is not None else a + [0, 0, 10], 4.0)
            v, t = phys.prism(pts, a, b)
            edges = {}
            for tri in t:
                for i in range(3):
                    e = tuple(sorted((tri[i], tri[(i + 1) % 3])))
                    edges[e] = edges.get(e, 0) + 1
            self.assertTrue(all(c == 2 for c in edges.values()), name)
            for tri in t:
                n = np.cross(v[tri[1]] - v[tri[0]], v[tri[2]] - v[tri[0]])
                n /= np.linalg.norm(n)
                self.assertLessEqual(float(((v - v[tri[0]]) @ n).max()), 1e-6, name)

    def test_empty_cluster_min_piece(self):
        for a, b in (POS[1], POS[2]), (POS[3], None):
            v, _ = phys.prism(np.zeros((0, 3)), a, b)
            ext = v.max(axis=0) - v.min(axis=0)
            self.assertTrue(np.all(ext >= 2 * 1.5 - 1e-9), ext)

    def test_leaf_uses_extent(self):
        pts = cloud([0, 0, 50], [0, 0, 70], 2.0, n=200)
        v, _ = phys.prism(pts, POS[3], None)
        self.assertAlmostEqual(v[:, 2].min(), pts[:, 2].min(), delta=0.2)  # principal axis is slightly tilted by noise
        self.assertAlmostEqual(v[:, 2].max(), pts[:, 2].max(), delta=0.2)  # principal axis is slightly tilted by noise

    def test_smd_weights(self):
        names = ["b000", "b067", "b012"]
        parents = [-1, 0, 1]
        ref = [(np.zeros(3), np.zeros(3)) for _ in names]
        pieces = {"b067": phys.prism(cloud(POS[1], POS[2], 3), POS[1], POS[2]),
                  "b012": phys.prism(np.zeros((0, 3)), POS[2], None)}
        text = phys.phys_smd(names, parents, ref, pieces)
        body = text.split("triangles\n")[1].split("end")[0].strip().splitlines()
        self.assertEqual(body.count("phys"), sum(len(t) for _, t in pieces.values()))
        verts = [l for l in body if l != "phys"]
        want = {"b067": 1, "b012": 2}
        i = 0
        for bone, (_, ts) in pieces.items():
            for _ in range(len(ts) * 3):
                f = verts[i].split()
                self.assertEqual(int(f[0]), want[bone])
                self.assertEqual(f[-2:], [str(want[bone]), "1.000000"])
                self.assertEqual(f[-3], "1")
                i += 1
        self.assertEqual(i, len(verts))


def rot_x(deg):
    c, s_ = np.cos(np.radians(deg)), np.sin(np.radians(deg))
    return np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])


class LimitsTest(unittest.TestCase):
    def test_local_axis_identity(self):
        ax, sign, share = phys.local_axis(np.eye(3), np.array([0, 0, 1.0]))
        self.assertEqual((ax, sign), ("z", 1))
        self.assertAlmostEqual(share, 1.0)

    def test_local_axis_flip(self):
        ax, sign, share = phys.local_axis(rot_x(180), np.array([0, 0, 1.0]))
        self.assertEqual((ax, sign), ("z", -1))
        self.assertAlmostEqual(share, 1.0)

    def test_local_axis_tie_deterministic(self):
        v = np.array([-0.5, 0.2, -0.84])      # b067-like mix
        runs = {phys.local_axis(np.eye(3), v) for _ in range(5)}
        self.assertEqual(len(runs), 1)
        ax, sign, share = runs.pop()
        self.assertEqual((ax, sign), ("z", -1))
        self.assertLess(share, 0.9)
        # exact tie -> x before y before z
        self.assertEqual(phys.local_axis(np.eye(3), np.array([1.0, 1.0, 0]))[0], "x")
        self.assertEqual(phys.local_axis(np.eye(3), np.array([0, 1.0, 1.0]))[0], "y")

    def _pieces(self):
        pieces = {}
        for i, b in enumerate(phys.PHYS_BONES):
            a = np.array([0, 0, 10.0 * i])
            pieces[b] = phys.prism(cloud(a, a + [0, 0, 8], 2.0 + i % 3, seed=i), a, a + [0, 0, 8])
        return pieces

    def test_qc_block_has_all_bones(self):
        pieces = self._pieces()
        logs = []
        rots = {b: rot_x(180) if b == "b012" else np.eye(3) for b in phys.PHYS_BONES}
        txt = phys.qc_block("sora_body_phys.smd", rots, pieces, log=logs.append)
        self.assertIn('$collisionjoints "sora_body_phys.smd" {', txt)
        self.assertIn('$rootbone "b000"', txt)
        for b in phys.PHYS_BONES[1:]:
            self.assertRegex(txt, r'\$jointconstrain "%s" [xyz] limit ' % b)
            axes = re.findall(r'\$jointconstrain "%s" ([xyz]) limit' % b, txt)
            self.assertEqual(len(axes), len(set(axes)))        # never two constraints on one local axis
        self.assertNotIn('$jointconstrain "b000"', txt)
        m = phys.masses(pieces)
        self.assertAlmostEqual(sum(m.values()), 85.0, delta=0.01)
        self.assertIn("$mass 85", txt)
        # studiomdl gives volume * bias / sum(volume * bias): one bias line per piece, and that split = masses()
        bias = {b: float(x) for b, x in re.findall(r'\$jointmassbias "(b\d+)" ([\d.]+)', txt)}
        self.assertEqual(set(bias), set(pieces))
        vol = {b: phys._volume(*pieces[b]) for b in pieces}
        tot = sum(vol[b] * bias[b] for b in pieces)
        for b in pieces:
            self.assertAlmostEqual(85.0 * vol[b] * bias[b] / tot, m[b], delta=1e-3)
        self.assertGreater(m["b000"], m["b012"])            # pelvis heavier than a shin (the s6 sack fall)
        self.assertIn("$animatedfriction 1 400 0.5 0 0.3", txt)
        # knee bend (0..125) about model y; identity -> local y, sign +; flipped x 180 -> y negated -> -125 0
        self.assertIn('$jointconstrain "b015" y limit -30 30 0', txt)
        self.assertIn('$jointconstrain "b012" y limit -125 0 0', txt)
        self.assertIn('$jointconstrain "b041" y limit 0 125 0', txt)
        self.assertEqual(logs, [])      # all shares are 1.0 here, no overlaps (pieces stacked 10 apart)
        self.assertEqual(len(re.findall(r"\$jointcollide ", txt)), len(phys.COLLIDE))

    def test_overlap_and_collide_pairs(self):
        a = phys.prism(np.zeros((0, 3)), np.array([0, 0, 0.0]), np.array([0, 0, 8.0]))
        near = phys.prism(np.zeros((0, 3)), np.array([2.0, 0, 0]), np.array([2.0, 0, 8.0]))   # radius 1.5: overlaps
        far = phys.prism(np.zeros((0, 3)), np.array([10.0, 0, 0]), np.array([10.0, 0, 8.0]))
        self.assertTrue(phys.overlap(a, near))
        self.assertFalse(phys.overlap(a, far))
        logs = []
        got = phys.collide_pairs({"b010": a, "b039": near, "b012": a, "b041": far}, log=logs.append)
        self.assertEqual(got, [("b012", "b041")])
        self.assertEqual(logs, ["phys collide b010 b039: overlap at rest, left out"])


def rot_from_rows(r0, r1):
    """rotation whose rows r0, r1 (model x, y expressed in local axes) are the given directions (r1 orthogonalised)"""
    r0 = np.asarray(r0, float) / np.linalg.norm(r0)
    r1 = np.asarray(r1, float)
    r1 = r1 - (r1 @ r0) * r0
    r1 /= np.linalg.norm(r1)
    return np.array([r0, r1, np.cross(r0, r1)])


class AxisFallbackTest(unittest.TestCase):
    def _pieces(self):
        return {b: phys.prism(cloud([0, 0, 10 * i], [0, 0, 10 * i + 8], 2.0, seed=i), [0, 0, 10 * i], [0, 0, 10 * i + 8])
                for i, b in enumerate(phys.PHYS_BONES)}

    def _rots(self, bone, rot):
        r = {b: np.eye(3) for b in phys.PHYS_BONES}
        r[bone] = rot
        return r

    def test_two_model_axes_on_one_local_axis_fall_back(self):
        # model x (side) and model y (bend) both have their largest component on local x
        rot = rot_from_rows([0.75, 0.55, 0.37], [0.7, -0.5, -0.5])
        self.assertEqual(phys.local_axis(rot, phys.MODEL_AXES["bend"])[0], "x")
        self.assertEqual(phys.local_axis(rot, phys.MODEL_AXES["side"])[0], "x")
        logs = []
        txt = phys.qc_block("p.smd", self._rots("b012", rot), self._pieces(), log=logs.append)
        lines = re.findall(r'\$jointconstrain "b012" ([xyz]) limit (\S+) (\S+) 0', txt)
        axes = [l[0] for l in lines]
        self.assertEqual(len(axes), 3)
        self.assertEqual(len(set(axes)), 3)            # never two constraints on one local axis
        # bend keeps x; side takes the best unused axis for model x = (0.75, 0.55, 0.37): y; twist gets z
        self.assertEqual(axes, ["x", "y", "z"])
        # every joint in the block has distinct axes
        for b in phys.PHYS_BONES[1:]:
            ax = re.findall(r'\$jointconstrain "%s" ([xyz]) limit' % b, txt)
            self.assertEqual(len(ax), len(set(ax)))
        # the fallback axis has a low share, so it is logged
        self.assertTrue(any("b012 side -> local y" in m for m in logs), logs)

    def test_mixed_axis_logged_and_deterministic(self):
        # b067-like: model bend axis (y) sits at (-0.5, 0.2, -0.84) in the bone's local axes
        rot = rot_from_rows([0.8, 0.5, -0.1], [-0.5, 0.2, -0.84])
        out = []
        for _ in range(3):
            logs = []
            txt = phys.qc_block("p.smd", self._rots("b067", rot), self._pieces(), log=logs.append)
            out.append((txt, logs))
        self.assertEqual(out[0], out[1])
        self.assertEqual(out[1], out[2])
        txt, logs = out[0]
        ax, sign, share = phys.local_axis(rot, phys.MODEL_AXES["bend"])
        self.assertEqual((ax, sign), ("z", -1))
        self.assertLess(share, 0.9)
        self.assertTrue(any(m.startswith("phys joint b067 bend -> local z sign -1 share ") for m in logs), logs)
        # bend limits (-30, 20) are swapped and negated for sign -1
        self.assertIn('$jointconstrain "b067" z limit -20 30 0', txt)


if __name__ == "__main__":
    unittest.main()
