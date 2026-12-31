import json, os, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "builder"))
sys.path.insert(0, HERE)
import ps2fix
from ps2 import seb, wd, vsb, bankmap, mklist


class VsbTests(unittest.TestCase):
    def test_vsb_clips(self):
        clips = [ps2fix.make_vag(b"\1" * 32), ps2fix.make_vag(b"\2" * 48, 11025), None, ps2fix.make_vag(b"\3" * 16)]
        v = vsb.Vsb(ps2fix.make_vsb(clips))
        self.assertEqual(v.count, 4)
        self.assertIsNone(v.clip(2))
        self.assertEqual(v.clip(3), clips[3])
        self.assertEqual(v.clip(1), clips[1])
        self.assertEqual(v.rate(1), 11025)
        self.assertEqual(v.rate(0), 22050)
        self.assertIsNone(v.rate(2))
        self.assertEqual(v.present(), [True, True, False, True])

    def test_vsb_bad_magic(self):
        with self.assertRaises(ValueError):
            vsb.Vsb(b"IopVoicX" + bytes(8))

    def test_vsb_clip_past_end(self):
        d = bytearray(ps2fix.make_vsb([ps2fix.make_vag(b"\1" * 32)]))
        d[0x14:0x18] = (10_000).to_bytes(4, "little")
        with self.assertRaises(ValueError):
            vsb.Vsb(bytes(d))


class SebTests(unittest.TestCase):
    def test_seb_count_and_raw(self):
        s = [b"\x01\x07\x00abc", b"\x02\x07\x00defgh", b"\x01\x07\x00i"]
        b = seb.SebBank(ps2fix.make_seb(s, bank=7))
        self.assertEqual((b.bank, b.count), (7, 3))
        for i in range(3):
            self.assertTrue(b.has(i))
            self.assertEqual(b.raw(i), s[i])
        self.assertEqual(b.wd_id, 7)
        self.assertEqual(b.sound_wd(1), 7)

    def test_seb_empty_slot(self):
        s = [b"\x01\x05\x00aa", None, b"\x01\x05\x00bbbb", None]
        b = seb.SebBank(ps2fix.make_seb(s, bank=5))
        self.assertEqual(b.count, 4)
        self.assertFalse(b.has(1))
        self.assertIsNone(b.raw(1))
        self.assertTrue(b.has(2))
        self.assertEqual(b.raw(2), s[2])
        self.assertFalse(b.has(3))
        self.assertFalse(b.has(4))
        self.assertFalse(b.has(-1))
        self.assertEqual(b.present(), [True, False, True, False])

    def test_seb_mixed_wd(self):
        b = seb.SebBank(ps2fix.make_seb([b"\x01\x05\x00a", b"\x01\x00\x00b"], bank=5))
        self.assertIsNone(b.wd_id)
        self.assertEqual(b.wd_ids(), {0, 5})

    def test_seb_bad(self):
        with self.assertRaises(ValueError):
            seb.SebBank(b"ORIGIN\0\0" + bytes(40))
        d = bytearray(ps2fix.make_seb([b"\x01\x05\x00a"]))
        d[16:20] = (500).to_bytes(4, "little")
        with self.assertRaises(ValueError):
            seb.SebBank(bytes(d))


class WdTests(unittest.TestCase):
    def test_wd_header(self):
        w = wd.Wd(ps2fix.make_wd(bank=628, n_instruments=2, n_regions=3, samples=b"\0" * 96))
        self.assertEqual((w.bank_id, w.n_instruments, w.n_regions, w.sample_size), (628, 2, 3, 96))
        self.assertEqual(w.instrument_offsets, [0x30, 0x50])

    def test_wd_bad(self):
        with self.assertRaises(ValueError):
            wd.Wd(b"XX" + bytes(40))


class BarTests(unittest.TestCase):
    def test_bar_entry_types(self):
        a, b, c = ps2fix.make_seb([b"\x01\x07\x00x"]), ps2fix.make_wd(), ps2fix.make_vsb([None])
        bar = ps2fix.make_bar([(4, b"mdl\0", b"M" * 20), (32, b"wave", b), (31, b"se00", a), (34, b"voic", c)])
        self.assertEqual(seb.bar_entry(bar, 31), a)
        self.assertEqual(seb.bar_entry(bar, 32), b)
        self.assertEqual(seb.bar_entry(bar, 34), c)
        self.assertIsNone(seb.bar_entry(bar, 33))
        with self.assertRaises(ValueError):
            seb.bar_entry(b"NOPE" + bytes(12), 31)


