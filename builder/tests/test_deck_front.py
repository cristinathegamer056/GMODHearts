"""The Steam Deck's Setup without its window (tools/deck/player/setup.py). Made-up small folders and a made-up build.py; no game data, no real game folder is looked at.
Runs on Windows and Linux; what needs links, rights, signals or upper and lower case only on Linux (WSL). The list of files is also written and read by the real tools/Setup.ps1,
on Windows, with its own test variables and scripts that only pretend to build."""
import hashlib
import importlib.util
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [HERE]
import ps2fix   # noqa: E402

PLAYER = os.path.join(REPO, "tools", "deck", "player")
LINUX = sys.platform.startswith("linux")
EXE = "KINGDOM HEARTS II FINAL MIX.exe"
PADDLL = "gmcl_kh2pad_win64.dll"
HEAD = "# GMODHearts Setup: the files it put here and their sha256. It deletes or replaces only these, and only while they are unchanged."
MARK = "gmodhearts-build.txt"

spec = importlib.util.spec_from_file_location("deck_setup", os.path.join(PLAYER, "setup.py"))
setup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(setup)

# starts the real setup.py with what a test cannot make for real: the sha1 of the game and the disc, the kit's Python, a power cut in the middle of the copy
DRIVE = r'''
import importlib.util, json, os, sys
t = json.loads(os.environ["DECKTEST"])
spec = importlib.util.spec_from_file_location("setup", t["setup"])
s = importlib.util.module_from_spec(spec)
spec.loader.exec_module(s)
s.KH2_ACCEPTED = t["exe"]
s.kit_python = lambda kit: sys.executable
s.PATIENCE = t.get("patience", 25)
sys.path.insert(0, os.path.join(s.REPO, "builder", "ps2"))
import ident
ident.PINS.update(t["pins"])
if t.get("cut"):
    real, left = os.rename, [t["cut"]]
    def rename(a, b):
        left[0] -= 1
        if left[0] < 0:
            os._exit(9)
        real(a, b)
    os.rename = rename
if t.get("break"):
    real2, n2 = os.rename, [t["break"]]
    def rename2(a, b):
        n2[0] -= 1
        if n2[0] < 0:
            raise OSError(5, "made-up fault")
        real2(a, b)
    os.rename = rename2
if t.get("nosleep"):
    os.environ["PATH"] = "/nonexistent"
if t.get("mount"):
    s.mount_of = lambda p: tuple(t["mount"])
if t.get("bad"):
    s.try_drive = lambda d: "It cannot hold links or programs."
sys.argv = ["setup.py"] + sys.argv[1:]
sys.exit(s.main())
'''

FAKE_BUILD = r'''
import json, os, signal, sys, time
a = sys.argv[1:]
t = json.loads(os.environ["DECKTEST"])["build"]
def opt(n): return a[a.index(n) + 1] if n in a else ""
def tell(**o): print("@@" + json.dumps(o), flush=True)
def put(p, s):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w", newline="").write(s)
W = opt("--work")
put(os.path.join(W, "args.json"), json.dumps({"args": a, "env": sorted(os.environ)}))
def stop(*_):
    if t.get("deaf"): return
    print("fake: stopped", flush=True)
    put(os.path.join(W, "stopped.txt"), "x")
    os._exit(3)
if hasattr(signal, "SIGTERM"): signal.signal(signal.SIGTERM, stop)
put(os.path.join(W, "pid.txt"), str(os.getpid()))
print("log text of the build", flush=True)
if t.get("built"):
    tell(t="part", stage=1, frac=1.0, say="Sora's data is already built")
else:
    tell(t="part", stage=1, frac=0.0, say="Making Sora's moves")
    tell(t="part", stage=1, frac=0.5, say="Valor Form ready")
    tell(t="alive")
end = time.time() + t.get("sleep", 0)
while time.time() < end: time.sleep(0.05)
if t.get("print"): print(t["print"], flush=True)
if t.get("fail"): tell(t="fail", say=t["fail"], log="x")
if t.get("exit"): sys.exit(t["exit"])
if t.get("cutcopy"):   # copy-to-deck.sh began while we built, and was cut off between its two renames
    addon, new = t["cutcopy"]
    os.makedirs(new)
    open(os.path.join(new, "gmodhearts-build.txt"), "w").write("Made by GMODHearts Setup, which may replace or delete this whole folder.\r\n")
    open(os.path.join(new, "owner.txt"), "w").write("77\n")
    os.rename(addon, os.path.join(new, "old"))
for f in (0.0, 0.3, 0.6, 1.0): tell(t="part", stage=2, frac=f, say="Making models %d" % (f * 10))
tell(t="note", say="A note of the build.")
import shutil
shutil.rmtree(os.path.join(W, "addon"), ignore_errors=True)
for rel, s in t["files"].items(): put(os.path.join(W, "addon", "kh2sora", *rel.split("/")), s)
if not t.get("unfinished"):
    put(os.path.join(W, "addon-made.json"), json.dumps({"key": "k", "kind": opt("--kind"), "music": "--no-music" not in a, "warnings": ["A note of the build.", "(Wisdom Form could not be made.)"]}))
'''

FILES = {"models/kh2sora/sora_body.mdl": "model 1", "models/kh2sora/sora_body.vvd": "vvd 1", "materials/models/kh2sora/a.vtf": "vtf", "sound/kh2sora/a.wav": "a", "sound/kh2sora_music/m.mp3": "m",
         "lua/kh2sora/gen/combat.lua": "c", "data_static/kh2sora/town/tt04.dat": "t"}
CODE = {"addon.json": "{}", "lua/autorun/kh2sora_init.lua": 'new\nCreateConVar("kh2sora_feature_drive", "0", 1)', "lua/kh2sora/cl_a.lua": "a", "maps/gm_test.bsp": "map"}


def sha(data):
    return hashlib.sha256(data if isinstance(data, bytes) else data.encode()).hexdigest()


def put(p, text="x", x=False):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(text if isinstance(text, bytes) else text.encode("utf-8"))
    if x:
        os.chmod(p, 0o755)
    return p


def raw(*p):
    with open(os.path.join(*p), "rb") as f:
        return f.read()


def get(*p):
    return raw(*p).decode("utf-8")


def tree(d):
    out = {}
    for r, ds, fs in os.walk(d):
        for f in fs + [x for x in ds if os.path.islink(os.path.join(r, x))]:
            p = os.path.join(r, f)
            out[os.path.relpath(p, d).replace("\\", "/")] = "link " + os.readlink(p) if os.path.islink(p) else sha(raw(p))
    return out


def rows(addon):
    s = get(addon, "gmodhearts-setup.txt")
    assert s.startswith(HEAD + "\r\n") and s.count("\n") == s.count("\r\n")
    return [x.split(" ", 1)[::-1] for x in s.split("\r\n")[1:] if x]


