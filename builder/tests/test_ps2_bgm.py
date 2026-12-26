"""builder/ps2/bgm.py + bgmrender.py: a PS2 song played from notes and a bank. Made-up songs and banks only, no KH2 bytes.

  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_ps2_bgm.py
"""
import os
import random
import struct
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(HERE))
sys.path.insert(0, HERE)
import ps2fix  # noqa: E402
from ps2 import bgm, bgmrender as br, psvoice, vsb, wd  # noqa: E402
from ps2.sebdump import SebError  # noqa: E402

S, B, R, T = ps2fix.seq, ps2fix.adpcm_block, ps2fix.make_region, bgm.TICK
FLAT = B(0, 0, 7, [4] * 28)                                             # 16384 forever
WAVE = B(2, 0, 6, [0, 2, 4, 6, 7, 6, 4, 2, 0, 14, 12, 10, 9, 10]) + B(1, 1, 3, [1, 3, 5, 15, 13, 2] * 4)    # a loop of two blocks
SHOT = B(3, 1, 0, range(16)) + B(2, 2, 1, [7, 1, 12, 3] * 7)            # a one-shot of two blocks


def song(*tracks, reverb=0x32, volume=0x7F):
    body = b"".join(struct.pack("<I", len(t)) + t for t in tracks)
    return bgm.Song(struct.pack("<4sHHBBHHHI12x", b"BGM ", 1, 2, len(tracks), 5, reverb, volume, 48, 0x20 + len(body)) + body, "s")


def bank(*regions, samples=FLAT, firsts=(0,)):
    return wd.Wd(ps2fix.make_wd(n_instruments=len(firsts), regions=list(regions) or [R(last=True, key_ranges=True)],
                                samples=samples, firsts=list(firsts)))


TEMPO = S((0, "tempo", 120), (0, "end"))        # 96 ticks a second, as a sound effect


def play(*tracks, wd_=None, **kw):
    return bgm.Player(song(TEMPO, *tracks), wd_ or bank(), **{"tail": 0.5, **kw})


class SongTests(unittest.TestCase):
    def test_header(self):
        s = song(TEMPO, S((5, "end")), reverb=0x28, volume=0x46)
        self.assertEqual((s.id, s.wd_id, s.reverb, s.volume, s.ppq, len(s.tracks)), (1, 2, 0x28, 0x46, 48, 2))
        self.assertEqual(s.tracks[1], [(5, "end", ())])

    def test_damaged(self):
        good = struct.pack("<4sHHBBHHHI12x", b"BGM ", 1, 2, 1, 5, 50, 70, 48, 40) + struct.pack("<I", 9) + b"\0\0"
        for d, why in ((b"", "not a BGM"), (b"XXXX" + good[4:], "not a BGM"), (good, "past the end"), (good[:0x21], "past the end")):
            with self.assertRaisesRegex(SebError, why):
                bgm.Song(d)


class CurveTests(unittest.TestCase):
    """the whole-curve envelopes against psvoice.Envelope, step by step"""

    def test_same_as_the_envelope(self):
        rnd = random.Random(5)
        for k in range(40):
            a1 = rnd.choice((0x0000, 0x8000)) | rnd.randrange(0x30) << 8 | rnd.randrange(16) << 4 | rnd.randrange(16)
            a2 = rnd.choice((0, 0x4000, 0x8000, 0xC000)) | rnd.randrange(0x40) << 6 | rnd.choice((0, 0x20)) | rnd.randrange(16)
            c, e, held, n = bgm.Curves(), psvoice.Envelope(a1, a2), rnd.randrange(1, 4000), 9000
            e.key_on()
            want = []
            for i in range(n):
                if i == held:
                    e.key_off()
                want.append(e.level)
                e.step()
            hold = c.hold((a1, a2), held + 1)
            rel = c.release(a2, int(hold[held]))
            got = np.concatenate([hold[:held], rel, np.zeros(n, np.int32)])[:n]
            self.assertEqual(got.tolist(), want, "%d %04x %04x %d" % (k, a1, a2, held))


