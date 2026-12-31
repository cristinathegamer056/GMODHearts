"""Data Saix, Xaldin, Xigbar and Larxene in the build (four members plan, B1): what of a script the scan takes for code, a motion file of another name than the
object's, objects of a boss's own (Saix's claymore), their rows and their files' lists, PC and disc.

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_boss_org4.py
Made-up scripts and files only. Real files: GMODSORA_ORG4_PC / GMODSORA_ORG4_PS2 = a folder with the player's own files in the PC layout
(kh2_<pkg>/original/..), as Build-KH2's work folder kh2; without them those checks skip. Their numbers are DATA (00battle.bin, the four .mdlx).
"""
import contextlib
import io
import json
import os
import re
import struct
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_boss_roxas as made  # noqa: E402   (it sets the paths up)
import test_boss_roster as second  # noqa: E402
from boss import bdxscan, bossbake, pickboss, roster  # noqa: E402
from gmod import bossdata  # noqa: E402
import mine_sounds  # noqa: E402

KIT = os.path.join(made.BUILDER, "sorabuild", "kit")
FOUR = ("saix", "xaldin", "xigbar", "larxene")


def scanned(build):
    """build(asm, base, name -> (set, id)) -> (what trigger 1 starts, bytes to put in: {place in the code: value of the push there}, anything) -> (code, that)"""
    calls = bdxscan.read_calls()
    _, base = made.script(None, {1: 0})
    a = made.Asm()
    main, fix, more = build(a, base, lambda n: bdxscan.by_name(calls, n))
    code = bytearray(a.code)
    for at, v in fix.items():
        struct.pack_into("<i", code, at + 2, v)   # a push: its word, then the number
    prog = bdxscan.load(made.script(None, {1: main})[0] + bytes(code))
    return bdxscan.reach(prog, calls), more


