"""Plan Task 10: the SEB sequencer (builder/ps2/seb.py: SEB_OPS, parse, Sequencer, Rng). Every fixture is built from
op names with ps2fix.seq / make_sound (bytes follow our notes); no KH2 bytes.

  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_ps2_seb.py
"""
import math
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "builder"))
sys.path.insert(0, HERE)
import ps2fix  # noqa: E402
from ps2 import pitch, psvoice, seb, sebdump, wd  # noqa: E402

S = ps2fix.seq
WHERE = "se/se500.win32.scd#7"


def run(*tracks, linked=(), **kw):
    return seb.Sequencer(seb.parse(ps2fix.make_sound(list(tracks), linked=linked), WHERE), WHERE, **kw)


def kinds(sq, kind, track=None):
    return [c for c in sq.commands() if c[1] == kind and (track is None or c[2] == track)]


def chain(tv, te=0x7F << 7):
    """ps2-seb.md s4 volume chain with the defaults (master, S44, S5C, EEVOL 0x3FFF, no LFO, no random)"""
    a = 0x3FFF * 0x3FFF >> 14
    a = a * tv >> 14
    a = a * te >> 14
    a = a * 0x7F >> 7
    a = a * 0x7F >> 7
    a = a * 0x3FFF >> 14
    a = a * 0xFF >> 8
    a = a * 0xFF >> 8
    a = a * 0x3FFF >> 14
    a = max(0, min(0x3FFF, a))
    a = a * 0x3FFF >> 14
    c = math.floor(16383 * math.cos(0x40 * math.pi / 256))     # centre pan, mode 1
    return (a * c >> 14) & 0x7FFF, (a * c >> 14) & 0x7FFF


class TableTests(unittest.TestCase):
    def test_table_is_the_task8_table(self):
        self.assertIs(seb.SEB_OPS, sebdump.OPS)
        self.assertEqual(seb.op_byte("key_on_key"), 0x12)
        self.assertEqual(seb.SEB_OPS[0x23], ("volume_slide", "vb"))

    def test_seq_builds_documented_bytes(self):
        self.assertEqual(S((0, "key_on_key", 60), (0x80, "volume_slide", 200, -1)),
                         bytes([0, 0x12, 60, 0x81, 0x00, 0x23, 0x81, 0x48, 0xFF]))


class ParseTests(unittest.TestCase):
    def test_parse_key_on_wait_off_end(self):
        t0 = S((0, "program", 0), (0, "key_on_key", 60), (20, "key_off_prev"), (4, "end"))
        t1 = S((3, "volume", 0x40), (0, "end"))
        tr = seb.parse(ps2fix.make_sound([t0, t1]), WHERE)
        self.assertEqual(tr, [[(0, "program", (0,)), (0, "key_on_key", (60,)), (20, "key_off_prev", ()), (24, "end", ())],
                              [(3, "volume", (0x40,)), (3, "end", ())]])

    def test_unknown_opcode_names_location(self):
        raw = ps2fix.make_sound([bytes([0, 0x01])])
        with self.assertRaises(seb.SebError) as cm:
            seb.parse(raw, WHERE)
        msg = str(cm.exception)
        self.assertIn(WHERE, msg)
        self.assertIn("unknown opcode 0x01 at 0x8", msg)    # header 7 bytes, delta at 7, opcode at 8

    def test_track_runs_on_into_the_next(self):
        t0 = S((0, "program", 0), (0, "key_on_key", 60))           # no end of its own (15 sounds on the disc)
        t1 = S((4, "end"))
        tr = seb.parse(ps2fix.make_sound([t0, t1]), WHERE)
        self.assertEqual(tr[0][-1], (4, "end", ()))
        self.assertEqual(tr[1], [(4, "end", ())])
        sq = seb.Sequencer(tr, WHERE)
        self.assertEqual([c[0] for c in kinds(sq, "stop")], [2000, 2000])   # tick 4 = driver tick 10

    def test_track_without_any_end_errors(self):
        with self.assertRaises(seb.SebError) as cm:
            seb.parse(ps2fix.make_sound([S((0, "program", 0))]), WHERE)
        self.assertIn(WHERE, str(cm.exception))

    def test_zero_length_track_is_dropped(self):
        tr = seb.parse(ps2fix.make_sound([S((0, "end")), b""]), WHERE)
        self.assertEqual(tr[1], [])


