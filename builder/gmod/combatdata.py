"""Combat tables for the Lua cores (phase 3 Task 1): lua/kh2sora/gen/combat.lua + gen/blade.lua (gitignored: KH2-derived).

Sources, all in the KH2 bake (nothing is read from the KH2 install here):
  ptya    params/body_sora.json "ptya"      00battle.bin ptya, base Sora (pointer 1), 37 entries in table order (DATA)
  atkp    params/atkp.json                  00battle.bin atkp, SubId 0, first row of an Id (the bake's own rule: sorabake
                                            HitBake takes GroupBy(Id).First()); every SubId row of the Id in `subs`
                                            (aircombo2 task 3: the KH2 repeat hits, DATA 00battle atkp SubId / Interval)
  motion  out/sora_motion.bin (SKRM v1)     per-frame range bits + frame triggers; the turn_lock degrees (range 28's
                                            param, not in the bits) from params/body_sora.json "turn_lock" (DATA)
  blade   out/sora_hits.bin (SKRH v1)       W_EX010.mset attack windows + grip/tip segment per GFR (format: kh2hitfx.hpp)
Ref = Dusklight Hearts docs\\KH2 notes sections 7, 28.4, 28.5, 29.
"""
import json
import math
import os
import re
import struct

import numpy as np

SKRM_MAGIC = 0x4D524B53   # "SKRM"
SKRH_MAGIC = 0x48524B53   # "SKRH"
SORA_ACTOR = "0"          # kh2_sounds.kh.json actors.0 = Sora (his weapon W_EX010 = actors.0.slots[*].trails)
# sora_motion.bin range bits (sorabake RangeBit): range id -> bit
BIT_GROUNDED, BIT_AIR, BIT_BLEND_IDLE = 0, 1, 2          # ranges 0 / 1 / 2: "free" (jump, Square, a new combo allowed)
BIT_NO_GRAVITY = 3                                        # range 3 NO_GRAVITY (aircombo2 task 3; EXE range test)
BIT_ALLOW_COMBO = 11                                      # range 11
BIT_ALLOW_RC = 14                                         # range 14 ALLOW_RC (a Revert is taken in it: D-MF-14)
BIT_NO_HIT = 27                                           # range 27 NO_HIT (abilities_b task 3)
BIT_TURN_LOCK = 28                                        # range 28 (turn to lock, deg per window from turn_lock)
BIT_NO_FALL = 29                                          # range 29 (no walk-off)
BIT_MOVE = 17                                             # range 41: moves while attacking (wisdom task 3; EXE)
BIT_KEEP = 18                                             # range 42: keeps momentum, prty Accel / Brake (EXE)
BIT_ALLOW_FINISHER = 21                                   # range 50 (bit 21)
FT_DISABLE_COMMAND = 16                                   # frame trigger 16: DISABLE_COMMAND_TIME, p1 = frames
FT_TURN_TO_LOCK = 21                                      # frame trigger 21: TURN_TO_LOCK, p1 = degrees (360 = at once); A332 @ frame 0
FT_EFFECT = 1                                             # frame trigger 1: a body effect element, p1 = its id
SHOT_EL = (25, 43)                                        # Wisdom's bullets: the elements 25..43 (DATA P_EX100_MAGF.mset / .a.us)
SHOT_ATKP = 859                                           # DATA 00battle atkp: the bullets' rows, SubId 0 / 768 / 1280
KB_BONE = 2                                               # the Keyblade chain's blade bone (its attack spheres lie on its -x axis)
TIP_CM = 78.1                                             # the blade's end on that axis (EXE: core/params.lua trailOuter)
FREE_MASK = (1 << BIT_GROUNDED) | (1 << BIT_AIR) | (1 << BIT_BLEND_IDLE)

PTYA_KEYS = {"id": "id", "type": "type", "sub": "sub", "offset": "combo_offset", "flag": "flag", "motion": "motion",
             "jump": "jump", "jmax": "jump_max", "jmin": "jump_min", "smin": "speed_min", "smax": "speed_max",
             "near": "near_", "far": "far_", "low": "low", "high": "high", "inmin": "inner_min", "inmax": "inner_max",
             "distadj": "dist_adjust", "next": "next", "ability": "ability", "score": "score"}


def read_ptya(path):
    """params/body_sora.json -> {idx: {...}} idx = 0-based table order (KH2 picks the first eligible); slot = motion * 4"""
    with open(path, encoding="utf-8") as f:
        t = json.load(f)["ptya"]
    cols = t["cols"]
    out = {}
    for i, row in enumerate(t["rows"]):
        r = dict(zip(cols, row))
        e = {k: r[v] for k, v in PTYA_KEYS.items()}
        e["slot"] = r["motion"] * 4
        out[i] = e
    return out


BOOST_ELEMENTS = (1, 2, 3)   # atkp Element: fire, blizzard, thunder (DATA 00battle atkp; EXE)


def _atkp_row(r):
    el = {"element": r["Element"]} if r.get("Element") in BOOST_ELEMENTS else {}   # magic 2 task 7: only what a Boost can touch
    e = {**el, "power": r["Power"], "react": r["EnemyReaction"], "ks1": r["KnockbackStrength1"],
            "ks2": r["KnockbackStrength2"], "flags": r["Flags"], "type": r["Type"],
            "effect": r["EffectOnHit"], "sound": r["ReflectHitSound"], "interval": r["Interval"],
            "drive": r["DriveDrain"],   # drive task 2: Drive gauge points per hit dealt (DATA 00battle atkp DriveDrain)
            # support_a task 2: byte +0x2E (baked as Kind), the Boost gate bits (EXE): 1 = Combo Boost (ground
            # finishers), 2 = Air Combo Boost (air finishers), 4 = Reaction Boost
            "boost": r.get("Kind", 0)}
    if r.get("Element"):   # task 10 fix round 1 (I1): the raw Element (any, not only a Boost's) for a boss's resistance bytes
        e["res_el"] = r["Element"]   # (his sheet +0x1A8 + Element, EXE; sv_boss.lua takeHit)
    if r.get("RevengeDamage"):   # plan 2 Task 7: byte 0x2A, what one hit adds to a boss's karma meter (EXE)
        e["revenge"] = r["RevengeDamage"]
    if "RefactSelf" in r:   # repel work: what happens to each side when two attacks meet (EXE)
        e["refself"], e["refother"] = r["RefactSelf"], r["RefactOther"]
    if r["EnemyReaction"] == 5:   # a catch: OpenKH's "Unknown" field = the sideways whirl, cm per GFR (EXE +0xd04)
        e["swirl"] = r["Unknown"]
    return e


