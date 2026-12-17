"""Tests for ps2.psvoice: the vectors V1 to V5 of our notes and some
more."""

import hashlib
import sys
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import numpy as np

from ps2.psvoice import GAUSS, Envelope, Voice, decode_block, interpolate, mix

A = bytes.fromhex(
    "0800e3e8d52ff83bd6e420e06237814b 1700a04ff794d245d94cc6302cb10bf0"
    "28009aaef35e64ad7ec26115e1f64046 0901558cddc2595be8dfe9a5ef836307")
B = bytes.fromhex(
    "0800e2da055b6b83964883d335b1358a 1804925a88028d0d310739b3eac16ade"
    "3800b3c8b9d1909a93ada0165333419b 2803d0b4cd7c7d54c0480780dfa82415")
C = bytes.fromhex(
    "0800a81a701f47bc876abbee9f564d0f 4800db51928b346019cc3542ac986195"
    "1903994b6cf0bd05a55430b0b2697434")

DECODE = [
    ("0c0081f7000000000000000000000000", 0, 0,
     "1 -8 7 -1" + " 0" * 24),
    ("00008701000000000000000000000000", 0, 0,
     "28672 -32768 4096" + " 0" * 25),
    ("1c000000000000000000000000000000", 1000, 500,
     "938 879 824 773 725 680 638 598 561 526 493 462 433 406 381 357 335 314 294 276 "
     "259 243 228 214 201 188 176 165"),
    ("2c000200000000000000000000000000", 938, 1000,
     "875 810 745 681 618 557 499 444 392 344 300 260 223 189 158 130 105 83 64 48 34 "
     "22 12 4 -3 -9 -14 -18"),
    ("3900a373fd7e2093e3f06a8cbb2c2a99", -1200, 345,
     "-2110 -2248 -1605 -470 636 1370 1535 1229 563 -178 -732 -1024 -915 -537 -36 398 "
     "592 612 396 16 -356 -599 -643 -454 -191 114 283 279"),
    ("46004e09bbdec23ffd8cfd7014d34f7f", 2000, -2000,
     "5560 8980 11458 13423 14526 14786 14440 13472 12272 10508 8462 6471 4210 1895 "
     "-591 -3415 -6148 -8582 -10596 -11705 -12123 -12072 -11455 -10711 -9743 -8275 "
     "-6704 -4574"),
    ("10007788000000000000000000000000", 32767, 0,
     "32767 32767 -2049 -32768 -30720 -28800 -27000 -25312 -23730 -22247 -20857 -19553 "
     "-18331 -17185 -16111 -15104 -14160 -13275 -12445 -11667 -10938 -10254 -9613 -9012 "
     "-8449 -7921 -7426 -6962"),
    ("40008888888888888877777777777777", -32768, -32768,
     "-32768 " * 14 + "-3072" + " 32767" * 13),
    ("2404e38f9ccf6d8910e4bf86efdf91ea", 0, 0,
     "768 868 680 -1531 -4328 -8325 -11698 -15280 -18720 -19686 -21955 -25504 -27989 "
     "-29315 -28910 -28641 -28231 -28737 -27163 -27508 -27614 -27781 -27739 -28039 "
     "-27589 -28584 -30482 -32060"),
]

INTERPOLATE = [
    ((1000, 1000, 1000, 1000), (993, 993, 994, 993, 993)),
    ((0, 0, 32767, 0), (4870, 4934, 11099, 15947, 22962)),
    ((-32768, 32767, -32768, 32767), (13283, 13281, 7705, -83, -13286)),
    ((123, -4567, 8901, -2345), (-1860, -1844, 212, 2092, 5212)),
]

