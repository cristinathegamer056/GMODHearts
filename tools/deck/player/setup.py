#!/usr/bin/env python3
"""GMODHearts Setup on the Steam Deck, without its window: finds the player's games, lets build.py make Sora from the player's own Kingdom Hearts II, and puts him into the
player's own Garry's Mod. The rules, the words and the list of files are those of tools/Setup.ps1 (Windows): a name in (brackets) below is its function there.

  setup.py --check [..]       one JSON on stdout: what was found, what is missing. Writes nothing
  setup.py --run --ui [..]    for the window: lines "@@<ASCII JSON>", all else is text. Stops on SIGTERM or when its stdin closes
  setup.py --run [..]         the same as plain text; in a terminal it asks for what it cannot find (--yes: it asks nothing)
  options: --kind pc|disc  --kh2 DIR  --iso FILE  --gmod DIR  --proton DIR  --no-music  --work DIR  --kit DIR
Folders: <top>/repo (this), <top>/kit, <top>/build (work), <top>/setup.log, <top>/your-files-kept. A developer checkout needs --work; log and kept files are then in there.
Exit: 0 done, 1 a step failed, 2 something is missing (the message says what to do), 3 stopped by the player.

Never: through a link, over a file that is not ours, into a folder that is not ours. The copy into Garry's Mod comes last: whatever fails before leaves the installed Sora as it was.
<addon>/gmodhearts-setup.txt lists every file Setup put there with its sha256 (names with backslashes and Windows line ends: Setup.ps1 reads the same list).
More than Windows needs: Garry's Mod under Proton does not care about upper and lower case, the drive does, so a file or folder that differs only in that counts as the same one.
Tests only: GMODSORA_FREE (<folder>=<GB free>;.. or @<file with that>), GMODSORA_STEAM_ROOT, GMODSORA_GAME_FOLDERS (;), GMODHEARTS_MEDIA (/run/media), GMODHEARTS_PROC (/proc)
replace the real places to look, as in Setup.ps1 and copy-to-deck.sh. Python's standard library only."""
import argparse
import contextlib
import datetime
import errno
import hashlib
import json
import math
import os
import queue
import re
import shlex
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import unquote

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
DEV = os.path.isfile(os.path.join(REPO, "docs", "RESUME.md"))   # (Test-DevCheckout)
BUILD = os.path.join(HERE, "build.py")
LINUX = sys.platform.startswith("linux")
START = "bash setup.sh"

KH2_EXE = "KINGDOM HEARTS II FINAL MIX.exe"
KH2_ACCEPTED = {"2548f1191fe6587a34947952763ce6bb4f3b5c1a": "Steam", "f9758c7782c4dd03c5bf8a4bcce9d897cb21cd62": "Epic"}   # Common.ps1 $Kh2Accepted
KH2_IMAGE = {"Steam": "dt", "Epic": "en"}
KIT_FILES = ("kit.json", "python/bin/python3", "dotnet/dotnet", "vgmstream/vgmstream-cli", "wine/wine.sh")
MARK = "gmodhearts-build.txt"
MARK_TEXT = "Made by GMODHearts Setup, which may replace or delete this whole folder.\r\n"
LIST = "gmodhearts-setup.txt"
LIST_HEAD = "# GMODHearts Setup: the files it put here and their sha256. It deletes or replaces only these, and only while they are unchanged."
MADE_HERE = ("models", "materials", "sound", "data_static", "lua/kh2sora/gen")   # build.py's part of the addon: never taken from the repo
PAD = "gmcl_kh2pad_win64.dll"
TOWN = "maps/gm_twilight_town.bsp"
MAX_WORK = 130   # GUESS: under Wine a path still ends at 259 letters (Setup.ps1 $MaxWork = 137, minus "Z:" and some room for the tools' private folders)
NO_RIGHTS = {"exfat", "vfat", "msdos", "ntfs", "ntfs3", "fuseblk"}
PARTS = (("Sora, forms and Keyblades", "Sora, his forms and Keyblades"), ("Animations and sparks", "the animations and sparks"), ("Light effects", "the light effects"),
         ("Faces and sounds", "the faces and sounds"), ("Models", "the models"), ("Into Garry's Mod", "into Garry's Mod"))   # SetupWindow.ps1 $stages
GB = 1024.0 ** 3
AGAIN = "then start Setup again."

# page -> the window's headline, its buttons
PAGES = {
    "no-kh2": ("Where is your Kingdom Hearts II?", ("kh2", "iso", "retry", "close")),
    "no-iso": ("Your disc image was not found", ("iso", "kh2", "close")),
    "which-game": ("Which game is your Sora from?", ("iso", "retry", "close")),
    "files": ("Your game's files are not the original ones", ("retry", "kh2", "iso", "close")),
    "disc": ("This is another disc", ("iso", "kh2", "close")),
    "no-gmod": ("Where is your Garry's Mod?", ("gmod", "retry", "close")),
    "linux-gmod": ("Garry's Mod needs one change in Steam", ("retry", "gmod", "close")),
    "no-proton": ("Proton is not there yet", ("retry", "close")),
    "kit": ("GMODHearts is not complete", ("retry", "close")),
    "space": ("There is too little room", ("retry", "close")),
    "bad-drive": ("Setup cannot work on this drive", ("retry", "close")),
    "game-open": ("Garry's Mod is running", ("retry", "close")),
    "second": ("Another Setup is still running", ("retry", "close")),
    "root": ("Please start it without sudo", ("close",)),
    "failed": ("Setup had to stop", ("retry", "log", "close")),
    "stopped": ("Stopped", ("retry", "close")),
    "other": ("Setup cannot start", ("retry", "close")),
}


class Stop(Exception):
    """Setup cannot go on: why, in the player's words (Stop-Setup)"""
    def __init__(self, page, *lines, code=2, head=None):
        super().__init__(lines[0] if lines else page)
        self.page, self.lines, self.code, self.head, self.details = page, list(lines), code, head, []

    def as_page(self, retry="Try again"):
        head, commands = PAGES[self.page]
        return {"page": self.page, "head": self.head or head, "say": window_words(self.lines, retry), "commands": list(commands)}


class Stopped(Exception):
    """the player asked for the end"""


def window_words(lines, retry):   # (Get-Plain): the window has buttons, it needs no typed commands
    out = []
    for s in lines:
        if START not in s:
            out.append(s.replace("start Setup again", "press " + retry).replace("Start Setup again", "Press " + retry))
    while out and not out[0]:
        out.pop(0)
    return out


# ---------------------------------------------------------------- what is said, and stopping
class Out:
    ui = False
    log = None

    @classmethod
    def write(cls, s):
        try:
            sys.stdout.write(s + "\n")
            sys.stdout.flush()
        except (OSError, ValueError):
            # the window or the terminal is gone: a copy that has begun is finished all the same (and Python must not stumble over the rest at its end)
            with contextlib.suppress(OSError, ValueError):
                os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())


def note_log(s=""):
    if Out.log:
        with contextlib.suppress(OSError):
            with open(Out.log, "a", encoding="utf-8", errors="replace", newline="\n") as f:
                f.write(s + "\n")


def say(s=""):
    Out.write(s)
    note_log(s)


def tell(t, **more):
    if Out.ui:
        Out.write("@@" + json.dumps(dict({"t": t}, **more)))


class Run:
    stop = False      # the player wants the end
    copying = False   # from here on nobody stops it


def ask_stop(*_):
    if not Run.copying:
        Run.stop = True


def check_stop():
    if Run.stop and not Run.copying:
        raise Stopped()


def watch_stops(ui):
    for name in ("SIGTERM", "SIGINT", "SIGHUP"):
        if hasattr(signal, name):
            signal.signal(getattr(signal, name), ask_stop)
    if ui:
        def gone():   # stdin closes when the window is gone, however it went. os.read: a thread inside sys.stdin makes Python abort at its end
            with contextlib.suppress(OSError):
                while os.read(0, 4096):
                    pass
            ask_stop()
        threading.Thread(target=gone, daemon=True).start()


# ---------------------------------------------------------------- files and folders
def is_link(p):
    return os.path.islink(p) or os.path.isjunction(p)


def low(rel):
    return rel.lower()


def join(base, rel):
    return os.path.join(base, *rel.split("/"))


def ci_path(base, *parts):
    """base/parts as it is on the drive, whatever its upper and lower case; what is not there keeps the given one"""
    p = base
    for part in parts:
        q = os.path.join(p, part)
        if not os.path.lexists(q):
            with contextlib.suppress(OSError):
                q = os.path.join(p, next((n for n in sorted(os.listdir(p)) if n.lower() == part.lower()), part))
        p = q
    return p


def under(p, parent):
    p, parent = (os.path.normcase(os.path.realpath(x)) for x in (p, parent))
    return p == parent or p.startswith(parent.rstrip(os.sep) + os.sep)


