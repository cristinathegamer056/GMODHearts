"""The Steam Deck Setup's build: Build-KH2.ps1's and Convert-Sora.ps1's order in Python, started by setup.py. This text is what both agree on.
  python3 -I -B build.py --kind pc|disc --repo R --kit K --work W --studiomdl <GMod>/bin/win64/studiomdl.exe --wine <Proton>/files/bin/wine
     pc:   --image <KH2>/Image/<lang> --exe "<KH2>/KINGDOM HEARTS II FINAL MIX.exe"
     disc: --iso <iso> [--image <KH2>/Image/<lang>: a PC copy, only for the portraits in HD]
     [--no-music] [--plan: print the steps as JSON, do nothing]
Makes W/addon/kh2sora (what Convert-Sora -Out gives) and, last, W/addon-made.json. Writes only in W; the games, the kit and the repo are read.
stdout: lines "@@" + one-line JSON for setup.py, all else is log text (also in W/logs/build.log):
  {"t":"part","stage":1|2,"frac":0..1,"say":".."}  frac of that stage, never back     {"t":"alive"}  nothing moved for a while
  {"t":"note","say":".."}  to tell at the end                                         {"t":"fail","say":"what, and what to do","log":"<path>"}
Exit 0 done, 1 failed, 3 stopped (SIGTERM, SIGINT, SIGHUP, or nobody reads stdout any more): then nothing of it is left running.
builder/tests/test_deck_build.py holds the order, options and lists against the two PowerShell files: a step added there comes here too.

Other than on Windows, on purpose:
- No heavy lock (a tool for our own PC): one lock for each work folder, W/build.lock.
- A step that a stopped build had finished is not made again (Build-KH2 names most steps, and sorabuild always runs a named one). Whether one is
  finished sorabuild says itself (--list). The town, the music and the disc's poses, minutes each, stay in <bake>.tmp for the next start; so do the effects.
- Two steps of its own before all others: the private Windows folder of Proton (W/pfx), and one small box through the player's studiomdl. A Proton
  or a studiomdl that does not start is known in the first minute, not after an hour.
- studiomdl gets a game folder of ours (W/game), so it never writes into the player's.
- Every program gets a small environment of our own: home and temporary files in W, no screen, nothing of Steam's."""
import argparse
import hashlib
import json
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lacks  # noqa: E402

J = os.path.join
EXE_NAME = "KINGDOM HEARTS II FINAL MIX.exe"
ACCEPTED = {"2548F1191FE6587A34947952763CE6BB4F3B5C1A": "Steam", "F9758C7782C4DD03C5BF8A4BCCE9D897CB21CD62": "Epic"}     # Common.ps1 $Kh2Accepted
# ---- Build-KH2.ps1's lists (what they mean is said there)
STEPS = ("sora_model", "sora_mp", "sora_hits", "sounds_build", "gmod_skel", "gmod_bodyvol", "form_valor", "form_master")
PARAMS = ("sstm", "prty", "fmab", "cmd", "item", "atkp", "fmlv", "lvup", "plrp", "bons", "btlv", "limt", "sumn", "magc", "body_sora", "body_valor", "body_master")
BINS = ("sora_model.bin", "sora_pose.bin", "sora_motion.bin", "sora_hits.bin", "sora_bodyvol.json")
FORM_BINS = ("valor_model.bin", "valor_pose.bin", "valor_motion.bin", "valor_hits_r.bin", "valor_hits_l.bin",
             "master_model.bin", "master_pose.bin", "master_motion.bin", "master_hits_r.bin", "master_hits_l.bin")
OPT_FORMS = lacks.FORMS
OPT_KINDS = {"wisdom": ("model", "pose", "motion"), "limit": ("model", "pose", "motion", "hits"), "final": ("model", "pose", "motion", "hits_r", "hits_l"),
             "anti": ("model", "pose", "motion", "bodyvol.json"), "roxas": ("model", "pose")}
BOSSES = ("roxas", "axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene")
MOBS = ("shadow", "dusk", "soldier", "neoshadow", "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer")
OPT_STEPS = ("floating",)
COSTUMES, COSTUME_KB, COSTUME_VOICE = ("nm", "xm", "tr", "wi"), ("nm", "tr", "wi"), lacks.COSTUME_VOICE
SKEL_BONES = 228
MARK, MARK_TEXT = "gmodhearts-build.txt", "Made by GMODHearts Setup, which may replace or delete this whole folder.\n"          # Common.ps1 $BuildMark
FULL = r"WinError (112|39)\b|Errno 28\b|No space left on device|Twilight Town: .*\bthe drive is full\b"                          # Setup.ps1 $FullWords
BOOT = ("import sys, runpy; sys.path.insert(0, sys.argv.pop(1)); sys.dont_write_bytecode = True; "
        "runpy.run_module('%s', run_name='__main__')")
GAMEINFO = ('"GameInfo"\n{\n\tgame "GMODHearts build"\n\ttype multiplayer_only\n\tFileSystem\n\t{\n\t\tSteamAppId 4000\n\t\tSearchPaths\n\t\t{\n'
            '\t\t\tgame+mod+mod_write+default_write_path+game_write |gameinfo_path|.\n\t\t}\n\t}\n}\n')
STOP_S, QUIET_S = 6.0, 15.0      # a stop: so long for a clean end, then it is killed; so long without a word: "alive"
# seconds of each step (disc, pc), measured in WSL 2026-12-28: only the shares of the progress bar. Not named = 1
SECS = {"wine": (9, 9), "studiomdl": (2, 2), "unpack": (7, 0), "sora_model": (180, 170), "form_wisdom": (27, 28), "form_limit": (52, 52), "form_final": (73, 74),
        "form_anti": (25, 24), "form_roxas": (27, 27), "boss_roxas": (67, 68), "boss_axel": (96, 95), "boss_sephiroth": (79, 77), "mob_shadow": (9, 9),
        # the four later bosses are not measured yet: as Axel (GUESS)
        **{"boss_" + n: (96, 95) for n in ("saix", "xaldin", "xigbar", "larxene")},
        "mob_dusk": (17, 18), "mob_soldier": (14, 14), "mob_neoshadow": (14, 15),
        # glassbake: on Windows, 2026-12-29, with the rooms of Saix, Xaldin, Xigbar and Larxene
        # the eight later ones are not measured yet: as the Dusk (GUESS)
        **{"mob_" + n: (17, 18) for n in ("largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer")}, "floating": (6, 6), "hudbake": (3, 2), "glassbake": (14, 39), "wallfx": (5, 7),
        "board": (36, 36), "picktown": (6, 9), "town": (146, 158), "conposes": (72, 0), "music": (477, 21), "kh2mot": (0, 5), "fxrec": (49, 474), "compile": (1590, 1800)}


class Stopped(BaseException):
    """a stop was asked for"""


class Failed(Exception):
    """a step without which there is no build. what = "<what> did not work", tip = what the player can do ('' = by the log)"""
    def __init__(self, why, what="", tip=""):
        super().__init__(why)
        self.what, self.tip = what, tip