class TimingTests(unittest.TestCase):
    def test_gate_keyoff_se000_shape(self):
        # one note held for a delta of 20: key-off at sequencer tick 19 = driver tick 47 = 195.8 ms (ps2-seb.md s2)
        sq = run(S((0, "program", 0), (0, "key_on_key", 60), (20, "end")))
        self.assertEqual([c[0] for c in kinds(sq, "on")], [0])
        self.assertEqual([c[0] for c in kinds(sq, "off")], [9400, 10000])
        self.assertEqual(sq.last_off_sample, 9400)       # the end's KOFF repeats it on a released voice
        self.assertEqual(sq.end_sample, 10000)
        self.assertFalse(sq.loops)

    def test_tempo_changes_sample_time(self):
        slow = run(S((0, "program", 0), (0, "key_on_key", 60), (96, "end")))
        fast = run(S((0, "tempo", 240), (0, "program", 0), (0, "key_on_key", 60), (96, "end")))
        self.assertEqual(slow.end_sample, 48000)    # 96 ticks at tempo 120 = 1 s
        self.assertEqual(fast.end_sample, 24000)    # tempo 240: twice as fast

    def test_loop_sets_loop_sample(self):
        sq = run(S((0, "program", 0), (5, "loop_start"), (0, "key_on_key", 60), (10, "key_off_prev"), (10, "jump")))
        self.assertTrue(sq.loops)
        self.assertEqual(sq.loop_start_sample, 2400)    # tick 5 = driver tick floor(2.5 * 5) = 12
        self.assertEqual(sq.loop_sample, 12400)         # tick 25 = driver tick 62

    def test_loop_window_two_periods_and_a_longer_one_shot(self):
        # fix round 1 project decision: loop periods 4 and 6 ticks -> LCM 12 ticks = 30 driver ticks = 6000 samples; the window
        # starts when the one-shot (gate key-off at tick 29 = 14400, end KOFF again at 15000) has released fully
        t0 = S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (4, "jump"))
        t1 = S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 64), (6, "jump"))
        t2 = S((0, "program", 0), (0, "release_rate", 0x10), (0, "key_on_key", 67), (30, "end"))  # slow release
        sq = run(t0, t1, t2)
        env = psvoice.Envelope(0x00FF, 0x5FD0)
        env.key_on()
        for _ in range(14400):
            env.step()
        env.key_off()
        for _ in range(600):
            env.step()
        env.key_off()
        x = 15000
        while env.state != "off":
            env.step()
            x += 1
        self.assertGreater(x, 100000)                # the release, not the last command, decides here
        self.assertTrue(sq.loops)
        self.assertEqual(sq.track_loops, {0: (0, 2000), 1: (0, 3000)})
        self.assertEqual((sq.loop_start_sample, sq.loop_end_sample, sq.loop_exact), (x, x + 6000, True))
        self.assertEqual(sq.loop_sample, sq.loop_end_sample)
        self.assertLess(max(c[0] for c in sq.commands()), sq.loop_end_sample)
        on = [c[0] for c in kinds(sq, "on")]
        self.assertIn(10000, on)                     # t0 at tick 20 (its 6th pass): it keeps looping meanwhile

    def test_loop_window_over_the_cap(self):
        t0 = S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (251, "jump"))
        t1 = S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 64), (257, "jump"))
        sq = run(t0, t1)                             # LCM 64507 ticks = 1344 s > 30 s
        self.assertFalse(sq.loop_exact)
        self.assertEqual(sq.loop_end_sample - sq.loop_start_sample, 257000)   # 2 x 257 ticks = 1285 driver ticks
        self.assertIn("30 s", sq.loop_why)

    def test_counted_loop_is_not_a_loop(self):
        sq = run(S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (5, "loop_end", 3), (0, "end")))
        self.assertFalse(sq.loops)
        self.assertIsNone(sq.loop_sample)
        self.assertEqual([c[0] for c in kinds(sq, "on")], [0, 2400, 5000])          # ticks 0, 5, 10
        self.assertEqual([c[0] for c in kinds(sq, "off")], [2000, 4400, 7000, 7400])  # gate at 4, 9, 14; end at 15

    def test_no_end_errors(self):
        body = [(0, "loop_start")] * 4 + [(0, "nop_7f")] + [(0, "loop_end", 255)] * 4 + [(0, "end")]
        with self.assertRaises(seb.SebError) as cm:
            run(S(*body))
        self.assertIn("%s: no end" % WHERE, str(cm.exception))


