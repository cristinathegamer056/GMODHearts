"""The four members' bodies in the build (four members plan, stage 2 lane M): the parts of a body that a script shows and hides, the object that a boss's script makes as a model of
its own (Saix's claymore), Sora's halves that lie in ITS motions, its effects, and a boss whose own motions hold no half of Sora's.

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_org4_bake.py
Made-up files only. Real ones: GMODSORA_ORG4_BAKE = one or more bakes (separated by ;) with out/boss/<name> of the four; without it those checks skip.
"""
import contextlib
import io
import json
import os
import shutil
import struct
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_boss_roxas as made  # noqa: E402   (it sets the paths up)
import test_boss_roster as second  # noqa: E402
import test_gmod_actor as act  # noqa: E402
import test_gmod_bosscap as cap  # noqa: E402
import test_gmod_fxdata as fxt  # noqa: E402
from boss import roster  # noqa: E402
from gmod import actor, bosscap, bossdata, compile as gc, face, fxsmear, qc, skrg  # noqa: E402
from hd import pickhd, roster as hd  # noqa: E402

TOOL = roster.Kin(77, "B_TOOLM", fx="btool", keep=(1, 9), loops=(9,), capture_roots=(253,))
FOUR = ("saix", "xaldin", "xigbar", "larxene")


def with_tool(**kw):
    """a made-up boss "made" whose script makes a "tool" """
    @contextlib.contextmanager
    def both():
        with mock.patch.dict(roster.BOSSES, made=second.ONE._replace(kin={"tool": "B_TOOL"}, **kw)), mock.patch.dict(roster.KIN, B_TOOL=TOOL):
            yield
    return both()


def in_parts(d, attrs):
    """write_bake()'s two triangles as a group each, with these KH2 group words"""
    p = os.path.join(d, "model.bin")
    with open(p, "rb") as f:
        b = f.read()
    h = list(struct.unpack_from("<8I", b))
    tex = list(struct.unpack_from("<4I", b, 32))
    h[3], tex[2] = 2, tex[2] + 16
    with open(p, "wb") as f:
        f.write(struct.pack("<8I", *h) + struct.pack("<4I", *tex) + b"".join(struct.pack("<4I", 0, a, 3 * i, 3) for i, a in enumerate(attrs)) + b[32 + 16 + 16:])


