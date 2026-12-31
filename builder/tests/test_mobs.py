"""Heartless and Nobodies in the build (plan 2026-12-26-heartless-nobodies.md, T3): their rows, the lists those feed, their tables and bake step, PC and disc.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_mobs.py
Made-up files and numbers. What stands in builder/boss/mobs.py is DATA from the user's files (obj/M_EX020, M_EX990, M_EX010, M_EX420), names and small numbers only.
"""
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_boss_axel as chained  # noqa: E402
import test_boss_roster as second  # noqa: E402
import test_boss_roxas as made  # noqa: E402   (it sets the paths up)
import test_gmod_ppp as fx  # noqa: E402
from boss import bossbake, mobs, roster  # noqa: E402
from gmod import bosscap, bossdata, compile as gcompile, ppp  # noqa: E402
from hd import roster as hd  # noqa: E402

FOUR = ("shadow", "dusk", "soldier", "neoshadow")
EIGHT = ("largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer")   # plan 2026-12-28-more-enemies.md
PLAYED = {"hookbat": (11,), "dancer": (4, 5)}   # trails that the recorder did not get right, all PPP 241: the swung bat's in Bat Cry, the Dancer's in her spins 206 and 207
ALL = FOUR + EIGHT
KIT = os.path.join(made.BUILDER, "sorabuild", "kit")
LUA = os.path.join(made.REPO, "addon", "kh2sora", "lua", "kh2sora", "core")
BODY = ["ai.bdx", "model.bin", "skel.txt", "motion.bin", "pose.bin"]
# a made-up kind: Sora's half at 252, whose Keyblade (entry 2 of the inner file) has a window; nothing a boss has beside that
ONE = second.ONE._replace(voice="none", mission=None, sheets={"story": 1}, loops=[], keep=[7, 21])
CHAIN = ONE._replace(blade={252: 2, 254: 2}, capture_roots=(254,))


