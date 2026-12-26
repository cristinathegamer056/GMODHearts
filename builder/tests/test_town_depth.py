"""Why the town is drawn from a view in each area's own axes, and by how much a lifted list is nearer (cl_town.lua near, OVER): the way of a corner to the depth buffer in 32-bit numbers, as
Source and the card reckon it. A made-up wall with a picture on it. near = 3 is what the game has (measured 2026-12-25)"""
import os
import re
import sys
import unittest

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from town import over   # noqa: E402

F = np.float32
LUA = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "addon", "kh2sora", "lua", "kh2sora", "cl_town.lua")
FAR = np.array([-1750.0, -14000.0, 100.0])                      # so far from the map's middle some areas lie


def times(m, p):
    out = []
    for r in m:
        s = np.zeros(len(p), F)
        for k in range(4):
            s = (s + (p[:, k] * r[k]).astype(F)).astype(F)
        out.append(s)
    return np.stack(out, -1)


def view(eye, to, near=3.0, far=28000.0):
    a = (to - eye) / np.linalg.norm(to - eye)
    r = np.cross(a, (0, 0, 1))
    r /= np.linalg.norm(r)
    v = np.eye(4)
    v[:3, :3] = r, np.cross(r, a), -a
    v[:3, 3] = -v[:3, :3] @ eye
    p = np.zeros((4, 4))
    p[0, 0], p[1, 1], p[2, 2], p[2, 3], p[3, 2] = 1, 16 / 9, far / (near - far), near * far / (near - far), -1
    return (p.astype(F) @ v.astype(F)).astype(F)


def depth(tri, move, scale, mat, at=None):
    """-> (the depth at the places `at` of the screen, 24 bits; the places: some inside the triangle)"""
    model = np.concatenate([np.eye(3) * scale, np.reshape(move, (3, 1))], 1).astype(F)
    one = np.ones((3, 1), F)
    c = times(mat, np.concatenate([times(model, np.concatenate([tri.astype(F), one], 1)), one], 1))
    s, z = (c[:, :2] / c[:, 3:]).astype(float), (c[:, 2] / c[:, 3]).astype(F).astype(float)
    if at is None:
        w = np.array([(a, b) for a in (0.1, 0.3, 0.5, 0.7) for b in (0.1, 0.2, 0.25)])
        at = s[0] + w[:, :1] * (s[1] - s[0]) + w[:, 1:] * (s[2] - s[0])
    e, f, d = s[1] - s[0], s[2] - s[0], at - s[0]
    det = e[0] * f[1] - e[1] * f[0]
    u, v = (d[:, 0] * f[1] - d[:, 1] * f[0]) / det, (e[0] * d[:, 1] - e[1] * d[:, 0]) / det
    return np.floor((z[0] + u * (z[1] - z[0]) + v * (z[2] - z[0])) * 2 ** 24 + 0.5), at


def lost(gap, own, lift=0.0, looks=300):
    """the share of looks in which something of the picture is behind its wall"""
    g, bad = np.random.default_rng(2), 0
    wall = np.array([[0, -900, -500], [0, 1500, -500], [0, -100, 1300]], float)
    for _ in range(looks):
        y, z = g.uniform(-60, 60, 2)
        pic = np.array([[gap, y, z], [gap, y + 50, z + 3], [gap, y + 4, z + 40]])
        eye = np.array([g.uniform(300, 1200), g.uniform(-300, 300), g.uniform(20, 120)])
        base = np.zeros(3) if own else FAR
        e = eye + base
        mat = view(e, pic.mean(0) + base)
        a, at = depth(pic, base * (1 - lift) + e * lift, 1 - lift, mat) if lift else depth(pic, base, 1, mat)
        bad += bool((a >= depth(wall, base, 1, mat, at)[0]).any())     # (the wall is drawn later and wins where they are the same)
    return bad / looks


class Depth(unittest.TestCase):
    def test_far_from_the_maps_middle_a_picture_sinks_into_its_wall(self):
        """0.12 u before the wall, as KH2 hangs some of them: that is what fails in the game. 0.35 u is enough from so near"""
        self.assertGreater(lost(0.125, own=False), 0.02)
        self.assertEqual(lost(0.125, own=True), 0)
        self.assertLess(lost(0.35, own=False), lost(0.125, own=False))

    def test_in_one_plane_only_the_step_helps(self):
        with open(LUA, encoding="utf-8") as f:
            step = float(re.search(r"^local OVER = ([\d.]+)", f.read(), re.M).group(1))
        self.assertGreater(lost(0, own=True), 0.5)
        self.assertEqual(lost(0, own=True, lift=step), 0)

    def test_the_glow_stands_before_every_lifted_lamp(self):
        with open(LUA, encoding="utf-8") as f, open(LUA.replace("cl_town.lua", "cl_townglow.lua"), encoding="utf-8") as g:
            step, closer = float(re.search(r"^local OVER = ([\d.]+)", f.read(), re.M).group(1)), float(re.search(r"^local CLOSER = ([\d.]+)", g.read(), re.M).group(1))
        self.assertLess(closer, 1 - over.MOST * step - 0.0004)


if __name__ == "__main__":
    unittest.main()