class LoopBoundTests(unittest.TestCase):
    """Task 11: the carried Task 10 minors (distinct loop errors, last_off_sample inside the window, continuation)"""

    def test_loop_search_past_max_ticks_is_not_no_end(self):
        t0 = S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (4, "jump"))
        t2 = S((0, "program", 0), (0, "release_rate", 0x10), (0, "key_on_key", 67), (30, "end"))  # slow release
        old = seb.MAX_TICKS
        seb.MAX_TICKS = 300                      # the window starts past 100000 samples = 500 driver ticks
        try:
            with self.assertRaises(seb.SebError) as cm:
                run(t0, t2)
        finally:
            seb.MAX_TICKS = old
        self.assertNotIn("no end", str(cm.exception))
        self.assertIn("loop window", str(cm.exception))

    def test_zero_time_loop_is_named(self):
        with self.assertRaises(seb.SebError) as cm:
            run(S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (0, "jump")))
        self.assertNotIn("no end", str(cm.exception))
        self.assertIn("zero-time loop", str(cm.exception))

    def test_last_off_inside_the_window(self):
        sq = run(S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (4, "key_off_prev"), (4, "jump")))
        self.assertTrue(sq.loops)
        # window [4000, 8000): gate key-off at 5400 releases, key_off_prev at 6000 and the next gate at 7400 repeat
        # KOFF on a released voice; the window search ran far past 8000 (releases there must not count)
        self.assertEqual((sq.loop_start_sample, sq.loop_end_sample), (4000, 8000))
        self.assertIn(5400, [c[0] for c in kinds(sq, "off")])
        self.assertEqual(sq.last_off_sample, 5400)

    def test_continuation_repeats_the_window(self):
        sq = run(S((0, "program", 0), (0, "loop_start"), (0, "key_on_key", 60), (4, "key_off_prev"), (4, "jump")))
        ls, le = sq.loop_start_sample, sq.loop_end_sample
        before = sq.commands()
        cont = sq.continuation(le - ls)
        self.assertEqual(sq.commands(), before)  # commands() unchanged
        self.assertTrue(cont)
        self.assertTrue(all(le <= c[0] < 2 * le - ls for c in cont))
        head = [(c[0] + le - ls,) + c[1:] for c in before if ls <= c[0] < le]
        self.assertEqual(cont, head)


class RandomTests(unittest.TestCase):
    def test_xorshift_driver_generator(self):
        r = seb.Rng()
        x = 0x12345678
        x ^= (x << 17) & 0xFFFFFFFF
        xs = x - (1 << 32) if x & 0x80000000 else x
        x ^= (xs >> 15) & 0xFFFFFFFF
        xs = x - (1 << 32) if x & 0x80000000 else x
        want = int(math.fmod(xs, 1001))       # C signed remainder
        self.assertEqual(r.rand(1000), want)

    def test_random_shared_generator(self):
        t = S((0, "program", 0), (0, "random", 0, 40), (0, "key_on_key", 60), (4, "key_on_key", 60), (4, "end"))
        a = run(t, rng=seb.Rng()).commands()
        b = run(t, rng=seb.Rng()).commands()
        self.assertEqual(a, b)                   # same generator state -> same commands
        shared = seb.Rng()
        first = run(t, rng=shared).commands()
        second = run(t, rng=shared).commands()   # the session's generator moved on: a different state
        self.assertEqual(first, a)
        self.assertNotEqual(second, first)       # may differ (here it does)


    def test_random_attack_range_is_unsigned(self):
        # 0x92bc loads the range with lbu: 0xFF is rand(255), not rand(-1) (LOCAL: se596 #36 uses such a range)
        sq = run(S((0, "program", 0), (0, "random", 4, 0xFF), (0, "key_on_key", 60), (4, "end")))
        ra = seb.Rng().rand(255) & 0xFF
        self.assertEqual(kinds(sq, "on")[0][3]["adsr"], (0xFF | ((ra << 8) & 0x7F00), 0x5FC8))