def text(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


def kind(test, row=ONE, caps=(252,)):
    """`made` is a Heartless with that row for as long as the test runs"""
    for p in (mock.patch.dict(roster.BOSSES, made=row), mock.patch.object(roster, "MOBS", roster.MOBS + ("made",)), mock.patch.dict(mobs.CAPTURES, made=tuple(caps))):
        p.start()
        test.addCleanup(p.stop)


class Rows(unittest.TestCase):
    def test_the_kinds(self):
        self.assertEqual(roster.MOBS, ALL)
        self.assertEqual(tuple(roster.BOSSES)[3:15], ALL, "behind the three bosses they came after, before the four that came later: the pictures of their effects keep their numbers")
        self.assertEqual({n: roster.BOSSES[n].obj for n in EIGHT}, {"largebody": "M_EX050", "hookbat": "M_EX520", "knocker": "M_EX780", "thruster": "M_EX660", "knight": "M_EX760",
                         "creeper": "M_EX880", "samurai": "M_EX910", "dancer": "M_EX930"})
        for n in EIGHT:
            self.assertEqual((roster.BOSSES[n].fx, roster.BOSSES[n].pkg), (roster.BOSSES[n].obj.lower().replace("_", ""), "kh2_fifth"))
        self.assertEqual({n: (roster.BOSSES[n].obj, roster.BOSSES[n].fx) for n in FOUR}, {"shadow": ("M_EX020", "mex020"), "dusk": ("M_EX990", "mex990"),
                         "soldier": ("M_EX010", "mex010"), "neoshadow": ("M_EX420", "mex420")})
        for n in ALL:
            r = roster.BOSSES[n]
            self.assertEqual((r.set2, r.hook, r.hands, r.ally_ids, r.fx_hands, r.mission, r.start, r.voice, r.tail_late, r.played), (None, None, {}, {}, {}, None, None, "none", {}, PLAYED.get(n, ())), n)
            self.assertTrue(roster.is_mob(n))
        self.assertFalse(any(map(roster.is_mob, ("roxas", "axel", "sephiroth", "nobody"))))
        self.assertEqual([len(roster.BOSSES[n].keep) for n in ALL], [3, 18, 11, 12, 17, 12, 13, 8, 19, 9, 18, 18], "DATA PAX: every element of the file")

    def test_their_sheets_are_the_games(self):
        """core/mobgen.lua refuses a gen table without the kind's sheet"""
        lua = text(LUA, "mobrows.lua")
        self.assertEqual(tuple(re.findall(r'"(\w+)"', re.search(r"MobRows\.LIST = \{([^}]*)\}", lua).group(1))), ALL)
        for n in ALL:
            self.assertEqual(roster.BOSSES[n].sheets, {"story": int(re.search(r"\t%s = \{ label[^\n]* sheet = (\d+)" % n, lua).group(1))}, n)

    def test_their_loops_end_without_a_loop_end(self):
        """no script of theirs calls effect_loop_end (DATA, fxrec/loopend.py): a tail asked for would cost the whole file on the PC (recordall.py). Neoshadow's two
        loops fade when the motion changes (DATA PAX flags 0x40). The Knight's and the Samurai's scripts do call it"""
        self.assertEqual({n: roster.BOSSES[n].loops for n in ALL if roster.BOSSES[n].loops}, {"knight": [17], "samurai": [17]})

    def test_nobody_offers_them_as_a_boss(self):
        self.assertEqual(roster.names(), ("roxas", "axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene"))
        for f in ("bossgen.lua", "bosspage.lua"):
            self.assertEqual([n for n in ALL if re.search(r"\b%s\b" % n, text(LUA, f))], [], f)
        ps = text(made.REPO, "tools", "Build-KH2.ps1")
        rows = {k: re.findall(r"'([^']+)'", v) for k, v in re.findall(r"^\$(Bosses|Mobs)\s*=\s*@\(([^)]*)\)", ps, re.M)}
        self.assertEqual((rows["Bosses"], rows["Mobs"]), (list(roster.names()), list(ALL)))

    def test_files(self):
        self.assertEqual(roster.outputs("dusk"), ["dusk.json"] + BODY)
        self.assertEqual([roster.extras(n) for n in FOUR], [[], ["capture_pose.bin"], ["capture_pose.bin", "capture_motion.bin"], ["capture_pose.bin", "capture_motion.bin"]])
        both = ["capture_pose.bin", "capture_motion.bin"]
        self.assertEqual({n: roster.extras(n) for n in EIGHT}, dict(largebody=both, hookbat=both, knocker=[], thruster=both, knight=both[:1], creeper=[], samurai=both[:1], dancer=both))
        r = subprocess.run([sys.executable, "-I", "-B", os.path.join(made.BUILDER, "boss", "roster.py"), "--files", "neoshadow"], capture_output=True, text=True)
        self.assertEqual(r.stdout.splitlines(), ["neoshadow.json"] + BODY, r.stderr)

    def test_no_fight_hangs_on_a_command(self):
        """Axel cannot be beaten without his captures; a Soldier can: his Keyblade windows and ways are an extra"""
        self.assertTrue(roster.BOSSES["soldier"].blade and roster.BOSSES["soldier"].capture_roots)
        self.assertEqual([roster.chain(roster.BOSSES[n]) for n in ALL + ("axel", "roxas", "sephiroth")], [False] * 12 + [True, False, True])


class Lists(unittest.TestCase):
    """every file a build needs of them is in the lists, PC and disc the same ones"""
    pc = json.loads(text(KIT, "kh2_files.json"))
    ps2 = json.loads(text(KIT, "kh2_files_ps2.json"))
    BANK = {"shadow": 201, "dusk": 214, "soldier": 200, "neoshadow": 236, "largebody": 202, "hookbat": 205, "knocker": 288, "thruster": 252, "knight": 282,
            "creeper": 255, "samurai": 268, "dancer": 269}

    own = json.loads(text(made.BUILDER, "boss", "kh2_bosses.json"))["files"]

    def test_both_name_the_same_files(self):
        pc, ps2 = {r[0] for r in self.pc["files"] + self.own}, {r[0]: r[1] for r in self.ps2["files"]}
        for n in ALL:
            r = roster.BOSSES[n]
            for e in ("mdlx", "mset", "a.us"):
                p = "%s/original/obj/%s.%s" % (r.pkg, r.obj, e)
                self.assertIn(p, pc)
                self.assertEqual(ps2.get(p), "KH2/obj/%s.%s" % (r.obj, e.replace("a.us", "a.fm")))
            self.assertIn("kh2_sixth/original/se/se%d.win32.scd" % self.BANK[n], pc)

    def test_the_lists_are_whole(self):
        d = self.pc
        self.assertEqual((d["bytes"], sum(d["packages"].values()), d["files"]), (sum(r[1] for r in d["files"]), len(d["files"]), sorted(d["files"])))
        self.assertEqual(self.ps2["files"], sorted(self.ps2["files"]))
        for rows, at in ((d["files"], 2), (self.ps2["files"], 3)):
            self.assertEqual(len({r[0] for r in rows}), len(rows))
            self.assertTrue(all(re.fullmatch("[0-9a-f]{64}", r[at]) and r[at - 1] > 0 for r in rows))

    def test_effect_pictures(self):
        """the PC recorder wants every one of them (phf2write.py "HD asset missing")"""
        got = [len([1 for r in self.own if "/remastered/obj/%s.a.us/" % roster.BOSSES[n].obj in r[0]]) for n in ALL]
        self.assertEqual(got, [1, 4, 1, 8, 10, 4, 4, 2, 5, 4, 13, 4])

    def test_sharper_pictures(self):
        want = {r[0] for r in json.loads(text(made.BUILDER, "hd", "kh2_hd.json"))["files"]}
        self.assertEqual([len(hd.files("boss_" + n)) for n in ALL], [1, 1, 4, 2, 3, 1, 3, 2, 2, 1, 2, 2])
        for n in ALL:
            row = hd.WHO["boss_" + n]
            self.assertEqual((row.pkg, row.obj, row.face), (roster.BOSSES[n].pkg, roster.BOSSES[n].obj, None))
            self.assertLessEqual(set(hd.files("boss_" + n)), want)

    def test_sounds(self):
        import mine_sounds
        self.assertEqual({n: mine_sounds.SE_BANK.get(roster.BOSSES[n].obj) for n in ALL}, self.BANK)
        self.assertEqual(mine_sounds.bank_gaps(), [])
        self.assertEqual(mine_sounds.blade_cues(), [11, 14], "the hits of Cyclone and Wind Dance (cues 4 and 9) are Sora's own swings' too: nothing to bring. Full Swing's, Aero Blade's and Rapid Blow's are not")
        self.assertEqual([n for n in ALL if "se/se%d.win32.scd" % self.BANK[n] not in mine_sounds.TRACK_BANKS], [], "nearly every sound of theirs has a random pitch")
        for n in ALL:
            b, f = self.ps2["banks"]["se/se%d.win32.scd" % self.BANK[n]], {"file": "obj/%s.a.us" % roster.BOSSES[n].obj, "ps2": "KH2/obj/%s.a.fm" % roster.BOSSES[n].obj}
            self.assertEqual((b["kind"], b["where"], b["proven"], b["count"] == b["pc_count"], b["excluded_ids"]), ("se", "a.fm type 31", True, True, [40, 41, 43] if n == "knight" else []), n)   # (those three: nothing of the Knight's names them)
            self.assertEqual((b["seb"], b["wd"]), (dict(f, bar_type=31), dict(f, bar_type=32)))

    def test_the_effect_recorder(self):
        rec = second.fresh_fxrec()
        k = rec.keep_json()
        for n in ALL:
            r = roster.BOSSES[n]
            self.assertEqual((k["elements"][r.fx], r.fx in k["optional"]), (r.keep, True), n)
            self.assertIn("obj/%s.a.us %s\n" % (r.obj, r.fx), rec.record_list())
            self.assertRegex("obj/%s.a.us" % r.obj, rec.ONLY)
        self.assertEqual({t: v for t, v in k["tails"].items() if t.startswith("mex")}, {"mex760.17": [60], "mex910.17": [60]}, "only what a script ends")
        self.assertEqual(rec.GAPS, [])


class Tables(unittest.TestCase):
    """bossbake.py and gmod/bossdata.py for a made-up kind"""
    N = 20

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.kh2, self.bake, self.out = (os.path.join(self.tmp.name, n) for n in ("kh2", "bake", "addon"))
        second.made_kh2(self.kh2)
        kind(self, CHAIN, (252, 254))
        self.obj = lambda pk, n: os.path.join(self.kh2, pk, "original", "obj", n)
        half = lambda **k: made.anb(self.N / 2, self.N / 2, **k)   # noqa: E731   (30 a second: N GFR)
        sora = dict(ranges=[(10, 0, 5, [1822, 6])], frames=[(8, 1, [393, 17]), (14, 0, [7])])
        two = lambda w=(), f=(): made.bar([(17, "0010", half(**sora)), (17, "0012", b""), (17, "0011", half(ranges=w, frames=f))])   # noqa: E731
        self.put("kh2_fifth", "B_MADE.mset", made.mset({0: made.anb(30, 30)}, n=256, nested={252: two([(10, 4, 8, [2033, 4])], [(8, 3, [500, 40])]), 254: two()}))
        self.put("kh2_first", "W_EX010.mdlx", made.bar([(4, "mdl", b"x" * 32), (23, "col", made.col_entry(chained.BLADE_COLS))]))
        self.col([(0, 2, 0, 1, 4, 0, 0, 5, 20, 50), (0, 2, 3, 2, 0, 0, 0, 0, 30, 30)])
        made.fake_bake(self.bake, self.kh2)

    def put(self, pk, name, b):
        os.makedirs(os.path.dirname(self.obj(pk, name)), exist_ok=True)
        with open(self.obj(pk, name), "wb") as f:
            f.write(b)

    def col(self, hurt):
        """his collision rows: Roxas' made-up attack rows and these being-hit ones"""
        rows = [r for r in made.COLS if r[1] != bossbake.HURT_TYPE] + hurt
        self.put("kh2_fifth", "B_MADE.mdlx", made.bar([(4, "mdl", b"x" * 32), (3, "ai", made.build_script()[0]), (23, "col", made.col_entry(rows))]))

    def tables(self, captures=True):
        bdx, t = bossbake.build(roster.BOSSES["made"], self.kh2, "kh2_fifth")
        d = self.d = os.path.join(self.bake, "out", "boss", "made")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "ai.bdx"), "wb") as f:
            f.write(bdx)
        with open(os.path.join(d, "made.json"), "w", encoding="utf-8") as f:
            json.dump(t, f)
        z = (0.0, 0.0, 0.0)
        if captures:
            made.write_pose(os.path.join(d, "capture_pose.bin"), {s: [[z] * 5 + [(1.0, 100.0, 10.0 * g)] + [z] * 9 for g in range(self.N + 1)] for s in (252, 254)}, nb=15)
            chained.skrm(os.path.join(d, "capture_motion.bin"), {254: [(0, 0, 40 * g, 0) for g in range(self.N + 1)], 252: [(0, 0, 0, 0)] * (self.N + 1)})
        return t

    def gen(self):
        said = []
        return bossdata.table(self.bake, "made", log=said.append), said

    def test_no_mission_no_voice(self):
        t = self.tables()
        self.assertEqual((t["finish"], "start" in t, t["snd"]["voice"], t["keyblades"], t["ally"]), ([], False, "none", {}, {}))
        g, said = self.gen()
        self.assertEqual((g["v"], g["finish"], list(g["sheets"]), bool(g["ai"]), bool(g["fx"]["el"])), (1, [], ["story"], True, True), "what core/mobgen.lua wants")
        self.assertEqual([ln for ln in said if "WARNING" in ln], [], "he never had a scene: nothing is missing")

    def test_an_ellipsoid_says_how_high_it_is(self):
        """DATA M_EX990.mdlx: four of Dusk's eight being-hit rows (EXE takes r and h of every row, EXE tests them)"""
        self.tables()
        g, _ = self.gen()
        self.assertEqual(g["hurt"], [{"bone": "b001", "r": 20, "arg": 0, "shape": 0, "h": 50}, {"bone": "b002", "r": 30, "arg": 0}], "a ball's row as it always was")

    def test_another_shape_is_refused(self):
        self.col([(0, 2, 1, 1, 4, 0, 0, 5, 20, 50)])
        self.tables()
        with self.assertRaisesRegex(ValueError, "being-hit row: shape 1"):
            self.gen()

    GUARDS = [(7, 13, 3, 1, -9, 0, 0, 0, 95, 95, 2033), (5, 13, 0, 2, 0, 0, 0, 0, 90, 60, 1822), (4, 13, 3, 2, 0, 0, 0, 0, 9, 9, 1822)]

    def test_guards(self):
        """type 13 rows (DATA M_EX050.mdlx: the Large Body's belly). Group 7 is on from the start (the table's word at +4), 5 by a motion's range 4, 4 never (the Creeper's five)"""
        rows = [r for r in made.COLS if r[1] != bossbake.HURT_TYPE] + [(0, 2, 3, 2, 0, 0, 0, 0, 30, 30)] + self.GUARDS
        table = bytearray(made.col_entry([r[:10] for r in rows]))
        for k, r in enumerate(rows):
            if len(r) > 10:
                struct.pack_into("<h", table, 0x42 + 20 * k, r[10])
        struct.pack_into("<I", table, 4, 0x81)
        self.put("kh2_fifth", "B_MADE.mdlx", made.bar([(4, "mdl", b"x" * 32), (3, "ai", made.build_script()[0]), (23, "col", bytes(table))]))
        self.put("kh2_fifth", "B_MADE.mset", made.mset({0: made.anb(30, 30), 1: made.anb(10, 10, ranges=[(4, 0, -1, [5])])}, n=256, nested={}))
        with mock.patch.dict(roster.BOSSES, made=ONE):
            t = self.tables(captures=False)
            self.assertEqual((t["groups0"], [r[0] for r in t["guards"]]), (0x81, [7, 5]))
            self.assertLessEqual({2033, 1822}, set(t["atkp_ids"]))
            p = os.path.join(self.bake, "params", "atkp.json")
            with open(p, encoding="utf-8") as f:
                a = json.load(f)
            for r in a["rows"]:
                r[a["cols"].index("ReflectRange")], r[a["cols"].index("ReflectAngle")] = 70, 3
            with open(p, "w", encoding="utf-8") as f:
                json.dump(a, f)
            made.write_pose(os.path.join(self.d, "pose.bin"), {0: [[(0.0, 100.0, float(g)), (1.0, 100.0, float(g)), (0.0, 0.0, 0.0)] for g in range(61)]}, nb=3)
            g, _said = self.gen()
        self.assertEqual(g["guards"], [
            {"bone": "b001", "x": -9, "y": 0, "z": 0, "r": 95, "h": 95, "group": 7, "kind": 3, "atkp": 2033, "angle": 0},   # (no such row in the made-up table)
            {"bone": "b002", "x": 0, "y": 0, "z": 0, "r": 90, "h": 60, "group": 5, "kind": 0, "atkp": 1822, "angle": 70}])
        self.assertEqual((len(g["motions"][0]["guard"]), list(g["motions"][0]["guard"])[:3]), (61 * 6, [-8, 100, 0]))

    def test_a_blade_without_a_root(self):
        """the Armored Knight's Rising Sun (DATA M_EX760.mset 253): the Keyblade hits, Sora's root goes nowhere: no capture_motion.bin is made for it"""
        with mock.patch.dict(roster.BOSSES, made=CHAIN._replace(capture_roots=())):
            self.tables()
            os.remove(os.path.join(self.d, "capture_motion.bin"))
            g, said = self.gen()
        self.assertEqual([ln for ln in said if "WARNING" in ln], [])
        self.assertTrue([s for s, r in g["captures"].items() if r.get("blade")])
        self.assertEqual([s for s, r in g["captures"].items() if "root" in r], [])

    def test_a_half_for_another_body_is_refused(self):
        """DATA M_EX780.mset 252 to 254: "0200", the lion's"""
        inner = made.bar([(17, "0200", made.anb(30, 30)), (17, "0201", made.anb(30, 30))])
        self.put("kh2_fifth", "B_MADE.mset", made.mset({0: made.anb(30, 30)}, n=256, nested={252: inner}))
        with mock.patch.dict(roster.BOSSES, made=ONE), mock.patch.dict(mobs.CAPTURES, made=(252,)):
            with self.assertRaisesRegex(bossbake.BossError, "another body"):
                self.tables(captures=False)

    def test_no_guards_no_key(self):
        """the tables of the kinds before stay byte for byte"""
        t = self.tables()
        g, _said = self.gen()
        self.assertEqual(("guards" in t, "guards" in g, [m for m in g["motions"].values() if "guard" in m]), (False, False, []))

    def test_a_window_without_a_ball_is_none(self):
        """DATA the Creeper's 235: row 788 with part 0, which no row of its has"""
        rows, pose = {0: {"len": 4, "rg": [[10, 0, 2, [788, 0]]]}}, None
        bossdata._hits(rows, [[1, 6, 3, 0x4000, 0, 0, 0, 0, 5, 5]], pose, empty=True)
        self.assertNotIn("hits", rows[0])
        with self.assertRaisesRegex(ValueError, "no attack row"):
            bossdata._hits(rows, [[1, 6, 3, 0x4000, 0, 0, 0, 0, 5, 5]], pose)

    def test_a_capture_that_turns_him(self):
        """the Large Body's Full Swing (255) goes once round while the blade hits: its balls go round with him, + = to his left"""
        self.tables()
        z = (0.0, 0.0, 0.0)
        n = self.N
        made.write_pose(os.path.join(self.d, "capture_pose.bin"), {s: [[z] * 5 + [(0.0, 100.0, 50.0)] + [z] * 9 for _g in range(n + 1)] for s in (252, 254)}, nb=15)
        chained.skrm(os.path.join(self.d, "capture_motion.bin"), {252: [(0, 0, 7, 0 if g < 5 else 1.5707963) for g in range(n + 1)], 254: [(0, 0, 40 * g, 0) for g in range(n + 1)]})
        g, said = self.gen()
        self.assertEqual([ln for ln in said if "WARNING" in ln], [])
        tr = g["captures"][252]["blade"][0]["shapes"][0]["track"]
        a, b = tr[4], tr[5]
        self.assertAlmostEqual(a[2] - 7, b[0], 1, "what was ahead of him is at his left")
        self.assertAlmostEqual(-a[0], b[2] - 7, 1)
        self.assertEqual(a[1], b[1])

    def test_the_sounds_all_of_them_share(self):
        """an effect's own sound from the bank for everything (DATA M_EX050.a.us elements 0, 1, 2: 105 coming, 106 leaving, 110 beaten; the Nobodies' 111 to 113)"""
        real = bossbake.paxlife.elements
        def with_sounds(aus, **kw):
            el = real(aus, **kw)
            for i, n in zip(sorted(el), (105, 0, 202016)):
                el[i]["se"] = n
            return el
        with mock.patch.object(bossbake.paxlife, "elements", with_sounds):
            se = self.tables()["snd"]["se"]
        self.assertEqual([i for i in se if i < 1000 or i == 202016], [105], "its own bank comes whole")

    def test_only_the_halves_its_script_starts(self):
        """DATA the Large Body's 241 and 242: copies of 255 and 254 that nothing starts"""
        with mock.patch.dict(mobs.CAPTURES, made=(254,)), mock.patch.dict(roster.BOSSES, made=CHAIN._replace(blade={254: 2})):
            self.assertEqual(sorted(self.tables()["captures"]), [254])

    def test_a_command_inside_a_hold_is_known(self):
        """range 20 of a capture (DATA M_EX050.mset 253: Kickback)"""
        half = made.anb(self.N / 2, self.N / 2, ranges=[(20, 3, -1, [1822])])
        self.put("kh2_fifth", "B_MADE.mset", made.mset({0: made.anb(30, 30)}, n=256, nested={s: made.bar([(17, "0010", half), (17, "0012", b""), (17, "0011", half)]) for s in (252, 254)}))
        self.assertIn(1822, self.tables()["cmd_ids"])

    def test_the_numbers_of_his_captures(self):
        """Cyclone's and Wind Dance's attack rows stand in the Keyblade's half, a harmless one in Sora's own (DATA M_EX010.mset 252: row 406)"""
        t = self.tables()
        self.assertLessEqual({1822, 2033}, set(t["atkp_ids"]))
        self.assertEqual(t["snd"]["trig"]["made_cap252"]["rows"], [[0, "row", 7], [1, "se", 393017], [3, "se", 500040]], "the Keyblade's own sounds among Sora's")
        self.assertIn(500040, t["snd"]["se"])
        self.assertNotIn("blade_ft", t["captures"][252], "said once, in the sounds")

    def test_captures(self):
        self.tables()
        g, said = self.gen()
        c = g["captures"]
        self.assertEqual((c[254]["root"]["z"][self.N], [(w["atkp"], w["start"], w["stop"]) for w in c[252]["blade"]]), (800, [(2033, 4, 8)]))
        self.assertEqual([ln for ln in said if "WARNING" in ln], [])

    def test_captures_that_fail_cost_only_themselves(self):
        """a Soldier without them cannot be turned by Cyclone as KH2 does it; he is there all the same"""
        def spoil(f):
            with open(os.path.join(self.d, f), "wb") as h:
                h.write(b"broken")
        for how in ("none", "capture_pose.bin", "capture_motion.bin"):
            self.tables(captures=how != "none")
            if how != "none":
                spoil(how)
            elif os.path.isfile(os.path.join(self.d, "capture_pose.bin")):
                os.remove(os.path.join(self.d, "capture_pose.bin"))
            g, said = self.gen()
            self.assertEqual((sorted(g["captures"]), [k for c in g["captures"].values() for k in ("blade", "root") if k in c]), ([252, 254], []), how)
            warned = [ln for ln in said if "WARNING" in ln]
            self.assertEqual(len(warned), 1, (how, warned))
            self.assertRegex(warned[0], r"^WARNING enemy made: ")

    def test_one_kind_that_fails_costs_only_itself(self):
        self.tables()
        dirs = {n: os.path.join(self.bake, "out", "boss", n) for n in FOUR}
        for n, d in dirs.items():
            shutil.copytree(self.d, d)
            os.rename(os.path.join(d, "made.json"), os.path.join(d, n + ".json"))
            p = mock.patch.dict(roster.BOSSES, {n: roster.BOSSES[n]._replace(blade={}, capture_roots=())})
            p.start()
            self.addCleanup(p.stop)
        with open(os.path.join(dirs["dusk"], "ai.bdx"), "ab") as f:
            f.write(b"x")
        lines = []
        with mock.patch.object(gcompile, "log", lines.append):
            r = gcompile.write_bosses(type("A", (), {"bake": self.bake, "out": self.out})())
        self.assertEqual(r, dict(dict.fromkeys((*EIGHT, "saix", "xaldin", "xigbar", "larxene"), "none"), roxas="ok", axel="none", sephiroth="none", shadow="ok", dusk="failed", soldier="ok", neoshadow="ok", made="ok"))
        self.assertEqual([re.match(r"WARNING boss (\w+): ", ln).group(1) for ln in lines if "WARNING" in ln], ["dusk"])
        self.assertEqual(sorted(os.listdir(os.path.dirname(bossdata.gen_path(self.out, "x")))), sorted("boss_%s.lua" % n for n in r if r[n] == "ok"))


