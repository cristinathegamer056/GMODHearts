"""builder/town/gaps.py: a slit beside a passage through which one sees into nothing gets a piece of wall. Made up: a corridor along y, its walls at x = 0 and x = 100, a slit of
40 u in the one at x = 100. No KH2 numbers."""
import copy
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
from town import gaps, ground   # noqa: E402

AT = np.array((10.4, 200.3, 0.0))


def wall(x, y0, y1, z0, z1, light=100, pic=0):
    """u goes with y, 1/50 a unit; v with z ; the light falls towards y1"""
    c = [(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)]
    v = [[*p, p[1] / 50, 1 - p[2] / 100, light - p[1] / 10, light, light, 255] for p in c]
    return {"pic": pic, "cell": "q1", "how": "solid", "order": 1, "tris": [n for i in (0, 1, 2, 0, 2, 3) for n in v[i]]}


def floor(y0, y1):
    c = [(-60, y0), (160, y0), (160, y1), (-60, y1)]
    v = [[x, y, 0, x / 64, y / 64, 90, 90, 90, 255] for x, y in c]
    return {"pic": 5, "cell": "q1", "how": "solid", "order": 1, "tris": [n for i in (0, 1, 2, 0, 2, 3) for n in v[i]]}


def there(l):
    t = np.array(l["tris"], float).reshape(-1, 9)
    t[:, :3] -= AT
    return dict(l, tris=np.round(t, 4).reshape(-1).tolist())


def place(slit=True):
    end = 180 if slit else 220
    A = {"layers": [floor(0, 200), wall(0, 0, 200, 0, 300), wall(100, 0, end, 0, 300), wall(200, -100, 0, 0, 90)], "shade": {"after": 4}, "with": ["bb"]}
    B = {"layers": [there(floor(200, 400)), there(wall(0, 200, 400, 0, 300)), there(wall(100, 220, 400, 0, 40, 80, 1)), there(wall(100, 220, 400, 40, 200, 80, 2))], "with": ["aa"]}
    for p, y in ((A, 0), (B, 400)):      # both ends are closed: nobody is to look out there
        l = {"pic": 9, "cell": "q1", "how": "solid", "order": 2, "tris": [n for x, z in ((0, 0), (100, 0), (100, 300), (0, 0), (100, 300), (0, 300)) for n in (x, y, z, 0, 0, 9, 9, 9, 255)]}
        p["layers"].append(l if p is A else there(l))

    def f(x, y0, y1):
        return ground.Face(np.array([(x, y0, 0), (x, y1, 0), (x, y1, 200), (x, y0, 200)], float), np.array((1.0, 0, 0)), 0, 0)
    solid = [f(0, 0, 400), f(100, 0, end), f(100, 220, 400)]
    spots = [(50, y, 0) for y in range(20, 400, 20)]
    return A, B, solid, spots


