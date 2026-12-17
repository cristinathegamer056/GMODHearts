"""Clip subset writer (sound plan Task 2). Run from the repo root:
<kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_soundfiles.py
Synthetic wavs only."""
import os
import shutil
import struct
import sys
import tempfile
import unittest
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from gmod import soundfiles  # noqa: E402


def make_wav(path, rate, data, smpl=False):
    """data: int16 array (n, ch)"""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(data.shape[1]); w.setsampwidth(2); w.setframerate(rate)
        w.writeframes(data.astype("<i2").tobytes())
    if smpl:   # append a smpl chunk and fix the RIFF size
        with open(path, "ab") as f:
            f.write(b"smpl" + struct.pack("<I", 36) + bytes(36))
        with open(path, "r+b") as f:
            f.seek(4); f.write(struct.pack("<I", os.path.getsize(path) - 8))


def info(path):
    with wave.open(path, "rb") as w:
        return w.getnchannels(), w.getframerate(), w.getsampwidth(), w.getnframes(), w.readframes(w.getnframes())


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.src, self.dst = os.path.join(self.d, "b"), os.path.join(self.d, "o", "kh2sora")

    def tearDown(self):
        shutil.rmtree(self.d, ignore_errors=True)

    def ent(self, name, file=None, **kw):
        e = {"file": file or "kh2sora/" + name, "src": "sounds/" + name, "vol": 1.0}
        e.update(kw)
        return e

    def test_resample_rate(self):
        n = 4793
        t = np.arange(n)
        x = (np.sin(2 * np.pi * 440 * t / 47938) * 10000).astype(np.int16).reshape(-1, 1)
        make_wav(os.path.join(self.src, "sounds", "a.wav"), 47938, x)
        soundfiles.write_subset({"k": self.ent("a.wav")}, self.src, self.dst, False)
        ch, rate, sw, m, raw = info(os.path.join(self.dst, "a.wav"))
        self.assertEqual((ch, rate, sw), (1, 44100, 2))
        self.assertLessEqual(abs(m - n * 44100 / 47938), 1)
        y = np.frombuffer(raw, dtype="<i2").astype(float)
        mid = y[200:-200]   # same tone: peak close to 10000 away from the edges
        self.assertGreater(mid.max(), 9500)
        self.assertLess(mid.max(), 10500)

    def test_downmix_mono(self):
        x = np.zeros((2000, 2), dtype=np.int16); x[:, 0] = 20000
        make_wav(os.path.join(self.src, "sounds", "a.wav"), 44100, x)
        soundfiles.write_subset({"k": self.ent("a.wav")}, self.src, self.dst, False)
        ch, _, _, _, raw = info(os.path.join(self.dst, "a.wav"))
        self.assertEqual(ch, 1)
        self.assertTrue((np.frombuffer(raw, dtype="<i2") == 10000).all())

    def test_stereo_option(self):
        x = np.zeros((2000, 2), dtype=np.int16); x[:, 0] = 20000
        make_wav(os.path.join(self.src, "sounds", "se", "a.wav"), 44100, x)
        make_wav(os.path.join(self.src, "sounds", "voice", "v.wav"), 44100, x)
        files = {"se": self.ent("se/a.wav", file=")kh2sora/se/a.wav"), "v": self.ent("voice/v.wav")}
        soundfiles.write_subset(files, self.src, self.dst, True)
        self.assertEqual(info(os.path.join(self.dst, "se", "a.wav"))[0], 2)    # `)` clip stays stereo, in the plain folder
        self.assertEqual(info(os.path.join(self.dst, "voice", "v.wav"))[0], 1)  # no prefix: mono
        shutil.rmtree(self.dst)
        soundfiles.write_subset(files, self.src, self.dst, False)              # option off: mono even with a `)` path
        self.assertEqual(info(os.path.join(self.dst, "se", "a.wav"))[0], 1)

    def test_count(self):
        x = np.ones((500, 1), dtype=np.int16)
        for n in ("a", "b", "b1", "b2"):
            make_wav(os.path.join(self.src, "sounds", n + ".wav"), 44100, x)
        files = {"A": self.ent("a.wav"), "B": self.ent("b.wav", variants=["kh2sora/b1.wav", "kh2sora/b2.wav"],
                                                     variants_src=["sounds/b1.wav", "sounds/b2.wav"])}
        self.assertEqual(soundfiles.write_subset(files, self.src, self.dst, False), 4)
        self.assertEqual(sorted(os.listdir(self.dst)), ["a.wav", "b.wav", "b1.wav", "b2.wav"])

    def test_smpl_dropped(self):
        x = np.ones((500, 1), dtype=np.int16)
        make_wav(os.path.join(self.src, "sounds", "a.wav"), 44100, x, smpl=True)
        with open(os.path.join(self.src, "sounds", "a.wav"), "rb") as f:
            self.assertIn(b"smpl", f.read())
        soundfiles.write_subset({"k": self.ent("a.wav")}, self.src, self.dst, False)
        with open(os.path.join(self.dst, "a.wav"), "rb") as f:
            self.assertNotIn(b"smpl", f.read())

    def test_path_outside_root(self):
        make_wav(os.path.join(self.src, "sounds", "a.wav"), 44100, np.ones((10, 1), dtype=np.int16))
        with self.assertRaises(ValueError):
            soundfiles.write_subset({"k": self.ent("a.wav", file="kh2sora/../../x.wav")}, self.src, self.dst, False)
    def test_bad_wav_names_key(self):
        p = os.path.join(self.src, "sounds", "a.wav")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with wave.open(p, "wb") as w:
            w.setnchannels(1); w.setsampwidth(3); w.setframerate(44100); w.writeframes(bytes(30))
        with self.assertRaises(ValueError) as c:
            soundfiles.write_subset({"se_key_7": self.ent("a.wav")}, self.src, self.dst, False)
        self.assertIn("se_key_7", str(c.exception))


if __name__ == "__main__":
    unittest.main()
