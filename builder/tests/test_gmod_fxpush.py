"""How far an effect's parts are drawn nearer in depth (gmod/fxpush.py). Made-up effect files only: no KH2 bytes."""
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
sys.path.insert(0, HERE)
from gmod import fxpush, ppp  # noqa: E402
import test_gmod_ppp as made  # noqa: E402


def pushed(z, kind=1):
    """a still sprite whose draw is z cm nearer in depth"""
    g = made.sprite()
    key = bytearray(g["commands"][-1][1][0].ljust(0x14, b"\0"))
    key[0xE] = 0x20
    g["commands"][-1:] = [(125, [struct.pack("<I6fB3x", 0, 0, 0, z, 1, 1, 1, kind)], (0x70, 0)), (142, [bytes(key)], g["commands"][-1][2])]
    return g


def masking(byte=1, sort=2, over=0, z=-20.0, start=0):
    """a model that KH2 only writes into the depth (pppDrawMdl, key byte 0xD)"""
    g = made.sprite(start=start)
    g["commands"] = g["commands"][:3] + [(41, [made.i3(0, 0, 0, 0)], (0x90, 0)), (87, [made.only(0)], (0x40, 0x90, 0x50)), (made.FRONT, [made.only(0)], (0x70, 0)),
                                         (124, [struct.pack("<I6fB3x", 0, 0, 0, z, 1, 1, 1, 1)], (0x70, 0)),
                                         (137, [struct.pack("<Ii8B", 0, 3, sort, 0, 0, 0, 0x20, byte, over, 0)], (0x60, 0))]
    return g


def job(what):
    """run in a process of its own"""
    if what == "die":
        os._exit(1)      # as one that Windows ends for want of memory
    return what * 2


def ready(_):
    pass


class Spread(unittest.TestCase):
    def test_answers_in_order(self):
        self.assertEqual(fxpush.spread(job, ready, (0,), [1, 2, 3], 2), [2, 4, 6])

    def test_a_process_that_dies_is_not_waited_for_for_ever(self):
        with mock.patch.object(fxpush, "WAIT", 8):
            got = fxpush.spread(job, ready, (0,), [1, "die", 3], 2)
        self.assertEqual((got[0], len(got)), (2, 3))
        self.assertIn("no answer", got[1])

    def test_no_pool_at_all(self):
        with mock.patch("multiprocessing.Pool", side_effect=OSError("no more processes")):
            got = fxpush.spread(job, ready, (0,), [1, 2], 2)
        self.assertEqual(got, ["OSError: no more processes"] * 2)


class Push(unittest.TestCase):
    def test_runs(self):
        p = ppp.Pax(made.one([made.sprite(), pushed(-80.0), pushed(-80.0), pushed(-30.4)]))
        r = fxpush.runs(ppp.Player(p.effect(21), element=p.element(21)), 3)
        self.assertEqual(r, [[[6, 0], [12, -80], [6, -30]]] * 3)
        p = ppp.Pax(made.one([made.sprite()]))
        self.assertEqual(fxpush.runs(ppp.Player(p.effect(21), element=p.element(21)), 2), [None, None])

    def test_along_the_owners_axes(self):
        p = ppp.Pax(made.one([pushed(-50.0, 0), pushed(-300.0, 0), pushed(-50.0, 0)]))
        self.assertEqual(fxpush.runs(ppp.Player(p.effect(21), element=p.element(21)), 1), [[[6, (0, 0, -50)], [6, (0, 0, -300)], [6, (0, 0, -50)]]])

    def test_depth_only(self):
        """Data Xigbar's rain (B_EX140 87 / 106): a tube in each hole that KH2 writes into the depth alone (EXE: GS TEST NEVER, on
        failing depth only; no colour: EXE), so that a bullet is not seen before it is out. Only a draw KH2 does at once (sort byte 2), not one over everything"""
        mdl = [made.model(3, [(-4, -4, 0), (4, -4, 0), (-4, 4, 0), (4, 4, 2)])]
        run = lambda *gs: fxpush.runs(ppp.Player(ppp.Pax(made.one(list(gs), models=mdl)).effect(21)), 1)   # noqa: E731
        self.assertEqual(run(made.sprite(), masking(), made.sprite()), [[[6, 0], [6, fxpush.Mask(-20)], [6, 0]]])
        self.assertEqual(run(masking(z=0.0)), [[[6, fxpush.Mask(0)]]], "without a push too")
        self.assertEqual([run(masking(**k)) for k in ({"byte": 0}, {"sort": 0}, {"over": 1})], [[[[6, -20]]]] * 3)

    def test_from_the_files(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "kh2_first", "original", "obj"))
            with open(os.path.join(d, "kh2_first", "original", "obj", "X.a.us"), "wb") as f:
                f.write(made.one([pushed(-900.0)]))
            row = {"file": "obj/X.a.us"}
            lines = []
            got = fxpush.pushes(d, {"x.21": row, "x.21~1": row, "x.99": row, "y.1": {"file": "obj/Y.a.us"}},
                                {"x.21": 2, "x.21~1": 2, "x.99": 2, "y.1": 1, "z.1": 1}, jobs=1, log=lines.append)
            self.assertEqual(got, {"x.21": [[[6, -100]]] * 2, "x.21~1": [None, [[6, -100]]]})
            self.assertEqual(len(lines), 1)

    def test_split(self):
        b, c = ("b",), ("c",)
        lines = []
        fr = [[(b, list("abcdef")), (c, list("ghi"))], [(b, list("abc"))], [(b, list("abcd"))], [(b, list("abcd"))]]
        got = fxpush.split(fr, [[[3, 0], [6, -80]], None, [[3, -80]], [[1, 0], [1, -80]]], "x", lines.append)
        self.assertEqual(got[0], [(b, list("abc"), 0), (b, list("def"), -80), (c, list("ghi"), -80)])
        self.assertEqual(got[1], [(b, list("abc"), 0)])
        self.assertEqual(got[2], [(b, list("abcd"), -80)], "other corners, but all of the file's have one push")
        self.assertEqual(got[3], [(b, list("abcd"), 0)])
        self.assertEqual(len(lines), 1)


if __name__ == "__main__":
    unittest.main()
