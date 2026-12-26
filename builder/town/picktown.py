"""Fetch the town's area files into <work>/kh2: the area file, its places and, on the PC, its bigger pictures. Optional: never stops a build.

  <kit python> -I builder/town/picktown.py --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir>
  <kit python> -I builder/town/picktown.py --iso <PS2 disc image> --work <work dir>
Lists: lists/<area>.json beside this file (pc, disc: names, sizes, sha256 only; made by mklist.py), apart from sorabuild's kit/kh2_files*.json on purpose:
there one missing or changed file stops the whole build. A file that is not the list's is used all the same if it reads well (the player's own, as the
arenas'). When kh2pick breaks off, each area is asked for alone. One `Twilight Town: ..` line for the player for each cause, exit 0 always. Log <work>/logs/_kh2town.log;
<work>/done/_kh2town = this list and install are done.
"""
import argparse
import errno
import hashlib
import json
import os
import shutil
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from hud import picklooks  # noqa: E402
from town import areas, safe  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
LISTS = os.path.join(HERE, "lists")
NAME = "_kh2town"
TELL = "Twilight Town: "   # tools/Setup.ps1 shows such a line to the player


def rows(kind, which):
    """the rows of these areas; kind "pc" [name, size, sha256] | "disc" [name, name on the disc, size, sha256]"""
    out = []
    for a in which:
        with open(os.path.join(LISTS, a.key + ".json"), encoding="utf-8") as f:
            out += json.load(f)[kind]
    return out


def _wanted(kind, lst):
    """the rows of the areas of this build (areas.py `later`); lst = another list, for tests"""
    if lst is None:
        return rows(kind, areas.AREAS.values())
    with open(lst, encoding="utf-8") as f:
        return [r for r in json.load(f)["files"] if any(a.owns(r[0]) for a in areas.AREAS.values())]


def _tell(rows, dst, changed, why="", pc=True):
    """what the player must know: which area lacks its files; that some are not the original ones. rows = [a file's name, ..]; why: safe.why, when it is not the game"""
    gone = {r for r in rows if not os.path.isfile(os.path.join(dst, r))}
    names = [a.name for a in areas.AREAS.values() if gone & {a.map, a.ard}]
    if names:
        print(TELL + " and ".join(names) + (": not in this build: " + why if why else ": a file is missing in your game or cannot be read, so it is not in this build"))
    if why:
        if gone and not names:
            print(TELL + "some of its bigger pictures are not in this build: " + why)
        gone = set()   # (they do not make the game a changed one)
    if changed or gone - {r for a in areas.AREAS.values() for r in (a.map, a.ard)}:
        print(TELL + "some of its files are not the original ones (a mod, or another edition); they are used as far as they can be read"
              + ("; pictures coloured very differently from KH2's are replaced by KH2's own small ones" if pc else ""))


def _changed(rows, dst):
    """is one of the files that are there not the original one? rows = [(name, size, sha256), ..]"""
    return any(os.path.isfile(os.path.join(dst, n)) and not picklooks._original(os.path.join(dst, n), size, sha) for n, size, sha in rows)


def _full(rows, dst):
    """kh2pick has no word for a full drive: is there less room than its missing files need?"""
    need = sum(size for n, size, _ in rows if not os.path.isfile(os.path.join(dst, n)))
    try:
        return safe.why(OSError(errno.ENOSPC, "")) if shutil.disk_usage(dst).free < need else ""
    except OSError:
        return ""


def pick(kit, image, work, run=picklooks._run, lst=None):
    """"done" (nothing to do) | "ok" | "partly" (some missing / different) | "crash" | "no tool" """
    dst, log = os.path.join(work, "kh2"), os.path.join(work, "logs", NAME + ".log")
    mark, one, ask = os.path.join(work, "done", NAME), os.path.join(work, "logs", NAME + "_one.json"), os.path.join(work, "logs", NAME + "_ask.json")
    rows = _wanted("pc", lst)
    data = json.dumps({"files": rows}).encode()
    tag = hashlib.sha256(data).hexdigest() + " " + os.path.normcase(os.path.abspath(image))
    if os.path.isfile(mark):
        with open(mark, encoding="utf-8") as f:
            same = f.read().strip() == tag
        if same and all(picklooks._size(os.path.join(dst, r[0])) == r[1] for r in rows):
            return "done"
        os.remove(mark)
    for n, size, sha in rows:   # a run that broke off may have left half a file; the game's own comes again now
        p = os.path.join(dst, n)
        if os.path.isfile(p) and not picklooks._original(p, size, sha):
            safe.drop(p)
    for p in (log, mark):
        os.makedirs(os.path.dirname(p), exist_ok=True)
    open(log, "w").close()
    with open(ask, "wb") as f:
        f.write(data)
    exe, env = os.path.join(kit, "tools", "kh2pick", "kh2pick.exe"), dict(os.environ, DOTNET_ROOT=os.path.join(kit, "dotnet"))
    try:
        rc = run([exe, image, ask, dst], env, log)
        if rc == 0:
            with open(mark, "w", encoding="utf-8") as f:
                f.write(tag + "\n")
            return "ok"
        if rc == 1:
            _tell([r[0] for r in rows], dst, _changed(rows, dst), _full(rows, dst))
            return "partly"
        for a in areas.AREAS.values():
            with open(one, "w", encoding="utf-8") as f:
                json.dump({"files": [r for r in rows if a.owns(r[0])]}, f)
            run([exe, image, one, dst], env, log)
        print("town: kh2pick broke off (%d), see %s" % (rc, log))
        _tell([r[0] for r in rows], dst, _changed(rows, dst), _full(rows, dst))
        return "crash"
    except OSError as e:
        print("town: kh2pick did not run: %s: %s" % (type(e).__name__, e))
        print(TELL + "the program that fetches its files did not run, often because of an antivirus, so it is not in this build")
        return "no tool"


def pick_iso(path, work, open_iso=picklooks._open_iso, lst=None):
    """"done" | "ok" | "partly" """
    rows = _wanted("disc", lst)
    dst = os.path.join(work, "kh2")
    want = [r for r in rows if not picklooks._original(os.path.join(dst, r[0]), r[2], r[3])]
    if not want:
        return "done"
    changed, why = False, ""
    disc, read = open_iso(path)
    with disc:
        for rel, name, size, sha in want:
            p = os.path.join(dst, rel)
            try:
                data = read(name)
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p + ".tmp", "wb") as f:
                    f.write(data)
                safe.patient(os.replace, p + ".tmp", p)
            except Exception as e:   # not on this disc, cannot be read, or cannot be put there: the others can
                print("town: %s: %s: %s" % (name, type(e).__name__, e))
                safe.drop(p + ".tmp")
                safe.drop(p)
                why = why or safe.why(e)
                continue
            changed = changed or len(data) != size or hashlib.sha256(data).hexdigest() != sha
    _tell([r[0] for r in rows], dst, changed, why, pc=False)
    return "partly" if changed or any(not os.path.isfile(os.path.join(dst, r[0])) for r in rows) else "ok"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--work", required=True)
    for k in ("kit", "image", "iso"):
        ap.add_argument("--" + k)
    a = ap.parse_args(argv)
    if not a.iso and not (a.kit and a.image):
        ap.error("give --kit and --image, or --iso")
    try:
        if a.iso:
            pick_iso(a.iso, a.work)
        else:
            pick(a.kit, a.image, a.work)
    except Exception as e:   # only a map: the build goes on whatever happens here
        print("town: %s: %s" % (type(e).__name__, e))
        print(TELL + "its files could not be fetched, so it is not in this build" + (safe.why(e) and ": " + safe.why(e)))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