def read_atkp(path):
    """params/atkp.json -> {id: {power, react, ks1, ks2, flags, type, effect, sound, interval, drive, boost, subs}}: the top-level
    fields are SubId 0's (first row of an Id: every current reader unchanged); subs = every SubId row of that Id as
    the same 11 fields, in SubId order (first row of each SubId; aircombo2 task 3)"""
    with open(path, encoding="utf-8") as f:
        t = json.load(f)
    cols = t["cols"]
    out, subs = {}, {}
    for row in t["rows"]:
        r = dict(zip(cols, row))
        by = subs.setdefault(r["Id"], {})
        if r["SubId"] not in by:
            by[r["SubId"]] = _atkp_row(r)
        if r["SubId"] != 0 or r["Id"] in out:
            continue
        out[r["Id"]] = _atkp_row(r)
    for i, e in out.items():
        e["subs"] = [subs[i][k] for k in sorted(subs[i])]
    return out


def add_stats(atkp, path):
    """limit task 4: atkp[id].stat = 1 for the rows whose damage uses the Magic stat (DATA 00battle atkp CriticalAdjust 1, SubId 0);
    the other rows get no field (core/strike.lua: none = Strength); subs[n] (the repeat hits, core/rehit.lua) by their own row.
    The same for drain = HpDrain, the KH2 HP the attacker gets for a hit (EXE; none = 0)"""
    with open(path, encoding="utf-8") as f:
        t = json.load(f)
    crit = {}
    for row in t["rows"]:
        r = dict(zip(t["cols"], row))
        if r["Id"] in atkp:
            crit.setdefault(r["Id"], {}).setdefault(r["SubId"], (r["CriticalAdjust"], r.get("HpDrain", 0)))
    for i, by in crit.items():
        rows = [(atkp[i], by.get(0, (0, 0)))] + [(e, by[k]) for e, k in zip(atkp[i].get("subs", ()), sorted(by))]
        for e, (stat, drain) in rows:
            if stat == 1:
                e["stat"] = 1
            if drain:
                e["drain"] = drain


def read_turn_lock(path):
    with open(path, encoding="utf-8") as f:
        t = json.load(f)["turn_lock"]
    return [dict(zip(t["cols"], r)) for r in t["rows"]]


def skrm_slots(path):
    """sora_motion.bin -> {slot: {"frames", "loop", "bits": [u32 per frame], "ft": [(frame, id, p1, p2)]}}
    (loop = the header's loop GFR, from FrameReturn; drive task 2 gen/forms.lua)"""
    with open(path, "rb") as f:
        b = f.read()
    magic, ver, n, _ = struct.unpack_from("<4I", b, 0)
    if magic != SKRM_MAGIC or ver != 1:
        raise ValueError(f"{path}: not an SKRM v1 file")
    out = {}
    for i in range(n):
        slot, frames, loop, _flags, _off_root, off_bits, off_ft, n_ft, _start = struct.unpack_from("<4H3IHH", b, 16 + 24 * i)
        bits = list(struct.unpack_from(f"<{frames}I", b, off_bits))
        ft = []
        for j in range(n_ft):   # u16 frame, u8 id, u8 nparam, i16 p1, i16 p2
            fr, tid, _np, p1, p2 = struct.unpack_from("<HBBhh", b, off_ft + 8 * j)
            ft.append((fr, tid, p1, p2))
        out[slot] = {"frames": frames, "loop": loop, "bits": bits, "ft": ft}
    return out


def runs(bits, bit):
    """inclusive [a, b] frame runs where `bit` is set"""
    out, a = [], None
    for f, v in enumerate(bits):
        on = bool(v >> bit & 1)
        if on and a is None:
            a = f
        if not on and a is not None:
            out.append((a, f - 1))
            a = None
    if a is not None:
        out.append((a, len(bits) - 1))
    return out