# registers, key-off after step, {step: level}, {step: new state}
ENVELOPE = [
    (0x00FF, 0x5FC8, None,
     {1: 14336, 2: 28672, 3: 32767, 4: 32767, 50: 32767}, {3: "sustain"}),
    (0x00FF, 0x5FC0, 5,
     {1: 14336, 2: 28672, 3: 32767, 5: 32767, 6: 16383, 7: 0}, {3: "sustain", 7: "off"}),
    (0x2A0A, 0x5FC8, 400,
     {1: 10, 10: 100, 100: 1000, 200: 2000, 300: 3000, 400: 4000, 401: 3936, 500: 0,
      600: 0, 700: 0, 1000: 0, 3000: 0}, {463: "off"}),
    (0xB20A, 0x4E2C, 3000,
     {1: 0, 50: 125, 500: 1250, 1000: 2500, 2000: 5000, 3000: 7500, 3001: 7500,
      4000: 6500, 6000: 4500, 10000: 2298, 20000: 0}, {14596: "off"}),
    (0x0F53, 0xD2AA, 1500,
     {1: 1024, 20: 20480, 100: 11209, 300: 8170, 700: 8164, 1000: 8160, 1500: 8152,
      1501: 8148, 2500: 4650, 4000: 1756, 8000: 0},
     {32: "decay", 120: "sustain", 5756: "off"}),
    (0x1F81, 0x1245, 2500,
     {1: 64, 100: 6400, 300: 19200, 600: 27549, 1000: 12465, 2000: 4107, 2500: 4131,
      2501: 3619, 3000: 0, 5000: 0, 9000: 0},
     {512: "decay", 1549: "sustain", 2509: "off"}),
    (0x8000, 0x8001, 900,
     {1: 14336, 10: 2047, 40: 32767, 200: 32767, 900: 32767, 901: 24575, 910: 0,
      1200: 0, 2000: 0}, {6: "decay", 10: "sustain", 904: "off"}),
]


def check(array):
    return hashlib.sha256(array.astype("<i4").tobytes()).hexdigest()[:16]


def plain_voice(data=B, step=0x1000, repeat=0):
    return Voice(data, repeat, 0x00FF, 0x5FC8, step)


class Decoding(unittest.TestCase):
    def test_vectors(self):
        for number, (block, last, before, expected) in enumerate(DECODE, 1):
            with self.subTest(number):
                expected = [int(word) for word in expected.split()]
                self.assertEqual(decode_block(bytes.fromhex(block), last, before),
                                 (expected, expected[-1], expected[-2]))

    def test_reserved_shifts_act_like_9(self):
        tail = bytes.fromhex("00a373fd7e2093e3f06a8cbb2c2a99")
        expected = decode_block(b"\x39" + tail, 5, 6)
        for shift in (13, 14, 15):
            self.assertEqual(decode_block(bytes([0x30 | shift]) + tail, 5, 6), expected)

    def test_errors(self):
        for first in (0x50, 0x70, 0x80, 0xF0):
            with self.assertRaisesRegex(ValueError, "filter"):
                decode_block(bytes([first]) + bytes(15), 0, 0)
        with self.assertRaises(ValueError):
            decode_block(bytes(15), 0, 0)


class Interpolation(unittest.TestCase):
    def test_table(self):
        self.assertIsInstance(GAUSS, tuple)
        self.assertEqual(len(GAUSS), 512)
        self.assertEqual([GAUSS[i] for i in (0, 128, 255, 256, 384, 511)],
                         [-1, 424, 4807, 4871, 15948, 22963])
        self.assertEqual(sum(GAUSS), 4177922)
        self.assertEqual(sum(i * v for i, v in enumerate(GAUSS)), 1664885784)

    def test_vectors(self):
        for samples, results in INTERPOLATE:
            for phase, expected in zip((0, 1, 77, 128, 255), results):
                with self.subTest(samples=samples, phase=phase):
                    self.assertEqual(interpolate(*samples, phase), expected)


