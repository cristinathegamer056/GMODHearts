"""builder/gmod/fxgrey.py: the grey copies of Sora's effect pictures, for Timeless River (KH2's weights 0.299, 0.596, 0.211: EXE, plan "Answered" 3)

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_fxgrey.py
"""
import os
import re
import struct
import sys
import tempfile
import unittest

import numpy as np

sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
from gmod import fxgrey, fxpack  # noqa: E402

W = np.array([.299, .596, .211])


def vtf(w, h, px, fmt=12, mips=False):
    """a VTF 7.2; px = (h, w, 4) RGBA; mips: smaller ones first, each one the same colour as the first texel"""
    def data(a):
        b = a[..., [2, 1, 0, 3]] if fmt == 12 else a[..., [2, 1, 0]]
        return b.astype(np.uint8).tobytes()
    n, body = 1, data(px)
    while mips and (w >> n or h >> n):
        a = np.tile(px[:1, :1], (max(1, h >> n), max(1, w >> n), 1))
        body, n = data(a) + body, n + 1
    head = struct.pack("<4s2IIHHIHH4x3f4xfIBIBBH", b"VTF\0", 7, 2, 80, w, h, 0, 1, 0, 0.0, 0.0, 0.0, 1.0, fmt, n, 0xFFFFFFFF, 0, 0, 1)
    return head + b"\0" * (80 - len(head)) + body


class Grey(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.out = t.name
        self.mat = os.path.join(self.out, "materials", "kh2sora", "fx")
        self.gen = os.path.join(self.out, "lua", "kh2sora", "gen")
        self.dat = os.path.join(self.out, "data_static", "kh2sora", "fx")
        for d in (self.mat, self.gen, self.dat):
            os.makedirs(d)
        self.log = []

    def tex(self, name, colour, **k):
        px = np.zeros((4, 8, 4))
        px[:] = colour
        with open(os.path.join(self.mat, name + ".vtf"), "wb") as f:
            f.write(vtf(8, 4, px, **k))

    def used(self, fx=(), **packs):
        with open(os.path.join(self.gen, "fx.lua"), "w") as f:
            f.write("return {" + ",".join('{["tex"]="%s"}' % t for t in fx) + "}")
        for p, texs in packs.items():
            fxpack.write_pack(os.path.join(self.dat, p + ".dat"), [(p + ".1", fxpack.encode_element([[(t, 0, 0, [(k, 0, 0, 0, 0, 0, 0, 9, 9, 9, 9) for k in range(3)]) for t in texs]], False, 0, False, 7 if p == "sora" else None, None, up=(0, 0, 1) if p == "sora" else None)[0])])

    def rows(self):
        with open(os.path.join(self.gen, "fxgrey.lua"), encoding="ascii") as f:
            return {m[0]: [float(x) for x in m[1].split(",")] for m in re.findall(r"(\w+) = \{ ([\d., ]+) \}", f.read())}

    def read(self, name):
        with open(os.path.join(self.mat, name + ".vtf"), "rb") as f:
            return fxgrey.pixels(f.read())

    def test_picture_and_weights(self):
        self.tex("fx1", (255, 128, 0, 200), mips=True)
        self.tex("fx2", (255, 255, 255, 255), fmt=3)
        self.used(fx=("fx1", "fx2"))
        self.assertEqual(fxgrey.build(self.out, ("bex390",), self.log.append), 2)
        for name, c in (("fx1", (255, 128, 0)), ("fx2", (255, 255, 255))):
            full = float(np.dot(W, c))
            k = self.rows()[name]
            for v in ((1, 1, 1), (1, .5, .25), (0, 0, 1)):      # picture x corner colour, greyed: as KH2 greys the coloured picture
                want = float(np.dot(W, np.array(c) * v))
                got = self.read(name + "_g")[0][0, 0, 0] * float(np.dot(k, v))
                self.assertAlmostEqual(got, want, delta=1.2, msg=(name, v, full))
        px = self.read("fx1_g")
        self.assertEqual([p.shape[:2] for p in px], [(4, 8), (2, 4), (1, 2), (1, 1)])
        for p in px:
            self.assertTrue((p[..., 0] == p[..., 1]).all() and (p[..., 1] == p[..., 2]).all())
            self.assertTrue((p[..., 3] == 200).all(), "alpha stays")

    def test_only_what_is_soras(self):
        for t in ("fx1", "fx2", "fx3", "fx4"):
            self.tex(t, (9, 9, 9, 9))
        self.used(fx=("fx1",), sora=("fx2", "fx3"), bex390=("fx3", "fx4"))
        self.assertEqual(fxgrey.build(self.out, ("bex390",), self.log.append), 3)
        self.assertEqual(sorted(self.rows()), ["fx1", "fx2", "fx3"])
        self.assertFalse(os.path.exists(os.path.join(self.mat, "fx4_g.vtf")))

    def test_one_that_does_not_read(self):
        self.tex("fx1", (9, 9, 9, 9))
        with open(os.path.join(self.mat, "fx2.vtf"), "wb") as f:
            f.write(b"no picture")
        self.used(fx=("fx1", "fx2", "fx3"))
        self.assertEqual(fxgrey.build(self.out, (), self.log.append), 1)
        self.assertEqual(list(self.rows()), ["fx1"])
        self.assertEqual(len([x for x in self.log if "WARNING" in x]), 1)

    def test_black_picture(self):
        self.tex("fx1", (0, 0, 0, 0))
        self.used(fx=("fx1",))
        fxgrey.build(self.out, (), self.log.append)
        self.assertAlmostEqual(sum(self.rows()["fx1"]), W.sum(), 3)

    def test_an_earlier_converts_go(self):
        self.tex("fx1", (9, 9, 9, 9))
        self.used(fx=("fx1",))
        fxgrey.build(self.out, (), self.log.append)
        fxgrey.clear(self.out)
        self.assertEqual((os.listdir(self.mat), os.path.exists(os.path.join(self.gen, "fxgrey.lua"))), (["fx1.vtf"], False))


if __name__ == "__main__":
    unittest.main()
