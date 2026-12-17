"""Compare a PC sound recipe with a PS2 one (PS2 plan Task 7, dev tool; LOCAL, nothing pinned in git).

  cmprecipe.py <pc sounds_recipe.json> <ps2 sounds_recipe.json> --list builder/sorabuild/kit/kh2_files_ps2.json

Checks, one line each:
  - actors, system, motions: equal.
  - effects: equal, except PC rows that the PS2 recipe leaves out because every sound they name is in an unproven
    bank (Task 6: the 13 lim_trinity rows on se409); those rows are listed, not a failure.
  - sounds: the key sets are equal except keys of unproven banks, which are listed. Values are not compared (codec,
    rate, file source differ by design).
  - hud.font_widths: reported SAME or DIFF; a DIFF is expected (project decision: the PS2 fontinfo, GMod does not use it)
    and is not a failure. hud.icon_widths is left out on PS2 (needs the PC exe).
A bank is unproven when kh2_files_ps2.json `banks` says proven false or does not name it.
Exit 0 all checks pass, 1 otherwise, 2 bad input.
"""
import argparse
import json
import sys

SAME_SECTIONS = ("actors", "system", "motions")


def bank_of(key):
    return key.split("#", 1)[0]


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def compare(pc, ps2, banks, out):
    """out(line) for every line; returns True when everything passes"""
    proven = {k for k, v in banks.items() if v.get("proven")}

    def unproven(key):
        return bank_of(key) not in proven

    ok = True
    for s in SAME_SECTIONS:
        a, b = pc.get(s), ps2.get(s)
        if a is not None and a == b:
            out("%s: SAME (%d)" % (s, len(a)))
            continue
        ok = False
        if not isinstance(a, dict) or not isinstance(b, dict):
            out("%s: DIFF (missing on %s)" % (s, "PC" if a is None else "PS2" if b is None else "a side: not an object"))
            continue
        keys = sorted(set(a) | set(b))
        bad = [k for k in keys if a.get(k) != b.get(k)]
        out("%s: DIFF (%d of %d entries): %s" % (s, len(bad), len(keys), ", ".join(bad[:20]) + (" ..." if len(bad) > 20 else "")))

    # effects
    a, b = pc.get("effects"), ps2.get("effects")
    if not isinstance(a, dict) or not isinstance(b, dict):
        ok = False
        out("effects: DIFF (missing on %s)" % ("PC" if not isinstance(a, dict) else "PS2"))
    else:
        left = [k for k in a if k not in b and a[k].get("sounds") and all(unproven(x) for x in a[k]["sounds"])]
        bad = [k for k in sorted(set(a) | set(b)) if k not in left and a.get(k) != b.get(k)]
        if bad:
            ok = False
            out("effects: DIFF (%d rows): %s" % (len(bad), ", ".join(bad[:20]) + (" ..." if len(bad) > 20 else "")))
        else:
            out("effects: SAME (%d PS2 rows, %d PC rows)" % (len(b), len(a)))
        if left:
            out("effects: %d row(s) of unproven banks left out (listed, expected):" % len(left))
            for k in left:
                out("  %s -> %s" % (k, " ".join(a[k]["sounds"])))

    # sounds: key sets
    a, b = pc.get("sounds"), ps2.get("sounds")
    if not isinstance(a, dict) or not isinstance(b, dict):
        ok = False
        out("sounds: DIFF (missing on %s)" % ("PC" if not isinstance(a, dict) else "PS2"))
    else:
        only_pc = [k for k in a if k not in b]
        only_ps2 = [k for k in b if k not in a]
        listed = [k for k in only_pc if unproven(k)]
        bad = [k for k in only_pc if not unproven(k)] + only_ps2
        if bad:
            ok = False
            out("sounds: DIFF keys (%d): %s" % (len(bad), ", ".join(
                ("PC only " if k in a else "PS2 only ") + k for k in bad[:20]) + (" ..." if len(bad) > 20 else "")))
        elif listed:
            out("sounds: SAME keys except %d of unproven banks (%d PS2 keys, %d PC keys):" % (len(listed), len(b), len(a)))
        else:
            out("sounds: SAME keys (%d)" % len(b))
        if listed and bad:
            out("sounds: %d keys of unproven banks (listed, expected):" % len(listed))
        for k in listed:
            out("  %s (bank %s %s)" % (k, bank_of(k), "unproven" if bank_of(k) in banks else "unmapped"))

    # hud (project decision: reported, never a failure)
    ha, hb = pc.get("hud") or {}, ps2.get("hud") or {}
    if ha.get("font_widths") == hb.get("font_widths"):
        out("hud.font_widths: SAME")
    else:
        fa, fb = ha.get("font_widths") or [], hb.get("font_widths") or []
        n = sum(1 for x, y in zip(fa, fb) if x != y) + abs(len(fa) - len(fb))
        out("hud.font_widths: DIFF (expected: PS2 fontinfo; GMod does not use it): %d of %d widths differ"
            % (n, max(len(fa), len(fb))))
    if hb.get("icon_widths") == [] and ha.get("icon_widths"):
        out("hud.icon_widths: left out on PS2 (expected: needs the PC exe; GMod does not use it)")
    return ok


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("pc")
    ap.add_argument("ps2")
    ap.add_argument("--list", required=True, help="builder/sorabuild/kit/kh2_files_ps2.json")
    a = ap.parse_args(argv)
    try:
        pc, ps2, lst = load(a.pc), load(a.ps2), load(a.list)
    except (OSError, ValueError) as e:
        print("cmprecipe: %s" % e)
        return 2
    ok = compare(pc, ps2, lst.get("banks", {}), print)
    print("cmprecipe: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
