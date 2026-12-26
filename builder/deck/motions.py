"""What the skateboard's motions say beside the poses -> <out>/triggers.json (step `board`; builder/gmod/board.py reads it).

  <kit python> -E -P builder/deck/motions.py --mset <F_TT010_SORA.mset> --out triggers.json
{"v": 1, "modes": {name: {"frames": GFR, "at": [[GFR, sound], ..], "roll": GFR | none, "steps": [GFR, ..], "face": [[a, b, script], ..]}}}
  at      a sound of the board's bank starts (frame trigger 8: bank, sound; and the pushing sound, which has no loop, where its range begins)
  roll    the rolling sound is there from this GFR to the motion's end (range trigger 51: channel, sound; DATA: on the board's own motions)
  steps   his foot on the ground (frame trigger 2, the rider's motion)        face   the script of his eyes and mouth (range trigger 23, the rider's motion)
A motion that is not as long as the game's list (roster.py MODES = core/board.lua) ends this with an error: his poses and his moves would not fit together.
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), os.path.join(os.path.dirname(HERE), "sorabuild", "sounds", "mine")]
import kh2bin  # noqa: E402
from deck import roster  # noqa: E402

RIDER = "0010"   # the entry for Sora's skeleton


def _parts(b):
    """a motion's (kh2bin.motion_info, ranges, frames)"""
    inner = {t: x for t, _n, x in reversed(kh2bin.bar(b)) if x}
    return (kh2bin.motion_info(inner[kh2bin.T_MOTION]), *(kh2bin.triggers(inner[kh2bin.T_TRIGGERS]) if kh2bin.T_TRIGGERS in inner else ([], [])))


def _length(info):
    _total, start, end, back = info
    return round((end - start) * 2), round((back - start) * 2)


def table(mset):
    ents, out = [b for _t, _n, b in kh2bin.bar(mset)], {}
    for name, (slot, frames, back) in roster.MODES.items():
        rider = next(b for _t, n, b in kh2bin.bar(ents[slot]) if n == RIDER and b)
        info, ranges, frs = _parts(rider)
        own, sounds, plays = _parts(ents[slot - roster.OWN])
        for who, i in (("the rider's", info), ("the board's", own)):
            n, to = _length(i)
            if n != frames or back is not None and to != back:
                raise ValueError("%s: %s motion has %d GFR and goes back to %d, the game's list says %d, %s" % (name, who, n, to, frames, back))
        row = {"frames": frames, "at": sorted([max(f, 0), p[1]] for t, f, p in plays if t == 8 and p[0] == roster.BANK),
               "steps": sorted(f for t, f, _p in frs if t == 2), "face": sorted([a, b if b >= 0 else frames, p[0]] for t, a, b, p in ranges if t == 23)}
        for t, a, b, p in sounds:
            if t == 51 and p[1] == roster.PUSH:
                row["at"] = sorted(row["at"] + [[a, p[1]]])
            elif t == 51 and p[1] == roster.ROLL and (b < 0 or b >= frames):
                row["roll"] = a
        out[name] = row
    return {"v": 1, "modes": out}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("mset", "out"):
        ap.add_argument("--" + k, required=True)
    a = ap.parse_args(argv)
    with open(a.mset, "rb") as f:
        t = table(f.read())
    with open(a.out, "w", encoding="ascii", newline="\n") as f:
        json.dump(t, f)
    print("board: %d motions as the game's list has them" % len(t["modes"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