class Envelopes(unittest.TestCase):
    def test_vectors(self):
        for number, (reg1, reg2, off_after, levels, states) in enumerate(ENVELOPE, 1):
            with self.subTest(number):
                envelope = Envelope(reg1, reg2)
                self.assertEqual((envelope.state, envelope.level), ("off", 0))
                envelope.key_on()
                self.assertEqual((envelope.state, envelope.level), ("attack", 0))
                seen, changes, state = {}, {}, "attack"
                for k in range(1, max(levels) + 1):
                    level = envelope.step()
                    self.assertEqual(level, envelope.level)
                    if k in levels:
                        seen[k] = level
                    if envelope.state != state:
                        state = changes[k] = envelope.state
                    if k == off_after:
                        envelope.key_off()
                        state = envelope.state
                        self.assertEqual(state, "release")
                self.assertEqual(seen, levels)
                self.assertEqual(changes, states)

    def test_registers_changed_while_running(self):
        expected = {249: 2490, 250: 2500, 251: 16836, 260: 32767, 300: 32767, 301: 30719,
                    310: 12287, 320: 0, 400: 0}
        envelope = Envelope(0x2A0A, 0x5FC8)
        envelope.key_on()
        seen = {}
        for k in range(1, 401):
            level = envelope.step()
            if k in expected:
                seen[k] = level
            if k == 250:
                envelope.set(0x00FF, 0x5FC3)
            if k == 300:
                envelope.key_off()
        self.assertEqual(seen, expected)

    def test_set_keeps_the_time_already_waited(self):
        envelope = Envelope(0x3400, 0)  # attack shift 13: one change in 4 steps
        envelope.key_on()
        self.assertEqual([envelope.step() for _ in range(3)], [0, 0, 0])
        envelope.set(0x3400, 0)
        self.assertEqual(envelope.step(), 7)

    def test_key_off_when_off_or_releasing_changes_nothing(self):
        envelope = Envelope(0x00FF, 0x000D)  # release shift 13: one change in 4 steps
        envelope.key_off()
        self.assertEqual((envelope.state, envelope.step()), ("off", 0))
        envelope.key_on()
        for _ in range(5):
            envelope.step()
        envelope.key_off()
        levels = []
        for _ in range(4):
            levels.append(envelope.step())
            envelope.key_off()
        self.assertEqual(levels, [32767, 32767, 32767, 32759])