class HandedOn(unittest.TestCase):
    """what is only handed on is a function when it stands straight behind the end of another one and stores an argument first"""

    @staticmethod
    def hook(first):
        """as B_EX130_LV99's Jump: obj_hook(o, F, <what a helper returns>): the helper's call stands between the push of F and the call"""
        def build(a, base, by):
            main = base
            a.add(made.PUSH_D_SP(0))
            at = len(a.code)
            a.add(made.push(0), made.jal32(base + a.at() + 3, 4, 0))
            jal = len(a.code) - 6
            a.add(made.sysc(*by("trap_obj_hook")), made.RET)
            f = base + a.at()
            a.add(made.POP_SP(first), made.POP_SP(0), made.PUSH_D_SP(0), made.push(1839), made.push(-1), made.push(0), made.sysc(*by("trap_attack_new")), made.POP_SP(8), made.RET)
            h = base + a.at()
            a.add(made.POP_SP(0), made.PUSH_D_SP(0), made.RET)
            a.code = a.code[:jal] + made.jal32(base + jal // 2, 4, h) + a.code[jal + 6:]
            return main, {at: f}, f
        return scanned(build)

    def test_a_function_that_stores_its_second_argument_first(self):
        code, f = self.hook(4)
        self.assertIn(f, code.entries)
        self.assertEqual((sum(i[1] == "syscall" for i in code.values()), code.overlaps), (2, []), "its attack is seen")

    def test_and_one_that_stores_its_first(self):
        code, f = self.hook(0)
        self.assertIn(f, code.entries)

    @staticmethod
    def number(before):
        """as B_EX140_LV99's 16385: a number that is, by chance, a place in the script where the bytes read as `pop.sp 0`: the inside of a later instruction"""
        def build(a, base, by):
            at = len(a.code)
            a.add(made.push(0), made.POP_SP(4), made.push(0))
            other = len(a.code) - 6
            a.add(made.POP_SP(8), made.RET)
            f = base + a.at()   # handed on, found in the round after the number
            a.add(made.POP_SP(0))
            inside = base + a.at() + 1
            a.add(before, made.RET)
            return base, {at: inside, other: f}, (inside, f)
        return scanned(build)

    def test_a_number_in_the_middle_of_an_instruction_is_no_code(self):
        code, (inside, f) = self.number(made.w(0x0000, 0x0001, 0x0000))   # push 1: its 1, 0 = `pop.sp 0`
        self.assertIn(f, code)
        self.assertEqual((inside in code, inside in code.entries, code.overlaps), (False, False, []))


OWN = second.ONE._replace(mset="B_OWN")


class OwnMotionFile(unittest.TestCase):
    """an object whose motion file has another name (00objentry says which): B_EX160_LV99 moves by B_EX160.mset"""
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.kh2, self.bake, self.work = (os.path.join(t.name, n) for n in ("kh2", "bake", "work"))
        second.made_kh2(self.kh2)
        os.rename(self.obj("B_MADE.mset"), self.obj("B_OWN.mset"))

    def obj(self, n):
        return os.path.join(self.kh2, "kh2_fifth", "original", "obj", n)

    def cli(self, row, name="made"):
        said = io.StringIO()
        out = os.path.join(self.work, name + ".json")
        with mock.patch.dict(roster.BOSSES, made=row), contextlib.redirect_stdout(said):
            rc = bossbake.main(["--boss", name, "--kh2", self.kh2, "--json", out, "--bdx", out + ".bdx"])
        return rc, said.getvalue().splitlines(), out

    def test_without_one_it_is_the_objects_name(self):
        self.assertEqual((second.ONE.mset, roster.mset(second.ONE), roster.mset(OWN)), ((), "B_MADE", "B_OWN"))

    def test_his_tables(self):
        rc, said, out = self.cli(OWN)
        self.assertEqual(rc, 0, said)
        with open(out, encoding="utf-8") as f:
            t = json.load(f)
        self.assertEqual((t["obj"], sorted(t["motions"]), sorted(t["captures"])), ("B_MADE", ["0", "201", "5", "7"], ["252"]))

    def test_his_body(self):
        from steps import bakes
        os.makedirs(self.work)
        runs, bend, test = [], [], self

        class Ctx:
            kh2, work = self.kh2, self.work
            outp = staticmethod(lambda p: os.path.join(test.bake, "out", *p.split("/")))
            commit = staticmethod(os.replace)
            log = staticmethod(lambda m: test.fail(m))

            @staticmethod
            def py(script, *a, env=None):
                if os.path.basename(script) == "bossbake.py":
                    with contextlib.redirect_stdout(io.StringIO()):
                        test.assertEqual(bossbake.main(list(a)), 0)
                else:
                    bend.extend(x for x in a if str(x).endswith("B_OWN.mset") or str(x).endswith("B_MADE.mset"))
        with mock.patch.dict(roster.BOSSES, made=OWN), mock.patch.object(bakes, "wd", lambda c, n: self.work), \
                mock.patch.object(bakes, "run_tool", lambda c, tool, verb, outs, env=None, extra=(): runs.append((os.path.basename(outs[0]), env))):
            bakes._boss("made")(Ctx)
        own = {n: (os.path.basename(e["SORABAKE_MODEL"]), os.path.basename(e["SORABAKE_MSET"])) for n, e in runs if n in ("motion.bin", "pose.bin")}
        self.assertEqual(own, dict.fromkeys(("motion.bin", "pose.bin"), ("B_MADE.mdlx", "B_OWN.mset")))
        self.assertEqual({os.path.basename(x) for x in bend}, {"B_OWN.mset"}, "Sora's halves come out of it, and his constraints")

    def test_when_it_is_missing_only_he_is(self):
        os.remove(self.obj("B_OWN.mset"))
        rc, said, out = self.cli(OWN)
        self.assertEqual((rc, len(said), os.path.exists(out)), (1, 1, False))
        self.assertRegex(said[0], r"^boss made: KH2 file missing: obj/B_OWN\.mset")
        self.assertEqual(self.cli(OWN, "roxas")[0], 0)

    def test_a_modded_one_is_his(self):
        with mock.patch.dict(roster.BOSSES, made=OWN._replace(kin={"tool": "B_TOOL"})), mock.patch.dict(roster.KIN, B_TOOL=roster.Kin(77, "B_TOOLM")), \
                mock.patch.dict(pickboss.MORE, made=("se900.win32.scd", "MADE.bar")):
            got = [pickboss.whose("kh2_fifth/" + r) for r in ("original/obj/B_OWN.mset", "original/obj/B_MADE.mdlx", "original/obj/B_TOOL.a.us", "original/obj/B_TOOLM.mset",
                                                              "remastered/msn/us/MADE.bar/US_MADE_bar0.png", "original/obj/B_OWNX.mset")]
        self.assertEqual(got, ["made"] * 5 + [None])


class Kin(unittest.TestCase):
    """an object with a script of its own that a boss makes (Saix's claymore): its tables stand in his"""
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.kh2 = os.path.join(t.name, "kh2")
        second.made_kh2(self.kh2)
        obj = lambda n: os.path.join(self.kh2, "kh2_fifth", "original", "obj", n)   # noqa: E731
        for e in ("mdlx", "a.us"):
            with open(obj("B_MADE." + e), "rb") as a, open(obj("B_TOOL." + e), "wb") as b:
                b.write(a.read())
        half = made.bar([(17, "0010", made.anb(30, 30, frames=[(8, 13, [900, 61])]))])
        with open(obj("B_TOOLM.mset"), "wb") as f:
            f.write(made.mset({0: made.anb(20, 0), 206: made.anb(9, 9, ranges=[(10, 1, 4, [59, 4])], frames=[(8, 2, [900, 7])])}, n=256, nested={253: half}))
        for p in (mock.patch.dict(roster.BOSSES, made=second.ONE._replace(kin={"tool": "B_TOOL"})), mock.patch.dict(roster.KIN, B_TOOL=roster.Kin(77, "B_TOOLM"))):
            p.start()
            self.addCleanup(p.stop)

    def build(self):
        return bossbake.build(roster.BOSSES["made"], self.kh2, "kh2_fifth")[1]

    def test_its_tables(self):
        t = self.build()
        k = t["kin"]["tool"]
        self.assertEqual((list(t["kin"]), k["model"], k["id"]), (["tool"], "B_TOOL", 77))
        self.assertEqual((sorted(k["motions"]), sorted(k["captures"]), k["captures"][253]["name"]), ([0, 206], [253], "0010"))
        self.assertEqual((k["cols"], k["hurt"], k["reactions"], k["el"]), (t["cols"], t["hurt"], t["reactions"], t["fx"]["el"]), "the same made-up object")
        self.assertEqual((bytes.fromhex(k["ai"])[:4], k["script"]["atkp"]), (b"test", [1839]))
        self.assertEqual(sorted(t["captures"]), [252], "his own stay his own")

    def test_what_it_names_is_in_his_lists(self):
        t = self.build()
        self.assertEqual(t["atkp_ids"], [59, 1839])
        self.assertLessEqual({900007, 900061}, set(t["snd"]["se"]) & set(t["sounds"]["se"]))
        self.assertEqual({n: r["rows"] for n, r in t["snd"]["trig"].items() if "tool" in n},
                         {"made_tool_206": [[2, "se", 900007]], "made_tool_cap253": [[13, "se", 900061]]})

    def baked(self, pose=True):
        """a bake of his with its files (made-up poses: every bone 1 cm further left a GFR) -> its folder"""
        root = os.path.join(os.path.dirname(self.kh2), "bake")
        made.fake_bake(root, self.kh2_roxas())
        d = os.path.join(root, "out", "boss", "made")
        os.makedirs(d)
        bdx, t = bossbake.build(roster.BOSSES["made"], self.kh2, "kh2_fifth")
        with open(os.path.join(d, "ai.bdx"), "wb") as f:
            f.write(bdx)
        with open(os.path.join(d, "made.json"), "w", encoding="utf-8") as f:
            json.dump(t, f)

        if pose:
            made.write_pose(os.path.join(d, "kin_tool_pose.bin"), {int(s): [[(f, 0, 0)] * 200 for f in range(r["len"] + 1)] for s, r in t["kin"]["tool"]["motions"].items()}, 200)
        return root

    def kh2_roxas(self):
        p = os.path.join(os.path.dirname(self.kh2), "kh2r")
        made.fake_kh2(p, made.build_script()[0])
        return p

    def test_the_game_reads_them(self):
        t = bossdata.table(self.baked(), "made", log=lambda s: None)
        k = t["kin"]["tool"]
        self.assertEqual((k["id"], k["model"], k["ai"][:4], sorted(k["motions"]), sorted(k["captures"])), (77, "B_TOOL", "test", [0, 206], [253]))
        self.assertEqual((k["reactions"], k["hurt"], k["el"]), (t["reactions"], t["hurt"], t["fx"]["el"]), "the same made-up object, the same words")
        h = k["motions"][206]["hits"]
        self.assertEqual([(x["start"], x["stop"], x["atkp"], x["group"]) for x in h], [(1, 4, 59, 4)])
        self.assertTrue(h[0]["shapes"])
        self.assertIn("{", bossdata.lua(t["kin"]))

    def test_the_game_has_none_without_its_poses(self):
        with self.assertRaisesRegex(ValueError, r"no kin_tool_pose\.bin"):
            bossdata.table(self.baked(pose=False), "made", log=lambda s: None)

    def test_its_bake(self):
        from steps import bakes
        self.assertEqual(roster.outputs("made")[-6:], ["kin_tool_" + f for f in ("motion.bin", "pose.bin", "model.bin", "skel.txt", "capture_pose.bin", "capture_motion.bin")])
        t, runs = self.build(), []

        class Ctx:
            kh2 = "KH2"
            work = "WORK"
            py = log = staticmethod(lambda *a, **k: None)
        with mock.patch.object(bakes, "run_tool", lambda c, tool, verb, outs, env=None, extra=(): runs.append((verb if isinstance(verb, str) else verb[0], os.path.basename(outs[0]), env, list(extra)))), \
                mock.patch.object(bakes, "wd", lambda c, n: "WORK"):
            bakes._kin(Ctx, "made", json.loads(json.dumps(t["kin"])), lambda f: f)
        body = [r for r in runs if "capture" not in r[1]]   # (Sora's halves: test_org4_bake.py)
        self.assertEqual([(v, o, x) for v, o, _e, x in body], [("bake", "kin_tool_motion.bin", []), ("pose", "kin_tool_pose.bin", ["0", "206"]), ("model", "kin_tool_model.bin", []),
                                                               ("skel", "kin_tool_skel.txt", [])])
        for _v, _o, e, _x in body:
            self.assertEqual((e["SORABAKE_MODEL"], e["SORABAKE_MSET"], e["SORABAKE_KB_JOINT"]), ("KH2/kh2_fifth/original/obj/B_TOOL.mdlx", "KH2/kh2_fifth/original/obj/B_TOOLM.mset", "0"))

    def test_a_boss_without_one_says_nothing_of_it(self):
        with mock.patch.dict(roster.BOSSES, made=second.ONE):
            self.assertNotIn("kin", self.build())

    def test_he_is_not_there_without_it(self):
        os.remove(os.path.join(self.kh2, "kh2_fifth", "original", "obj", "B_TOOLM.mset"))
        with self.assertRaisesRegex(bossbake.BossError, r"KH2 file missing: obj/B_TOOLM\.mset"):
            self.build()


class Rows(unittest.TestCase):
    """the four rows (DATA their .mdlx, .mset, .a.us and 00objentry)"""
    def test_objects_and_motion_files(self):
        self.assertEqual({n: (b.obj, roster.mset(b), b.set2, b.hook, b.sheets, b.kin) for n, b in roster.BOSSES.items() if n in FOUR}, {
            "saix": ("B_EX160_LV99", "B_EX160", "B_EX160_2", 161, {"data": 253}, {"claymore": "B_EX220_LV99"}),
            "xaldin": ("B_EX130_LV99", "B_EX130", None, None, {"data": 246}, {}),
            "xigbar": ("B_EX140_LV99", "B_EX140", None, None, {"data": 252}, {}),
            "larxene": ("B_EX400", "B_EX400", "B_EX400_RAW", 161, {"data": 216}, {})})
        self.assertEqual(roster.KIN["B_EX220_LV99"][:2], (2556, "B_EX220"))

    def test_the_others_have_neither(self):
        self.assertEqual({(b.mset, tuple(b.kin)) for n, b in roster.BOSSES.items() if n not in FOUR}, {((), ())})

    def test_who_hangs_on_soras_halves(self):
        self.assertEqual([roster.chain(roster.BOSSES[n]) for n in FOUR], [False, True, True, True])

    def test_effects_kept_are_a_list_without_twice(self):
        for n in FOUR:
            b = roster.BOSSES[n]
            self.assertEqual((sorted(set(b.keep)), set(b.loops) - set(b.keep)), (list(b.keep), set()), n)
        self.assertEqual([len(roster.BOSSES[n].keep) for n in FOUR], [26, 143, 77, 56])

    def test_the_player_for_the_deck_makes_the_same_bosses(self):
        """tools/deck/player/build.py and Build-KH2.ps1 name them by themselves (test_boss_roster.py: Build-KH2's)"""
        with open(os.path.join(made.REPO, "tools", "deck", "player", "build.py"), encoding="utf-8") as f:
            row = re.search(r"^BOSSES = \(([^)]*)\)", f.read(), re.M).group(1)
        self.assertEqual(tuple(re.findall(r'"([^"]+)"', row)), roster.names())


class DiscList(unittest.TestCase):
    """builder/sorabuild/kit/kh2_files_ps2.json: what is unpacked from the player's disc"""
    with open(os.path.join(KIT, "kh2_files_ps2.json"), encoding="utf-8") as _f:
        LIST = json.load(_f)

    def test_their_files(self):
        have = {r[0]: r[1] for r in self.LIST["files"]}
        for n in FOUR:
            b = roster.BOSSES[n]
            need = {"obj/%s.%s" % (o, e) for o in (b.obj, *b.kin.values()) for e in ("mdlx", "a.us")}
            need |= {"obj/%s.mset" % m for m in (roster.mset(b), b.set2, *(roster.KIN[o].mset for o in b.kin.values())) if m} | {b.mission}
            for r in need:
                self.assertIn("%s/original/%s" % (b.pkg, r), have)
                self.assertTrue(have["%s/original/%s" % (b.pkg, r)].endswith(os.path.basename(r).replace(".a.us", ".a.fm")), r)

    def test_their_sounds_are_proven(self):
        for n in FOUR:
            b = roster.BOSSES[n]
            for rel, k in (("se/se%d.win32.scd" % mine_sounds.SE_BANK[b.obj], "seb"), ("voice/us/battle/%s.win32.scd" % b.voice, "vsb")):
                r = self.LIST["banks"][rel]
                self.assertEqual((r["proven"], r[k]["file"]), (True, "obj/%s.a.us" % b.obj), rel)
        self.assertEqual([self.LIST["banks"]["se/se%d.win32.scd" % n]["excluded_ids"] for n in (322, 266, 320, 392)], [[16], [30, 37], [16], []])


REAL = {"pc": os.environ.get("GMODSORA_ORG4_PC") or "", "disc": os.environ.get("GMODSORA_ORG4_PS2") or ""}


class Real(unittest.TestCase):
    """the player's own files (see the top)"""
    SHEET = {"saix": 3400, "xaldin": 3400, "xigbar": 2896, "larxene": 2715}   # HP at level 99 (DATA 00battle enmp x lvpm)
    PHASES = {"saix": (0.85, 0.6), "xaldin": (0.75, 0.45), "xigbar": (0.75, 0.4), "larxene": (0.75, 0.4)}   # DATA their scripts
    MOTIONS = {"claymore": [0, 152, 206, 207, 208, 221, 241, 242, 243]}

    made = {}

    def each(self, check):
        roots = {k: r for k, r in REAL.items() if r}
        if not roots:
            self.skipTest("no GMODSORA_ORG4_PC / GMODSORA_ORG4_PS2")
        for k, r in roots.items():
            for n in FOUR:
                with self.subTest(build=k, boss=n):
                    if (r, n) not in self.made:
                        with contextlib.redirect_stdout(io.StringIO()):
                            self.made[r, n] = bossbake.build(roster.BOSSES[n], r, "kh2_fifth")
                    check(n, roster.BOSSES[n], *self.made[r, n])

    def test_hp_at_level_99(self):
        def check(n, b, _bdx, t):
            s = t["sheets"]["data"]
            self.assertEqual((s["level"], -(-s["hp"][0] * t["lv"][98][0] // 100)), (0 if n == "larxene" else 99, self.SHEET[n]), "0 = the room's level: 99 in her Data fight")
        self.each(check)

    def test_phase_lines(self):
        """the two parts of his HP at which his script goes on, as numbers in code that is reached"""
        def check(n, b, bdx, _t):
            prog = bdxscan.load(bdx)
            code = bdxscan.reach(prog, bdxscan.read_calls())
            got = {round(struct.unpack("<f", struct.pack("<i", i[3][0]))[0], 4) for i in code.values() if i[1] == "push.s"}
            self.assertLessEqual(set(self.PHASES[n]), got)
            self.assertEqual(code.overlaps, [])
        self.each(check)

    def test_the_row_fits_the_files(self):
        def check(n, b, _bdx, t):
            el = t["fx"]["el"]
            more = set(el) - set(b.keep)   # (the disc's file has two more, which no row keeps: a build from the PC version has none of them)
            self.assertIn((n, more), [(n, set()), ("xigbar", {108, 109})])
            self.assertEqual((sorted(set(el) - more), sorted(i for i in el if el[i]["loop"])), (sorted(b.keep), sorted(b.loops)))
            self.assertLessEqual(set(b.capture_roots) | set(b.blade) | set(b.keyhalf), set(t["captures"]))
            self.assertEqual(t["snd"]["voice"], b.voice)
            self.assertTrue(t["motions"] and t["cols"] and t["hurt"])
            self.assertEqual(bool(t["motion_sets"]), bool(b.set2))
        self.each(check)

    def test_the_claymore(self):
        def check(n, b, _bdx, t):
            self.assertEqual(list(t.get("kin", {})), list(b.kin))
            for k, r in t.get("kin", {}).items():
                self.assertEqual((sorted(r["motions"]), sorted(r["captures"]), len(r["el"])), (self.MOTIONS[k], [252, 253, 254], 9))
                self.assertLessEqual(set(r["script"]["atkp"]), set(t["atkp_ids"]))
        self.each(check)



class Ways(unittest.TestCase):
    """the bones a script asks for the way they point (roster `ways`: Xigbar's muzzles): place and x axis GFR by GFR"""

    def test_a_track_for_each_bone(self):
        import numpy as np

        class Pose:
            dir = {5: 0}

            def slot(self, _s):
                m = np.tile(np.eye(4), (3, 4, 1, 1))
                for f in range(3):
                    m[f, 2, :3, 3] = [f, 10, 20]
                    m[f, 2, :3, 0] = [0, 0, 1]
                return m
        rows = {5: {"len": 2}, 6: {"len": 9}}
        bossdata._ways(rows, (2,), Pose())
        self.assertEqual(rows[5]["bones"][2], [0, 10, 20, 0, 0, 1, 1, 10, 20, 0, 0, 1, 2, 10, 20, 0, 0, 1])
        self.assertIsInstance(rows[5]["bones"][2], bossdata.Zero)
        self.assertNotIn("bones", rows[6])
        bossdata._ways(rows := {5: {"len": 2}}, (), Pose())
        self.assertNotIn("bones", rows[5])
        with self.assertRaises(ValueError):
            bossdata._ways({5: {"len": 2}}, (4,), Pose())
        with self.assertRaises(ValueError):
            bossdata._ways({5: {"len": 3}}, (2,), Pose())
        self.assertEqual({n: roster.BOSSES[n].ways for n in roster.BOSSES if roster.BOSSES[n].ways}, {"xigbar": (235, 240)})


if __name__ == "__main__":
    unittest.main()
