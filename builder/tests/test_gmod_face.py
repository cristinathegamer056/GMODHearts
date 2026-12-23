"""builder/gmod/face.py: Sora's eye and mouth pictures. Made-up data, plus pins on the user's own extract when there is one."""
import json
import os
import struct
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
import devpaths  # noqa: E402
from gmod import face, msetraw  # noqa: E402

BAKE = devpaths.BAKE


def texa(first, slots, scripts, n, w, h, px, u=0, v=0, dfl=0):
    """one made-up TEXA block"""
    st = struct.pack(f"<{len(slots)}H", *slots)
    st += b"\0" * (-len(st) % 4)
    o2 = 40 + len(st)
    body, offs = b"", []
    for s in scripts:
        offs.append(4 * len(scripts) + len(body))
        for op, a, z, x in s:
            body += struct.pack("<hHHH", op | (x << 4 if op == 2 else 0), a, z, 0 if op == 2 else x)
    # script offsets count from the block
    tab = struct.pack(f"<{len(offs)}I", *[o2 + o for o in offs])
    opx = o2 + len(tab) + len(body)
    head = struct.pack("<12H4I", 3, 1, 0, 8, first, first + len(slots) - 1, len(scripts), n, u, v, w, h, 40, o2, opx, dfl)
    blk = head + st + tab + body + bytes(px)
    return b"_DMY\0\0\0\0TEXA" + struct.pack("<I", len(blk)) + blk


class Synthetic(unittest.TestCase):
    def test_blocks(self):
        blink = [(0, 2, 2, 1), (1, 30, 240, 0), (2, 0, 0, -2)]
        t = b"x" * 64 + texa(30, [1, 0, 2], [blink, [(0, 2, 2, 0), (3, 0, 0, 0)]], 2, 4, 2, range(16), 5, 6, 1) + b"_DMY\0\0\0\0_KN5"
        b, = face.blocks(t)
        self.assertEqual((b["tex"], b["u"], b["v"], b["w"], b["h"], b["n"], b["dfl"]), (1, 5, 6, 4, 2, 2, 1))
        self.assertEqual(b["slot"], {30: 0, 32: 1})
        self.assertEqual(b["script"], [blink, [(0, 2, 2, 0), (3, 0, 0, 0)]])
        self.assertEqual(b["px"][1].tolist(), [[8, 9, 10, 11], [12, 13, 14, 15]])

    def test_clut(self):
        rng = np.random.default_rng(1)
        cl = rng.integers(0, 256, (64 * 16, 4), np.uint8)
        px = rng.integers(0, 256, (2, 8, 8), np.uint8)
        pal = cl[(face.CSM1 // 16) * 64 + 16 + face.CSM1 % 16][:, :3]
        skin = np.zeros((16, 16, 3), int)
        skin[4:12, 2:10] = pal[px[1]]
        t = struct.pack("<9I", 0, 1024, 0, 0, 0, 0, 0, 0, 36) + cl.tobytes()
        got, err = face.clut(t, [{"px": px, "u": 2, "v": 4, "w": 8, "h": 8}], skin)
        self.assertEqual(err, 0.0)
        self.assertTrue((got == pal).all())

    def test_clut_short_table(self):
        """Roxas' table: 992 colours, 15.5 rows; his palette is the second of the first row"""
        rng = np.random.default_rng(2)
        cl = rng.integers(0, 256, (992, 4), np.uint8)
        px = rng.integers(0, 256, (1, 8, 8), np.uint8)
        pal = cl[(face.CSM1 // 16) * 64 + 16 + face.CSM1 % 16][:, :3]
        t = struct.pack("<9I", 0, 992, 0, 0, 0, 0, 0, 0, 36) + cl.tobytes()
        got, err = face.clut(t, [{"px": px, "u": 0, "v": 0, "w": 8, "h": 8}], pal[px[0]].astype(int))
        self.assertEqual(err, 0.0)
        self.assertTrue((got == pal).all())

    def test_roxas_slots(self):
        """Sora's shout (78) is Roxas' 158; his own 73 is another thing (a talking loop) and must not answer for Sora's"""
        got = face.roxas_slots("mouth", {30: 0, 36: 6, 73: 8, 76: 10, 158: 19, 160: 20})
        self.assertEqual(got, {30: 0, 36: 6, 42: 10, 73: 10, 76: 10, 78: 19})
        self.assertEqual(face.roxas_slots("eyes", {0: 0, 75: 19}), {0: 0, 66: 19, 68: 19})

    def test_capture_rows(self):
        """the motions a boss puts him into are in the boss's file: their faces (range trigger 23, one value) under the sequence's name"""
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(face.captures(d), {})
            b = os.path.join(d, "out", "boss", "roxas")
            os.makedirs(b)
            rg = [[13, 0, -1, []], [23, 0, 73, [42]], [23, 0, 73, [41]], [23, 100, 197, [1]], [23, 5, 9, [1, 2]], [26, 0, -1, [672]]]
            with open(os.path.join(b, "roxas.json"), "w", encoding="utf-8") as f:
                json.dump({"captures": {"254": {"rg": rg}, "256": {"rg": [[23, 0, 122, [3]]]}, "255": {"rg": []}}}, f)
            self.assertEqual(face.captures(d), {"roxas_cap254": [(0, 73, 42), (0, 73, 41), (100, 197, 1)], "roxas_cap256": [(0, 122, 3)]})

    def test_no_extract(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(face.build(os.path.join(d, "none"), d, {}, log=lambda *_: None), "none")


class Real(unittest.TestCase):
    def test_sora(self):
        root = os.path.join(os.path.normpath(BAKE) + ".work", "kh2")
        k = msetraw._kh2bin().Kh2(root) if os.path.isdir(root) else None
        if k is None or k.find("obj/P_EX100.mdlx") is None:
            self.skipTest("no extract")
        e, m = sorted((b for b in face.blocks(face.tim(k.read("obj/P_EX100.mdlx"))) if b["tex"] == 1), key=lambda b: b["v"])
        self.assertEqual((e["n"], e["w"], e["h"], m["n"], m["w"], m["h"]), (19, 96, 48, 25, 48, 32))
        self.assertEqual(e["script"][e["dfl"]], [(0, 2, 2, 4), (0, 6, 6, 5), (1, 30, 240, 0), (2, 0, 0, -3)])
        self.assertFalse(set(e["slot"]) & set(m["slot"]), "one number never means both")
        mo = face.motions(k.read("obj/P_EX100.mset"), {"guard": 692, "idle": 2}, False)
        self.assertEqual(mo, {"guard": [(0, 37, 28), (37, 50, 24), (50, 60, 21), (0, 8, 76), (8, 35, 78), (35, 60, 76)]})


if __name__ == "__main__":
    unittest.main()