class ProveTests(unittest.TestCase):
    def test_equal_counts_used_present(self):
        r = bankmap.prove([True, False, True, True], [True, False, True, True], [0, 2])
        self.assertEqual((r["proven"], r["max_id"], r["missing"], r["pattern_diff"]), (True, 4, [], []))

    def test_used_id_empty_on_ps2(self):
        r = bankmap.prove([True, True, True], [True, False, True], [1])
        self.assertFalse(r["proven"])
        self.assertIsNone(r["max_id"])
        self.assertEqual(r["missing"], [1])

    def test_count_differs(self):
        r = bankmap.prove([True] * 5, [True] * 4, [0])
        self.assertFalse(r["proven"])

    def test_capped_bank(self):
        pc = [False] * 16 + [True] * 50
        ps2 = [False] * 16 + [True] * 12 + [False] * 4
        r = bankmap.prove(pc, ps2, [16, 20, 26], cap=32)
        self.assertEqual((r["proven"], r["max_id"]), (True, 32))
        self.assertEqual(r["pattern_diff"], [28, 29, 30, 31])
        self.assertFalse(bankmap.prove(pc, ps2, [16, 40], cap=32)["proven"])
        self.assertFalse(bankmap.prove(pc, ps2, [16], cap=30)["proven"])  # cap must equal the PS2 count


class ProveSupersetTests(unittest.TestCase):
    """project decision: PS2 with more ids than the PC is proven to the PC count, differing ids excluded"""
    def test_superset_proven_to_pc_count(self):
        pc = [True, False, True, True]
        ps2 = [True, False, True, True, True, False]
        r = bankmap.prove(pc, ps2, [0, 2, 3])
        self.assertEqual((r["proven"], r["max_id"], r["proven_to"], r["excluded_ids"]), (True, 4, 4, []))

    def test_superset_excluded_id(self):
        pc = [True, False, True, True]
        ps2 = [True, True, True, True, True]
        r = bankmap.prove(pc, ps2, [0, 2])
        self.assertEqual((r["proven"], r["max_id"], r["excluded_ids"], r["left_out"]), (True, 4, [1], []))

    def test_superset_used_excluded_is_left_out(self):
        pc = [True, True, True]
        ps2 = [True, False, True, True]
        r = bankmap.prove(pc, ps2, [0, 1])
        self.assertTrue(r["proven"])
        self.assertEqual((r["excluded_ids"], r["left_out"], r["missing"]), ([1], [1], []))

    def test_superset_used_id_past_pc_count(self):
        r = bankmap.prove([True, True], [True, True, True], [2])
        self.assertFalse(r["proven"])
        self.assertEqual(r["missing"], [2])
        self.assertIsNone(r["proven_to"])

    def test_equal_counts_no_proven_to(self):
        r = bankmap.prove([True, False], [True, True], [0])
        self.assertTrue(r["proven"])
        self.assertIsNone(r["proven_to"])


class ProveExcludedEveryBankTests(unittest.TestCase):
    """Task 5 review carry (Task 6): excluded_ids = every id below max_id whose slot pattern differs, in every case"""
    def test_equal_counts_excluded(self):
        r = bankmap.prove([True, False, True, True], [True, True, True, False], [0, 2])
        self.assertEqual((r["proven"], r["max_id"], r["excluded_ids"], r["left_out"]), (True, 4, [1, 3], []))

    def test_equal_counts_used_differing_id_still_blocks(self):
        r = bankmap.prove([True, True, True], [True, False, True], [1])
        self.assertEqual((r["proven"], r["missing"], r["excluded_ids"]), (False, [1], []))

    def test_capped_excluded(self):
        pc = [False] * 16 + [True] * 50
        ps2 = [False] * 16 + [True] * 12 + [False] * 4
        r = bankmap.prove(pc, ps2, [16, 20, 26], cap=32)
        self.assertEqual(r["excluded_ids"], [28, 29, 30, 31])