def sha(p):
    with open(p, "rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def walk(base, links=None):
    """every plain file under base as "a/b/c" (Get-TreeFiles). A link is never entered or returned, nor is anything else that is no file: its name goes to `links`"""
    todo = [""]
    if not os.path.isdir(base) or is_link(base):
        return
    while todo:
        d = todo.pop()
        with os.scandir(join(base, d) if d else base) as it:
            for e in it:
                rel = d + "/" + e.name if d else e.name
                if e.is_symlink() or e.is_junction():
                    if links is not None:
                        links.append(rel)
                elif e.is_dir(follow_symlinks=False):
                    todo.append(rel)
                elif e.is_file(follow_symlinks=False):
                    yield rel
                elif links is not None:
                    links.append(rel)


def remove_file(p):   # also a read-only one (Remove-OneFile)
    if not LINUX and not is_link(p):
        os.chmod(p, stat.S_IWRITE)
    os.unlink(p)


def remove_tree(d):
    """a folder that is proven to be ours (Remove-Tree). A link in it goes, never what it points to; our mark goes last"""
    if is_link(d):
        os.unlink(d)
        return
    if not os.path.isdir(d):
        return
    with os.scandir(d) as it:
        have = sorted(it, key=lambda e: e.name == MARK)
    for e in have:
        if e.is_dir(follow_symlinks=False) and not e.is_junction():
            remove_tree(e.path)
        else:
            remove_file(e.path)
    os.rmdir(d)


def first_line(p, start):   # (Test-FirstLine)
    try:
        with open(p, encoding="utf-8-sig", errors="replace") as f:
            return f.readline(4096).startswith(start)
    except OSError:
        return False


def read_text(p):
    try:
        with open(p, encoding="utf-8-sig", errors="replace", newline="") as f:
            return f.read()
    except OSError:
        return ""


def refusal(d, links_too=True):
    """'' when we may write into or replace this folder: not there, empty, or with our mark (Get-FolderRefusal .. 'mark')"""
    if is_link(d):
        return "%s is a link to somewhere else." % d
    if os.path.isfile(d):
        return "%s is a file, not a folder." % d
    if not os.path.isdir(d):
        return ""
    if links_too:
        links = []
        for _ in walk(d, links):
            pass
        if links:
            return "%s is a link to somewhere else: nothing is written through links." % join(d, links[0])
    if os.listdir(d) and not os.path.isfile(os.path.join(d, MARK)):
        return "%s holds files that GMODHearts did not make. It is not touched." % d
    return ""


def set_mark(d):
    with open(os.path.join(d, MARK), "w", encoding="ascii", newline="") as f:
        f.write(MARK_TEXT)


def to_drive():   # what was written is really there, also when the power goes
    if hasattr(os, "sync"):
        os.sync()


def folder_gb(d):
    n = 0
    for r, _d, fs in os.walk(d):   # (links are not entered: a Wine folder has one to /)
        for f in fs:
            with contextlib.suppress(OSError):
                n += os.lstat(os.path.join(r, f)).st_size
    return n / GB


def clean_path(p):
    """a path typed, pasted or dropped into a window: no quotes, no slash at the end (Get-CleanPath)"""
    p = (p or "").strip()
    if not p:
        return ""
    if p.startswith("file://"):
        p = unquote(p[7:])
    elif not os.path.exists(p) and LINUX and re.search(r"['\"\\]", p):
        with contextlib.suppress(ValueError):
            one = shlex.split(p)
            if len(one) == 1:
                p = one[0]
    return os.path.abspath(os.path.expanduser(p if os.path.exists(p) else p.strip("\"'")))


# ---------------------------------------------------------------- where things are
def home():
    return os.path.expanduser("~")


def subdirs(d):
    try:
        return [e.path for e in sorted(os.scandir(d), key=lambda e: e.name) if e.is_dir()]
    except OSError:
        return []


def steam_roots():
    own = os.environ.get("GMODSORA_STEAM_ROOT")
    if own:
        return [own]
    if DEV:   # a developer checkout finds nothing by itself: never the developer's own games
        return []
    return [os.path.join(home(), *p.split("/")) for p in (".local/share/Steam", ".steam/steam", ".steam/root", ".var/app/com.valvesoftware.Steam/.local/share/Steam")]


def on_cards():
    """every SD card and stick: /run/media/<card> and /run/media/<user>/<card>"""
    at = os.environ.get("GMODHEARTS_MEDIA") or ("" if DEV or os.environ.get("GMODSORA_STEAM_ROOT") else "/run/media")
    out = []
    for a in subdirs(at) if at else ():
        out += [a] + subdirs(a)
    return out


def steam_libraries():
    """Steam's own folder, the libraries in its list, then every SD card that has one (Get-SteamLibraries)"""
    dirs = []
    for r in steam_roots():
        dirs.append(r)
        found = re.findall(r'"(?:path|\d+)"\s+"([^"]*[\\/][^"]*)"', read_text(os.path.join(r, "steamapps", "libraryfolders.vdf")))
        dirs += [m.replace("\\\\", "\\") for m in found]
    for c in on_cards():
        dirs += [c, os.path.join(c, "SteamLibrary")]
    out = []
    for d in dirs:
        if os.path.isdir(os.path.join(d, "steamapps", "common")):
            d = os.path.realpath(d)
            if d not in out:
                out.append(d)
    return out


def find_gmod():
    left_over = ""
    for lib in steam_libraries():
        d = os.path.join(lib, "steamapps", "common", "GarrysMod")
        if os.path.isfile(os.path.join(d, "garrysmod", "gameinfo.txt")):
            if os.path.isfile(os.path.join(lib, "steamapps", "appmanifest_4000.acf")):   # Steam's own mark that the game is installed there
                return d
            left_over = left_over or d
    return left_over


def kh2_exe(d):
    return ci_path(d, KH2_EXE)


def kh2_places():
    """(folder, where it is from) for each game folder that may be Kingdom Hearts II for PC (Find-Kh2)"""
    for lib in steam_libraries():
        for d in subdirs(os.path.join(lib, "steamapps", "common")):
            yield d, "Steam"
    own = os.environ.get("GMODSORA_GAME_FOLDERS")
    if own is not None:
        folders = [x for x in own.split(";") if x]
    elif DEV or os.environ.get("GMODSORA_STEAM_ROOT"):
        folders = []
    else:
        # GUESS (nobody has seen it on a Deck): Heroic, the usual starter for Epic's games there, keeps a list of what it installed
        for c in (".config/heroic", ".var/app/com.heroicgameslauncher.hgl/config/heroic"):
            try:
                rows = json.loads(read_text(os.path.join(home(), c, "legendaryConfig", "legendary", "installed.json")) or "{}").values()
            except (ValueError, AttributeError):
                continue
            for r in rows:
                if isinstance(r, dict) and isinstance(r.get("install_path"), str):
                    yield r["install_path"], "Heroic"
        folders = [os.path.join(home(), "Games", "Heroic"), os.path.join(home(), "Games")]
        for c in on_cards():
            folders += [os.path.join(c, "Games", "Heroic"), os.path.join(c, "Games"), os.path.join(c, "Heroic"), c]
    for f in folders:
        for d in subdirs(f):
            yield d, "found on this Deck"


_sums = {}


def kh2_why(d):
    """('', image folder) when this Kingdom Hearts II is the right, unchanged one; else (why, '') (Build-KH2.ps1, Get-Kh2Faces)"""
    if d not in _sums:
        try:
            with open(kh2_exe(d), "rb") as f:
                store = KH2_ACCEPTED.get(hashlib.file_digest(f, "sha1").hexdigest())
            img = ci_path(d, "Image", KH2_IMAGE[store]) if store else ""
            _sums[d] = ("version", "") if not store else ("", img) if os.path.isfile(ci_path(img, "kh2_first.hed")) else ("image", "")
        except OSError as e:
            _sums[d] = ("cannot be read: %s" % e.strerror, "")
    return _sums[d]


def find_kh2():
    """the first one that is right, else the first one, else None"""
    first = None
    for d, where in kh2_places():
        if os.path.isfile(kh2_exe(d)):
            if not kh2_why(d)[0]:
                return d, where
            first = first or (d, where)
    return first


def disc_check(iso):
    """raises when this is not the one supported disc (builder/ps2/ident.py)"""
    at = os.path.join(REPO, "builder", "ps2")
    if at not in sys.path:
        sys.path.insert(0, at)
    import ident
    ident.check(iso)


def is_proton(d):
    return os.access(os.path.join(d, "files", "bin", "wine"), os.X_OK)


def find_proton():
    """a numbered Proton of Steam's, the newest first; else Experimental; else another one (GE-Proton..)"""
    have = []
    for lib in steam_libraries():
        for base in (os.path.join(lib, "steamapps", "common"), os.path.join(lib, "compatibilitytools.d")):
            for d in subdirs(base):
                n = os.path.basename(d)
                if "proton" in n.lower() and is_proton(d):
                    v = [-int(x) for x in re.findall(r"\d+", n)] + [0]
                    have.append((0 if re.match(r"Proton \d", n) else 1 if "Experimental" in n else 2, v, n, d))
    return min(have)[3] if have else ""


def command_lines():
    """(process id, its command line) of everything that runs"""
    proc = os.environ.get("GMODHEARTS_PROC") or "/proc"
    try:
        ids = [n for n in os.listdir(proc) if n.isdigit()]
    except OSError:
        return
    for n in ids:
        with contextlib.suppress(OSError):
            with open(os.path.join(proc, n, "cmdline"), "rb") as f:
                yield int(n), f.read().decode("utf-8", "replace").replace("\0", " ") + " "


GAMES = re.compile(r"(^|/)(hl2_linux|hl2\.sh|hl2\.exe|gmod|gmod32|gmod\.exe|gmod_win64\.exe|gmod\.sh|srcds[a-z0-9_]*(\.exe)?) ", re.I)


def game_runs(gmod):   # (Test-GameRuns; the signs are copy-to-deck.sh's)
    at = os.path.realpath(gmod).replace("\\", "/").lower() + "/"
    for _pid, s in command_lines():
        if " AppId=4000 " in s:   # (Steam's own starter, for the Linux game and for Proton)
            return True
        s = s.replace("\\", "/")
        if at in s.lower() and GAMES.search(s):
            return True
    return False


# ---------------------------------------------------------------- the drives
def existing(p):
    while not os.path.exists(p) and os.path.dirname(p) != p:
        p = os.path.dirname(p)
    return p


def mount_of(p):
    """(mount point, kind of file system, options) or None"""
    best, p = None, os.path.realpath(existing(p))
    with contextlib.suppress(OSError):
        with open("/proc/self/mounts", encoding="utf-8", errors="surrogateescape") as f:
            for line in f:
                w = line.split(" ")
                at = re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), w[1])
                if (p == at or p.startswith(at.rstrip("/") + "/")) and (best is None or len(at) >= len(best[0])):
                    best = (at, w[2], w[3].split(","))
    return best