def ranges(skrm, slot, turn_lock, shots=False, own=False):
    """one motion's table: {frames, free_from?, combo_from?, rc?, fin?, turn = {{a, b, deg}}, nofall?, nograv?, nohit?, cmdlock?} (Ref 29).
    free_from = first frame with range 0 / 1 / 2 set; combo_from = range 11; combo = every run of it, only when there are two or more; rc = range 14 (every run); fin = range 50; nofall = range 29 (first run);
    nograv = range 3 NO_GRAVITY (first run, raw as fin; aircombo2 task 3); nohit = range 27 NO_HIT (every run, raw as fin;
    abilities_b task 3);
    turn = range 28 runs with the degrees of the turn_lock row of that slot and start; cmdlock = frame trigger 16 p1;
    snap = frame trigger 21 p1 at frame 0 (A332: 360; aircombo1 task 3);
    lockturn = [(frame, p1)] every frame trigger 21 with frame > 0, file order (A314: [(28, 30)]; abilities_a task 3)
    shots=True (wisdom task 3, a form that shoots only): shots = [(frame, element)]: frame triggers 1 with p1 in SHOT_EL, file order.
    own=True (formroot; a form's table): move = range 41, keep = range 42 (first runs); fins = every range 50 run, only when there are two or more;
    turnx = the turn_lock rows of the slot as they are, only when range-28 rows that touch were merged in `turn` (Valor's A302:
    6 deg, then 15). New keys beside the old ones: kh2sora_feature_formroot 0 reads the old ones"""
    m = skrm[slot]
    bits = m["bits"]
    out = {"frames": m["frames"]}
    free = [f for f, v in enumerate(bits) if v & FREE_MASK]
    if free:
        out["free_from"] = free[0]
    r = runs(bits, BIT_ALLOW_COMBO)
    if r:
        out["combo_from"] = r[0][0]
        if len(r) > 1 and not own:   # abilities_c: A321's two windows (the only base motion with two). Anti's swings have several
            out["combo"] = r         # too: its table stays as it was (our notes)
    r = runs(bits, BIT_ALLOW_RC)
    if r:
        out["rc"] = r
    r = runs(bits, BIT_ALLOW_FINISHER)
    if r:
        out["fin"] = r[0]
    r = runs(bits, BIT_NO_FALL)
    if r:
        out["nofall"] = r[0]
    r = runs(bits, BIT_NO_GRAVITY)
    if r:
        out["nograv"] = r[0]
    r = runs(bits, BIT_NO_HIT)
    if r:
        out["nohit"] = r
    turns = []
    for a, b in runs(bits, BIT_TURN_LOCK):
        rows = [t for t in turn_lock if t["slot"] == slot and t["start"] == a]
        if not rows:
            raise ValueError(f"slot {slot}: turn window {a}-{b} has no turn_lock row")
        turns.append((a, b, rows[0]["deg"]))
    if turns:
        out["turn"] = turns
    for fr, tid, p1, _p2 in m["ft"]:
        if tid == FT_DISABLE_COMMAND:
            out["cmdlock"] = p1
        elif tid == FT_TURN_TO_LOCK and fr == 0:
            out["snap"] = p1
        elif tid == FT_TURN_TO_LOCK:
            out.setdefault("lockturn", []).append((fr, p1))   # abilities_a task 3: A314 (28, 30)
    if own or shots:
        r = runs(bits, BIT_MOVE)
        if r:
            out["move"] = r[0]
        r = runs(bits, BIT_KEEP)
        if r:
            out["keep"] = r[0]
        r = runs(bits, BIT_ALLOW_FINISHER)
        if len(r) > 1:
            out["fins"] = r
        x = [(t["start"], t["end"], t["deg"]) for t in turn_lock if t["slot"] == slot]
        if len(x) > len(turns):
            out["turnx"] = x
    if shots:
        s = [(fr, p1) for fr, tid, p1, _p2 in m["ft"] if tid == FT_EFFECT and SHOT_EL[0] <= p1 <= SHOT_EL[1]]
        if s:
            out["shots"] = s
    return out


def shot_tips(pose, slots, motion, first=228):
    """motion[name]["tip"] = {gfr: [x, y, z]} for every shot frame: the blade tip in Sora's frame (KH cm, +x left, +y up, +z
    forward), where a bullet starts. Tip = chain bone KB_BONE (the Keyblade chain starts at bone `first`), TIP_CM along its -x. GUESS:
    KH2's own start point is not traced (the recording names the attach word 0x4003, read as the tip). Bones 3..11 = the keychain."""
    for n, m in motion.items():
        if "shots" not in m:
            continue
        fr = pose.slot(slots[n])
        m["tip"] = {g: [round(float(v), 3) for v in (fr[min(g, len(fr) - 1)][first + KB_BONE] @ (-TIP_CM, 0.0, 0.0, 1.0))[:3]]
                    for g, _el in m["shots"]}


def read_shot_rows(path, aid=SHOT_ATKP):
    """params/atkp.json -> {SubId: {the _atkp_row fields, atkp = the Id, stat = CriticalAdjust (1 = the Magic stat, not Strength)}}"""
    with open(path, encoding="utf-8") as f:
        t = json.load(f)
    out = {}
    for row in t["rows"]:
        r = dict(zip(t["cols"], row))
        if r["Id"] == aid and r["SubId"] not in out:
            out[r["SubId"]] = dict(_atkp_row(r), atkp=aid, stat=r["CriticalAdjust"])
    return out


# Trinity Limit alone (plan 2026-12-29-trinity.md T3): the one motion of limit/fm/trinity_zz.bar, its motion set's entry 252, the Keyblade's half "0011"
# (DATA). It is no motion of P_EX100.mset / W_EX010.mset, so what those tables read of his own files comes from here
TRINITY, TRINITY_FILE, TRINITY_ENTRY, TRINITY_BLADE = "a870", "limit/fm/trinity_zz.bar", 252, "0011"
TRINITY_ACTOR, TRINITY_ROW = "40", "trinity_zz.252"   # its sound and trail row (builder/sorabuild/sounds/mine/mine_actors.py LIMIT_BARS)
TRINITY_MOTIONS = (TRINITY,)


def motion_rows(recipe, slots, actor=SORA_ACTOR):
    """the recipe's rows of one actor {slot number as text: row}; base Sora's with Trinity's, when `slots` names its slot and the recipe has it"""
    rows = recipe["actors"][actor]["slots"]
    if actor == SORA_ACTOR and TRINITY in slots:
        for r in recipe["actors"].get(TRINITY_ACTOR, {}).get("slots", {}).values():
            if r["name"] == TRINITY_ROW:
                return dict(rows, **{str(slots[TRINITY]): r})
    return rows


