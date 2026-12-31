"""tools/deck/player/build.py, the Steam Deck Setup's build, against the PowerShell files it follows (read as text), and its own rules:
the @@ lines, the build key, going on after a stop, stopping.

  <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_deck_build.py        No game files; runs on Windows too.
A step, option or list entry added to Build-KH2.ps1 / Convert-Sora.ps1 fails here until ORDER below and build.py have it."""
import argparse
import ast
import importlib
import io
import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import threading
import time
import unittest

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PLAYER = os.path.join(REPO, "tools", "deck", "player")
sys.path.insert(0, PLAYER)
build = importlib.import_module("build")      # (outside of builder/)
lacks = build.lacks

J = os.path.join
# (what is started, for which kind, no build without it), in Build-KH2.ps1's order. "$x" = a loop over the names of a list
ORDER = [("ident", "disc", 1), ("musicbake --check", "both", 1), ("worksrc", "both", 1), ("unpack", "disc", 1), ("kitmark", "both", 1), ("pickboss", "pc", 0),
         ("sorabuild $Steps", "both", 1), ("kh2params $Params", "both", 1), ("magibake", "both", 0), ("sorabuild form_$f", "both", 0), ("kh2params body_$f", "both", 0),
         ("sorabuild boss_$b", "both", 0), ("pickhd", "pc", 0), ("pickcostumes", "both", 0), ("sorabuild costume_$c", "both", 0), ("sorabuild costume_kb_$c", "both", 0),
         ("sorabuild costume_voice_$c", "both", 0), ("sorabuild $s", "both", 0), ("picklooks", "both", 0), ("picklooks --faces", "disc", 0), ("hudbake", "both", 0),
         ("glassbake --pick", "both", 0), ("glassbake", "both", 0), ("wallfx", "both", 0), ("pickdecks", "both", 0), ("sorabuild board", "both", 0), ("pickgestures", "both", 0), ("sorabuild gestures", "both", 0),
         ("picktown", "both", 0),
         ("bake", "both", 0), ("sorabuild leap", "both", 0), ("conposes", "disc", 0), ("musicbake", "both", 0)]
CONVERT = [("kh2mot", "pc", 1), ("fxrec", "both", 0), ("compile", "both", 1)]
OWN = ["wine", "studiomdl"]                           # build.py's own first steps (its docstring)
NOT_USED = {"--files", "--extras",                    # roster.py is asked, not started as a step (Build.roster)
            "--full",                                  # -VerifyIso: a developer's
            "--scale", "--no-compile", "--no-kb-sounds", "--ps2-sfx-stereo", "--no-phys"}      # Convert-Sora's switches that Setup.ps1 never gives


def text_of(p):
    with open(p, encoding="utf-8-sig") as f:
        return f.read()


def ps(name):
    """a PowerShell file without its comments"""
    with open(J(REPO, "tools", name), encoding="utf-8-sig") as f:
        return "\n".join(re.sub(r"(^|\s)#(?![^'\"]*['\"]\s*[,)]).*$", "", ln) if not re.search(r"'# P_EX100|'\^# P_EX100", ln) else ln for ln in f.read().splitlines())


def statement(text, at):
    """from `at` to where its brackets are closed again and the line ends"""
    n, i = 0, at
    while i < len(text) and not (text[i] == "\n" and n <= 0):
        n += (text[i] in "([{") - (text[i] in ")]}")
        i += 1
    return text[at:i]


def plan(kind, **k):
    a = argparse.Namespace(kind=kind, repo=J("R"), kit="K", work="W", studiomdl="G/bin/win64/studiomdl.exe", wine="P/files/bin/wine", image="KH2/Image/en",
                           exe="KH2/x.exe" if kind == "pc" else "", iso="d.iso" if kind == "disc" else "", no_music=False, plan=True)
    for n, v in k.items():
        setattr(a, n, v)
    return build.Build(a, None).steps()


