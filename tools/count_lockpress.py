# Lock / switch presses a client sent against the ones the server counted (tests/live/lockloss_mp.live). Reads two console.log:
#   python -I tools/count_lockpress.py <client console.log> <host console.log> <ply = the client's entity index> [command hold]
#   python -I tools/count_lockpress.py --locks <host console.log> [LL3 ..]     real locks / switches only, whole log or per "echo" part
# Exit 1 when the host has no "LOCK on" or no "LOCK switch" at all: nobody could lock, the run proves nothing.
# "LOCKCMD sent n=.. lock=.. sw=.." (client, kh2sora_debug_move 1) and "LOCK press ply=.. n=.. lock=.. sw=.." (host). Says how many were
# counted in their first command, how many only in a later one (main before the hold lost those), lost, and counted without a press.
import re
import sys


def presses(path, pat, ply=None):
    out = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.search(pat, line)
            if not m:
                continue
            d = {k: int(v) for k, v in m.groupdict().items()}
            if ply is not None and d["ply"] != ply:
                continue
            if d["lock"]:
                out.append((d["n"], "lock"))
            if d["sw"]:
                out.append((d["n"], "right" if d["sw"] > 0 else "left"))
    return out


def match(sent, got, hold=12):
    got, first, late, lost = list(got), 0, [], []
    for n, kind in sent:
        hit = next((g for g in got if g[1] == kind and n <= g[0] < n + hold), None)
        if hit is None:
            lost.append((n, kind))
            continue
        got.remove(hit)
        if hit[0] == n:
            first += 1
        else:
            late.append((n, kind, hit[0] - n))
    return first, late, lost, got


def real_locks(lines, part=None):
    """(LOCK on, LOCK switch) lines of the host; part = only from "ECHO <part>" to the next ECHO"""
    on = sw = 0
    here = part is None
    for line in lines:
        m = re.search(r"kh2sora: ECHO (\S+)(.*)", line)
        if m and part is not None and m[1] != "LAG":   # "echo LAG .." sets the relay inside a part
            here = m[1] == part and m[2].strip() != "end"
        if here:
            on += "kh2sora: LOCK on ent=" in line
            sw += "kh2sora: LOCK switch ent=" in line
    return on, sw


def locks_main(host, parts):
    """--locks: no press lines needed, so it also counts a build without them (main)"""
    with open(host, encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()
    bad = 0
    for p in parts or [None]:
        on, sw = real_locks(lines, p)
        print(f"{p or 'whole log'}: LOCK on {on}, LOCK switch {sw}")
        bad += p is None and not (on and sw)
    return 1 if bad else 0


def main(argv):
    if argv and argv[0] == "--locks":
        return locks_main(argv[1], argv[2:])
    sent = presses(argv[0], r"LOCKCMD sent n=(?P<n>\d+) lock=(?P<lock>\d) sw=(?P<sw>-?\d)")
    got = presses(argv[1], r"LOCK press ply=(?P<ply>\d+) n=(?P<n>\d+) lock=(?P<lock>\d) sw=(?P<sw>-?\d)", int(argv[2]))
    first, late, lost, extra = match(sent, got, int(argv[3]) if len(argv) > 3 else 12)
    print(f"sent {len(sent)}: first command {first}, a later one {len(late)}, lost {len(lost)}, counted without a press {len(extra)}")
    for name, rows in (("later", late), ("lost", lost), ("extra", extra)):
        for r in rows:
            print(" ", name, *r)
    with open(argv[1], encoding="utf-8", errors="replace") as f:
        on, sw = real_locks(f)
    print(f"LOCK on {on}, LOCK switch {sw}")
    if not (on and sw):   # presses alone prove nothing: the run of 2026-12-15 counted 342 with nobody lockable
        print("FAIL: nothing locked or switched on the host, this run proves nothing about the lock")
    return 1 if extra or not sent or not (on and sw) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
