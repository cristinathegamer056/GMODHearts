"""builder/music/vorbisenc.py: our own Vorbis encoder, and ps2music.py's two files from one encode.

  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_vorbisenc.py
The decode tests use the kit's vgmstream (its own libvorbis) when this Python is the kit's; skipped otherwise.
"""
import os
import subprocess
import sys
import tempfile
import unittest
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(HERE))
from music import oggcut, ps2music, vorbisenc as ve  # noqa: E402

VGM = os.path.join(os.path.dirname(os.path.dirname(sys.executable)), "vgmstream", "vgmstream-cli.exe")


def sound(n, seed=3):
    """made up: three notes, a hiss and a hard hit every quarter second"""
    t = np.arange(n) / 48000
    rnd = np.random.default_rng(seed)
    x = 5000 * np.sin(2 * np.pi * 220 * t) + 3000 * np.sin(2 * np.pi * 1108.7 * t) + 900 * np.sin(2 * np.pi * 5000 * t)
    hit = np.exp(-(t % 0.25) * 60) * rnd.normal(0, 6000, n)
    x = x + hit + rnd.normal(0, 60, n)
    return np.stack([x, 0.6 * x + 1500 * np.sin(2 * np.pi * 330 * t)], axis=1)


class PartTests(unittest.TestCase):
    def test_transform_gives_the_input_back(self):
        """overlapped blocks of every size order, through the decoder's inverse (spec 4.3.6)"""
        size = [2048, 2048, 256, 256, 256, 2048, 256, 2048, 2048]
        n = sum((a + b) // 4 for a, b in zip(size, size[1:]))
        x = np.random.default_rng(1).normal(0, 1, n + 4096)
        y, c, kind = np.zeros(len(x)), 1024, {s: ve._Kind(s, 48000) for s in (2048, 256)}
        for k, s in enumerate(size):
            if k:
                c += (size[k - 1] + s) // 4
            w = ve._window(s, size[k - 1] if k else s, size[k + 1] if k + 1 < len(size) else s)
            spec = ve._lines(kind[s], (x[c - s // 2:c + s // 2] * w)[None, None])[0, 0]
            i, q = np.arange(s), np.arange(s // 2)
            y[c - s // 2:c + s // 2] += w * (np.cos(2 * np.pi / s * (i[:, None] + 0.5 + s / 4) * (q + 0.5)) @ spec)
        self.assertLess(np.abs(y - x)[1024:1024 + n].max(), 1e-9)

    def test_coupling(self):
        q = np.array(np.meshgrid(np.arange(-9, 10), np.arange(-9, 10))).reshape(2, -1)
        for (left, right), (m, a) in zip(q.T, ve._couple(q).T):         # undone as the decoder does (spec 4.3.5)
            if m > 0:
                got = (m, m - a) if a > 0 else (m + a, m)
            else:
                got = (m, m + a) if a > 0 else (m - a, m)
            self.assertEqual(got, (left, right))

    def test_floor_values_decode_to_the_same_curve(self):
        rnd = np.random.default_rng(2)
        for xs, m in ((ve.XLONG, 1024), (ve.XSHORT, 128)):
            f = ve._Floor(xs, m)
            walk = np.clip(60 + np.cumsum(rnd.integers(-25, 26, (60, len(f.x))), axis=1), -20, 160)
            walk[0], walk[1] = 0, 127
            walk[2:30] = rnd.integers(0, 128, (28, len(f.x)))
            val, curve = f.code(walk)
            self.assertTrue(val.min() >= 0 and val.max() < ve.YRANGE)
            for row, want in zip(val.tolist(), curve.tolist()):
                self.assertEqual(self.decode(f, row), want)

    @staticmethod
    def decode(f, val):
        """spec 7.2.4, one value at a time"""
        y, used = list(val[:2]), [True, True]
        for i in range(2, len(val)):
            lo = max((j for j in range(i) if f.x[j] < f.x[i]), key=lambda j: f.x[j])
            hi = min((j for j in range(i) if f.x[j] > f.x[i]), key=lambda j: f.x[j])
            dy = y[hi] - y[lo]
            off = abs(dy) * (f.x[i] - f.x[lo]) // (f.x[hi] - f.x[lo])
            p = y[lo] - off if dy < 0 else y[lo] + off
            v, high, low = val[i], ve.YRANGE - p, p
            if v:
                used[lo] = used[hi] = True
                if v >= 2 * min(high, low):
                    p = v - low + p if high > low else p - v + high - 1
                else:
                    p = p - (v + 1) // 2 if v & 1 else p + v // 2
            y.append(p)
            used.append(bool(v))
        pts = sorted((f.x[i], y[i] * ve.MULT) for i in range(len(val)) if used[i])
        out = []
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            out += [y0 + (1 if y1 >= y0 else -1) * (abs(y1 - y0) * (x - x0) // (x1 - x0)) for x in range(x0, x1)]
        return out

    def test_codes(self):
        rnd = np.random.default_rng(4)
        for count in ([5, 0], [0, 0, 7, 0], [1, 1], rnd.integers(0, 50, 300), 2 ** np.arange(60), np.zeros(9, int)):
            n = ve._lengths(count)
            self.assertTrue(all(n[i] for i, c in enumerate(count) if c))
            self.assertAlmostEqual(sum(2.0 ** -k for k in n if k), 1.0)          # every code used, as decoders want
            words = [format(int(c), "0%db" % k)[::-1] for c, k in zip(ve._codes(n), n) if k]
            self.assertFalse(any(a != b and b.startswith(a) for a in words for b in words))


class SameEverywhereTests(unittest.TestCase):
    def test_every_kind_of_processor_gives_the_same_file(self):
        """numpy and the OpenBLAS in it work another way on another processor, and can be told to. A short sound's file is seldom
        different then (a song's was), so the numbers in front of the rounding are compared as well"""
        code = ("import sys, hashlib; sys.dont_write_bytecode = True; sys.path.insert(0, %r); import test_vorbisenc as t;"
                "x = t.np.random.default_rng(6).normal(0, 0.1, (2, 300, 2048)); k = t.ve._Kind(2048, 48000);"
                "spec = t.ve._lines(k, x); db = k.model.threshold_db((spec ** 2).mean(0), 14.5);"
                "print(*(hashlib.md5(b).hexdigest() for b in (t.ve.encode(t.sound(96000), 48000), spec.tobytes(), db.tobytes())))") % HERE
        got = {}
        # Nehalem: the plainest one, runs on every PC. Without X86_V3 numpy's own sums may differ in a float64's last bit: the file may not
        for name, more in (("this PC", {}), ("Nehalem", {"OPENBLAS_CORETYPE": "Nehalem"}), ("old", {"NPY_DISABLE_CPU_FEATURES": "X86_V3"})):
            r = subprocess.run([sys.executable, "-c", code], env=dict(os.environ, **more), capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            got[name] = r.stdout.split()
        self.assertEqual(got["Nehalem"], got["this PC"])
        self.assertEqual(got["old"][0], got["this PC"][0])


@unittest.skipUnless(os.path.isfile(VGM), "not the kit's python")
class DecodeTests(unittest.TestCase):
    def decode(self, ogg):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "a.ogg"), "wb") as f:
                f.write(ogg)
            r = subprocess.run([VGM, "-i", "-o", os.path.join(d, "a.wav"), os.path.join(d, "a.ogg")], capture_output=True)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            with wave.open(os.path.join(d, "a.wav")) as w:
                return np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, 2).astype(float)

    def test_length_and_sound(self):
        for n in (3000, 5000, 48000 * 3 + 17):
            x = np.clip(np.round(sound(n)), -32768, 32767)
            o = ve.encode(x, 48000)
            t = oggcut.Track(o)
            self.assertEqual((t.rate, t.length), (48000, n))
            y = self.decode(o)
            self.assertEqual(len(y), n)
            snr = 10 * np.log10((x ** 2).sum() / ((x - y) ** 2).sum())
            self.assertGreater(snr, 10, n)
        self.assertLess(len(o) * 8 / (n / 48000), 260000)
        tone = sound(48000)
        tone[:] = 8000 * np.sin(2 * np.pi * 440 * np.arange(48000) / 48000)[:, None]
        y = self.decode(ve.encode(tone, 48000))
        self.assertGreater(10 * np.log10((tone ** 2).sum() / ((tone - y) ** 2).sum()), 25)

    def test_silence(self):
        y = self.decode(ve.encode(np.zeros((9000, 2)), 48000))
        self.assertEqual((len(y), np.abs(y).max()), (9000, 0))

    def test_intro_and_loop_join_to_the_sample(self):
        a, n = 30011, 48000 * 2
        base = sound(a + n)
        pcm = np.concatenate([base, base[a:a + 4096]])
        r = type("R", (), dict(pcm=pcm, loop_start=a, loop_len=n))
        intro, loop, row = ps2music.files(r, overlap=1)
        self.assertEqual(row, {"rate": 48000, "loop_start": a, "loop_len": n, "intro_len": a + 48000})
        i, k = self.decode(intro), self.decode(loop)
        self.assertEqual((len(i), len(k)), (a + 48000, n))
        self.assertLessEqual(np.abs(i[a:] - k[:48000]).max(), 1)        # both were cut from one encode


if __name__ == "__main__":
    unittest.main()