class Parts(unittest.TestCase):
    """obj_show_part / obj_hide_part (1,108 / 1,109) and the frame triggers 26 / 27 name a part of the body by its number: a bodygroup each"""
    def body(self, attrs, switched, name="made", **kw):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        args = SimpleNamespace(scale=1 / 2.54, work=os.path.join(t.name, "work"), out=os.path.join(t.name, "out"), bake=os.path.join(t.name, "bake"))
        for d in (args.work, args.out, args.bake):
            os.makedirs(d)
        act.write_bake(args.bake, kw.pop("slots", {0: act.frames(3)}))
        in_parts(args.bake, attrs)
        with mock.patch.dict(roster.BOSSES, made=second.ONE._replace(switched=switched)):
            job, sp = actor.prepare(args, args.bake, name, log=lambda s: None)
        with open(job["qcs"][0], encoding="ascii") as f:
            return args, sp, f.read()

    def tris(self, args, smd):
        with open(os.path.join(args.work, "boss", smd), encoding="ascii") as f:
            return f.read().split("triangles\n")[1].count("boss_made_t0")

    def test_the_number_in_a_groups_word(self):
        """DATA the .mdlx: 0x840, 0x1040 = 1 of Saix's two faces and Larxene's two pairs of hands, 0x2940 = 5 (Saix's claymore in his rage), 0x1C80 = 18 (Xigbar's gun)"""
        self.assertEqual([skrg.Group(0, a, 0, 3).part for a in (0, 3, 0x40, 0x840, 0x1040, 0x880, 0x2943, 0x1c80, 0xa0003)], [0, 0, 1, 1, 1, 2, 5, 18, 0])

    def test_a_switched_part_is_a_bodygroup(self):
        args, sp, q = self.body((0, 0x880), (2,))
        self.assertEqual(sp["parts"], {2: [{"model": "boss/made", "part": 1, "bodygroup": 1}]})
        self.assertIn('$body "body" "boss/made.smd"\n$bodygroup "part2"\n{\n\tstudio "boss/made_part2.smd"\n\tblank\n}', q)
        self.assertEqual((self.tris(args, "made.smd"), self.tris(args, "made_part2.smd"), sp["groups"]), (1, 1, {}))

    def test_the_body_itself_can_go(self):
        """Xigbar's other self: nothing of it but the guns"""
        _a, sp, q = self.body((0, 0x880), (0, 2))
        self.assertEqual(sp["parts"], {0: [{"model": "boss/made", "part": 1, "bodygroup": 0}], 2: [{"model": "boss/made", "part": 1, "bodygroup": 1}]})
        self.assertIn('$bodygroup "body"\n{\n\tstudio "boss/made.smd"\n\tblank\n}\n$bodygroup "part2"', q)
        self.assertNotIn("$body ", q)

    def test_no_part_without_a_number(self):
        """Xaldin: his body is part 1, each lance another; the lowest one of a model is its body"""
        args, sp, _q = self.body((0x40, 0x883), (1, 2))
        self.assertEqual({n: [r["bodygroup"] for r in v] for n, v in sp["parts"].items()}, {1: [0], 2: [1]})
        self.assertEqual(self.tris(args, "made.smd"), 1)

    def test_who_has_none_stays_as_he_was(self):
        """Roxas, Axel, Sephiroth have such numbers too: their models, and their tables, do not change"""
        args, sp, q = self.body((0, 0x880), ())
        self.assertNotIn("parts", sp)
        self.assertNotIn("$bodygroup", q)
        self.assertEqual(self.tris(args, "made.smd"), 2)
        self.assertEqual({n for n, b in roster.BOSSES.items() if b.switched}, {"saix", "xaldin", "xigbar"})

    def test_beside_a_part_that_shrinks(self):
        """bone 2 goes to nothing in motion 201, bone 1 carries the switched part: the bodygroups do not meet"""
        tiny = {0: act.frames(3), 201: act.frames(5, range(2, 4))}
        with self.assertRaisesRegex(ValueError, r"part 2 .* bones \[2\]"):   # (none of the four has one: Real)
            self.body((0, 0x880), (2,), slots=tiny)
        with self.assertRaisesRegex(ValueError, "no body left"):   # (as before: here the other triangle is the switched part, and the body is the one that shrinks)
            self.body((0x880, 0), (2,), slots=tiny)


class Qc(unittest.TestCase):
    def test_a_body_that_can_go(self):
        self.assertIn('$body "body" "r.smd"', qc.text("m.mdl", "r.smd", [("idle", "i.smd")]))
        self.assertIn('$bodygroup "body"\n{\n\tstudio "r.smd"\n\tblank\n}', qc.text("m.mdl", "r.smd", [("idle", "i.smd")], body_off=True))