def drive(p):
    """(its name for the player, GB free) (Get-Drive)"""
    t = os.environ.get("GMODSORA_FREE", "")
    if t.startswith("@"):
        t = read_text(t[1:]).strip()
    for e in t.split(";") if t else ():
        n, gb = e.rsplit("=", 1)
        if under(p, n):
            return n, float(gb)
    at = existing(p)
    try:
        free = shutil.disk_usage(at).free / GB
    except OSError:
        free = float("inf")
    if not LINUX:
        return os.path.splitdrive(at)[0].upper(), free
    where = (mount_of(at) or ("/",))[0]
    return ('the SD card or stick "%s"' % os.path.basename(where) if where.startswith("/run/media/") else "this Deck's own drive"), free


def drive_size(p):   # tells two drives apart; the parts of one btrfs drive have the same
    try:
        return str(shutil.disk_usage(existing(p)).total)
    except OSError:
        return ""


def bad_drive(d):
    """'' when the build can work there: it needs programs that may run, links and Unix rights. Looks only, writes nothing"""
    m = mount_of(d) if LINUX else None
    if m and m[1] in NO_RIGHTS:
        return ("It has the format %s, which cannot hold programs for the Deck. That is usual for an SD card that was used in a PC or a camera."
                % {"fuseblk": "NTFS or exFAT", "ntfs3": "NTFS"}.get(m[1], m[1].upper()))
    if m and "noexec" in m[2]:
        return "The Deck does not let programs run from it."
    return ""


def try_drive(d):
    """the same question by trying it, in our own work folder"""
    if not LINUX:
        return ""
    t = tempfile.mkdtemp(prefix="try", dir=d)
    try:
        f = os.path.join(t, "a")
        with open(f, "w") as h:
            h.write("#!/bin/sh\nexit 7\n")
        os.chmod(f, 0o600)
        private = stat.S_IMODE(os.stat(f).st_mode) == 0o600
        os.chmod(f, 0o700)
        os.symlink("a", os.path.join(t, "b"))
        return "" if private and subprocess.run([os.path.join(t, "b")]).returncode == 7 else "It does not keep the marks that programs need."
    except OSError as e:
        if e.errno == errno.ENOSPC:
            raise
        return "It cannot hold links or programs."
    finally:
        shutil.rmtree(t, ignore_errors=True)


def bad_drive_stop(where, why):
    return Stop("bad-drive", "Setup cannot work in this folder: %s" % where, why, "",
                "What to do: move the whole GMODHearts folder to the Deck's own drive, for example into Downloads, and start Setup there. Garry's Mod itself may stay on its card.")


# ---------------------------------------------------------------- one Setup at a time
def lock(d):
    """holds this folder until this process ends -> a handle, or None when another Setup has it (Get-SetupMutex). Nothing is written into it"""
    if LINUX:
        import fcntl
        fd = os.open(d, os.O_RDONLY)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            os.close(fd)
            return None
        except OSError:
            pass   # (a drive that knows no locks)
        return fd
    import msvcrt   # (tests on Windows)
    fd = os.open(os.path.join(tempfile.gettempdir(), "gmodhearts-lock-" + hashlib.md5(os.path.realpath(d).lower().encode()).hexdigest()), os.O_RDWR | os.O_CREAT)
    try:
        msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)
        return fd
    except OSError:
        os.close(fd)
        return None


def hold(d):
    fd = lock(d)
    if fd is None:
        raise Stop("second", "Another GMODHearts Setup is still running. Wait until it is done, then start Setup again if you still need it.")
    return fd


# ---------------------------------------------------------------- the Deck stays awake
class Awake:
    """a helper that holds systemd's "do not sleep" for as long as this process lives: when its stdin closes, it ends by itself. No root"""
    how, p = "", None

    @classmethod
    def begin(cls):
        for what in ("sleep:idle", "idle"):   # (sleep needs a player who sits at the Deck; the other one is given to everybody)
            try:
                p = subprocess.Popen(["systemd-inhibit", "--what=" + what, "--mode=block", "--who=GMODHearts Setup", "--why=Making your Sora", "sh", "-c", "echo held; exec cat > /dev/null"],
                                     stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True)
            except OSError:
                return
            t = threading.Timer(10, p.kill)
            t.start()
            ok = p.stdout.readline() == b"held\n"
            t.cancel()
            if ok:
                cls.p, cls.how = p, what
                return
            p.stdin.close()
            p.wait()

    @classmethod
    def end(cls):
        if cls.p:
            with contextlib.suppress(OSError):
                cls.p.stdin.close()
            with contextlib.suppress(subprocess.TimeoutExpired):
                cls.p.wait(5)
            cls.p = None


# ---------------------------------------------------------------- what is there, what is missing
def ask_word(prompt):
    try:
        return input(prompt).strip()
    except EOFError:
        return ""


def read_answer(*question):
    say()
    for s in question:
        say(s)
    return clean_path(ask_word("Folder (or just Enter to stop): "))


def link_stop(p):
    return Stop("other", "%s is a link to somewhere else. Setup does not write through links." % p, "Remove the link, " + AGAIN)


def protected():
    """the developer's own folders (tools/dev-paths.json), as Windows and as WSL name them"""
    try:
        rows = json.loads(read_text(os.path.join(REPO, "tools", "dev-paths.json")))["protected"]
    except (ValueError, KeyError):
        raise Stop("other", "tools/dev-paths.json is missing in a developer checkout: refusing to run without the protected paths")
    return [re.sub(r"^([A-Za-z]):", lambda m: "/mnt/" + m.group(1).lower(), r.replace("\\", "/")) if LINUX else r for r in rows]


def blocking_links(addon, rels):
    """links on the way to a file Setup writes, or in a folder it fills. A link elsewhere is the player's own: it stays, and is never entered"""
    links, want = [], {low(r) for r in rels} | {LIST, LIST + ".new"}
    for _ in walk(addon, links):
        pass
    out = []
    for r in links:
        k = low(r)
        if k in want or any(w.startswith(k + "/") for w in want) or any(k == d or k.startswith(d + "/") or d.startswith(k + "/") for d in MADE_HERE):
            out.append(join(addon, r))
    return sorted(out)


