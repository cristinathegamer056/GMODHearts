"""Rooms (town/picture.py `behind`): what is behind everything where no sky goes all round. Made up."""
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import townfix as fix   # noqa: E402
from arena import kh2map   # noqa: E402
from town import picture   # noqa: E402

FLAG = 0x4001
PIC = [np.full((128, 128, 3), 90, np.uint8)]
LIGHT = bytes((7, 8, 9, 128)) + fix.light()[4:]


def area(sky):
    b = fix.with_picture([(0, FLAG, gf.quad(0, 0, 254, 254))], [[0]], [0], PIC, (sky or [], PIC, ())) if sky else fix.with_picture([(0, FLAG, gf.quad(0, 0, 254, 254))], [[0]], [0], PIC)
    return gf.bar([(t, n.encode(), LIGHT if t == 14 else x) for t, n, x in kh2map.parts(b) if sky or n != "SK0"])


class Behind(unittest.TestCase):
    def go(self, sky):
        return picture.table("t1", area(sky), ())

    def test_no_sky(self):
        t = self.go(None)
        self.assertEqual((t["sky"], t["behind"]), ([], [7, 8, 9]))

    def test_a_sky_before_one_window(self):
        for box in ((100, -9000, 9000, 9000), (-9000, -9000, 9000, -100)):
            self.assertEqual(self.go([(0, FLAG, gf.quad(*box, 25400.0))])["behind"], [7, 8, 9], box)

    def test_a_sky_all_round(self):
        self.assertNotIn("behind", self.go([(0, FLAG, gf.quad(-9000, -9000, 9000, 9000, 25400.0))]))
        self.assertNotIn("behind", self.go([(0, FLAG, gf.quad(100, -9000, 9000, 9000, 25400.0)), (0, FLAG, gf.quad(-9000, -9000, 9000, 9000, 25400.0))]))

    def test_only_clouds_cover_nothing(self):
        self.assertEqual(self.go([(0, FLAG | 0x100, gf.quad(-9000, -9000, 9000, 9000, 25400.0))])["behind"], [7, 8, 9])


if __name__ == "__main__":
    unittest.main()
