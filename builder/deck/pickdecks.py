"""Fetch what the main list lacks of KH2's skateboard into <work>/kh2: the pictures of seven of its eight decks, from a disc also its sounds. Optional: never
stops a build.

  <kit python> -I builder/deck/pickdecks.py --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir>
  <kit python> -I builder/deck/pickdecks.py --iso <PS2 disc image> --work <work dir>
Lists: kh2_decks.json, ps2_decks.json beside this file (names, sizes, sha256 only; made by mklist.py), apart from sorabuild's kit/kh2_files*.json on purpose:
there one missing or changed file stops the whole build. A deck the player has painted himself is used on the PC (kh2pick writes it); one without its file is
left out. At most one `skateboard: ..` line, exit 0 always. Log <work>/logs/_kh2decks.log; <work>/done/_kh2decks = this list and install are done.
"""
import argparse
import os
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from hud import picklooks  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
LIST = os.path.join(HERE, "kh2_decks.json")
ISO_LIST = os.path.join(HERE, "ps2_decks.json")
WORDS = {"partly": "skateboard: some of its decks are missing or not the original ones (modded KH2?), see {log}",
         "crash": "skateboard: kh2pick broke off ({rc}), decks it could not read: {bad}, see {log}",
         "no tool": "skateboard: kh2pick did not run ({e}): only one deck in this build"}


def _parts(rows):
    return {os.path.splitext(os.path.basename(r[0]))[0]: [r] for r in rows}


def pick(kit, image, work, run=picklooks._run, lst=LIST):
    return picklooks.pick_list(kit, image, work, lst, "_kh2decks", _parts, WORDS, run)


def pick_iso(path, work, open_iso=picklooks._open_iso, lst=ISO_LIST):
    return picklooks.pick_iso(path, work, open_iso, lst, "skateboard")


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
    except Exception as e:  # the build goes on whatever happens here
        print("skateboard: %s: %s: some of its decks are not in this build" % (type(e).__name__, e))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