def called(argv):
    """a step of the plan in ORDER's words"""
    if "-c" in argv:
        boot = argv[argv.index("-c") + 1]
        m = re.search(r"run_module\('builder\.(?:gmod\.)?(\w+)'", boot).group(1)
        if m != "kh2params":
            return m
        last = argv[-1]
        return "kh2params " + ("$Params" if argv[-len(build.PARAMS):] == list(build.PARAMS) else re.sub(r"^body_\w+$", "body_$f", last))
    n = os.path.basename(next(x for x in argv if x.endswith(".py")))[:-3]
    if n == "sorabuild":
        rest = argv[argv.index("--config") + 2:]
        if rest == list(build.STEPS):
            return "sorabuild $Steps"
        s, = rest
        for pre, var in (("form_", "$f"), ("boss_", "$b"), ("mob_", "$b"), ("costume_kb_", "$c"), ("costume_voice_", "$c"), ("costume_", "$c")):
            if s.startswith(pre):
                return "sorabuild %s%s" % ("boss_" if pre == "mob_" else pre, var)
        return "sorabuild " + ("$s" if s in build.OPT_STEPS else s)
    return n + next((" " + o for o in ("--check", "--pick", "--faces") if o in argv and (n, o) in (("musicbake", "--check"), ("glassbake", "--pick"), ("picklooks", "--faces"))), "")


def in_powershell():
    """Build-KH2.ps1's programs as ORDER has them: [(name, stops the build)]"""
    text = ps("Build-KH2.ps1")
    alias = {"$sbpy": "'sorabuild.py'", "$glass": "'glassbake.py'", "$kpBoot": "'kh2params.py'", "$hudArgs": "'hudbake.py'", "$musArgs": "'musicbake.py'", "$idArgs": "'ident.py'"}
    out, at = [], [m.start() for m in re.finditer(r"Invoke-(?:Logged \$log|PyOut (?=[@$]))", text)]
    for i, a in enumerate(at):
        s = statement(text, a)
        after = text[a + len(s):min(at[i + 1] if i + 1 < len(at) else len(text), a + len(s) + 500)]
        for k, v in alias.items():
            s = s.replace(k, v)
        n = re.search(r"(\w+)\.py['\"]", s).group(1)
        if n == "sorabuild":
            r = re.search(r"\$cfgPath(?:, |\) \+ )(.+?)\)?$", s).group(1)
            n += " " + ("$Steps" if r.startswith("$Steps") else "boss_$b" if "'mob'" in r else r.strip("\"')"))
        elif n == "kh2params":
            n += " $Params" if "$Params" in s else " body_$f"
        else:
            n += next((" " + o for o in ("--check", "--pick", "--faces") if "'%s'" % o in s), "")
        if n not in [x for x, _ in out]:
            out.append((n, bool(re.search(r"\bthrow \"|Stop-Input|exit 2", after.split("$null = ")[0].split("foreach (")[0]))))
    return out


