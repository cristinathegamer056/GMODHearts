"""arena/dxt.py: see-through pictures packed as DXT5, and one whose alpha alone changes. Made-up pictures; Pillow unpacks them"""
import io
import os
import struct
import sys
import unittest

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
from arena import dxt   # noqa: E402


def dds(w, h, body, copies=1):
    head = [124, 0x21007, h, w, w * h, 0, copies] + [0] * 11 + [32, 4, struct.unpack("<I", b"DXT5")[0], 0, 0, 0, 0, 0, 0x400000 | 0x1008, 0, 0, 0, 0]
    return b"DDS " + struct.pack("<31I", *head) + body


def back(body, w, h):
    with Image.open(io.BytesIO(dds(w, h, body))) as im:
        return np.asarray(im.convert("RGBA")).astype(int)


def soft(w=32, h=16):
    y, x = np.mgrid[:h, :w]
    return np.stack([x * 255 // w, y * 255 // h, np.full_like(x, 90), (x + y) * 255 // (w + h)], -1).astype(np.uint8)


class Dxt5(unittest.TestCase):
    def test_alpha_has_its_eight_steps(self):
        """whatever 16 values a block has: never farther off than half a step of its range (and a rounding), 0 and 255 exact beside a range between them"""
        rng = np.random.default_rng(2)
        for lo, hi in ((0, 255), (100, 108), (40, 200), (77, 77), (0, 0), (255, 255)):
            a = rng.integers(lo, hi + 1, (32, 32))
            px = np.dstack([np.full((32, 32, 3), 60), a]).astype(np.uint8)
            got = back(dxt.dxt5(px), 32, 32)[..., 3]
            self.assertLessEqual(np.abs(got - a).max(), (hi - lo) / 14 + 1.01, (lo, hi))
        a = np.where(rng.random((32, 32)) < 0.6, np.where(rng.random((32, 32)) < 0.5, 0, 255), rng.integers(110, 116, (32, 32)))
        got = back(dxt.dxt5(np.dstack([np.full((32, 32, 3), 60), a]).astype(np.uint8)), 32, 32)[..., 3]
        self.assertLessEqual(np.abs(got - a).max(), 1)

    def test_colours_are_dxt1_s(self):
        a = soft()
        body = dxt.dxt5(a)
        self.assertEqual(len(body), 32 * 16)
        self.assertEqual(np.frombuffer(body, "<u4").reshape(-1, 4)[:, 2:].tobytes(), dxt.dxt1(a[..., :3]))
        self.assertLessEqual(np.abs(back(body, 32, 16) - a).max(), 20)

    def test_a_vtf_with_all_its_copies(self):
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "a.vtf")
            size = dxt.vtf(p, soft(64, 16), "dxt5", dxt.ANISO)
            with open(p, "rb") as f:
                b = f.read()
        self.assertEqual(size, len(b))
        self.assertEqual(struct.unpack_from("<I", b, 20)[0] & dxt.EIGHTBITALPHA, dxt.EIGHTBITALPHA)
        self.assertEqual((struct.unpack_from("<I", b, 52)[0], b[56]), (15, 7))
        self.assertEqual(len(b), 80 + sum(max(1, (64 >> k) + 3 >> 2) * max(1, (16 >> k) + 3 >> 2) * 16 for k in range(7)))
        self.assertLessEqual(np.abs(back(b[-1024:], 64, 16) - soft(64, 16)).max(), 20)

    def test_twice_the_alpha_and_nothing_else(self):
        rng = np.random.default_rng(4)
        for top in (128, 90, 255):
            a = soft(64, 64)
            a[..., 3] = np.where(rng.random((64, 64)) < 0.3, 0, a[..., 3].astype(int) * top // 255)
            body = dxt.dxt5(a)
            was, twice = back(body, 64, 64), dxt.double_alpha(body)
            now = back(twice, 64, 64)
            np.testing.assert_array_equal(now[..., :3], was[..., :3])
            off = np.abs(now[..., 3] - np.minimum(was[..., 3] * 2, 255))
            self.assertLessEqual(off.max(), 2 if top <= 128 else 12, top)
            np.testing.assert_array_equal((now[..., 3] == 0), (was[..., 3] == 0))


if __name__ == "__main__":
    unittest.main()