PTYA_FL_AIR = 1   # ptya Flag bit 0 = AIR (core/combo.lua FL_AIR)
NEW_MOTIONS = ("a340", "a341", "a343", "a345")   # the air combo stage 2 motions (Sweep / Spiral / Finish / Dive)
MAGIC_MOTIONS = tuple(f"m{i:03d}" for i in range(56, 74))   # magic task 4: the cast motions (played only with kh2sora_feature_magic 1)
DRIVE_MOTIONS = ("drivein", "hjump", "entry", "qrun", "qrun_end", "glide", "glide_l", "glide_r", "hover")   # drive task 2: new with the Drive Forms (played only with kh2sora_feature_drive 1)
ABIL_A_MOTIONS = ("a311", "a312", "a313", "a314", "a318")   # abilities_a: the stage A ground ability motions
ABIL_B_MOTIONS = ("a315", "a319")   # abilities_b: Explosion, Vicinity Break (stage B)
ABIL_C_MOTIONS = ("a310", "a316", "a320", "a321", "a342", "a346")   # abilities_c: Upper Slash, Finishing Leap, Counterguard,
#   Retaliating Slash, Horizontal Slash, Magnet Burst
ATKP_TYPE_GUARD = 2   # atkp Type 2 with Power 0 = a deflect window (DATA 00battle atkp 161 / 162; research R4)
KB_GROUP_5 = 5        # Keyblade collision group 5 (Guard Break's blade, DATA W_EX010.mdlx)


# Limit's motion ids (first id, count, first K number): 211 k400 .. 213, 221 k410 .. 227, 231 k420 .. 234, 241 k430 .. 248
LIMIT_RUNS = ((211, 3, 400), (221, 7, 410), (231, 4, 420), (241, 8, 430))


def motion_name(mid):
    """KH2 motion id -> the gen motion key (core/combo.lua motion_name, lower case): 151.. = a300, 181.. = a330"""
    if 151 <= mid < 181:
        return f"a{300 + mid - 151}"
    if 181 <= mid < 200:
        return f"a{330 + mid - 181}"
    for first, n, base in LIMIT_RUNS:   # limit task 4: the Limit motions K400..K437 (DATA P_EX100_KH1F.mset slots 844..992)
        if first <= mid < first + n:
            return f"k{base + mid - first}"
    return f"m{mid:03d}"   # m056: the magic cast motions (magic task 4; core/attack.lua motion_name)


def generic_report(combat, blade, new=NEW_MOTIONS + DRIVE_MOTIONS):
    """aircombo2 task 3 (decided, s7: the generic mechanisms apply to every motion whose data carries them): the EXISTING
    motions (all but `new`) they change, one line each, sorted. "<name>: nograv a..b" (range 3, any motion);
    "<name>: air cmdlock n" (frame trigger 16 on an air swing = the motion of a ptya row with the AIR flag or Jump > 0);
    "<name>: rehit atkp <id> interval <n> subs <k>" (a blade window whose atkp has Interval > 0 or more than one SubId
    row). abilities_a task 3: "<name>: lockturn f deg" (frame trigger 21 after frame 0); "<name>: deflect atkp <id> a..b"
    (a window with Power 0 whose atkp row has Type 2); "<name>: group5 atkp <id>" (a Keyblade group 5 window).
    abilities_b task 3: "<name>: nohit a..b" (range 27 on a swing, aNNN).
    Empty list = nothing existing changes."""
    motions = combat.get("motion", {})
    atkp = combat.get("atkp", {})
    air = {motion_name(e["motion"]) for e in combat.get("ptya", {}).values()
           if e.get("motion") and (e.get("flag", 0) & PTYA_FL_AIR or e.get("jump", 0) > 0)}
    out = set()
    for name, m in motions.items():
        if name in new or name in MAGIC_MOTIONS:
            continue
        if "nograv" in m:
            out.add(f"{name}: nograv {m['nograv'][0]}..{m['nograv'][1]}")
        if re.fullmatch(r"a3\d\d", name):
            for a, b in m.get("nohit", []):
                out.add(f"{name}: nohit {a}..{b}")
        if name in air and m.get("cmdlock"):
            out.add(f"{name}: air cmdlock {m['cmdlock']}")
        for f, d in m.get("lockturn", []):
            out.add(f"{name}: lockturn {f} {d}")
    for name, b in blade.items():
        if name in new:
            continue
        for w in b.get("win", []):
            if w[3] == KB_GROUP_5:
                out.add(f"{name}: group5 atkp {w[2]}")
            a = atkp.get(w[2])
            if a is None:
                continue
            if w[4] == 0 and a.get("type") == ATKP_TYPE_GUARD:
                out.add(f"{name}: deflect atkp {w[2]} {w[0]}..{w[1]}")
            k = len(a.get("subs", [a]))
            if a.get("interval", 0) > 0 or k > 1:
                out.add(f"{name}: rehit atkp {w[2]} interval {a.get('interval', 0)} subs {k}")
    return sorted(out)


class BodyWin(tuple):
    """a blade window (start, stop, atkp, group, power) whose hit shape is a body sphere: .r = its radius in KH cm (master task 3);
    with .h and .up (limit): an upright ellipsoid, half height h, its centre `up` over his root"""


