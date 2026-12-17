"""Task 9: the pitch register, the interpolation's tone and WD regions. Synthetic fixtures only
(ps2fix.make_wd / make_region / adpcm_block); no KH2 bytes."""
import os, sys, unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "builder"))
sys.path.insert(0, HERE)
import ps2fix
from ps2 import pitch, psvoice, wd

R = ps2fix.make_region
B = ps2fix.adpcm_block


class GaussToneTests(unittest.TestCase):
    """plan Task 13 (decision 0005): the Gaussian interpolation's response, the tone applied to the voices"""

    def measured(self, f, reg, n=6000):
        # a sine of f cycles per source sample through interpolate() at a fixed pitch: output / input amplitude
        src = np.round(8000 * np.sin(2 * np.pi * f * np.arange(n * 2 + 8))).astype(int)
        out, cnt = [], 0
        for _ in range(n):
            k, i = cnt >> 12, (cnt >> 4) & 0xFF
            out.append(psvoice.interpolate(int(src[k]), int(src[k + 1]), int(src[k + 2]), int(src[k + 3]), i))
            cnt += reg
        y = np.array(out[200:], dtype=float)
        return np.sqrt(2 * np.mean(y * y)) / 8000.0

    def test_response_matches_the_interpolator(self):
        for reg in (0x759, 0xEB3, 0x1000):            # 22050, 44100, 48000 Hz clips
            for f in (0.02, 0.1, 0.2, 0.3, 0.36):
                want = pitch.gauss_response([f], reg)[0]
                self.assertAlmostEqual(20 * np.log10(self.measured(f, reg)), 20 * np.log10(want), delta=0.25,
                                       msg="pitch %x f %.2f" % (reg, f))
        self.assertAlmostEqual(pitch.gauss_response([0.0], 0x759)[0], 1.0, delta=0.005)
        self.assertLess(20 * np.log10(pitch.gauss_response([8000 / 22043.0], 0x759)[0]), -6.5)   # about -7 dB

    def test_fir_has_the_response(self):
        h = pitch.gauss_fir(0x759)
        self.assertEqual(len(h) % 2, 1)
        np.testing.assert_allclose(h, h[::-1], atol=1e-12)                     # zero phase
        f = np.linspace(0, 0.45, 46)
        got = np.abs(np.exp(-2j * np.pi * np.outer(f, np.arange(len(h)))) @ h)
        np.testing.assert_allclose(20 * np.log10(got), 20 * np.log10(pitch.gauss_response(f, 0x759)), atol=0.3)
        self.assertEqual(pitch.voice_pitch(22050), 0x759)
        self.assertEqual(pitch.voice_pitch(48000), 0x1000)


class PitchTests(unittest.TestCase):
    def test_note_pitch_octaves(self):
        # ps2-seb.md s5: V = pitch_word + key << 24 + bend; n = V >> 24; n = 60 plays at 0x1000 (48 kHz)
        w = -13 << 24  # root key 73
        self.assertEqual(pitch.note_pitch(73, w, 0), 0x1000)
        self.assertEqual(pitch.note_pitch(85, w, 0), 0x2000)
        self.assertEqual(pitch.note_pitch(61, w, 0), 0x800)
        self.assertEqual(pitch.note_pitch(97, w, 0), 0x3FFF)  # 0x4000 -> clamped
        self.assertEqual(pitch.note_pitch(61, w, 12 << 24), 0x1000)  # bend in the word's units

    def test_note_pitch_fraction(self):
        fine = int(0x10000 * 2 ** (128 / 3072))
        self.assertEqual(pitch.note_pitch(60, 0x00800000, 0), (0x1000 * fine) >> 16)

    def test_note_pitch_driver_edges(self):
        # EXE: V < 0 counts as 0 (n 0 -> 0x80, not 0); only the low 16 bits of the
        # product reach the register: n 96 -> 0x8000 (sign bit) -> 0; n 108 -> 0x10000 -> 0
        self.assertEqual(pitch.note_pitch(0, -1 << 24, 0), 0x80)
        self.assertEqual(pitch.note_pitch(96, 0, 0), 0)
        self.assertEqual(pitch.note_pitch(108, 0, 0), 0)


class WdRegionTests(unittest.TestCase):
    def test_wd_regions(self):
        w = wd.Wd(ps2fix.make_wd(n_instruments=1, regions=[
            R(0x20, 0x10, 0x1234, 0x5678, -0x0D7A0000, 59, 127, 0x60, 0x90, 2, key_ranges=True),
            R(0x40, 0, key_hi=127, vel_hi=127, key_ranges=True, last=True)], samples=bytes(0x60)))
        a, b = w.instrument(0)
        self.assertEqual((a.sample_offset, a.loop_offset, a.adsr1, a.adsr2, a.pitch_word),
                         (0x20, 0x10, 0x1234, 0x5678, -0x0D7A0000))
        self.assertEqual((a.key_hi, a.vel_hi, a.volume, a.pan, a.mode), (59, 127, 0x60, 0x90, 2))
        self.assertTrue(a.key_ranges and not a.last and not a.stereo)
        self.assertTrue(b.last)
        self.assertFalse(hasattr(a, "key_lo") or hasattr(a, "root_key"))

    def test_wd_pick(self):
        # EXE: from the instrument's first region, if it has the key-range flag walk on while
        # key high < note; then walk on while velocity high < velocity; a region with key ranges + last ends both walks
        regs = [R(0, key_hi=59, vel_hi=127, key_ranges=True), R(0, key_hi=127, vel_hi=127, key_ranges=True, last=True)]
        w = wd.Wd(ps2fix.make_wd(n_instruments=1, regions=regs))
        self.assertEqual(w.pick(0, 59, 100).index, 0)
        self.assertEqual(w.pick(0, 60, 100).index, 1)
        self.assertEqual(w.pick(0, 127, 127).index, 1)
        self.assertEqual(w.first(0).index, 0)  # the SE path: always the first region, whatever the key
        # no key-range flag: the key is not looked at
        w = wd.Wd(ps2fix.make_wd(n_instruments=1, regions=[R(0, key_hi=10, vel_hi=127)]))
        self.assertEqual(w.pick(0, 100, 64).index, 0)
        # velocity above every range and no region ends the walk: it runs off the table -> None
        w = wd.Wd(ps2fix.make_wd(n_instruments=1, regions=[R(0, vel_hi=50), R(0, vel_hi=100)]))
        self.assertEqual(w.pick(0, 60, 90).index, 1)
        self.assertIsNone(w.pick(0, 60, 120))

    def test_wd_sample_to_end_flag(self):
        blocks = [B(12, 0, 0), B(12, 0, 1), B(12, 0, 0), B(12, 0, 1)]
        w = wd.Wd(ps2fix.make_wd(n_instruments=2, regions=[R(0), R(32)], samples=b"".join(blocks)))
        self.assertEqual(w.sample(w.first(0)), b"".join(blocks[:2]))
        self.assertEqual(w.sample(w.first(1)), b"".join(blocks[2:]))


if __name__ == "__main__":
    unittest.main()