# ---------------------------------------------------------------- the processes of a build
def ours(tag, proc="/proc", me=None):
    """the living processes that carry our tag in their environment: all we started, Wine's own included, and what a killed build left"""
    me, want, out = os.getpid() if me is None else me, tag.encode("utf-8", "surrogateescape"), []
    for d in os.listdir(proc) if os.path.isdir(proc) else ():
        if not d.isdigit() or int(d) == me:
            continue
        try:
            with open(J(proc, d, "environ"), "rb") as f:
                if want in f.read().split(b"\0"):
                    out.append(int(d))
        except OSError:      # gone, or another user's
            pass
    return out


def end_all(tag, first=None, grace=STOP_S, find=ours, kill=os.kill):
    """ends them: asked first, then killed. -> True when none is left. `first` = the step's own process: before its helpers, so that it
    does not take their end for a fault of theirs"""
    def each(pids, sig):
        for p in pids:
            try:
                kill(p, sig)
            except OSError:
                pass
    each([first] if first else [], signal.SIGTERM)
    t0 = time.monotonic()
    asked, none = set(), 0
    while time.monotonic() - t0 < grace + 6:
        now = find(tag)
        if not now:
            none += 1
            if none > 1:      # twice: one that was just being started is seen the second time
                return True
        else:
            none = 0
            if time.monotonic() - t0 < grace:
                each([p for p in now if p not in asked], signal.SIGTERM)
                asked.update(now)
            else:
                each(now, signal.SIGKILL)
        time.sleep(0.1)
    return False


# ---------------------------------------------------------------- what setup.py hears
class Voice:
    """the @@ lines and the log. frac of a stage never goes back; a thread says {"t": "alive"} after a quiet while"""
    def __init__(self, out=None, quiet=QUIET_S):
        self.out, self.log, self.lock, self.gone = out or sys.stdout, None, threading.Lock(), False
        self.at, self.last, self.frac, self.words, self.beat = time.monotonic(), None, {}, "", None
        self.quiet = quiet

    def _write(self, s):
        try:
            self.out.write(s + "\n")
            self.out.flush()
        except (OSError, ValueError):      # nobody listens any more: run() stops the build
            self.gone = True

    def tell(self, t, **k):
        with self.lock:
            self.at = time.monotonic()
            self._write("@@" + json.dumps(dict(t=t, **k), ensure_ascii=True))

    def part(self, stage, frac, say=""):
        frac = round(max(self.frac.get(stage, 0.0), min(1.0, frac)), 3)
        self.words = say or self.words
        if (stage, frac, self.words) != self.last:
            self.last, self.frac[stage] = (stage, frac, self.words), frac
            self.tell("part", stage=stage, frac=frac, say=self.words)

    def line(self, s):
        """a line of log text"""
        s = " " + s if s.startswith("@@") else s
        with self.lock:
            self._write(s)
            if self.log:
                try:
                    self.log.write(s + "\n")
                    self.log.flush()
                except OSError:      # the drive is full: the step says so itself
                    pass

    def start(self):
        self.beat = threading.Event()

        def run():
            while not self.beat.wait(1.0):
                if time.monotonic() - self.at >= self.quiet:
                    self.tell("alive")
        threading.Thread(target=run, daemon=True).start()

    def end(self):
        if self.beat:
            self.beat.set()


def sha(path, alg):
    h = hashlib.new(alg)
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def write(path, text):
    """whole or not at all"""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".new", "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(path + ".new", path)


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except OSError:
        return ""


def under(p, parent):
    return p == parent or p.startswith(parent.rstrip("/\\") + os.sep)


