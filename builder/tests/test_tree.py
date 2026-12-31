"""Guards the trimmed sorabuild copy (builder/sorabuild/COPIED_FROM.txt): imports resolve, the steps Build-KH2.ps1 asks for
load with all their deps, the C# sources still fit the kit's prebuilt tools, and no binary is in the copy (project decision).

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests
"""
import ast
import json
import os
import re
import shutil
import subprocess
import tempfile
import sys
import unittest

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
SB = os.path.join(BUILDER, "sorabuild")
REPO = os.path.normpath(os.path.join(BUILDER, ".."))
KIT = devpaths.KIT   # our notes "kit" (GMODHearts own kit: tools/Update-Kit.ps1)
KIT_PACKAGES = {"numpy", "PIL"}
TEXT_EXT = {".py", ".cs", ".csproj", ".json", ".txt", ".sh"}   # .sh: fxrec/runfile.sh (fx plan Task 1)
sys.dont_write_bytecode = True
sys.path.insert(0, SB)
import sb  # noqa: E402
import sorabuild  # noqa: E402


def read(p, mode="r"):
    with open(p, mode, **({} if "b" in mode else {"encoding": "utf-8"})) as f:
        return f.read()


def ps_list(name):
    """a $<name> = @('a', 'b') list of tools/Build-KH2.ps1"""
    src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
    m = re.search(r"^\$" + name + r"\s*=\s*@\(([^)]*)\)", src, re.M)
    return re.findall(r"'([^']+)'", m.group(1))


def build_steps():
    """the $Steps list of tools/Build-KH2.ps1 (a failure stops the build)"""
    return ps_list("Steps")


def opt_forms():
    """the $OptForms list (wisdom task 1): forms built after the rest, each one's failure costs only that form"""
    return ps_list("OptForms")


def bosses():
    """the $Bosses list (plan 3 Task 1): bosses built after the forms (step boss_<b>), each one's failure costs only that boss"""
    return ps_list("Bosses")


class OddFolder(unittest.TestCase):
    def test_steps_are_found_in_a_folder_with_brackets(self):
        """relkit review: a player's folder may be named `b [v1]`, which glob reads as a pattern"""
        with tempfile.TemporaryDirectory() as t:
            d = os.path.join(t, "b [v1]", "builder")
            shutil.copytree(BUILDER, d, ignore=shutil.ignore_patterns("__pycache__", "tests"))
            code = "import sys; sys.path[:0] = [sys.argv[1], sys.argv[1] + '/sorabuild']; import sorabuild; print(sorted(sorabuild.load_steps()))"
            r = subprocess.run([sys.executable, "-I", "-B", "-c", code, d], capture_output=True, text=True)
            self.assertIn("sora_model", r.stdout, r.stdout + r.stderr)

    def test_glob_gets_escaped_folders(self):
        for dp, dn, fn in os.walk(BUILDER):
            for f in fn:
                if f.endswith(".py") and "tests" not in dp and "research" not in dp:
                    for ln in read(os.path.join(dp, f)).splitlines():
                        if "glob.glob(" in ln or "glob.iglob(" in ln:
                            self.assertIn("glob.escape(", ln, f)