class BakeStep(unittest.TestCase):
    """bakes._boss for a kind: no bone 178, Sora's halves an extra"""

    def run_step(self, row, fail=None, caps=(252, 254)):
        """-> (sorabake's runs (verb, outputs, SORABAKE_*, more), the flattener's arguments, log lines)"""
        from steps import bakes
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        runs, flat, logs = [], [], []

        class Ctx:
            kh2, work = "KH2", "WORK"
            outp = staticmethod(lambda p: os.path.join(d, p))
            commit = staticmethod(os.replace)
            log = staticmethod(logs.append)

            @staticmethod
            def py(script, *a, env=None):
                if os.path.basename(script) == "flatten_summon_mset.py":
                    flat.append(a)
                if os.path.basename(script) == "bossbake.py":
                    with open(a[a.index("--json") + 1], "w", encoding="utf-8") as f:
                        json.dump({"motions": {"0": {}}, "captures": {str(s): {} for s in caps}}, f)
                    open(a[a.index("--bdx") + 1], "w").close()

        def tool(ctx, tool, verb, outs, env=None, extra=()):
            if fail and os.path.basename(outs[0]) == fail:
                raise SystemExit("sorabake failed")
            open(outs[0], "w").close()
            runs.append((verb, os.path.basename(outs[0]), dict(env or {}), list(extra)))
        with mock.patch.dict(roster.BOSSES, made=row), mock.patch.object(bakes, "run_tool", tool), mock.patch.object(bakes, "wd", lambda ctx, n: d + "/w/" + n):
            bakes._boss("made")(Ctx)
        self.left = sorted(os.listdir(os.path.join(d, "boss", "made")))
        return runs, flat, logs

    def test_steps(self):
        import sorabuild
        steps = sorabuild.load_steps({})
        for n in ALL:
            self.assertEqual((set(steps["mob_" + n].deps), steps["mob_" + n].outputs), ({"cs_build"}, ["boss/%s/%s" % (n, f) for f in roster.outputs(n)]))
            self.assertNotIn("boss_" + n, steps, "tools/Setup.ps1 says 'Data <name> ready' for those")
        self.assertIn("boss_roxas", steps)

    def test_a_kind_without_captures(self):
        """the Shadow: no line about them, and flatten_summon_mset.py is not asked (without a slot it takes 252 and 253)"""
        kind(self, ONE, ())
        runs, flat, logs = self.run_step(ONE, caps=())
        self.assertEqual(([r[1] for r in runs], flat, logs), (["motion.bin", "model.bin", "pose.bin", "skel.txt"], [], []))
        self.assertEqual([r[2].get("SORABAKE_KB_JOINT") for r in runs], ["0"] * 4, "sorabake hangs a weapon on bone 178: the Shadow has 74")

    def test_a_boss_is_baked_as_before(self):
        self.assertEqual([r for r in self.run_step(second.ONE)[0] if "SORABAKE_KB_JOINT" in r[2]], [])

    def test_halves_blade_and_roots(self):
        kind(self, CHAIN, (252, 254))
        runs, flat, logs = self.run_step(CHAIN)
        self.assertEqual(([r[1] for r in runs][4:], logs), (["capture_pose.bin", "capture_motion.bin"], []))
        self.assertEqual([[a for a in f if re.fullmatch(r"\d+(:\d+)?", a)] for f in flat], [["252", "254"], ["252:2", "254:2"]])
        self.assertNotIn("SORABAKE_KB_JOINT", runs[4][2], "Sora's own skeleton")

    def test_a_half_that_fails_costs_only_itself(self):
        kind(self, CHAIN, (252, 254))
        for f in ("capture_pose.bin", "capture_motion.bin"):
            runs, _flat, logs = self.run_step(CHAIN, fail=f)
            self.assertEqual([r[1] for r in runs][:4], ["motion.bin", "model.bin", "pose.bin", "skel.txt"])
            self.assertEqual((len(logs), self.left), (1, ["ai.bdx", "made.json", "model.bin", "motion.bin", "pose.bin", "skel.txt"]), logs)
            self.assertRegex(logs[0], r"^WARNING enemy made: ")