class Model(unittest.TestCase):
    """what a boss's script makes gets a model of its own: models/kh2sora/boss/<name>_<kin>.mdl"""
    def convert(self, broken=False):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        args = SimpleNamespace(scale=1 / 2.54, work=os.path.join(t.name, "work"), out=os.path.join(t.name, "out"), bake=os.path.join(t.name, "bake"))
        d = os.path.join(args.bake, "out", "boss", "made")
        for p in (args.work, args.out, d):
            os.makedirs(p)
        act.write_bake(d, {0: act.frames(3)})
        for f in ("model.bin", "pose.bin", "motion.bin", "skel.txt"):
            shutil.copy(os.path.join(d, f), os.path.join(d, "kin_tool_" + f))
        if broken:
            with open(os.path.join(d, "kin_tool_model.bin"), "wb") as f:
                f.write(b"broken")
        out = io.StringIO()
        with with_tool(), contextlib.redirect_stdout(out):
            jobs, sps = gc.prepare_bosses(args)
        return jobs, sps, [ln for ln in out.getvalue().splitlines() if "WARNING" in ln]

    def test_a_model_of_its_own(self):
        jobs, sps, warn = self.convert()
        self.assertEqual([(j["form"], j["models"][0][0], j["tex"]) for j in jobs], [("boss_made", "boss/made", ["boss_made_t0"]), ("boss_made_tool", "boss/made_tool", ["boss_made_tool_t0"])])
        self.assertEqual((sorted(sps), sps["made_tool"]["models"], warn), (["made", "made_tool"], ["boss/made_tool"], []))

    def test_one_that_fails_costs_its_look_alone(self):
        jobs, sps, warn = self.convert(broken=True)
        self.assertEqual(([j["form"] for j in jobs], sorted(sps), len(warn)), (["boss_made"], ["made"], 1))
        self.assertIn("made_tool", warn[0])

    def test_the_game_gets_its_parts(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        table = {"kin": {"tool": {"id": 77}}, "obj": "B", "ai": "", "motions": {}, "motion_sets": {}, "sheets": {}, "atkp": {}, "atkp_missing": [], "cmd": {}, "sounds": {"se": []}, "fx": {"ids": []}}
        args = SimpleNamespace(bake="", out=t.name)
        with mock.patch.dict(roster.BOSSES, {"made": second.ONE._replace(kin={"tool": "B_TOOL"})}, clear=True), mock.patch.object(bossdata, "table", lambda *a: table), \
                contextlib.redirect_stdout(io.StringIO()):
            gc.write_bosses(args, {"made_tool": {"models": ["boss/made_tool"]}})
        with open(bossdata.gen_path(t.name, "made"), encoding="ascii") as f:
            self.assertIn('scaleparts={models={"boss/made_tool"}}', f.read().replace("\n", "").replace(" ", ""))


class Halves(unittest.TestCase):
    """Sora's halves of a command that lie in the motions of what he takes: sequences <boss>_<kin>_cap<slot>"""
    def bake(self, own=True):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        b = os.path.join(d, "out", "boss", "made")
        os.makedirs(b)
        half = {"252": {"len": 3, "rg": [[23, 0, 2, [30]]]}, "253": {"len": 2, "rg": []}}
        with open(os.path.join(b, "made.json"), "w", encoding="utf-8") as f:
            json.dump({"captures": {"254": {"len": 1}} if own else {}, "kin": {"tool": {"captures": half}}}, f)
        if own:
            with open(os.path.join(b, "capture_pose.bin"), "wb") as f:
                f.write(cap.skrp_bytes({254: 2}, 5))
        with open(os.path.join(b, "kin_tool_capture_pose.bin"), "wb") as f:
            f.write(cap.skrp_bytes({252: 4, 253: 3}, 5))
        return d

    def sequences(self, d, **kw):
        said = []
        with with_tool(**kw):
            return bosscap.sequences(d, 5, log=said.append, bosses=("made",)), [s for s in said if "WARNING" in s]

    def test_after_his_own(self):
        got, warn = self.sequences(self.bake())
        self.assertEqual(({n: len(v) for n, v in got.items()}, list(got), warn), ({"made_cap254": 2, "made_tool_cap252": 4, "made_tool_cap253": 3}, ["made_cap254", "made_tool_cap252", "made_tool_cap253"], []))

    def test_one_who_holds_nobody_himself_is_no_warning(self):
        got, warn = self.sequences(self.bake(own=False), holds=False)
        self.assertEqual((list(got), warn), (["made_tool_cap252", "made_tool_cap253"], []))

    def test_without_the_file_one_warning(self):
        d = self.bake()
        os.remove(os.path.join(d, "out", "boss", "made", "kin_tool_capture_pose.bin"))
        got, warn = self.sequences(d)
        self.assertEqual((list(got), len(warn)), (["made_cap254"], 1))
        self.assertIn("made_tool", warn[0])

    def test_his_face_in_them(self):
        with with_tool(), mock.patch.object(bosscap, "BOSSES", ("made",)):
            self.assertEqual(face.captures(self.bake()), {"made_tool_cap252": [(0, 2, 30)]})

    def test_where_he_goes_in_them(self):
        """gen kin.<name>.captures[slot].root, as his own captures'"""
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        made.write_pose(os.path.join(d, "kin_tool_pose.bin"), {0: [[(0, 0, 0)] * 3] * 3})
        row = {"id": 77, "model": "B_TOOL", "ai": "", "motions": {"0": {"len": 2, "loop_top": 0, "rg": [], "ft": []}}, "cols": [], "hurt": [], "aim": [], "reactions": [], "groups0": 1, "el": {},
               "captures": {str(s): {"len": 2, "loop_top": 2, "rg": [], "ft": []} for s in (252, 253)}}
        way = {k: [0.0, 1.0, 2.0] for k in ("x", "y", "z", "yaw")}
        with with_tool(), mock.patch.object(bossdata, "_roots", lambda p: {252: way, 253: way} if "capture" in p else {}):
            k = bossdata._kins({"tool": row}, d)["tool"]
        self.assertEqual((k["captures"][253]["root"], "root" in k["captures"][252]), (way, False), "only the slots its row names")
        with with_tool(), mock.patch.object(bossdata, "_roots", lambda p: {}), self.assertRaisesRegex(ValueError, r"captures \[253\]: no root"):
            bossdata._kins({"tool": row}, d)


class Steps(unittest.TestCase):
    """builder/sorabuild/steps/bakes.py"""
    def test_files(self):
        self.assertEqual([f for f in roster.outputs("saix") if f.startswith("kin")],
                         ["kin_claymore_" + f for f in ("motion.bin", "pose.bin", "model.bin", "skel.txt", "capture_pose.bin", "capture_motion.bin")])
        self.assertEqual((roster.extras("saix"), roster.BOSSES["saix"].holds), ([], False))
        self.assertEqual({n for n, b in roster.BOSSES.items() if not b.holds}, {"saix"})

    def run_boss(self, table):
        from steps import bakes
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        runs, bent, said = [], [], []

        class Ctx:
            kh2, work, cfg = "KH2", t.name, {}
            outp = staticmethod(lambda p: os.path.join(t.name, *p.split("/")))
            commit = staticmethod(os.replace)
            log = staticmethod(said.append)

            @staticmethod
            def py(script, *a, env=None):
                if os.path.basename(script) == "bossbake.py":
                    for k in ("--json", "--bdx"):
                        with open(a[a.index(k) + 1], "w", encoding="utf-8") as f:
                            json.dump(table, f)
                else:
                    bent.append((os.path.basename(script), [os.path.basename(str(x)) for x in a]))
        with with_tool(holds=bool(table["captures"])), mock.patch.object(bakes, "wd", lambda c, n: t.name), \
                mock.patch.object(bakes, "run_tool", lambda c, tool, verb, outs, env=None, extra=(): runs.append((verb if isinstance(verb, str) else verb[0], os.path.basename(outs[0]), env, list(extra)))):
            bakes._boss("made")(Ctx)
        return runs, bent, said

    KIN = {"tool": {"model": "B_TOOL", "motions": {"0": {}, "206": {}}, "captures": {"252": {}, "253": {}}}}

    def test_its_body_and_soras_halves(self):
        runs, bent, said = self.run_boss({"motions": {"0": {}}, "captures": {}, "kin": self.KIN})
        kin = {o: (v, e, x) for v, o, e, x in runs if o.startswith("kin")}
        self.assertEqual({o: (v, x) for o, (v, _e, x) in kin.items()}, {
            "kin_tool_motion.bin": ("bake", []), "kin_tool_pose.bin": ("pose", ["0", "206"]), "kin_tool_model.bin": ("model", []), "kin_tool_skel.txt": ("skel", []),
            "kin_tool_capture_pose.bin": ("pose", ["252", "253"]), "kin_tool_capture_motion.bin": ("bake", [])})
        self.assertEqual(kin["kin_tool_model.bin"][1]["SORABAKE_MODEL"], "KH2/kh2_fifth/original/obj/B_TOOL.mdlx")
        self.assertNotIn("SORABAKE_MODEL", kin["kin_tool_capture_pose.bin"][1], "Sora's own skeleton")
        self.assertIn(("flatten_summon_mset.py", ["B_TOOLM.mset", "capture_tool.mset", "252", "253"]), bent)
        self.assertEqual(said, [])

    def test_one_who_holds_nobody_himself(self):
        """Saix (DATA: no such entry in his .mset): nothing is asked for, nothing is said to be missing. Without slots the flattener would take two of the summons'"""
        runs, bent, said = self.run_boss({"motions": {"0": {}}, "captures": {}, "kin": {}})
        self.assertEqual(([o for _v, o, _e, _x in runs if o.startswith("capture")], [b for b, _a in bent if b.startswith("flatten")], said), ([], [], []))

    def test_who_does_as_before(self):
        runs, bent, _s = self.run_boss({"motions": {"0": {}}, "captures": {"252": {}}, "kin": {}})
        self.assertEqual(([x for _v, o, _e, x in runs if o == "capture_pose.bin"], [b for b, _a in bent if b.startswith("flatten")]), ([["252"]], ["flatten_summon_mset.py"]))


class Effects(unittest.TestCase):
    """the effects of what he makes lie in ITS file: recorded with his, in his pack"""
    def test_recorded(self):
        with with_tool():
            fx = second.fresh_fxrec()
        self.assertEqual((fx.FILES["B_TOOL.a.us"], fx.KEEP["B_TOOL.a.us"]), (("kh2_fifth/original/obj/B_TOOL.a.us", "btool"), [1, 9]))
        j = fx.keep_json()
        self.assertEqual((j["elements"]["btool"], j["tails"]["btool.9"], "btool" in j["optional"], "btool.1" in j["tails"]), ([1, 9], [60], True, False))
        self.assertRegex("obj/B_TOOL.a.us", fx.ONLY)
        self.assertIn("\nobj/B_TOOL.a.us btool\n", fx.record_list())

    def test_the_claymore(self):
        """DATA the PAX of B_EX220_LV99.a.us: nine elements, two of them loops"""
        k = roster.KIN["B_EX220_LV99"]
        self.assertEqual((k.id, k.mset, k.fx, list(k.keep), list(k.loops), list(k.switched), k.capture_roots),
                         (2556, "B_EX220", "bex220", [1, 5, 6, 7, 8, 9, 10, 11, 12], [9, 11], [0, 1, 2], (253, 254)))
        from steps import fxrec
        pre = [ln.split()[1] for ln in fxrec.record_list().splitlines() if ln.startswith("obj/B_EX")]
        self.assertEqual(pre[-5:], ["bex160", "bex220", "bex130", "bex140", "bex400"], "behind everybody whose pictures have their numbers already")

    def test_index(self):
        fx = fxt.boss_effects()
        quad = fx["w_ex010.1"][0][0][0]
        for n, frames, more in (("bmade.7", 20, {}), ("btool.1", 30, {}), ("btool.9", 600, {"loops": 1, "bone": 2}), ("btool.9~60", 80, {"bone": 2})):
            fx[n] = ([[quad]] * frames, dict({"bone": 0}, **more))
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        bake = fxt.make_bake(os.path.join(d, "bake"), fx)
        fxt.write_recipe(bake, json_loops={n: 0 if "~" in n else v[1].get("loops", 0) for n, v in fx.items()})
        b = os.path.join(bake, "out", "boss", "made")
        os.makedirs(b)
        with open(os.path.join(b, "made.json"), "w", encoding="utf-8") as f:
            json.dump({"captures": {}, "fx": {"el": {}}, "kin": {"tool": {"el": {"9": {"loop": True, "total": 100}}, "captures": {"252": {"ft": [[1, 3, [9]]]}}}}}, f)
        kh2 = os.path.join(d, "kh2")
        os.makedirs(kh2)
        fxt.ribbon_files(kh2)
        fxt.ribbon_files(kh2, stem="B_TOOL", hit=(1, 4))
        with with_tool():
            _r, gen, _m = fxt.run_build(bake, os.path.join(d, "addon"), kh2=kh2)
            self.assertEqual(fxsmear.files()["btool"], "obj/B_TOOL.a.us")
        t = fxt.read_index(gen)
        self.assertEqual(t["boss"]["made"]["kin"], {"tool": {"el": {"1": "btool.1", "9": "btool.9"}, "tail": {"9": "btool.9~60"}, "cap": {"252": [[3, 9]]}, "hit": {"3": 19}}})
        self.assertEqual({t["pack_of"][n] for n in ("bmade.7", "btool.1", "btool.9", "btool.9~60")}, {"bmade"})
        self.assertEqual(len(fxt.pack_elems(gen, "bmade")["btool.9"]["frames"]), 200, "two of its own rounds, as a boss's loop")
        self.assertNotIn("kin", t["boss"]["roxas"])


class Gone(unittest.TestCase):
    """what Setup says is missing: the claymore's look and its effects count as Saix's own (tools/Setup.ps1 and tools/deck/player/lacks.py ask with the same words)"""
    def test_asked_for(self):
        import importlib.util
        import subprocess
        spec = importlib.util.spec_from_file_location("lacks", os.path.join(made.REPO, "tools", "deck", "player", "lacks.py"))
        lacks = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(lacks)
        rows = subprocess.run([sys.executable, "-I", "-B", "-c", lacks.BOSS_QUERY, os.path.join(made.REPO, "builder")], capture_output=True, text=True).stdout.splitlines()
        row = {r.split()[1]: r.split() for r in rows}
        self.assertEqual((row["saix"][2], row["saix"][4:]), ("claymore", ["bex160", "bex220"]))
        self.assertEqual((row["roxas"][2], row["roxas"][4:]), ("light,dark", ["bex390", "rxkbl", "rxkbd"]))
        with open(os.path.join(made.REPO, "tools", "Setup.ps1"), encoding="utf-8") as f:
            self.assertIn(lacks.BOSS_QUERY.replace("'", "''"), f.read())


class LoopEnds(unittest.TestCase):
    def test_his_effects_loop_ends(self):
        """gen kin.<name>.el: the ends that the recording holds, as his own elements'"""
        seen = []
        with with_tool(), mock.patch.object(bossdata, "_tails", lambda rows, bake, name, log, prefix: seen.append((name, prefix)) or {9: "with its end"}):
            k = {"tool": {"model": "B_TOOL", "el": {9: {}}}}
            bossdata.kin_tails(k, "bake", "made", None)
        self.assertEqual((k["tool"]["el"], seen), ({9: "with its end"}, [("made", "btool")]))


class Sharp(unittest.TestCase):
    def test_the_claymores_pictures(self):
        r = hd.WHO["boss_saix_claymore"]
        self.assertEqual((r.pkg, r.obj, sorted(r.pics), r.face), ("kh2_fifth", "B_EX220_LV99", [0, 1], None))
        with open(pickhd.LIST, encoding="utf-8") as f:
            self.assertLessEqual(set(hd.files("boss_saix_claymore")), {x[0] for x in json.load(f)["files"]})


BAKES = [b for b in (os.environ.get("GMODSORA_ORG4_BAKE") or "").split(";") if b]


@unittest.skipUnless(BAKES, "no GMODSORA_ORG4_BAKE")
class Real(unittest.TestCase):
    def each(self, check, names=FOUR):
        for b in BAKES:
            for n in names:
                with self.subTest(bake=b, boss=n):
                    check(b, n, os.path.join(b, "out", "boss", n))

    def test_every_model_fits(self):
        def check(_b, n, d):
            p = actor.plan(actor.read_info(d, n))
            self.assertLessEqual(max(len(m["bones"]) for m in p), 128)
            self.assertEqual([m["model"] for m in p], [n] if n == "larxene" else [n, n + "_2"])
        self.each(check)

    def test_the_parts_their_scripts_name_are_there(self):
        """1,108 / 1,109 (Saix 1 to 5, Xigbar 0 to 18) and the triggers 26 / 27 (Xaldin 1 to 7)"""
        def check(_b, n, d):
            have = {g.part for g in skrg.read(os.path.join(d, "model.bin")).groups}
            self.assertLessEqual(set(roster.BOSSES[n].switched), have)
            with open(os.path.join(d, n + ".json"), encoding="utf-8") as f:
                t = json.load(f)
            named = {r[2][0] for ms in [t["motions"], *t["motion_sets"].values()] for m in ms.values() for r in m["ft"] if r[0] in (26, 27)}
            self.assertLessEqual(named, set(roster.BOSSES[n].switched))
            self.assertEqual(bool(t["captures"]), roster.BOSSES[n].holds)
        self.each(check)

    def test_everybodys_table_is_made(self):
        """`capture_roots` are just the captures in which Sora goes somewhere: one named that does not move him costs the whole boss (Xaldin's 254)"""
        def check(b, n, d):
            t = bossdata.table(b, n, log=lambda s: None)
            moves = set(bossdata._roots(os.path.join(d, "capture_motion.bin"))) & set(t["captures"])
            self.assertEqual(({s for s, r in t["captures"].items() if "root" in r}, set(roster.BOSSES[n].capture_roots)), (moves, moves))
        self.each(check)

    def test_the_claymore(self):
        def check(b, n, d):
            have = {g.part for g in skrg.read(os.path.join(d, "kin_claymore_model.bin")).groups}
            self.assertEqual(have, set(roster.KIN["B_EX220_LV99"].switched))
            t = bossdata.table(b, n, log=lambda s: None)["kin"]["claymore"]
            moves = [s for s in sorted(t["captures"]) if s in bossdata._roots(os.path.join(d, "kin_claymore_capture_motion.bin"))]
            self.assertEqual(([s for s in sorted(t["captures"]) if "root" in t["captures"][s]], list(roster.KIN["B_EX220_LV99"].capture_roots)), (moves, moves))
        self.each(check, ("saix",))


if __name__ == "__main__":
    unittest.main()