class Case(unittest.TestCase):
    """a made-up Deck: a GMODHearts folder with the real setup.py, Steam with Garry's Mod (Windows version), a Proton, the PC game"""
    maxDiff = None

    def setUp(self):
        self.root = os.path.realpath(tempfile.mkdtemp(prefix="deckt "))
        self.addCleanup(self.clean)
        self.top = os.path.join(self.root, "Down loads \u00e9", "GMODHearts")
        self.repo, self.kit, self.work = (os.path.join(self.top, n) for n in ("repo", "kit", "build"))
        self.steam, self.card = os.path.join(self.root, "home", ".local", "share", "Steam"), os.path.join(self.root, "media", "deck", "my card")
        self.common = os.path.join(self.steam, "steamapps", "common")
        self.gmod = os.path.join(self.common, "GarrysMod")
        self.addon = os.path.join(self.gmod, "garrysmod", "addons", "kh2sora")
        self.new = os.path.join(self.gmod, "garrysmod", "gmodhearts-new")
        self.keep = os.path.join(self.top, "your-files-kept")
        player = os.path.join(self.repo, "tools", "deck", "player")
        put(os.path.join(player, "setup.py"), get(PLAYER, "setup.py"))
        put(os.path.join(player, "build.py"), FAKE_BUILD)
        numbers = json.loads(get(REPO, "tools", "setup-numbers.json"))   # sizes and minutes of the test's own: a new measurement changes no test
        numbers["pc"].update(peak_gb=14.6, stays_gb=14.3, addon_gb=1.4)
        numbers["disc"].update(peak_gb=5.3, stays_gb=5.3, addon_gb=0.8)
        numbers["margin"], numbers["minutes"]["whole"] = 1.14, "50 to 65"
        numbers["minutes"]["step2"], numbers["shares"]["pc"] = "25 to 45", [19, 11, 8, 11, 1.5, 2.5]   # (fixed here: the real ones change with every measured version)
        put(os.path.join(self.repo, "tools", "setup-numbers.json"), json.dumps(numbers))
        for f in ("ident.py", "iso.py"):
            put(os.path.join(self.repo, "builder", "ps2", f), get(REPO, "builder", "ps2", f))
        for rel, s in CODE.items():
            put(os.path.join(self.repo, "addon", "kh2sora", *rel.split("/")), s)
        for k in setup.KIT_FILES:
            put(os.path.join(self.kit, *k.split("/")), "{}", x=True)
        self.pad = b"MZ\0 kh2pad 7 SDL 3.2 \0"
        put(os.path.join(self.kit, "gmod", PADDLL), self.pad)
        put(os.path.join(self.gmod, "garrysmod", "gameinfo.txt"))
        put(os.path.join(self.gmod, "bin", "win64", "studiomdl.exe"))
        put(os.path.join(self.gmod, "gmod_win64.exe"))
        put(os.path.join(self.steam, "steamapps", "appmanifest_4000.acf"))
        self.proton = os.path.join(self.common, "Proton 10.0")
        put(os.path.join(self.proton, "files", "bin", "wine"), x=True)
        self.kh2 = os.path.join(self.common, "KINGDOM HEARTS -HD 1.5+2.5 ReMIX-")
        put(os.path.join(self.kh2, EXE), "the game")
        put(os.path.join(self.kh2, "Image", "dt", "kh2_first.hed"))
        self.proc = os.path.join(self.root, "proc")
        os.makedirs(self.proc)
        slpm, idx = b"boot file", b"index"
        self.iso = put(os.path.join(self.root, "my disc", "KH2FM.iso"), ps2fix.make_iso({"SYSTEM.CNF": b"BOOT2 = cdrom0:\\SLPM_666.75;1\r\nVER = 1.01\r\n", "SLPM_666.75": slpm, "KH2.IDX": idx}))
        self.t = {"setup": os.path.join(player, "setup.py"), "exe": {hashlib.sha1(b"the game").hexdigest(): "Steam"}, "build": {"files": dict(FILES)},
                  "pins": {"slpm_sha1": hashlib.sha1(slpm).hexdigest(), "idx_sha1": hashlib.sha1(idx).hexdigest()}}
        self.env = {"GMODSORA_STEAM_ROOT": self.steam, "GMODHEARTS_PROC": self.proc, "GMODSORA_FREE": "%s=500" % self.root}
        self.drive = put(os.path.join(self.root, "drive.py"), DRIVE)

    def clean(self):
        if LINUX:
            subprocess.run(["chmod", "-R", "u+rwX", self.root], stderr=subprocess.DEVNULL)
        shutil.rmtree(self.root, onexc=lambda f, p, e: (os.chmod(p, 0o700), f(p)) if os.path.exists(p) and not LINUX else None)

    def environ(self):
        e = {k: v for k, v in os.environ.items() if not k.startswith(("GMOD", "DECKTEST"))}
        return dict(e, DECKTEST=json.dumps(self.t), **self.env)

    def start(self, *a, **k):
        return subprocess.Popen([sys.executable, "-I", "-B", self.drive, *a], env=self.environ(), stdin=k.pop("stdin", subprocess.PIPE), stdout=subprocess.PIPE, stderr=subprocess.PIPE, **k)

    def go(self, *a, want=0, ui=False, stdin=None):
        """--run to its end -> what it said"""
        p = self.start("--run", *(["--ui"] if ui else []), *a, stdin=subprocess.PIPE if ui else subprocess.DEVNULL)
        # (stdin stays open for the window's form: closing it means that the window is gone)
        out = p.stdout.read().decode("utf-8")
        err = p.stderr.read().decode("utf-8")
        rc = p.wait(60)
        for f in (p.stdin, p.stdout, p.stderr):
            if f:
                f.close()
        self.assertEqual(rc, want, out + err)
        self.assertEqual(err, "")
        return out

    def heard(self, out):
        return [json.loads(x[2:]) for x in out.splitlines() if x.startswith("@@")]

    def check(self, *a):
        before = tree(self.root)
        r = subprocess.run([sys.executable, "-I", "-B", self.drive, "--check", *a], env=self.environ(), stdin=subprocess.DEVNULL, capture_output=True)
        self.assertEqual((r.returncode, r.stderr), (0, b""))
        self.assertEqual(tree(self.root), before, "--check writes nothing")
        self.assertTrue(r.stdout.isascii())
        return json.loads(r.stdout)

    def page(self, name, *a):
        o = self.check(*a)
        self.assertFalse(o["ready"])
        self.assertEqual(o["page"]["page"], name, o)
        for s in o["page"]["say"]:
            self.assertNotIn("setup.sh", s)
            self.assertNotIn("start Setup again", s)
            self.assertNotIn("\u2014", s)
        self.assertLessEqual(set(o["page"]["commands"]), {"retry", "kh2", "iso", "gmod", "log", "close"})
        return " ".join([o["page"]["head"]] + o["page"]["say"])

    def installed(self, files=None, code=None):
        """every file of ours is there, unchanged, and in the list"""
        want = {r: sha(s) for r, s in {**(FILES if files is None else files), **(CODE if code is None else code)}.items()}
        have = tree(self.addon)
        self.assertEqual({r: have.get(r) for r in want}, want)
        self.assertEqual({r.replace("\\", "/"): h for r, h in rows(self.addon)}, want)
        self.assertFalse(os.path.exists(self.new))

    def link(self, target, at):
        os.makedirs(os.path.dirname(at), exist_ok=True)
        if LINUX:
            os.symlink(target, at)
        else:
            subprocess.run(["cmd", "/c", "mklink", "/J", at, target], check=True, stdout=subprocess.DEVNULL)


