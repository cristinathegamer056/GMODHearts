"""builder/town/over.py: of two pieces in one plane the later one lies over the other, a level nearer. Made-up faces"""
import copy
import os
import sys
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
from town import over   # noqa: E402


def quad(x0, y0, x1, y1, z=0.0, turned=False):
    c = [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]
    p = [c[i] for i in ((0, 1, 2, 0, 2, 3) if not turned else (0, 1, 3, 1, 2, 3))]
    return [v for x, y, z_ in p for v in (x, -z_, y, x / 64, y / 64, 9, 9, 9, 255)]          # (a wall: its height is y; z = how far before it, on the side it is wound for)


def lst(tris, how="solid", **k):
    return dict({"cell": "q1", "pic": 0, "how": how, "order": 1, "tris": tris}, **k)


class Over(unittest.TestCase):
    def levels(self, layers, after=None):
        was = copy.deepcopy(layers)
        got, a = over.lift(layers, after)
        self.assertEqual(layers, was, "its own lists stay")
        whole = lambda ls: sorted(tuple(t) for l in ls for t in np.reshape(l["tris"], (-1, 27)).tolist())   # noqa: E731
        self.assertEqual(whole(got), whole(was), "not a triangle more or less")
        return [l.get("over", 0) for l in got], got, a

    def test_the_later_one_lies_over_it(self):
        wall, poster, note = quad(0, 0, 400, 200), quad(100, 50, 160, 120), quad(110, 60, 130, 80)
        self.assertEqual(self.levels([lst(wall), lst(poster), lst(note)])[0], [0, 1, 2])
        self.assertEqual(self.levels([lst(poster), lst(wall)])[0], [0, 1])                 # (KH2 draws the wall later: then it is the wall one sees)

    def test_only_what_lies_on_something(self):
        wall, beside, touches, other = quad(0, 0, 400, 200), quad(500, 0, 600, 100), quad(400, 0, 500, 200), quad(100, 50, 160, 120, 5)
        self.assertEqual(self.levels([lst(wall), lst(beside), lst(touches), lst(other)])[0], [0] * 4)
        same = self.levels([lst(wall), lst(quad(0, 0, 400, 200))])[0]                       # the same corners: the card gets the same depth, the later one is seen
        self.assertEqual(same, [0, 0])
        self.assertEqual(self.levels([lst(wall), lst(quad(0, 0, 400, 200, turned=True))])[0], [0, 1])

    def test_what_hangs_before_it_stays_before_it(self):
        """a wall that is lifted takes along what lies a little before it, else that would be behind it from afar"""
        under, wall, poster, far = quad(0, 0, 400, 100), quad(0, 0, 400, 200), quad(100, 50, 160, 90, 0.35), quad(100, 50, 160, 90, 3)
        self.assertEqual(self.levels([lst(under), lst(wall), lst(quad(100, 50, 160, 90, 1.9))])[0], [0, 1, 1])     # (a sign as thick as a hand: else gone from 3,800 u away)
        self.assertEqual(self.levels([lst(under), lst(wall), lst(poster), lst(far)])[0], [0, 1, 1, 0])

    def test_wound_against_each_other(self):
        """a small thing a little before a lifted wall, wound the other way: it goes along"""
        turned = [v for t in np.reshape(quad(100, 50, 160, 90, 0.4), (-1, 27)).tolist() for v in t[9:18] + t[:9] + t[18:]]
        self.assertEqual(self.levels([lst(quad(0, 0, 400, 100)), lst(quad(0, 0, 400, 200)), lst(turned)])[0], [0, 1, 1])

    def test_a_gap_the_game_cannot_hold(self):
        """KH2 has the poster a hair before the wall and draws the wall later: the numbers in 1/32 u make one plane of them, but the poster is the one in front"""
        poster, wall = quad(100, 50, 160, 120, 0.012), quad(0, 0, 400, 200)
        self.assertEqual(self.levels([lst(poster), lst(wall)])[0], [1, 0])
        self.assertEqual(self.levels([lst(wall), lst(poster)])[0], [0, 1])
        self.assertEqual(self.levels([lst(poster), lst(quad(0, 0, 400, 200, 0.0118))])[0], [0, 1])          # (no gap worth the name: the order)

    def test_a_ring_lifts_nothing_to_the_top(self):
        """a over b over c over a cannot be: KH2's leaning pieces. They stay as they are"""
        a, b = [0, 0, 1], [1, 2, 0]
        self.assertEqual(over.ring([(0, 1), (1, 2), (2, 0), (2, 3)]), {0, 1, 2})
        self.assertEqual(over.ring(list(zip(a, b))[:2]), set())

    def test_rounds(self):
        got = over.rounds([(1, 2), (2, 3), (3, 1), (3, 4), (4, 5), (6, 5)])
        self.assertEqual(got[1], got[2])
        self.assertEqual(got[2], got[3])
        self.assertEqual(len({got[k] for k in (1, 4, 5, 6)}), 4)
        self.assertEqual(over.rounds([]), {})
        self.assertEqual(len(set(over.rounds([(i, i + 1) for i in range(5000)]).values())), 5001)      # (long ways: no recursion)

    def test_nothing_climbs_by_a_round(self):
        """b lies on a, c hangs before b, and a before c (leaning faces, KH2 has them): not all to the top. The pair that is farthest apart is given up"""
        pairs = lambda X, n, size, clear: [(0, 1, 0.0), (1, 2, near[0]), (0, 2, near[1])]   # noqa: E731
        near = [0.2, 1.5]
        front = {(0, 1): 0, (1, 2): 1, (0, 2): -1}
        faces = [lst(quad(0, 0, 100 + i, 100)[:27]) for i in range(3)]
        kh2 = [over._faces([f])[4][0] for f in faces]
        which = lambda t: next(i for i, k in enumerate(kh2) if np.array_equal(k, t))   # noqa: E731
        with mock.patch.object(over, "_pairs", pairs), mock.patch.object(over, "_front", lambda a, b: front[which(a), which(b)]):
            self.assertEqual(over.levels(faces), [0, 1, 1])
            near[:] = 1.5, 0.2
            self.assertEqual(over.levels(faces), [0, 1, 0])

    def test_within_one_list(self):
        """only the triangles that lie over others get a list of their own, right behind; the place of the shadows moves along"""
        both = quad(0, 0, 400, 200) + quad(100, 50, 160, 120)
        lv, got, after = self.levels([lst(both, bright=True), lst(quad(900, 0, 950, 50))], 2)
        self.assertEqual((lv, after), ([0, 1, 0], 3))
        self.assertEqual((len(got[0]["tris"]), len(got[1]["tris"]), got[1]["bright"]), (54, 54, True))
        self.assertEqual(self.levels([lst(quad(900, 0, 950, 50)), lst(both)], 1)[2], 1)

    def test_see_through_lists_keep_their_order(self):
        """their order is what one sees; and two of them never fight, for they leave no depth"""
        wall, on, off = quad(0, 0, 400, 200), quad(100, 50, 160, 120), quad(900, 0, 950, 50)
        layers = [lst(wall), lst(on + off + on, "alpha"), lst(off, "add")]
        lv, got, _ = self.levels(layers)
        self.assertEqual(lv, [0, 1, 0, 1, 0])
        self.assertEqual([v for l in got[1:4] for v in l["tris"]], layers[1]["tris"])
        self.assertEqual(self.levels([lst(wall, "alpha"), lst(on, "alpha")])[0], [0, 0])

    def test_not_more_than_the_lamps_allow(self):
        many = [lst(quad(0, 0, 400 - 30 * i, 200)) for i in range(7)]
        self.assertEqual(self.levels(many)[0], [0, 1, 2, 3, 3, 3, 3])
        self.assertEqual(over.MOST, 3)

    def test_areas_that_are_never_shown_together(self):
        """a stand-in for the other area (seam.py alone) and what is there only beside it"""
        wall, on = quad(0, 0, 400, 200), quad(100, 50, 160, 120)
        lv, got, _ = self.levels([lst(wall), lst(on, alone="tt99")])
        self.assertEqual((lv, got[1]["alone"]), ([0, 1], "tt99"))

    def test_never_shown_together(self):
        """what is there only without the neighbour, and what only with him (seam.py): neither lies on the other"""
        wall, on = quad(0, 0, 400, 200), quad(100, 50, 160, 120)
        self.assertEqual(self.levels([lst(wall, alone="tt98"), lst(on, both="tt98")])[0], [0, 0])
        self.assertEqual(self.levels([lst(wall, both="tt98"), lst(on, both="tt97")])[0], [0, 0])
        self.assertEqual(self.levels([lst(wall, both="tt98"), lst(on, both="tt98")])[0], [0, 1])
        self.assertEqual(self.levels([lst(wall, alone="tt97"), lst(on, both="tt98")])[0], [0, 1])

    def test_nothing_to_do(self):
        self.assertEqual(over.lift([], 0), ([], 0))
        self.assertEqual(self.levels([lst([0.0] * 27)])[0], [0])                             # a triangle without a size


if __name__ == "__main__":
    unittest.main()