class Look:
    """everything Setup finds before it begins. `problems`: a Stop for each thing that is missing, the first one first. Writes nothing"""
    def __init__(self, o):
        self.o, self.problems, self.num = o, [], {}
        self.kh2 = self.iso = self.image = self.gmod = self.addon = self.proton = self.tool = ""
        self.where, self.kind, self.kh2_ok, self.gmod_ok = "your choice", None, False, False
        self.last, self.last_music, self.as_last, self.installed = "", True, False, False
        self.no_music, self.need_gb = o.no_music, 0.0
        self.code, self.stale = [], []
        top = os.path.dirname(REPO)
        self.kit = clean_path(o.kit) or os.path.join(top, "kit")
        self.work = clean_path(o.work) or ("" if DEV else os.path.join(top, "build"))
        self.beside = self.work if DEV else top   # setup.log and your-files-kept
        self.log, self.keep = os.path.join(self.beside, "setup.log"), os.path.join(self.beside, "your-files-kept")
        for step in (self.numbers, self.find_gmod, self.what_was_last, self.find_kh2, self.check_gmod, self.find_proton, self.check_addon, self.check_kit, self.check_work, self.check_space, self.check_busy):
            try:
                step()
            except Stop as s:
                self.problems.append(s)
            except OSError as e:
                self.problems.append(Stop("other", "Setup could not look at everything: %s" % e, "Is the SD card still in? Then start Setup again."))

    def numbers(self):
        p = os.path.join(REPO, "tools", "setup-numbers.json")
        try:
            self.num = json.loads(read_text(p))
            ok = all(self.asked(k, n) > 0 for k in ("pc", "disc") for n in ("peak_gb", "addon_gb")) and self.num["minutes"]["whole"] and self.num["shares"]["pc"]
        except (ValueError, KeyError, TypeError):
            ok = False
        if not ok:
            self.num = {}
            raise Stop("kit", "A file of GMODHearts is missing or damaged: %s" % p, "What to do: unpack GMODHearts again, " + AGAIN)

    def asked(self, kind, name):   # (Get-Asked)
        return math.floor(self.num[kind][name] * self.num["margin"] * 10 + 0.5) / 10

    # ---- Garry's Mod
    def find_gmod(self):
        g = clean_path(self.o.gmod) or find_gmod()
        if not g and self.o.ask:
            g = read_answer("Setup could not find Garry's Mod on this Deck by itself.",
                            "In Steam: Garry's Mod > gear wheel > Manage > Browse local files. Drag that folder into this window, then press Enter.")
        p = g
        while p and os.path.dirname(p) != p:   # (a folder or file inside the game is the game too: garrysmod, bin/win64/gmod.exe)
            if os.path.isfile(os.path.join(p, "garrysmod", "gameinfo.txt")):
                g = p
                break
            p = os.path.dirname(p)
        self.gmod = os.path.realpath(g) if g else ""
        self.addon = ci_path(self.gmod, "garrysmod", "addons", "kh2sora") if g else ""

    def check_gmod(self):
        g = self.gmod
        if not g:
            raise Stop("no-gmod", "Garry's Mod not found: Setup looked in all Steam libraries, also on the SD card.", "", "What to do:",
                       "- Install Garry's Mod from Steam and start it once, " + AGAIN, "- If it is on an SD card, put the card in.",
                       '- If it is installed, tell Setup where: %s --gmod "<the GarrysMod folder>"' % START)
        if not os.path.isfile(os.path.join(g, "garrysmod", "gameinfo.txt")):
            raise Stop("no-gmod", "Garry's Mod not found: no garrysmod/gameinfo.txt in %s" % g, "Give the folder that holds the folder garrysmod.")
        if DEV and any(under(g, bad) for bad in protected()):   # (Assert-NotRealUserPath)
            raise Stop("no-gmod", "%s is protected: never written" % g)
        for p in (os.path.join(g, "garrysmod"), os.path.dirname(self.addon), self.addon):
            if is_link(p):
                raise link_stop(p)
        self.tool = ci_path(g, "bin", "win64", "studiomdl.exe")
        if not os.path.isfile(self.tool):
            if os.path.isfile(ci_path(g, "bin", "studiomdl.exe")):
                raise Stop("linux-gmod", "Setup needs the 64-bit Garry's Mod.", "In Steam: Garry's Mod > gear wheel > Properties > Betas > choose x86-64. Let Steam load it, " + AGAIN)
            if any(os.path.isfile(ci_path(g, n)) for n in ("gmod.exe", "gmod_win64.exe", "hl2.exe")):
                raise Stop("linux-gmod", "Garry's Mod has no model tool (bin/win64/studiomdl.exe).", "If Steam is still loading the game, wait for it. If not: Garry's Mod > gear wheel > Properties > Installed Files > Verify integrity of game files. Then start Setup again.",
                           head="A part of Garry's Mod is missing")
            raise Stop("linux-gmod", "Garry's Mod is here as the Linux version. Setup needs a tool that only the Windows version has. Steam can load that one, and it runs on the Deck too.", "", "What to do:",
                       "1. In Steam: Garry's Mod > gear wheel > Properties > Compatibility.", "2. Tick the box there and choose a Proton version (the one with the highest number).", "3. Wait until Steam has loaded it, " + AGAIN)
        if not os.access(os.path.join(g, "garrysmod"), os.W_OK):
            raise Stop("other", "This Deck does not let Setup write into %s" % os.path.join(g, "garrysmod"), "Is the SD card write-protected? Put that right, " + AGAIN)
        self.gmod_ok = True

    def find_proton(self):
        p = clean_path(self.o.proton)
        if p and not is_proton(p):
            raise Stop("no-proton", "This is not the folder of a Proton: %s" % p, "It is the one with files/bin/wine in it.")
        self.proton = os.path.realpath(p) if p else find_proton()
        if not self.proton:
            raise Stop("no-proton", "Setup needs Proton, Steam's own helper for Windows programs. It is not on this Deck yet.", "", "What to do:",
                       "1. In Steam: Garry's Mod > gear wheel > Properties > Compatibility. Tick the box and choose a Proton version.", "2. Start Garry's Mod once: that loads Proton. Close it, " + AGAIN)

    # ---- Kingdom Hearts II
    def what_was_last(self):
        """what the installed Sora was made from: the same again, unless the player says otherwise"""
        o = self.o
        if not self.addon or not os.path.isfile(os.path.join(self.addon, LIST)):
            return
        self.installed = True
        rows, logged, iso = re.findall(r"(?m)^[0-9a-f]{64} (.*)$", read_text(os.path.join(self.addon, LIST))), "", ""
        self.last_music = any(r.startswith("sound\\kh2sora_music\\") for r in rows) if rows else None   # (None: nothing says so)
        m = re.search(r"(?m)^KH2: (your PS2 disc image: )?(.+?)\r?$", read_text(self.log)) if self.beside else None
        if m:
            logged, iso = ("disc", m.group(2)) if m.group(1) else ("pc", "")
        hud = read_text(os.path.join(self.addon, "lua", "kh2sora", "gen", "hud.lua"))
        self.last = ("disc" if "camp.2ld (PS2 disc)" in hud else "pc") if hud else logged
        if self.last == "disc" and not o.kh2 and not o.iso and o.kind != "pc" and iso and os.path.isfile(iso):
            self.iso, self.as_last = iso, True

    def find_kh2(self):
        o, kh2, iso = self.o, clean_path(self.o.kh2), clean_path(self.o.iso) or self.iso
        if kh2 and iso:
            raise Stop("no-kh2", "Give --kh2 (the PC game) or --iso (your disc image), not both.")
        found, which = None if kh2 else find_kh2(), None
        if not kh2 and not iso and o.kind != "disc":
            if found:
                kh2, self.where = found
                if self.installed and self.last != "pc" and o.kind != "pc" and (o.ask or o.ui):   # never another game than last time without a word
                    which = ("Your Sora was made from your PS2 disc. Setup does not know any more where its image is, and found the PC game here." if self.last
                             else "Setup cannot tell from which game your Sora was made, and found the PC game here.")
            elif o.ask:
                a = read_answer("Setup could not find Kingdom Hearts II Final Mix on this Deck by itself.", 'It is part of "KINGDOM HEARTS -HD 1.5+2.5 ReMIX-" (Steam or Epic Games Store).',
                                'Drag the game\'s folder into this window (the folder with "%s" in it), then press Enter.' % KH2_EXE,
                                "(If you have the Japanese PS2 Final Mix disc as an .iso file, drag that file here instead.)")
                kh2, iso = ("", a) if a.lower().endswith(".iso") else (a, "")
            if which and o.ask:
                say()
                say(which)
                say("To use the PS2 disc: drag its .iso file into this window, then press Enter. To use the PC game: type pc, then press Enter.")
                x = ask_word("Disc image, or pc (or just Enter to stop): ")
                if re.search(r"\.iso['\"]?$", x, re.I):
                    kh2, iso = "", clean_path(x)
                elif x.lower() != "pc":
                    raise Stop("other", "Nothing was changed.")
        if iso or (o.kind == "disc" and not kh2):
            self.take_disc(iso, found)
        else:
            self.take_pc(kh2)
            if which and not o.ask:
                raise Stop("which-game", which, "", "To make him from the PS2 disc again, choose its image.", "To make him from the PC game now, just start Setup again.",
                           head="Your Sora was made from your PS2 disc" if self.last else None)

    def take_disc(self, iso, found):
        self.kind, self.iso = "disc", iso
        if not iso:
            raise Stop("no-iso", "Setup needs the image of your own Japanese PS2 disc, Kingdom Hearts II Final Mix. It is a file that ends in .iso", 'Tell Setup where: %s --iso "<your .iso file>"' % START, head="Where is your disc image?")
        if not os.path.isfile(iso):
            raise Stop("no-iso", "The disc image was not found: %s" % iso, 'Check the file name and start Setup again: %s --iso "<your .iso file>"' % START)
        try:
            disc_check(iso)
        except Exception as e:   # (ident.py: Unsupported, IsoError, or whatever a broken file leads to)
            raise Stop("disc", "This disc image is not the supported one: KINGDOM HEARTS II FINAL MIX (Japan), SLPM-66675, version 1.01.", "Setup looked at %s (%s)" % (iso, e))
        self.kh2_ok = True
        if found and not kh2_why(found[0])[0]:   # the player's own PC copy, only for the portraits in HD
            self.kh2, self.image = found[0], kh2_why(found[0])[1]

    def take_pc(self, kh2):
        if not kh2:
            raise Stop("no-kh2", "KH2 not found: Setup looked in all Steam libraries, on the SD card and in the usual game folders.", "", "What to do:",
                       '- Install "KINGDOM HEARTS -HD 1.5+2.5 ReMIX-" from Steam or the Epic Games Store, ' + AGAIN, "- If it is on an SD card, put the card in.",
                       "- If it is installed, tell Setup where: %s --kh2 \"<the game's folder>\"" % START, '- With the Japanese PS2 Final Mix disc as an image: %s --iso "<your .iso file>"' % START)
        self.kind = "pc"
        if os.path.isfile(kh2):
            kh2 = os.path.dirname(kh2)
        self.kh2 = os.path.realpath(kh2)
        if not os.path.isfile(kh2_exe(self.kh2)):
            raise Stop("no-kh2", 'KH2 not found: there is no "%s" in %s' % (KH2_EXE, self.kh2), "Give the folder that file is in.")
        why, self.image = kh2_why(self.kh2)
        if why in ("version", "image"):
            raise Stop("files", "Your Kingdom Hearts II files are not the original ones (a mod, or another version).", "In Steam or in the program you got the game with, verify / repair the game's files, " + AGAIN, "Setup looked at %s" % self.kh2)
        if why:
            raise Stop("files", "%s %s" % (kh2_exe(self.kh2), why), "Is the SD card still in? Then start Setup again.", head="Your game cannot be read")
        self.kh2_ok = True

    # ---- our own files, and the places they go to
    @property
    def next(self):   # the new files are first collected here, on Garry's Mod's own drive
        return os.path.join(self.gmod, "garrysmod", "gmodhearts-new")

    def check_addon(self):
        src, rel_list = (os.path.join(REPO, "addon", n) for n in ("kh2sora", "kh2sora-files.txt"))
        have = sorted(walk(src))
        code, gone = [r for r in have if not any(low(r) == d or low(r).startswith(d + "/") for d in MADE_HERE)], []
        if os.path.isfile(rel_list):   # the release's own list: when a new version was unpacked over an older one, files that only the older one had are still in src
            mine = {s.strip().replace("\\", "/") for s in read_text(rel_list).splitlines() if s.strip()}
            self.stale, gone, code = [r for r in code if r not in mine], sorted(mine - set(have)), [r for r in code if r in mine]
        if gone or not code:
            raise Stop("kit", "%d file(s) of GMODHearts are missing, for example %s" % (len(gone) or 1, join(src, gone[0]) if gone else src), "What to do: unpack GMODHearts again, " + AGAIN)
        self.code = code
        if not self.gmod_ok:
            return
        links = blocking_links(self.addon, code)
        if links:
            raise link_stop(links[0])
        no = refusal(self.next)
        if no:
            raise Stop("other", no, "Setup needs that folder for a moment. Move it away (or delete it if you do not need it), " + AGAIN)

    def check_kit(self):
        for k in KIT_FILES:
            p = join(self.kit, k)
            if not os.path.isfile(p):
                raise Stop("kit", "A part of GMODHearts is missing: %s" % p, "What to do: unpack the whole GMODHearts package again, " + AGAIN)
            if LINUX and k != "kit.json" and not os.access(p, os.X_OK):
                raise Stop("kit", "This program may not run: %s" % p, "What to do: unpack GMODHearts on the Deck itself (right-click the package > Extract), on the Deck's own drive, " + AGAIN)
        try:
            files = json.loads(read_text(os.path.join(self.kit, "kit.json"))).get("files") or {}
        except (ValueError, AttributeError):
            raise Stop("kit", "A list of GMODHearts cannot be read: %s" % os.path.join(self.kit, "kit.json"), "What to do: unpack GMODHearts again, " + AGAIN)
        wrong = []
        for k, want in files.items():
            if re.match(r"(LICENSES\.md|licenses/[^/]+\.(txt|md))$", k):   # (no build step reads them)
                continue
            p = join(self.kit, k.replace("\\", "/"))
            try:
                if sha(p) != want.lower():
                    wrong.append("changed: " + p)
            except FileNotFoundError:
                wrong.append("missing: " + p)
            except OSError:
                wrong.append("cannot be read: " + p)
        if wrong:
            raise Stop("kit", "%d file(s) of GMODHearts are not as they should be:" % len(wrong), *["  " + w for w in wrong[:5]], "", "What to do: unpack GMODHearts again, " + AGAIN)

    def check_work(self):
        w = self.work
        if not w:
            raise Stop("other", "A dev checkout needs --work <folder>.")
        for p in [self.kh2, self.gmod] + (protected() if DEV else []):
            if p and under(w, p):
                raise Stop("other", "The work folder %s is inside %s. Give another one with --work." % (w, p))
        no = refusal(w, links_too=False)   # (a Wine folder in it has links of its own)
        if not no and is_link(self.log):
            raise link_stop(self.log)
        if not no and os.path.exists(self.log) and not (os.path.isfile(self.log) and os.path.getsize(self.log) == 0) and not first_line(self.log, "GMODHearts Setup "):
            no = "%s is not from GMODHearts. It is not touched." % self.log
        if no:
            raise Stop("other", no, "Move it away, " + AGAIN, 'Or give Setup a folder of its own: %s --work "<a new folder>"' % START)
        if is_link(self.keep):
            raise link_stop(self.keep)
        if len(os.fsencode(w)) > MAX_WORK or LINUX and "\\" in w:
            raise Stop("other", "The folder's path is too long, or has a sign in it that Setup cannot use: %s" % w, "Move the GMODHearts folder to a short path, for example into Downloads, and start Setup there.")
        for d in (w, self.beside):
            why = bad_drive(d)
            if why:
                raise bad_drive_stop(d, why)
            if not os.access(existing(d), os.W_OK | os.X_OK):
                raise Stop("bad-drive", "This Deck does not let Setup write into %s" % existing(d), "Move the GMODHearts folder to a folder of your own, for example into Downloads, and start Setup there.")

    def check_space(self):
        if not self.num or not self.work:
            return
        kind = self.kind or "pc"
        self.need_gb = self.asked(kind, "peak_gb") + self.asked(kind, "addon_gb")
        # (what an earlier Setup left in the work folder is used again or replaced: it counts for the player)
        # (only this game's folders: a build from the other one stays beside it)
        bake = os.path.join(self.work, "kh2-ps2" if kind == "disc" else "kh2")
        left = sum(folder_gb(bake + x) for x in ("", ".tmp", ".old", ".work"))
        needs = [(self.work, max(0.7, self.asked(kind, "peak_gb") - left))] + ([(self.gmod, self.asked(kind, "addon_gb"))] if self.gmod else [])
        need, has = {}, {}
        for p, gb in needs:
            n, free = drive(p)
            k = (n, "" if os.environ.get("GMODSORA_FREE") else drive_size(p))   # (two drives can have the same name for the player)
            need[k], has[k] = need.get(k, 0) + gb, free
        short = sorted(k for k in need if has[k] < need[k])
        if not short:
            return
        mine, lines = (drive(self.work)[0], "" if os.environ.get("GMODSORA_FREE") else drive_size(self.work)), []
        for k in short:
            n, more = k[0], math.ceil(round((need[k] - has[k]) * 10, 3)) / 10
            lines.append("There is too little free space on %s (%.1f GB free, Setup needs about %.1f GB there)." % (n, has[k], need[k]))
            lines.append("Free at least %.1f GB more there%s" % (more, ", or move the GMODHearts folder to a drive with more room." if k == mine else ": Garry's Mod is on that drive, and the finished addon goes into it."))
        if mine in short:
            lines.append("Most of it is needed only while Setup works: afterwards you may delete the folder %s." % self.work)
        raise Stop("space", *lines, "Then start Setup again. Nothing was changed.")

    def check_busy(self):
        if self.gmod and game_runs(self.gmod):
            raise Stop("game-open", "Garry's Mod (or its server) is running. Close it, " + AGAIN)
        for d in (os.path.join(self.gmod, "garrysmod") if self.gmod else "", self.work):
            if d and os.path.isdir(d):
                os.close(hold(d))

    # ---- what the window and the terminal say about it
    @property
    def built(self):
        return bool(self.work) and os.path.isfile(os.path.join(self.work, "addon-made.json"))

    @property
    def minutes(self):
        return self.num.get("minutes", {}).get("step2" if self.built else "whole", "")

    @property
    def source(self):
        return "your PS2 disc image: " + self.iso if self.kind == "disc" else "%s (%s)" % (self.kh2, self.where)

    def lines(self):
        yield "Kingdom Hearts II:  " + self.source + (" (as last time)" if self.as_last else "")
        if self.kind == "disc":
            yield ("Sora's portrait:    in HD, from your own Kingdom Hearts II on this Deck (%s)" % self.kh2 if self.kh2 else
                   "Sora's portrait:    from your disc. (If you also have Kingdom Hearts II on this Deck, Setup takes it from there in HD.)")
        yield "Garry's Mod:        " + self.gmod
        yield "Proton:             " + os.path.basename(self.proton)
        yield "Sora goes into:     " + self.addon
        yield "Work files:         " + self.work
        if self.no_music:
            yield "Music:              left out (--no-music)"
        yield "Your Kingdom Hearts files are only read. Nothing is uploaded."

    def as_json(self):
        fine = ["The minutes are from our PC. A Steam Deck may need longer: keep it plugged in."]
        Awake.begin()   # (only to see whether it can)
        Awake.end()
        if Awake.how != "sleep:idle":
            fine.append(SLEEP[Awake.how])
        if self.kind == "disc" and self.kh2_ok:
            fine.append("Sora's portrait comes in HD from your own Kingdom Hearts II on this Deck." if self.kh2 else "Sora's portrait comes from your disc. With Kingdom Hearts II on this Deck too, it would be in HD.")
        pages = [p.as_page("Look again") for p in self.problems]
        return {"ready": not pages, "kh2": {"kind": self.kind, "path": self.iso if self.kind == "disc" else self.kh2, "ok": self.kh2_ok}, "gmod": {"path": self.gmod, "ok": self.gmod_ok},
                "proton": {"name": os.path.basename(self.proton), "ok": bool(self.proton)}, "music": self.last_music is not False, "minutes": self.minutes, "need_gb": round(self.need_gb, 1),
                "update": self.installed, "fine": fine, "page": pages[0] if pages else None, "more": pages[1:], "last": self.last, "built": self.built, "work": self.work, "log": self.log}