class Finding(Case):
    def test_all_there(self):
        o = self.check()
        self.assertTrue(o["ready"], o)
        self.assertEqual((o["kh2"], o["gmod"], o["proton"]), ({"kind": "pc", "path": self.kh2, "ok": True}, {"path": self.gmod, "ok": True}, {"name": "Proton 10.0", "ok": True}))
        self.assertEqual((o["music"], o["update"], o["page"], o["minutes"]), (True, False, None, "50 to 65"))
        self.assertAlmostEqual(o["need_gb"], 16.6 + 1.6)

    def move(self, a, b):
        os.makedirs(os.path.dirname(b), exist_ok=True)
        os.rename(a, b)

    def test_second_library(self):
        lib = os.path.join(self.root, "other", "lib rary")
        self.move(self.gmod, os.path.join(lib, "steamapps", "common", "GarrysMod"))
        self.page("no-gmod")
        put(os.path.join(self.steam, "steamapps", "libraryfolders.vdf"), '"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n}\n' % lib.replace("\\", "\\\\"))
        self.assertEqual(self.check()["gmod"]["path"], os.path.join(lib, "steamapps", "common", "GarrysMod"))

    def test_sd_card(self):
        self.env["GMODHEARTS_MEDIA"] = os.path.join(self.root, "media")
        for lib in (self.card, os.path.join(self.root, "media", "card2", "SteamLibrary")):
            at = os.path.join(lib, "steamapps", "common")
            self.move(self.gmod, os.path.join(at, "GarrysMod"))
            self.move(self.kh2, os.path.join(at, "KH"))
            o = self.check()
            self.assertEqual((o["ready"], o["gmod"]["path"], o["kh2"]["path"]), (True, os.path.join(at, "GarrysMod"), os.path.join(at, "KH")))
            self.gmod, self.kh2 = o["gmod"]["path"], o["kh2"]["path"]

    @unittest.skipUnless(LINUX, "home folder")
    def test_flatpak_and_heroic(self):
        home = os.path.join(self.root, "home")
        del self.env["GMODSORA_STEAM_ROOT"]
        self.env.update(HOME=home, GMODHEARTS_MEDIA=os.path.join(self.root, "nothing"))
        self.assertTrue(self.check()["ready"])
        flat = os.path.join(home, ".var", "app", "com.valvesoftware.Steam", ".local", "share", "Steam")
        self.move(self.steam, flat)
        o = self.check()
        self.assertTrue(o["ready"], o)
        self.assertTrue(o["gmod"]["path"].startswith(flat))
        epic = os.path.join(self.root, "elsewhere", "KH")
        self.move(o["kh2"]["path"], epic)
        self.page("no-kh2")
        put(os.path.join(home, ".config", "heroic", "legendaryConfig", "legendary", "installed.json"), json.dumps({"a": {"install_path": epic}, "b": 3}))
        self.assertEqual(self.check()["kh2"]["path"], epic)
        self.move(epic, os.path.join(home, "Games", "Heroic", "KH"))
        self.assertEqual(self.check()["kh2"]["path"], os.path.join(home, "Games", "Heroic", "KH"))

    def test_steams_mark_decides(self):   # a folder left over from an uninstalled game does not win
        put(os.path.join(self.card, "steamapps", "common", "GarrysMod", "garrysmod", "gameinfo.txt"))
        os.remove(os.path.join(self.steam, "steamapps", "appmanifest_4000.acf"))
        self.env["GMODHEARTS_MEDIA"] = os.path.join(self.root, "media")
        self.assertEqual(self.check()["gmod"]["path"], self.gmod)
        put(os.path.join(self.card, "steamapps", "appmanifest_4000.acf"))
        self.assertTrue(self.check()["gmod"]["path"].startswith(self.card))

    def test_no_gmod_and_wrong_folder(self):
        self.move(self.gmod, os.path.join(self.root, "g"))
        self.assertIn("Garry's Mod not found", self.page("no-gmod"))
        self.assertIn("no garrysmod/gameinfo.txt", self.page("no-gmod", "--gmod", self.root))
        g = os.path.join(self.root, "g")
        for p in (g, os.path.join(g, "garrysmod"), os.path.join(g, "bin", "win64"), os.path.join(g, "gmod_win64.exe"), g + os.sep):
            self.assertEqual(self.check("--gmod", p)["gmod"], {"path": g, "ok": True}, p)

    def test_linux_gmod(self):
        shutil.rmtree(os.path.join(self.gmod, "bin"))
        self.assertIn("A part of Garry's Mod is missing", self.page("linux-gmod"))
        os.remove(os.path.join(self.gmod, "gmod_win64.exe"))
        put(os.path.join(self.gmod, "hl2.sh"))
        s = self.page("linux-gmod")
        for w in ("Linux version", "Properties > Compatibility", "Proton version", "press Look again"):
            self.assertIn(w, s)
        self.assertIn("then start Setup again.", self.go(want=2))
        put(os.path.join(self.gmod, "bin", "studiomdl.exe"))
        self.assertIn("x86-64", self.page("linux-gmod"))

    def test_proton(self):
        os.rename(self.proton, os.path.join(self.common, "GE"))
        self.assertIn("Start Garry's Mod once", self.page("no-proton"))
        put(os.path.join(self.steam, "compatibilitytools.d", "GE-Proton11-20", "files", "bin", "wine"), x=True)
        for n in ("Proton - Experimental", "Proton 9.0 (Beta)", "Proton 10.0"):   # each one wins over those before it
            put(os.path.join(self.common, n, "files", "bin", "wine"), x=True)
            self.assertEqual(self.check()["proton"], {"name": n, "ok": True})
        self.page("no-proton", "--proton", self.root)
        self.assertEqual(self.check("--proton", os.path.join(self.steam, "compatibilitytools.d", "GE-Proton11-20"))["proton"]["name"], "GE-Proton11-20")

    def test_kh2(self):
        self.assertTrue(self.check("--kh2", os.path.join(self.kh2, EXE))["ready"])
        put(os.path.join(self.kh2, EXE), "a mod")
        self.assertIn("not the original ones", self.page("files"))
        other = os.path.join(self.common, "a second one")   # a right one wins over a changed one
        put(os.path.join(other, EXE), "the game")
        self.page("files", "--kh2", other)   # (its pictures are missing)
        put(os.path.join(other, "Image", "dt", "kh2_first.hed"))
        self.assertEqual(self.check()["kh2"]["path"], other)
        self.assertIn(self.root, self.page("no-kh2", "--kh2", self.root))
        shutil.rmtree(other)
        shutil.rmtree(self.kh2)
        s = self.page("no-kh2")
        self.assertIn("on the SD card", s)
        self.assertIn("--iso", self.go(want=2))

    def test_game_folders(self):
        self.move(self.kh2, os.path.join(self.root, "Games", "KH"))
        self.page("no-kh2")
        self.env["GMODSORA_GAME_FOLDERS"] = "%s;%s" % (os.path.join(self.root, "nosuch"), os.path.join(self.root, "Games"))
        self.assertEqual(self.check()["kh2"]["path"], os.path.join(self.root, "Games", "KH"))

    def test_disc(self):
        o = self.check("--iso", self.iso)
        self.assertEqual((o["ready"], o["kh2"]), (True, {"kind": "disc", "path": self.iso, "ok": True}))
        self.assertAlmostEqual(o["need_gb"], 6.0 + 0.9)
        self.assertTrue(any("in HD from your own" in s for s in o["fine"]))
        put(os.path.join(self.kh2, EXE), "a mod")
        self.assertTrue(any("comes from your disc" in s for s in self.check("--iso", self.iso)["fine"]))
        self.assertIn("SLPM-66675", self.page("disc", "--iso", put(os.path.join(self.root, "x.iso"), "no disc")))
        self.t["pins"]["idx_sha1"] = "0"
        self.page("disc", "--iso", self.iso)
        self.page("no-iso", "--iso", os.path.join(self.root, "gone.iso"))
        self.page("no-iso", "--kind", "disc")
        self.assertFalse(self.check("--iso", self.iso, "--kh2", self.kh2)["ready"])

    def test_kit(self):
        put(os.path.join(self.kit, "kit.json"), json.dumps({"files": {"dotnet/dotnet": sha("{}"), "licenses/x.txt": "0", "tools/a": sha("a")}}))
        self.assertIn("missing: ", self.page("kit"))
        put(os.path.join(self.kit, "tools", "a"), "b")
        self.assertIn("changed: ", self.page("kit"))
        put(os.path.join(self.kit, "tools", "a"), "a")
        self.assertTrue(self.check()["ready"])
        os.remove(os.path.join(self.kit, "wine", "wine.sh"))
        self.page("kit")

    @unittest.skipUnless(LINUX, "file marks")
    def test_kit_marks(self):
        os.chmod(os.path.join(self.kit, "dotnet", "dotnet"), 0o644)
        self.assertIn("on the Deck itself", self.page("kit"))

    def test_our_own_files(self):
        put(os.path.join(self.repo, "addon", "kh2sora-files.txt"), "addon.json\nlua/kh2sora/gone.lua\n")
        self.assertIn("gone.lua", self.page("kit"))
        os.remove(os.path.join(self.repo, "tools", "setup-numbers.json"))
        self.page("kit")

    def test_space(self):
        def free(work, gmod):
            self.env["GMODSORA_FREE"] = "%s=%s;%s=%s" % (self.gmod, gmod, self.top, work)
        free(16.6, 1.6)
        self.assertTrue(self.check()["ready"])
        free(16.6, 1.5)
        s = self.page("space")
        self.assertIn("(1.5 GB free, Setup needs about 1.6 GB there)", s)
        self.assertIn("Free at least 0.1 GB more there: Garry's Mod is on that drive", s)
        self.assertNotIn("Most of it", s)
        free(10, 1.6)
        s = self.page("space")
        self.assertIn("Free at least 6.6 GB more there, or move the GMODHearts folder", s)
        self.assertIn("afterwards you may delete the folder", s)
        self.env["GMODSORA_FREE"] = "%s=18.1" % self.root   # one drive for both: the sum
        self.assertIn("needs about 18.2 GB", self.page("space"))
        self.assertTrue(self.check("--iso", self.iso)["ready"])
        self.go(want=2)
        self.assertFalse(os.path.exists(self.work))

    def two(self, kind, left=(), sizes=(1, 1), free=(99, 99)):
        """check_space with made-up drives that have the same name for the player -> None or the Stop"""
        s = importlib.util.spec_from_file_location("deck_setup", os.path.join(PLAYER, "setup.py"))
        m = importlib.util.module_from_spec(s)
        s.loader.exec_module(m)
        n = lambda p: 0 if p.startswith(self.work) else 1
        m.drive, m.drive_size = lambda p: ("this Deck's own drive", free[n(p)]), lambda p: str(sizes[n(p)])
        m.folder_gb = lambda p: dict(left).get(os.path.basename(p), 0)
        look = m.Look.__new__(m.Look)
        look.num, look.work, look.gmod, look.kind = {"x": 1}, self.work, self.gmod, kind
        look.asked = lambda k, what: {"pc": {"peak_gb": 16.0, "addon_gb": 2.0}, "disc": {"peak_gb": 6.0, "addon_gb": 1.0}}[k][what]
        with mock.patch.dict(os.environ):
            os.environ.pop("GMODSORA_FREE", None)
            try:
                return look.check_space()
            except m.Stop as e:
                return e

    def test_space_of_two_drives(self):
        """(review 2026-12-28) each drive by itself, also when both have the same name; the other game's build is no room"""
        self.assertIsNone(self.two("pc", sizes=(1, 2), free=(16, 2)))
        self.assertIsNotNone(self.two("pc", sizes=(1, 2), free=(5, 99)))
        self.assertIsNotNone(self.two("pc", sizes=(1, 2), free=(99, 1)))
        self.assertIsNotNone(self.two("pc", sizes=(1, 1), free=(17, 17)))   # one drive: the sum
        self.assertIsNotNone(self.two("disc", left={"kh2": 14.0}, free=(4, 4)))
        self.assertIsNone(self.two("disc", left={"kh2-ps2": 5.0}, free=(4, 4)))

    @unittest.skipUnless(LINUX, "kinds of drives")
    def test_drive_without_rights(self):
        for mount, word in ((("/x", "exfat", ["rw"]), "EXFAT"), (("/x", "fuseblk", ["rw"]), "NTFS or exFAT"), (("/x", "ext4", ["rw", "noexec"]), "programs run")):
            self.t["mount"] = mount
            self.assertIn(word, self.page("bad-drive"))
        self.t["mount"] = ("/x", "9p", ["rw"])   # an unknown kind: found out by trying, and nothing stays behind
        self.t["bad"] = True
        self.assertIn("It cannot hold links", self.go(want=2))
        self.assertFalse(os.path.exists(self.work))
        self.t["bad"] = False
        self.t["mount"] = ("/x", "ext4", ["rw"])
        self.assertTrue(self.check()["ready"])

    def test_work_folder(self):
        put(os.path.join(self.work, "mine.txt"))
        self.assertIn("did not make", self.page("other"))
        self.go(want=2)
        self.assertEqual(os.listdir(self.work), ["mine.txt"])
        shutil.rmtree(self.work)
        put(os.path.join(self.top, "setup.log"), "another program")
        self.page("other")
        self.page("other", "--work", os.path.join(self.kh2, "w"))
        self.page("other", "--work", os.path.join(self.root, "w" * 200))

    def test_two_things_at_once(self):   # the terminal hears all of it
        shutil.rmtree(self.kh2)
        shutil.rmtree(self.proton)
        s = self.go(want=2)
        self.assertIn("KH2 not found", s)
        self.assertIn("Setup needs Proton", s)
        o = self.check()
        self.assertEqual((o["page"]["page"], [p["page"] for p in o["more"]]), ("no-kh2", ["no-proton"]))

    def test_game_runs(self):
        for words, yes in ((["/home/x/steam-launch-wrapper", "SteamLaunch", "AppId=4000", "--", "x"], True), ([os.path.join(self.gmod, "gmod_win64.exe"), "-w"], True),
                           (["Z:" + self.gmod.replace("/", "\\") + "\\bin\\win64\\gmod.exe"], True), (["kate", os.path.join(self.gmod, "readme.txt")], False), (["AppId=40001"], False)):
            put(os.path.join(self.proc, "123", "cmdline"), b"\0".join(w.encode() for w in words) + b"\0")
            o = self.check()
            self.assertEqual(o["ready"], not yes, words)
            if yes:
                self.assertEqual(o["page"]["page"], "game-open")
        self.assertEqual(setup.game_runs(self.gmod), False)

    def test_a_developer_checkout(self):
        put(os.path.join(self.repo, "docs", "RESUME.md"))
        put(os.path.join(self.repo, "tools", "dev-paths.json"), json.dumps({"protected": [self.gmod]}))
        o = self.check("--work", os.path.join(self.root, "w"))
        self.assertIn("protected", str(o["page"]["say"]))
        self.assertFalse(self.check()["ready"])

    def test_a_path_as_players_give_it(self):
        d = os.path.join(self.root, "it's here")
        os.makedirs(d)
        self.assertEqual(setup.clean_path('  "%s/" ' % d), d)
        self.assertEqual(setup.clean_path(d), d)
        self.assertEqual(setup.clean_path(""), "")
        if LINUX:
            self.assertEqual(setup.clean_path("'%s'" % d.replace("'", "'\\''")), d)
            self.assertEqual(setup.clean_path("file://" + d.replace(" ", "%20")), d)


