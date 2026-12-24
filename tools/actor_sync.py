"""The summon spike's gate (summon plan task 2; tests/live/summon_spike.live) read from the console logs.

  <kit python> -I tools\\actor_sync.py <host console.log> <client console.log> ... [--actors 4]

"kh2sora: ACTOR side=sv|cl ent= owner= slot= frame= pos=x,y,z t=" lines (entities/kh2sora_summon.lua): each side at the same
half seconds of server time, so a client line and the host's sv line with the same ent and t compare directly.
Plan 3 Task 7: the boss (cl_boss.lua / sv_boss.lua, kh2sora_debug_boss 1) writes the same ACTOR lines with " span=<GFR>",
his slot's loop span (0 = none), used for the wrap instead of SPAN.
"kh2sora: ACTOR cost n= ms= lua= actors=" lines: the mean frame time with that many actors drawn.
Plan 3 Task 7 fix round 1, two measurement rules (not sync defects; the reasons):
  * speed: a server line may end " v=<u/s>" (the boss's speed that tick). The client's place comes from the engine's
    snapshot interpolation, the server's from its tick: at the same mark they can sit up to one snapshot interval of
    travel apart. So the place rule is UNITS + v x SNAP (SNAP = 1/30 s, GMod's default cl_updaterate 30). Live (Roxas,
    host + 3 clients): the only pairs over 16 u were his p201 lunge (GFR 207-212), equal on the host's own client and the
    remote PC / PS2 ones, so not network. No v = the plain UNITS. 16 u is NOT loosened for a slow actor.
    Task 10 fix 2 (plan 4): v is his fastest speed over the ticks within 0.1 s of the mark (sv_boss.lua PROBE_WIN = the
    client's interpolation amount; core/actorclock.lua vwin), not the mark's own tick: at a velocity step (a slide starting
    just after the mark, or stopping just before it) the client's interpolated place was 16-32 u off while that tick's
    speed was 0, the same on all four screens (the host's own client too): engine interpolation, not network drift.
    Steady motion agrees (median 0.5 ms of travel). The allowance stays v x SNAP.
    All of this is for older logs, whose boss lines end in v=. Since the boss clock job (2026-12-21, core/bossclock.lua) both sides
    read the same KH2 frames at the mark itself and the line has no v: a boss (owner=0) must agree within BOSS_UNITS and BOSS_GFR,
    whatever his speed. A constant delay is still a PASS here by design (both lines are at the same server time): read
    "BOSS clock delay=" for that.
  * warp: "kh2sora: ACTOR warp ent= t= d=" (the server moved him by a script warp that tick). A mark within WARP_WIN s
    of a warp is not judged (counted as skipped): one side may have the old spot and the other the new one. The warp
    itself is checked by its own probe (cl_boss.lua "BOSS drawstep" lines: a snap, not a slide).
Per log: PASS = every pair within 4 GFR and 16 u (+ v x SNAP, below) in the same slot, >= 10 pairs for every actor the server logged, --actors actors at least; COST = the median frame
time with --actors drawn minus the one with none (gate: under 1 ms). The host's own cl lines count as one more screen.
Exit 0 = every log with cl lines passed (a client without the model has none: it is listed, not judged).
"""
import re
import statistics
import sys

GFR, UNITS, MS, MIN_PAIRS = 4.0, 16.0, 1.0, 10
BOSS_GFR, BOSS_UNITS = 1.0, 1.0   # a boss's line without v= (rounding of the log: 0.1 u, 0.1 GFR)
START_WIN = 0.0055   # s: a mark this close to a motion start may be on its other side on a client: the start comes over the net as a
#                      32 bit float, the lines' own t has 0.01 s, the log's 0.001 (live 2026-12-21: 2 to 5 ms)
SNAP, WARP_WIN = 1 / 30, 0.1   # s: one snapshot at cl_updaterate 30; a mark this close to a warp is not judged
SPAN = {0: 120, 161: 50, 165: 60}   # loop length in GFR (DATA P_EX330.mset: 120; 70 from 20; 80 from 20)
LINE = re.compile(r"kh2sora: ACTOR side=(sv|cl) ent=(\d+) owner=(\d+) slot=(\d+) frame=([\d.]+) "
                  r"pos=(-?[\d.]+),(-?[\d.]+),(-?[\d.]+) t=([\d.]+)")
SPANF = re.compile(r" span=([\d.]+)")
VF = re.compile(r" v=([\d.]+)")      # fix round 1: the server's speed that tick (u/s)
VTF = re.compile(r" vt=([\d.]+)")    # task 10 fix round 1 (M1): the mark's own tick speed (v = the 0.1 s window's)
WARP = re.compile(r"kh2sora: ACTOR warp ent=(\d+) t=([\d.]+)")   # plan 3 Task 7: the boss's lines carry their slot's loop span (GFR; 0 = no loop)
START = re.compile(r"kh2sora: BOSS motion slot=.* t=([\d.]+)")   # a boss's motion starts (sv_boss.lua)
COST = re.compile(r"kh2sora: ACTOR cost n=(\d+) ms=([\d.]+) lua=([\d.]+) actors=(\d+)")