class AgainstPowerShell(unittest.TestCase):
    def test_build_kh2_has_no_step_that_is_not_listed(self):
        self.assertEqual([n for n, _ in in_powershell()], [n for n, _, _ in ORDER])

    def test_what_stops_the_build(self):
        have = dict(in_powershell())
        for n, _, stops in ORDER:
            if n != "musicbake":      # (the last one: the checks of the outputs follow it)
                self.assertEqual(have[n], bool(stops), n)

    def test_the_plan_has_that_order(self):
        for kind in ("disc", "pc"):
            steps = plan(kind)
            self.assertEqual([s["name"] for s in steps[:2]], OWN)
            first, second = ([s for s in steps[2:] if s["stage"] == g] for g in (1, 2))
            for got, want in ((first, ORDER), (second, CONVERT)):
                names = list(dict.fromkeys(called(s["argv"]) for s in got))
                self.assertEqual(names, [n for n, k, _ in want if k in ("both", kind)])
                fatal = {called(s["argv"]) for s in got if s["fatal"]}
                self.assertEqual(fatal, {n for n, k, f in want if f and k in ("both", kind)})

    def test_convert_sora_has_no_step_that_is_not_listed(self):
        text = ps("Convert-Sora.ps1")
        runs = re.findall(r"& \$py @(\w+)", text)
        self.assertEqual(runs, ["motArgs", "fxArgs", "pyArgs"])
        self.assertEqual(re.findall(r"run_module\('builder\.gmod\.(\w+)'", text), ["compile", "kh2mot"])
        self.assertIn("steps\\fxrec.py", text)

    def test_every_option_is_there(self):
        for name, stage in (("Build-KH2.ps1", 1), ("Convert-Sora.ps1", 2)):
            want = set(re.findall(r"'(--[\w-]+)'", ps(name))) - NOT_USED
            have = {x for kind in ("disc", "pc") for s in plan(kind)[2:] if s["stage"] == stage for x in s["argv"] if x.startswith("--")}
            self.assertEqual(have, want, name)

    def test_the_lists(self):
        text = ps("Build-KH2.ps1")

        def lst(name):
            return tuple(re.findall(r"'([^']+)'", re.search(r"(?m)^\$%s\s*= (@\([^)]*\))" % name, text).group(1)))
        for name, have in (("Steps", build.STEPS), ("Params", build.PARAMS), ("Bins", build.BINS), ("FormBins", build.FORM_BINS), ("OptForms", build.OPT_FORMS), ("Bosses", build.BOSSES),
                           ("Mobs", build.MOBS), ("OptSteps", build.OPT_STEPS), ("Costumes", build.COSTUMES), ("CostumeKb", build.COSTUME_KB), ("CostumeVoice", build.COSTUME_VOICE)):
            self.assertEqual(have, lst(name), name)
        names = re.findall(r"(?m)^\$(\w+)\s*= @[({]", text)
        self.assertEqual(sorted(names), sorted(["Steps", "Params", "Bins", "FormBins", "OptForms", "OptKinds", "Bosses", "Mobs", "OptSteps", "Costumes", "CostumeKb", "CostumeVoice",
                                                "CostumeName", "CostumeKbName"]))      # a new list: it belongs into build.py too
        kinds = re.search(r"(?s)^\$OptKinds = @\{(.*?)\}", text[text.index("$OptKinds"):]).group(1)
        kinds = {m[0]: tuple(re.findall(r"'([^']+)'", m[1])) for m in re.findall(r"'(\w+)' = (@\([^)]*\)|[^;]*)", kinds)}
        self.assertEqual(build.OPT_KINDS, kinds)
        for name, have in (("CostumeName", lacks.COSTUMES), ("CostumeKbName", lacks.COSTUME_KB)):
            self.assertEqual(have, dict(re.findall(r"'(\w+)' = '([^']+)'", re.search(r"(?m)^\$%s = @\{(.*)\}" % name, text).group(1))))
        self.assertEqual(int(re.search(r"(?m)^\$SkelBones = (\d+)", text).group(1)), build.SKEL_BONES)

    def test_the_checks(self):
        """a check added to Build-KH2.ps1 needs one here: how many reasons it has to stop once it builds"""
        text = ps("Build-KH2.ps1")
        self.assertEqual(sorted(re.findall(r'throw "([^"$(]*)', text)),
                         sorted(["PS2 unpack failed ", "kitmark failed ", "sorabuild failed ", "sorabuild failed ", "kh2params failed ", "no sounds at ", "no sound data at ", "", "forms\\", "no ",
                                 "params\\", "skel.txt: unexpected header '", "skel.txt: header "]))
        common = text_of(J(REPO, "tools", "Common.ps1"))
        self.assertEqual(build.ACCEPTED, dict(re.findall(r"'([0-9A-F]{40})' = '(\w+)'", re.search(r"(?m)^\$Kh2Accepted = (.*)$", common).group(1))))
        self.assertIn("'%s'" % build.EXE_NAME, common)
        self.assertIn("'%s'" % build.MARK, common)
        self.assertIn(build.MARK_TEXT.strip(), common)

    def test_the_words_at_the_end_are_setups(self):
        setup = text_of(J(REPO, "tools", "Setup.ps1")).replace("''", "'")
        tree = ast.parse(text_of(J(PLAYER, "lacks.py")))
        fn = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == "words")
        fn.body = fn.body[1:]      # (its docstring)
        n = 0
        for s in ast.walk(fn):
            if isinstance(s, ast.Constant) and isinstance(s.value, str):
                for part in re.split(r"%[sd]", s.value):
                    if len(part.strip()) >= 12 and " " in part.strip():
                        n += 1
                        self.assertIn(part.strip(" (."), setup)
        self.assertGreater(n, 40)
        said = len(re.findall(r"Say-Note", setup[setup.index("$noFx = -not"):setup.index("if ($townNew -and")]))
        self.assertEqual(said, 17)      # a new note there: lacks.py needs it too

    def test_a_bosss_own_room(self):
        """each boss whose room has a file of its own is named when he is in the build and it is not; Setup.ps1 has the same names"""
        sys.path.insert(0, J(REPO, "builder"))
        from gmod import arenadata
        self.assertEqual(lacks.OWN_ROOM, arenadata.OWN)
        said = re.search(r"foreach \(\$n in ('.*?')\) \{ if \(\(Test-Path -LiteralPath \"\$gen\\boss_\$n", text_of(J(REPO, "tools", "Setup.ps1")))
        self.assertEqual(tuple(re.findall(r"'(\w+)'", said.group(1) if said else "")), arenadata.OWN)
        with tempfile.TemporaryDirectory() as t:
            gen = J(t, "lua", "kh2sora", "gen")
            os.makedirs(gen)

            def put(n, s=""):
                with open(J(gen, n + ".lua"), "w") as f:
                    f.write(s)
            put("arena", "return {v=1,axel={r=830},roxas={r=1250}}")
            rooms = lambda: lacks.find(t, REPO, sys.executable)["arena"]   # noqa: E731
            self.assertEqual(rooms(), [])
            for n in arenadata.OWN:
                put("boss_" + n)
            self.assertEqual(rooms(), [("room", n.capitalize()) for n in arenadata.OWN])
            for n in arenadata.OWN:
                if n != "xigbar":
                    put("arena_" + n)
            self.assertEqual(rooms(), [("room", "Xigbar")])


