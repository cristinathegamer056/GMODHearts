"""builder/ps2/sebdump.py (plan Task 8): SEB sound header + track decoding for the opcode study. Synthetic bytes only."""
import json, os, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "builder"))
sys.path.insert(0, HERE)
import ps2fix
from ps2 import sebdump


def op(name):
    return sebdump.op_byte(name)


def sound(tracks, wd=7, prio=0x7f, flags=0x08, linked=()):
    """sound header (u8 tracks, u16 WD id, u8 priority, u8 flags, u16 length per track; bit 15 = linked) + tracks"""
    head = bytearray([len(tracks)]) + wd.to_bytes(2, "little") + bytes([prio, flags])
    for i, t in enumerate(tracks):
        head += (len(t) | (0x8000 if i in linked else 0)).to_bytes(2, "little")
    return bytes(head) + b"".join(tracks)


class VarlenTests(unittest.TestCase):
    def test_varlen(self):
        self.assertEqual(sebdump.varlen(b"\x00", 0), (0, 1))
        self.assertEqual(sebdump.varlen(b"\x7f", 0), (0x7f, 1))
        self.assertEqual(sebdump.varlen(b"\x81\x00", 0), (0x80, 2))
        self.assertEqual(sebdump.varlen(b"\xff\x7f", 0), (0x3fff, 2))
        self.assertEqual(sebdump.varlen(b"\x55\x81\x80\x00", 1), (0x4000, 4))

    def test_varlen_past_end(self):
        with self.assertRaises(sebdump.SebError):
            sebdump.varlen(b"\x81", 0)


class TableTests(unittest.TestCase):
    def test_names_unique_and_known_bytes(self):
        names = [n for n, _ in sebdump.OPS.values()]
        self.assertEqual(len(names), len(set(names)))
        self.assertEqual(op("end"), 0x00)
        self.assertEqual(op("tempo"), 0x08)
        self.assertEqual(op("key_on"), 0x11)
        self.assertEqual(op("program"), 0x20)
        self.assertEqual(sebdump.OPS[0x23][1], "vb")   # volume slide: varlen time, target

    def test_invalid_bytes_are_not_in_the_table(self):
        for b in (0x01, 0x07, 0x0f, 0x17, 0x1c, 0x3a, 0x57, 0x5e, 0x63, 0x6d, 0x7a, 0x80, 0xff):
            self.assertNotIn(b, sebdump.OPS)

    def test_op_byte_unknown_name(self):
        with self.assertRaises(KeyError):
            op("no_such_op")


class HeaderTests(unittest.TestCase):
    def test_header_two_tracks_linked(self):
        t0 = bytes([0, op("end")])
        t1 = bytes([0, op("tempo"), 90, 0, op("end")])
        h = sebdump.header(sound([t0, t1], wd=601, prio=0x40, flags=0x10, linked={1}))
        self.assertEqual(h["tracks"], 2)
        self.assertEqual(h["wd"], 601)
        self.assertEqual(h["priority"], 0x40)
        self.assertEqual(h["flags"], 0x10)
        self.assertEqual(h["lengths"], [2, 5])
        self.assertEqual(h["linked"], [False, True])
        self.assertEqual(h["body"], 3 + 2 + 2 * 2)

    def test_tracks_split(self):
        t0 = bytes([0, op("end")])
        t1 = bytes([5, op("key_on_key"), 60, 0, op("end")])
        self.assertEqual(sebdump.tracks(sound([t0, t1])), [t0, t1])

    def test_lengths_past_end(self):
        raw = sound([bytes([0, op("end")])])
        with self.assertRaises(sebdump.SebError):
            sebdump.tracks(raw[:-1])