class BuildScript(unittest.TestCase):
    ps = text(made.REPO, "tools", "Build-KH2.ps1")

    def test_they_go_the_bosses_way(self):
        self.assertEqual(len(re.findall(r"foreach \(\$b in \$Bosses \+ \$Mobs\)", self.ps)), 1)
        self.assertIn('"$(if ($Mobs -contains $b) { \'mob\' } else { \'boss\' })_$b"', self.ps)
        self.assertRegex(self.ps, r"WARNING enemy \$\{b\}: ")

    def test_it_can_be_read(self):
        cmd = "$e = $null; $null = [Management.Automation.Language.Parser]::ParseFile('%s', [ref]$null, [ref]$e); $e.Count" % os.path.join(made.REPO, "tools", "Build-KH2.ps1")
        r = subprocess.run(["powershell", "-NoProfile", "-Command", cmd], capture_output=True, text=True)
        self.assertEqual(r.stdout.strip(), "0", r.stderr)


class Capture(unittest.TestCase):
    def test_sequence_names(self):   # the server's: core/bosscmd.lua BossCmd.hold_seq
        self.assertEqual({bosscap.seq_name(n, s) for n in FOUR for s in mobs.CAPTURES[n]}, {"dusk_cap241", "dusk_cap242", "soldier_cap252", "soldier_cap253", "neoshadow_cap252"})
        self.assertEqual({n: mobs.CAPTURES[n] for n in EIGHT}, dict(largebody=(252, 253, 254, 255, 256), hookbat=(252,), knocker=(), thruster=(252, 253), knight=(252, 253, 254),
                         creeper=(), samurai=(252, 253), dancer=(252,)))
        for n in ALL:
            self.assertEqual(tuple(roster.BOSSES[n].blade), mobs.CAPTURES[n], "each with the Keyblade's own half")
            self.assertLessEqual(set(roster.BOSSES[n].capture_roots), set(mobs.CAPTURES[n]))