class NoteTests(unittest.TestCase):
    """one note rendered whole against psvoice.Voice, sample for sample"""

    def same(self, samples, loop, adsr, regs, off, cut, n=3000):
        w = bank(R(0, loop, *adsr, last=True, key_ranges=True), samples=samples)
        note = bgm.Note(400, w.region(0), adsr, 60, 100, 1)
        note.regs, note.off, note.cut = regs, off, cut
        p = type("P", (), dict(notes=[note], curves=bgm.Curves()))
        dry, wet = br.voices(p, w, n)
        v = psvoice.Voice(w.sample(w.region(0)), loop, *adsr, 0)
        want, stop = np.zeros((n, 2), np.int64), cut if cut is not None else n
        for t in range(400, stop, T):
            for r in regs:
                if r[0] * T == t:
                    v.set_step(r[1])
                    v.set_volume(r[2] & 0x7FFF, r[3] & 0x7FFF)
            if t == off:
                v.key_off()
            m = min(T, stop - t)
            want[t:t + m] = v.render(m)[0]
        self.assertTrue(np.array_equal(dry, want), "first difference at %s" % np.argwhere(dry != want)[:1])
        self.assertTrue(np.abs(want).max() > 500)
        return dry, wet

    def test_notes(self):
        fast = (0x00FF, 0x5FC8)
        regs = [(2, 0x0B21, 9000, 12000, False), (5, 0x0C00, 9000, 12000, False), (9, 0x1800, 7000, 100, True)]
        self.same(WAVE, 0, fast, regs, 2200, None)
        self.same(WAVE, 16, (0x9A35, 0x9FE9), regs, 1600, None)
        self.same(WAVE, 0, fast, regs, None, 1800)
        self.same(WAVE, 0, fast, [(2, 0x3FFF, 16000, -16000, False)], 1000, 1400)
        dry, wet = self.same(SHOT, 0, fast, [(2, 0x01F3, 9000, 12000, True)], None, None)    # runs out by itself
        self.assertFalse(dry[-200:].any())
        self.assertTrue(np.array_equal(dry, wet))

    def test_only_the_wet_part_goes_to_the_reverb(self):
        regs = [(2, 0x0B21, 9000, 12000, False), (9, 0x0B21, 9000, 12000, True)]
        dry, wet = self.same(WAVE, 0, (0x00FF, 0x5FC8), regs, None, None)
        self.assertFalse(wet[:9 * T].any())
        self.assertTrue(np.array_equal(dry[9 * T:], wet[9 * T:]))


