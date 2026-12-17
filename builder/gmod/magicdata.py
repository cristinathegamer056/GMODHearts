"""KH2 magic for the Lua side (magic task 4): the bake's params -> lua/kh2sora/gen/magic.lua (KH2-derived, git-ignored).

  return { v = 1,
    spells = { fire = { kind (magc Id), cost (cmd Cost; 255 = all the MP), cmd = {Lv1, Lv2, Lv3}, ground, finish?, air (KH2 motion
               ids: m056 ..), voice, voice_fin?, voice_self? (00battle vtbl rows) }, blizzard, thunder, cure, magnet, reflect },
    magi = { [level x 2 - 2 (+ 1 finisher)] = { 31 numbers } },        03system pref/magi group 0 (no form), field order = M4
    atkp = { [id] = { { sub, sw, stat, element, + gen/combat.lua's atkp fields }, ... } },      EVERY row of the id, KH2 order:
             sub high byte = the magi index, low byte = the hits already landed (core/rehit.lua); sw 1 / 2 = the even / odd one
    motions = { m056 = { len, cast, recast = {from, to, id}?, turn_target = {from, to, deg}? } } }   GFR, inclusive
  + forms = { [2 | 4 | 5] = { magi = { [10 / 20 / 30 + the index] = record }, motions = { m056 = { .., casts = {GFR, ..}?, tip = { [cast GFR] =
            {left, up, ahead} }?, tipl (the left Keyblade)? } } } }      the forms that cast (formmagic), each only when whole; Master's finisher has no
            record: the script plays the normal one (DATA .mag MAGIC_START)
Sources: params/magc.json (World 0), cmd.json, atkp.json, magi.json (builder/magibake.py: pref/magi + the P_EX100.mset triggers).
cast = frame trigger 17; turn_target = range 22 (turn to the spell's target); recast = range 35 WITH THE MOTION'S OWN ID: it opens
the combo window (as range 11) only while that motion id plays (EXE case 0x23 compares it with the playing id, set by
EXE), because two motions share one clip: A364 is Thunder (62: window from 42) and Cure (65: none), A362 is Fire and
Reflect. Any press may use the window, not only the same spell. The other windows of a cast motion (range 11 / 50 / 3 / 28, the
command lock) are its gen/combat.lua row, as every motion's.
A bake without params/magi.json (made before magic task 2, or magibake.py failed): no gen/magic.lua, magic stays off in game.
A bad magic file never stops the converter (review I1): one WARNING, no gen/magic.lua. A spell is kept only when it is whole:
its cost, every motion with a length and a cast frame, the magi records of its 3 levels (and of their finishers) and an atkp
row (low byte 0) for each of those (Reflect's finisher: the level's normal rows); else it is dropped with one WARNING and the other spells stay.
"""
import json
import os

from . import combatdata, forms as formdefs, skrp

SPELLS = (("fire", 0), ("blizzard", 1), ("thunder", 2), ("cure", 3),   # magc Id; stage 1 (design decision 1 A)
          ("magnet", 4), ("reflect", 5))                                   # stage 2
ATKP_IDS = (248, 249, 250, 251, 502, 708, 658, 573, 574, 576, 578, 667, 668, 669, 976)   # DATA BDX of the .mag scripts (magic research 4.1 - 4.4)
SPELL_ATKP = {"fire": (502,), "blizzard": (248,), "thunder": (249, 250, 251), "cure": (708,),
              "magnet": (658,), "reflect": (573, 574, 576, 578, 667, 668, 669)}
NO_FIN_ROWS = ("reflect",)   # its finisher hits with the level's normal rows (DATA reflect script: SubId index rounded down to even)
CAST_0 = ("reflect",)        # cast frame 0 is right for these (DATA P_EX100.mset trigger 17 of m071 / m072 / m073)
LEVELS, FIELDS = 3, 31
BAD = (ValueError, KeyError, TypeError, IndexError, AttributeError, OSError)   # what a damaged JSON file raises here (JSONDecodeError = ValueError)
NONE = (65535, -1, 0)
R_RECAST, R_TURN_TARGET = 35, 22
CASTERS = {2: "wisdom", 4: "master", 5: "final"}   # form id -> forms.FORMS key (DATA 03system cmd 2 DisableForm)
GROUP = {2: 10, 4: 20, 5: 30}                      # EXE
ONE_ROW = (4,)                                    # Master: the finisher = the normal row
CAST_0_FORM = (2, 5)                              # cast frame 0 is right on any spell of these (DATA their msets)
TIPS = (59, 60, 61, 68, 70)                       # the cast motions whose spell starts at a Keyblade (Blizzard, Magnet)
FILES = ("magc", "cmd", "atkp", "magi")