def parse(lines):
    """-> ({(ent, t): (slot, frame, pos, span, v)} of the server, the same of the client, [(actors, ms)],
    {ent: [warp times]}, [motion start times])"""
    out, cost, warps, starts = {"sv": {}, "cl": {}}, [], {}, []
    for ln in lines:
        m = LINE.search(ln)
        if m:
            side, ent, owner, slot, fr, x, y, z, t = m.groups()
            sp, v, vt = SPANF.search(ln), VF.search(ln), VTF.search(ln)
            vv = float(v.group(1)) if v else 0.0
            out[side][(int(ent), t)] = (int(slot), float(fr), (float(x), float(y), float(z)),
                                        float(sp.group(1)) if sp else None, vv, float(vt.group(1)) if vt else vv,
                                        owner == "0" and not v)
        m = START.search(ln)
        if m:
            starts.append(float(m.group(1)))
        m = COST.search(ln)
        if m:
            cost.append((int(m.group(4)), float(m.group(2))))
        m = WARP.search(ln)
        if m:
            warps.setdefault(int(m.group(1)), []).append(float(m.group(2)))
    return out["sv"], out["cl"], cost, warps, starts


def score(sv, cl, actors, warps=None, starts=None):
    """worst differences of one client against the server (frame and place scaled to GFR / UNITS, so a boss at his own limits reads as
    those); place = the worst distance over its allowed distance x UNITS
    (so "max_place" reads in units at v = 0)"""
    warps, starts = warps or {}, starts or []
    pairs = {k: (sv[k], cl[k]) for k in cl if k in sv}
    r = {"n": len(pairs), "slot": 0, "frame": 0.0, "place": 0.0, "skipped": 0, "raw": 0.0, "window_only": 0, "starts": 0}
    count = {}
    for (ent, t), (a, b) in pairs.items():
        if any(abs(float(t) - w) < WARP_WIN for w in warps.get(ent, ())):
            r["skipped"] += 1
            continue
        count[ent] = count.get(ent, 0) + 1
        d = abs(a[1] - b[1])
        span = a[3] if a[3] else SPAN.get(a[0], 1e9)
        gfr, units = (BOSS_GFR, BOSS_UNITS) if a[6] else (GFR, UNITS)
        if (a[0] != b[0] or min(d, abs(span - d)) > gfr) and any(abs(float(t) - s) <= START_WIN for s in starts):   # (the same motion again, too)
            r["starts"] += 1
            continue
        if a[0] != b[0]:
            r["slot"] += 1
            continue
        r["frame"] = max(r["frame"], min(d, abs(span - d)) * GFR / gfr)
        dist = sum((p - q) ** 2 for p, q in zip(a[2], b[2])) ** 0.5
        r["raw"] = max(r["raw"], dist)
        r["place"] = max(r["place"], dist * UNITS / (units + a[4] * SNAP))
        if not a[6] and UNITS + a[5] * SNAP < dist <= UNITS + a[4] * SNAP:   # M1: passed only thanks to the window's speed
            r["window_only"] += 1
    r["actors"] = sum(1 for n in count.values() if n >= MIN_PAIRS)
    had = {}
    for ent, _ in sv:
        had[ent] = had.get(ent, 0) + 1
    r["missing"] = sum(1 for e, n in had.items() if n >= MIN_PAIRS + 2 and count.get(e, 0) < MIN_PAIRS)
    r["ok"] = r["actors"] >= actors and r["missing"] == 0 and r["slot"] == 0 and r["frame"] <= GFR and r["place"] <= UNITS
    return r


def loss(cost, actors):
    """median frame ms with `actors` drawn minus the median with none; None without both"""
    a, b = [ms for n, ms in cost if n == actors], [ms for n, ms in cost if n == 0]
    return statistics.median(a) - statistics.median(b) if a and b else None


def main(argv):
    actors = 4
    if "--actors" in argv:
        i = argv.index("--actors")
        actors = int(argv[i + 1])
        del argv[i:i + 2]
    logs = []
    for p in argv:
        with open(p, encoding="utf-8", errors="replace") as f:
            logs.append((p, parse(f)))
    if not logs:
        raise SystemExit(__doc__)
    sv, warps, starts, bad, judged = logs[0][1][0], logs[0][1][3], logs[0][1][4], 0, 0
    print(f"server: {len(sv)} lines, {len({e for e, _ in sv})} entities")
    for p, (_, cl, cost, _, _) in logs:
        if not cl:
            print(f"----  {p}: no cl lines (the client without the model?)")
            continue
        judged += 1
        r, ms = score(sv, cl, actors, warps, starts), loss(cost, actors)
        bad += not r["ok"]
        print(f"{'PASS' if r['ok'] else 'FAIL'}  {p}: pairs={r['n']} actors={r['actors']} missing={r['missing']} slot_mismatch={r['slot']} "
              f"max_frame={r['frame']:.1f} GFR max_place={r['place']:.1f} u (speed-scaled; raw {r['raw']:.1f} u) "
              f"warp_skipped={r['skipped']} start_skipped={r['starts']} window_only={r['window_only']}")
        print(f"COST  {p}: " + ("no data" if ms is None else f"{ms:+.2f} ms with {actors} actors ({'under' if ms < MS else 'OVER'} {MS:g} ms)"))
    return 1 if bad or not judged else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