# ---------------------------------------------------------------- the build
class Build:
    def __init__(self, a, voice, dry=False):
        self.a, self.v, self.dry, self.disc = a, voice, dry, a.kind == "disc"
        self.py = J(a.kit, "python", "python.exe")
        W = a.work
        self.bake = J(W, "kh2-ps2" if self.disc else "kh2")            # names as on Windows
        self.bw, self.tmp, self.gmod, self.addon = self.bake + ".work", self.bake + ".tmp", J(W, "gmod"), J(W, "addon", "kh2sora")
        self.kh2, self.sbout, self.done, self.key_file = J(self.bw, "kh2"), J(self.bw, "out"), J(self.bw, "done"), self.bake + ".key"
        self.pfx, self.game, self.bin, self.made = J(W, "pfx"), J(W, "game", "garrysmod"), J(W, "starters", "bin"), J(W, "addon-made.json")
        self.logfile, self.cfg = J(W, "logs", "build.log"), J(self.bw, "config.gmod.json")
        self.src = ["--iso", a.iso] if self.disc else ["--kit", a.kit, "--image", a.image]
        self.ps2 = ["--ps2"] if self.disc else []
        self.tag = "GMODHEARTS_BUILD=" + W
        self.env = environment(a, self.tag, self.pfx)
        self.stop = threading.Event()
        self.plan, self.shares, self.total, self.spent, self.stage = [], {}, {1: 1.0, 2: 1.0}, {1: 0.0, 2: 0.0}, 1
        self.mine = False      # the work folder is locked by us: what carries our tag is ours to end
        self.states, self.resume, self.one_failed, self.full, self.seen, self.child = None, False, False, False, [], None

    # -------- the ground: steps, files
    def check(self):
        if self.stop.is_set() or self.v.gone:
            raise Stopped()

    def say(self, s):
        if not self.dry:
            self.v.line(s)

    def b(self, *p):
        return J(self.a.repo, "builder", *p)

    def run(self, name, say, args, fatal=False, watch=None, prog=None, merge=False):
        """one program: its output is log text, its exit code the answer. watch(line) -> how far it is, 0..1, or None"""
        argv = [prog or self.py, *args]
        if self.dry:
            self.plan.append({"stage": self.stage, "name": name, "say": say, "fatal": fatal, "argv": argv})
            return 0
        self.check()
        share, base, total = self.shares.get((self.stage, name), 0.0), self.spent[self.stage], self.total[self.stage]
        self.v.part(self.stage, base / total, say)
        self.say("== %s" % name)
        t0 = time.monotonic()
        r = self._run(argv, watch and (lambda f: self.v.part(self.stage, (base + share * min(1.0, f)) / total)), watch)
        self.spent[self.stage] = base + share
        self.say("== %s: %s, %.0f s" % (name, "ok" if r == 0 else "FAILED (exit %d)" % r, time.monotonic() - t0))
        if not (r and fatal):
            self.v.part(self.stage, self.spent[self.stage] / total)
        self.check()
        return r

    def _run(self, argv, move, watch):
        """starts it, passes its lines on; ends when it has ended (Wine's servers may hold its pipe open longer). A stop ends it at once"""
        p = self.child = subprocess.Popen(argv, cwd=self.a.work, env=self.env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                          start_new_session=True)
        fd, rest, open_, ended = p.stdout.fileno(), b"", True, None
        while open_:
            self.check()
            if select.select([fd], [], [], 0.25)[0]:
                b = os.read(fd, 65536)
                open_ = bool(b)
                *lines, rest = (rest + b).split(b"\n")
                for ln in lines:
                    self.heard(ln.decode("utf-8", "replace").rstrip("\r"), move, watch)
            elif p.poll() is not None:      # it has ended and nothing more comes
                if ended:
                    break
                ended = True
        if rest:
            self.heard(rest.decode("utf-8", "replace").rstrip("\r"), move, watch)
        while p.poll() is None:
            self.check()
            time.sleep(0.05)
        p.stdout.close()
        self.child = None
        return p.returncode

    def heard(self, ln, move, watch):
        self.say(ln)
        if ln.strip():
            self.seen = self.seen[-400:] + [ln]
        if re.search(FULL, ln):
            self.full = True
        if watch:
            f = watch(ln)
            if f is not None:
                move(f)

    def have(self, *p):
        """a file that is there and not empty"""
        if self.dry:
            return True
        f = J(*p)
        return os.path.isfile(f) and os.path.getsize(f) > 0

    def cp(self, src, dst):
        if self.dry:
            return
        self.check()
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(src, dst)

    def cptree(self, src, dst):
        if self.dry:
            return
        for d, _, fs in os.walk(src):
            for f in fs:
                self.cp(J(d, f), J(dst, os.path.relpath(d, src), f))

    def rm(self, *p):
        """a file or folder of ours; a link in it goes itself, never what it points to"""
        if self.dry:
            return
        f = J(*p)
        if os.path.isdir(f) and not os.path.islink(f):
            for d, dirs, fs in os.walk(f, topdown=False):
                self.check()
                for n in sorted(fs, key=lambda n: n in (MARK, "build-info.txt")):      # what proves that a folder is ours goes last
                    os.remove(J(d, n))
                for n in dirs:
                    (os.remove if os.path.islink(J(d, n)) else os.rmdir)(J(d, n))
            os.rmdir(f)
        elif os.path.lexists(f):
            os.remove(f)

    # -------- sorabuild
    def left(self, names):
        """the named steps that a stopped build has not finished, by sorabuild's own word: all of them in a new build"""
        if self.dry or not self.resume:
            return list(names)
        if self.states is None:
            r = subprocess.run([self.py, "-I", "-B", self.b("sorabuild", "sorabuild.py"), "--config", self.cfg, "--list"], env=self.env, cwd=self.a.work,
                               stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, encoding="utf-8", errors="replace")
            self.states = list_states(r.stdout) if r.returncode == 0 else {}

        def ok(n):
            done, deps = self.states.get(n, (False, ()))
            return done and all(ok(d) for d in deps)
        return [n for n in names if not ok(n)]

    def sb(self, name, say, steps, fatal=False, watch=None):
        todo = self.left(steps)
        if not todo:
            self.say("== %s: made before, kept" % name)
            self.spent[self.stage] += self.shares.get((self.stage, name), 0.0)
            return 0
        self.states = None
        return self.run(name, say, ["-I", "-B", self.b("sorabuild", "sorabuild.py"), "--config", self.cfg, *todo], fatal, watch)

    def params(self, name, say, *which, fatal=False):
        return self.run(name, say, ["-I", "-c", BOOT % "builder.kh2params", self.a.repo, "--kh2", self.kh2, "--work", self.bw, "--out", self.tmp, *which], fatal)

    def kept(self, name, *results):
        """a part in <bake>.tmp that a stopped build had finished"""
        if self.dry or not (self.resume and os.path.isfile(J(self.done, "_deck_" + name)) and all(os.path.exists(J(self.tmp, r)) for r in results)):
            return False
        self.say("== %s: made before, kept" % name)
        self.spent[self.stage] += self.shares.get((self.stage, name), 0.0)
        return True

    def keep(self, name):
        if not self.dry:
            write(J(self.done, "_deck_" + name), "")

    def warn(self, s):
        self.say("Build-KH2: WARNING " + s)

    # -------- before the steps
    def check_inputs(self):
        """nothing is written before these pass. -> the source line"""
        a = self.a
        need = [(self.py, "the kit"), (J(a.kit, "kit.json"), "the kit"), (J(a.kit, "dotnet", "dotnet"), "the kit"), (J(a.kit, "vgmstream", "vgmstream-cli"), "the kit"),
                (J(a.kit, "wine", "winrun.sh"), "the kit"), (J(a.kit, "tools", "kh2mot", "kh2mot"), "the kit"), (self.b("sorabuild", "sorabuild.py"), "GMODHearts"),
                (a.wine, "Proton"), (a.studiomdl, "Garry's Mod")]
        need += [(a.iso, "the disc image")] if self.disc else [(a.exe, "Kingdom Hearts II"), (J(a.image, "kh2_first.hed"), "Kingdom Hearts II")]
        for p, what in need:
            if not os.path.isfile(p):
                tip = {"the kit": "Unpack the GMODHearts package again, into a new folder, and start Setup there.",
                       "GMODHearts": "Unpack the GMODHearts package again, into a new folder, and start Setup there.",
                       "Garry's Mod": "In Steam: Garry's Mod > Properties > Compatibility, choose a Proton version, wait for the download, then start Setup again."
                       }.get(what, "Is it still there? Then start Setup again.")
                raise Failed("missing: %s" % p, "A file of %s is missing: %s." % (what, p), tip)
        ro = [a.kit, a.repo, os.path.dirname(os.path.dirname(os.path.dirname(a.studiomdl))), os.path.dirname(os.path.dirname(os.path.dirname(a.wine)))]
        ro += [a.iso] if self.disc else []
        ro += [os.path.dirname(os.path.dirname(a.image))] if a.image else []
        for r in ro:
            if under(a.work, r) or under(r, a.work):
                raise Failed("bad --work: %s overlaps %s" % (a.work, r), "The work folder %s lies in, or around, a folder that is only read (%s)." % (a.work, r), "Choose another work folder.")
        for d in (self.bake, self.bw, self.tmp, self.bake + ".old", self.gmod, J(a.work, "addon"), self.pfx, J(a.work, "game"), J(a.work, "starters")):
            why = ""
            if os.path.islink(d) or (os.path.lexists(d) and not os.path.isdir(d)):
                why = "is a link or a file"
            elif os.path.isdir(d) and os.listdir(d) and not os.path.isfile(J(a.work, MARK)):
                why = "holds files that GMODHearts did not make. It is not touched"
            if why:
                raise Failed("bad --work: %s %s" % (d, why), "%s %s." % (d, why), "Choose another work folder.")
        if self.disc:
            return ""      # ident.py says it: the first step
        self.exe_sha = sha(a.exe, "sha1").upper()
        if self.exe_sha not in ACCEPTED:
            raise Failed("unsupported KH2 exe: %s (sha1 %s)" % (a.exe, self.exe_sha))
        return "source: PC %s %s" % (ACCEPTED[self.exe_sha], self.exe_sha)

    def faces(self):
        """Common.ps1 Get-Kh2Faces: (the image folder, or '', why not)"""
        img = self.a.image
        if self.dry:
            return img, ""
        if not img:
            return "", "no Kingdom Hearts II for the PC was given"
        exe = J(os.path.dirname(os.path.dirname(img)), EXE_NAME)
        try:
            if not os.path.isfile(exe):
                return "", "no '%s' in %s" % (EXE_NAME, os.path.dirname(exe))
            if sha(exe, "sha1").upper() not in ACCEPTED:
                return "", "%s is another version (or modded)" % os.path.dirname(exe)
        except OSError as e:
            return "", "it could not be read: %s" % e
        return (img, "") if os.path.isfile(J(img, "kh2_first.hed")) else ("", "no kh2_first.hed in " + img)

    def build_key(self):
        """Setup.ps1 Get-BuildKey: the same builder files on the same game file"""
        a, h = self.a, hashlib.sha256()

        def game(p, word=""):
            s = os.stat(p)
            h.update(("%s%s %d %d\n" % (word, p, s.st_size, s.st_mtime_ns)).encode("utf-8", "surrogateescape"))
        game(a.iso if self.disc else a.exe)
        if a.no_music:
            h.update(b"no music\n")
        if self.disc and a.image:
            exe = J(os.path.dirname(os.path.dirname(a.image)), EXE_NAME)
            if os.path.isfile(exe):
                game(exe, "faces ")
        files = [os.path.abspath(__file__), J(a.kit, "kit.json")]
        for d, dirs, fs in os.walk(self.b()):
            dirs[:] = sorted(n for n in dirs if n not in ("__pycache__", "tests"))
            files += [J(d, f) for f in sorted(fs)]
        for f in files:
            h.update(("%s %s\n" % (os.path.basename(f), sha(f, "sha256"))).encode("utf-8", "surrogateescape"))
        return h.hexdigest()

    def tools(self):
        """Proton and studiomdl start: both before anything that takes long"""
        a, ok = self.a, J(self.pfx, "gmodhearts-ok")
        which = "" if self.dry else "%s %d" % (a.wine, os.stat(a.wine).st_mtime_ns)
        if not self.dry:
            if read(ok) != which:
                self.rm(self.pfx)      # a half-made one of a stopped build, or another Proton's
            self.rm(self.env["TMPDIR"])
            for d in (self.pfx, self.bin, self.env["HOME"], self.env["TMPDIR"]):
                os.makedirs(d, exist_ok=True)
            # studiomdl is the player's, no part of the kit: its starter is made here
            st = J(self.bin, "studiomdl.exe")
            write(st, "#!/bin/bash\n# the player's studiomdl with the player's Proton\nexec %s %s \"$@\"\n" % (quote(J(a.kit, "wine", "winrun.sh")), quote(a.studiomdl)))
            os.chmod(st, 0o755)
            self.rm(a.work, "game")
            write(J(self.game, "gameinfo.txt"), GAMEINFO)
        if self.dry or not os.path.isfile(ok):
            rc = self.run("wine", "Preparing Proton", ["wineboot.exe", "-i"], fatal=True, prog=J(a.kit, "wine", "wine.sh"))
            if not self.dry:
                if rc or not os.path.isdir(J(self.pfx, "drive_c", "windows")):
                    raise Failed("wine does not start (exit %d)" % rc, "Proton could not be started.",
                                 "In Steam, let it install another Proton version (Library > Tools), then start Setup again.")
                write(ok, which)
        probe = J(self.gmod, "probe")
        if not self.dry:
            self.rm(probe)
            write(J(probe, "box.smd"), BOX)
            write(J(probe, "box.qc"), '$modelname "gmodhearts_probe/box.mdl"\n$cdmaterials "models/gmodhearts"\n$body b "box.smd"\n$sequence idle "box.smd"\n')
        rc = self.run("studiomdl", "Trying Garry's Mod's model tool", ["-game", self.game, J(probe, "box.qc")], fatal=True, prog=J(self.bin, "studiomdl.exe"))
        if not self.have(self.game, "models", "gmodhearts_probe", "box.mdl"):
            raise Failed("studiomdl made no box.mdl (exit %d)" % rc, "Garry's Mod's model tool could not be started.",
                         "In Steam: Garry's Mod > Properties > Installed Files > Verify, or choose another Proton version, then start Setup again.")
        self.rm(self.game, "models")

    # -------- Build-KH2.ps1
    def stage1(self, source):
        a, disc, T, W, out, k2 = self.a, self.disc, self.tmp, self.bw, self.sbout, self.kh2
        if disc:
            rc = self.run("ident", "Reading your disc image", ["-I", "-B", self.b("ps2", "ident.py"), a.iso], fatal=True)
            if not self.dry:
                m = [m for m in (re.match(r"PS2 SLPM-66675 VER 1\.01 KH2\.IDX ([0-9a-f]{40})$", ln) for ln in self.seen) if m]
                if rc or not m:
                    raise Failed("unsupported PS2 disc")
                self.idx = m[-1].group(1)
                source = "source: PS2 SLPM-66675 VER 1.01 " + self.idx
        elif self.dry:
            source = "source: PC"
        music = "none" if a.no_music else "all"
        mus = ["-I", "-B", self.b("music", "musicbake.py"), "--kit", a.kit, "--work", W, "--out", J(T, "music"), "--music", music]
        if self.run("music check", "Checking", [*mus, "--check"], fatal=True):
            raise Failed("musicbake --check")
        if self.run("worksrc", "Checking", ["-I", "-B", self.b("ps2", "worksrc.py"), "check", W, source], fatal=True):
            raise Failed("the work tree was made from the other source")
        if not self.dry:
            if self.resume:      # what is quickly made again goes, the finished long parts stay
                for n in os.listdir(T) if os.path.isdir(T) else ():
                    if n not in (MARK, "out", *[k for k in ("town", "music") if os.path.isfile(J(self.done, "_deck_" + k))]):
                        self.rm(T, n)
                for n in os.listdir(J(T, "out")) if os.path.isdir(J(T, "out")) else ():
                    if n != "sora_kh2mot.skkm":
                        self.rm(T, "out", n)
            else:
                self.rm(T)
            for d in (J(T, "out", "forms"), J(T, "sounds"), J(W, "logs"), self.done):
                os.makedirs(d, exist_ok=True)
            write(J(T, MARK), MARK_TEXT)
        cfg = {"kit": a.kit}
        if disc:
            lst = self.b("sorabuild", "kit", "kh2_files_ps2.json")
            mark = J(self.done, "_ps2unpack")
            tag = "" if self.dry else "%s %s" % (sha(lst, "sha256"), self.idx)
            if self.dry or read(mark) != tag or not os.path.isfile(J(k2, "ps2_banks.json")):
                self.rm(mark)
                rc = self.run("unpack", "Reading the files on your disc", ["-I", "-B", self.b("ps2", "unpack.py"), "--iso", a.iso, "--list", lst, "--dst", k2], fatal=True)
                if rc:
                    raise Failed("PS2 unpack failed (exit %d)" % rc)
                if not self.dry:
                    write(mark, tag + "\n")
            cfg.update(kh2=k2, source="ps2", ps2_sfx=True)
        else:
            cfg.update(kh2img=a.image, kh2exe=a.exe)
        cfg.update(out=out, work=W, fx="fxrec", sounds="recipe", pose="emu")
        if not self.dry:
            write(self.cfg, json.dumps(cfg, indent=1, ensure_ascii=False))
        if self.run("kitmark", "Checking", ["-I", "-B", self.b("kitmark.py"), a.kit, W], fatal=True):
            raise Failed("kitmark failed")
        lost = []      # Setup.ps1 $oneFailed: files of a boss that were not there; the next start asks for them again
        if not disc:
            self.run("pickboss", "Reading your game's files", ["-I", "-B", self.b("boss", "pickboss.py"), *self.src, "--work", W],
                     watch=lambda ln: lost.append(ln) if ln.startswith("bosses and enemies: ") else None)
            self.one_failed = bool(lost)
        rc = self.sb("sora_model", "Making Sora's moves", STEPS, fatal=True, watch=progress)
        if rc:
            raise Failed("sorabuild failed (exit %d)" % rc)
        if self.params("params", "Making Sora's moves", *PARAMS, fatal=True):
            raise Failed("kh2params failed")
        if self.run("magibake", "Making the magic", ["-I", "-B", self.b("magibake.py"), "--kh2", k2, "--out", T]):
            self.warn("magic bake failed: no spells in this build")
            self.rm(T, "params", "magi.json")

        def opt_file(f, k):
            return "%s_%s" % (f, k) if "." in k else "%s_%s.bin" % (f, k)
        forms, bosses = [], {}
        for f in OPT_FORMS:
            say = "Making Roxas" if f == "roxas" else "Making %s Form" % lacks.cap(f)
            why = "its bake failed" if self.sb("form_" + f, say, ["form_" + f]) else ""
            if not why and f != "roxas" and self.params("body_" + f, say, "body_" + f):
                why = "its params failed"
            why = why or next(("no " + opt_file(f, k) for k in OPT_KINDS[f] if not self.have(out, "forms", opt_file(f, k))), "")
            if why:
                self.warn("form %s: %s; this build has no %s form" % (f, why, f))
                self.rm(T, "params", "body_%s.json" % f)
            else:
                forms.append(f)
        for b in BOSSES + MOBS:
            mob = b in MOBS
            step = ("mob_" if mob else "boss_") + b
            why = "its bake failed" if self.sb(step, "Making " + (lacks.cap(b) if mob or b == "sephiroth" else "Data " + lacks.cap(b)), [step]) else ""
            files = self.roster("--files", b)
            why = why or ("" if files else "builder/boss/roster.py names no files of his") or next(("no " + k for k in files if not self.have(out, "boss", b, k)), "")
            if lost:
                self.rm(self.done, step)
            if why:
                self.one_failed = True
                self.warn("%s %s: %s; this build has no %s%s" % ("enemy" if mob else "boss", b, why, b, "" if mob else " boss"))
            else:
                bosses[b] = files
        if not disc:
            self.run("pickhd", "Reading your game's files", ["-I", "-B", self.b("hd", "pickhd.py"), *self.src, "--work", W])
        self.run("pickcostumes", "Making the costumes", ["-I", "-B", self.b("costume", "pickcostumes.py"), "--work", W, *self.src])
        costumes = []
        for c in COSTUMES:
            if self.sb("costume_" + c, "Making the costumes", ["costume_" + c]) == 0:
                costumes.append(r"%s_.*_model\.bin" % c)
            else:
                self.warn("costume %s: its bake failed; this build has no %s costume" % (c, lacks.COSTUMES[c]))
        for c in COSTUME_KB:
            if self.sb("costume_kb_" + c, "Making the costumes", ["costume_kb_" + c]) == 0:
                costumes.append(r"kb_%s_model\.bin" % c)
            else:
                self.warn("costume kb_%s: its bake failed; %s keep their normal colours" % (c, lacks.COSTUME_KB[c]))
        for c in COSTUME_VOICE:
            if self.sb("costume_voice_" + c, "Making the costumes", ["costume_voice_" + c]) == 0:
                costumes.append(r"voice_%s.*" % c)
            else:
                self.warn("costume voice_%s: its clips failed; in %s's costume Sora has his normal voice" % (c, lacks.COSTUMES[c]))
        for s in OPT_STEPS:
            if self.sb(s, "Making Sora's moves", [s]):
                self.warn("%s: its bake failed: a beaten Sora falls as a ragdoll in this build" % s)
                self.rm(out, s + "_pose.bin")      # never an older bake's
                self.rm(out, s + "_roxas_pose.bin")

        look = "Making KH2's screen"
        self.run("picklooks", look, ["-I", "-B", self.b("hud", "picklooks.py"), *self.src, "--work", W])
        hud = ["-I", "-B", self.b("hud", "hudbake.py"), "--kh2", k2, "--out", J(T, "hud"), "--recipe", J(W, "sounds_recipe.json"), *self.ps2]
        faces = "the PS2 disc"
        if disc:
            img, why = self.faces()
            if img:
                self.run("faces", look, ["-I", "-B", self.b("hud", "picklooks.py"), "--faces", "--kit", a.kit, "--image", img, "--work", W])
                hud += ["--faces", J(W, "pcfaces")]
                if any(f.endswith(".dds") for _, _, fs in os.walk(J(W, "pcfaces")) for f in fs):
                    faces = "HD, the player's own PC copy"
            else:
                self.say("Build-KH2: portraits: from the PS2 disc (%s)" % why)
        if self.run("hudbake", look, hud):
            self.warn("hud bake failed: no KH2 HUD in this build")
            self.rm(T, "hud")

        glass, places = self.b("arena", "glassbake.py"), "Making the places of the boss fights"
        self.run("glass pick", places, ["-I", "-B", glass, "--pick", *self.src, "--work", W])
        if self.run("glassbake", places, ["-I", "-B", glass, "--kh2", k2, "--out", J(T, "arena"), *self.ps2]):
            self.warn("glass platform failed: the boss fights stay on the map")
            self.rm(T, "arena")
        if self.run("wallfx", places, ["-I", "-B", self.b("arena", "wallfx.py"), "--kh2", k2, "--out", J(T, "wall"), *self.ps2]):
            self.warn("wall of fire failed: the fight against Axel has none")
            self.rm(T, "wall")

        self.run("pickdecks", "Making the skateboard", ["-I", "-B", self.b("deck", "pickdecks.py"), "--work", W, *self.src])
        if self.sb("board", "Making the skateboard", ["board"]) == 0 and self.have(out, "board", "board_pose.bin"):
            self.cptree(J(out, "board"), J(T, "out", "board"))
        else:
            self.warn("board: its bake failed: no skateboard in this build")

        self.run("pickgestures", "Making Sora's moves", ["-I", "-B", self.b("gesture", "pickgestures.py"), "--work", W, *self.src])
        if self.sb("gestures", "Making Sora's moves", ["gestures"]) == 0 and self.have(out, "gestures", "pose.bin"):
            self.cptree(J(out, "gestures"), J(T, "out", "gestures"))
        else:
            self.warn("gestures: their bake failed: none in this build")

        town = J(W, "town")
        if not self.kept("town", "town/made.json"):
            self.run("picktown", "Making Twilight Town", ["-I", "-B", self.b("town", "picktown.py"), *self.src, "--work", W])
            if self.run("town", "Making Twilight Town", ["-I", "-B", self.b("town", "bake.py"), "--kh2", k2, "--out", town, *self.ps2]):
                self.say("Twilight Town: its part of the build failed: not in this build")
                self.rm(town)
            elif not self.dry and os.path.isfile(J(town, "made.json")):
                self.rm(T, "town")
                os.rename(town, J(T, "town"))      # (one drive: both in W)
                self.keep("town")
        if self.have(k2, "kh2_first", "original", "obj", "F_TT000.mset"):
            if self.sb("leap", "Making Sora's moves", ["leap"]) == 0 and self.have(out, "leap_pose.bin"):
                self.cp(J(out, "leap_pose.bin"), J(T, "out", "leap_pose.bin"))
                if self.have(out, "leap_roxas_pose.bin"):
                    self.cp(J(out, "leap_roxas_pose.bin"), J(T, "out", "leap_roxas_pose.bin"))
            else:
                self.warn("leap: its bake failed: Sora gets onto the tram in the motion of his jump")
        if disc and not self.kept("conposes", "out/sora_kh2mot.skkm"):
            if self.run("conposes", "Making Sora's moves", ["-I", "-B", self.b("gmod", "conposes.py"), "--sorabake", J(W, "cs", "sorabake", "sorabake.exe"), "--kh2", k2,
                                                            "--dotnet", J(a.kit, "dotnet"), "--out", J(T, "out", "sora_kh2mot.skkm")]):
                self.warn("constraint poses failed: plain arms in some motions (Guard, ..)")
            else:
                self.keep("conposes")
        if not self.kept("music", "music/music.json"):
            if self.run("music", "Making the music" + (" from the disc" if disc else ""), [*mus, *(["--ps2", "--iso", a.iso] if disc else ["--image", a.image])]) == 0:
                self.keep("music")

        for b in BINS:
            self.cp(J(out, b), J(T, "out", b))
        for b in FORM_BINS + tuple(opt_file(f, k) for f in forms for k in OPT_KINDS[f]):
            self.cp(J(out, "forms", b), J(T, "out", "forms", b))
        for b, files in bosses.items():
            for k in files:
                self.cp(J(out, "boss", b, k), J(T, "out", "boss", b, k))
            for k in self.roster("--extras", b):
                if self.have(out, "boss", b, k):
                    self.cp(J(out, "boss", b, k), J(T, "out", "boss", b, k))
                else:
                    self.warn("%s %s: no %s (kept without it)" % ("enemy" if b in MOBS else "boss", b, k))
        for n in sorted(os.listdir(J(out, "outfits"))) if not self.dry and costumes and os.path.isdir(J(out, "outfits")) else ():
            if any(re.fullmatch(c, n) for c in costumes):
                self.cp(J(out, "outfits", n), J(T, "out", "outfits", n))
        for s in OPT_STEPS:
            if self.have(out, s + "_pose.bin"):
                self.cp(J(out, s + "_pose.bin"), J(T, "out", s + "_pose.bin"))
                if self.have(out, s + "_roxas_pose.bin"):
                    self.cp(J(out, s + "_roxas_pose.bin"), J(T, "out", s + "_roxas_pose.bin"))
        self.cp(J(out, "skel.txt"), J(T, "skel.txt"))
        for k in ("se", "voice"):
            self.cptree(J(W, "sounds", "kh2_sfx", k), J(T, "sounds", k))
        self.cp(J(W, "sounds_recipe.json"), J(T, "sounds", "sounds_recipe.json"))
        self.cp(J(W, "sounds", "mined", "kh2_sounds.kh.json"), J(T, "sounds", "kh2_sounds.kh.json"))
        if self.dry:
            return
        self.check_outputs()
        info = [source] + (["PS2 ISO: " + a.iso, "PS2 KH2.IDX sha1: " + self.idx, "PS2 sound effects: on", "portraits: " + faces] if disc else
                           ["KH2 store: " + ACCEPTED[self.exe_sha], "KH2 exe: " + a.exe, "KH2 exe sha1: " + self.exe_sha])
        write(J(T, "build-info.txt"), "\n".join(info + ["builder commit: release", "built: " + time.strftime("%Y-%m-%dT%H:%M:%S%z")]) + "\n")
        old = self.bake + ".old"
        self.rm(old)
        if os.path.isdir(self.bake):
            os.rename(self.bake, old)
        os.rename(T, self.bake)
        self.rm(old)

    def check_outputs(self):
        T = self.tmp
        for b in [J("out", b) for b in BINS] + [J("out", "forms", b) for b in FORM_BINS]:
            if not self.have(T, b):
                raise Failed("%s is empty" % b)
        for k in ("se", "voice"):
            if not any(f.endswith(".wav") for _, _, fs in os.walk(J(T, "sounds", k)) for f in fs):
                raise Failed("no %s wavs" % k)
        for p in PARAMS:
            if not os.path.isfile(J(T, "params", p + ".json")):
                raise Failed("params/%s.json missing" % p)
        skel = read(J(T, "skel.txt")).splitlines()
        m = re.match(r"# P_EX100: (\d+) bones", skel[0] if skel else "")
        rows = sum(1 for ln in skel[1:] if re.match(r"\s*\d+\s", ln))
        if not m or int(m.group(1)) != SKEL_BONES or rows != SKEL_BONES:
            raise Failed("skel.txt: %s rows (expected %d)" % (rows, SKEL_BONES))

    def roster(self, what, b):
        if self.dry:
            return ["model.bin"]
        r = subprocess.run([self.py, "-I", "-B", self.b("boss", "roster.py"), what, b], env=self.env, cwd=self.a.work, stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        return r.stdout.split()

    # -------- Convert-Sora.ps1
    def stage2(self, key):
        a = self.a
        if not self.dry:
            for p in (J(self.bake, "skel.txt"), J(self.bake, "out", "sora_model.bin"), J(self.game, "gameinfo.txt")):
                if not os.path.isfile(p):
                    raise Failed("missing " + p)
            self.rm(a.work, "addon")
            os.makedirs(os.path.dirname(self.addon))
        light = "Making the light effects"
        if self.disc:
            mot = J(self.bake, "out", "sora_kh2mot.skkm")
        else:
            mot, obj = J(self.gmod, "kh2mot", "sora_kh2mot.skkm"), J(self.kh2, "kh2_sixth", "original", "obj")
            ins = [J(a.kit, "tools", "kh2mot", "kh2mot"), a.exe, J(obj, "P_EX100.mdlx"), J(obj, "P_EX100.mset")]
            miss = [] if self.dry else [p for p in ins if not os.path.isfile(p)]
            if miss:
                self.say("Convert-Sora: kh2mot: cannot check %s (missing %s)" % (mot, ", ".join(miss)))
            else:
                rc = self.run("kh2mot", "Making Sora's moves", ["-I", "-c", BOOT % "builder.gmod.kh2mot", a.repo, "--tool", ins[0], "--kh2exe", ins[1], "--mdlx", ins[2],
                                                                "--mset", ins[3], "--out", mot], fatal=True)
                if rc:
                    raise Failed("kh2mot failed (exit %d)" % rc)
        fx = J(self.bake, "fx")
        if self.dry or not (read(J(fx, "gmodhearts-ok")) == key and self.have(fx, "kh2_fx.bin") and self.have(fx, "kh2_fx.json")):
            self.rm(fx, "gmodhearts-ok")
            n, count = len(self.seen), Recorder()
            rc = self.run("fxrec", light, ["-I", "-B", self.b("sorabuild", "steps", "fxrec.py"), "--kit", a.kit, "--kh2", self.kh2, "--out", fx,
                                           *(["--ps2"] if self.disc else ["--exe", a.exe, "--bash", "/bin/sh"])], watch=count)
            if rc:
                self.say("Convert-Sora: fxrec failed (effects are optional, the convert goes on)")
            elif not self.dry and count.clean and self.have(fx, "kh2_fx.bin"):
                write(J(fx, "gmodhearts-ok"), key)      # (one that lacks an effect is recorded again at the next start, as on Windows)
        else:
            self.say("== fxrec: made before, kept")
            self.spent[2] += self.shares.get((2, "fxrec"), 0.0)
        args = ["-I", "-c", BOOT % "builder.gmod.compile", a.repo, "--bake", self.bake, "--game", self.game, "--out", self.addon, "--work", self.gmod,
                "--bin", self.bin, "--phys"]
        if self.dry or os.path.isfile(mot):
            args += ["--kh2mot", mot]
        rc = self.run("compile", "Making the faces, motions, sounds and models", args, fatal=True, watch=Compiler(self))
        if rc:
            raise Failed("compile failed (exit %d)" % rc)
        for f in (("models", "kh2sora", "sora_body.mdl"), ("lua", "kh2sora", "gen", "combat.lua")):
            if not self.dry and not os.path.isfile(J(self.addon, *f)):
                raise Failed("missing: " + J(self.addon, *f))

    # -------- all of it
    def steps(self):
        """the whole plan, without doing anything"""
        self.dry = True
        self.stage = 1
        self.tools()
        self.stage1("")
        self.stage = 2
        self.stage2("")
        return self.plan

    def go(self):
        a = self.a
        source = self.check_inputs()
        os.makedirs(J(a.work, "logs"), exist_ok=True)
        if not os.path.isfile(J(a.work, MARK)):
            write(J(a.work, MARK), MARK_TEXT)
        self.lock = take_lock(J(a.work, "build.lock"))      # held until all of it has ended
        if self.lock is None:
            raise Failed("another build works in %s" % a.work, "Another GMODHearts Setup is still running.", "Wait until it is done (or restart the Deck), then start Setup again.")
        self.mine = True
        self.v.log = open(self.logfile, "a", encoding="utf-8", errors="replace", newline="\n")
        self.say("=== GMODHearts build, %s, %s" % (a.kind, time.strftime("%Y-%m-%d %H:%M:%S")))
        if ours(self.tag):
            self.say("a build that was killed left programs behind: ended")
            if not end_all(self.tag):
                raise Failed("processes of an earlier build do not end", "Programs of an earlier Setup do not end.", "Restart the Deck, then start Setup again.")
        key = self.build_key()
        state = read(self.key_file)
        built = state == key and os.path.isfile(J(self.bake, "skel.txt"))
        made = self.read_made()
        if built and made.get("key") == key and all(os.path.isfile(J(self.addon, *f)) for f in (("models", "kh2sora", "sora_body.mdl"), ("lua", "kh2sora", "gen", "combat.lua"))):
            self.say("already built, nothing to do")
            for w in made.get("warnings", ()):
                self.v.tell("note", say=w)
            self.v.part(1, 1.0, "Sora's data is already built")
            self.v.part(2, 1.0)
            return
        self.rm(self.made)
        for s in dict.fromkeys((p["stage"], p["name"]) for p in Build(a, self.v).steps()):
            self.shares[s] = float(SECS.get(s[1], (1, 1))[0 if self.disc else 1]) or 1.0
        for st in (1, 2):
            self.total[st] = sum(x for (g, _), x in self.shares.items() if g == st) or 1.0
        self.v.part(1, 0.0, "Checking")
        self.tools()
        if built:
            self.say("Sora's data is already built, nothing to do")
        else:
            self.resume = state == "work " + key
            if not self.resume:      # another version or another game: every step again
                self.rm(self.done)
                self.rm(self.gmod, "kh2mot")
                write(self.key_file, "work " + key)
            self.stage1(source)
            write(self.key_file, ("work " if self.one_failed else "") + key)
        self.v.part(1, 1.0)
        self.stage = 2
        self.v.part(2, 0.0, "Making the Garry's Mod files")
        self.stage2(key)
        self.check()
        notes = lacks.notes(self.addon, a.repo, self.py, a.work, self.logfile, self.disc, self.full, self.say)
        for w in notes:
            self.say(w)
            self.v.tell("note", say=w)
        end_all(self.tag)
        write(self.made, json.dumps({"key": key, "kind": a.kind, "music": not a.no_music, "warnings": notes}, indent=1))
        self.v.part(2, 1.0, "Ready")

    def read_made(self):
        try:
            with open(self.made, encoding="utf-8") as f:
                m = json.load(f)
            return m if isinstance(m, dict) else {}
        except (OSError, ValueError):
            return {}

    def failed_words(self, e):
        """Setup.ps1 Stop-Failed: what the player can do, by the last output"""
        text = "\n".join(self.seen + [str(e)])
        what = getattr(e, "what", "") or ("Building Sora's data did not work." if self.stage == 1 else "Making the Garry's Mod files did not work.")
        if getattr(e, "tip", ""):
            return "%s %s" % (what, e.tip)
        if re.search("KH2 files differ|unsupported KH2 exe", text):
            tip = "Your Kingdom Hearts II files are not the original ones (a mod, or another version). In Steam or your Epic launcher, verify / repair the game's files, then start Setup again."
        elif "unsupported PS2 disc" in text:
            tip = "This disc image is not the supported one: KINGDOM HEARTS II FINAL MIX (Japan), SLPM-66675, version 1.01."
        elif re.search("Another .* setup is still running", text):
            tip = "Another build is still running. Wait until it is done (or restart the Deck), then start Setup again."
        elif self.full or re.search(FULL, text):
            tip = "The drive is full. Free some space, then start Setup again: finished parts are kept."
        elif re.search(r"Errno 13\b|PermissionError|Permission denied|UnauthorizedAccess", text):
            tip = "Setup was not allowed to write or run a file. Is the folder on a drive that can only be read? Move it into your home folder, then start Setup again."
        else:
            tip = "Start Setup again: finished parts are kept. If it stops at the same place, send the log with your question."
        return "%s %s" % (what, tip)


# ---------------------------------------------------------------- how far a long step is, by its own lines
def progress(ln):
    m = re.match(r"\[progress\] (\d+)/(\d+)", ln)
    return int(m.group(1)) / max(1, int(m.group(2))) if m else None


class Recorder:
    """fxrec: a line for each file; clean = no effect is missing"""
    def __init__(self):
        self.n, self.of, self.clean = 0, 0, True

    def __call__(self, ln):
        if "WARNING" in ln or " skipped (" in ln and ln.startswith("kh2sora build:"):
            self.clean = False
        m = re.match(r"recordall: (\d+) files\b", ln)
        if m:
            self.of = int(m.group(1))
        if re.match(r"FILE \S+\s+\S+\s+(ok|skipped)\b", ln):
            self.n += 1
            return self.n / (1.1 * max(1, self.of, self.n))
        return None


class Compiler:
    """compile.py: Setup.ps1's own marks of its parts, then one line for each model"""
    MODELS = 401      # studiomdl runs of a whole build (disc and PC, 2026-12-27)
    AT = (0.0, 0.01, 0.36, 0.6, 1.0)      # where the parts begin: motions, light effects, faces and sounds, models (measured 2026-12-28)
    LINES = (10, 150, 660)      # about so many lines each of the first three says

    def __init__(self, build):
        self.b, self.part, self.n, self.lines = build, 0, 0, 0

    def __call__(self, ln):
        if self.part < 1 and ln.startswith("convert: root motion"):
            self.part, self.lines = 1, 0
        elif self.part < 2 and re.match(r"convert: (fx: (ok|no fx)$|WARNING fx: )", ln):
            self.part, self.lines = 2, 0
        elif re.match(r"convert: run .*studiomdl\.exe", ln):
            if self.part < 3:
                self.part = 3
                self.b.v.words = "Making the models"
            self.n += 1
        elif self.part == 3 or not ln.startswith("convert: "):
            return None
        self.lines += 1
        done = self.n / self.MODELS if self.part == 3 else self.lines / self.LINES[self.part]
        return self.AT[self.part] + (self.AT[self.part + 1] - self.AT[self.part]) * min(1.0, done)


def list_states(text):
    """sorabuild --list -> {step: (done, its needs)}"""
    out = {}
    for ln in text.splitlines():
        m = re.match(r"(\S+)\s+\S+\s+(done|-)\s+deps=(\S+) out=", ln)
        if m:
            out[m.group(1)] = (m.group(2) == "done", () if m.group(3) == "-" else tuple(m.group(3).split(",")))
    return out


def quote(s):
    return "'" + s.replace("'", "'\\''") + "'"


def environment(a, tag, pfx):
    k, v = tag.split("=", 1)
    return {k: v, "PATH": os.pathsep.join([J(a.kit, "wine"), "/usr/local/bin", "/usr/bin", "/bin"]), "LC_ALL": "C.UTF-8", "HOME": J(a.work, "home"), "TMPDIR": J(a.work, "tmp"),
            "USER": "gmodhearts", "GMODHEARTS_KIT": a.kit, "GMODHEARTS_WINE": a.wine, "GMODHEARTS_WINEPREFIX": pfx, "WINEPREFIX": pfx,
            "DOTNET_CLI_TELEMETRY_OPTOUT": "1", "DOTNET_EnableDiagnostics": "0"}      # (its sockets: a killed one leaves them)


def take_lock(path):
    """held until this process ends, however it ends"""
    f = open(path, "a")
    try:
        import fcntl
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except ImportError:
        pass
    except OSError:
        f.close()
        return None
    return f


def _box():
    """a box of our own as SMD text"""
    v = [(x, y, z) for x in (-4, 4) for y in (-4, 4) for z in (0, 8)]
    faces = ((0, 1, 3, 2, (-1, 0, 0)), (4, 6, 7, 5, (1, 0, 0)), (0, 4, 5, 1, (0, -1, 0)), (2, 3, 7, 6, (0, 1, 0)), (0, 2, 6, 4, (0, 0, -1)), (1, 5, 7, 3, (0, 0, 1)))
    rows = ["version 1", "nodes", '0 "root" -1', "end", "skeleton", "time 0", "0 0 0 0 0 0 0", "end", "triangles"]
    for a, b, c, d, n in faces:
        for tri in ((a, b, c), (a, c, d)):
            rows += ["box"] + ["0 %g %g %g %g %g %g 0 0" % (*v[i], *n) for i in tri]
    return "\n".join(rows + ["end"]) + "\n"


BOX = _box()


def parse(argv):
    ap = argparse.ArgumentParser(description="the Steam Deck Setup's build")
    ap.add_argument("--kind", required=True, choices=("pc", "disc"))
    for k in ("repo", "kit", "work", "studiomdl", "wine"):
        ap.add_argument("--" + k, required=True)
    for k in ("image", "exe", "iso"):
        ap.add_argument("--" + k, default="")
    ap.add_argument("--no-music", action="store_true")
    ap.add_argument("--plan", action="store_true")
    a = ap.parse_args(argv)
    if a.kind == "disc" and (not a.iso or a.exe):
        ap.error("disc: needs --iso, takes no --exe")
    if a.kind == "pc" and (not a.image or not a.exe or a.iso):
        ap.error("pc: needs --image and --exe, takes no --iso")
    for k in ("repo", "kit", "work", "studiomdl", "wine", "image", "exe", "iso"):
        p = getattr(a, k)
        if p:      # links on the way are followed (Steam's own folders are some); a program keeps the name it was given with
            setattr(a, k, J(os.path.realpath(os.path.dirname(os.path.abspath(p))), os.path.basename(p)) if k in ("studiomdl", "wine") else os.path.realpath(p))
    return a


def main(argv=None):
    a = parse(argv)
    voice = Voice()
    b = Build(a, voice)
    if a.plan:
        print(json.dumps(b.steps(), indent=1))
        return 0
    for s in ("SIGTERM", "SIGINT", "SIGHUP"):
        if hasattr(signal, s):
            signal.signal(getattr(signal, s), lambda *_: b.stop.set())      # looked at in every loop: check()
    if hasattr(os, "nice"):
        os.nice(10)
    voice.start()
    code, e = 0, None
    try:
        b.go()
    except Stopped:
        code = 3
    except (Failed, OSError, subprocess.SubprocessError, ValueError) as x:
        code, e = 1, x
    first = b.child.pid if b.child else None
    clean = end_all(b.tag, first) if b.mine else True
    if b.child:
        b.child.poll()
    if b.stop.is_set() and code != 0:
        code = 3
    if code == 3:
        voice.line("=== stopped%s" % ("" if clean else ": a program of it does not end"))
    elif code == 1:
        voice.line("=== failed: %s: %s" % (type(e).__name__, e))
        voice.tell("fail", say=b.failed_words(e), log=b.logfile)
    else:
        voice.line("=== done")
    voice.end()
    return code


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())