class Tree(unittest.TestCase):
    def test_all_imports_resolve(self):
        mods = set()
        for dp, dn, fn in os.walk(BUILDER):
            mods.update(f[:-3] for f in fn if f.endswith(".py"))
            mods.update(dn)
        tools = os.path.join(BUILDER, "..", "tools")   # test_public_tree.py tests a tool there
        for d in (tools, os.path.join(tools, "town")):   # (the second is not in a public copy)
            mods.update(f[:-3] for f in (os.listdir(d) if os.path.isdir(d) else ()) if f.endswith(".py"))
        missing = set()
        for dp, dn, fn in os.walk(BUILDER):
            if "__pycache__" in dp:
                continue
            for f in fn:
                if not f.endswith(".py"):
                    continue
                tree = ast.parse(read(os.path.join(dp, f)))
                for n in ast.walk(tree):
                    if isinstance(n, ast.Import):
                        names = [a.name.split(".")[0] for a in n.names]
                    elif isinstance(n, ast.ImportFrom) and n.level == 0 and n.module:
                        names = [n.module.split(".")[0]]
                    else:
                        continue
                    missing |= {(f, m) for m in names if m not in sys.stdlib_module_names and m not in mods and m not in KIT_PACKAGES}
        self.assertEqual(sorted(missing), [])

    def test_form_plrp_rows(self):
        """every form's combo limits come from its OWN plrp row (sorabake's default row is Valor's 0x81)"""
        from steps import bakes
        want = {"valor": "0x81", "wisdom": "0x82", "limit": "0x83", "master": "0x84", "final": "0x85", "anti": "0x86"}
        self.assertEqual({f: bakes.form_env(f).get("SORABAKE_PLRP", "0x81") for f in bakes.FORMS}, want)

    def test_build_steps_load_with_deps(self):
        steps = sorabuild.load_steps({})
        wanted = build_steps()
        self.assertEqual(wanted, ["sora_model", "sora_mp", "sora_hits", "sounds_build", "gmod_skel", "gmod_bodyvol", "form_valor", "form_master"])
        self.assertEqual(opt_forms(), ["wisdom", "limit", "final", "anti", "roxas"])
        self.assertEqual(bosses(), ["roxas", "axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene"])
        self.assertEqual(ps_list("OptSteps"), ["floating"])
        self.assertEqual((ps_list("Costumes"), ps_list("CostumeKb")), (["nm", "xm", "tr", "wi"], ["nm", "tr", "wi"]))
        wanted = wanted + ["form_" + f for f in opt_forms()] + ["boss_" + b for b in bosses()] + ["mob_" + m for m in ps_list("Mobs")] + ps_list("OptSteps")
        wanted += ["costume_" + c for c in ps_list("Costumes")] + ["costume_kb_" + w for w in ps_list("CostumeKb")] + ["costume_voice_" + c for c in ps_list("CostumeVoice")] + ["leap", "board", "gestures"]   # (leap: after the town is fetched, only with its file; board, gestures: on their own line, a WARNING)
        run = sorabuild.order(steps, wanted)   # raises SystemExit on an unknown step or a loop
        self.assertEqual(set(run), set(steps), "a copied step nothing needs (trim it) or a needed one missing")
        outs = {o for n in run for o in steps[n].outputs}
        self.assertTrue({"sora_model.bin", "sora_pose.bin", "sora_motion.bin", "sora_hits.bin", "skel.txt"} <= outs, outs)

    def test_form_valor_step(self):   # GMODHearts drive task 1: the Valor bake
        steps = sorabuild.load_steps({})
        self.assertIn("form_valor", steps)
        self.assertEqual(sorted(steps["form_valor"].outputs),
                         sorted("forms/valor_%s.bin" % k for k in ("model", "pose", "motion", "hits_r", "hits_l")))
        self.assertEqual(set(steps["form_valor"].deps), {"cs_build", "kh2mot"})
        src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
        self.assertIn("'form_valor'", src)
        self.assertIn("'body_valor'", src)

    def test_form_master_step(self):   # GMODHearts master task 2: the Master bake, D334's body windows in the right hit file
        steps = sorabuild.load_steps({})
        self.assertIn("form_master", steps)
        self.assertEqual(sorted(steps["form_master"].outputs),
                         sorted("forms/master_%s.bin" % k for k in ("model", "pose", "motion", "hits_r", "hits_l")))
        self.assertEqual(set(steps["form_master"].deps), {"cs_build", "kh2mot"})
        src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
        for w in ("'form_master'", "'body_master'", "'master_hits_r.bin'"):
            self.assertIn(w, src)

    def test_form_limit_step(self):   # GMODHearts limit task 1: one Keyblade, one hit file with K304's body window in it
        steps = sorabuild.load_steps({})
        self.assertIn("form_limit", steps)
        self.assertEqual(sorted(steps["form_limit"].outputs), sorted("forms/limit_%s.bin" % k for k in ("model", "pose", "motion", "hits")))
        self.assertEqual(set(steps["form_limit"].deps), {"cs_build", "kh2mot"})

    def test_limit_costs_only_limit(self):
        """Limit is in none of the lists whose missing file stops the build; its failure is a WARNING"""
        for n in ("Steps", "Params", "FormBins"):
            self.assertFalse([x for x in ps_list(n) if "limit_" in x or x.endswith("_limit")], n)
        src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
        self.assertIn("WARNING form ${f}:", src)
        self.assertIn("'limit' = 'model', 'pose', 'motion', 'hits'", src)

    def test_form_wisdom_step(self):   # GMODHearts wisdom task 1: no hit file (Wisdom's Keyblade has no hit window)
        steps = sorabuild.load_steps({})
        self.assertIn("form_wisdom", steps)
        self.assertEqual(sorted(steps["form_wisdom"].outputs), sorted("forms/wisdom_%s.bin" % k for k in ("model", "pose", "motion")))
        self.assertEqual(set(steps["form_wisdom"].deps), {"cs_build", "kh2mot"})

    def test_wisdom_costs_only_wisdom(self):
        """Wisdom is not in the lists whose missing file stops the build, and its failure is a WARNING"""
        for n in ("Steps", "Params", "FormBins"):
            self.assertFalse([x for x in ps_list(n) if "wisdom" in x], n)
        src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
        self.assertIn("WARNING form ${f}:", src)

    def test_form_final_step(self):   # GMODHearts final task 1
        steps = sorabuild.load_steps({})
        self.assertIn("form_final", steps)
        kinds = ("model", "pose", "motion", "hits_r", "hits_l")
        self.assertEqual(sorted(steps["form_final"].outputs), sorted("forms/final_%s.bin" % k for k in kinds))
        self.assertEqual(set(steps["form_final"].deps), {"cs_build", "kh2mot"})
        src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
        m = re.search(r"'final' = ([^;}]*)", src)
        self.assertEqual(tuple(re.findall(r"'([^']+)'", m.group(1))), kinds, "every file of the step is copied")

    def test_final_costs_only_final(self):
        """Final is not in the lists whose missing file stops the build, and its failure is a WARNING"""
        for n in ("Steps", "Params", "FormBins"):
            self.assertFalse([x for x in ps_list(n) if "final" in x], n)
        src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
        self.assertIn("WARNING form ${f}:", src)

    def test_form_anti_step(self):   # GMODHearts anti task 1b: his own hit shapes instead of hit files; costs only Anti
        st = sorabuild.load_steps({})["form_anti"]
        self.assertEqual(sorted(st.outputs), ["forms/anti_bodyvol.json", "forms/anti_model.bin", "forms/anti_motion.bin", "forms/anti_pose.bin"])
        self.assertEqual(set(st.deps), {"cs_build", "kh2mot"})
        for n in ("Steps", "Params", "FormBins"):
            self.assertFalse([x for x in ps_list(n) if "anti" in x], n)
        src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
        kinds = re.findall(r"'([^']+)'", re.search(r"'anti' = ([^;}]*)", src).group(1))
        self.assertEqual(sorted("forms/anti_" + (k if "." in k else k + ".bin") for k in kinds), sorted(st.outputs), "every file is copied")

    def test_form_roxas_step(self):   # Roxas skin task 1: his mesh and his own motions; a failure costs only him
        from steps import bakes
        st = sorabuild.load_steps({})["form_roxas"]
        self.assertEqual((st.outputs, set(st.deps)), (["forms/roxas_model.bin", "forms/roxas_pose.bin"], {"cs_build"}))
        self.assertIn("roxas", opt_forms())
        for n in ("Steps", "Params", "FormBins"):
            self.assertFalse([x for x in ps_list(n) if "roxas" in x], n)
        self.assertIn("'roxas' = @('model', 'pose')", read(os.path.join(REPO, "tools", "Build-KH2.ps1")))
        self.assertEqual(bakes.ROXAS["SORABAKE_MODEL"], "P_EX110")

    def test_form_anti_env(self):
        """no Keyblade mesh, his own prty / ptya / plrp rows, the shapes from the extract"""
        from steps import bakes
        e = bakes.form_env("anti", model=True)
        self.assertEqual((e["SORABAKE_MODEL"], e["SORABAKE_PTYA"], e["SORABAKE_PLRP"], e["SORABAKE_KB_NOMESH"]), ("P_EX100_HTLF", 6, "0x86", "1"))
        self.assertFalse([k for k in e if "KB" in k and k != "SORABAKE_KB_NOMESH"])
        calls = []
        old = bakes.run_tool, bakes.kh2mot_env, bakes.wd
        bakes.run_tool, bakes.kh2mot_env, bakes.wd = (lambda c, t, verb, outs, env: calls.append(verb)), (lambda c, *a: {}), (lambda c, n: n)

        class Ctx:
            kh2 = "KH2"
            outp = staticmethod(lambda p: p)
            need = staticmethod(lambda p: None)
            commit = staticmethod(lambda a, b: calls.append((a, b)))
            py = staticmethod(lambda script, *a, **k: calls.append((os.path.basename(script),) + a))
        try:
            bakes._form_anti(Ctx)
        finally:
            bakes.run_tool, bakes.kh2mot_env, bakes.wd = old
        f = "forms/anti_bodyvol.json"
        self.assertEqual(calls, ["bake", "model", "pose", ("bodyvol.py", "--raw", "KH2", f + ".tmp", "P_EX100_HTLF"), (f + ".tmp", f)])

    def test_form_master_hit_env(self):
        """the tool runs of hits mode "lr_fbody": the right file takes the body windows (FBODY), and no run sets RADIUS: pad[0] > 0
        must mean "body window" (combatdata.build_blade rests on it)"""
        import importlib.util
        spec = importlib.util.spec_from_file_location("sbsteps_bakes_t", os.path.join(SB, "steps", "bakes.py"))
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        runs = []
        m.run_tool = lambda ctx, tool, verb, outs, env, extra=(): runs.append((verb, os.path.basename(outs[0]), dict(env)))
        m.kh2mot_env = lambda ctx, *a: {}
        m.alts = lambda ctx: {"A1": "a1", "A2": "a2"}
        m.wd = lambda ctx, n: n

        class Ctx:
            @staticmethod
            def outp(p):
                return p
        m._form("master", "lr_fbody")(Ctx)
        hits = {o: e for v, o, e in runs if v == "hitbake"}
        self.assertEqual(sorted(hits), ["master_hits_l.bin", "master_hits_r.bin"])
        self.assertEqual(hits["master_hits_r.bin"].get("SORABAKE_HIT_FBODY"), "1")
        self.assertNotIn("SORABAKE_HIT_FBODY", hits["master_hits_l.bin"])
        self.assertFalse([e for e in hits.values() if "SORABAKE_HIT_RADIUS" in e])
        self.assertEqual(hits["master_hits_l.bin"]["SORABAKE_KB_JOINT"], "86")

    def test_magibake_step(self):   # GMODHearts magic task 2: params/magi.json after kh2params, checked with the other outputs
        src = read(os.path.join(REPO, "tools", "Build-KH2.ps1"))
        at = src.index("builder\\magibake.py'), '--kh2'")
        self.assertGreater(at, src.index("builder.kh2params"))
        self.assertNotIn("throw \"magibake", src)      # review I1: a WARNING, the rest of the build stands
        self.assertIn("WARNING magic bake failed", src)
        self.assertIn("foreach ($p in $Params) {", src)
        self.assertTrue(os.path.isfile(os.path.join(BUILDER, "magibake.py")))

    def test_tool_files_referenced_exist(self):
        for t in ("sorabake", "partybake", "kh2pick", "trigjson"):
            self.assertTrue(sb.src_files(t), t)
        for f in ("mergebake.py", "merge_hits.py", "mkmset.py", "chestmset.py", "genie_alt.py", "flatten_summon_mset.py",
                  "flatten_summon_mset2.py"):
            self.assertTrue(os.path.isfile(os.path.join(SB, "bakes", f)), f)
        import importlib.util
        spec = importlib.util.spec_from_file_location("sbsteps_sounds_t", os.path.join(SB, "steps", "sounds.py"))
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        for rel in m.MINE_SRC:   # what sounds_mine reads / runs
            self.assertTrue(os.path.isfile(os.path.join(SB, rel)), rel)

    @unittest.skipUnless(os.path.isfile(os.path.join(KIT, "kit.json")), "kit not found")
    def test_kit_tools_fit_the_sources(self):
        kj = json.loads(read(os.path.join(KIT, "kit.json")))
        self.assertEqual(sb.kit_stale(kj, ["sorabake", "partybake", "kh2pick", "trigjson"]), [])

    def test_keyblade_alts_are_kh2_names_only(self):
        for f in ("alt_main.txt", "alt_valor_left.txt"):
            for it in read(os.path.join(SB, "ours", "kb", f)).strip().split(","):
                self.assertRegex(it, r"^\d+=W_EX010(_\w+)?$", f)

    def test_text_files_only(self):
        """project decision: the copy holds source and name/number lists only, no binaries (KH2-derived or not)"""
        bad = []
        for dp, dn, fn in os.walk(BUILDER):
            if "__pycache__" in dp:
                continue
            for f in fn:
                p = os.path.join(dp, f)
                if os.path.splitext(f)[1].lower() not in TEXT_EXT or b"\0" in read(p, "rb"):
                    bad.append(os.path.relpath(p, BUILDER))
        self.assertEqual(bad, [])


if __name__ == "__main__":
    unittest.main()