# ---------------------------------------------------------------- build.py
class Progress:
    """build.py's two stages -> the window's six parts and one bar; in a terminal a line for each new thing, and one after a quiet minute"""
    def __init__(self, look):
        self.shares = list(look.num["shares"][look.kind])   # (minutes of the six parts)
        self.stage, self.part, self.bar, self.said = 0, -1, 0.0, ""
        self.t0 = self.spoke = time.monotonic()
        self.every = float(os.environ.get("GMODHEARTS_BEAT") or 60)
        tell("parts", names=[p[0] for p in PARTS])

    def step(self, stage, frac):
        if stage <= self.stage:
            return
        if self.stage == 0 and (stage > 1 or frac >= 1):   # nothing to build in stage 1: its share of the bar goes to the others
            self.shares[0] = 0
            say("Step 1 of 3: Sora's data is already built, nothing to do.")
        elif stage == 1:
            say("Step 1 of 3: building Sora's data from your game. Please leave this window open and the Deck plugged in.")
        if stage == 2:
            say("Step 2 of 3: making the Garry's Mod models, textures, sounds and effects.")
        elif stage == 3:
            say("Step 3 of 3: copying the addon into Garry's Mod.")
        self.stage = stage

    def at(self, stage, frac, words=""):
        frac = min(1.0, max(0.0, frac))
        self.step(stage, frac)
        sh = self.shares
        first, last = {1: (0, 1), 2: (1, 5), 3: (5, 6)}[stage]
        done, part = frac * sum(sh[first:last]), first
        while part < last - 1 and done >= sum(sh[first:part + 1]) - 1e-9:
            part += 1
        if part > self.part:
            self.part = part
            tell("now", part=part, say=PARTS[part][1])
        self.bar = max(self.bar, (sum(sh[:first]) + done) / sum(sh))
        tell("bar", frac=round(self.bar, 4))
        if words and words != self.said:
            self.said, self.spoke = words, time.monotonic()
            Out.write("   " + words)

    def quiet(self):
        now = time.monotonic()
        if now - self.spoke >= self.every:
            self.spoke = now
            Out.write("   still working%s (%d min so far, %d %% done)" % (": " + self.said if self.said else "", (now - self.t0) // 60, 100 * self.bar))


def why_failed(text):   # (Stop-Failed) -> page, headline, what to do
    if re.search(r"KH2 files differ|unsupported KH2 exe|not the original ones", text):
        return "files", None, ["Your Kingdom Hearts II files are not the original ones (a mod, or another version).", "In Steam or in the program you got the game with, verify / repair the game's files, " + AGAIN]
    if re.search(r"unsupported PS2 disc|not the supported one", text):
        return "disc", None, ["This disc image is not the supported one: KINGDOM HEARTS II FINAL MIX (Japan), SLPM-66675, version 1.01."]
    if re.search(r"WinError (112|39)\b|Errno 28\b|No space left on device|[Tt]he drive is full", text):
        return "failed", "The drive is full", ["The drive is full. Free some space, then start Setup again: finished parts are kept, and it says how much room it needs."]
    if re.search(r"Errno 13\b|Permission denied", text):
        return "failed", None, ["This Deck did not let Setup write or run a file. Close Garry's Mod, " + AGAIN]
    return "failed", None, ["Start Setup again: finished parts are kept. If it stops at the same place, send setup.log with your question."]


def kit_python(kit):
    return os.path.join(kit, "python", "bin", "python3")


def build_command(look):
    a = [kit_python(look.kit), "-I", "-B", BUILD, "--kind", look.kind, "--repo", REPO, "--kit", look.kit, "--work", look.work, "--studiomdl", look.tool,
         "--wine", os.path.join(look.proton, "files", "bin", "wine")]
    a += ["--image", look.image, "--exe", kh2_exe(look.kh2)] if look.kind == "pc" else ["--iso", look.iso] + (["--image", look.image] if look.image else [])
    return a + (["--no-music"] if look.no_music else [])


def end_with_us():   # in the new process: when Setup is killed, build.py is asked to stop (GsJob)
    import ctypes
    ctypes.CDLL(None).prctl(1, signal.SIGTERM)


def sweep(work):
    """a last resort: ends what still runs in our private Wine folder. Known by its WINEPREFIX, so never another Wine"""
    want = b"WINEPREFIX=" + os.fsencode(os.path.realpath(work)) + b"/"
    for n in os.listdir("/proc") if LINUX else ():
        if n.isdigit():
            with contextlib.suppress(OSError):
                with open("/proc/%s/environ" % n, "rb") as f:
                    if any(e.startswith(want) for e in f.read().split(b"\0")):
                        os.kill(int(n), signal.SIGKILL)


PATIENCE = 25   # s: build.py has 20 for its stop


def run_build(look, progress, work_lock):
    """-> the notes for the end. Raises Stop or Stopped"""
    env = {k: v for k, v in os.environ.items() if not re.match(r"PYTHON|WINE|LD_PRELOAD$|LD_LIBRARY_PATH$|STEAM_COMPAT_", k)}   # (Setup may have been started from Steam)
    cmd = build_command(look)
    note_log("run " + shlex.join(cmd))
    more = {"start_new_session": True, "pass_fds": (work_lock,), "preexec_fn": end_with_us} if LINUX else {}   # (the lock: held while build.py lives, even without us)
    p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, **more)
    lines = queue.Queue()

    def read():
        for raw in p.stdout:
            lines.put(raw.decode("utf-8", "replace").rstrip("\r\n"))
        lines.put(None)
    threading.Thread(target=read, daemon=True).start()
    notes, fail, tail, asked, ended, eof = [], None, [], 0.0, 0.0, False
    while not (eof and ended):
        s = ""
        try:
            s = lines.get(timeout=0.25)
        except queue.Empty:
            if ended and time.monotonic() - ended > 3:
                break   # (something it left behind still holds its output)
        if s is None:
            eof = True
        elif s.startswith("@@"):
            m = None
            with contextlib.suppress(ValueError):
                m = json.loads(s[2:])
            t = m.get("t") if isinstance(m, dict) else None
            if t == "part":
                with contextlib.suppress(KeyError, TypeError, ValueError):
                    progress.at(2 if int(m["stage"]) >= 2 else 1, float(m["frac"]), str(m.get("say") or ""))
            elif t == "alive":
                tell("alive")
            elif t == "note":
                notes.append(str(m.get("say") or ""))
            elif t == "fail":
                fail = m
            if t != "alive":
                note_log(s)
        elif s:
            note_log(s)
            tail = (tail + [s])[-200:]
        progress.quiet()
        if Run.stop and not asked:
            asked = time.monotonic()
            say("Stopping. One moment.")
            with contextlib.suppress(OSError):
                p.terminate()
        if asked and time.monotonic() - asked > PATIENCE and p.poll() is None:
            note_log("build.py did not stop by itself")
            with contextlib.suppress(OSError):
                os.killpg(p.pid, signal.SIGKILL) if LINUX else p.kill()
        if not ended and p.poll() is not None:
            ended = time.monotonic()
    rc = p.wait()
    if rc != 0:
        sweep(look.work)
    if Run.stop or rc == 3:
        raise Stopped()
    if rc != 0:
        words = str((fail or {}).get("say") or "")
        page, head, tip = why_failed(words or "\n".join(tail))
        s = Stop(page, *([words] if words else tip), code=1, head=head)
        if not words:
            s.details = ["Building Sora did not work. The last messages were:"] + ["   " + x for x in tail[-6:]]
        raise s
    made = {}
    with contextlib.suppress(ValueError):
        made = json.loads(read_text(os.path.join(look.work, "addon-made.json")) or "{}")
    stage = os.path.join(look.work, "addon", "kh2sora")
    lack = [join(stage, f) for f in ("models/kh2sora/sora_body.mdl", "lua/kh2sora/gen/combat.lua") if not os.path.isfile(join(stage, f))]
    if not made or made.get("kind", look.kind) != look.kind:
        lack.append(os.path.join(look.work, "addon-made.json"))
    if lack:
        s = Stop("failed", *why_failed("")[2], code=1)
        s.details = ["Making the Garry's Mod files did not work. Missing: %s" % lack[0]]
        raise s
    return list(dict.fromkeys(n for n in notes + [str(w) for w in made.get("warnings") or []] if n))


# ---------------------------------------------------------------- into Garry's Mod
class Tree:
    """the installed addon as it is on the drive. A name is found whatever its upper and lower case"""
    def __init__(self, base):
        self.files = {}   # lower case -> the names as they are (on Linux there can be several)
        for r in walk(base):
            self.files.setdefault(low(r), []).append(r)

    def of(self, rel):
        return self.files.get(low(rel), [])


class Install:
    def __init__(self, look):
        self.look, self.addon, self.next = look, look.addon, look.next
        self.ours, self.aside, self.swap = {}, 0, False   # ours: (name in lower case, sha256) -> name, of every file an earlier Setup put here
        if first_line(os.path.join(self.addon, LIST), LIST_HEAD):
            for s in read_text(os.path.join(self.addon, LIST)).splitlines():
                m = re.match(r"([0-9a-f]{64}) (.+)$", s)
                if m:
                    rel = m.group(2).replace("\\", "/")
                    self.ours[(low(rel), m.group(1))] = rel

    def save_list(self, rows):   # written beside the old list, then put in its place in one go (Save-List)
        new, at = (os.path.join(self.addon, LIST + x) for x in (".new", ""))
        if os.path.lexists(new):
            if not first_line(new, LIST_HEAD):
                self.save_own(LIST + ".new")
            remove_file(new)
        with open(new, "x", encoding="utf-8", newline="") as f:
            f.write("".join(s + "\r\n" for s in [LIST_HEAD] + sorted((h + " " + rel.replace("/", "\\") for rel, h in rows), key=lambda s: s[65:].lower())))
            f.flush()
            os.fsync(f.fileno())
        if not LINUX and os.path.exists(at):
            os.chmod(at, stat.S_IWRITE)
        os.replace(new, at)

    def save_own(self, rel):   # a copy of the player's file before Setup takes its place, never over an earlier copy (Save-Own)
        src, to, n = join(self.addon, rel), join(self.look.keep, rel), 1
        self.no_link(to, self.look.keep)
        while os.path.lexists(to):
            if os.path.isfile(to) and not is_link(to) and sha(to) == sha(src):
                self.aside += 1
                return
            n += 1
            to = "%s.%d" % (join(self.look.keep, rel), n)
        os.makedirs(os.path.dirname(to), exist_ok=True)
        with open(src, "rb") as a, open(to, "xb") as b:
            shutil.copyfileobj(a, b, 1 << 20)
            b.flush()
            os.fsync(b.fileno())
        self.aside += 1
        note_log("your file %s was copied to %s" % (src, to))

    @staticmethod
    def no_link(p, base):   # a link at p, or between it and base (Test-LinkOnWay)
        q = p
        while len(q) >= len(base):
            if is_link(q):
                raise OSError("%s is behind a link: nothing is written through links" % p)
            q = os.path.dirname(q)

    def away(self, rel):   # an installed file goes; the player's own version is kept aside first
        p = join(self.addon, rel)
        self.no_link(p, self.addon)
        if (low(rel), sha(p)) not in self.ours:
            self.save_own(rel)
        remove_file(p)   # not written over: that would change a hard-linked file somewhere else too

    def same_case(self, new):
        """a folder that differs from ours only in upper and lower case gets our name: the game must find one folder, not two"""
        for d in sorted({"/".join(r.split("/")[:n]) for r in new for n in range(1, r.count("/") + 1)}, key=lambda d: d.count("/")):
            up, name = os.path.split(join(self.addon, d))
            have = [n for n in os.listdir(up) if n.lower() == name.lower()] if os.path.isdir(up) else []
            if have and name not in have:
                p = os.path.join(up, have[0])
                if os.path.isdir(p) and not is_link(p):
                    os.rename(p, os.path.join(up, name))
                    note_log("renamed %s to %s" % (p, name))

    def collect(self, stage, progress):
        """a whole copy of what changes, beside the addons folder; the installed addon stays as it is until all of it is there"""
        look, addon, src = self.look, self.addon, os.path.join(REPO, "addon", "kh2sora")
        paths = {low(r): (r, join(stage, r)) for r in walk(stage)}
        paths.update({low(r): (r, join(src, r)) for r in look.code})   # (the repo's own code wins)
        paths = dict(v for k, v in paths.items() if not k.startswith(LIST))
        self.new = new = {}
        for r, p in paths.items():
            check_stop()
            new[r] = sha(p)
        for r in look.stale:
            note_log("left out, of an older version: %s" % join(src, r))
        links = blocking_links(addon, new)
        if links:
            raise OSError("%s is behind a link: nothing is written through links" % links[0])
        progress.at(3, 0.1)
        tree, self.todo = Tree(addon), []
        for r in sorted(new):
            check_stop()
            if tree.of(r) == [r] and sha(join(addon, r)) == new[r]:
                note_log("already there: " + join(addon, r))
            else:
                self.todo.append(r)
        size = sum(os.path.getsize(paths[r]) + 4096 for r in self.todo) / GB + 0.1
        name, free = drive(look.gmod)
        if free < size:
            raise Stop("space", "There is too little free space on %s (%.1f GB free, %.1f GB needed). The installed addon was not changed." % (name, free, size), "Free some space, then start Setup again: finished parts are kept.")
        remove_tree(self.next)   # (refusal: ours, or not there)
        os.mkdir(self.next)
        set_mark(self.next)
        with open(os.path.join(self.next, "owner.txt"), "w", encoding="ascii") as f:   # (so that copy-to-deck.sh leaves it alone while we live)
            f.write("%d\n" % os.getpid())
        for n, r in enumerate(self.todo):
            check_stop()
            to = join(self.next, r)
            os.makedirs(os.path.dirname(to), exist_ok=True)
            shutil.copyfile(paths[r], to)   # (the content alone: the marks it had elsewhere do not matter)
            if sha(to) != new[r]:
                raise OSError("%s was not copied correctly" % to)
            if n % 200 == 0:
                progress.at(3, 0.1 + 0.7 * n / len(self.todo))
        to_drive()

    def go(self, stage, progress):
        look, addon = self.look, self.addon
        self.collect(stage, progress)
        self.wait_for_game()
        new, todo = self.new, self.todo
        # from here on it is not stopped: files are only renamed, which takes seconds
        Run.copying = True
        if Run.stop:
            Run.copying = False
            raise Stopped()
        tell("copy")
        self.swap = True
        os.makedirs(addon, exist_ok=True)
        listed = os.path.join(addon, LIST)
        if os.path.lexists(listed) and not first_line(listed, LIST_HEAD):
            self.save_own(LIST)
        self.save_list([(rel, h) for (_k, h), rel in self.ours.items()] + [(r, h) for r, h in new.items() if (low(r), h) not in self.ours])   # first: a Setup that is cut off still knows its files
        to_drive()
        self.same_case(new)
        tree, fresh = Tree(addon), {low(r) for r in new}
        # files of an older version: deleted only when listed and unchanged. Only names that were found inside the addon, so nothing in the list can lead out of it
        for k, h in self.ours:
            for r in list(tree.of(k)) if k not in fresh else ():
                if sha(join(addon, r)) == h:
                    self.no_link(join(addon, r), addon)
                    remove_file(join(addon, r))
                    tree.files[k].remove(r)
                    note_log("removed " + join(addon, r))
        own, notes = sorted(r for k, rs in tree.files.items() for r in rs if k not in fresh and not k.startswith(LIST)), []
        for r in own:
            note_log("kept, not from Setup: " + join(addon, r))
        if own:
            notes.append("%d file(s) in %s are not from Setup and stay: %s%s" % (len(own), addon, ", ".join(own[:3]), ", ... (all in setup.log)" if len(own) > 3 else ""))
        # the game asks for a model's .mdl alone: an old one goes before anything new comes, a new one comes last (the Deck may lose its power in the middle)
        todo.sort(key=lambda r: r.endswith(".mdl"))
        for r in todo:
            for x in tree.of(r) if r.endswith(".mdl") else ():
                self.away(x)
                note_log("away first: " + join(addon, x))
        for n, r in enumerate(todo):
            to = join(addon, r)
            self.no_link(to, addon)
            for x in tree.of(r):
                if os.path.lexists(join(addon, x)):
                    self.away(x)
            os.makedirs(os.path.dirname(to), exist_ok=True)
            os.rename(join(self.next, r), to)
            note_log("wrote " + to)
            if n % 500 == 0:
                progress.at(3, 0.85 + 0.1 * n / len(todo))
        self.save_list(list(new.items()))
        to_drive()
        if self.aside:
            notes.append("%d of Setup's files had been changed by you and were replaced: your versions are in %s" % (self.aside, look.keep))
        return notes

    def wait_for_game(self):
        g = self.look.gmod
        if not game_runs(g):
            return
        if Out.ui:
            tell("wait", head="One more thing", say="Please close Garry's Mod. Setup then goes on by itself.")
            note_log("waiting for Garry's Mod to be closed")
            while game_runs(g):
                check_stop()
                time.sleep(0.7)
            tell("go")
        while game_runs(g):
            check_stop()
            if not self.look.o.ask:
                raise Stop("game-open", "Garry's Mod (or its server) is running. The installed addon was not changed.", "Close it, then start Setup again: finished parts are kept.")
            say("Garry's Mod (or its server) is running. Close it, then press Enter here.")
            ask_word("")


def tidy(look):
    """what a Setup that was cut off left in Garry's Mod's folder (Clear-Leftovers). copy-to-deck.sh uses the same folder: the Sora of before can be in it, and goes back"""
    new, old = look.next, os.path.join(look.next, "old")
    if not os.path.isdir(new) or refusal(new):
        return
    who = read_text(os.path.join(new, "owner.txt")).strip()
    if any(str(pid) == who and "copy-to-deck.sh" in s for pid, s in command_lines()):
        raise Stop("second", "The copy from your PC is still running in another window. Wait until it is done, then start Setup again if you still need it.", head="The copy from your PC is still running")
    if os.path.isdir(old):
        if not os.path.lexists(look.addon):
            os.rename(old, look.addon)
        elif not first_line(os.path.join(look.addon, LIST), LIST_HEAD):
            raise Stop("other", "Your Sora of before is in %s, and there is another one in %s." % (old, look.addon), "Move one of them away, " + AGAIN)
    remove_tree(new)


def put_pad(look):
    """the controller file, for the Windows game that Proton runs (Get-PadSkip). Optional: whatever happens here, Sora works without it -> a note or ''"""
    src = os.path.join(look.kit, "gmod", PAD)
    if not os.path.isfile(src):
        note_log("no controller file in the kit: %s" % src)
        return ""
    to = ci_path(look.gmod, "garrysmod", "lua", "bin", PAD)
    half = to + ".gmodhearts-new"
    try:
        for p in (os.path.dirname(os.path.dirname(to)), os.path.dirname(to), to, half):
            if is_link(p):
                return "controller file: %s is a link to somewhere else: not changed." % p
        if os.path.lexists(to):
            if sha(to) == sha(src):
                say("   controller file: already there: " + to)
                return ""
            with open(to, "rb") as f:
                if not re.search(rb"kh2pad \d+ SDL ", f.read()):   # (ours carries its version text)
                    return "controller file: %s is not from GMODHearts: not changed. (Move it away and start Setup again to use a controller.)" % to
            if os.stat(to).st_nlink != 1:
                return "controller file: %s is shared with another folder (hard link): not changed." % to
        os.makedirs(os.path.dirname(to), exist_ok=True)
        shutil.copyfile(src, half)
        if not LINUX and os.path.exists(to):
            os.chmod(to, stat.S_IWRITE)
        os.replace(half, to)
        note_log("wrote " + to)
        say("   controller file installed: %s (it is used while Garry's Mod runs with Proton)" % to)
        return ""
    except OSError as e:
        with contextlib.suppress(OSError):
            os.unlink(half)
        return "controller file: could not be installed (%s). Sora works without it." % e


def town_tables(gen):
    with contextlib.suppress(OSError):
        return any(re.match(r"town_.*\.lua$", n) for n in os.listdir(gen))
    return False


def last_words(look, town_new):
    """what is new and what is still switched off, read from the addon itself -> notes, lines"""
    gen, notes, lines = os.path.join(look.addon, "lua", "kh2sora", "gen"), [], []
    init = read_text(os.path.join(look.addon, "lua", "autorun", "kh2sora_init.lua"))

    def off(name):
        return 'CreateConVar("kh2sora_feature_%s", "0"' % name in init
    if town_new and town_tables(gen):
        notes.append("New: Twilight Town. Kingdom Hearts II's town is now a map of its own: start a game on gm_twilight_town."
                     + (' It is still switched off: the host switches it on in Utilities > GMODHearts > Open GMODHearts settings > "Features on / off" > "Twilight Town map".' if off("town") else ""))
    lines.append("Now start Garry's Mod, start a game, hold Q and choose Utilities > GMODHearts > Become Sora.")
    if any(off(f) for f in ("hud", "drive", "abilities_a", "master", "keyblades", "items") if f != "hud" or os.path.isfile(os.path.join(gen, "hud.lua"))):
        lines.append('Some parts are still switched off. The host switches them on in the game: Utilities > GMODHearts > Open GMODHearts settings > "Features on / off".')
    return notes, lines


# ---------------------------------------------------------------- from the beginning to the end
def begin(look):
    """the first things that are written: the work folder with our mark, the log -> the locks"""
    try:
        os.makedirs(look.work, exist_ok=True)
        locks = [hold(os.path.join(look.gmod, "garrysmod")), hold(look.work)]
        no = refusal(look.work, links_too=False)
        if no:
            raise Stop("other", no)
        set_mark(look.work)
        why = try_drive(look.work)
        if why:
            if os.listdir(look.work) == [MARK]:   # (made just now: nothing stays behind)
                os.remove(os.path.join(look.work, MARK))
                os.rmdir(look.work)
            raise bad_drive_stop(look.work, why)
        with open(look.log, "w", encoding="utf-8", errors="replace", newline="\n") as f:
            f.write("GMODHearts Setup %s (Steam Deck)\nKH2: %s\nGarry's Mod: %s\nProton: %s\nkit: %s\n" % (datetime.datetime.now().isoformat(), look.source, look.gmod, look.proton, look.kit))
        Out.log = look.log
        return locks
    except OSError as e:
        if e.errno == errno.ENOSPC:
            page, head, tip = why_failed("Errno 28")
            raise Stop(page, *tip, code=1, head=head)
        raise Stop("bad-drive", "This Deck did not let Setup write into %s (%s)" % (look.work, e.strerror), "Move the GMODHearts folder to a folder of your own, for example into Downloads, and start Setup there.")


def ask_music(look):   # (Setup.ps1 -Ask)
    if not look.o.ask or not look.installed or look.no_music or look.last_music:
        return
    say()
    if look.last_music is None:
        say("Setup cannot tell whether your Sora had KH2's music.")
        look.no_music = ask_word("Press Enter to have it, or type n and press Enter to leave it out: ").lower().startswith("n")
    else:
        say("KH2's music was left out last time.")
        look.no_music = not ask_word("Press Enter to leave it out again, or type m and press Enter to have it: ").lower().startswith("m")


SLEEP = {"": "Setup could not switch off the Deck's sleep. Please do it yourself while Setup works: System Settings > Power Management. If the Deck falls asleep, Setup goes on when it wakes up.",
         "idle": "The Deck does not fall asleep by itself while Setup works. Do not press its power button.", "sleep:idle": "The Deck stays awake while Setup works."}


def run(o):
    say("GMODHearts Setup")
    say("================")
    look = Look(o)
    check_stop()
    if look.problems:
        first = look.problems[0]
        for p in look.problems[1:] if not o.ui else ():   # (all at once: nobody wants to start Setup four times to hear four things)
            first.lines += [""] + p.lines
        raise first
    ask_music(look)
    check_stop()
    for s in look.lines():
        say(s)
    locks, install = begin(look), None
    try:
        tidy(look)
        Awake.begin()
        say()
        say(SLEEP[Awake.how])
        say("On our PC all of it takes %s minutes. A Steam Deck may need longer." % look.minutes)
        progress = Progress(look)
        # the town's map is new to this Garry's Mod: GMODHearts is there, but not the map, or none of the town's tables
        town_new = (TOWN in look.code and first_line(os.path.join(look.addon, LIST), LIST_HEAD)
                    and not (os.path.isfile(join(look.addon, TOWN)) and town_tables(os.path.join(look.addon, "lua", "kh2sora", "gen"))))
        notes = run_build(look, progress, locks[1])
        check_stop()
        progress.at(3, 0.0)
        tidy(look)   # (again: the build takes an hour, and a copy from the PC can have been cut off in it. The Sora of before goes back first)
        install = Install(look)
        notes += install.go(os.path.join(look.work, "addon", "kh2sora"), progress)
        progress.at(3, 0.95)
        note = put_pad(look)
        more, lines = last_words(look, town_new)
        notes += ([note] if note else []) + more
        to_drive()
        progress.at(3, 1.0)
        gb = folder_gb(look.work)
        say()
        say("Setup done: GMODHearts built into " + look.addon)
        for s in notes + lines:
            say(s)
        say("You may delete the folder %s (%.1f GB): Sora does not need it. The next Setup, for example for an update, then builds everything again and takes longer." % (look.work, gb))
        tell("done", notes=notes, work=look.work, work_gb=round(gb, 1), addon=look.addon, log=look.log)
        return 0
    except OSError as e:
        note_log("error: %r" % e)
        page, head, tip = why_failed("Errno 28" if e.errno == errno.ENOSPC else str(e))
        s = Stop(page, *tip, code=1, head=head)
        s.details = ["Copying into %s did not work." % look.addon if install else "Setup could not go on.", "   %s" % e]
        if install and install.swap:
            s.lines.append("The installed addon is now partly old and partly new: start Setup again, that repairs it.")
        raise s
    finally:
        with contextlib.suppress(OSError, Stop):
            tidy(look)
        Awake.end()
        for fd in locks:
            os.close(fd)


def main(argv=None):
    ap = argparse.ArgumentParser(prog="setup.py", description="GMODHearts Setup for the Steam Deck")
    how = ap.add_mutually_exclusive_group(required=True)
    how.add_argument("--check", action="store_true")
    how.add_argument("--run", action="store_true")
    for k in ("ui", "yes", "no-music"):
        ap.add_argument("--" + k, action="store_true")
    ap.add_argument("--kind", choices=("pc", "disc"))
    for k in ("kh2", "iso", "gmod", "proton", "work", "kit"):
        ap.add_argument("--" + k, default="")
    o = ap.parse_args(argv)
    o.ask = o.run and not o.ui and not o.yes and sys.stdin is not None and sys.stdin.isatty()
    for f in (sys.stdout, sys.stderr):
        f.reconfigure(encoding="utf-8", errors="replace")
    os.umask(0o022)   # what Setup writes can be read by the game
    as_root = hasattr(os, "geteuid") and os.geteuid() == 0
    root = Stop("root", "Please start Setup without sudo: it needs no password, and the files would belong to the wrong user.")
    if o.check:
        o.ui = True   # (what is to be asked, the window asks)
        print(json.dumps({"ready": False, "page": root.as_page()} if as_root else Look(o).as_json()))
        return 0
    Out.ui = o.ui
    try:
        if as_root:
            raise root
        watch_stops(o.ui)
        return run(o)
    except Stopped:
        s = Stop("stopped", "Finished parts are kept: next time Setup goes on from there.", "What is in your Garry's Mod now stays as it is.", code=3)
    except Stop as e:
        s = e
        if s.code == 1 and not any("partly new" in x for x in s.lines):
            s.lines.append("What is in your Garry's Mod now was not changed.")
    say()
    say("Setup stopped.")
    for x in s.details + (["", "What to do:"] if s.details else []) + s.lines + (["Details: " + Out.log] if Out.log and s.code == 1 else []):
        say(x)
    tell("page", **s.as_page())
    return s.code


if __name__ == "__main__":
    sys.exit(main())