def _rows(d, name):
    with open(os.path.join(d, name + ".json"), encoding="utf-8") as f:
        t = json.load(f)
    return [dict(zip(t["cols"], r)) for r in t["rows"]]


def spell_row(magc, cost, kind):
    """one spell's magc rows (World 0, by level) -> the gen row, None when it has none"""
    rows = sorted((r for r in magc if r["Id"] == kind and r["World"] == 0), key=lambda r: r["Level"])
    if not rows:
        return None
    r = rows[0]
    out = {"kind": kind, "cost": cost.get(r["Command"]), "cmd": [x["Command"] for x in rows], "ground": r["GroundMotion"],
           "air": r["AirMotion"], "voice": r["Voice"]}
    for key, col in (("finish", "FinishMotion"), ("voice_fin", "VoiceFinisher"), ("voice_self", "VoiceSelf")):
        if r[col] not in NONE:
            out[key] = r[col]
    return out


def motion_row(mid, m):
    out = {"len": m["len"]}
    if "cast" in m:
        out["cast"] = m["cast"]
    if "casts" in m:
        out["casts"] = m["casts"]
    for rid, a, b, *p in m["ranges"]:
        b = m["len"] if b < 0 else b
        if rid == R_RECAST and p[:1] == [mid]:
            out["recast"] = [a, b, mid]
        elif rid == R_TURN_TARGET:
            out["turn_target"] = [a, b, p[0]]
    return out


def missing(name, row, motions, magi, atkp, form=0):
    """why a spell cannot work in game (the first thing it lacks), None = it is whole"""
    if not isinstance(row["cost"], int) or row["cost"] <= 0:
        return "no cost"
    for k in ("ground", "finish", "air"):
        if k not in row:
            continue
        m = motions.get(combatdata.motion_name(row[k])) if row[k] not in NONE else None
        if m is None:
            return f"no {k} motion"
        if not m["len"] > 0 or not (0 if name in CAST_0 or form in CAST_0_FORM else 1) <= m.get("cast", -1) < m["len"]:
            return f"{k} motion {row[k]} has no cast frame"
    for i in [GROUP.get(form, 0) + lv * 2 + fin for lv in range(LEVELS) for fin in ((0, 1) if "finish" in row and form not in ONE_ROW else (0,))]:
        if len(magi.get(i, ())) != FIELDS:
            return f"no magi record {i}"
        for a in SPELL_ATKP[name] if i % 2 == 0 or name not in NO_FIN_ROWS else ():
            if not any(r["sub"] == i * 256 for r in atkp.get(a, ())):
                return f"no atkp {a} row for record {i}"
    return None


def tips(bake, name, motions):
    """motion["tip"] / ["tipl"] = {cast GFR: [left, up, ahead]}: where the form's right / left Keyblade ends at the shot (KH cm from his
    root; combatdata.shot_tips' point). No pose file: none"""
    f = formdefs.FORMS[name]
    path = os.path.join(bake, "out", f["pose"])
    if not os.path.isfile(path):
        return
    pose = skrp.Pose(path)
    for i in TIPS:
        m = motions.get(combatdata.motion_name(i))
        if m is None or i * 4 not in pose.dir:
            continue
        fr = pose.slot(i * 4)
        for key, hand in (("tip", "r"), ("tipl", "l")):
            if hand == "l" and "l" not in f.get("chains", ("r", "l")):
                continue
            first = formdefs.CHAINS[hand]["first"]
            m[key] = {g: [round(float(v), 3) for v in (fr[min(g, len(fr) - 1)][first + combatdata.KB_BONE] @ (-combatdata.TIP_CM, 0.0, 0.0, 1.0))[:3]]
                      for g in m.get("casts") or [m["cast"]]}


