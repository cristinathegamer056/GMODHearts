"""Data Axel in the build (Data Axel plan Task 4): his row, his files' lists, the attack rows on his object, the groups on by default, the blade
Sora throws in his reaction commands and Sora's path up the wall.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_boss_axel.py
Made-up files only. The real checks run with GMODSORA_BAKE = a Build-KH2 output that has out/boss/axel; GMODSORA_BAKE_PS2 = a second one (the PS2
disc's) adds the comparison. Their numbers are DATA (B_EX110_LV99, 00battle.bin; <scratch>/files.md).
"""
import importlib
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_boss_roxas as made  # noqa: E402   (it sets the paths up)
import test_boss_roster as second  # noqa: E402
from boss import bossbake, roster  # noqa: E402
from gmod import bossdata, combatdata, compile as gcompile  # noqa: E402

KIT = os.path.join(made.BUILDER, "sorabuild", "kit")


def read_json(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return json.load(f)


class Files(unittest.TestCase):
    """every file of his that the later tasks need is in the lists (names, sizes, sha256)"""
    OBJ = "kh2_fifth/original/obj/B_EX110_LV99."
    MISSION, ROOM = "kh2_fifth/original/msn/us/TT20_MS603_RE.bar", "kh2_fifth/original/map/tt20.map"

    def test_pc(self):
        d = read_json(KIT, "kh2_files.json")
        have = {r[0] for r in read_json(made.BUILDER, "boss", "kh2_bosses.json")["files"]}
        self.assertEqual(({self.OBJ + e for e in ("mdlx", "mset", "a.us")} | {self.MISSION}) - have, set())
        self.assertEqual({"kh2_sixth/original/se/se262.win32.scd", "kh2_sixth/original/voice/us/battle/n_axel_re.win32.scd"} - have, set())
        hd = lambda e: {r for r in have if r.startswith("kh2_fifth/remastered/obj/B_EX110_LV99.%s/" % e)}   # noqa: E731
        self.assertEqual((len(hd("mdlx")), len(hd("a.us"))), (6, 21))
        self.assertEqual((d["bytes"], sum(d["packages"].values())), (sum(r[1] for r in d["files"]), len(d["files"])))
        self.assertEqual(d["files"], sorted(d["files"]))

    def test_disc(self):
        d = read_json(KIT, "kh2_files_ps2.json")
        have = {r[0]: r[1] for r in d["files"]}
        self.assertEqual([have.get(self.OBJ + e) for e in ("mdlx", "mset", "a.us")], ["KH2/obj/B_EX110_LV99." + e for e in ("mdlx", "mset", "a.fm")])
        self.assertEqual(have.get(self.MISSION), "000tt/msn/jp/TT20_MS603_RE.bar")

    def test_disc_sound_banks(self):
        d, afm = read_json(KIT, "kh2_files_ps2.json")["banks"], {"file": "obj/B_EX110_LV99.a.us", "ps2": "KH2/obj/B_EX110_LV99.a.fm"}
        se, vo = d.get("se/se262.win32.scd"), d.get("voice/us/battle/n_axel_re.win32.scd")
        self.assertTrue(se and vo, "no row")
        self.assertEqual((se["kind"], se["where"], se["proven"], se["count"] == se["pc_count"]), ("se", "a.fm type 31", True, True))
        self.assertEqual((se["seb"], se["wd"]), (dict(afm, bar_type=31), dict(afm, bar_type=32)))
        self.assertEqual((vo["kind"], vo["where"], vo["proven"], vo["count"] == vo["pc_count"]), ("voice", "a.fm type 34", True, True))
        self.assertEqual(vo["vsb"], dict(afm, bar_type=34))

    def test_his_room(self):
        """beside the glass platform's, in the lists that cost only an arena when a file is missing"""
        pc = {r[0]: r for r in read_json(made.BUILDER, "arena", "kh2_glass.json")["files"]}
        ps2 = {r[0]: r for r in read_json(made.BUILDER, "arena", "ps2_glass.json")["files"]}
        self.assertEqual(sorted(r for r in pc if "/tt20.map" in r), sorted([self.ROOM] + ["kh2_fifth/remastered/map/tt20.map/-%d.dds" % i for i in range(47)]))
        self.assertEqual(ps2.get(self.ROOM, [None, None])[1], "000tt/map/jp/tt20.map")


class Row(unittest.TestCase):
    def test_his_row(self):
        self.assertEqual(roster.names()[:2], ("roxas", "axel"))
        r = roster.BOSSES["axel"]
        self.assertEqual((r.obj, r.pkg, r.set2, r.hook, r.hands, r.ally_ids, r.fx_hands), ("B_EX110_LV99", "kh2_fifth", None, None, {}, {}, {}))
        self.assertEqual((r.sheets, r.voice, r.mission, r.fx), ({"data": 245}, "n_axel_re", "msn/us/TT20_MS603_RE.bar", "bex110"))
        self.assertEqual((r.blade, r.capture_roots), ({252: 7, 254: 7, 255: 7}, (252, 254, 255)))
        self.assertEqual(r.start, "re_13", "DATA: the same event name in both missions")
        self.assertEqual((len(r.keep), {55, 56} & set(r.keep), r.tail_late), (66, set(), {}), "all of his file but what is for Roxas' body")
        self.assertEqual(r.played, (23, 24, 25), "the trails whose ages a recording loses")
        self.assertLessEqual(set(r.loops), set(r.keep))
        self.assertEqual((roster.BOSSES["roxas"].blade, roster.BOSSES["roxas"].capture_roots), ({}, ()))

    def test_what_he_cannot_do_without(self):
        """without the thrown blade and Sora's path up the wall nobody could put the fire out: they are no extras of his"""
        self.assertEqual(roster.outputs("axel"), ["axel.json"] + second.BODY + ["capture_pose.bin", "capture_motion.bin"])
        self.assertEqual(roster.extras("axel"), [])
        self.assertNotIn("capture_motion.bin", roster.outputs("roxas") + roster.extras("roxas"))


class Bank(unittest.TestCase):
    def test_the_bank_of_a_pc_file(self):
        """the PC's .a.us has only a stub in the sound bank's place: "ORIGIN", the number at +0xC. Roxas' has it at +8 too, Axel's has 0 there (DATA)"""
        stub = lambda a, b: made.bar([(31, "se26", b"ORIGIN\0\0" + struct.pack("<HHHH", a, 0, b, 0) + b"se/obj/se262\0")])   # noqa: E731
        self.assertEqual([bossbake.seb_bank(stub(*x)) for x in ((0, 262), (393, 393))], [262, 393])
        self.assertEqual(bossbake.seb_bank(made.bar([(31, "se26", b"SeBlock\0" + struct.pack("<HHI", 262, 69, 6755))])), 262, "the disc's: the bank itself")
        self.assertIsNone(bossbake.seb_bank(made.bar([(18, "b_ex", b"x" * 32)])))


class ObjectRows(unittest.TestCase):
    """KH2's object frame is x left, y down, z back (EXE), a height counts up: Data Axel plan, correction 1"""

    def at(self, x, y, z, ph):
        rows = {1: {"len": 10, "rg": [[10, 2, 4, [1983, 8]]]}}
        bossdata._hits(rows, [[8, 6, 3, bossdata.ENTITY_BONE, x, y, z, ph, 150, 150]], None)
        return rows[1]["hits"][0]["shapes"][0]["at"]

    def test_up_and_ahead(self):
        self.assertEqual(self.at(0, -63, -228, 115), [0, 178, 228])
        self.assertEqual(self.at(666, -430, -150, 120), [666, 550, 150])

    def test_a_row_without_them_is_written_as_before(self):
        self.assertEqual(gcompile.bossdata.lua(self.at(0, 0, 0, 115)), "{0,115,0}")


def skrm(path, slots):
    """a motion.bin: {slot: [(x, y, z, yaw) per GFR]}"""
    at, dirs, body = 16 + 24 * len(slots), b"", b""
    for s, keys in sorted(slots.items()):
        dirs += struct.pack("<4H3IHH", s, len(keys) - 1, 0, 2, at + len(body), 0, 0, 0, 0)
        body += b"".join(struct.pack("<4f", *k) for k in keys)
    with open(path, "wb") as f:
        f.write(struct.pack("<4I", combatdata.SKRM_MAGIC, 1, len(slots), 0) + dirs + body)


# a made-up boss whose reaction commands work as his: slot 252's blade half (entry 2 of the inner file) has two windows, 254's has none
CHAIN = second.ONE._replace(blade={252: 2, 254: 2}, capture_roots=(254,))
BLADE_COLS = [(3, 6, 3, 2, -9, 0, 0, 0, 9, 9), (4, 6, 3, 2, 50, 0, 0, 0, 140, 140), (4, 0, 3, 2, 0, 0, 0, 0, 1, 1), (4, 6, 3, 2, -90, 0, 0, 5, 100, 100)]


class Chain(unittest.TestCase):
    N = 20

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.kh2, self.bake, self.out = (os.path.join(self.tmp.name, n) for n in ("kh2", "bake", "addon"))
        second.made_kh2(self.kh2)
        obj = lambda pk, n: os.path.join(self.kh2, pk, "original", "obj", n)   # noqa: E731
        half = lambda **k: made.anb(self.N / 2, self.N / 2, **k)   # noqa: E731   (30 a second: N GFR)
        two = lambda *w: made.bar([(17, "0000", b""), (17, "0010", half(frames=[(14, 0, [7])])), (17, "0011", half(ranges=w))])   # noqa: E731
        with open(obj("kh2_fifth", "B_MADE.mset"), "wb") as f:
            f.write(made.mset({0: made.anb(30, 30)}, n=256, nested={252: two((10, 4, 8, [2033, 4]), (10, 8, 12, [2034, 4]), (12, 4, 14, [])), 254: two()}))
        with open(self.dirs(obj("kh2_first", "W_EX010.mdlx")), "wb") as f:
            f.write(made.bar([(4, "mdl", b"x" * 32), (23, "col", made.col_entry(BLADE_COLS))]))
        made.fake_bake(self.bake, self.kh2)
        p = mock.patch.dict(roster.BOSSES, made=CHAIN)
        p.start()
        self.addCleanup(p.stop)

    @staticmethod
    def dirs(p):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        return p

    def tables(self, row=CHAIN, groups=None):
        if groups is not None:
            p = os.path.join(self.kh2, "kh2_fifth", "original", "obj", "B_MADE.mdlx")
            with open(p, "wb") as f:
                f.write(made.bar([(4, "mdl", b"x" * 32), (3, "ai", made.build_script()[0]), (23, "col", made.col_entry(made.COLS + [made.REACT], on=groups))]))
        with mock.patch.dict(roster.BOSSES, made=row):
            bdx, t = bossbake.build(row, self.kh2, "kh2_fifth")
        d = self.d = os.path.join(self.bake, "out", "boss", "made")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "ai.bdx"), "wb") as f:
            f.write(bdx)
        with open(os.path.join(d, "made.json"), "w", encoding="utf-8") as f:
            json.dump(t, f)
        z = (0.0, 0.0, 0.0)   # 3 bones of the body, then the blade's 12: its bone 2 flies ahead, 10 cm a GFR
        made.write_pose(os.path.join(d, "capture_pose.bin"), {s: [[z] * 5 + [(1.0, 100.0, 10.0 * g)] + [z] * 9 for g in range(self.N + 1)] for s in (252, 254)}, nb=15)
        skrm(os.path.join(d, "capture_motion.bin"), {252: [(0, 3 * g, 0, 0) for g in range(self.N + 1)], 254: [(2 * g, g, g / 2, -g / 80) for g in range(self.N + 1)]})
        return t

    def test_both_windows_of_the_thrown_blade(self):
        t = self.tables()
        self.assertEqual((t["atkp_ids"], t["captures"][252]["ft"]), ([1839, 2033, 2034], [[14, 0, [7]]]), "Sora's half stays the one with his triggers")
        self.assertNotIn("blade", t["captures"][254])
        got = bossdata.table(self.bake, "made")["captures"]
        self.assertEqual([(w["start"], w["stop"], w["atkp"], w["group"]) for w in got[252]["blade"]], [(4, 8, 2033, 4), (8, 12, 2034, 4)])
        big, small = got[252]["blade"][0]["shapes"]
        self.assertEqual([(s["kind"], s["r"], s["h"]) for s in (big, small)], [(3, 140, 140), (3, 100, 100)], "part 4's attack rows, no other")
        self.assertEqual([sorted(w["shapes"][0]["track"]) for w in got[252]["blade"]], [[4, 5, 6, 7], [8, 9, 10, 11]], "a place for every GFR")
        self.assertEqual(big["track"][6], [51.0, 118.0, 60.0], "the blade's place and Sora's own way up (18)")
        self.assertEqual(small["track"][6], [-89.0, 123.0, 60.0], "its height on top")
        self.assertNotIn("blade", got[254])

    def test_the_half_of_a_keyblade_that_stays_in_his_hand(self):
        """roster `keyhalf` (Sephiroth's Block): what it stops, in his own frame (the server moves and turns him), its trail and its sounds; it is no blade that hits"""
        row = CHAIN._replace(blade={}, keyhalf={252: 2})
        t = self.tables(row)
        self.assertEqual((sorted(t["captures"][252]["key"]), t["atkp_ids"]), (["guard", "se", "trail"], [1839, 2033, 2034]))
        with mock.patch.dict(roster.BOSSES, made=row):
            got = bossdata.table(self.bake, "made")["captures"]
        self.assertNotIn("blade", got[252])
        self.assertNotIn("key", got[254])
        w = got[252]["key"]["guard"][0]
        self.assertEqual((w["start"], w["stop"], w["atkp"], w["shapes"][0]["r"], w["shapes"][0]["track"][6]), (4, 8, 2033, 140, [51.0, 100.0, 60.0]), "without his way up")
        with self.assertRaisesRegex(bossbake.BossError, "no Keyblade's half"):
            self.tables(row._replace(keyhalf={252: 5}))

    def test_a_row_his_script_hands_on(self):
        """his script writes the number into another thread's memory (B_EX110_LV99 L1543 -> L1670: 1989, the flat dive's trail of fire): no scan sees it"""
        self.assertEqual(roster.BOSSES["axel"].atkp, (1989,))
        self.assertEqual(self.tables(CHAIN._replace(atkp=(1989,)))["atkp_ids"], [1839, 1989, 2033, 2034])

    def test_nobody_asked(self):
        """as Roxas: a row without `blade` and `capture_roots` gets neither key, and needs no file for it"""
        self.tables(second.ONE)
        os.remove(os.path.join(self.d, "capture_motion.bin"))
        with mock.patch.dict(roster.BOSSES, made=second.ONE):
            t = bossdata.table(self.bake, "made")
        self.assertEqual([k for c in t["captures"].values() for k in c if k in ("blade", "root")], [])
        self.assertEqual(sorted(t["atkp"]), [1839])

    def test_the_way_up_the_wall(self):
        self.tables()
        got = bossdata.table(self.bake, "made")["captures"]
        self.assertEqual({k: (len(v), v[0], v[self.N]) for k, v in got[254]["root"].items()}, {"x": (21, 0, 40), "y": (21, 0, 20), "z": (21, 0, 10), "yaw": (21, 0, -0.25)})
        self.assertNotIn("root", got[252], "only the slots his row names")

    def test_groups_on_by_default(self):
        for on, want in ((2097155, 2097155), (1, None)):
            self.tables(groups=on)
            self.assertEqual(bossdata.build(self.bake, self.out, "made", log=lambda s: None), "ok")
            with open(bossdata.gen_path(self.out, "made"), encoding="ascii") as f:
                src = f.read()
            self.assertEqual("groups0=%d" % (want or 0) in src, want is not None, on)
            self.assertEqual("groups0" in src, want is not None, on)

    def test_a_build_nobody_could_win(self):
        """the blade or the way up is not there: no such boss, one line; the other one is built"""
        def spoil(f):
            self.tables()
            p = os.path.join(self.d, f)
            os.remove(p)
        for f in ("capture_pose.bin", "capture_motion.bin"):
            spoil(f)
            lines = []
            with mock.patch.object(gcompile, "log", lines.append):
                r = gcompile.write_bosses(type("A", (), {"bake": self.bake, "out": self.out})())
            self.assertEqual((r["roxas"], r["made"]), ("ok", "failed"), f)
            warned = [ln for ln in lines if "WARNING" in ln]
            self.assertEqual(len(warned), 1, warned)
            self.assertRegex(warned[0], r"^WARNING boss made: .*" + f)

    def test_a_blade_that_hits_nobody(self):
        """no window in any blade half (another version of his file): the chain could never start, so there is no such boss"""
        t = self.tables()
        for c in t["captures"].values():
            c.pop("blade", None)
        with open(os.path.join(self.d, "made.json"), "w", encoding="utf-8") as f:
            json.dump(t, f)
        with self.assertRaisesRegex(ValueError, "no blade.* window"):
            bossdata.table(self.bake, "made")

    def test_a_way_that_is_not_there(self):
        """a slot of his row (`capture_roots`) that the bake has no root for, or that is no capture of his"""
        self.tables()
        skrm(os.path.join(self.d, "capture_motion.bin"), {252: [(0, 0, 0, 0)] * (self.N + 1)})
        with self.assertRaisesRegex(ValueError, r"captures \[254\]: no root"):
            bossdata.table(self.bake, "made")
        self.tables()
        with mock.patch.dict(roster.BOSSES, made=CHAIN._replace(capture_roots=(253, 254))), self.assertRaisesRegex(ValueError, r"captures \[253\]: no root"):
            bossdata.table(self.bake, "made")

    def test_a_blade_half_that_is_not_there(self):
        with self.assertRaisesRegex(bossbake.BossError, "capture entry 252 .*no blade"):
            self.tables(CHAIN._replace(blade={252: 3}))

    def test_a_turn_in_the_throw(self):
        """his own 252 does not turn him, Xaldin's 253 does: the blade's place goes round with him (+ = to his left)"""
        self.tables()
        skrm(os.path.join(self.d, "capture_motion.bin"), {s: [(0, 0, 0, math.pi / 2 if g == 6 else 0) for g in range(self.N + 1)] for s in (252, 254)})
        tr = bossdata.table(self.bake, "made")["captures"][252]["blade"][0]["shapes"][0]["track"]
        self.assertEqual((tr[5], tr[6]), ([51.0, 100.0, 50.0], [60.0, 100.0, -51.0]), "ahead of him is now to his left")