class Voices(unittest.TestCase):
    def verify(self, parts, outputs, ran, checks):
        stereo = np.concatenate([part[0] for part in parts])
        mono = np.concatenate([part[1] for part in parts])
        self.assertEqual((stereo.dtype, mono.dtype), (np.int32, np.int32))
        self.assertEqual(stereo.shape, (len(mono), 2))
        seen = {k: (*stereo[k].tolist(), int(mono[k])) for k in outputs}
        self.assertEqual(seen, outputs)
        self.assertEqual(sum(part[2] for part in parts), ran)
        self.assertEqual((check(stereo), check(mono)), checks)

    @staticmethod
    def part(voice, n, bend=None):
        return (*voice.render(n, bend), voice.ran)

    def test_1_plays_to_its_end(self):
        voice = plain_voice(A)
        self.verify(
            [self.part(voice, 150)],
            {0: (0, 0, 0), 1: (2, 2, 3), 2: (23, 23, 24), 3: (-36, -36, -36),
             30: (28, 28, 29), 57: (-253, -253, -253), 90: (-32, -32, -32),
             110: (10, 10, 11), 111: (42, 42, 43), 112: (0, 0, 0)},
            112, ("48e85b60429b43c8", "e81c52347bf78d34"))
        self.assertTrue(voice.done)

    def test_2_slow_to_its_end(self):
        voice = plain_voice(A, 0x0759)
        voice.set_volume(0x2D40, 0x2D40)
        self.verify(
            [self.part(voice, 300)],
            {0: (0, 0, 0), 1: (0, 0, 0), 2: (2, 2, 4), 3: (11, 11, 16), 50: (60, 60, 85),
             100: (64, 64, 91), 200: (0, 0, 0), 243: (34, 34, 49), 244: (0, 0, 0),
             245: (0, 0, 0), 299: (0, 0, 0)},
            244, ("37ec9cec1b269a80", "fdc61760175950c6"))

    def test_3_loop_and_key_off(self):
        voice = plain_voice(B)
        voice.set_volume(0x3FFF, 0x2000)
        parts = [self.part(voice, 400)]
        self.assertFalse(voice.done)
        voice.key_off()
        parts.append(self.part(voice, 800))
        self.verify(
            parts,
            {1: (0, 0, 1), 50: (-301, -151, -301), 111: (-865, -433, -865),
             112: (-825, -413, -825), 113: (-756, -378, -756), 196: (-826, -413, -826),
             197: (-757, -379, -757), 399: (-256, -128, -256), 400: (-253, -127, -253),
             401: (-199, -100, -199), 500: (291, 146, 292), 700: (-342, -171, -342),
             1199: (0, 0, 0)},
            912, ("86a78d1c956887bc", "438386efda13edf0"))
        self.assertTrue(voice.done)

    def test_4_loop_to_the_given_offset(self):
        voice = plain_voice(C, 0x1A37, 16)
        voice.set_volume(0x3FFF, 0x7000)
        self.verify(
            [self.part(voice, 600)],
            {1: (-35, 8, -35), 20: (-239, 59, -239), 51: (-4, 1, -4), 52: (13, -4, 14),
             53: (-109, 27, -109), 100: (-58, 14, -58), 300: (-706, 176, -706),
             599: (4, -2, 5)},
            600, ("7992102e3ec5bd7c", "2d65f9b1323b9e0e"))

    def test_5_changes_while_playing(self):
        voice = Voice(B, 0, 0x2A0A, 0x5FC6, 0x0C00)
        voice.set_volume(0x1000, 0x3000)
        parts = [self.part(voice, 200)]
        voice.set_step(0x2400)
        voice.set_volume(0x3000, 0x1000)
        parts.append(self.part(voice, 100))
        voice.key_off()
        parts.append(self.part(voice, 200))
        self.verify(
            parts,
            {50: (-2, -5, -6), 199: (-3, -9, -11), 200: (-6, -2, -7), 201: (-9, -3, -11),
             299: (-50, -17, -66), 300: (-54, -18, -72), 301: (-46, -16, -61),
             320: (0, 0, 0), 400: (0, 0, 0), 499: (0, 0, 0)},
            312, ("45e742b535ac1b57", "692f6712c9b5bb5d"))

    def test_bent_by_another_voice(self):
        bend = plain_voice(A).render(300)[1]
        self.verify(
            [self.part(plain_voice(B), 300, bend)],
            {1: (0, 0, 1), 20: (3, 3, 4), 60: (-117, -117, -117), 111: (-861, -861, -861),
             112: (-842, -842, -842), 113: (-777, -777, -777), 150: (-133, -133, -133),
             299: (-442, -442, -442)},
            300, ("70127b275b399e92", "10e422dbe17485db"))

    def test_bent_positions(self):
        for step, value, position in (
                (0x1000, 0, 409600), (0x1000, 16384, 614400), (0x1000, -32768, 0),
                (0x1000, 32767, 819100), (0x1000, -1, 409500), (0x3000, 32767, 1638400),
                (0x2000, 32767, 1638300), (0x2001, 32767, 1638400)):
            with self.subTest(step=step, value=value):
                voice = plain_voice(B, step)
                voice.render(100, [value] * 100)
                self.assertEqual(voice.position, position)

    def play_500(self, sizes, bend):
        """500 samples in calls of the given sizes, with changes at 130 and 350."""
        voice = plain_voice(B, 0x1234)
        stereo, mono, at = [], [], 0
        for size in sizes:
            if at == 130:
                voice.set_step(0x0777)
                voice.set_volume(0x1111, 0x7000)
            if at == 350:
                voice.set_envelope(0x00FF, 0x5FC7)
                voice.key_off()
            part = voice.render(size, None if bend is None else bend[at:at + size])
            stereo.append(part[0])
            mono.append(part[1])
            at += size
        self.assertEqual(at, 500)
        return np.concatenate(stereo), np.concatenate(mono)

    def test_call_sizes_do_not_matter(self):
        wave = (20000 * np.sin(np.arange(500) / 9)).astype(np.int32)
        for bend in (None, wave):
            with self.subTest(bent=bend is not None):
                whole = plain_voice(A + B).render(500, bend)
                single = plain_voice(A + B)
                ones = [single.render(1, None if bend is None else bend[i:i + 1])
                        for i in range(500)]
                for side in (0, 1):
                    np.testing.assert_array_equal(
                        whole[side], np.concatenate([one[side] for one in ones]))
                large = self.play_500([130, 220, 150], bend)
                for sizes in ([1] * 500, [0, 7, 123, 1, 219, 100, 50]):
                    small = self.play_500(sizes, bend)
                    np.testing.assert_array_equal(large[0], small[0])
                    np.testing.assert_array_equal(large[1], small[1])

    def test_one_block_loop(self):
        block = b"\x08\x07" + A[2:16]  # filter 0: every round is the same
        voice = Voice(bytes(16) + block, 0, 0x00FF, 0x5FC8, 0x1000)
        mono = voice.render(28 * 6)[1]
        self.assertEqual((voice.ran, voice.done), (28 * 6, False))
        self.assertTrue(mono[56:84].any())
        np.testing.assert_array_equal(mono[84:112], mono[56:84])
        np.testing.assert_array_equal(mono[112:140], mono[56:84])

    def test_fastest_step_over_several_blocks(self):
        voice = plain_voice(A, 0x4000)
        mono = voice.render(40)[1]
        self.assertEqual((voice.ran, voice.done), (28, True))
        source, last, before = [0, 0, 0], 0, 0
        for at in range(0, len(A), 16):
            samples, last, before = decode_block(A[at:at + 16], last, before)
            source += samples
        levels = [0, 14336, 28672] + [32767] * 25
        expected = [interpolate(*source[4 * i:4 * i + 4], 0) * levels[i] >> 15
                    for i in range(28)]
        self.assertEqual(mono.tolist(), expected + [0] * 12)
        np.testing.assert_array_equal(plain_voice(A, 0xFFFF).render(40)[1], mono)

    def test_step_0_stands_still(self):
        voice = plain_voice(A)
        voice.render(20)
        voice.set_step(0)
        mono = voice.render(1000)[1]
        self.assertEqual((voice.ran, voice.position), (1000, 20 << 12))
        self.assertNotEqual(mono[0], 0)
        self.assertEqual(len(set(mono.tolist())), 1)

    def test_data_and_offsets(self):
        voice = plain_voice(B[:16] + B[:9])  # partial block ignored, no end flag
        voice.render(50)
        self.assertEqual((voice.ran, voice.done), (28, True))
        for output in voice.render(10):
            self.assertFalse(output.any())
        self.assertEqual(voice.ran, 0)
        np.testing.assert_array_equal(plain_voice(C, repeat=9999).render(400)[1],
                                      plain_voice(C, repeat=32).render(400)[1])

    def test_errors(self):
        for data in (b"", bytes(15)):
            with self.assertRaises(ValueError):
                plain_voice(data)
        with self.assertRaisesRegex(ValueError, "filter"):
            plain_voice(b"\x50" + bytes(15))
        with self.assertRaisesRegex(ValueError, "filter"):
            plain_voice(bytes(16) + b"\x50" + bytes(15)).render(40)
        with self.assertRaises(ValueError):
            plain_voice().render(10, [0] * 9)

    def test_speed(self):
        loud = (30000 * np.sin(np.arange(48000) / 50)).astype(np.int32)
        for step, bend in ((0x1000, None), (0x4000, None), (0x4000, loud)):
            with self.subTest(step=step, bent=bend is not None):
                best = 9.0
                for _ in range(3):
                    voice = plain_voice(B, step)
                    begin = time.perf_counter()
                    voice.render(48000, bend)
                    best = min(best, time.perf_counter() - begin)
                    self.assertEqual(voice.ran, 48000)
                print(f"48000 samples, step {step:#x}, bent {bend is not None}: {best:.3f} s")
                self.assertLessEqual(best, 0.25)