class PlayerTests(unittest.TestCase):
    def test_one_tempo_for_all_tracks(self):
        a = bgm.Player(song(S((0, "tempo", 60), (0, "end")), S((0, "program", 0), (48, "key_on", 60, 100), (48, "key_off_prev"), (0, "end"))),
                       bank(), tail=0.1).notes[0]
        self.assertAlmostEqual(a.start / 48000, 1.0, delta=0.01)        # 48 ticks at 60 beats = 1 s
        self.assertAlmostEqual(a.off / 48000, 2.0, delta=0.01)

    def test_a_chord_is_several_voices_and_a_note_off_takes_its_key(self):
        p = play(S((0, "program", 0), (0, "key_on", 60, 100), (0, "key_on_key", 64), (0, "key_on_key", 67), (24, "key_off_key", 64),
                   (24, "key_off_key", 60), (48, "key_off_key", 67), (0, "end")))
        self.assertEqual([n.key for n in p.notes], [60, 64, 67])
        self.assertEqual([n.vel for n in p.notes], [100] * 3)
        self.assertEqual(len({n.start for n in p.notes}), 1)
        off = [n.off for n in p.notes]
        self.assertTrue(off[1] < off[0] < off[2])

    def test_a_note_off_is_only_for_its_own_track(self):
        p = play(S((0, "program", 0), (0, "key_on", 60, 100), (96, "end")), S((0, "program", 0), (0, "key_on", 60, 90), (10, "key_off_prev"), (90, "end")))
        a, b = sorted(p.notes, key=lambda n: n.track)
        self.assertTrue(b.off < a.off)

    def test_the_pedal_holds_notes(self):
        p = play(S((0, "program", 0), (0, "sustain_pedal", 127), (0, "key_on", 60, 100), (10, "key_off_prev"), (50, "sustain_pedal", 0), (40, "end")))
        self.assertAlmostEqual(p.notes[0].off / 48000, 60 / 96, delta=0.02)

    def test_region_by_key_and_velocity_with_its_own_envelope(self):
        w = bank(R(adsr1=0x11FF, key_hi=59, key_ranges=True), R(adsr1=0x12FF, key_hi=127, vel_hi=80, key_ranges=True),
                 R(adsr1=0x13FF, key_hi=127, vel_hi=127, key_ranges=True, last=True))
        p = play(S((0, "program", 0), (0, "key_on", 50, 90), (0, "key_on", 70, 80), (0, "key_on", 70, 81), (9, "end")), wd_=w)
        self.assertEqual([(n.region.index, n.adsr[0]) for n in p.notes], [(0, 0x11FF), (1, 0x12FF), (2, 0x13FF)])
        p = play(S((0, "program", 0), (0, "attack_rate", 0x22), (0, "key_on", 50, 90), (9, "end")), wd_=w)
        self.assertEqual(p.notes[0].adsr[0], 0x22FF)                    # an envelope command: the track's pair instead

    def test_a_stereo_region_is_two_voices(self):
        w = bank(R(stereo=True, last=True, key_ranges=True, pan=0x80), R(stereo=True, last=True, key_ranges=True, pan=0xFF))
        p = play(S((0, "program", 0), (0, "key_on", 60, 127), (9, "end")), wd_=w)
        (_, _, l0, r0, _), (_, _, l1, r1, _) = (n.regs[0] for n in p.notes)
        self.assertEqual([n.region.index for n in p.notes], [0, 1])
        self.assertTrue(abs(l0) > 50 * max(abs(r0), 1) and r1 > 50 * max(abs(l1), 1), (l0, r0, l1, r1))

    def test_volume_chain(self):
        def left(*ev, vel=127, region=0x7F, volume=0x7F):
            s = song(TEMPO, S((0, "program", 0), *ev, (0, "key_on", 60, vel), (9, "end")), volume=volume)
            return bgm.Player(s, bank(R(volume=region, last=True, key_ranges=True)), tail=0.1, level=0x3FFF).notes[0].regs[0][2]
        full = left()
        self.assertAlmostEqual(full / 11584, 1, delta=0.06)             # the middle: -3 dB, all factors near 1
        for got in (left(vel=64), left(region=64), left((0, "volume", 64)), left((0, "expression", 64)), left(volume=64)):
            self.assertAlmostEqual(got / full, 64 / 127, delta=0.01)

    def test_24_voices_the_first_released_one_goes_first(self):
        keys = [(0, "key_on", 30 + k, 100) for k in range(24)]
        p = play(S((0, "program", 0), *keys, (9, "key_off_key", 35), (0, "key_on", 90, 100), (0, "key_on", 91, 100), (9, "end")),
                 wd_=bank(R(adsr2=0x5FD8, last=True, key_ranges=True)))
        self.assertEqual((p.steals, p.dropped), (2, 0))
        cut = [n.key for n in p.notes if n.cut is not None]
        self.assertEqual(cut, [30, 35])                                 # 35 was released, then the first of the track
        p = play(S((0, "program", 0), *keys[:23], (9, "key_off_key", 35), (48, "key_on", 90, 100), (9, "end")))
        self.assertEqual(p.steals, 0)                                   # a voice that has died away is free

    def test_a_stereo_note_beside_a_free_voice(self):
        """one quiet held voice with a free one next to it, all others loud: the pair is taken there (music145, 131, 185)"""
        p = play(S((0, "program", 0), (0, "key_on", 60, 100), (9, "end")), wd_=bank(R(last=True, key_ranges=True)))
        vs = p.voices
        for k, v in enumerate(vs):
            v.clear()
            if k != 5:
                v.on, v.track, v.note = True, 7, "note"
        level = p._level
        self.assertEqual(level(vs[5]), 0)
        for v in vs:
            if v.on:
                v.note = bgm.Note(0, None, (0, 0), 60, 100, 7)
        p._level = lambda v: level(v) if not v.on else (0 if v is vs[6] else 0x7FFF)
        self.assertEqual(p._allocate(2, 1), 5)

    def test_every_pass_after_the_first_jump_is_the_same(self):
        loop = S((0, "program", 0), (7, "bgm_loop_mark"), (0, "vibrato", 10, 12, 0), (0, "key_on", 60, 100), (31, "key_off_prev"),
                 (3, "volume_slide", 20, 40), (9, "key_on_key", 62), (11, "key_off_prev"), (0, "bgm_loop_jump"), (0, "end"))
        other = S((0, "program", 0), (13, "key_on", 40, 100), (40, "key_off_prev"), (90, "end"))
        s = song(S((0, "tempo", 131), (0, "end")), loop, other)
        p = bgm.Player(s, bank(), passes=4, tail=0)
        j = p.jumps
        self.assertEqual(len({b - a for a, b in zip(j, j[1:])}), 1)
        a, b = ([(n.start - x * T, n.key, n.track, [(r[0] - x,) + r[1:] for r in n.regs if r[0] < y]) for n in p.notes
                 if x * T < n.start <= y * T] for x, y in zip(j[1:], j[2:]))
        self.assertEqual(a, b)
        self.assertTrue(len(a) >= 3)
        self.assertEqual(p.notes[-1].track in (1, 2), True)

    def test_a_song_without_an_end(self):
        with self.assertRaisesRegex(SebError, "neither an end"):
            play(S((0, "program", 0), (9000, "end")), max_seconds=1)