class Effects(unittest.TestCase):
    """gmod/ppp.py"""

    def fountain(self, size, after, second=None):
        """a fountain's file whose keys are `size` long, the first with `after` as the next one's time and picture"""
        k = bytearray(0xDC)
        struct.pack_into("<Iih", k, 0, 0, 0, 1)
        struct.pack_into("<4H", k, 0x1C, 1, 1, 1, 4)
        struct.pack_into("<2f", k, 0x4C, 1, 1)
        k = bytes(k[:size])
        g = fx.sprite(place=(0, 0, 0))
        g["commands"][-1] = (201, [k, struct.pack("<Ii", *after) + k[8:]], (0x80, 0x60, 0x90))
        return ppp.Pax(fx.one([g])).effect(21).programs[0].commands[-1]

    def test_a_short_key_reads_on(self):
        """the Shadow's fountains (DATA M_EX020.a.us, the only file with keys of 0xD4 bytes) end before the two numbers at +0xD4 and +0xD8. KH2 takes the key where it
        stands in the file and reads on (EXE): the next key's time and picture there, behind the last key the end mark and what follows"""
        c = self.fountain(0xD4, (0x2000, 5))
        self.assertEqual((c.size, [t for t, _k in c.keys]), (0xD4, [0, 0x2000]))
        self.assertEqual(struct.unpack_from("<2I", c.keys[0][1], 0xD4), (0x2000, 5))
        self.assertEqual(struct.unpack_from("<I", c.keys[1][1], 0xD4), (0xFFFFF000,))
        self.assertEqual([len(k) for _t, k in c.keys], [0xDC, 0xDC])

    def test_a_long_key_is_as_before(self):
        self.assertEqual([len(k) for _t, k in self.fountain(0xDC, (0x2000, 0)).keys], [0xDC, 0xDC])

    def test_a_file_that_ends_there(self):
        """nothing behind it: zeros (ours; no file of KH2's is so)"""
        raw = bytes(0x20)
        self.assertEqual(ppp.key_at(raw, 0x10, 0x10, 0x18), bytes(0x18))

    def test_short_keys_play(self):
        k = bytearray(0xD4)
        struct.pack_into("<Iih", k, 0, 0, 0, 1)
        struct.pack_into("<4H", k, 0x1C, 1, 1, 1, 4)
        struct.pack_into("<2f", k, 0x4C, 1, 1)
        g = fx.sprite(place=(0, 0, 0))
        g["commands"][-1] = (201, [bytes(k)], (0x80, 0x60, 0x90))
        self.assertTrue(any(f for f in ppp.play(fx.one([g]), 21)))

    def noturn(self, command, place):
        g = fx.sprite(place=place)
        g["commands"][4] = (114, [fx.only(0)], (0x70, 0))
        if command == 137:
            g["commands"][-1] = (137, [struct.pack("<Ii4B4x", 0, 3, 2, 0, 0, 0)], (0x60, 0))
        d = dict(place=(100, 0, 0), turn=(0, 0, 1.5707963), scale=(1, 3, 1))
        return ppp.play(fx.one([g], models=[fx.model(3, [(-4, -4, 0), (4, -4, 0), (-4, 4, 0), (4, 4, 2)])], scale=(2, 2, 2), element=d), 21)[0][0]

    def test_a_place_along_the_cameras_axes(self):
        """command 114 (EXE): a particle's own place x its owner's size, added to where the owner is for the camera; his turn does not count.
        Neoshadow's element 5 (Wind Dance) has such ones"""
        for command, corner in ((142, (2, 6, 0)), (137, (8, 24, 4))):
            _s, here = self.noturn(command, (0, 0, 0))
            _s, there = self.noturn(command, (1, 5, 2))
            self.assertEqual([round(x, 3) for x in here[5][:6]], [100, 0, 0, *corner], command)
            self.assertEqual([round(x, 3) for x in there[5][:6]], [100, 0, 0, corner[0] + 2, corner[1] + 30, corner[2] + 4], command)
            self.assertEqual(here[5][6:], there[5][6:])


if __name__ == "__main__":
    unittest.main()
