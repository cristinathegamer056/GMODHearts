"""builder/sorabuild/fxrec/fxsolve.py: which draws of a recording are kept (plan 5 Task 3). Made-up runs, no KH2 data.
Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_fxsolve.py"""
import os
import struct
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "..", "sorabuild", "fxrec"))
import fxsolve  # noqa: E402


class Run:
    def __init__(self, frames):
        self.fr, self.nframes = frames, len(frames)

    def frames(self, a=0, b=None):
        return iter(self.fr[a:b])


def draw(cam, pts, off=(0.0, 0.0, 0.0), wrong=0.0, move=(0.0, 0.0, 0.0), u=0.0, tex=1):
    """a triangle at the world points `pts` with one camera-space offset, as run `cam` writes it; wrong = cm that camera B misses by"""
    q = fxsolve.mm(np.array(pts, float) + np.array(move), fxsolve.ROT[cam]) + np.array(off)
    if cam == "B":
        q = q + [wrong, 0.0, 0.0]
    v = b"".join(struct.pack("<14f", *p, 1.0, 0, 0, 0, 0, 0.5, 0.5, 0.5, 0.5, u * 4096, 0) for p in q)
    eye = np.eye(4, dtype=np.float32).tobytes()
    return dict(frame=0, count=3, prim=5, flags=0, stride=56, program=0x2B, tex=tex, v=v, sort=None, state=bytes(0x250),
                cb2=bytes(5 * 16) + eye, cb3=bytes(0x200), cb4=eye, cb6=bytes(0x50), cam=bytes(0x280))


def solve(make, extra=None):
    """the batches of one frame; make(cam, **owner move) -> draws; extra = {run: more draws put before them}"""
    moves = {"A": {}, "B": {}, "C": {}, "X": {}, "Z": {}}
    runs = {k: Run([(extra or {}).get(k, []) + make("A" if k in "XZ" else k, **m)]) for k, m in moves.items()}
    st = {}
    _moved, _any, per = fxsolve._solve(runs, 0, 1, st, None)
    return per[0]["batches"], st


def tri(at):
    return [(at, 0.0, 0.0), (at + 10.0, 0.0, 0.0), (at, 10.0, 5.0)]


class Kept(unittest.TestCase):
    def test_a_good_draw(self):
        b, _ = solve(lambda cam: [draw(cam, tri(50.0), (0.0, 0.0, 0.0))])
        self.assertEqual(len(b), 1)
        np.testing.assert_allclose(b[0]["p"], tri(50.0), atol=1e-3)

    def test_far_out_float_rounding_is_kept(self):
        """Roxas' light pillars (B_EX390 24..35): 20 m and more out the floats of KH2's own matrices miss by 1.5e-5 of the distance
        (DATA recording), more than the fixed 0.01 cm"""
        b, st = solve(lambda cam: [draw(cam, tri(2200.0), wrong=0.03)])
        self.assertEqual(len(b), 1, st)
        np.testing.assert_allclose(b[0]["p"], tri(2200.0), atol=0.1)

    def test_a_draw_without_end_is_left_out(self):
        """Fatal Crest's finisher (W_EX010_J0 element 2) has a model whose size runs over: the far rule kept it and the recording failed"""
        for at in (1e9, 1e30):
            b, st = solve(lambda cam: [draw(cam, tri(at), wrong=at * 1e-6)])
            self.assertEqual((len(b), st.get("draws off the camera model (left out)")), (0, 1), at)

    def test_near_misfit_is_left_out(self):
        """a miss of 1.4e-3 of the distance and more is a draw that follows no camera rule (DATA: anti.17), near or far"""
        for at, wrong in ((50.0, 0.03), (2200.0, 3.0)):
            b, st = solve(lambda cam: [draw(cam, tri(at), wrong=wrong)])
            self.assertEqual((len(b), st.get("draws off the camera model (left out)")), (0, 1), at)


class LineUp(unittest.TestCase):
    """a run whose camera sees a lens flare has draws the others lack (B_EX390 13)"""
    def flare(self, n):
        return [draw("A", tri(5.0 + k), u=0.25, tex=7) for k in range(n)]

    def test_draws_all_cameras_have_are_solved(self):
        off = (3.0, 4.0, 0.0)
        make = lambda cam: [draw(cam, tri(50.0), off, tex=2 if cam == "C" else 1)]   # noqa: E731  (each run numbers its textures itself)
        b, st = solve(make, {"C": self.flare(28), "Z": self.flare(28)})
        self.assertEqual((len(b), b[0]["tex"], b[0]["flags"] & 1), (1, 1, 1), st)
        np.testing.assert_allclose(b[0]["o"], [off] * 3, atol=1e-3)
        np.testing.assert_allclose(b[0]["p"], tri(50.0), atol=1e-3)
        self.assertNotIn("frames without a camera line-up", st)

    def test_a_draw_only_the_first_camera_has_stays_flat(self):
        """nothing to match: as before, run A's draws as they are"""
        b, st = solve(lambda cam: [draw(cam, tri(50.0))], {"A": self.flare(1)})
        self.assertEqual((len(b), st["frames without a camera line-up"]), (2, 1))


if __name__ == "__main__":
    unittest.main()