def form_tables(bake, magi, spells, atkp, log):
    out = {}
    for fid, name in CASTERS.items():
        src = magi.get("forms", {}).get(str(fid))
        if not src:
            continue
        g = GROUP[fid]
        mots = {combatdata.motion_name(int(i)): motion_row(int(i), m) for i, m in src.items()}
        recs = {g + i: [float(x) for x in r] for i, r in enumerate(magi["groups"].get(str(g), [])) if r}
        why = next((f"{s}: {w}" for s in spells for w in [missing(s, spells[s], mots, recs, atkp, fid)] if w), None)
        if why:
            log(f"WARNING magic: {name} casts nothing: {why}")
            continue
        ids = {combatdata.motion_name(r[k]) for r in spells.values() for k in ("ground", "finish", "air") if k in r}
        mots = {n: m for n, m in sorted(mots.items()) if n in ids}
        tips(bake, name, mots)
        out[fid] = {"magi": recs, "motions": mots}
    return out


def build_magic(bake, log=lambda s: None):
    """-> the gen/magic.lua table, None when the bake lacks one of FILES or no spell is whole. Raises BAD on a damaged file."""
    p = os.path.join(bake, "params")
    if not all(os.path.isfile(os.path.join(p, n + ".json")) for n in FILES):
        return None
    magc = _rows(p, "magc")
    cost = {r["Id"]: r["Cost"] for r in _rows(p, "cmd")}
    with open(os.path.join(p, "magi.json"), encoding="utf-8") as f:
        magi = json.load(f)
    spells = {}
    for name, kind in SPELLS:
        row = spell_row(magc, cost, kind)
        if row:
            spells[name] = row
    all_ids = {r[k] for r in spells.values() for k in ("ground", "finish", "air") if k in r}
    motions = {combatdata.motion_name(i): motion_row(i, magi["motions"][str(i)]) for i in all_ids if str(i) in magi["motions"]}
    atkp = {}
    for r in _rows(p, "atkp"):
        if r["Id"] in ATKP_IDS:
            atkp.setdefault(r["Id"], []).append(dict(combatdata._atkp_row(r), sub=r["SubId"], sw=r["Switch"], stat=r["CriticalAdjust"],
                                                     element=r["Element"]))
    recs = {i: [float(x) for x in r] for i, r in enumerate(magi["groups"]["0"]) if r}
    for name in list(spells):
        why = missing(name, spells[name], motions, recs, atkp)
        if why:
            log(f"WARNING magic: {name} left out: {why}")
            del spells[name]
    if not spells:
        return None
    ids = {combatdata.motion_name(r[k]) for r in spells.values() for k in ("ground", "finish", "air") if k in r}
    out = {"v": 1, "spells": spells, "magi": recs, "atkp": atkp, "motions": {n: m for n, m in sorted(motions.items()) if n in ids}}
    casters = form_tables(bake, magi, spells, atkp, log)
    if casters:
        out["forms"] = casters
    return out


def write(bake, gen, log=print):
    path = os.path.join(gen, "magic.lua")
    have = all(os.path.isfile(os.path.join(bake, "params", n + ".json")) for n in FILES)
    try:
        t = build_magic(bake, log)
    except BAD as e:
        log(f"WARNING magic: the bake's magic data is damaged ({type(e).__name__}: {e}); run Build-KH2 again: no gen/magic.lua, no spells")
        t = None
    else:
        if t is None:
            log("WARNING magic: no whole spell in the bake: no gen/magic.lua" if have else
                "MAGIC gen: no params/magi.json in the bake (made before magic task 2; run Build-KH2): no gen/magic.lua")
    if t is None:
        if os.path.isfile(path):
            os.remove(path)
        return None
    combatdata.write_lua(t, path, "KH2 magic: spells, magi[index] (group 0), atkp[id] rows with sub / sw, motions (builder/gmod/magicdata.py)")
    log(f"kh2sora: MAGIC gen spells={len(t['spells'])} motions={len(t['motions'])} magi={len(t['magi'])} forms={sorted(t.get('forms', {}))}")
    return t
