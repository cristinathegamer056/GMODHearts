"""Sora's body attack shapes + the body mset's own hit windows -> <out>/sora_bodyvol.json (ground abilities stage B).

Run by the sorabuild step gmod_bodyvol (builder/sorabuild/steps/gmod.py) with the kit python, stdlib only:
    python -E -P bodyvol.py <sorabake exe> <out.json> [model]       (env SORABAKE_KH2 = the KH2 extract)
It runs two read-only sorabake commands that already exist (no C# change, no Update-Kit):
  sorabake colrows    every row of the body mdlx's collision entry (BAR type 23; OpenKH ObjectCollision, 20 bytes):
                      group, parts, arg, type (6 = attack), shape (sorabake: 3 sphere, 0 upright ellipsoid, 1 cylinder: EXE), bone (0x4000 =
                      16384 = the entity itself, at its feet), x y z (KH cm in the bone's frame), ph (straight up in the
                      world, after the bone's matrix: EXE), r, h (DATA P_EX100.mdlx)
  sorabake bodywins   every range trigger 10 of the BODY mset (P_EX100.mset): [start..end atkp <id> g<group>], end -1 = to
                      the motion end, g-1 = no group param (DATA P_EX100.mset). These are the windows the Keyblade mset
                      W_EX010.mset lacks, e.g. Vicinity Break's 1869 (slot 680), not in out/sora_hits.bin.
JSON (KH2-derived: build output only, never in git):
  {"version": 1, "model": "P_EX100",
   "rows": [{"row", "group", "parts", "arg", "type", "shape", "bone", "x", "y", "z", "ph", "r", "h"}, ...]  every row, file order
   "wins": {"<slot>": [[start, end, atkp, group], ...]}}                                              every slot that has one
builder/gmod/combatdata.py build_bodyvol turns it into gen/bodyvol.lua.

A Drive form (anti task 1b, step form_anti): the same JSON read straight from the KH2 extract, no sorabake:
    python -E -P bodyvol.py --raw <KH2 extract> <out.json> <model>
because `bodywins` takes range type 10 only and Anti's F301 (slot 608) has its left claw in a type 33 range
[atkp, group, n] (DATA P_EX100_HTLF.mset; sounds/mine/mine_actors.py reads 10 and 33 as attacks too; n: GUESS, not used).
"""
import json
import os
import re
import subprocess
import sys

VERSION = 1
_ROW = re.compile(r"^row (\d+): group (-?\d+) parts (-?\d+) arg (-?\d+) type (-?\d+) shape (-?\d+) bone (-?\d+) "
                  r"pos \((-?\d+) (-?\d+) (-?\d+)\) ph (-?\d+) r (-?\d+) h (-?\d+)\s*$")
_ROW_KEYS = ("row", "group", "parts", "arg", "type", "shape", "bone", "x", "y", "z", "ph", "r", "h")
_SLOT = re.compile(r"^slot (\d+) \S*: (.*)$")
_WIN = re.compile(r"\[(-?\d+)\.\.(-?\d+) atkp (-?\d+) g(-?\d+)\]")


def parse_colrows(text):
    rows = []
    for ln in text.splitlines():
        if not ln.startswith("row "):
            continue
        m = _ROW.match(ln)
        if not m:
            raise ValueError("colrows: unexpected line %r" % ln)
        rows.append(dict(zip(_ROW_KEYS, (int(v) for v in m.groups()))))
    if not rows:
        raise ValueError("colrows: no collision row read")
    if [r["row"] for r in rows] != list(range(len(rows))):
        raise ValueError("colrows: rows out of order")
    return rows


def parse_bodywins(text):
    out = {}
    for ln in text.splitlines():
        m = _SLOT.match(ln)
        if not m:
            continue
        w = [[int(v) for v in g] for g in _WIN.findall(m.group(2))]
        if not w:
            raise ValueError("bodywins: no window in %r" % ln)
        out[int(m.group(1))] = w
    return out


def bake_json(colrows_text, bodywins_text, model):
    wins = parse_bodywins(bodywins_text)
    return {"version": VERSION, "model": model, "rows": parse_colrows(colrows_text),
            "wins": {str(s): wins[s] for s in sorted(wins)}}


RAW_ATTACKS = (10, 33)   # range triggers [atkp, group] / [atkp, group, n]


def raw_json(root, model):
    """the v1 JSON of obj/<model>.mdlx / .mset in the KH2 extract <root>: every collision row, every attack range (mset order)"""
    here = os.path.dirname(os.path.abspath(__file__))
    for p in (os.path.dirname(here), os.path.join(os.path.dirname(here), "sorabuild", "sounds", "mine")):
        if p not in sys.path:
            sys.path.insert(0, p)
    import kh2bin
    from gmod import kbreach
    k = kh2bin.Kh2(root)
    path = k.find("obj/%s.mdlx" % model)
    if path is None:
        raise SystemExit("bodyvol: no obj/%s.mdlx in %s" % (model, root))
    keys = ("group", "type", "shape", "bone", "x", "y", "z", "ph", "r", "h")
    rows = [dict(zip(keys, r), row=i) for i, r in enumerate(kbreach.col_rows(path))]
    if not rows:
        raise SystemExit("bodyvol: %s has no collision row" % path)
    wins = {}
    for slot, _nm, _mo, tr in kh2bin.mset(k.read("obj/%s.mset" % model)):
        if tr is None:
            continue
        w = [[a, b, p[0], p[1]] for ty, a, b, p in kh2bin.triggers(tr)[0] if ty in RAW_ATTACKS and len(p) >= 2]
        if w:
            wins[str(slot)] = w
    return {"version": VERSION, "model": model, "rows": rows, "wins": wins}


def _sorabake(exe, cmd, model):
    env = dict(os.environ)
    if model != "P_EX100":
        env["SORABAKE_MODEL"] = model
    r = subprocess.run([exe, cmd], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors="replace")
    if r.returncode:
        raise SystemExit("bodyvol: sorabake %s failed (%d): %s" % (cmd, r.returncode, r.stderr.strip()[-400:]))
    return r.stdout


def main(argv=None):
    a = sys.argv[1:] if argv is None else argv
    if len(a) == 4 and a[0] == "--raw":
        out, model = a[2], a[3]
        j = raw_json(a[1], model)
    elif len(a) in (2, 3) and a[0] != "--raw":
        exe, out = a[0], a[1]
        model = a[2] if len(a) > 2 else "P_EX100"
        j = bake_json(_sorabake(exe, "colrows", model), _sorabake(exe, "bodywins", model), model)
    else:
        raise SystemExit("usage: bodyvol.py <sorabake exe> <out.json> [model] | --raw <KH2 extract> <out.json> <model>")
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        json.dump(j, f, indent=1)
        f.write("\n")
    atk = [r for r in j["rows"] if r["type"] == 6]
    print("bodyvol: %s %d collision rows (%d attack), body windows in %d slots -> %s"
          % (model, len(j["rows"]), len(atk), len(j["wins"]), out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