class TrackTests(unittest.TestCase):
    def test_events_ticks_and_args(self):
        t = bytes([0, op("program"), 3,
                   0, op("volume_slide"), 0x81, 0x00, 0x40,     # varlen time 0x80, target 0x40
                   0, op("key_on"), 60, 100,
                   0x81, 0x00, op("key_off_prev"),             # delta 0x80
                   4, op("end")])
        ev, status = sebdump.track_events(t)
        self.assertEqual(status, "end")
        self.assertEqual([(e[0], e[1], e[2]) for e in ev],
                         [(0, "program", (3,)), (0, "volume_slide", (0x80, 0x40)), (0, "key_on", (60, 100)),
                          (0x80, "key_off_prev", ()), (0x84, "end", ())])
        self.assertEqual(ev[2][3], 9)          # byte offset of the key_on opcode in the track

    def test_unknown_opcode_names_location(self):
        t = bytes([0, op("tempo"), 100, 2, 0x3a, 0])
        ev, status = sebdump.track_events(t)
        self.assertEqual(status, "unknown 0x3a at 0x4")
        self.assertEqual([e[1] for e in ev], ["tempo"])

    def test_loop_forever_is_clean(self):
        t = bytes([0, op("loop_start"), 0, op("key_on_key"), 60, 10, op("jump")])
        ev, status = sebdump.track_events(t)
        self.assertEqual(status, "loop")

    def test_bytes_after_end_and_truncated(self):
        self.assertEqual(sebdump.track_events(bytes([0, op("end"), 0, 0]))[1], "trailing 2 bytes after end")
        self.assertEqual(sebdump.track_events(bytes([0, op("key_on")]))[1], "truncated at 0x1")
        self.assertEqual(sebdump.track_events(bytes([0, op("key_on_key"), 60]))[1], "no end")

    def test_track_runs_on_into_the_next(self):
        """A track without its own end reads on into the next track's bytes (the driver only uses the length to find
        the next track's start, EXE)."""
        t0 = bytes([0, op("key_on_key"), 60, 2, op("key_off_prev")])
        t1 = bytes([3, op("end")])
        raw = sound([t0, t1])
        h = sebdump.header(raw)
        ev, status = sebdump.track_events(raw[h["body"]:], limit=len(t0))
        self.assertEqual(status, "runs on 2 bytes past its length")
        self.assertEqual([(e[0], e[1]) for e in ev], [(0, "key_on_key"), (2, "key_off_prev"), (5, "end")])
        self.assertEqual(sebdump.track_events(raw[h["body"] + len(t0):], limit=len(t1))[1], "end")

    def test_scan_counts_run_on_tracks_separately(self):
        t0 = bytes([0, op("key_on_key"), 60, 2, op("key_off_prev")])
        seb = ps2fix.make_seb([sound([t0, bytes([3, op("end")])])])
        r = sebdump.scan_bank(seb, "w")
        self.assertEqual(r["not_clean"], {})
        self.assertEqual(r["runs_on"], {"0": ["track 0: runs on 2 bytes past its length"]})


    def test_return_check_ends_outside_a_call(self):
        self.assertEqual(sebdump.track_events(bytes([0, op("return_check")]))[1], "end")

    def test_jump_without_loop_start(self):
        t = bytes([0, op("key_on_key"), 60, 4, op("jump")])
        self.assertEqual(sebdump.track_events(t)[1], "jump without loop_start")

    def test_fifth_loop_start_ends_the_track(self):
        """the loop stack holds 4 (EXE); a 5th push ends the track"""
        t = bytes([0, op("loop_start")] * 5 + [0, op("key_on_key"), 60, 1, op("end")])
        ev, status = sebdump.track_events(t)
        self.assertEqual(status, "fifth loop_start ends the track")
        self.assertEqual([e[1] for e in ev], ["loop_start"] * 5)
        t = bytes([0, op("loop_start"), 0, op("loop_end"), 2] * 5 + [0, op("end")])
        self.assertEqual(sebdump.track_events(t)[1], "end")


class ScanTests(unittest.TestCase):
    def test_zero_length_track_is_dropped(self):
        t1 = bytes([0, op("key_on_key"), 60, 1, op("end")])
        seb = ps2fix.make_seb([sound([b"", t1])])
        r = sebdump.scan_bank(seb, "w")
        self.assertEqual((r["not_clean"], r["runs_on"]), ({}, {}))
        self.assertEqual(r["hist"]["key_on_key"], 1)

    def test_header_error_is_not_clean(self):
        bad = bytes([2, 0, 0, 0, 0, 9, 0])      # two tracks, the second length missing
        r = sebdump.scan_bank(ps2fix.make_seb([bad]), "w")
        self.assertEqual(list(r["not_clean"]), ["0"])
        self.assertTrue(r["not_clean"]["0"][0].startswith("header: "))

    def test_scan_bank_histogram_and_problems(self):
        good = sound([bytes([0, op("program_slot"), 3, 10, 0, op("key_on_key"), 60, 3, op("end")])])
        bad = sound([bytes([0, op("tempo"), 120, 0, 0x3b, 0])])
        seb = ps2fix.make_seb([good, None, bad], bank=7)
        r = sebdump.scan_bank(seb, "se/se007.seb", ids=None)
        self.assertEqual(r["sounds"], 2)
        self.assertEqual(r["hist"]["program_slot"], 1)
        self.assertEqual(r["hist"]["tempo"], 1)
        self.assertEqual(r["slots"], {"3": 1})
        self.assertEqual(r["unknown"], {"2": "track 0: unknown 0x3b at 0x4"})
        self.assertEqual(r["not_clean"], {"2": ["track 0: unknown 0x3b at 0x4"]})

    def test_scan_cli_on_synthetic_extract(self):
        with tempfile.TemporaryDirectory() as d:
            kh2 = os.path.join(d, "kh2")
            os.makedirs(os.path.join(kh2, "kh2_first", "original", "se"))
            seb = ps2fix.make_seb([sound([bytes([0, op("key_on_key"), 60, 1, op("end")])])], bank=7)
            with open(os.path.join(kh2, "kh2_first", "original", "se", "se007.seb"), "wb") as f:
                f.write(seb)
            banks = {"se/se007.win32.scd": {"kind": "se", "proven": True, "max_id": 1, "excluded_ids": [],
                                            "seb": {"file": "se/se007.seb"}},
                     "se/se008.win32.scd": {"kind": "se", "proven": False},
                     "voice/us/battle/x.win32.scd": {"kind": "voice", "proven": True}}
            with open(os.path.join(kh2, "ps2_banks.json"), "w") as f:
                json.dump(banks, f)
            out = os.path.join(d, "out")
            rc = sebdump.main(["--kh2", kh2, "--out", out])
            self.assertEqual(rc, 0)
            with open(os.path.join(out, "sebdump.json")) as f:
                rep = json.load(f)
            self.assertEqual(rep["total"]["unknown_sounds"], 0)
            self.assertEqual(rep["total"]["hist"]["key_on_key"], 1)
            self.assertEqual(list(rep["banks"]), ["se/se007.win32.scd"])


if __name__ == "__main__":
    unittest.main()