class WdProofTests(unittest.TestCase):
    """Task 5 review carry (Task 6): WD availability is part of the proof (fail closed)"""
    def test_wd_ok(self):
        self.assertEqual(bankmap.wd_proof({0: 1, 2: 1, 3: 0}, {0: 0, 1: 1}), [])

    def test_wd_missing(self):
        self.assertEqual(len(bankmap.wd_proof({0: 1, 2: 5}, {1: 1})), 1)

    def test_wd_wrong_bank_id(self):
        self.assertEqual(len(bankmap.wd_proof({0: 1}, {1: 2})), 1)

    def test_no_sounds_no_problem(self):
        self.assertEqual(bankmap.wd_proof({}, {}), [])

    def test_a_named_sound_without_a_wd_is_as_an_empty_slot(self):
        """se266 37 (DATA B_EX130_LV99.a.fm): the one sound of the bank that names another object's WD; only what NO_WD names is let off"""
        self.assertEqual(bankmap.NO_WD, {"se/se266.win32.scd": {37: 256}})
        wds = {36: 266, 37: 256, 38: 266}
        self.assertEqual(bankmap.no_wd("se/se266.win32.scd", wds, {266: 266}), [37])
        self.assertEqual(bankmap.no_wd("se/se322.win32.scd", wds, {266: 266}), [])
        self.assertEqual(bankmap.no_wd("se/se266.win32.scd", wds, {266: 266, 256: 256}), [], "it is there after all")
        self.assertEqual(bankmap.no_wd("se/se266.win32.scd", {37: 255}, {266: 266}), [], "another one than named here")


class SlotWdProofTests(unittest.TestCase):
    """project decision: wave0000.wd / wave0001.wd (driver slots 2 / 3, program_slot 0x21) are part of the bank proof"""
    def _snd(self, *events):
        return ps2fix.make_sound([ps2fix.seq(*events)], wd=7)

    def test_slots_needed_and_present(self):
        raws = {0: self._snd((0, "program_slot", 2, 1), (0, "end")), 1: self._snd((0, "program_slot", 3, 0), (0, "end")),
                2: self._snd((0, "program_slot", 2, 0), (0, "end")), 3: self._snd((0, "program", 0), (0, "end"))}
        need, probs = bankmap.slot_wd_proof(raws, {"se/wave0000.wd": 0, "se/wave0001.wd": 1})
        self.assertEqual(need, {"se/wave0000.wd": 2, "se/wave0001.wd": 1})
        self.assertEqual(probs, [])

    def test_no_slot_use_needs_nothing(self):
        self.assertEqual(bankmap.slot_wd_proof({0: self._snd((0, "program", 0), (0, "end"))}, {}), ({}, []))

    def test_slot_wd_missing_or_wrong(self):
        raws = {0: self._snd((0, "program_slot", 3, 0), (0, "end"))}
        self.assertEqual(len(bankmap.slot_wd_proof(raws, {})[1]), 1)
        self.assertEqual(len(bankmap.slot_wd_proof(raws, {"se/wave0001.wd": 4})[1]), 1)

    def test_unknown_slot_or_bad_sound(self):
        raws = {0: self._snd((0, "program_slot", 5, 0), (0, "end")), 1: ps2fix.make_sound([bytes([0, 0x01])], wd=7)}
        self.assertEqual(len(bankmap.slot_wd_proof(raws, {})[1]), 2)


class MergeTests(unittest.TestCase):
    def test_merge_banks(self):
        lst = {"files": [["kh2_x/original/obj/A.a.us", "KH2/obj/A.a.fm", 1, "aa"]], "sources": [], "banks": {}}
        bm = {"sources": [["kh2_x/original/se/se001.seb", "KH2/se/se001.seb", 2, "bb"],
                          ["kh2_x/original/obj/A.a.us", "KH2/obj/A.a.fm", 1, "aa"]],
              "banks": {"se/se001.win32.scd": {"kind": "se", "proven": True}}}
        out = mklist.merge_banks(lst, bm)
        self.assertEqual(out["sources"], [["kh2_x/original/se/se001.seb", "KH2/se/se001.seb", 2, "bb"]])
        self.assertEqual(out["banks"], bm["banks"])
        self.assertEqual(out["files"], lst["files"])

    def test_merge_conflict(self):
        lst = {"files": [["kh2_x/original/obj/A.a.us", "KH2/obj/A.a.fm", 1, "aa"]], "sources": [], "banks": {}}
        bm = {"sources": [["kh2_x/original/obj/A.a.us", "KH2/obj/A.a.fm", 1, "zz"]], "banks": {}}
        with self.assertRaises(SystemExit):
            mklist.merge_banks(lst, bm)

    def test_regenerate_keeps_banks(self):
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "list.json")
            old = {"files": [], "sources": [["kh2_x/original/se/se001.seb", "KH2/se/se001.seb", 2, "bb"]],
                   "banks": {"se/se001.win32.scd": {"kind": "se", "proven": True}}}
            with open(out, "w") as f:
                json.dump(old, f)
            new = {"files": [["kh2_x/original/obj/A.a.us", "KH2/obj/A.a.fm", 1, "aa"]], "sources": [], "banks": {}}
            got = mklist.keep_banks(new, out)
            self.assertEqual(got["sources"], old["sources"])
            self.assertEqual(got["banks"], old["banks"])
            self.assertEqual(got["files"], new["files"])
            self.assertEqual(mklist.keep_banks(new, os.path.join(d, "none.json")), new)


