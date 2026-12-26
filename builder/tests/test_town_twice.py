"""builder/town/picture.py: triangles that lie twice in one place. The later one covers the other in KH2, so in ours too. A made-up area, no KH2 data."""
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import townfix as fix   # noqa: E402
from town import picture   # noqa: E402

FLAG, EARLY = 0x4001, 0x3C01                                           # order 16, 15
IMAGES = [np.full((128, 128, 3), c, np.uint8) for c in ((100, 50, 25), (9, 9, 9), (60, 60, 60))]
HERE_, THERE, AWAY = gf.quad(0, 0, 254, 254), gf.quad(500, 0, 754, 254), gf.quad(1000, 0, 1254, 254)


class Twice(unittest.TestCase):
    def go(self, *rows):
        """[(picture, corners)] in KH2's order -> [(picture, how many triangles)] in ours"""
        t = picture.table("t1", fix.with_picture(list(rows), [list(range(len(rows)))], [0], IMAGES), ())
        return [(l["pic"], len(l["tris"]) // 27) for l in t["layers"]]

    def test_the_later_one_is_drawn_later(self):
        """picture 1 is met first, but its second piece lies on picture 0's: a list of its own, after it"""
        got = self.go((1, FLAG, THERE), (0, FLAG, HERE_), (1, FLAG, HERE_))
        self.assertEqual([p for p, _n in got], [0, 1, 0])              # (pics are numbered as they come: 0 = the first met)
        self.assertEqual(len({n for _p, n in got}), 1)

    def test_what_comes_after_goes_on_in_the_later_list(self):
        got = self.go((1, FLAG, THERE), (0, FLAG, HERE_), (1, FLAG, HERE_), (1, FLAG, AWAY))
        self.assertEqual([p for p, _n in got], [0, 1, 0])
        self.assertEqual(got[2][1], 2 * got[0][1])

    def test_no_more_lists_than_needed(self):
        self.assertEqual([p for p, _n in self.go((1, FLAG, THERE), (0, FLAG, HERE_), (1, FLAG, AWAY))], [0, 1])      # nothing twice
        self.assertEqual([p for p, _n in self.go((1, FLAG, HERE_), (0, FLAG, HERE_), (1, FLAG, AWAY))], [0, 1])      # the later one is later as it is
        self.assertEqual([p for p, _n in self.go((1, FLAG, HERE_), (1, FLAG, HERE_), (0, FLAG, AWAY))], [0, 1])      # one picture

    def test_three_in_one_place(self):
        self.assertEqual([p for p, _n in self.go((1, FLAG, THERE), (2, FLAG, AWAY), (0, FLAG, HERE_), (1, FLAG, HERE_), (2, FLAG, HERE_))], [0, 1, 2, 0, 1])

    def test_another_order_number_decides_first(self):
        """KH2 draws a lower number first, whatever stands first in the list"""
        self.assertEqual([p for p, _n in self.go((1, FLAG, HERE_), (0, EARLY, HERE_), (1, FLAG, AWAY))], [1, 0])


if __name__ == "__main__":
    unittest.main()
