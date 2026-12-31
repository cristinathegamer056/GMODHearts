"""Fetch the cutscene motions of the gestures into <work>/kh2 (roster.py FILES). Optional: never stops a build.

  <kit python> -I builder/gesture/pickgestures.py --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir>
  <kit python> -I builder/gesture/pickgestures.py --iso <PS2 disc image> --work <work dir>
Lists: kh2_gestures.json, ps2_gestures.json beside this file (names, sizes, sha256 only; made by mklist.py), apart from sorabuild's kit/kh2_files*.json on purpose:
there one missing or changed file stops the whole build. At most one `gestures: ..` line, exit 0 always. Log <work>/logs/_kh2gestures.log.
"""
import argparse
import os
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from hud import picklooks  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
LIST = os.path.join(HERE, "kh2_gestures.json")
ISO_LIST = os.path.join(HERE, "ps2_gestures.json")
WORDS = {"partly": "gestures: some of their motions are missing or not the original ones (modded KH2?), see {log}",
         "crash": "gestures: kh2pick broke off ({rc}), motions it could not read: {bad}, see {log}",
         "no tool": "gestures: kh2pick did not run ({e}): none in this build"}


def _parts(rows):
    return {os.path.splitext(os.path.basename(r[0]))[0]: [r] for r in rows}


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
            picklooks.pick_iso(a.iso, a.work, picklooks._open_iso, ISO_LIST, "gestures")
        else:
            picklooks.pick_list(a.kit, a.image, a.work, LIST, "_kh2gestures", _parts, WORDS)
    except Exception as e:  # the build goes on whatever happens here
        print("gestures: %s: %s: some are not in this build" % (type(e).__name__, e))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
