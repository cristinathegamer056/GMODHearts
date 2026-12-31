"""The uncompressed pictures we write ourselves (gmod/plainvtf.py), as the game's own vtex.exe makes them: every smaller copy point for point."""
import math
import os
import struct
import sys
import tempfile
import unittest
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [REPO, os.path.join(REPO, "builder"), HERE]
from arena import dxt   # noqa: E402
from gmod import plainvtf, textures   # noqa: E402


def noise(w, h, alpha=True, seed=1):
    """(h, w, 4) BGRA"""
    px = np.random.default_rng(seed).integers(0, 256, (h, w, 4), np.uint8)
    if not alpha:
        px[..., 3] = 255
    return px


def make(px, s=False, t=False):
    h, w = px.shape[:2]
    return plainvtf.vtf(textures.tga(w, h, px.tobytes()), textures.vtex_txt(s, t).encode())


def levels(b):
    """[(h, w, n)], the biggest first; the file's end is the biggest picture's"""
    w, h = struct.unpack_from("<2H", b, 16)
    n, end, out = {12: 4, 3: 3}[struct.unpack_from("<I", b, 52)[0]], len(b), []
    for i in range(b[56]):
        x, y = max(1, w >> i), max(1, h >> i)
        end -= x * y * n
        out.append(np.frombuffer(b, np.uint8, x * y * n, end).reshape(y, x, n))
    return out, end