class Mixing(unittest.TestCase):
    def test_three_voices(self):
        n = 300
        first = plain_voice(A).render(n)[0].astype(np.int64)
        third = plain_voice(B).render(n, [0] * n)[0].astype(np.int64)
        total = mix([plain_voice(A), None, plain_voice(B)], [False, False, True],
                    [True] * 3, [True] * 3, n)
        self.assertEqual((total.dtype, total.shape), (np.int64, (n, 2)))
        np.testing.assert_array_equal(total, first + third)

    def test_left_out_side_still_bends(self):
        n = 300
        first, mono = plain_voice(B, 0x0800).render(n)
        second = plain_voice(A).render(n, mono)[0]
        self.assertFalse(np.array_equal(second, plain_voice(A).render(n)[0]))
        expected = second.astype(np.int64)
        expected[:, 1] += first[:, 1]
        # The True for the first voice has no effect.
        total = mix([plain_voice(B, 0x0800), plain_voice(A)], [True, True],
                    [False, True], [True, True], n)
        np.testing.assert_array_equal(total, expected)

    def test_not_limited_to_16_bits(self):
        loud = b"\x00\x07" + b"\x77" * 14
        total = mix([plain_voice(loud) for _ in range(4)], [False] * 4,
                    [True] * 4, [True] * 4, 50)
        self.assertGreater(total.max(), 100000)

    def test_empty_list_and_lengths(self):
        self.assertEqual(mix([], [], [], [], 5).tolist(), [[0, 0]] * 5)
        with self.assertRaises(ValueError):
            mix([None], [], [True], [True], 5)


if __name__ == "__main__":
    unittest.main()
