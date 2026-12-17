"""KH2's spell tuning and cast-motion triggers for the magic stage (magic task 2) -> <out>/params/magi.json.

  python -I -B builder/magibake.py --kh2 <Work>/kh2 --out <dir>          (tools/Build-KH2.ps1, after kh2params; exit 0 / 2)

Our own reader. Sources (the user's own files, PC or PS2 extract):
  03system.bin -> pref -> magi: u32 count (36), count u32 offsets from the table's start (0 = no record), then records of 31
    f32. Index = group x 10 + level x 2 - 2 (+ 1 for the combo finisher); group 0 = no form, 10 / 20 / 30 = the forms that
    cast (our notes M4: the offset of every field; checked here against its values).
  obj/P_EX100.mset slot id x 4 (the player's motion ids 56..73 = magc's cast motions): the trigger lists sora_motion.bin does not
    carry (range 35 = "a press of the same spell continues the combo", and the degrees of range 22).
Output (KH2-derived, never in git):
  { "_meta": {..}, "groups": { "0": [record x 6], "10": .., "20": .., "30": .. },      record = 31 numbers, [] = none
    "motions": { "56": { "name", "len" (GFR), "cast" (GFR of frame trigger 17 with the motion's own id, or absent),
                         "ranges": [[type, start, end, params..]], "frames": [[type, frame, params..]] } },
    "forms": { "2": { the same for P_EX100_MAGF }, "4": P_EX100_TRIF, "5": P_EX100_ULTF } }      (formmagic; a missing mset is left out)
                        "casts" beside "cast" when a motion sends its spell more than once (Final's E361)
"""
import argparse
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
for _p in (HERE, os.path.join(HERE, "sorabuild", "sounds", "mine")):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import kh2bin  # noqa: E402
from kh2params import bar, jsonout  # noqa: E402
from kh2params.__main__ import InputError, game_file  # noqa: E402

COUNT, FIELDS, GROUPS, PER_GROUP = 36, 31, (0, 10, 20, 30), 6
MOTION_IDS = range(56, 74)   # DATA magc: Fire .. Reflect, ground / finish / air
T_CAST = 17
FORM_MSETS = {"2": "P_EX100_MAGF", "4": "P_EX100_TRIF", "5": "P_EX100_ULTF"}   # the forms that cast: Wisdom, Master, Final (DATA: the others have no cast slots)


class MagiError(ValueError):
    pass


def magi(system):
    """03system.bin bytes -> {"0": [6 records], ...}"""
    pref = bar.entry(system, "pref")
    t = bar.entry(pref, "magi") if pref else None
    if t is None:
        raise MagiError("03system.bin has no pref/magi")
    if len(t) < 4 + 4 * COUNT or struct.unpack_from("<I", t, 0)[0] != COUNT:
        raise MagiError("pref/magi is not the known %d-entry table" % COUNT)
    offs = struct.unpack_from("<%dI" % COUNT, t, 4)

    def rec(i):
        if not offs[i]:
            return []
        if offs[i] + 4 * FIELDS > len(t):
            raise MagiError("magi record %d runs past the table" % i)
        return list(struct.unpack_from("<%df" % FIELDS, t, offs[i]))
    return {str(g): [rec(g + k) for k in range(PER_GROUP)] for g in GROUPS}


def motions(mset, ids=MOTION_IDS):
    """the cast motions' lengths and triggers from a player mset's bytes; a missing slot is left out"""
    want, out = {i * 4: i for i in ids}, {}
    for slot, name, mo, tr in kh2bin.mset(mset):
        if slot not in want or mo is None or tr is None:
            continue
        i = want[slot]
        rng, frm = kh2bin.triggers(tr)
        m = {"name": name, "len": kh2bin.motion_info(mo)[0],
             "ranges": [[t, s, e] + p for t, s, e, p in rng], "frames": [[t, f] + p for t, f, p in frm]}
        cast = [f for t, f, p in frm if t == T_CAST and p[:1] == [i]]
        if cast:
            m["cast"] = cast[0]
        if len(cast) > 1:
            m["casts"] = sorted(cast)
        out[str(i)] = m
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(prog="magibake")
    ap.add_argument("--kh2", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    try:
        with open(game_file(a.kh2, "03system.bin"), "rb") as f:
            groups = magi(f.read())
        with open(game_file(a.kh2, "obj/P_EX100.mset"), "rb") as f:
            mots = motions(f.read())
        formots = {}
        for fid, name in FORM_MSETS.items():
            try:
                with open(game_file(a.kh2, "obj/%s.mset" % name), "rb") as f:
                    formots[fid] = motions(f.read())
            except InputError:
                print("[magibake] no obj/%s.mset: that form casts nothing" % name)
        text = jsonout.dumps({"_meta": {"src": "03system.bin pref/magi + obj/P_EX100.mset slots 224..292", "tool": "builder/magibake.py",
                                        "v": 1}, "groups": groups, "motions": mots, "forms": formots})
    except (InputError, ValueError, OSError, struct.error) as e:
        print("[magibake] %s" % e)
        return 2
    d = os.path.join(a.out, "params")
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "magi.json"), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("[magibake] magi.json: %d records, %d cast motions" % (sum(1 for g in groups.values() for r in g if r), len(mots)))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")
    sys.exit(main())
