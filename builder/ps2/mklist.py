"""DEV, LOCAL: build builder/sorabuild/kit/kh2_files_ps2.json (names, sizes, sha256 of PS2 bytes; no game bytes).

  python -I builder/ps2/mklist.py --iso <iso> --kitlist builder/sorabuild/kit/kh2_files.json
      --cmp <cmp_all.json> --used <used_files.txt> --out <json>

`files` = every `original/` row of the kit list that has a PS2 counterpart and is not a `.win32.scd`. The PS2
path is column 4 of cmp_all.json (research run: PC path, size, verdict, PS2 name, "<PS2 path with \\>:<size>"); column 3
lacks the sub-IDX folder, column 4 has it (`KH2\\obj\\..` or `000al\\msg\\jp\\..`), so column 4 is used (the
`:size` is cut, `\\` -> `/`). `sources` (the PS2 sound files) and `banks` are filled by plan Task 5:

  python -I builder/ps2/mklist.py --banks <bankmap.py output> --out builder/sorabuild/kit/kh2_files_ps2.json

A plain regenerate keeps the sources/banks already in --out (keep_banks), re-checked against the new files.
"""
import argparse
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from ps2 import iso as _iso, idximg, ident, unpack  # noqa: E402


def build(iso_path, kitlist, cmp_rows, used):
    kit = {r[0] for r in kitlist["files"]}
    rows = []
    have = set()
    for r in cmp_rows:
        pc, col4 = r[0], r[4]
        if pc not in kit:
            raise SystemExit("cmp row not in the kit list: %s" % pc)
        if not col4 or pc.endswith(".win32.scd") or "/original/" not in pc:
            continue
        ps2 = col4.rsplit(":", 1)[0].replace("\\", "/")
        pkg = pc.split("/", 1)[0]
        if unpack.pc_path(ps2, pkg) != pc:
            raise SystemExit("rename rules do not map %s -> %s" % (ps2, pc))
        rows.append((pc, ps2))
        have.add(pc)
    missing = [u for u in used if not u.endswith(".win32.scd") and u not in have]
    if missing:
        raise SystemExit("used files without a PS2 counterpart: %s" % ", ".join(missing))
    out = []
    with _iso.Iso(iso_path) as iso:
        img = idximg.Kh2Img(iso)
        for pc, ps2 in rows:
            try:
                data = img.read(ps2)
            except KeyError:
                raise SystemExit("PS2 file missing in KH2.IDX: %s" % ps2)
            out.append([pc, ps2, len(data), hashlib.sha256(data).hexdigest()])
    return out


def merge_banks(lst, bm):
    """Put bankmap.py's `sources` (rows [pc_path, ps2_path, size, sha256]) and `banks` into the list. A source row
    that `files` already holds is dropped (it must agree); returns the new list."""
    files = {r[0]: r for r in lst["files"]}
    src = []
    for r in bm["sources"]:
        if r[0] in files:
            if list(files[r[0]]) != list(r):
                raise SystemExit("source %s disagrees with its files row" % r[0])
            continue
        src.append(list(r))
    out = dict(lst)
    out["sources"] = sorted(src)
    out["banks"] = bm["banks"]
    return out


def keep_banks(doc, out_path):
    """A plain regenerate keeps the sources/banks of an existing list at out_path (re-checked by merge_banks against
    the new files), so they are never silently wiped."""
    if not os.path.isfile(out_path):
        return doc
    with open(out_path, encoding="utf-8") as f:
        old = json.load(f)
    if not old.get("sources") and not old.get("banks"):
        return doc
    doc = merge_banks(doc, {"sources": old.get("sources", []), "banks": old.get("banks", {})})
    print("kept sources %d, banks %d from %s" % (len(doc["sources"]), len(doc["banks"]), out_path))
    return doc


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--banks", help="merge bankmap.py output into --out (an existing list); no other option needed")
    ap.add_argument("--iso")
    ap.add_argument("--kitlist")
    ap.add_argument("--cmp")
    ap.add_argument("--used")
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    if a.banks:
        with open(a.out, encoding="utf-8") as f:
            lst = json.load(f)
        with open(a.banks, encoding="utf-8") as f:
            bm = json.load(f)
        lst = merge_banks(lst, bm)
        with open(a.out, "w", encoding="utf-8") as f:
            json.dump(lst, f, indent=1)
            f.write("\n")
        print("sources %d, banks %d (proven %d)" % (len(lst["sources"]), len(lst["banks"]),
                                                    sum(1 for b in lst["banks"].values() if b.get("proven"))))
        return 0
    if not (a.iso and a.kitlist and a.cmp and a.used):
        ap.error("--iso, --kitlist, --cmp and --used are needed without --banks")
    with open(a.kitlist, encoding="utf-8") as f:
        kitlist = json.load(f)
    with open(a.cmp, encoding="utf-8") as f:
        cmp_rows = json.load(f)
    with open(a.used, encoding="utf-8") as f:
        used = [x.strip() for x in f if x.strip()]
    with open(os.path.join(os.path.dirname(HERE), "costume", "kh2_costumes.json"), encoding="utf-8") as f:   # the costumes' bodies: optional on the PC, here
        kitlist["files"] += [r for r in json.load(f)["files"] if r[0].endswith(".mdlx") and "/P_EX100_" in r[0]]   # in the main list
    with open(os.path.join(os.path.dirname(HERE), "boss", "kh2_bosses.json"), encoding="utf-8") as f:   # optional on the PC, in the disc's main list
        kitlist["files"] += json.load(f)["files"]
    files = build(a.iso, kitlist, cmp_rows, used)
    doc = {
        "what": "PS2 KH2 FM files (names, sizes, sha256 of the PS2 bytes) read by sorabuild: the PS2 counterparts of "
                "kit/kh2_files.json 'original/' rows (not .win32.scd); pc_path = PC layout, ps2_path = Kh2Img form; "
                "built by builder/ps2/mklist.py, unpacked by builder/ps2/unpack.py; sources/banks filled by plan Task 5",
        "disc": ident.PINS,
        "files": files,
        "sources": [],
        "banks": {},
    }
    doc = keep_banks(doc, a.out)
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump(doc, f, indent=1)
        f.write("\n")
    nused = len([u for u in used if not u.endswith(".win32.scd")])
    print("files %d, used non-SCD %d (all covered), bytes %d" % (len(files), nused, sum(r[2] for r in files)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