def slow(px, w, h, s, t):
    """px (H, W, 4) made w x h, one point after the other: a round window six new points wide, sinc(d) * sinc(d / 3), colours averaged in light"""
    H, W = px.shape[:2]
    rx, ry = W // w, H // h
    out = np.zeros((h, w, 4), np.uint8)

    def ends(r, i):   # (place, distance in new points)
        return [(0, 0.0)] if r == 1 else [(i * r + k - 5 * r // 2, (k + .5) / r - 3) for k in range(6 * r)]

    def place(i, n, clamp):
        return min(max(i, 0), n - 1) if clamp else i % n
    for y in range(h):
        for x in range(w):
            total, sums = 0.0, [0.0] * 4
            for j, dy in ends(ry, y):
                for i, dx in ends(rx, x):
                    d = math.hypot(dx, dy)
                    if d > 3:
                        continue
                    a = math.pi * d
                    k = 1.0 if a == 0 else math.sin(a) / a * math.sin(a / 3) / (a / 3)
                    p = px[place(j, H, t), place(i, W, s)]
                    total += k
                    for c in range(4):
                        v = p[c] / 255
                        sums[c] += k * (v if c == 3 else v ** 2.2)
            for c in range(4):
                v = min(max(sums[c] / total, 0), 1)
                out[y, x, c] = int((v if c == 3 else v ** (1 / 2.2)) * 255 + .5)
    return out


class Picture(unittest.TestCase):
    def test_head(self):
        for alpha, s, t, fmt, flags in ((True, False, False, 12, 0x2200), (False, False, False, 3, 0x200), (True, True, True, 12, 0x220C), (False, True, False, 3, 0x204)):
            b = make(noise(32, 64, alpha), s, t)
            self.assertEqual(struct.unpack_from("<4s3I", b), (b"VTF\0", 7, 4, 104))
            self.assertEqual(struct.unpack_from("<2HI2H", b, 16), (32, 64, flags, 1, 0))
            self.assertEqual(struct.unpack_from("<fIBI3BB", b, 48), (1.0, fmt, 7, 13, 8, 16, 1, 0))
            self.assertEqual(struct.unpack_from("<I", b, 68), (3,), "three parts: the small preview, the pictures, the number of their source")
            self.assertEqual(struct.unpack_from("<4s2I", b, 80)[:1] + struct.unpack_from("<I", b, 84), (b"\1\0\0\0", 104))
            self.assertEqual(struct.unpack_from("<4sI4s", b, 88), (b"\x30\0\0\0", 104 + 64, b"CRC\2"))
            self.assertEqual(levels(b)[1], 104 + 64)

    def test_the_number_of_its_source(self):
        px = noise(8, 8)
        txt, tga = textures.vtex_txt(True).encode(), textures.tga(8, 8, px.tobytes())
        self.assertEqual(struct.unpack_from("<I", plainvtf.vtf(tga, txt), 100)[0], zlib.crc32(txt + tga))

    def test_the_picture_itself_is_untouched(self):
        for alpha in (True, False):
            px = noise(16, 8, alpha)
            self.assertTrue(np.array_equal(levels(make(px))[0][0], px[..., :4 if alpha else 3]))

    def test_smaller_copies(self):
        for w, h, s, t in ((16, 16, False, False), (16, 8, True, True), (8, 16, True, False), (4, 16, False, True), (16, 1, False, False)):
            px = noise(w, h)
            for i, got in enumerate(levels(make(px, s, t))[0][1:5], 1):
                self.assertEqual(got.tolist(), slow(px, max(1, w >> i), max(1, h >> i), s, t).tolist(), (w, h, s, t, i))

    def test_the_fifth_and_on_come_from_the_copy_four_steps_up(self):
        ls = levels(make(noise(64, 32), True, True))[0]
        self.assertEqual(ls[5].tolist(), slow(ls[1], 2, 1, True, True).tolist())
        self.assertEqual(ls[6].tolist(), slow(ls[2], 1, 1, True, True).tolist())

    def test_mean_colour(self):
        b = make(np.full((4, 4, 4), (0, 128, 255, 255), np.uint8))
        for got, want in zip(struct.unpack_from("<3f", b, 32), (1, (128 / 255) ** 2.2, 0)):
            self.assertAlmostEqual(got, want, 6)

    def test_preview(self):
        """16 points at the most, DXT1, from the big picture going round whatever the clamp says"""
        px = np.zeros((32, 64, 4), np.uint8)
        px[..., 3] = 255
        px[:16, :, 2] = 200
        b = make(px, True, True)
        self.assertEqual((b[61], b[62], levels(b)[1]), (16, 8, 104 + 64))
        got = dxt.undxt1(b[104:168], 16, 8).astype(int)
        want = slow(px, 16, 8, False, False)[..., 2::-1].astype(int)
        self.assertLess(abs(got - want).max(), 14)
        self.assertEqual(b[104:168], make(px)[104:168])

    def test_tiny(self):
        for w, h, size in ((1, 1, 1), (2, 2, 2), (8, 8, 4)):
            ls, at = levels(make(np.full((h, w, 4), 7, np.uint8)))
            self.assertEqual((len(ls), at), (size, 104 + (32 if w == 8 else 8)))
            self.assertTrue(all((a == 7).all() for a in ls))

    def test_whole_has_no_smaller_copies(self):
        px = noise(16, 8)
        b = plainvtf.vtf(textures.tga(16, 8, px.tobytes()), textures.vtex_txt(True, False, True).encode())
        self.assertEqual((b[56], struct.unpack_from("<I", b, 20)[0]), (1, 0x2304))
        ls, at = levels(b)
        self.assertTrue(np.array_equal(ls[0], px))
        self.assertEqual(at, 104 + (b[61] * b[62] + 1) // 2)

    def test_what_it_does_not_know_stops(self):
        px, txt = noise(8, 8).tobytes(), textures.vtex_txt().encode()
        good = textures.tga(8, 8, px)
        for tga, t in ((textures.tga(12, 8, noise(12, 8).tobytes()), txt), (good[:-1], txt), (good[:17] + b"\x08" + good[18:], txt),
                       (good, b'"nolod" "1"\n'), (good, txt + b'"normal" "1"\n')):
            with self.assertRaises(ValueError):
                plainvtf.vtf(tga, t)


class File(unittest.TestCase):
    def test_from_the_files_beside_each_other(self):
        with tempfile.TemporaryDirectory() as d:
            px = noise(8, 8)
            for n, b in (("a.tga", textures.tga(8, 8, px.tobytes())), ("a.txt", textures.vtex_txt().encode())):
                with open(os.path.join(d, n), "wb") as f:
                    f.write(b)
            out = os.path.join(d, "out")
            os.makedirs(out)
            plainvtf.make(os.path.join(d, "a.txt"), out)
            with open(os.path.join(out, "a.vtf"), "rb") as f:
                self.assertEqual(f.read(), make(px))
            self.assertEqual(os.listdir(out), ["a.vtf"])


if __name__ == "__main__":
    unittest.main()