def blade(path, slots, body_win=False):
    """sora_hits.bin -> {name: {"win": [(start, stop, atkp, group, power)], "seg": [(gx, gy, gz, tx, ty, tz) per GFR]}}
    for the slots.json sequences that have windows (start <= GFR < stop, EXE; an open end = the motion length; KH cm, Sora's frame +x left, +y up, +z forward).
    body_win (master task 3; a form baked with hits mode "lr_fbody"): a window with HitWin.pad[0] > 0 is a BODY window -> BodyWin
    with r = pad[0] x 2 (its seg = the shape's centre). Off for Sora: his file has such windows on ability slots too."""
    with open(path, "rb") as f:
        b = f.read()
    magic, ver, n, _ = struct.unpack_from("<4I", b, 0)
    if magic != SKRH_MAGIC or ver != 1:
        raise ValueError(f"{path}: not an SKRH v1 file")
    by_slot = {}
    for i in range(n):
        slot, nw, ns, _r, ow, os_ = struct.unpack_from("<4H2I", b, 16 + 16 * i)
        wins = []
        for j in range(nw):
            start, end, atkp, group, power, _kind = struct.unpack_from("<6H", b, ow + 16 * j)
            w = (start, end, atkp, group, power)
            pad0 = b[ow + 16 * j + 14] if body_win else 0
            if pad0 > 0:
                w = BodyWin(w)
                w.r = pad0 * 2
            wins.append(w)
        v = struct.unpack_from(f"<{6 * ns}f", b, os_) if ns else ()
        by_slot[slot] = {"win": wins, "seg": [tuple(v[k:k + 6]) for k in range(0, len(v), 6)]}
    return {name: by_slot[s] for name, s in slots.items() if s in by_slot and by_slot[s]["win"]}


# Ground abilities stage B (gen/bodyvol.lua, read by core/bodyvol.lua, abilities_b): the body mset slots whose OWN hit
# windows + attack shapes go to gen/bodyvol.lua. 664 = Explosion A315 (motion 166), 680 = Vicinity Break A319 (motion 170)
# (DATA 00battle ptya motion ids x 4, research 2026-12-14-groundabilities R1). Stage C: 668 = Finishing Leap A316 (167), 684 =
# Counterguard A320 (171), 788 = Magnet Burst A346 (197).
BODY_SLOTS = (664, 680, 668, 684, 788)
BONE_ENTITY = 16384   # 0x4000: the shape hangs on the entity (Sora's feet), not on a bone
BODY_ATTACK = 6   # collision row type 6 = attack (OpenKH ObjectCollision; sorabake HitBake / bodyhits use the same)


def bone_point(mats, f, bone, local):
    """a point of bone `bone`'s frame at GFR f -> Sora's frame (+x left, +y up, +z forward, KH cm, root move taken out): mats =
    skrp.Pose.slot(s), the body's model matrices. The same frame as gen/blade.lua seg (sorabake HitBake: matrix x root
    strip, no axis flip; pinned by test_track_frame_matches_blade)"""
    v = mats[f][bone] @ [local[0], local[1], local[2], 1.0]
    return [round(float(x), 3) + 0.0 for x in v[:3]]


