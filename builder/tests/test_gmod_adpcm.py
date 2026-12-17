"""MS-ADPCM wav writer (keyblades task 1). Made-up signals only."""
import math
import os
import struct
import sys
import unittest

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
from gmod import adpcm  # noqa: E402


def chunks(data):
    """{chunk id: payload} of a RIFF WAVE, with every size checked"""
    assert data[:4] == b"RIFF" and data[8:12] == b"WAVE"
    assert struct.unpack_from("<I", data, 4)[0] == len(data) - 8
    out, at = {}, 12
    while at < len(data):
        cid, n = data[at:at + 4], struct.unpack_from("<I", data, at + 4)[0]
        out[cid] = data[at + 8:at + 8 + n]
        assert len(out[cid]) == n
        at += 8 + n + (n & 1)
    assert at == len(data)
    return out


def sine(n, ch, rate=44100, amp=12000):
    t = np.arange(n) / rate
    x = np.stack([amp * np.sin(2 * math.pi * 440 * t + c) for c in range(ch)], axis=1)
    return np.round(x).astype(np.int16)


def snr(x, y):
    x, y = x.astype(np.float64), y.astype(np.float64)
    return 10 * math.log10((x ** 2).sum() / max(((x - y) ** 2).sum(), 1e-9))


class Adpcm(unittest.TestCase):
    def test_header_fields(self):
        for ch, align in ((1, 1024), (2, 2048)):
            c = chunks(adpcm.encode(sine(5000, ch), 44100))
            tag, nch, rate, bps, al, bits, extra, spb, nco = struct.unpack_from("<HHIIHHHHH", c[b"fmt "], 0)
            self.assertEqual((tag, nch, rate, al, bits, extra, spb, nco), (2, ch, 44100, align, 4, 32, 2036, 7))
            self.assertEqual(bps, 44100 * align // 2036)
            self.assertEqual(len(c[b"fmt "]), 50)
            self.assertEqual(struct.unpack_from("<14h", c[b"fmt "], 22),
                             (256, 0, 512, -256, 0, 0, 192, 64, 240, 0, 460, -208, 392, -232))   # PUBLIC MS-ADPCM set
            self.assertEqual(struct.unpack("<I", c[b"fact"])[0], 5000)

    def test_roundtrip_snr(self):
        for ch in (1, 2):
            x = sine(44100, ch)
            y, rate = adpcm.decode(adpcm.encode(x, 44100))
            self.assertEqual((rate, y.shape, y.dtype), (44100, x.shape, np.int16))
            self.assertGreaterEqual(snr(x, y), 30.0)

    def test_size_ratio(self):
        x = sine(44100, 1)
        self.assertLessEqual(len(chunks(adpcm.encode(x, 44100))[b"data"]), 0.27 * x.nbytes)

    def test_silence_and_short(self):
        for ch in (1, 2):
            for n in (0, 1, 2, 3, 2035, 2036, 2037, 2038, 3001):
                x = sine(n, ch)
                b = adpcm.encode(x, 44100)
                self.assertEqual(struct.unpack("<I", chunks(b)[b"fact"])[0], n)
                y, _ = adpcm.decode(b)
                self.assertEqual(y.shape, (n, ch), (ch, n))
        y, _ = adpcm.decode(adpcm.encode(np.zeros((4000, 1), np.int16), 44100))
        self.assertEqual(int(np.abs(y).max()), 0)

    def test_partial_block_is_cut(self):
        """the last block holds only the samples it needs: the file's length is the clip's (no padding silence)"""
        data = chunks(adpcm.encode(sine(2036 + 12, 1), 44100))[b"data"]
        self.assertEqual(len(data), 1024 + 7 + 5)

    def test_paths_never_worse(self):
        rng = np.random.default_rng(5)
        t = np.arange(2036 * 3)
        for x in (sine(5000, 1), np.clip(rng.normal(0, 4000, (6108, 1)), -32768, 32767), np.tile([[32767], [-32768]], (3054, 1)),
                  (9000 * np.sin(t * t / 9e4) * np.exp(-t / 2000))[:, None]):
            x = np.asarray(x).astype(np.int16)

            def err(paths):
                old, adpcm.PATHS = adpcm.PATHS, paths
                try:
                    b = adpcm.encode(x, 44100)
                finally:
                    adpcm.PATHS = old
                return float(((adpcm.decode(b)[0].astype(float) - x) ** 2).sum()), len(b)
            one, four = err(1), err(4)
            self.assertEqual(one[1], four[1])
            self.assertLessEqual(four[0], one[0])

    def test_encode_many_is_encode(self):
        xs = [sine(5000, 1), sine(0, 1), sine(1, 1), sine(2036, 1, amp=300)]
        self.assertEqual(adpcm.encode_many(xs, 44100), [adpcm.encode(x, 44100) for x in xs])

    def test_loud_noise_does_not_wrap(self):
        x = np.random.default_rng(1).integers(-32768, 32767, (9000, 1)).astype(np.int16)
        y, _ = adpcm.decode(adpcm.encode(x, 44100))
        self.assertGreater(snr(x, y), 8.0)


if __name__ == "__main__":
    unittest.main()
