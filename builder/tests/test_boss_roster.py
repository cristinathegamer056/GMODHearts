"""builder/boss/roster.py, the one list of bosses, and builder/boss/bossbake.py, the same code for each of them (Data Axel plan Task 2): a made-up
second boss with one motion set, no weapons of his own and only the Data sheet goes the whole way. Made-up files only, no KH2 data.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_boss_roster.py
"""
import importlib.util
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
import test_boss_roxas as made  # noqa: E402   (it sets the paths up)
from boss import bdxscan, bossbake, roster, roxas  # noqa: E402
from gmod import bosscap, bossdata, compile as gcompile, fxdata  # noqa: E402

ONE = roster.Row(obj="B_MADE", pkg="kh2_fifth", set2=None, hook=None, hands={}, ally_ids={}, sheets={"data": 242}, voice="n_made", mission="msn/us/MADE.bar",
                 fx="bmade", fx_hands={}, keep=[7, 21], loops=[21], tail_late={}, blade={}, start=None)
BODY = ["ai.bdx", "model.bin", "skel.txt", "motion.bin", "pose.bin"]
SET2 = ["motion_2.bin", "pose_2.bin"]


def second():
    return mock.patch.dict(roster.BOSSES, made=ONE)


def fresh_fxrec():
    """steps/fxrec.py read anew: its lists are made from the roster when it is read"""
    spec = importlib.util.spec_from_file_location("fxrec_fresh", os.path.join(made.BUILDER, "sorabuild", "steps", "fxrec.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


class Lists(unittest.TestCase):
    def test_one_list(self):
        from steps import bakes
        self.assertEqual(roster.names(), ("roxas", "axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene"))
        for m in (gcompile, bosscap, fxdata, bakes):
            self.assertEqual(tuple(m.BOSSES), roster.names()[:3] + roster.MOBS + roster.names()[3:], m.__name__)   # (Heartless and Nobodies: test_mobs.py) the four came after them
        with open(os.path.join(made.REPO, "tools", "Build-KH2.ps1"), encoding="utf-8") as f:
            row = re.search(r"^\$Bosses\s*=\s*@\(([^)]*)\)", f.read(), re.M).group(1)
        self.assertEqual(tuple(re.findall(r"'([^']+)'", row)), roster.names())
        with second():
            self.assertEqual(roster.names(), ("roxas", "axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene", "made"))
            for m in (gcompile, bosscap, fxdata, bakes):
                self.assertEqual(sorted(m.BOSSES), sorted(roster.names() + roster.MOBS), m.__name__)

    def test_roxas_row(self):
        r = roster.BOSSES["roxas"]
        self.assertEqual(r._fields, ("obj", "pkg", "set2", "hook", "hands", "ally_ids", "sheets", "voice", "mission", "fx", "fx_hands", "keep", "loops",
                                     "tail_late", "blade", "start", "capture_roots", "atkp", "blade_se", "played", "whole", "keyhalf", "mset", "kin", "switched", "holds", "ways", "lit", "ended"))
        self.assertEqual((r.obj, r.pkg, r.set2, r.hook), ("B_EX390", "kh2_fifth", "B_EX390_2", 161))
        self.assertEqual((r.played, r.whole), ((), ()))
        self.assertEqual((r.hands, r.ally_ids), ({"light": "W_EX010_ROXAS_LIGHT", "dark": "W_EX010_ROXAS_DARK"}, {"light": 2386, "dark": 2387}))
        self.assertEqual((r.sheets, r.voice, r.mission), ({"story": 213, "data": 242}, "n_roxas", "msn/us/EH21_MS101.bar"))
        self.assertEqual((r.fx, r.fx_hands, r.tail_late, r.blade, r.start), ("bex390", {"light": "rxkbl", "dark": "rxkbd"}, {21: 400}, {}, "re_13"))

    def test_every_row_is_whole(self):
        import mine_sounds
        fxrec = fresh_fxrec()
        self.assertEqual(fxrec.GAPS + mine_sounds.bank_gaps(), [])
        for name, r in roster.BOSSES.items():
            self.assertEqual(r.set2 is None, r.hook is None, name)
            self.assertEqual((set(r.ally_ids), set(r.fx_hands)), (set(r.hands), set(r.hands)), name)
            self.assertTrue(r.sheets, name)
            self.assertLessEqual(set(r.loops) | set(r.tail_late), set(range(256)), name)
            self.assertIn("voice/us/battle/%s.win32.scd" % r.voice, mine_sounds.RUNTIME_BANKS, name)
            self.assertLessEqual(set(r.ally_ids.values()), set(bossbake.ALLY_ATKP), name)

    def test_files(self):
        self.assertEqual(roster.outputs("roxas"), ["roxas.json"] + BODY + SET2)
        self.assertEqual(roster.extras("roxas"), ["capture_pose.bin"] + ["ally_%s_%s" % (h, f) for h in ("light", "dark") for f in ("model.bin", "pose.bin", "skel.txt")])
        with second():
            self.assertEqual(roster.outputs("made"), ["made.json"] + BODY, "one motion set: no second pair")
            self.assertEqual(roster.extras("made"), ["capture_pose.bin"], "no weapon of his own")

    def test_the_build_script_asks_for_them(self):
        def ask(*a):
            return subprocess.run([sys.executable, "-I", "-B", os.path.join(made.BUILDER, "boss", "roster.py"), *a], capture_output=True, text=True)
        self.assertEqual(ask("--files", "roxas").stdout.splitlines(), roster.outputs("roxas"))
        self.assertEqual(ask("--extras", "roxas").stdout.splitlines(), roster.extras("roxas"))
        r = ask("--files", "nobody")
        self.assertEqual((r.returncode != 0, r.stdout), (True, ""))

    def test_step_outputs(self):
        from steps import bakes
        with second():
            self.assertEqual(bakes.boss_outputs("made"), ["boss/made/" + f for f in ["made.json"] + BODY])

    def test_recording(self):
        """his effect file is recorded behind Roxas' (whose pictures keep their numbers), his loops with an end at 60"""
        old = fresh_fxrec()
        with second():
            new = fresh_fxrec()
        a, b = old.keep_json(), new.keep_json()
        self.assertEqual(b.pop("optional"), a.pop("optional") + ["bmade"])
        self.assertEqual(new.record_list(), old.record_list() + "obj/B_MADE.a.us bmade\n")
        self.assertEqual((b["elements"].pop("bmade"), b["tails"].pop("bmade.21")), ([7, 21], [60]))
        self.assertEqual(a, b)
        self.assertRegex("obj/B_MADE.a.us", new.ONLY)
        self.assertNotRegex("obj/B_MADE.a.us", old.ONLY)
        self.assertNotRegex("obj/B_MADExa.us", new.ONLY)


class Recording(unittest.TestCase):
    """one boss's effect file that fails costs his effects, one WARNING; Sora's, and the other bosses', are there. A file of Sora's own stops it all"""
    EXE = "F9758C7782C4DD03C5BF8A4BCCE9D897CB21CD62"

    def pc(self, row=ONE, missing=(), broken=(), endless=(), lost=()):
        """recordall.py's main over a made-up extract with the programs it starts faked -> (its SystemExit | None, the prefixes written, WARNING lines,
        {prefix: the recorder's arguments}). endless = files whose script ends no loop; lost = files with a picture the extract lacks"""
        with mock.patch.dict(roster.BOSSES, made=row):
            fx = fresh_fxrec()
        sys.path.insert(0, fx.FXREC)
        try:
            import recordall
        finally:
            sys.path.remove(fx.FXREC)
        said, args, wrote = [], {}, []

        class Gate:
            def __init__(self, _free): pass   # noqa: E704
            def start(self, _n, _h): return 0   # noqa: E704
            def finish(self, _n, _h=False): pass   # noqa: E704

        def run(cmd, **_k):
            done = lambda rc=0, out="", err="": subprocess.CompletedProcess(cmd, rc, out, err)   # noqa: E731
            if cmd[0] == "sh":
                _sh, _script, _file, d, pre, a = cmd
                args[pre] = a
                if pre in broken:
                    return done(1)
                os.makedirs(d)
                open(os.path.join(d, pre + ".list"), "w").close()
                return done()
            if os.path.basename(cmd[3]) == "loopend.py":
                return done(out="x loop_end=%d" % (cmd[4] not in endless))
            pres = [c.rsplit("=", 1)[1] for c in cmd[6:]]
            for f in lost:
                if names[f] in pres:
                    return done(1, err="phf2write: HD asset missing: %s/-8.dds\n" % f)
            wrote[:] = pres
            return done()
        with tempfile.TemporaryDirectory() as t:
            kh2, out, kit = (os.path.join(t, n) for n in ("kh2", "out", "kit"))
            names = {n: p for p, n in fx.extract_files().items()}
            for n in set(names) - set(missing):
                p = os.path.join(kh2, "kh2_first", "original", *n.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                open(p, "w").close()
            exe, boot = os.path.join(t, "kh2.exe"), os.path.join(kit, fx.BOOT_REL)
            os.makedirs(out)
            os.makedirs(os.path.dirname(boot))
            for p, text in ((exe, ""), (boot, ""), (os.path.join(out, "keep.json"), json.dumps(fx.keep_json())), (os.path.join(out, "files.txt"), fx.record_list())):
                with open(p, "w", encoding="utf-8") as f:
                    f.write(text)
            cmd = fx.cmdline("py", kit, kh2, exe, out, os.path.join(out, "keep.json"))
            stop = None
            with mock.patch.object(sys, "argv", cmd[2:]), mock.patch.multiple(recordall, sha=lambda p, a: self.EXE, find_sh=lambda w: "sh", Gate=Gate), \
                    mock.patch.object(recordall.subprocess, "run", run), mock.patch("builtins.print", lambda *a, **k: said.append(" ".join(map(str, a)))):
                try:
                    recordall.main()
                except SystemExit as e:
                    stop = str(e)
        return stop, wrote, [s for s in said if "WARNING" in s], args

    def test_pc_all_well(self):
        stop, wrote, warned, args = self.pc()
        self.assertEqual((stop, warned, wrote[-1]), (None, [], "bmade"))
        self.assertLessEqual({"sora", "w_ex010", "bex390", "rxkbl", "rxkbd", "fire_1"}, set(wrote))
        self.assertEqual(args["bmade"], "--tails 120 --only 7,21 --tailat 21:60")

    def test_pc_one_file_fails(self):
        whole = self.pc()[1]
        for f, pre in (("obj/B_MADE.a.us", "bmade"), ("obj/B_EX390.a.us", "bex390"), ("obj/W_EX010_ROXAS_DARK.a.us", "rxkbd")):
            for how in ({"missing": [f]}, {"broken": [pre]}, {"lost": [f]}) + (({"endless": [f]},) if pre == "bmade" else ()):
                stop, wrote, warned, _a = self.pc(**how)
                self.assertEqual((stop, wrote), (None, [p for p in whole if p != pre]), how)
                self.assertEqual(len(warned), 1, how)
                self.assertIn(f, warned[0])

    def test_pc_what_the_writer_says(self):
        sys.path.insert(0, os.path.join(made.BUILDER, "sorabuild", "fxrec"))
        try:
            import recordall
        finally:
            del sys.path[0]
        files = [("obj/P_EX100.a.us", "sora", False), ("obj/B_MADE.a.us", "bmade", False), ("obj/B_MADE2.a.us", "bmade2", False)]
        for said, hit in (("HD asset missing: obj/B_MADE.a.us/-8.dds", 1), ("obj/B_MADE2.a.us not found under X", 2), ("bmade2.7: element id 7 is not in the PAX", 2),
                          ("bmade: no ELEMENT/TAIL line", 1), ("HD asset missing: obj/P_EX100.a.us/-8.dds", None), ("the bin would pass 4 GiB", None)):
            self.assertEqual(recordall.lost_one("x\nphf2write: %s\n" % said, files, ["bmade", "bmade2"]), None if hit is None else files[hit], said)
        self.assertIsNone(recordall.lost_one("Traceback bmade.7", files, ["bmade"]))

    def test_pc_soras_own_file_stops_it(self):
        for how in ({"missing": ["obj/P_EX100.a.us"]}, {"broken": ["sora"]}, {"lost": ["obj/P_EX100.a.us"]}):
            stop, wrote, _w, _a = self.pc(**how)
            self.assertIsNotNone(stop, how)
            self.assertEqual(wrote, [], how)

    def test_nothing_to_record_of_him(self):
        """a row with an empty keep: his file is on no list (`--only` without a value would take the next argument for it)"""
        row = ONE._replace(keep=[], hands={"r": "W_MADE"}, fx_hands={"r": "wmade"})
        with mock.patch.dict(roster.BOSSES, made=row):
            new = fresh_fxrec()
        old = fresh_fxrec()
        self.assertEqual((new.keep_json(), new.record_list(), new.ONLY, new.GAPS), (old.keep_json(), old.record_list(), old.ONLY, []))
        self.assertEqual(self.pc(row=row)[:3], (None, [p for p in self.pc()[1] if p != "bmade"], []))

    def test_a_weapon_nobody_wrote_down(self):
        """no HAND_KEEP / HAND_TAILS of it: a WARNING that names him, his own effects and all others are recorded"""
        row = ONE._replace(hands={"r": "W_MADE"}, fx_hands={"r": "wmade"})
        with mock.patch.dict(roster.BOSSES, made=row):
            fx = fresh_fxrec()
        self.assertEqual((len(fx.GAPS), "bmade" in fx.keep_json()["elements"], "wmade" in fx.keep_json()["elements"]), (1, True, False))
        self.assertRegex(fx.GAPS[0], r"^boss made: .*W_MADE.*HAND_KEEP")
        ps2, pc = [], []
        with tempfile.TemporaryDirectory() as t:
            fx.run_ps2("K", t, log=ps2.append, record=lambda kh2, b, j, files, keep, log: [open(p, "w").close() for p in (b, j)])
            exe = os.path.join(t, fx.BOOT_REL)
            os.makedirs(os.path.dirname(exe))
            open(exe, "w").close()
            fx.run(t, "K", exe, os.path.join(t, "out"), runner=lambda cmd: fx.Ran(1, ["stop"]), log=pc.append, sha1=lambda p: self.EXE)
        self.assertEqual((ps2, pc[:1], len(pc)), (["WARNING kh2sora build: fx: " + fx.GAPS[0]], ps2, 2))

    def disc(self, bad=None, pre="bmade", tails=()):
        """ppprec.record over a made-up extract with Sora's, Roxas' and the made-up boss's file, one of them bad (None = missing) -> (names, WARNINGs)"""
        import test_gmod_ppprec as disc
        files = {"sora": "obj/P_EX100.a.us", "bex390": "obj/B_EX390.a.us", "bmade": "obj/B_MADE.a.us"}
        with second():
            optional = fresh_fxrec().keep_json()["optional"]
        with tempfile.TemporaryDirectory() as t:
            for rel, raw in dict({r: disc.effects() for r in files.values()}, **{disc.ppprec.COMMON: made.made.dpd([], textures=[made.made.texture()])}).items():
                raw = bad if bad != "well" and rel == files[pre] else raw
                p = os.path.join(t, "kh2_first", "original", *rel.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                if raw is not None:
                    with open(p, "wb") as f:
                        f.write(raw)
            out, lines = [os.path.join(t, n) for n in ("a.bin", "a.json")], []
            disc.ppprec.record(t, *out, files, {"elements": dict.fromkeys(files, [21, 22]), "tails": dict(tails), "optional": optional}, jobs=1, log=lines.append)
            with open(out[1], encoding="utf-8") as f:
                return sorted(json.load(f)["effects"]), [ln for ln in lines if "WARNING" in ln]

    def test_disc_one_file_fails(self):
        whole, warned = self.disc("well")
        self.assertEqual((whole, warned), (["%s.%d" % (p, i) for p in ("bex390", "bmade", "sora") for i in (21, 22)], []))
        import test_gmod_ppprec as disc
        good = disc.effects()
        for pre, name in (("bmade", "obj/B_MADE.a.us"), ("bex390", "obj/B_EX390.a.us")):
            for bad in (None, b"", b"no effect file at all", good[:len(good) // 2]):
                got, warned = self.disc(bad, pre)
                self.assertEqual(got, [n for n in whole if not n.startswith(pre + ".")], (pre, bad))
                self.assertEqual(len(warned), 1, (pre, bad, warned))
                self.assertIn(name, warned[0])

    def test_disc_a_loop_end_of_no_loop(self):
        self.assertEqual(self.disc("well", tails={"bmade.21": [60]}), (sorted(self.disc("well")[0] + ["bmade.21~60"]), []))

    def test_disc_soras_own_file_stops_it(self):
        with self.assertRaisesRegex(ValueError, "NOT IN KH2 EXTRACT"):
            self.disc(None, "sora")


def made_kh2(root):
    """test_boss_roxas' files, and beside them the second boss's: Roxas' file contents under his own names, without the hooked set"""
    made.fake_kh2(root, made.build_script()[0])
    five = os.path.join(root, "kh2_fifth", "original")
    for e in ("mdlx", "a.us"):
        shutil.copyfile(os.path.join(five, "obj", "B_EX390." + e), os.path.join(five, "obj", "B_MADE." + e))
    ar = made.bar([(17, "0010", made.anb(30, 30, frames=[(9, 6, [])]))])
    with open(os.path.join(five, "obj", "B_MADE.mset"), "wb") as f:
        f.write(made.mset({0: made.anb(106, 0, frames=[(13, 3, [4])]), 5: made.anb(18, 18, frames=[(1, 0, [53])]), 7: made.anb(4, 3),
                           201: made.anb(133, 133, ranges=[(33, 10, 20, [1839, 4, 0])])}, n=256, nested={252: ar}))
    shutil.copyfile(os.path.join(five, "msn", "us", "EH21_MS101.bar"), os.path.join(five, "msn", "us", "MADE.bar"))


class SecondBoss(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.kh2, self.bake, self.out, self.work = (os.path.join(self.tmp.name, n) for n in ("kh2", "bake", "addon", "work"))
        made_kh2(self.kh2)
        made.fake_bake(self.bake, self.kh2)   # (Roxas and the parameter tables)
        p = second()
        p.start()
        self.addCleanup(p.stop)

    def step(self):
        """bakes._boss("made") with the real table script and a fake sorabake -> (sorabake's outputs, log lines)"""
        from steps import bakes
        runs, logs, t = [], [], self

        class Ctx:
            kh2, work = self.kh2, self.work
            outp = staticmethod(lambda p: os.path.join(t.bake, "out", *p.split("/")))
            commit = staticmethod(os.replace)
            log = staticmethod(logs.append)

            @staticmethod
            def py(script, *a, env=None):
                if os.path.basename(script) == "bossbake.py":
                    with mock.patch("builtins.print", lambda *a, **k: logs.append(" ".join(map(str, a)))):
                        if bossbake.main(list(a)):
                            raise SystemExit("[sorabuild] boss_made: command failed (1)")
        with mock.patch.object(bakes, "run_tool", lambda ctx, tool, verb, outs, env=None, extra=(): runs.append(os.path.basename(outs[0]))), \
                mock.patch.object(bakes, "wd", lambda ctx, n: os.path.join(self.work, n)):
            bakes._boss("made")(Ctx)
        return runs, logs

    def test_the_whole_way(self):
        runs, logs = self.step()
        self.assertEqual(runs, ["motion.bin", "model.bin", "pose.bin", "skel.txt", "capture_pose.bin"])
        self.assertEqual([ln for ln in logs if "WARNING" in ln], [])
        with open(os.path.join(self.bake, "out", "boss", "made", "made.json"), encoding="utf-8") as f:
            j = json.load(f)
        self.assertEqual((j["obj"], j["pkg"], list(j["sheets"]), j["fx"]["pax"], j["snd"]["voice"]), ("B_MADE", "kh2_fifth", ["data"], "B_MADE.a.us", "n_made"))
        self.assertEqual((j["snd"]["kb"], j["fx"]["kb"], list(j["snd"]["trig"])), ({}, {}, ["made_0"]))
        self.assertEqual(j["atkp_ids"], [1839], "none of what Roxas' Keyblades hit with")
        os.makedirs(os.path.join(self.bake, "fx"))
        with open(os.path.join(self.bake, "fx", "kh2_fx.json"), "w", encoding="utf-8") as f:
            json.dump({"_meta": {"source": "phf2write.py"}, "effects": {"bmade.7~60": {"frames": 104, "cut": False}}}, f)
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "made", log=lines.append), "ok")
        self.assertEqual([ln for ln in lines if "WARNING" in ln], [])
        self.assertRegex(lines[0], r"^kh2sora: BOSS made gen ai=\d+ motions=4 sheets=data 242 ")
        t = bossdata.table(self.bake, "made", log=lines.append)
        self.assertEqual((t["motion_sets"], t["keyblades"], t["ally"]), ({}, {}, {}))
        self.assertEqual((sorted(t["motions"]), sorted(t["captures"]), t["fx"]["el"][7]["tail"]), ([0, 5, 7, 201], [252], 44), "the recording's tail by his own prefix")
        with open(bossdata.gen_path(self.out, "made"), encoding="ascii") as f:
            src = f.read()
        for k in ("motion_sets", "keyblades", "ally"):
            self.assertIn(k + "={}", src)

    def test_a_weapon_that_hits_with_nobody_knows_what(self):
        row = ONE._replace(hands={"light": "W_EX010_ROXAS_LIGHT"}, ally_ids={"light": 77}, fx_hands={"light": "wmade"})
        said = []
        with mock.patch.dict(roster.BOSSES, made=row), mock.patch("builtins.print", said.append):
            t = bossbake.build(row, self.kh2, "kh2_fifth")[1]
        self.assertEqual((t["ally"]["light"]["id"], t["atkp_ids"], len(said)), (77, [1839], 1))
        self.assertRegex(said[0], r"^WARNING boss made: .*light weapon.*77.*ALLY_ATKP")

    def test_effects(self):
        got = fxdata.boss_sets(dict.fromkeys(("bmade.7", "bmade.21", "bmade.21~60", "bex390.1", "rxkbl.3")))
        self.assertEqual(got["made"], {"pack": "bmade", "el": {7: "bmade.7", 21: "bmade.21"}, "tail": {21: "bmade.21~60"}, "kb": {}, "kbtail": {}, "kin": {}})
        self.assertEqual((list(got), got["roxas"]["kb"]), (["roxas", "made"], {"light": {3: "rxkbl.3"}, "dark": {}}))
        self.assertEqual(fxdata.boss_names(got["made"]), ["bmade.7", "bmade.21", "bmade.21~60"])

    def write(self):
        lines = []
        with mock.patch.object(gcompile, "log", lines.append):
            r = gcompile.write_bosses(type("A", (), {"bake": self.bake, "out": self.out})())
        return r, [ln for ln in lines if "WARNING" in ln]

    def test_a_failure_costs_only_him(self):
        self.step()
        self.assertEqual(self.write(), ({"roxas": "ok", **dict.fromkeys(("axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene", *roster.MOBS), "none"), "made": "ok"}, []))
        with open(os.path.join(self.bake, "out", "boss", "made", "ai.bdx"), "ab") as f:
            f.write(b"x")   # not the size his table names
        r, warned = self.write()
        self.assertEqual(r, {"roxas": "ok", **dict.fromkeys(("axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene", *roster.MOBS), "none"), "made": "failed"})
        self.assertEqual((len(warned), warned[0].startswith("WARNING boss made: ")), (1, True), warned)
        self.assertEqual([os.path.exists(bossdata.gen_path(self.out, n)) for n in ("roxas", "made")], [True, False])

    def test_a_missing_file_is_his_own_line(self):
        os.remove(os.path.join(self.kh2, "kh2_fifth", "original", "obj", "B_MADE.mset"))
        said = []
        with mock.patch("builtins.print", said.append):
            rc = bossbake.main(["--boss", "made", "--kh2", self.kh2, "--pkg", "kh2_fifth", "--json", os.path.join(self.work, "o.json"), "--bdx", os.path.join(self.work, "o.bdx")])
        self.assertEqual((rc, len(said)), (1, 1))
        self.assertRegex(said[0], r"^boss made: KH2 file missing: obj/B_MADE\.mset")
        bossbake.build(roster.BOSSES["roxas"], self.kh2, "kh2_fifth")   # the other one is as before

    def test_a_sheet_his_row_names_is_needed(self):
        p = os.path.join(self.bake, "out", "boss", "roxas", "roxas.json")
        with open(p, encoding="utf-8") as f:
            t = json.load(f)
        del t["sheets"]["story"]
        with open(p, "w", encoding="utf-8") as f:
            json.dump(t, f)
        with self.assertRaises(KeyError):
            bossdata.table(self.bake, "roxas")

    def test_roxas_old_door(self):
        """builder/boss/roxas.py still answers, with the same as the roster's row"""
        a, b = roxas.build(self.kh2, "kh2_fifth"), bossbake.build(roster.BOSSES["roxas"], self.kh2, "kh2_fifth")
        self.assertEqual(a, b)


class Entries(unittest.TestCase):
    def script(self):
        """seven triggers, so code starts at word 38; the sixth is number 17 = the word 0x0011, which reads as `pop.sp 0` at word 26. The code
        pushes 26, a motion's number"""
        trig = {2: 38, 3: 38, 4: 38, 5: 38, 6: 38, 17: 70, 18: 70}
        pad, base = made.script(None, trig)
        self.assertEqual(base, 38)
        code = made.push(26) + made.POP_SP(8) + made.RET
        code += made.RET * (70 - 38 - len(code) // 2) + made.RET
        return pad + code

    def test_a_number_below_the_first_trigger_entry_is_no_code(self):
        bdx, calls = self.script(), bdxscan.read_calls()
        prog = bdxscan.load(bdx)
        self.assertEqual(prog.decode(26)[1:], ("pop.sp", 2, [0]), "what the scan took for a function")
        self.assertEqual(roxas.script_scan(bdx, calls)["entries"], 0)
        code = bdxscan.reach(prog, calls)
        self.assertEqual((code.overlaps, min(code)), ([], 38))


if __name__ == "__main__":
    unittest.main()
