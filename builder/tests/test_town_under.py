"""The walk of town/ground.py under a stair: a player is 72 u tall (DATA case: the Library's stairs, whose side has no wall where they are lower than a step). Made up."""
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
from town import ground   # noqa: E402


def face(p, n):
    n = np.array(n, float)
    return ground.Face(np.array(p, float), n / np.linalg.norm(n), 0, 0)


def flat(x0, y0, x1, y1, z=0.0):
    return face([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], (0, 0, 1))


ROOM = [flat(-200, -200, 200, 200)]
RAMP = [face([(-100, -200, 0), (200, -200, 100), (200, -100, 100), (-100, -100, 0)], (-1, 0, 3)),
        face([(-28, -100, 0), (200, -100, 0), (200, -100, 100), (-28, -100, 24)], (0, 1, 0))]


class Under(unittest.TestCase):
    def under(self, faces, head):
        seen, _ends = ground.walk(faces, [(0, 100, 0)], ground.HULL, head=head)
        return {c for c in seen if c[0] * ground.CELL > 0 and c[1] * ground.CELL < -120 and c[2] < 1}

    def test_not_under_the_stairs(self):
        self.assertTrue(self.under(ROOM + RAMP, 0))
        self.assertFalse(self.under(ROOM + RAMP, ground.TALL))
        seen, _ = ground.walk(ROOM + RAMP, [(0, 100, 0)], ground.HULL, head=ground.TALL)
        self.assertGreater(max(c[2] for c in seen), 90)                       # up on them he comes as before

    def test_under_a_bridge_and_over_a_doubled_floor(self):
        self.assertTrue(self.under(ROOM + [flat(-200, -200, 200, -100, 80)], ground.TALL))
        self.assertFalse(self.under(ROOM + [flat(-200, -200, 200, -100, 60)], ground.TALL))
        seen, _ = ground.walk(ROOM + [flat(-200, -200, 200, -100, 5)], [(0, 100, 0)], ground.HULL, head=ground.TALL)
        self.assertEqual({round(c[2]) for c in seen if c[1] * ground.CELL < -120}, {5})


if __name__ == "__main__":
    unittest.main()