class Gaps(unittest.TestCase):
    def close(self, *a):
        A, B, solid, spots = place(*a)
        walls, left = gaps.close(("aa", A, np.zeros(3)), ("bb", B, AT), solid, spots, 1)
        self.assertEqual(left, 0)
        return A, B, walls

    def test_one_sees_nothing_through_it_any_more(self):
        A, B, solid, spots = place()
        self.assertTrue(gaps.void(("aa", A, np.zeros(3)), ("bb", B, AT), spots))
        gaps.close(("aa", A, np.zeros(3)), ("bb", B, AT), solid, spots, 1)
        self.assertFalse(gaps.void(("aa", A, np.zeros(3)), ("bb", B, AT), spots))

    def test_the_neighbour_s_wall_goes_on(self):
        A0, B0, _, _ = place()
        A, B, solid = self.close()
        self.assertEqual(A, A0)                                                      # (the wall of the second one stands nearer to KH2's height)
        new = [l for l in B["layers"] if l not in B0["layers"]]
        self.assertEqual([l["pic"] for l in new], [1, 2])                            # each of its bands with its own picture
        for l, (z0, z1) in zip(new, ((0, 40), (40, 200))):
            t = np.array(l["tris"]).reshape(-1, 9)
            t[:, :3] += AT
            self.assertEqual({"pic", "cell", "how", "order", "tris"}, set(l))
            np.testing.assert_allclose([t[:, 0].min(), t[:, 0].max(), t[:, 1].min(), t[:, 1].max(), t[:, 2].min(), t[:, 2].max()], [100, 100, 180, 220, z0, z1], atol=0.01)
            np.testing.assert_allclose(t[:, 3], t[:, 1] / 50, atol=0.001)            # the picture goes on without a jump
            np.testing.assert_allclose(t[:, 4], 1 - t[:, 2] / 100, atol=0.001)
            self.assertEqual(set(t[:, 5]), {80 - 22})                                # the light it has at its edge
            n = np.cross(t[1::3, :3] - t[::3, :3], t[2::3, :3] - t[::3, :3])
            self.assertEqual({float(x) for x in np.sign(n[:, 0])}, {-1.0, 1.0})      # to be seen from both sides
        self.assertEqual(B["layers"].index(new[0]), 3)                               # behind the list it goes on from
        self.assertEqual(len(solid), 1)
        w = np.array(solid[0][1:]).reshape(-1, 3)
        self.assertEqual((solid[0][0], w[:, 1].min(), w[:, 1].max(), w[:, 2].min()), ("w", 180, 220, 0))

    def test_a_cornice_is_no_wall(self):
        """narrow strips stand out over the two walls, nearer to the slit's solid sides"""
        A, B, solid, spots = place()
        A["layers"].append(dict(wall(97, 100, 182, 170, 186, pic=7)))
        A["layers"].append(dict(wall(97, 100, 182, 280, 296, pic=7)))
        B["layers"].append(there(wall(97, 218, 300, 170, 186, pic=7)))
        solid[1] = ground.Face(solid[1].p + (-3, 2, 0) * (solid[1].p[:, 1:2] > 100), solid[1].n, 0, 0)
        solid[2] = ground.Face(solid[2].p - (0, 2, 0) * (solid[2].p[:, 1:2] < 300), solid[2].n, 0, 0)
        gaps.close(("aa", A, np.zeros(3)), ("bb", B, AT), solid, spots, 1)
        self.assertFalse(gaps.void(("aa", A, np.zeros(3)), ("bb", B, AT), spots))
        self.assertEqual(sorted(l["pic"] for l in B["layers"]).count(1), 2)

    def test_behind_a_cornice_too(self):
        """where a cornice hides it, the wall itself has no edge: the band below goes on up to the next one, its picture too, else one sees a slot when one looks up"""
        A, B, solid, spots = place()
        B["layers"][3] = there(wall(100, 220, 400, 70, 200, 80, 2))
        gaps.close(("aa", A, np.zeros(3)), ("bb", B, AT), solid, spots, 1)
        t = np.concatenate([np.array(l["tris"]).reshape(-1, 3, 9) for l in B["layers"] if l["pic"] in (1, 2)])
        t[..., :3] += AT
        t = t[t[..., 1].max(1) < 220.01]
        for z in range(5, 200, 10):
            hit = gaps._blind(t[..., :3], np.array((50.0, 200.0, z)), np.array([(1.0, 0.01, 0)]))
            self.assertFalse(hit[0], z)
        new = t[(t[..., 2].min(1) > 39) & (t[..., 2].max(1) < 71)].reshape(-1, 9)
        np.testing.assert_allclose(new[:, 4], 1 - new[:, 2] / 100, atol=0.001)

    def test_for_the_camera_and_blades_from_both_sides(self):
        w = ["w", 0, 0, 0, 4, 0, 0, 4, 0, 9, 0, 0, 9]
        attack, camera = gaps.rays([w], [[7, 0, 0, 0, 1, 0, 0, 1, 1, 0], [9, 0, 0, 0, 1, 0, 0, 1, 1, 0], [9, 0, 0, 1, 1, 0, 1, 1, 1, 1]])
        self.assertEqual(attack, [w, ["w", 0, 0, 9, 4, 0, 9, 4, 0, 0, 0, 0, 0]])
        self.assertEqual(camera, [[9] + f[1:] for f in attack])
        self.assertEqual(gaps.rays([w], [])[1][0][0], 0)

    def test_nothing_open(self):
        A, B, solid, spots = place(False)
        was = copy.deepcopy((A, B))
        with self.assertRaisesRegex(ValueError, "no gap"):
            gaps.close(("aa", A, np.zeros(3)), ("bb", B, AT), solid, spots, 1)
        self.assertEqual((A, B), was)

    def test_a_hole_that_is_no_slit(self):
        """one sees into nothing, but nothing near it could go on"""
        A, B, solid, spots = place()
        B["layers"], solid = [l for l in B["layers"] if l["pic"] not in (1, 2)], solid[:2]
        with self.assertRaisesRegex(ValueError, "no two walls stand"):
            gaps.close(("aa", A, np.zeros(3)), ("bb", B, AT), solid, spots, 1)

    def test_the_shadows_place_moves_with_the_lists(self):
        A, B, solid, spots = place()
        B["shade"] = {"after": 3}
        gaps.close(("aa", A, np.zeros(3)), ("bb", B, AT), solid, spots, 1)
        self.assertEqual(B["shade"]["after"], 4)


if __name__ == "__main__":
    unittest.main()
