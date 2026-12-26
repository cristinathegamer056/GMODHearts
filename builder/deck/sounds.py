"""The skateboard's sounds -> <out>/<number>.wav + sounds.json {"v": 1, "files": {number: file}} (step `board`; builder/gmod/board.py takes them over).

  <kit python> -E -P builder/deck/sounds.py --kh2 <work>/kh2 --out <dir> --triggers triggers.json [--ps2]
Its bank is se334 (DATA: the same in all eight files), read and played as the tram's is (town/tram.py `sound`): from the PC's bigger file, or from the disc's
own bank as the PS2's driver does. One that is not there or cannot be read is left out, one line. Rolling (16) keeps its loop's marks.
"""
import argparse
import json
import os
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from deck import roster  # noqa: E402
from town import tram  # noqa: E402

NAMES = {"own": roster.SOUNDS_DISC, "wave": roster.WAVES, "pc": roster.SOUNDS}


def wanted(t):
    """the numbers the motions ask for"""
    return sorted({n for m in t["modes"].values() for _f, n in m["at"]} | ({roster.ROLL} if any("roll" in m for m in t["modes"].values()) else set()))


def make(kh2, out, t, ps2=False, sound=tram.sound, log=print):
    def read(rel):
        p = os.path.join(kh2, *rel.split("/"))
        if not os.path.isfile(p):
            return None
        with open(p, "rb") as f:
            return f.read()
    files = {}
    for n in wanted(t):
        try:
            b = sound(read, NAMES, ps2, n)
            why = "not in these files"
        except Exception as e:   # a changed file: the others are made
            b, why = None, "%s: %s" % (type(e).__name__, e)
        if not b:
            log("board: no sound %d: %s" % (n, why))
            continue
        files[str(n)] = "%d.wav" % n
        with open(os.path.join(out, files[str(n)]), "wb") as f:
            f.write(b)
    if files:
        with open(os.path.join(out, "sounds.json"), "w", encoding="ascii", newline="\n") as f:
            json.dump({"v": 1, "files": files}, f)
    log("board: %d sounds" % len(files))
    return files


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kh2", "out", "triggers"):
        ap.add_argument("--" + k, required=True)
    ap.add_argument("--ps2", action="store_true")
    a = ap.parse_args(argv)
    with open(a.triggers, encoding="ascii") as f:
        t = json.load(f)
    make(a.kh2, a.out, t, a.ps2)
    return 0


if __name__ == "__main__":
    sys.exit(main())