class Installing(Case):
    def test_first_time_and_again(self):
        out = self.go("--yes")
        self.installed()
        for s in ("Kingdom Hearts II:  %s (Steam)" % self.kh2, "Step 1 of 3: building", "Step 2 of 3", "Step 3 of 3", "   Making Sora's moves", "Setup done: GMODHearts built into %s" % self.addon,
                  "A note of the build.", "(Wisdom Form could not be made.)", "hold Q and choose Utilities", "Some parts are still switched off", "controller file installed", "You may delete the folder %s" % self.work):
            self.assertIn(s, out)
        self.assertEqual(out.count("A note of the build."), 1)
        self.assertNotIn("@@", out)
        self.assertNotIn("not from Setup", out)
        self.assertEqual(get(self.gmod, "garrysmod", "lua", "bin", PADDLL).encode(), self.pad)
        a = json.loads(get(self.work, "args.json"))["args"]
        self.assertEqual(a, ["--kind", "pc", "--repo", self.repo, "--kit", self.kit, "--work", self.work, "--studiomdl", os.path.join(self.gmod, "bin", "win64", "studiomdl.exe"),
                             "--wine", os.path.join(self.proton, "files", "bin", "wine"), "--image", os.path.join(self.kh2, "Image", "dt"), "--exe", os.path.join(self.kh2, EXE)])
        self.assertTrue(get(self.top, "setup.log").startswith("GMODHearts Setup "))
        self.assertTrue(os.path.isfile(os.path.join(self.work, MARK)))
        # again: nothing is written anew
        before = os.stat(os.path.join(self.addon, "lua", "kh2sora", "cl_a.lua")).st_mtime_ns
        self.t["build"]["built"] = True
        o = self.check()
        self.assertEqual((o["ready"], o["update"], o["last"], o["music"], o["built"], o["minutes"]), (True, True, "pc", True, True, "25 to 45"))
        out = self.go("--yes")
        self.assertIn("Step 1 of 3: Sora's data is already built, nothing to do.", out)
        self.assertIn("already there: %s" % os.path.join(self.addon, "addon.json"), get(self.top, "setup.log"))
        self.assertEqual(os.stat(os.path.join(self.addon, "lua", "kh2sora", "cl_a.lua")).st_mtime_ns, before)
        self.installed()
        self.assertFalse(os.path.exists(self.keep))

    def test_disc_and_options(self):
        del self.t["build"]["files"]["sound/kh2sora_music/m.mp3"]
        self.go("--yes", "--iso", self.iso, "--no-music")
        a = json.loads(get(self.work, "args.json"))["args"]
        self.assertEqual(a[a.index("--iso"):], ["--iso", self.iso, "--image", os.path.join(self.kh2, "Image", "dt"), "--no-music"])
        # the same disc next time, without a word; and "without the music" is remembered
        put(os.path.join(self.addon, "lua", "kh2sora", "gen", "hud.lua"), "camp.2ld (PS2 disc)")
        o = self.check()
        self.assertEqual((o["ready"], o["kh2"]["kind"], o["kh2"]["path"], o["music"], o["last"]), (True, "disc", self.iso, False, "disc"))
        self.assertIn("(as last time)", self.go("--yes"))
        self.assertEqual(self.check("--kh2", self.kh2)["kh2"]["kind"], "pc")
        # the image is gone: never the PC game without a word
        os.rename(self.iso, self.iso + ".away")
        s = self.page("which-game")
        self.assertIn("Your Sora was made from your PS2 disc", s)
        o = self.check()   # (what the window then gives on "Look again": the PC game, as the page says)
        self.assertEqual(o["kh2"], {"kind": "pc", "path": self.kh2, "ok": True})
        self.assertTrue(self.check("--kh2", o["kh2"]["path"])["ready"])

    def test_the_windows_lines(self):
        o = self.heard(self.go(ui=True))
        self.assertEqual(o[0], {"t": "parts", "names": [p[0] for p in setup.PARTS]})
        now = [x["part"] for x in o if x["t"] == "now"]
        self.assertEqual((now[0], now[-1], now), (0, 5, sorted(set(now))))
        bar = [x["frac"] for x in o if x["t"] == "bar"]
        self.assertEqual((bar[0], bar[-1], bar), (0, 1, sorted(bar)))
        self.assertAlmostEqual(bar[1], 19 * 0.5 / 53, 3)   # half of the first part, by its minutes
        kinds = [x["t"] for x in o]
        self.assertEqual(kinds.count("copy"), 1)
        self.assertIn("alive", kinds)
        self.assertEqual(kinds[-1], "done")
        self.assertEqual((o[-1]["work"], o[-1]["notes"]), (self.work, ["A note of the build.", "(Wisdom Form could not be made.)"]))
        self.assertIsInstance(o[-1]["work_gb"], float)

    def test_a_failed_build_changes_nothing(self):
        self.go("--yes")
        before = tree(self.gmod)
        for b, page, words in (({"fail": "The town could not be made. Start Setup again.", "exit": 1}, "failed", "The town could not be made"),
                               ({"print": "x: unsupported KH2 exe: y", "exit": 1}, "files", "not the original ones"), ({"print": "OSError: [Errno 28] no room", "exit": 1}, "failed", "The drive is full"),
                               ({"exit": 1}, "failed", "finished parts are kept"), ({"unfinished": True}, "failed", "finished parts are kept"), ({"files": {"a.txt": "x"}}, "failed", "finished parts are kept")):
            self.t["build"] = dict({"files": dict(FILES, **{"sound/kh2sora/a.wav": "new"})}, **b)
            if os.path.exists(os.path.join(self.work, "addon-made.json")):
                os.remove(os.path.join(self.work, "addon-made.json"))
            o = self.heard(self.go("--kh2", self.kh2, ui=True, want=1))[-1]
            self.assertEqual((o["t"], o["page"]), ("page", page))
            self.assertIn(words, str(o))
            self.assertIn("What is in your Garry's Mod now was not changed.", o["say"])
            self.assertEqual(tree(self.gmod), before)
        self.assertIn("Details: " + os.path.join(self.top, "setup.log"), self.go("--yes", want=1))

    def test_the_players_files(self):
        """Setup.ps1's I1 and R2: only listed, unchanged files are replaced or removed"""
        self.go("--yes")
        mine = {"lua/autorun/my_binds.lua": "mine", "sound/kh2sora/my_voice.wav": "mine", "lua/kh2sora/cl_a.lua": "changed by me", "models/kh2sora/sora_body.mdl": "my model", "sound/kh2sora/a.wav": "changed, and not made any more"}
        for r, s in mine.items():
            put(os.path.join(self.addon, *r.split("/")), s)
        files, code = {r: s for r, s in FILES.items() if r not in ("sound/kh2sora/a.wav", "data_static/kh2sora/town/tt04.dat")}, dict(CODE, **{"lua/kh2sora/cl_b.lua": "b"})
        self.t["build"]["files"] = files
        put(os.path.join(self.repo, "addon", "kh2sora", "lua", "kh2sora", "cl_b.lua"), "b")
        out = self.go("--yes")
        self.installed(files, code)
        have = tree(self.addon)
        self.assertNotIn("data_static/kh2sora/town/tt04.dat", have)   # ours, unchanged, of the older version
        for r in ("lua/autorun/my_binds.lua", "sound/kh2sora/my_voice.wav", "sound/kh2sora/a.wav"):
            self.assertEqual(have[r], sha(mine[r]))
        self.assertEqual(tree(self.keep), {r: sha(mine[r]) for r in ("lua/kh2sora/cl_a.lua", "models/kh2sora/sora_body.mdl")})
        self.assertIn("3 file(s) in %s are not from Setup and stay" % self.addon, out)
        self.assertIn("2 of Setup's files had been changed by you", out)
        # another version of the same file: a second copy beside the first; the same one again: none
        for text, n in (("changed again", 3), ("changed by me", 3)):
            put(os.path.join(self.addon, "lua", "kh2sora", "cl_a.lua"), text)
            self.go("--yes")
            self.assertEqual(len(tree(self.keep)), n)
        self.assertEqual(get(self.keep, "lua", "kh2sora", "cl_a.lua.2"), "changed again")

    def test_a_folder_made_by_hand(self):
        for r, s in {"addon.json": "mine", "gmodhearts-setup.txt": "my notes", "gmodhearts-setup.txt.new": "my notes too"}.items():
            put(os.path.join(self.addon, r), s)
        self.go("--yes")
        self.installed()
        self.assertEqual(tree(self.keep), {"addon.json": sha("mine"), "gmodhearts-setup.txt": sha("my notes"), "gmodhearts-setup.txt.new": sha("my notes too")})

    def test_a_list_cannot_lead_out(self):
        self.go("--yes")
        out = put(os.path.join(self.gmod, "garrysmod", "addons", "other", "x.lua"), "other")
        with open(os.path.join(self.addon, "gmodhearts-setup.txt"), "ab") as f:
            for r in ("..\\other\\x.lua", "lua\\..\\..\\other\\x.lua", out):
                f.write(("%s %s\r\n" % (sha("other"), r)).encode())
        self.go("--yes")
        self.assertEqual(get(out), "other")

    def test_stale_files_of_an_older_release(self):
        put(os.path.join(self.repo, "addon", "kh2sora-files.txt"), "\n".join(CODE))
        put(os.path.join(self.repo, "addon", "kh2sora", "lua", "kh2sora", "old.lua"), "old")
        put(os.path.join(self.repo, "addon", "kh2sora", "sound", "x.wav"), "never from the repo")
        self.go("--yes")
        self.installed()
        self.assertEqual(len(tree(self.addon)), len(FILES) + len(CODE) + 1)

    def test_models_last(self):
        self.go("--yes")
        self.t["build"]["files"] = dict(FILES, **{"models/kh2sora/sora_body.mdl": "model 2", "sound/kh2sora/a.wav": "2"})
        self.go("--yes")
        log = get(self.top, "setup.log")
        away, wav, mdl = (log.index(s + os.path.join(self.addon, *r.split("/"))) for s, r in (("away first: ", "models/kh2sora/sora_body.mdl"), ("wrote ", "sound/kh2sora/a.wav"), ("wrote ", "models/kh2sora/sora_body.mdl")))
        self.assertTrue(away < wav < mdl)

    def test_a_power_cut_in_the_copy(self):
        self.go("--yes")
        put(os.path.join(self.addon, "my.txt"), "mine")
        two = {r: s + " 2" for r, s in FILES.items()}
        self.t["build"]["files"] = two
        for n in (1, 3, 5):
            self.t["build"]["files"] = {r: "%s %d" % (s, n) for r, s in FILES.items()}
            self.t["cut"] = n
            self.go("--yes", want=9)
            self.assertTrue(os.path.isdir(self.new))
            del self.t["cut"]
            self.go("--yes")
            self.installed(self.t["build"]["files"])
            self.assertEqual(get(self.addon, "my.txt"), "mine")
            self.assertFalse(os.path.exists(self.keep), "nothing of ours was taken for the player's")

    def test_a_fault_in_the_copy(self):
        self.go("--yes")
        self.t["build"]["files"] = {r: s + " 2" for r, s in FILES.items()}
        self.t["break"] = 2
        o = self.heard(self.go(ui=True, want=1))[-1]
        self.assertIn("partly old and partly new: press Try again, that repairs it.", str(o["say"]))
        self.assertFalse(os.path.exists(self.new))
        del self.t["break"]
        self.go("--yes")
        self.installed(self.t["build"]["files"])
        self.assertFalse(os.path.exists(self.keep))

    def test_somebody_elses_new_folder(self):
        put(os.path.join(self.new, "mine.txt"))
        self.assertIn("did not make", self.page("other"))
        self.go(want=2)
        self.assertEqual(os.listdir(self.new), ["mine.txt"])

    def test_the_copy_from_the_pc(self):
        """tools/deck/copy-to-deck.sh uses the same folder: the Sora of before in it goes back, a running copy is left alone"""
        self.go("--yes")
        put(os.path.join(self.new, MARK))
        put(os.path.join(self.new, "owner.txt"), "77\n")
        os.rename(self.addon, os.path.join(self.new, "old"))
        put(os.path.join(self.proc, "77", "cmdline"), b"bash\0/x/copy-to-deck.sh\0")
        before = tree(self.gmod)
        self.assertIn("still running", self.go("--yes", want=2))
        self.assertEqual(tree(self.gmod), before)
        put(os.path.join(self.proc, "77", "cmdline"), b"bash\0")
        self.t["build"].update({"exit": 1})
        self.go("--yes", want=1)
        self.installed()

    def test_a_copy_cut_off_while_the_build_ran(self):
        """(review 2026-12-28) the Sora of before is then only in gmodhearts-new/old: it goes back, with what the player put into it"""
        self.go("--yes")
        mine = put(os.path.join(self.addon, "lua", "mine.lua"), "the player's own")
        self.t["build"]["cutcopy"] = [self.addon, self.new]
        self.go("--yes")
        self.assertEqual(get(mine), "the player's own")
        self.installed()

    def test_an_empty_log(self):
        put(os.path.join(self.top, "setup.log"), "my own notes")
        self.assertIn("not from GMODHearts", self.page("other"))
        put(os.path.join(self.top, "setup.log"), "")   # what a full drive or a power cut leaves
        self.assertTrue(self.check()["ready"])
        self.go("--yes")

    def test_links(self):
        self.go("--yes")
        out = os.path.join(self.root, "outside")
        put(os.path.join(out, "precious.lua"), "mine")
        self.link(out, os.path.join(self.addon, "lua", "dev"))   # the player's own, where Setup writes nothing: it stays and is not entered
        self.assertTrue(self.check()["ready"])
        self.go("--yes")
        self.assertTrue(os.path.exists(os.path.join(self.addon, "lua", "dev", "precious.lua")))
        for rel in ("sound/own", "lua/autorun"):
            at = os.path.join(self.addon, *rel.split("/"))
            if os.path.isdir(at):
                os.rename(at, at + ".away")
            self.link(out, at)
            self.assertIn("is a link to somewhere else", self.page("other"))
            os.rmdir(at) if not LINUX else os.unlink(at)
            if os.path.isdir(at + ".away"):
                os.rename(at + ".away", at)
        shutil.rmtree(self.addon) if not LINUX else (os.unlink(os.path.join(self.addon, "lua", "dev")), shutil.rmtree(self.addon))
        self.link(out, self.addon)
        self.page("other")
        self.assertEqual(os.listdir(out), ["precious.lua"])

    def test_controller_file(self):
        at = os.path.join(self.gmod, "garrysmod", "lua", "bin", PADDLL)
        put(at, "somebody else's")
        self.assertIn("is not from GMODHearts: not changed", self.go("--yes"))
        self.assertEqual(get(at), "somebody else's")
        put(at, "MZ kh2pad 6 SDL 3.1 ")
        self.assertIn("controller file installed", self.go("--yes"))
        self.assertIn("already there", self.go("--yes"))
        put(at, "MZ kh2pad 6 SDL 3.1 ")
        os.link(at, os.path.join(self.root, "twin"))
        self.assertIn("hard link", self.go("--yes"))
        self.assertEqual(os.listdir(os.path.dirname(at)), [PADDLL])

    def test_twilight_town_is_new(self):
        self.go("--yes")
        put(os.path.join(self.repo, "addon", "kh2sora", "maps", "gm_twilight_town.bsp"))
        self.t["build"]["files"] = dict(FILES, **{"lua/kh2sora/gen/town_tt04.lua": "x"})
        self.assertIn("New: Twilight Town.", self.go("--yes"))
        self.assertNotIn("New: Twilight Town.", self.go("--yes"))

    def test_the_game_is_started_meanwhile(self):
        self.t["build"]["sleep"] = 1.5
        p = self.start("--run", "--ui")
        lines = []

        def until(t):
            while True:
                s = p.stdout.readline().decode()
                self.assertTrue(s, lines)
                lines.append(s)
                if s.startswith("@@") and json.loads(s[2:])["t"] == t:
                    return json.loads(s[2:])
        until("alive")
        at = put(os.path.join(self.proc, "5", "cmdline"), b"x\0SteamLaunch\0AppId=4000\0y\0")
        self.assertIn("Please close Garry's Mod", until("wait")["say"])
        self.assertFalse(os.path.exists(self.addon))
        shutil.rmtree(os.path.dirname(at))
        until("go")
        until("copy")
        until("done")
        p.communicate()
        self.assertEqual(p.returncode, 0)
        self.installed()

    def test_a_second_setup(self):
        self.t["build"]["sleep"] = 30
        p = self.start("--run", "--ui")
        self.wait_for(os.path.join(self.work, "pid.txt"))
        self.assertIn("still running", self.page("second"))
        other = os.path.join(self.root, "w2")
        self.page("second", "--work", other)   # the same Garry's Mod
        self.go("--work", other, want=2)
        p.stdin.close()   # the window is gone
        out = p.stdout.read().decode()
        self.assertEqual(p.wait(30), 3)
        p.stdout.close()
        p.stderr.close()
        self.assertEqual(self.heard(out)[-1]["page"], "stopped")
        self.assertFalse(os.path.exists(self.addon))
        self.t["build"]["sleep"] = 0
        self.go("--yes")
        self.installed()

    def wait_for(self, p, s=20):
        end = time.time() + s
        while not os.path.exists(p) or not os.path.getsize(p):
            self.assertLess(time.time(), end, p)
            time.sleep(0.05)