class Parts(unittest.TestCase):
    def test_no_music(self):
        s = [x["argv"] for x in plan("disc", no_music=True) if x["name"].startswith("music")]
        self.assertEqual([v[v.index("--music") + 1] for v in s], ["none", "none"])

    def test_a_line_of_the_plan_never_names_the_players_folders_as_a_place_to_write(self):
        for kind in ("disc", "pc"):
            for s in plan(kind):
                for o in ("--out", "--work", "--dst"):
                    if o in s["argv"]:
                        self.assertTrue(s["argv"][s["argv"].index(o) + 1].startswith("W"), s)

    def test_sorabuilds_list_is_read(self):
        with tempfile.TemporaryDirectory() as t:
            cfg = J(t, "c.json")
            with open(cfg, "w") as f:
                json.dump({"kit": J(t, "kit"), "kh2": J(t, "kh2"), "source": "ps2", "out": J(t, "out"), "work": J(t, "work"), "fx": "fxrec", "sounds": "recipe", "pose": "emu"}, f)
            r = subprocess.run([sys.executable, "-I", "-B", J(REPO, "builder", "sorabuild", "sorabuild.py"), "--config", cfg, "--list"], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            st = build.list_states(r.stdout)
            self.assertEqual(len(st), len([ln for ln in r.stdout.splitlines() if " deps=" in ln]))
            for n in (*build.STEPS, *("form_" + f for f in build.OPT_FORMS), "board", "gestures", "leap"):
                self.assertFalse(st[n][0], n)
            self.assertIn("cs_build", {d for n in st for d in st[n][1]})

    def test_how_far(self):
        self.assertEqual(build.progress("[progress] 5/19 sora_base 3.0 s"), 5 / 19)
        self.assertIsNone(build.progress("convert: x"))
        r = build.Recorder()
        self.assertIsNone(r("recordall: 60 files (0 heavy, run alone), 1 at a time, code x"))
        self.assertAlmostEqual(r("FILE obj/M_EX010.a.us             mex010         ok (1 s)"), 1 / 66)
        self.assertTrue(r.clean)
        r("recordall: WARNING obj/X (x) could not be recorded: left out")
        self.assertFalse(r.clean)
        c = build.Compiler(argparse.Namespace(v=argparse.Namespace(words="")))
        f = [c(x) for x in ("convert: root motion x", "convert: a", "convert: fx: ok", 'convert: run "/a b/studiomdl.exe" -game x', "convert: run /a/studiomdl.exe -game x")]
        self.assertIsNone(c("  | a line of studiomdl's"))
        self.assertEqual([x for x in f if x], sorted(x for x in f if x))
        self.assertEqual(c.b.v.words, "Making the models")

    def test_the_marks_of_the_long_steps_are_setups(self):
        setup = text_of(J(REPO, "tools", "Setup.ps1"))
        for s in (r"^convert: root motion", r"^convert: (?:fx: (?:ok|no fx)$|WARNING fx: )", r"^convert: run .*\\studiomdl\.exe", r"^recordall: (\d+) files\b", r"^FILE \S+\s+\S+\s+ok\b"):
            self.assertIn(s, setup)

    def test_the_environment_is_small_and_ours(self):
        a = argparse.Namespace(kit="K", work="W", wine="P/wine")
        e = build.environment(a, "GMODHEARTS_BUILD=W", J("W", "pfx"))
        self.assertEqual(e["GMODHEARTS_BUILD"], "W")
        self.assertFalse({"DISPLAY", "WAYLAND_DISPLAY", "LD_PRELOAD", "STEAM_COMPAT_DATA_PATH"} & set(e))
        for k in ("HOME", "TMPDIR", "WINEPREFIX", "GMODHEARTS_WINEPREFIX"):
            self.assertTrue(e[k].startswith("W"), k)
        self.assertEqual(build.quote("a'b c"), "'a'\\''b c'")


class Lines(unittest.TestCase):
    """what setup.py reads"""
    def setUp(self):
        self.o = io.StringIO()
        self.v = build.Voice(self.o)

    def said(self):
        return [json.loads(ln[2:]) for ln in self.o.getvalue().splitlines() if ln.startswith("@@")]

    def test_a_part_never_goes_back(self):
        for f in (0.0, 0.5, 0.2, 0.5, 1.7):
            self.v.part(1, f, "x")
        self.v.part(2, 0.1, "y")
        self.assertEqual([(m["stage"], m["frac"]) for m in self.said()], [(1, 0.0), (1, 0.5), (1, 1.0), (2, 0.1)])
        self.assertEqual(set(self.said()[0]), {"t", "stage", "frac", "say"})

    def test_one_line_of_ascii(self):
        self.v.tell("note", say="Pfad ä\nzwei")
        self.v.line("@@ a program's own")
        out = self.o.getvalue()
        self.assertTrue(out.isascii())
        self.assertEqual(self.said(), [{"t": "note", "say": "Pfad ä\nzwei"}])
        self.assertEqual(len(out.splitlines()), 2)

    def test_alive_when_nothing_moves(self):
        v = build.Voice(self.o, quiet=0.5)
        v.start()
        time.sleep(3.3)
        v.end()
        self.assertIn({"t": "alive"}, self.said())
        self.assertLess(build.QUIET_S + 1, 20)

    def test_nobody_listens(self):
        class Shut(io.StringIO):
            def write(self, s):
                raise BrokenPipeError()
        v = build.Voice(Shut())
        v.tell("alive")
        self.assertTrue(v.gone)


class Stopping(unittest.TestCase):
    def test_ours_by_the_tag_alone(self):
        with tempfile.TemporaryDirectory() as t:
            for pid, env in (("7", b"A=1\0GMODHEARTS_BUILD=/w\0"), ("8", b"GMODHEARTS_BUILD=/w2\0"), ("9", b"X=GMODHEARTS_BUILD=/w\0"), ("10", b"GMODHEARTS_BUILD=/w\0B=2"), ("self", b"")):
                os.makedirs(J(t, pid))
                with open(J(t, pid, "environ"), "wb") as f:
                    f.write(env)
            os.makedirs(J(t, "11"))      # gone in between
            self.assertEqual(sorted(build.ours("GMODHEARTS_BUILD=/w", t, me=1)), [7, 10])
            self.assertEqual(build.ours("GMODHEARTS_BUILD=/w", t, me=7), [10])

    def test_asked_first_then_killed(self):
        living, sent = {5, 6}, []
        KILL = getattr(signal, "SIGKILL", 9)

        def kill(p, s):
            sent.append((p, int(s)))
            if p == 5 or int(s) == int(KILL):
                living.discard(p)
        old = getattr(signal, "SIGKILL", None)
        if old is None:
            signal.SIGKILL = KILL
        try:
            self.assertTrue(build.end_all("t", 5, grace=0.4, find=lambda tag: sorted(living), kill=kill))
        finally:
            if old is None:
                del signal.SIGKILL
        self.assertEqual(sent[0], (5, int(signal.SIGTERM)))
        self.assertEqual(sent[-1], (6, int(KILL)))
        self.assertIn((6, int(signal.SIGTERM)), sent)

    def test_in_time(self):
        self.assertLess(build.STOP_S + 6 + 2, 20)


class Made(build.Build):
    """a build whose programs are played: each leaves the files it would"""
    fail, stop_at, ran = (), None, None

    def _run(self, argv, move, watch):
        n = self.name
        self.ran.append((n, argv))
        if n == self.stop_at:
            self.stop.set()
            raise build.Stopped()
        if n in self.fail:
            self.heard("something went wrong", move, watch)
            return 1
        put = lambda *p, text="x": build.write(J(*p), text)  # noqa: E731
        out = lambda k: argv[argv.index(k) + 1]  # noqa: E731
        if n == "wine":
            os.makedirs(J(self.pfx, "drive_c", "windows"))
        elif n == "studiomdl":
            put(self.game, "models", "gmodhearts_probe", "box.mdl")
        elif n == "ident":
            self.heard("PS2 SLPM-66675 VER 1.01 KH2.IDX " + "a" * 40, move, watch)
        elif n == "unpack":
            put(self.kh2, "ps2_banks.json")
        elif argv[3].endswith("sorabuild.py"):
            for s in argv[argv.index("--config") + 2:]:
                self.world["done"].add(s)
                if s == "sora_model":
                    for f in [*build.BINS, *("forms/" + b for b in build.FORM_BINS)]:
                        put(self.sbout, f)
                    put(self.sbout, "skel.txt", text="# P_EX100: 228 bones\n" + "".join("%d a\n" % i for i in range(228)))
                    for f in ("sounds/kh2_sfx/se/a.wav", "sounds/kh2_sfx/voice/a.wav", "sounds_recipe.json", "sounds/mined/kh2_sounds.kh.json"):
                        put(self.bw, f)
                f = s[5:]
                if s.startswith("form_") and f in build.OPT_KINDS:
                    for k in build.OPT_KINDS[f]:
                        put(self.sbout, "forms", "%s_%s" % (f, k) if "." in k else "%s_%s.bin" % (f, k))
                if s.startswith(("boss_", "mob_")):
                    put(self.sbout, "boss", s.split("_", 1)[1], "model.bin")
        elif n in ("params",) or n.startswith("body_"):
            for p in argv[argv.index("--out") + 2:]:
                put(out("--out"), "params", p + ".json")
        elif n == "town":
            put(out("--out"), "made.json")
        elif n == "music":
            put(out("--out"), "music.json")
        elif n == "conposes":
            put(out("--out"))
        elif n == "fxrec":
            put(out("--out"), "kh2_fx.bin")
            put(out("--out"), "kh2_fx.json")
        elif n == "compile":
            put(self.addon, "models", "kh2sora", "sora_body.mdl")
            put(self.addon, "lua", "kh2sora", "gen", "combat.lua")
        return 0

    def run(self, name, *a, **k):
        self.name = name
        return super().run(name, *a, **k)

    def left(self, names):
        return [n for n in names if not (self.resume and n in self.world["done"])]

    def rm(self, *p):
        if J(*p) == self.done and not self.dry:
            self.world["done"].clear()
        super().rm(*p)

    def roster(self, what, b):
        return ["model.bin"] if what == "--files" else []


class Flow(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        t = self.t.name
        for f in ("kit/python/python.exe", "kit/kit.json", "kit/dotnet/dotnet", "kit/vgmstream/vgmstream-cli", "kit/wine/winrun.sh", "kit/tools/kh2mot/kh2mot", "repo/builder/sorabuild/sorabuild.py",
                  "repo/builder/sorabuild/kit/kh2_files_ps2.json", "repo/builder/tests/test_x.py", "gmod/bin/win64/studiomdl.exe", "proton/files/bin/wine", "games/d.iso"):
            build.write(J(t, *f.split("/")), "x")
        self.world = {"done": set()}
        self.notes = lacks.notes
        lacks.notes = lambda *a, **k: ["(A note.)"]

    def tearDown(self):
        lacks.notes = self.notes
        self.t.cleanup()

    def start(self, fail=(), stop_at=None, **k):
        """-> (how it ended, the steps that ran, the build)"""
        t = self.t.name
        a = argparse.Namespace(kind="disc", repo=J(t, "repo"), kit=J(t, "kit"), work=J(t, "w"), studiomdl=J(t, "gmod", "bin", "win64", "studiomdl.exe"), wine=J(t, "proton", "files", "bin", "wine"),
                               image="", exe="", iso=J(t, "games", "d.iso"), no_music=False, plan=False)
        for n, v in k.items():
            setattr(a, n, v)
        self.o = io.StringIO()
        b = Made(a, build.Voice(self.o))
        b.fail, b.stop_at, b.ran, b.world = fail, stop_at, [], self.world
        try:
            b.go()
            end = "done"
        except build.Stopped:
            end = "stopped"
        except build.Failed as e:
            end = b.failed_words(e)
        finally:
            for f in (b.v.log, getattr(b, "lock", None)):
                if f:
                    f.close()
        return end, [n for n, _ in b.ran], b

    def made(self):
        p = J(self.t.name, "w", "addon-made.json")
        return json.loads(text_of(p)) if os.path.isfile(p) else None

    def test_a_whole_build_and_then_nothing_to_do(self):
        end, ran, b = self.start()
        self.assertEqual(end, "done")
        self.assertEqual(ran, [s["name"] for s in plan("disc") if s["name"] not in ("faces", "leap")])      # (no PC copy; the tram's file is not in this one)
        m = self.made()
        self.assertEqual(set(m), {"key", "kind", "music", "warnings"})
        self.assertEqual((m["key"], m["kind"], m["music"], m["warnings"]), (b.build_key(), "disc", True, ["(A note.)"]))
        self.assertTrue(os.path.isdir(J(b.bake, "town")))
        self.assertFalse(os.path.exists(b.tmp))
        end, ran, _ = self.start()
        self.assertEqual((end, ran), ("done", []))
        self.assertIn("(A note.)", self.o.getvalue())      # said again

    def test_another_game_builder_or_switch_builds_anew(self):
        self.start()
        k = self.made()["key"]
        t = self.t.name
        build.write(J(t, "repo", "builder", "tests", "test_x.py"), "other")
        self.assertEqual(self.start()[1], [])      # the tests are no part of it
        build.write(J(t, "repo", "builder", "new.py"), "other")
        self.assertIn("sora_model", self.start()[1])
        self.assertNotEqual(self.made()["key"], k)
        self.assertIn("sora_model", self.start(no_music=True)[1])
        self.assertFalse(self.made()["music"])
        os.utime(J(t, "games", "d.iso"), (5, 5))
        self.assertIn("unpack", self.start(no_music=True)[1] + ["unpack"])
        self.assertEqual(self.start(no_music=True)[1], [])

    def test_goes_on_after_a_stop(self):
        whole = [s["name"] for s in plan("disc") if s["name"] not in ("faces", "leap")]
        end, ran, b = self.start(stop_at="music")
        self.assertEqual(end, "stopped")
        self.assertIsNone(self.made())
        self.assertFalse(os.path.exists(b.bake))      # never a half one
        end, ran, b = self.start(stop_at="compile")
        self.assertEqual(end, "stopped")
        self.assertFalse({"wine", "unpack", "sora_model", "form_final", "boss_axel", "board", "town", "conposes"} & set(ran), ran)
        self.assertTrue({"music", "fxrec", "hudbake", "body_final"} <= set(ran))
        end, ran, b = self.start()
        self.assertEqual((end, ran), ("done", ["studiomdl", "compile"]))
        self.assertEqual(self.start()[1], [])
        self.assertTrue(set(ran) < set(whole))

    def test_a_part_that_fails_costs_only_itself(self):
        end, ran, b = self.start(fail=("form_wisdom", "hudbake", "town", "conposes", "music", "fxrec"))
        self.assertEqual(end, "done")
        self.assertIn("compile", ran)
        self.assertNotIn("body_wisdom", ran)
        self.assertFalse(os.path.exists(J(b.bake, "out", "forms", "wisdom_model.bin")))
        self.assertTrue(os.path.exists(J(b.bake, "out", "forms", "limit_model.bin")))
        self.assertIn("WARNING form wisdom", self.o.getvalue())

    def test_a_boss_that_fails_is_tried_again(self):
        self.assertEqual(self.start(fail=("boss_axel",))[0], "done")
        self.world["done"].discard("boss_axel")
        end, ran, _ = self.start()
        self.assertIn("boss_axel", ran)
        self.assertNotIn("boss_roxas", ran)
        self.assertEqual(self.start()[1], [])

    def test_without_it_there_is_no_build(self):
        for n in ("worksrc", "kitmark", "sora_model", "params", "compile"):
            end, ran, _ = self.start(fail=(n,))
            self.assertIn("did not work", end, n)
            self.assertEqual(ran[-1], n)
            self.assertIsNone(self.made())
        self.assertIn("Proton could not be started", self.start(fail=("wine",), wine=J(self.t.name, "gmod", "bin", "win64", "studiomdl.exe"))[0])

    def test_only_a_folder_of_ours(self):
        build.write(J(self.t.name, "w", "gmod", "my.txt"), "mine")
        end, ran, _ = self.start()
        self.assertIn("did not make", end)
        self.assertEqual(ran, [])
        self.assertEqual(build.read(J(self.t.name, "w", "gmod", "my.txt")), "mine")
        self.assertIn("only read", self.start(work=J(self.t.name, "kit", "w"))[0])
        self.assertIn("only read", self.start(work=J(self.t.name, "gmod", "garrysmod"))[0])

    def test_the_drive_is_full(self):
        _, _, b = self.start()
        b.v.log = None
        b.heard("OSError: [Errno 28] No space left on device", None, None)
        self.assertIn("drive is full", b.failed_words(build.Failed("x")))


@unittest.skipUnless(sys.platform.startswith("linux"), "processes of Linux")
class RealStop(unittest.TestCase):
    def test_a_stop_ends_the_whole_tree(self):
        with tempfile.TemporaryDirectory() as t:
            a = argparse.Namespace(kind="disc", repo=t, kit=t, work=t, studiomdl="s", wine="w", image="", exe="", iso="i", no_music=False)
            b = build.Build(a, build.Voice(io.StringIO()))
            threading.Timer(1.0, b.stop.set).start()
            t0 = time.time()
            with self.assertRaises(build.Stopped):
                b.run("x", "x", ["-c", "trap '' TERM; setsid sleep 600 & (trap '' TERM; while :; do sleep 1; done) & wait"], prog="/bin/sh")
            self.assertGreaterEqual(len(build.ours(b.tag)), 3)
            self.assertTrue(build.end_all(b.tag, b.child.pid))
            self.assertLess(time.time() - t0, 15)
            self.assertEqual(build.ours(b.tag), [])
            b.child.wait()
            b.child.stdout.close()


class TheKit(unittest.TestCase):
    def test_the_builder_knows_the_kits_vgmstream(self):
        """(2026-12-28: the kit had a new one, the sound step refused it on every Deck)"""
        root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
        kit = re.search(r'^VGMSTREAM = "([0-9a-f]{64})"', open(os.path.join(root, "tools", "deck", "mklinuxkit.py"), encoding="utf-8").read(), re.M).group(1)
        self.assertIn(kit, open(os.path.join(root, "builder", "sorabuild", "sounds", "build_sounds.py"), encoding="utf-8").read())


if __name__ == "__main__":
    unittest.main()