class ReverbTests(unittest.TestCase):
    def test_blocks_are_the_same_as_one_sample_at_a_time(self):
        """the PUBLIC formula as it stands, on a small work area, against the block version"""
        r = [5, 3, 0x6000, 0x5000, 0x4C00, 0xB800, 0xBC00, 0xC000, 0x6000, 0x5C00, 120, 90, 100, 80, 95, 64, 92, 66, 63, 40, 50, 30, 44, 26,
             41, 25, 24, 18, 12, 6, 0x8000, 0x8000]
        rnd = np.random.default_rng(1)
        n = 1500
        x = np.zeros((n, 2))
        x[:200] = rnd.integers(-9000, 9000, (200, 2))
        s = [(v - 0x10000 if v & 0x8000 else v) / 32768 for v in r]
        size = 4 * 121
        mem = np.zeros(size)
        want = np.zeros((n, 2))
        for t in range(n):
            at = lambda a, d=0: (t + 4 * a + d) % size
            for c in (0, 1):
                inp = s[30 + c] * x[t, c]
                for m, d in ((r[10 + c], r[16 + c]), (r[18 + c], r[25 - c])):
                    prev = mem[at(m, -1)]
                    want_ = (inp + mem[at(d)] * s[7] - prev) * s[2] + prev
                    mem[at(m)] = min(max(want_, -32768), 32767)
            for c in (0, 1):
                y = sum(s[3 + k] * mem[at(r[a + c])] for k, a in enumerate((12, 14, 20, 22)))
                for g, m, d in ((s[8], r[26 + c], r[0]), (s[9], r[28 + c], r[1])):
                    old = mem[at(m - d)]
                    y = y - g * old
                    mem[at(m)] = y
                    y = y * g + old
                want[t, c] = y
        got = br.reverb_unit(x, r)
        self.assertTrue(np.abs(want).max() > 100)
        self.assertLess(np.abs(got - want).max(), 1e-3)

    def test_hall(self):
        x = np.zeros((48000, 2))
        x[100] = 20000
        y = br.reverb(x)
        self.assertEqual(len(y), 48000)
        self.assertFalse(np.abs(y[:100]).max() > 1e-6)                  # nothing before the sound
        e = [float((y[k:k + 9600] ** 2).sum()) for k in range(0, 48000, 9600)]
        self.assertTrue(e[1] > e[3] > e[4] > 0, e)


