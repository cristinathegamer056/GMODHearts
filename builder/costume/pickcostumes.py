"""Fetch Sora's world costumes into <work>/kh2: on the PC each body (.mdlx), its effect archive with its HP-gauge portrait and the HD picture of that, the
Keyblades in the worlds' colours, Timeless River's voice. Optional: never stops a build.

  <kit python> -I builder/costume/pickcostumes.py --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir>
  <kit python> -I builder/costume/pickcostumes.py --iso <PS2 disc image> --work <work dir>
Lists: kh2_costumes.json, ps2_costumes.json beside this file (names, sizes, sha256 only), apart from sorabuild's kit/kh2_files*.json on purpose: there one
missing or changed file stops the whole build. A disc is checked as a whole: there the bodies stay in the main list. A file that is not the
original one is taken away again and its costume left out (not as hud/picklooks.py, which keeps the player's own art); when kh2pick breaks off, each part (roster.group) is asked for alone. At most one `costumes: ..` line, exit 0
always. Log <work>/logs/_kh2costumes.log; <work>/done/_kh2costumes = this list and install are done.
"""
import argparse
import json
import os
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from costume import roster  # noqa: E402
from hud import picklooks  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
LIST = os.path.join(HERE, "kh2_costumes.json")
ISO_LIST = os.path.join(HERE, "ps2_costumes.json")


WORDS = {"partly": "costumes: some files are missing or not the original ones (modded KH2?), see {log}",
         "crash": "costumes: kh2pick broke off ({rc}), what it could not read: {bad}, see {log}",
         "no tool": "costumes: kh2pick did not run ({e}): no costumes in this build"}


def _parts(rows):
    out = {}
    for r in rows:
        out.setdefault(roster.label(roster.group(r[0])), []).append(r)
    return out


def pick(kit, image, work, run=picklooks._run, lst=LIST):
    r = picklooks.pick_list(kit, image, work, lst, "_kh2costumes", _parts, WORDS, run)
    if r in ("partly", "crash"):   # kh2pick writes a changed file too: without it the step of its costume fails, as the disc's (pick_iso)
        with open(lst, encoding="utf-8") as f:
            for rel, size, sha in json.load(f)["files"]:
                p = os.path.join(work, "kh2", rel)
                if os.path.isfile(p) and not picklooks._original(p, size, sha):
                    os.remove(p)
    return r


def pick_iso(path, work, open_iso=picklooks._open_iso, lst=ISO_LIST):
    """"done" | "ok" | "partly" (a listed file is missing or not the original one: that one is left out)"""
    return picklooks.pick_iso(path, work, open_iso, lst, "costumes")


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
    except Exception as e:  # only a look: the build goes on whatever happens here
        print(f"costumes: {type(e).__name__}: {e}: no costumes in this build")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
