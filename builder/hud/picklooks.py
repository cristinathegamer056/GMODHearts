"""Extract the command menu look files (pieces.LOOKS) from the KH2 install into <work>/kh2. Optional: never stops a build.

  <kit python> -I builder/hud/picklooks.py --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir>
  <kit python> -I builder/hud/picklooks.py --iso <PS2 disc image> --work <work dir>
Run by tools/Build-KH2.ps1 (PC builds) before the HUD bake. The list is builder/hud/kh2_looks.json (names, sizes, sha256
only), apart from sorabuild's kit/kh2_files.json on purpose: there one missing or changed file stops the whole build, and a
modded command menu must not cost a player Sora. Tool: the kit's kh2pick, as sorabuild's pick_kh2 uses it.

A file that differs from the list is still written and used if it reads well (the player's own art); hudbake.py leaves out
what it cannot read. If kh2pick breaks off (a damaged entry ends its whole run), each look is picked alone, so only the bad
one is lost. At most one `looks: ...` line; exit 0 always. Log: <work>/logs/_kh2looks.log. <work>/done/_kh2looks = this
list and install are done (only after a run without problems, and only while every listed file is there in its size: else
the next build tries again, about 1 s).

--faces: a PS2 build on a computer that also has the player's own KH2 for the PC (--kit, --image as above): only the HD portraits of
kh2_faces.json, into <work>/pcfaces (never into <work>/kh2, the disc's own files). hudbake.py --faces takes them from there. Only an
original file is used; for every other one the disc's picture stays. One plain line says which pictures the build gets.

--iso: a PS2 build. The list is builder/hud/ps2_hud.json (the looks + Sora's portrait, which the PC build gets elsewhere), read
straight from the disc image (builder/ps2); a file already there in its size is kept. Run after builder/ps2/unpack.py.
"""
import argparse
import hashlib
import json
import os
import subprocess
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from hud import pieces  # noqa: E402

LIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "kh2_looks.json")
FACES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "kh2_faces.json")
ISO_LIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ps2_hud.json")


def _run(cmd, env, log):
    with open(log, "a", encoding="utf-8") as f:
        return subprocess.run(cmd, env=env, stdout=f, stderr=subprocess.STDOUT).returncode


def _size(p):
    try:
        return os.path.getsize(p)
    except OSError:
        return -1


def pick_list(kit, image, work, lst, name, parts, words, run=_run):
    """fetch an optional list's files from the PC version into <work>/kh2 (costume/pickcostumes.py too). name: log, marker and temporary list;
    parts(rows) -> {label: [rows]}, asked for alone when kh2pick breaks off; words = its line for "partly", "crash" (none: the caller says it) and "no tool" ({log}, {rc}, {bad}, {e})
    -> "done" (nothing to do) | "ok" | "partly" (some missing / different) | "crash" | "no tool" """
    dst, log = os.path.join(work, "kh2"), os.path.join(work, "logs", name + ".log")
    mark, one = os.path.join(work, "done", name), os.path.join(work, "logs", name + "_one.json")
    with open(lst, "rb") as f:
        data = f.read()
    rows = json.loads(data)["files"]
    tag = hashlib.sha256(data).hexdigest() + " " + os.path.normcase(os.path.abspath(image))
    if os.path.isfile(mark):
        with open(mark, encoding="utf-8") as f:
            same = f.read().strip() == tag
        if same and all(_size(os.path.join(dst, rel)) == size for rel, size, _sha in rows):
            return "done"
    for p in (log, mark):
        os.makedirs(os.path.dirname(p), exist_ok=True)
    open(log, "w").close()
    exe = os.path.join(kit, "tools", "kh2pick", "kh2pick.exe")
    env = dict(os.environ, DOTNET_ROOT=os.path.join(kit, "dotnet"))
    try:
        rc = run([exe, image, lst, dst], env, log)
        if rc == 0:
            with open(mark, "w", encoding="utf-8") as f:
                f.write(tag + "\n")
            return "ok"
        if rc == 1:                           # a listed file is missing or its sha256 differs
            if words.get("partly"):
                print(words["partly"].format(log=log))
            return "partly"
        bad = []
        for label, some in parts(rows).items():
            with open(one, "w", encoding="utf-8") as f:
                json.dump({"files": some}, f)
            if run([exe, image, one, dst], env, log) not in (0, 1):
                bad.append(label)
        if words.get("crash"):
            print(words["crash"].format(rc=rc, bad=", ".join(bad) or "none", log=log))
        return "crash"
    except OSError as e:
        print(words["no tool"].format(e=e))
        return "no tool"