class ShippedListTests(unittest.TestCase):
    """builder/sorabuild/kit/kh2_files_ps2.json, the list the PS2 build unpacks from: Roxas' two sound banks (plan 5 Task 8)"""
    AFM = {"file": "obj/B_EX390.a.us", "ps2": "KH2/obj/B_EX390.a.fm"}

    @classmethod
    def setUpClass(cls):
        with open(os.path.join(ROOT, "builder", "sorabuild", "kit", "kh2_files_ps2.json"), encoding="utf-8") as f:
            cls.lst = json.load(f)

    def test_his_sound_bank(self):
        r = self.lst["banks"].get("se/se393.win32.scd")
        self.assertIsNotNone(r, "no row")
        self.assertEqual((r["kind"], r["where"], r["proven"]), ("se", "a.fm type 31", True))
        self.assertEqual((r["seb"], r["wd"]), (dict(self.AFM, bar_type=31), dict(self.AFM, bar_type=32)))
        self.assertEqual((r["pc_count"], r["count"], r["max_id"], r["ps2_present"], r["excluded_ids"]), (101, 101, 101, 71, [37, 51, 61, 62]), "71 on the disc, less the 4 the PC has no audio for: 67 as on the PC")

    def test_his_voice_bank(self):
        r = self.lst["banks"].get("voice/us/battle/n_roxas.win32.scd")
        self.assertIsNotNone(r, "no row")
        self.assertEqual((r["kind"], r["where"], r["proven"]), ("voice", "a.fm type 34", True))
        self.assertEqual(r["vsb"], dict(self.AFM, bar_type=34))
        self.assertEqual((r["count"] == r["pc_count"] == r["max_id"], r["ps2_present"], r["excluded_ids"]), (True, 22, []))

    def test_axels_banks_and_the_thrown_blades_cue(self):
        """Data Axel plan Task 19: both of his banks, with as many sounds as on the PC, and cue 14 (Burst Frontier's blade) in all 28 Keyblade banks"""
        afm = {"file": "obj/B_EX110_LV99.a.us", "ps2": "KH2/obj/B_EX110_LV99.a.fm"}
        se, vo = self.lst["banks"]["se/se262.win32.scd"], self.lst["banks"]["voice/us/battle/n_axel_re.win32.scd"]
        self.assertEqual((se["proven"], se["seb"], se["max_id"], se["used"], se["excluded_ids"]), (True, dict(afm, bar_type=31), 69, 43, [16]), "16: the PC has no audio for it")
        self.assertEqual((vo["proven"], vo["vsb"], vo["ps2_present"], vo["excluded_ids"]), (True, dict(afm, bar_type=34), 26, []))
        for b in range(500, 528):
            r = self.lst["banks"]["se/se%d.win32.scd" % b]
            self.assertTrue(r["proven"] and r["max_id"] > 14 and 14 not in r["excluded_ids"], b)

    def test_every_source_is_unpacked(self):
        """each bank's files are rows of the list (files or sources), so unpack.py brings them"""
        have = {x[1] for x in self.lst["files"] + self.lst["sources"]}
        for rel, r in self.lst["banks"].items():
            for src in [r[k] for k in ("seb", "wd", "vsb") if k in r] + r.get("slot_wd", []) + r.get("wd_more", []):
                self.assertIn(src["ps2"], have, rel)


if __name__ == "__main__":
    unittest.main()