class BakeStep(unittest.TestCase):
    """bakes._boss: the blade's half on the Keyblade's bones, the roots of Sora's halves"""

    def run_step(self, row, fail=None):
        from steps import bakes
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        runs, pys, logs = [], [], []

        class Ctx:
            kh2, work = "KH2", "WORK"
            outp = staticmethod(lambda p: os.path.join(d, p))
            commit = staticmethod(os.replace)
            log = staticmethod(logs.append)

            @staticmethod
            def py(script, *a, env=None):
                pys.append((os.path.basename(script),) + a)
                if os.path.basename(script) == "bossbake.py":
                    with open(a[a.index("--json") + 1], "w", encoding="utf-8") as f:
                        json.dump({"motions": {"0": {}}, "captures": {"252": {}, "254": {}}}, f)
                    open(a[a.index("--bdx") + 1], "w").close()

        def tool(ctx, tool, verb, outs, env=None, extra=()):
            if fail and os.path.basename(outs[0]) == fail:
                raise SystemExit("sorabake failed")
            runs.append((verb, [os.path.relpath(o, d).replace(os.sep, "/") for o in outs], dict(env or {}), list(extra)))
        with mock.patch.dict(roster.BOSSES, made=row), mock.patch.object(bakes, "run_tool", tool), mock.patch.object(bakes, "wd", lambda ctx, n: d + "/w/" + n):
            bakes._boss("made")(Ctx)
        return runs, [p for p in pys if p[0] == "flatten_summon_mset.py"], logs, d.replace(os.sep, "/")

    def test_the_blade_and_the_roots(self):
        runs, flat, logs, d = self.run_step(CHAIN)
        w = d + "/w/boss_made"
        self.assertEqual([tuple(x.replace(os.sep, "/") for x in f[1:]) for f in flat], [
            ("KH2/kh2_fifth/original/obj/B_MADE.mset", w + "/capture.mset", "252", "254"),
            ("KH2/kh2_fifth/original/obj/B_MADE.mset", w + "/capture_blade.mset", "--into", "KH2/kh2_sixth/original/obj/W_EX010.mset", "252:2", "254:2")])
        pose = next(r for r in runs if r[1] == ["boss/made/capture_pose.bin"])
        root = next(r for r in runs if r[1][0] == "boss/made/capture_motion.bin")
        self.assertEqual((pose[0], pose[3], pose[2]["SORABAKE_KB_MSET"].replace(os.sep, "/")), ("pose", ["252", "254"], w + "/capture_blade.mset"))
        self.assertEqual((root[0], root[2]["SORABAKE_MSET"].replace(os.sep, "/")), ("bake", w + "/capture.mset"))
        self.assertEqual([ln for ln in logs if "WARNING" in ln], [])

    def test_as_before_without_them(self):
        runs, flat, _logs, _d = self.run_step(second.ONE)
        self.assertEqual(len(flat), 1)
        self.assertEqual([r for r in runs if "SORABAKE_KB_MSET" in r[2] or "capture_motion" in r[1][0]], [])

    def test_a_failure_is_the_bosss(self):
        for f in ("capture_pose.bin", "capture_motion.bin"):
            with self.assertRaises(SystemExit):
                self.run_step(CHAIN, fail=f)
        self.assertEqual(len([ln for ln in self.run_step(second.ONE, fail="capture_pose.bin")[2] if "WARNING" in ln]), 1)

    def test_into_another_file(self):
        """flatten_summon_mset.py --into: a copy of that file with only the named slots changed"""
        inner = lambda a, b: made.bar([(17, "0000", b""), (17, "0010", a), (17, "0011", b)])   # noqa: E731
        with tempfile.TemporaryDirectory() as t:
            p = lambda n: os.path.join(t, n)   # noqa: E731
            sora, blade, own, idle = (made.anb(n, n) for n in (30, 31, 32, 33))
            for n, b in (("boss", made.mset({0: own}, nested={2: inner(sora, blade)})), ("kb", made.mset({0: idle, 3: own}))):
                with open(p(n), "wb") as f:
                    f.write(b)
            tool = os.path.join(made.BUILDER, "sorabuild", "bakes", "flatten_summon_mset.py")
            r = subprocess.run([sys.executable, "-I", "-B", tool, p("boss"), p("out"), "--into", p("kb"), "2:2"], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            with open(p("out"), "rb") as f:
                got = [e[2] for e in bossbake.kh2bin.bar(f.read())]
        self.assertEqual([len(got), got[0] == idle, got[1], got[2] == blade, got[3] == own], [4, True, b"", True, True])


# ---------------------------------------------------------------- the real files (opt-in)
def baked(bake):
    return bool(bake) and os.path.isfile(os.path.join(bake, "out", "boss", "axel", "axel.json"))


@unittest.skipUnless(baked(made.BAKE), "no Axel in this bake (GMODSORA_BAKE with out/boss/axel)")
class RealAxel(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.said = []
        cls.t = bossdata.table(made.BAKE, "axel", log=cls.said.append)

    def test_nothing_is_left_out(self):
        self.assertEqual(self.said, [])
        self.assertEqual((self.t["atkp_missing"], self.t["cmd_missing"]), ([], []))

    def test_motions(self):
        self.assertEqual((len(self.t["motions"]), self.t["motion_sets"]), (40, {}))
        self.assertEqual({s: c["len"] for s, c in self.t["captures"].items()}, {252: 74, 254: 200, 255: 180})
        self.assertEqual(self.t["missing_slots"], [44, 45], "as Roxas: his appear routine's other ways to appear, that no motion set has")

    def test_numbers(self):
        s = self.t["sheets"]
        self.assertEqual((list(s), s["data"]["id"], s["data"]["level"], s["data"]["elem"]), (["data"], 245, 99, [100, 0, 100, 50, 50, 100, 100]))
        self.assertEqual(-(-s["data"]["hp"][0] * self.t["lv"][99][0] // 100), 3400, "rounded up, as core/bossfight.lua")
        self.assertEqual((self.t["groups0"], self.t["sounds"]["seb"], self.t["sounds"]["voice"]["bank"], sorted(self.t["cams"])), (2097155, 262, "n_axel_re", ["00", "10"]))
        self.assertEqual((len(self.t["finish"]), bool(self.t["gameover"])), (2, True))
        s = self.t["start"]
        self.assertEqual((s["len"], s["ease"], s["home"], s["smear"]), (300, False, 282, 280))
        self.assertEqual(s["fades"], [[g + d, n, k] for g in (78, 200, 242) for d, n, k in ((0, 2, 0), (2, 6, 5))])

    def test_reaction_rows_as_in_his_file(self):
        rows = {}
        for r in self.t["reactions"]:
            rows.setdefault(r["cmd"], []).append(r)
        self.assertEqual({c: len(r) for c, r in rows.items()}, {444: 10, 490: 1, 443: 1})
        self.assertEqual((rows[490][0]["r"], rows[490][0]["group"], rows[443][0]["group"]), (2800, 20, 21))
        self.assertEqual([rows[443][0][k] for k in ("x", "y", "z", "ph", "r")], [666, -430, -150, 120, 500], "raw: the Lua turns them")
        self.assertEqual((sorted(self.t["cmd"]), self.t["cmd"][443]["require"]), ([443, 444, 490], 490))
        self.assertTrue(all(self.t["cmd"][c]["flags"] for c in (443, 444, 490)))

    def test_attack_rows(self):
        self.assertLessEqual({493, 1982, 1983, 1984, 1985, 1986, 1987, 1988, 1989, 1990, 1991, 1993, 2033, 2034}, set(self.t["atkp"]))
        a = self.t["atkp"]
        self.assertEqual([(a[i]["interval"], sorted(a[i]["subs"])) for i in (2033, 2034)], [(4, [0]), (0, [0])])

    def test_the_wheel_is_in_front_of_him(self):
        at = [s["at"] for r in self.t["motions"].values() for w in r.get("hits", []) if w["atkp"] == 1983 for s in w["shapes"]]
        self.assertTrue(at)
        self.assertEqual({tuple(p) for p in at}, {(0, 178, 228)})

    def test_the_thrown_blade(self):
        a, b = self.t["captures"][252]["blade"]
        self.assertEqual([(w["start"], w["stop"], w["atkp"], w["group"]) for w in (a, b)], [(47, 60, 2033, 4), (60, 73, 2034, 4)])
        for w in (a, b):
            self.assertEqual([s["r"] for s in w["shapes"]], [140, 100])
            self.assertEqual([sorted(s["track"]) for s in w["shapes"]], [list(range(w["start"], w["stop"]))] * 2)
        ahead = lambda w, f: max(s["track"][f][2] for s in w["shapes"])   # noqa: E731
        self.assertLess(ahead(a, 47), 100, "it leaves his hand")
        self.assertGreater(ahead(a, 59), 600, "and is farthest away when the second window opens")
        self.assertLess(ahead(b, 72), 100, "back in his hand")
        self.assertEqual([s for s, c in self.t["captures"].items() if "blade" in c], [252])

    def test_the_way_up_the_wall(self):
        r = self.t["captures"][254]["root"]
        self.assertEqual([len(r[k]) for k in ("x", "y", "z", "yaw")], [201] * 4)
        for k, want in zip("xyz", (214, 174, 62)):
            self.assertAlmostEqual(r[k][107], want, delta=1)
        self.assertEqual([s for s, c in self.t["captures"].items() if "root" in c], [252, 254, 255])
        up, back = self.t["captures"][252]["root"], self.t["captures"][255]["root"]   # 9b: his leap; 2.8 m from Axel at the end
        self.assertEqual((round(max(up["y"])), up["x"][-1], up["z"][-1], round(back["z"][-1]), back["y"][-1]), (62, 0, 0, -280, 0))

    def test_his_effects_as_in_his_file(self):
        """DATA B_EX110_LV99.a.us: the row's loops = the DPD flags; what his capture 254 starts on Sora's bones; what his hits show"""
        r, el = roster.BOSSES["axel"], self.t["fx"]["el"]
        self.assertEqual((sorted(el), sorted(i for i, e in el.items() if e["loop"])), (list(range(68)), r.loops))
        ft = {s: [f[2][0] for f in c["ft"] if f[0] == 1] for s, c in self.t["captures"].items()}
        self.assertEqual(ft, {252: [], 254: [66, 67], 255: []})
        from gmod import fxdata
        hit = lambda low: fxdata.boss_hits(made.BAKE + ".work/kh2", "axel", None, low)   # noqa: E731
        self.assertEqual((hit(1), hit(4)), ({1: 3, 2: 5, 3: 46}, {}))
        self.assertEqual((hit(0x400), hit(0x800)), ({2: 6, 3: 6, 4: 6}, {4: 51}), "on the struck body: the player's, any other's")
        self.assertLessEqual({3, 5, 6, 46, 51} | set(ft[254]) | set(self.t["fx"]["ids"]), set(r.keep))

    @unittest.skipUnless(baked(made.BAKE_PS2), "no second bake (GMODSORA_BAKE_PS2)")
    def test_his_effects_played_as_recorded(self):
        """what our player makes of the disc's file is what the PC exe drew, every element, every frame (tools/ppp_compare.py), but for the row's `played`:
        trails whose ages the recording lost (23, nearly all) or guessed wrong as well (24, 25). The PC build does not use those three recordings"""
        rec, tools = os.path.join(made.BAKE, "fx", "kh2_fx.bin"), os.path.join(made.REPO, "tools")
        if not os.path.isfile(rec) or not os.path.isfile(os.path.join(tools, "ppp_compare.py")):
            self.skipTest("no PC recording, or the public copy (no tools/ppp_compare.py)")
        with mock.patch.object(sys, "path", [tools] + sys.path):
            ppp_compare = importlib.import_module("ppp_compare")   # (not in the public copy)
        ppp_compare.start(rec, os.path.join(made.BAKE_PS2 + ".work", "kh2"))
        r, odd = roster.BOSSES["axel"], {}
        names = [n for n in ppp_compare.G["rec"].effects if n.startswith("bex110.")]
        self.assertEqual(sorted(names), sorted(["bex110.%d" % i for i in r.keep] + ["bex110.%d~60" % i for i in r.loops]))
        import numpy
        with numpy.errstate(all="ignore"):
            for n in names:
                ident, _, tail = n[7:].partition("~")
                _n, verdict, d = ppp_compare.one((n, "obj/%s.a.us" % r.obj, int(ident), int(tail) if tail else None, 0))
                if verdict != "PASS":
                    odd[n] = (verdict, d.get("field"))
        self.assertEqual(odd, {"bex110.23": ("AGES", "ages"), "bex110.24": ("DIFF", "age"), "bex110.25": ("DIFF", "age")})
        self.assertEqual({int(n[7:]) for n in odd}, set(r.played))

    @unittest.skipUnless(baked(made.BAKE_PS2), "no second bake (GMODSORA_BAKE_PS2)")
    def test_the_trails_stay_behind(self):
        """in the packs of both builds (<bake>/../addon) the same corners of the same trails stay behind, and by as much"""
        from gmod import fxpack
        got = []
        for bake in (made.BAKE, made.BAKE_PS2):
            p = os.path.join(os.path.dirname(os.path.abspath(bake)), "addon", "data_static", "kh2sora", "fx", "bex110.dat")
            if not os.path.isfile(p):
                self.skipTest("no addon beside the bake")
            pack = fxpack.read_pack(p)
            got.append({i: [[(b[2], [v[11] if len(v) > 11 else 0 for v in b[3]]) for b in f] for f in fxpack.decode_element(pack["bex110.%d" % i])["frames"]]
                        for i in roster.BOSSES["axel"].played})
        for i, frames in got[1].items():
            self.assertGreater(sum(a > 0 for f in frames for _fl, ages in f for a in ages), 20000, i)
            self.assertEqual(got[0][i], frames, i)

    @unittest.skipUnless(baked(made.BAKE_PS2), "no second bake (GMODSORA_BAKE_PS2)")
    def test_the_disc_is_the_same(self):
        disc, pc = bossdata.table(made.BAKE_PS2, "axel", log=lambda s: None), dict(self.t)
        for t in (disc, pc):   # where a loop's tail was counted: the PC's recording, or our player
            t["fx"] = dict(t["fx"], el={i: {k: v for k, v in e.items() if k != "tail_src"} for i, e in t["fx"]["el"].items()})
        self.assertEqual(disc, pc)


if __name__ == "__main__":
    unittest.main()