def build_bodyvol(bake, slots=BODY_SLOTS, pose=None, rel="sora_bodyvol.json", names=None, frames=None):
    """<bake>/out/sora_bodyvol.json (builder/gmod/bodyvol.py, Build-KH2 step gmod_bodyvol) -> the gen/bodyvol.lua table,
    or None when the bake has no such file (a build made before stage B):
      motion[<name>] = {slot, win = {{start, end, atkp, group}, ...}}  the BODY mset's range-10 windows of that slot, mset
          order, GFR as the mset has them (start <= GFR < end, EXE; end -1 = to the motion end); name =
          motion_name(slot // 4) (a315, a319); atkp -> gen/combat.lua atkp[id] (power, react, interval, subs ...)
      shape[<group>] = {{row, shape, bone, pos = {x, y, z}, ph, r, h}, ...}  the attack rows (type 6) of P_EX100.mdlx's
          collision entry for every group those windows name, file order; KH cm. shape: 3 = sphere, 0 = upright
          ellipsoid (EXE; OpenKH's "cylinder" is 1); bone 16384
          (0x4000) = the entity itself (its feet), else a body bone (skel.txt index); the centre = pos through that
          bone's matrix, then ph straight up in the world (EXE); h = half-height of an ellipsoid (r again on a sphere)
      track[<name>][<row>] = {[gfr] = {x, y, z}}  (abilities_b task 4; only with pose = skrp.Pose and only when a window of
          <name> names a group with a shape on a body bone) that shape's centre at every GFR of those windows, through the
          bone's matrix (bone_point). Entity shapes have none: their centre is the row's own pos + ph.
    frames(name, slot) = the poses as drawn (compile.py slot_frames: KH2's constraint poses in them); None = pose's.
    rel, names (anti task 1b, a form whose body hits): its file under <bake>/out and {name: slot} (the form's picked slots; a slot
    without a body window is left out), slots unused.
    Raises ValueError for a slot without a body window or a window group without an attack row (a bake that does not fit)."""
    p = os.path.join(bake, "out", rel)
    if not os.path.isfile(p):
        return None
    with open(p, encoding="utf-8") as f:
        j = json.load(f)
    if j.get("version") != 1:
        raise ValueError(f"{p}: unknown version {j.get('version')}")
    motion, groups = {}, []
    if names is not None:
        for n, s in sorted(names.items()):
            w = j["wins"].get(str(s))
            if w:
                motion[n] = {"slot": s, "win": [list(x) for x in w]}
                groups += [x[3] for x in w if x[3] not in groups]
        slots = ()
    for s in slots:
        w = j["wins"].get(str(s))
        if not w:
            raise ValueError(f"{p}: slot {s} has no body window")
        if s % 4:
            raise ValueError(f"slot {s} is not a motion's first slot")
        motion[motion_name(s // 4)] = {"slot": s, "win": [list(x) for x in w]}
        groups += [x[3] for x in w if x[3] not in groups]
    shape = {}
    for g in groups:
        rows = [r for r in j["rows"] if r["group"] == g and r["type"] == BODY_ATTACK]
        if not rows:
            raise ValueError(f"{p}: group {g} named by a body window has no attack row")
        shape[g] = [{"row": r["row"], "shape": r["shape"], "bone": r["bone"], "pos": [r["x"], r["y"], r["z"]],
                     "ph": r["ph"], "r": r["r"], "h": r["h"]} for r in rows]
    out = {"motion": motion, "shape": shape}
    track = {}
    for name, m in motion.items() if pose is not None else ():
        mats = frames(name, m["slot"]) if frames else pose.slot(m["slot"])
        last = len(mats) - 1   # one pose per GFR 0..frames
        for start, end, _atkp, g in m["win"]:
            for r in shape[g]:
                if r["bone"] == BONE_ENTITY:
                    continue
                x, y, z = r["pos"]
                pts = track.setdefault(name, {}).setdefault(r["row"], {})
                for f in range(start, (last if end < 0 else min(end, last)) + 1):
                    c = bone_point(mats, f, r["bone"], (x, y, z))
                    c[1] = round(c[1] + r["ph"], 3)   # ph: straight up, after the bone's matrix (EXE)
                    pts[f] = c
    if track:
        out["track"] = track
    return out


DRIVEIN_SLOT = 210    # A120, the drive-in (base P_EX100.mset, every form)
DRIVEIN_HIT, DRIVEIN_PARRY, ENTRY_GROUP = 3, 2, 6   # its body groups: atkp 125 / atkp 124; A121 (a form's slot 215): atkp 124


def drivein_blade(bake, slot_frames):
    """formroot: gen/blade.lua `drivein` = A120's own body attack as a body window {start, stop, atkp, group, power, r} + the sphere's
    centre per GFR (seg) + mag = 1 (atkp 125 CriticalAdjust 1: the Magic stat) + parry = {r of A120's atkp 124 sphere (whole motion,
    the same bone), r of the form entry's}. None: a bake without the body windows (before stage B)"""
    p = os.path.join(bake, "out", "sora_bodyvol.json")
    if not os.path.isfile(p):
        return None
    with open(p, encoding="utf-8") as f:
        j = json.load(f)
    row = {g: [r for r in j["rows"] if r["group"] == g and r["type"] == BODY_ATTACK] for g in (DRIVEIN_HIT, DRIVEIN_PARRY, ENTRY_GROUP)}
    win = [w for w in j["wins"].get(str(DRIVEIN_SLOT), []) if w[3] == DRIVEIN_HIT]
    if len(win) != 1 or any(len(r) != 1 for r in row.values()):
        raise ValueError(f"{p}: slot {DRIVEIN_SLOT}: not one hit window / one sphere per group: {win}, {row}")
    with open(os.path.join(bake, "params", "atkp.json"), encoding="utf-8") as f:
        t = json.load(f)
    a = next(d for d in (dict(zip(t["cols"], r)) for r in t["rows"]) if d["Id"] == win[0][2] and d["SubId"] == 0)
    w, s = BodyWin((win[0][0], win[0][1], win[0][2], DRIVEIN_HIT, a["Power"])), row[DRIVEIN_HIT][0]
    w.r = s["r"]
    seg = {}
    for g, m in enumerate(slot_frames):
        c = [round(float(v), 2) for v in (m[s["bone"]] @ (s["x"], s["y"], s["z"], 1.0))[:3]]
        seg[g] = tuple(c + c)
    out = {"win": [w], "seg": seg, "parry": [row[DRIVEIN_PARRY][0]["r"], row[ENTRY_GROUP][0]["r"]]}
    if a["CriticalAdjust"] == 1:
        out["mag"] = 1
    return out


def write_form_bodyvol(bake, gen, name, rel, picked, pose):
    """gen/<form>_bodyvol.lua (anti task 2): gen/bodyvol.lua's format for a form that hits with its body"""
    t = build_bodyvol(bake, (), pose, rel, picked)
    if t is None or not t["motion"]:
        raise SystemExit(f"convert: {name}: no body hit window in {rel}")
    write_lua(t, os.path.join(gen, f"{name}_bodyvol.lua"), f"{name}: the format of gen/bodyvol.lua, from {rel} (its own .mset / .mdlx). core/bodyvol.lua, server only.")
    return t


def write_bodyvol(bake, gen, slots=BODY_SLOTS, pose=None, frames=None):
    """gen/bodyvol.lua from build_bodyvol; no bake file = no gen file (a stale one is removed) and None"""
    path = os.path.join(gen, "bodyvol.lua")
    t = build_bodyvol(bake, slots, pose, frames=frames)
    if t is None:
        if os.path.isfile(path):
            os.remove(path)
        return None
    write_lua(t, path, "ground abilities stage B: motion[name] = {slot, win = {{start, end, atkp, group}}} (BODY mset range 10);\n"
                       "shape[group] = {{row, shape (3 sphere / 0 cylinder), bone (16384 = entity), pos, ph, r, h}} KH cm "
                       "(P_EX100.mdlx type 6); track[name][row][gfr] = that shape's centre when it hangs on a body bone. core/bodyvol.lua.")
    return t


class Raw(str):
    """Lua text written as it is (a caller that formats its own numbers, e.g. fxdata's flat vertex lists)"""


def _num(x):
    s = f"{float(x):.6f}".rstrip("0").rstrip(".")
    return s if s not in ("-0", "") else "0"


def _val(v):
    """Lua text of ints, floats, str, bool, list / tuple (array, 1-based), dict (str or int keys; int keys explicit)"""
    if isinstance(v, Raw):
        return str(v)
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return _num(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, BodyWin):
        more = f",h={_val(v.h)},up={_val(v.up)}" if hasattr(v, "h") else ""
        return "{" + ",".join(_val(x) for x in v) + f",r={_val(v.r)}{more}" + "}"
    if isinstance(v, (list, tuple)):
        return "{" + ",".join(_val(x) for x in v) + "}"
    if isinstance(v, dict):
        parts = []
        for k in sorted(v, key=lambda k: (isinstance(k, str), k)):
            key = f'["{k}"]' if isinstance(k, str) else f"[{k}]"
            parts.append(f"{key}={_val(v[k])}")
        return "{" + ",".join(parts) + "}"
    raise TypeError(type(v))


def write_lua(tbl, path, header=""):
    """tbl (dict) -> `return {...}`, one top-level key per line"""
    out = ["-- GENERATED by builder/gmod/combatdata.py from the KH2 bake: KH2-derived, never commit."]
    out += [f"-- {ln}" for ln in header.splitlines()]
    out.append("return {")
    for k in sorted(tbl):
        out.append(f'{k}={_val(tbl[k])},' if isinstance(k, str) else f"[{k}]={_val(tbl[k])},")
    out.append("}")
    with open(path, "w", encoding="ascii", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def build_combat(bake, slots, body="sora", motion="out/sora_motion.bin", shots=False):
    """gen/combat.lua (body sora) or a form's gen/<form>_combat.lua (drive task 2: body "valor", motion
    "out/forms/valor_motion.bin", slots = the form's picked slots): ptya / turn_lock of params/body_<body>.json, the shared
    atkp, the ranges of `motion` (bake-relative). shots (wisdom task 3, a form that shoots): ranges(shots=True) + shot = read_shot_rows"""
    p = f"{bake}/params"
    skrm = skrm_slots(f"{bake}/{motion}")
    tl = read_turn_lock(f"{p}/body_{body}.json")
    out = {"ptya": read_ptya(f"{p}/body_{body}.json"), "atkp": read_atkp(f"{p}/atkp.json"),
           "motion": {n: ranges(skrm, s, tl, shots, own=body != "sora") for n, s in slots.items() if s in skrm}}
    if shots:
        out["shot"] = read_shot_rows(f"{p}/atkp.json")
    return out


def trails(path, slots, actor=SORA_ACTOR, weapon=0):
    """sounds/kh2_sounds.kh.json -> {name: [[start, stop], ...]}: the mset range trigger 12 (weapon_trail) windows of one weapon
    of an actor (DATA <weapon>.mset; GFR, the end is out: EXE), only for the `slots` sequences that have one. Default = Sora's W_EX010
    (actors.0, weapon 0). Drive task 3: a form's actor ("10" = Valor) has a trail per hand: slots[s].trail_hands rows
    [start, stop, weapon] (0 = the right / main chain W_EX010_BTLF_R, 1 = the left W_EX010_BTLF_L); a slot without
    trail_hands has weapon 0's `trails`. No file or no such actor (a build made before the sound data was kept): {}"""
    if not os.path.isfile(path):
        return {}
    with open(path, encoding="utf-8") as f:
        t = json.load(f)
    if actor not in t.get("actors", {}):
        return {}
    sl = motion_rows(t, slots, actor)
    out = {}
    for n, s in slots.items():
        row = sl.get(str(s))
        if not row:
            continue
        if "trail_hands" in row:
            w = [[int(a), int(b)] for a, b, h in row["trail_hands"] if int(h) == weapon]
        else:
            w = [[int(a), int(b)] for a, b in row.get("trails", [])] if weapon == 0 else []
        if w:
            out[n] = w
    return out


SEG_DECIMALS = 3


SAME_CM = 0.3   # GUESS, ours: kh2mot and the emulator differ by up to 0.16 cm where no constraint switches: such a GFR keeps its numbers


def body_frames(path):
    """{slot: the GFR whose segment in an SKRH file is a body shape's centre, not the Keyblade} (sorabake HitBake SORABAKE_HIT_FBODY: a
    window with pad[0] > 0, its end included)"""
    with open(path, "rb") as f:
        b = f.read()
    out = {}
    for i in range(struct.unpack_from("<I", b, 8)[0]):
        slot, nw, _ns, _r, ow, _os = struct.unpack_from("<4H2I", b, 16 + 16 * i)
        for j in range(nw):
            if b[ow + 16 * j + 14] > 0:
                start, end = struct.unpack_from("<2H", b, ow + 16 * j)
                out.setdefault(slot, set()).update(range(start, end + 1))
    return out


def follow(seg, old, new, hand, skip=()):
    """hits.bin segments laid on the plain pose `old` -> the same points under the pose `new` (both (GFR, bones, 4, 4) in Sora's frame;
    hand = the bone the Keyblade hangs on). KH2 places a hit shape through its object's posed bones and hangs the weapon on the
    wielder's posed hand bone, the ones that are drawn (EXE, D-HIT-1). -> {GFR: segment} of those that move; a GFR in `skip` (a
    body shape's) or that moves no end by SAME_CM is left out."""
    out = {}
    for g in range(min(len(seg), len(old), len(new))):
        if g in skip:
            continue
        m = new[g][hand] @ np.linalg.inv(old[g][hand])
        p = tuple(float(v) for i in (0, 3) for v in (m @ (*seg[g][i:i + 3], 1.0))[:3])
        if max(math.dist(p[i:i + 3], seg[g][i:i + 3]) for i in (0, 3)) >= SAME_CM:
            out[g] = p
    return out


def follow_windows(t, slots, poses, hand, body, log=None):
    """build_blade's motions whose pose is a constraint pose (kh2mot) -> {name: {GFR: the segment that follows it}}, gen/hitlines.lua's rows; t stays
    as it is (the same numbers from the PC release and the PS2 disc: both realms predict the wall rebound from them). body = body_frames;
    poses(name, slot) -> (plain frames, drawn frames), None = no constraint pose in that slot"""
    out = {}
    for n, v in sorted(t.items()):
        both = poses(n, slots[n])
        if both is None:
            continue
        old, new = both
        before = v["seg"]
        moved = follow(before, old, new, hand, body.get(slots[n], ()))
        if not moved:
            continue
        out[n] = {g: tuple(round(x, SEG_DECIMALS) for x in s) for g, s in moved.items()}
        after = [moved.get(g, s) for g, s in enumerate(before)]
        for w in v["win"]:
            at = range(w[0], min(w[1], len(before)))
            d = [[math.dist(before[g][i:i + 3], after[g][i:i + 3]) for i in (0, 3)] for g in at]
            far = [max((math.hypot(s[g][i], s[g][i + 2]) for g in at for i in (0, 3)), default=0.0) for s in (before, after)]
            if log and d and max(map(max, d)) >= 1.0:
                log(f"{n} (slot {slots[n]}) window {w[0]}..{w[1]} atkp {w[2]}: the hit line follows KH2's pose in {sum(max(x) >= 1.0 for x in d)} of "
                    f"{len(d)} GFR: grip up to {max(x[0] for x in d):.1f}, tip {max(x[1] for x in d):.1f} cm; farthest from him {far[0]:.0f} -> {far[1]:.0f} cm")
    return out


def write_hitlines(lines, gen):
    """gen/hitlines.lua = {<hand key>: follow_windows' rows} (hand key "sora" = base, else core/blade.lua's: "valor_r" ..): read by the
    server's hit code only (sv_combat.lua), never sent or compared with a client's. Nothing in it = no file (a stale one is removed)"""
    path = os.path.join(gen, "hitlines.lua")
    t = {k: v for k, v in lines.items() if v}
    if t:
        write_lua(t, path, "hand -> motion -> gfr -> {grip xyz, tip xyz}: the GFR whose hit line follows KH2's own constraint pose (D-HIT-1); "
                  "the rest = blade.lua / <form>_blade.lua seg. The server's hits only")
    elif os.path.isfile(path):
        os.remove(path)
    return t


R_ATTACK_ON = 33   # range trigger 33 [atkp, group, n]: one more attack; n above 0 = of the last attack's hit group (EXE)


def more_windows(bake, mset, slots):
    """the range-33 windows of a Keyblade's mset -> {name: [(start, stop, atkp, group, power, n)]}. The bake's hits file has range 10 only:
    without these Horizontal Slash lacks its middle hit (963 at 23..30) and Slide Dash its spin (975 at 20..33). {} without the extract"""
    from . import msetraw
    root = os.path.join(os.path.normpath(bake).rstrip("\\/") + ".work", "kh2")
    kb = msetraw._kh2bin()
    k = kb.Kh2(root) if os.path.isdir(root) else None
    if k is None or k.find(f"obj/{mset}.mset") is None:
        return {}
    with open(os.path.join(bake, "params", "atkp.json"), encoding="utf-8") as f:
        t = json.load(f)
    power = {d["Id"]: d["Power"] for d in (dict(zip(t["cols"], r)) for r in t["rows"]) if d["SubId"] == 0}
    by_slot = {}
    sets = kb.mset(k.read(f"obj/{mset}.mset"))
    if mset == "W_EX010" and TRINITY in slots and k.exists(TRINITY_FILE):
        entry = kb.bar(next(e for t, _n, e in kb.bar(k.read(TRINITY_FILE)) if t == 20))[TRINITY_ENTRY][2]
        blade = kb.bar(next(e for _t, n, e in kb.bar(entry) if n == TRINITY_BLADE and e))
        sets.append((slots[TRINITY], TRINITY, *(next((b for t, _n, b in blade if t == ty), None) for ty in (kb.T_MOTION, kb.T_TRIGGERS))))
    for slot, _nm, mo, tr in sets:
        if not mo or not tr:
            continue
        for ty, a, b, p in kb.triggers(tr)[0]:
            if ty == R_ATTACK_ON and len(p) >= 3:
                by_slot.setdefault(slot, []).append((a, kb.motion_info(mo)[0] if b < 0 else b, p[0], p[1], power.get(p[0], 0), p[2]))
    return {n: by_slot[s] for n, s in slots.items() if s in by_slot}


def build_blade(bake, slots, hits="out/sora_hits.bin", actor=SORA_ACTOR, weapon=0, body_win=False, shapes=None, poses=None, hand=178, log=None, lines=None, mset=None):
    """shapes (limit) = msetraw.body_shapes: a window of one of these groups hits with the body's own ellipsoid, not the Keyblade.
    gen/blade.lua (Sora); drive task 3: one hand of a form (hits = out/forms/valor_hits_r|l.bin, actor "10", weapon 0|1).
    seg = the plain bake's segments. poses, hand, log: follow_windows, its rows go into the dict `lines`.
    mset = the Keyblade's motion set (obj name) for more_windows, None = none"""
    t = blade(f"{bake}/{hits}", slots, body_win)
    for n, more in (more_windows(bake, mset, slots) if mset else {}).items():
        if n in t:
            t[n]["win"] = sorted(t[n]["win"] + more, key=lambda w: w[0])
            if log:
                log(f"{n}: {len(more)} more hit window(s) {more}")
    for v in t.values():
        for i, w in enumerate(v["win"]):
            if shapes and w[3] in shapes and w[4] > 0:
                v["win"][i] = BodyWin(w)
                v["win"][i].r, v["win"][i].h, v["win"][i].up = shapes[w[3]]
    if poses and lines is not None:
        lines.update(follow_windows(t, slots, poses, hand, body_frames(f"{bake}/{hits}"), log))
    for v in t.values():
        # 3 decimals (0.001 cm; with 6 Final's file is over what GMod sends a client, compile.py gen_sizes)
        v["seg"] = {g: tuple(round(x, SEG_DECIMALS) for x in s) for g, s in enumerate(v["seg"])}
    tr = trails(f"{bake}/sounds/kh2_sounds.kh.json", slots, actor, weapon)
    for n, v in t.items():
        if n in tr:
            v["trail"] = tr[n]   # weapon_trail windows (range 12), next to win: the Keyblade trail draws only inside them
    return t