def _parts(rows):
    by = {r[0]: r for r in rows}
    return {key: [by[f2d], by[png]] for key, (f2d, _ent, png) in pieces.LOOKS.items()}


WORDS = {"partly": "looks: some command menu look files are missing or not the original ones (modded KH2?), see {log}",
         "crash": "looks: kh2pick broke off ({rc}), command menu looks it could not read: {bad}, see {log}",
         "no tool": "looks: kh2pick did not run ({e}): no extra command menu looks"}


def pick(kit, image, work, run=_run):
    return pick_list(kit, image, work, LIST, "_kh2looks", _parts, WORDS, run)


def _original(path, size, sha):
    if _size(path) != size:
        return False
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest() == sha


def pick_faces(kit, image, work, run=_run):
    """the HD portraits of the player's own PC copy -> <work>/pcfaces; returns how many of the list are there. Never raises for a bad copy"""
    dst, log = os.path.join(work, "pcfaces"), os.path.join(work, "logs", "_kh2faces.log")
    with open(FACES, encoding="utf-8") as f:
        rows = json.load(f)["files"]
    why = ""
    if not all(_original(os.path.join(dst, rel), size, sha) for rel, size, sha in rows):
        os.makedirs(os.path.dirname(log), exist_ok=True)
        open(log, "w").close()
        try:
            rc = run([os.path.join(kit, "tools", "kh2pick", "kh2pick.exe"), image, FACES, dst], dict(os.environ, DOTNET_ROOT=os.path.join(kit, "dotnet")), log)
            why = "" if rc == 0 else "its files are not the original ones" if rc == 1 else f"its files could not be read ({rc})"
        except OSError as e:
            why = f"its files could not be read ({type(e).__name__})"
    n = 0
    for rel, size, sha in rows:
        p = os.path.join(dst, rel)
        if _original(p, size, sha):
            n += 1
        elif os.path.isfile(p):
            os.remove(p)                      # a changed one is not used
    if n == len(rows):
        print("portraits: HD, from your own Kingdom Hearts II on this PC")
    elif n:
        print(f"portraits: {n} of {len(rows)} in HD from your own Kingdom Hearts II on this PC, the others from the PS2 disc ({why or 'missing'})")
    else:
        print(f"portraits: from the PS2 disc (Kingdom Hearts II is on this PC, but {why or 'its portraits are missing'})")
    return n


def _open_iso(path):
    from ps2 import idximg, iso
    disc = iso.Iso(path)
    return disc, idximg.Kh2Img(disc).read


def pick_iso(path, work, open_iso=_open_iso, lst=None, what="looks"):
    """"done" | "ok" | "partly" (a listed file is missing or not the original one: that one is left out). lst, what: another list and the word its line
    starts with (costume/pickcostumes.py)"""
    with open(lst or ISO_LIST, encoding="utf-8") as f:
        rows = json.load(f)["files"]
    dst = os.path.join(work, "kh2")
    want = [r for r in rows if _size(os.path.join(dst, r[0])) != r[2]]
    if not want:
        return "done"
    bad = []
    disc, read = open_iso(path)
    with disc:
        for rel, name, size, sha in want:
            try:
                data = read(name)
            except KeyError:
                data = b""
            if len(data) != size or hashlib.sha256(data).hexdigest() != sha:
                bad.append(name)
                continue
            p = os.path.join(dst, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p + ".tmp", "wb") as f:
                f.write(data)
            os.replace(p + ".tmp", p)
    if bad:
        print(f"{what}: not on this disc or not the original files: {' '.join(bad)}")
    return "partly" if bad else "ok"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--work", required=True)
    for k in ("kit", "image", "iso"):
        ap.add_argument("--" + k)
    ap.add_argument("--faces", action="store_true")
    a = ap.parse_args(argv)
    if not a.iso and not (a.kit and a.image):
        ap.error("give --kit and --image, or --iso")
    try:
        if a.faces:
            pick_faces(a.kit, a.image, a.work)
        elif a.iso:
            pick_iso(a.iso, a.work)
        else:
            pick(a.kit, a.image, a.work)
    except Exception as e:  # cosmetic: the build goes on whatever happens here
        print(f"portraits: from the PS2 disc ({type(e).__name__}: {e})" if a.faces else f"looks: {type(e).__name__}: {e}: no extra command menu looks")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
