"""builder/town/dds.py: the PC's uncompressed pictures read in one go, all others by Pillow as ever. Made-up pictures"""
import io
import os
import struct
import sys
import unittest
from unittest import mock

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
from town import dds   # noqa: E402

MASKS = (0xFF0000, 0xFF00, 0xFF, 0xFF000000)


def plain(w, h, bits=32, masks=MASKS, copies=False, flags=0x41):
    """an uncompressed .dds of noise"""
    px = np.random.default_rng(1).integers(0, 256, (h, w, bits // 8), np.uint8)
    head = [124, 0x100F, h, w, w * bits // 8, 0, 9 if copies else 1] + [0] * 11 + [32, flags, 0, bits, *masks, 0x1000, 0, 0, 0, 0]
    return b"DDS " + struct.pack("<31I", *head) + px.tobytes() + b"\7" * (999 if copies else 0)


class Read(unittest.TestCase):
    def same(self, b):
        with dds.picture(b) as got, Image.open(io.BytesIO(b)) as want:
            for mode in ("RGBA", "RGB"):
                np.testing.assert_array_equal(np.asarray(got.convert(mode)), np.asarray(want.convert(mode)))
            self.assertEqual(got.size, want.size)

    def test_in_one_go_and_as_pillow_has_it(self):
        for b in (plain(8, 4), plain(16, 16, copies=True)):
            self.same(b)
            with mock.patch.object(dds.Image, "open", side_effect=AssertionError):
                self.assertEqual(dds.picture(b).mode, "RGBA")

    def test_everything_else_is_pillow_s(self):
        f = io.BytesIO()
        Image.new("RGBA", (4, 4), (1, 2, 3, 4)).save(f, "PNG")
        for b in (plain(8, 4, masks=(0xFF, 0xFF00, 0xFF0000, 0xFF000000)), plain(8, 4, 24, (0xFF0000, 0xFF00, 0xFF, 0), flags=0x40), plain(8, 4, flags=0x40), f.getvalue()):
            self.same(b)
            with mock.patch.object(dds.Image, "open", return_value="his") as his:
                self.assertEqual((dds.picture(b), his.call_count), ("his", 1))

    def test_cut_off_or_no_picture(self):
        for b in (plain(8, 4)[:-1], plain(8, 4)[:90], b"DDS ", b""):
            with self.assertRaises(Exception):
                dds.picture(b).convert("RGBA")
        with self.assertRaises(Exception):                       # a head that names a picture far larger than the file
            dds.picture(plain(8, 4)[:12] + struct.pack("<2I", 60000, 60000) + plain(8, 4)[20:]).convert("RGBA")


if __name__ == "__main__":
    unittest.main()