@unittest.skipUnless(LINUX, "links, rights, signals and upper and lower case: in Linux")
class OnLinux(Case):
    wait_for = Installing.wait_for

    def test_upper_and_lower_case(self):
        self.go("--yes")
        a = lambda *p: os.path.join(self.addon, *p)   # noqa: E731
        os.rename(a("lua", "kh2sora"), a("lua", "KH2Sora"))
        os.rename(a("addon.json"), a("Addon.JSON"))   # ours, unchanged
        put(a("sound", "kh2sora", "A.WAV"), "mine")   # another file for Linux, the same one for the game
        put(a("lua", "KH2Sora", "My.lua"), "mine")
        self.go("--yes")
        self.installed()
        have = tree(self.addon)
        self.assertEqual(sorted(r for r in have if r not in FILES and r not in CODE), ["gmodhearts-setup.txt", "lua/kh2sora/My.lua"])
        self.assertEqual(tree(self.keep), {"sound/kh2sora/A.WAV": sha("mine")})

    def test_the_games_folders_in_other_case(self):
        os.makedirs(os.path.join(self.gmod, "garrysmod", "Lua", "Bin"))
        os.makedirs(os.path.join(self.gmod, "garrysmod", "Addons"))
        self.go("--yes")
        self.assertTrue(os.path.isfile(os.path.join(self.gmod, "garrysmod", "Lua", "Bin", PADDLL)))
        self.assertTrue(os.path.isfile(os.path.join(self.gmod, "garrysmod", "Addons", "kh2sora", "addon.json")))
        self.assertFalse(os.path.exists(os.path.join(self.gmod, "garrysmod", "lua")))

    def test_marks(self):
        for r, _d, fs in os.walk(os.path.join(self.repo, "addon")):
            for f in fs:
                os.chmod(os.path.join(r, f), 0o500)
        old = os.umask(0o077)
        try:
            self.go("--yes")
        finally:
            os.umask(old)
        for r, ds, fs in os.walk(self.addon):
            self.assertEqual({os.stat(os.path.join(r, x)).st_mode & 0o777 for x in fs} - {0o644}, set())
            self.assertEqual({os.stat(os.path.join(r, x)).st_mode & 0o777 for x in ds} - {0o755}, set())

    def test_links_to_files(self):
        self.go("--yes")
        out = put(os.path.join(self.root, "outside.lua"), "mine")
        at = os.path.join(self.addon, "lua", "kh2sora", "cl_a.lua")
        os.remove(at)
        os.symlink(out, at)
        self.assertIn("cl_a.lua is a link", self.page("other"))
        os.remove(at)
        os.link(out, at)   # a hard link is no danger: the file is put in its place, never written over
        self.go("--yes")
        self.installed()
        self.assertEqual(get(out), "mine")
        os.symlink(self.root, self.keep) if not os.path.exists(self.keep) else (shutil.rmtree(self.keep), os.symlink(self.root, self.keep))
        self.page("other")

    def test_not_writable(self):
        os.chmod(os.path.join(self.gmod, "garrysmod"), 0o555)
        self.assertIn("write-protected", self.page("other"))
        os.chmod(os.path.join(self.gmod, "garrysmod"), 0o755)
        os.chmod(self.top, 0o555)
        self.page("bad-drive")

    def test_a_real_try_of_the_drive(self):
        self.assertEqual(setup.try_drive(self.root), "")
        if os.path.isdir("/mnt/c/Windows"):   # (Windows' drive in WSL keeps no marks) nothing is written: it is only asked for its kind
            self.assertEqual(setup.mount_of("/mnt/c/Windows")[1], "9p")

    def gone(self, pid, s=10):
        end = time.time() + s
        while os.path.exists("/proc/%s" % pid) and "\nState:\tZ" not in get("/proc/%s/status" % pid):
            self.assertLess(time.time(), end, "still runs: %s" % pid)
            time.sleep(0.05)

    def test_stops(self):
        self.go("--yes")
        before = tree(self.gmod)
        self.t["build"]["sleep"] = 60
        for sig, ui in ((signal.SIGTERM, True), (signal.SIGINT, False), (signal.SIGHUP, False)):
            for f in ("pid.txt", "stopped.txt"):
                os.path.exists(os.path.join(self.work, f)) and os.remove(os.path.join(self.work, f))
            p = self.start("--run", *(["--ui", "--kh2", self.kh2] if ui else ["--yes"]))
            self.wait_for(os.path.join(self.work, "pid.txt"))
            p.send_signal(sig)
            out = p.stdout.read().decode()
            self.assertEqual(p.wait(20), 3, out)
            for f in (p.stdin, p.stdout, p.stderr):
                f.close()
            self.assertTrue(os.path.exists(os.path.join(self.work, "stopped.txt")))
            self.gone(get(self.work, "pid.txt"))
            self.assertEqual(tree(self.gmod), before)
            self.assertIn("next time Setup goes on from there", out)

    def test_a_build_that_does_not_stop(self):
        self.t["build"].update(sleep=60, deaf=True)
        self.t["patience"] = 1
        p = self.start("--run", "--ui")
        self.wait_for(os.path.join(self.work, "pid.txt"))
        p.terminate()
        p.stdout.read()
        self.assertEqual(p.wait(20), 3)
        self.gone(get(self.work, "pid.txt"))
        for f in (p.stdin, p.stdout, p.stderr):
            f.close()

    def test_setup_is_killed(self):
        """nothing goes on building without it; and while something does, no other Setup starts in the same folder"""
        self.t["build"].update(sleep=6, deaf=True)
        p = self.start("--run", "--ui")
        self.wait_for(os.path.join(self.work, "pid.txt"))
        p.kill()
        p.communicate()
        self.page("second")
        self.gone(get(self.work, "pid.txt"), 15)
        self.t["build"].update(sleep=60, deaf=False)
        os.remove(os.path.join(self.work, "pid.txt"))
        p = self.start("--run", "--ui")
        self.wait_for(os.path.join(self.work, "pid.txt"))
        p.kill()
        p.communicate()
        self.gone(get(self.work, "pid.txt"), 5)

    def test_no_stop_in_the_copy(self):
        self.t["build"]["files"] = dict(FILES, **{"sound/kh2sora/n%04d.wav" % n: "x%d" % n for n in range(3000)})
        p = self.start("--run", "--ui")
        for raw in p.stdout:
            if b'"copy"' in raw:
                p.terminate()
                p.stdin.close()
                break
        out = p.stdout.read().decode()
        self.assertEqual(p.wait(60), 0, out)
        self.assertIn('"done"', out)
        p.stdout.close()
        p.stderr.close()
        self.installed(self.t["build"]["files"])

    def test_the_window_is_gone_in_the_copy(self):   # nobody reads any more
        self.t["build"]["files"] = dict(FILES, **{"sound/kh2sora/n%04d.wav" % n: "x%d" % n for n in range(3000)})
        p = self.start("--run", "--ui")
        for raw in p.stdout:
            if b'"copy"' in raw:
                break
        for f in (p.stdin, p.stdout, p.stderr):
            f.close()
        self.assertEqual(p.wait(60), 0)
        self.installed(self.t["build"]["files"])

    def test_steams_own_variables_do_not_reach_the_build(self):
        self.env.update(LD_PRELOAD="", STEAM_COMPAT_DATA_PATH="x", WINEPREFIX="/x", PYTHONPATH="/x")
        self.go("--yes")
        env = json.loads(get(self.work, "args.json"))["env"]
        self.assertFalse({"LD_PRELOAD", "STEAM_COMPAT_DATA_PATH", "WINEPREFIX", "PYTHONPATH"} & set(env))

    def test_awake(self):
        self.t["nosleep"] = True
        self.assertIn("could not switch off the Deck's sleep", self.go("--yes"))
        self.assertTrue(any("could not switch off" in s for s in self.check()["fine"]))
        if shutil.which("systemd-inhibit"):
            del self.t["nosleep"]
            self.assertRegex(self.go("--yes"), "The Deck (stays awake|does not fall asleep)")

    def test_as_root(self):
        if subprocess.run(["sudo", "-n", "true"], stderr=subprocess.DEVNULL).returncode:
            self.skipTest("no sudo here")
        r = subprocess.run(["sudo", "-n", "env", *("%s=%s" % kv for kv in self.environ().items() if kv[0].startswith(("GMOD", "DECK"))), sys.executable, "-I", "-B", self.drive, "--run", "--yes"], capture_output=True, text=True)
        self.assertEqual((r.returncode, "without sudo" in r.stdout), (2, True), r.stdout + r.stderr)
        self.assertFalse(os.path.exists(self.work))

    def test_a_terminal_asks(self):
        import pty
        shutil.move(self.kh2, os.path.join(self.root, "K H"))
        shutil.move(self.gmod, os.path.join(self.root, "GM"))
        a, b = pty.openpty()
        p = subprocess.Popen([sys.executable, "-I", "-B", self.drive, "--run"], env=self.environ(), stdin=b, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        os.write(a, ("'%s'\n'%s'\n" % (os.path.join(self.root, "GM"), os.path.join(self.root, "K H"))).encode())
        out, err = p.communicate(timeout=60)
        os.close(a)
        os.close(b)
        self.assertEqual(p.returncode, 0, out.decode() + err.decode())
        self.assertTrue(os.path.isfile(os.path.join(self.root, "GM", "garrysmod", "addons", "kh2sora", "addon.json")))


@unittest.skipIf(LINUX, "the real Setup.ps1: on Windows")
class WithWindows(Case):
    """a player may install on Windows and update on the Deck, or the other way round: both keep the same list"""
    def setUp(self):
        super().setUp()
        self.pc = os.path.join(self.root, "PC", "GMODHearts")
        for f in ("Common.ps1", "Setup.ps1", "setup-numbers.json"):
            put(os.path.join(self.pc, "tools", f), get(REPO, "tools", f))
        for rel, s in CODE.items():
            put(os.path.join(self.pc, "addon", "kh2sora", *rel.split("/")), s)
        put(os.path.join(self.pc, "builder", "x.py"), "pass")
        for k in ("kit.json", "python/python.exe", "dotnet/dotnet.exe", "vgmstream/vgmstream-cli.exe"):
            put(os.path.join(self.pc, "kit", *k.split("/")), "{}")
        put(os.path.join(self.pc, "kit", "gmod", PADDLL), self.pad)
        put(os.path.join(self.pc, "tools", "Build-KH2.ps1"), 'param($KH2,$PS2Iso,$Out,$Kit,$Work,$Music,$FacesFrom)\n[void][IO.Directory]::CreateDirectory($Out); [IO.File]::WriteAllText("$Out\\skel.txt","s"); [IO.File]::WriteAllText("$Out\\build-info.txt","source: PC x y"); exit 0\n')
        put(os.path.join(self.pc, "tools", "Convert-Sora.ps1"), 'param($GMod,$Bake,$Kit,$Work,$KH2,$Out)\n[void][IO.Directory]::CreateDirectory($Out); Copy-Item "$PSScriptRoot\\made\\*" $Out -Recurse; exit 0\n')
        self.made(FILES)

    def made(self, files):
        shutil.rmtree(os.path.join(self.pc, "tools", "made"), ignore_errors=True)
        for r, s in files.items():
            put(os.path.join(self.pc, "tools", "made", *r.split("/")), s)

    def windows(self):
        env = dict(self.environ(), GMODSORA_EPIC_MANIFESTS=os.path.join(self.root, "no manifests"), GMODSORA_GAME_FOLDERS="", GMODHEARTS_NOPAUSE="1")
        r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", os.path.join(self.pc, "tools", "Setup.ps1"), "-KH2", self.kh2, "-GMod", self.gmod],
                           env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        return r.stdout

    def test_windows_then_deck_then_windows(self):
        self.windows()
        self.installed()
        first = get(self.addon, "gmodhearts-setup.txt")
        put(os.path.join(self.addon, "lua", "kh2sora", "cl_a.lua"), "changed by me")
        put(os.path.join(self.addon, "my.txt"), "mine")
        two = {r: s + "2" for r, s in FILES.items() if "tt04" not in r}
        self.t["build"]["files"] = two
        out = self.go("--yes")
        self.installed(two)   # (the Deck knows Windows' files: the old one goes, the changed one is kept aside)
        self.assertFalse(os.path.exists(os.path.join(self.addon, "data_static", "kh2sora", "town", "tt04.dat")))
        self.assertEqual(tree(self.keep), {"lua/kh2sora/cl_a.lua": sha("changed by me")})
        self.assertIn("1 file(s) in", out)
        # and back
        put(os.path.join(self.addon, "sound", "kh2sora", "a.wav"), "changed on the Deck")
        three = {r: s for r, s in FILES.items() if "vvd" not in r}
        self.made(three)
        self.windows()
        self.installed(three)
        self.assertFalse(os.path.exists(os.path.join(self.addon, "models", "kh2sora", "sora_body.vvd")))
        self.assertEqual(tree(os.path.join(self.pc, "your-files-kept")), {"sound/kh2sora/a.wav": sha("changed on the Deck")})
        self.assertEqual(get(self.addon, "my.txt"), "mine")
        # the same files: the same list, byte for byte
        self.made(FILES)
        self.windows()
        self.assertEqual(get(self.addon, "gmodhearts-setup.txt"), first)
        self.t["build"]["files"] = dict(FILES)
        self.go("--yes")
        self.assertEqual(sorted(get(self.addon, "gmodhearts-setup.txt").split("\r\n")), sorted(first.split("\r\n")))

    def test_a_copy_cut_off_on_the_deck_is_repaired_on_windows(self):
        self.go("--yes")
        self.t["build"]["files"] = {r: s + "2" for r, s in FILES.items()}
        self.t["cut"] = 3
        self.go("--yes", want=9)
        self.windows()
        self.installed()
        self.assertFalse(os.path.exists(os.path.join(self.pc, "your-files-kept")))


class SameAsWindows(unittest.TestCase):
    """what is written in both: held against the PowerShell files"""
    ps, common, window = (get(REPO, "tools", f) for f in ("Setup.ps1", "Common.ps1", "SetupWindow.ps1"))

    def test_names_and_lists(self):
        self.assertIn("$ListHead = '%s'" % setup.LIST_HEAD, self.ps)
        self.assertIn("$BuildMark = '%s'" % setup.MARK, self.common)
        made = re.search(r"\$madeHere = @\(([^)]*)\)", self.ps).group(1)
        self.assertEqual([s.replace("\\", "/") for s in re.findall(r"'([^']+)'", made)], list(setup.MADE_HERE))
        acc = dict(re.findall(r"'([0-9A-F]{40})' = '(\w+)'", re.search(r"\$Kh2Accepted = @\{([^}]*)\}", self.common).group(1)))
        self.assertEqual({k.lower(): v for k, v in acc.items()}, setup.KH2_ACCEPTED)
        self.assertEqual(re.findall(r"'([^']+)', '", re.search(r"(?m)^\$stages = .*$", self.window).group(0).replace("\"Into Garry's Mod\", \"", "'Into Garrys Mod', '")), [p[0].replace("Garry's", "Garrys") for p in setup.PARTS])

    def test_words(self):
        said = get(PLAYER, "setup.py")
        self.assertNotIn("\u2014", said)
        for s in ("Your Kingdom Hearts files are only read. Nothing is uploaded.", "Now start Garry's Mod, start a game, hold Q and choose Utilities > GMODHearts > Become Sora.", "The installed addon is now partly old and partly new: start Setup again, that repairs it.",
                  "Another GMODHearts Setup is still running. Wait until it is done, then start Setup again if you still need it.", "Start Setup again: finished parts are kept. If it stops at the same place, send setup.log with your question."):
            self.assertIn(s, self.ps.replace("''", "'"))
            self.assertIn(s, said)


@unittest.skipUnless(os.path.isfile(os.path.join(PLAYER, "window.py")), "window.py is not here yet")
class WithTheWindow(Case):
    def test_it_understands_us(self):
        from pathlib import Path
        s = importlib.util.spec_from_file_location("deck_window", os.path.join(PLAYER, "window.py"))
        w = importlib.util.module_from_spec(s)
        s.loader.exec_module(w)
        st = w.State(Path(self.top))
        st.heard_check(self.check())
        self.assertEqual((st.page, st.kh2, st.gmod), ("ready", self.kh2, self.gmod))
        st.started()
        for o in self.heard(self.go(*st.choice(), ui=True)):
            st.heard(o)
        self.assertEqual((st.page, st.part, st.bar, len(st.parts)), ("done", 5, 1.0, 6))
        shutil.rmtree(self.kh2)
        st.heard_check(self.check())
        self.assertEqual([c[1] for c in st.cmds], ["kh2", "iso", "retry", "close"])
        self.t["build"].update({"exit": 1})
        st.started()
        for o in self.heard(self.go("--iso", self.iso, ui=True, want=1)):
            st.heard(o)
        self.assertTrue(st.said)
        self.assertEqual(st.head, "Setup had to stop")

    def test_a_failure_is_always_seen(self):
        """(review 2026-12-28) X asks "Stop for now?"; the build fails before the player answers, or after B / Escape: the window stays"""
        from pathlib import Path
        s = importlib.util.spec_from_file_location("deck_window", os.path.join(PLAYER, "window.py"))
        w = importlib.util.module_from_spec(s)
        s.loader.exec_module(w)
        page = {"t": "page", "page": "failed", "head": "The drive is full", "say": ["x"], "commands": ["retry", "close"]}
        for back in (False, True):
            st = w.State(Path(self.top))
            st.started()
            st.close_after = True   # (Window.close)
            st.ask_stop()
            if back:
                win = w.Window.__new__(w.Window)
                win.s, win.paint = st, lambda: None
                win.escape()
                self.assertFalse(st.close_after)
            st.heard(page)
            self.assertFalse(st.ended())
            self.assertEqual(st.head, "The drive is full")
        st = w.State(Path(self.top))
        st.started()
        st.stopping = st.close_after = True   # (the player did choose to stop and close)
        self.assertTrue(st.ended())


@unittest.skipUnless(LINUX, "bash")
class TheStartFile(unittest.TestCase):
    def test_it_says_why_without_a_console(self):
        """(review 2026-12-28) a double-click has no console: what is wrong comes in a little window"""
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        shutil.copy(os.path.join(PLAYER, "setup.sh"), d)
        put(os.path.join(d, "bin", "kdialog"), '#!/bin/sh\necho "$@" > "%s/said"\n' % d, x=True)
        r = subprocess.run(["bash", os.path.join(d, "setup.sh")], stdin=subprocess.DEVNULL, capture_output=True, env=dict(os.environ, PATH=os.path.join(d, "bin") + ":" + os.environ["PATH"]))
        self.assertEqual(r.returncode, 2)
        self.assertIn("without sudo" if os.getuid() == 0 else "not complete", get(d, "said"))


if __name__ == "__main__":
    unittest.main()