class SlideLfoTests(unittest.TestCase):
    def test_volume_slide_worked_example(self):
        # ps2-seb.md s2a: volume 0x40 then volume_slide 4, 0x7F -> cur >> 9 = 0x27E0, 0x2FC0, 0x37A0, 0x3F80
        sq = run(S((0, "program", 0), (0, "volume", 0x40), (0, "volume_slide", 4, 0x7F), (0, "key_on_key", 60),
                   (20, "end")))
        on = kinds(sq, "on")[0]
        self.assertEqual(on[3]["vol"], chain(0x27E0))
        self.assertEqual([(c[0], c[3]) for c in kinds(sq, "vol")],
                         [(400, chain(0x2FC0)), (1000, chain(0x37A0)), (1400, chain(0x3F80))])

    def test_pan_law_worked_example(self):
        sq = run(S((0, "program", 0), (0, "volume", 0x63), (0, "key_on_key", 60), (4, "end")))
        self.assertEqual(kinds(sq, "on")[0][3]["vol"], (8677, 8677))   # ps2-seb.md s4

    def test_vibrato_triangle_worked_example(self):
        # ps2-seb.md s6: vibrato 10, 2, 1 then a key-on: out = 0, 10, 20, 10, 0, -10, -20, -10 per driver tick
        sq = run(S((0, "program", 0), (0, "vibrato", 10, 2, 1), (0, "key_on_key", 60), (40, "end")))
        outs = [0, 10, 20, 10, 0, -10, -20, -10, 0, 10]
        want = [pitch.note_pitch(60, 0, o << 16) for o in outs]
        self.assertEqual(kinds(sq, "on")[0][3]["pitch"], want[0])
        got = [(c[0], c[3]) for c in kinds(sq, "pitch")][:9]
        self.assertEqual(got, [(200 * d, want[d]) for d in range(1, 10)])


class VoiceTests(unittest.TestCase):
    def wds(self):
        R = ps2fix.make_region
        return {"se/wave0001.wd": wd.Wd(ps2fix.make_wd(bank=1, n_instruments=2,
                                                       regions=[R(pitch_word=-14 << 24), R(pitch_word=3 << 24)])),
                "own": wd.Wd(ps2fix.make_wd(bank=7, n_instruments=1, regions=[R(pitch_word=0)]))}

    def test_program_slot_names_wd(self):
        sq = run(S((0, "program_slot", 3, 1), (0, "key_on_key", 60), (2, "end")), wds=self.wds())
        on = kinds(sq, "on")[0][3]
        self.assertEqual((on["wd"], on["prog"], on["key"]), ("se/wave0001.wd", 1, 60))
        self.assertEqual(on["pitch"], pitch.note_pitch(60, 3 << 24))
        self.assertEqual(kinds(sq, "program")[0][3], ("se/wave0001.wd", 1))
        sq = run(S((0, "program_slot", 2, 0), (0, "key_on_key", 60), (2, "end")))
        self.assertEqual(kinds(sq, "on")[0][3]["wd"], "se/wave0000.wd")
        sq = run(S((0, "program", 0), (0, "key_on_key", 60), (2, "end")))
        self.assertEqual(kinds(sq, "on")[0][3]["wd"], "own")

    def test_program_past_instrument_count_is_zero(self):
        sq = run(S((0, "program_slot", 3, 5), (0, "key_on_key", 60), (2, "end")), wds=self.wds())
        self.assertEqual(kinds(sq, "on")[0][3]["prog"], 0)

    def test_missing_wd_or_slot_errors(self):
        with self.assertRaises(seb.SebError) as cm:
            run(S((0, "program_slot", 2, 0), (0, "key_on_key", 60), (2, "end")), wds=self.wds())
        self.assertIn("se/wave0000.wd", str(cm.exception))
        with self.assertRaises(seb.SebError):
            run(S((0, "program_slot", 5, 0), (0, "key_on_key", 60), (2, "end")))

    def test_no_program_no_key_on(self):
        sq = run(S((0, "key_on_key", 60), (4, "end")))
        self.assertEqual(kinds(sq, "on"), [])

    def test_pmod_names_source_track(self):
        t0 = S((0, "program", 0), (0, "key_on_key", 60), (4, "end"))
        t1 = S((0, "program", 0), (0, "pitch_mod_on"), (0, "key_on_key", 60), (4, "end"))
        self.assertEqual(kinds(run(t0, t1, linked={1}), "pmod"), [(0, "pmod", 1, (True, 0))])
        self.assertEqual(kinds(run(t0, t1), "pmod"), [(0, "pmod", 1, (True, None))])

    def test_hold_on_is_legato(self):
        sq = run(S((0, "program", 0), (0, "hold_on"), (0, "key_on_key", 60), (4, "key_on_key", 62), (4, "end")))
        self.assertEqual([c[0] for c in kinds(sq, "on")], [0])
        self.assertEqual([c[0] for c in kinds(sq, "off")], [4000])          # no gate key-off under hold_on
        self.assertIn((2000, "pitch", 0, pitch.note_pitch(62, 0)), sq.commands())

    def test_output_mix_command(self):
        sq = run(S((0, "program", 0), (0, "output_mix", 1, 1), (0, "reverb_on"), (0, "key_on_key", 60), (2, "end")))
        self.assertEqual([c[3] for c in kinds(sq, "mix")], [(1, 1), (2, 2)])


if __name__ == "__main__":
    unittest.main()
