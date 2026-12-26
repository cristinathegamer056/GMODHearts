"""Roxas's form outfits: the picture tools without SciPy (gmod/roxasforms/px.py), each against its own definition, worked out the slow way."""
import os
import sys
import unittest

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from gmod.roxasforms import px  # noqa: E402

RNG = np.random.default_rng(7)


def far(b):
    """(h, w) bool -> the distance of each point to the nearest False one, all against all"""
    z = np.argwhere(~b)
    y, x = np.indices(b.shape)
    return np.sqrt(((y[..., None] - z[:, 0]) ** 2 + (x[..., None] - z[:, 1]) ** 2).min(-1))


class Px(unittest.TestCase):
    def test_edt_is_the_distance_to_the_nearest_false_point(self):
        for share in (.02, .5, .97):
            b = RNG.random((41, 57)) < share
            np.testing.assert_allclose(px.edt(b), far(b), atol=1e-4)

    def test_edt_finds_that_point_too(self):
        b = RNG.random((40, 33)) < .95
        d, (iy, ix) = px.edt(b, True)
        self.assertFalse(b[iy, ix].any())
        y, x = np.indices(b.shape)
        np.testing.assert_allclose(np.hypot(y - iy, x - ix), d, atol=1e-4)

    def test_edt_without_a_false_point_is_far_everywhere(self):
        self.assertTrue((px.edt(np.ones((8, 9), bool)) > 1000).all())

    def test_near_is_the_same_up_to_its_reach(self):
        b = RNG.random((41, 57)) < .97
        np.testing.assert_allclose(np.minimum(px.near(b, 4), 4), np.minimum(far(b), 4), atol=1e-4)

    def test_blur_is_a_gauss_curve_mirrored_at_the_edges(self):
        a = RNG.random((30, 44)) * 255
        for s in (.55, 2.2, 7):          # (7: the way over the frequencies)
            r = int(4 * s + .5)
            k = np.exp(-.5 * (np.arange(-r, r + 1) / s) ** 2)
            k /= k.sum()
            p = np.pad(a, r, mode="symmetric")
            p = np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), 0, p)
            p = np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), 1, p)
            np.testing.assert_allclose(px.blur(a.astype(np.float32), s), p, atol=2e-3)

    def test_blur_takes_another_width_down_than_across(self):
        a = np.zeros((21, 21), np.float32)
        a[10, 10] = 1
        b = px.blur(a, (2, 0))
        self.assertGreater(b[13, 10], .05)
        self.assertEqual(b[10, 11], 0)

    def test_close_grey_fills_gaps_narrower_than_the_square(self):
        a = np.ones((40, 40), np.float32)
        a[18:22, 5:9] = 0                # 4 wide
        a[:, 20:32] = 0                  # 12 wide
        b = px.close_grey(a, 7)
        self.assertEqual(b[20, 7], 1)
        self.assertEqual(b[20, 26], 0)

    def test_close_and_open_by_steps_or_by_a_box(self):
        a = np.zeros((40, 60), bool)
        a[10:30, 10:20] = a[10:30, 24:40] = True
        self.assertTrue(px.close_box(a, 1, 9)[20, 22])
        self.assertFalse(px.close_box(a, 1, 3)[20, 22])
        self.assertTrue(px.close_steps(a, 3)[20, 22])
        a[5, 50] = True
        b = px.open_steps(a, 2)
        self.assertFalse(b[5, 50])
        self.assertTrue(b[20, 15])

    def test_largest_keeps_the_biggest_piece_only(self):
        a = np.zeros((30, 30), bool)
        a[2:5, 2:5] = True
        a[10:20, 10] = a[19, 10:25] = a[10:20, 24] = True      # a U: one piece, though its arms do not touch in most rows
        a[5, 5] = True                                         # touches the square only by its corner
        b = px.largest(a)
        self.assertEqual(b.sum(), 10 + 14 + 9)
        self.assertTrue(b[12, 10] and b[12, 24])

    def test_look_reads_between_points(self):
        a = np.arange(12, dtype=np.float32).reshape(3, 4)
        y, x = np.array([0, 1.5, 2, -.2]), np.array([.5, 2, 3, 1])
        np.testing.assert_allclose(px.look(a, y, x), [.5, 8, 11, 0], atol=1e-6)
        np.testing.assert_allclose(px.look(a, y, x, edge=True), [.5, 8, 11, 1], atol=1e-6)


if __name__ == "__main__":
    unittest.main()
