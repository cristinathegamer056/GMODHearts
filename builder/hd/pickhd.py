"""Fetch the PC version's sharper pictures (hd/roster.py) into <work>/kh2. Optional: never stops a build. Only for a build from the PC version.

  <kit python> -I builder/hd/pickhd.py --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir>
List: kh2_hd.json beside this file (names, sizes, sha256 only; made by mklist.py), apart from sorabuild's kit/kh2_files.json on purpose: there one missing or changed
file stops the whole build. A file that is missing or not the original one is left out: that part keeps the small picture (gmod/hdtex.py). At most one
`sharp pictures: ..` line, exit 0 always. Log <work>/logs/_kh2hd.log; <work>/done/_kh2hd = this list and install are done.
"""
import argparse
import json
import os
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from hud import picklooks  # noqa: E402

LIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "kh2_hd.json")
WORDS = {"partly": "sharp pictures: some are missing or not the original ones (modded KH2?): those parts stay as on the PS2, see {log}",
         "crash": "sharp pictures: kh2pick broke off ({rc}), what it could not read stays as on the PS2: {bad}, see {log}",
         "no tool": "sharp pictures: kh2pick did not run ({e}): all stay as on the PS2"}


def _parts(rows):
    out = {}
    for r in rows:
        out.setdefault(r[0].split("/")[3][:-5], []).append(r)
    return out


def pick(kit, image, work, run=picklooks._run, lst=LIST):
    r = picklooks.pick_list(kit, image, work, lst, "_kh2hd", _parts, WORDS, run)
    if r in ("partly", "crash"):   # kh2pick writes a changed file too
        with open(lst, encoding="utf-8") as f:
            for rel, size, sha in json.load(f)["files"]:
                p = os.path.join(work, "kh2", rel)
                if os.path.isfile(p) and not picklooks._original(p, size, sha):
                    os.remove(p)
    return r


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("work", "kit", "image"):
        ap.add_argument("--" + k, required=True)
    a = ap.parse_args(argv)
    try:
        pick(a.kit, a.image, a.work)
    except Exception as e:  # only a look: the build goes on whatever happens here
        print("sharp pictures: %s: %s: some stay as on the PS2" % (type(e).__name__, e))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