def vag(blocks, count, loop=(0, 0), mix=0x7F):
    """a VAG at 24000 Hz: `count` times the blocks (one level per block's nibbles, no filter, no flags); loop = header +0x14, +0x18"""
    blocks = blocks if isinstance(blocks[0], list) else [blocks]
    data = b"".join(B(0, 0, 0, n) for n in blocks) * count
    return struct.pack(">4s12xIII3xB16x", b"VAGp", 24000, *loop, mix) + data


def iop(clip, first=1):
    """an IopVoice bank with that clip after `first` empty numbers"""
    return b"IopVoice" + struct.pack("<II", 0, first + 1) + struct.pack("<II", 0xFFFFFFFF, 0xFFFFFFFF) * first + struct.pack("<II", 0, len(clip)) + clip


class CutTests(unittest.TestCase):
    def test_cut_and_join(self):
        w = bank(R(0, 0, 0x00FF, 0x5FCB, pitch_word=-(5 << 24), last=True, key_ranges=True), samples=WAVE)
        notes = []
        for k in range(12):
            notes += [(12, "key_on", 48 + k * 5 % 13, 90), (20, "key_off_prev")]
        s = song(S((0, "tempo", 131), (0, "end")), S((0, "program", 0), (20, "bgm_loop_mark"), *notes, (0, "bgm_loop_jump"), (0, "end")))
        r = br.render(s, w)
        self.assertEqual(len(r.pcm), r.loop_start + r.loop_len + br.AFTER)
        self.assertLess(r.info["seam_db"], -60)
        self.assertGreaterEqual(r.loop_start, r.info["mark"])
        e = r.loop_start + r.loop_len
        self.assertTrue(np.array_equal(r.pcm[r.loop_start:r.loop_start + br.AFTER], r.pcm[e:]))
        step = np.abs(np.diff(r.pcm, axis=0)).max()
        self.assertLessEqual(np.abs(r.pcm[e] - r.pcm[e - 1]).max(), step)

    def test_recorded_clips(self):
        """a song that starts and stops a recording (music118): at its tick, at its own rate, again in every pass"""
        s = song(TEMPO, S((0, "program", 0), (0, "bgm_loop_mark"), (48, "iop_voice_play", 1), (24, "iop_voice_stop", 1), (72, "bgm_loop_jump"), (0, "end")))
        p = bgm.Player(s, bank(), passes=2, tail=0.1)
        self.assertEqual([c[1] for c in p.clips], [1, 1])
        for a, _, b in p.clips:
            self.assertAlmostEqual((b - a) * T / 48000, 0.25, delta=0.01)
        out, wet = br.clips(p, vsb.Vsb(iop(vag([4] * 28, 600))), p.ticks * T)
        a, e = (p.clips[0][0] + br.CLIP_WAIT) * T, (p.clips[0][2] - 1) * T
        self.assertEqual(np.abs(out[:a]).max(), 0)
        self.assertEqual(np.abs(out[e:(p.clips[1][0] + br.CLIP_WAIT) * T]).max(), 0)
        self.assertGreater(np.abs(out[a + 200:e - 200]).min(), 1000)
        self.assertTrue(np.array_equal(out[:, 0], out[:, 1]))
        self.assertFalse(wet.any())
        with self.assertRaisesRegex(ValueError, "needs its recorded clips"):
            br.render(s, bank())

    def held(self, *args, stop=96, **kw):
        """one clip, started at 0 and stopped after `stop` ticks (96 = 1 s), song volume `level` -> (dry, wet, first sample, last)"""
        s = song(TEMPO, S((0, "program", 0), (0, "iop_voice_play", 0), (stop, "iop_voice_stop", 0), (48, "end")))
        p = bgm.Player(s, bank(), tail=0.1, **kw)
        dry, wet = br.clips(p, vsb.Vsb(iop(vag(*args), first=0)), p.ticks * T)
        return dry, wet, (p.clips[0][0] + br.CLIP_WAIT) * T, (p.clips[0][2] - 1) * T

    def test_a_held_clip_repeats_until_it_is_stopped(self):
        """a clip whose header names a loop (the held solo notes of music118) sounds until its stop command, however short its data is"""
        dry, _, a, e = self.held([4] * 28, 40, (0x100, 0x200))          # 1120 samples at 24000 Hz: 0.05 s
        loud = np.abs(dry[a + 200:e - 200, 0])
        self.assertGreater(loud.min(), 1000)
        self.assertEqual(np.abs(dry[e:]).max(), 0)
        dry, _, a, e = self.held([4] * 28, 40)                          # without one: once through
        self.assertGreater(np.abs(dry[a + 200:a + 2000]).min(), 1000)
        self.assertEqual(np.abs(dry[a + 2400:]).max(), 0)

    def test_a_clips_loop_is_the_headers(self):
        """from file position +0x14 + 0x40 up to +0x18 + 0x50 (EXE): blocks 2..4 of five, the first two once"""
        dry, _, a, _ = self.held([[4] * 28, [4] * 28, [1] * 28, [2] * 28, [3] * 28, [7] * 28], 1, (0x10, 0x30))
        x = dry[a:, 0]
        k = np.array([28 * n + 14 for n in range(12)]) * 2              # the middle of each block (24000 Hz at 48000)
        unit = x[k[2]]
        self.assertEqual([round(float(v / unit)) for v in x[k]], [4, 4] + [1, 2, 3] * 3 + [1])

    def test_a_clips_rate_has_limits(self):
        s = song(TEMPO, S((0, "program", 0), (0, "iop_voice_play", 0), (96, "iop_voice_stop", 0), (0, "end")))
        p = bgm.Player(s, bank(), tail=0.1)
        for rate, good in ((4000, True), (48000, True), (0, False), (3999, False), (48001, False), (0xFFFFFFFF, False)):
            d = bytearray(vag([4] * 28, 40, (0x100, 0x200)))
            struct.pack_into(">I", d, 0x10, rate)
            b = vsb.Vsb(iop(bytes(d), first=0))
            if good:
                self.assertTrue(br.clips(p, b, p.ticks * T)[0].any())
            else:
                with self.assertRaisesRegex(ValueError, "clip 0: a sample rate of %d" % rate):
                    br.clips(p, b, p.ticks * T)

    def test_a_clips_volume_and_reverb_are_in_its_header(self):
        """+0x1F: bits 0-6 volume, bit 7 through the reverb too; the song's level counts twice (EXE)"""
        def top(**kw):
            level = kw.pop("level", 0x3FFF)
            dry, wet, a, e = self.held([4] * 28, 600, (0x100, 0x200), kw.get("mix", 0x7F), level=level)
            return dry[a + 400, 0], wet[a + 400, 0]
        full, none = top()
        self.assertEqual(none, 0)
        self.assertAlmostEqual(full / 16384, 0.7071 * 0.969, delta=0.01)
        dry, wet = top(mix=0xFF)
        self.assertEqual((dry, wet), (full, full))
        self.assertAlmostEqual(top(mix=107)[0] / full, 107 / 127, delta=0.01)
        self.assertAlmostEqual(top(level=0x2000)[0] / full, 0.25, delta=0.01)

    def test_no_loop(self):
        with self.assertRaisesRegex(ValueError, "does not loop"):
            br.render(song(TEMPO, S((0, "program", 0), (0, "key_on", 60, 90), (9, "end"))), bank())


if __name__ == "__main__":
    unittest.main()
