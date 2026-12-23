"""Roxas the boss (KH2 B_EX390, plan 3 Task 1): his AI bytes and his tables from the player's own KH2 files.

  python -I builder/boss/roxas.py --kh2 <extract root> --pkg kh2_fifth --json <out.json> --bdx <out.bdx>

Run by the sorabuild step boss_roxas (builder/sorabuild/steps/bakes.py), which also bakes his body with sorabake.
Reads (PC extract or the PS2 files unpacked into the PC layout; the same names):
  <pkg>/original/obj/B_EX390.mdlx         his AI script = the BAR entry of type 3 (builder/boss/bdxextract.py)
  <pkg>/original/obj/B_EX390.mset         motion set 1; its entry 161 = set 2 (a nested BAR, type 20)
  <pkg>/original/obj/B_EX390_2.mset       set 2 as its own file (checked against entry 161: same slots, same lengths)
  obj/W_EX010_ROXAS_LIGHT / _DARK.mset    his Keyblades' motions (attack rows, sounds, effects they name)
  obj/B_EX390.a.us                        his effect / sound file (the SE bank number of its type-31 entry; its PAX elements:
                                          builder/boss/paxlife.py; its camera motions: builder/boss/evcam.py)
  msn/us/EH21_MS101.bar                   his mission: the camera of the scene when he is beaten (evcam.py, D-BOSS-70; the other
                                          half is in 00battle.bin). 37 missions hold the same bytes
  00battle.bin                            enmp rows 213 (Story) / 242 (Data), lvpm (the level rows), patn (reaction patterns), re_gameover
                                          (the camera of a beaten Sora: D-BOSS-80)
Writes the .bdx bytes as they are and one JSON (contract: builder/gmod/bossdata.py, which makes gen/boss_roxas.lua).
Everything written is KH2-derived: build folders only, never git. Exit 1 + one line on any problem.
"""
import argparse
import hashlib
import json
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "sorabuild", "sounds", "mine")))
from boss import bdxextract, bdxscan, evcam, paxlife  # noqa: E402
from gmod import kbreach  # noqa: E402
import kh2bin  # noqa: E402

OBJ = "B_EX390"                 # PUBLIC (OpenKH obj list): Roxas (FM); DATA ard/us/eh21.ard (the stained glass
                                # platform, our notes D-BOSS-11) spawns him for Story (b_40) and Data (b_80)
SET2 = "B_EX390_2"              # DATA: his second motion set file
HOOK = 161                      # DATA: B_EX390.mset entry 161 = set 2; the script's motion_hook(obj, 161) (EXE)
MISSION = "msn/us/EH21_MS101.bar"  # DATA: Roxas' mission; its re_deadboss is the "-0a" one
KEYBLADES = {"light": "W_EX010_ROXAS_LIGHT", "dark": "W_EX010_ROXAS_DARK"}   # PUBLIC names (Oathkeeper / Oblivion)
# D-BOSS-55: after The End they are objects of their own that fight for Sora (his script L35769: sysobj_appear 2386 / 2387, DATA 00objentry)
ALLY_ID = {"light": 2386, "dark": 2387}
ALLY_ATKP = (1937, 1938, 1959, 1963, 1964)   # DATA his script's table L39735 / L40661 (which of Sora's motions they answer, and with what)
VOICE = "n_roxas"               # DATA: voice/us/battle/n_roxas.win32.scd (his .a.us names it in a type-34 entry)
SHEETS = {"story": 213, "data": 242}   # DATA: btlobj_set_sheet 213 / 242 (spike dry run, unit arg 2 != 1 / == 1)
ENMP_ROW = struct.Struct("<46H")       # PUBLIC (OpenKH Enmp): Id, Level, Health[32], MaxDamage, MinDamage, weakness[7],
                                       # Experience, Prize, BonusLevel; read as EXE reads it (+0x44 / +0x46 = w44 / w46)
LVPM_ROW = struct.Struct("<6H")        # EXE: level L = the 12-byte row L - 1, no header (DATA 99 rows)
LEVELS = 99                            # DATA 00battle lvpm: 99 level rows of 12 bytes (no header)
PATN_ROW = 0x20                        # DATA 00battle patn: header (version, count), rows of 0x20 B = byte 0 the pattern bit,
                                       # bytes 1..31 the new reaction kind by the hit's own kind (255 = keep); EXE
                                       # walks them in file order (loaded EXE) (plan 4 Task 1)
HURT_TYPE = 2   # a collision row an attack of others is tested on (EXE: the list obj+0x640)
AIM_TYPE = 3    # his target part: where others aim at him (EXE; DATA B_EX390.mdlx row 2: bone 118)
BTL_BITS = 2                           # EXE: obj+0x6C8 bit 1, ORed by the battle-character constructor EXE, called by
                                       # the battle-object constructor EXE whose class table EXE holds the hit
                                       # handler EXE that fires his trigger 6 (behaviour.md (b) 1 Fix 5): the act
                                       # interrupt, the karma-drain pause and range 22 / 36 / 37 (plan 4 Task 1)
# frame / range trigger types (PUBLIC OpenKH motion triggers; builder/sorabuild/sounds/mine/mine_actors.py reads them so)
F_EFFECT, F_SE, F_VOICE = 1, 8, 13     # effect caster [element], play sound [bank, cue], voice [cue]
F_STEP, F_VOICE2, STEP0 = 2, 14, 16    # footstep [kind] = se705 #kind + 16, voice [vtbl row] (mine_actors.py): in Sora's halves only (DATA)
R_ATTACK = (10, 33)                    # attack windows [atkp id, group(, n)]
R_REACT = 20                           # reaction command window [cmd id] (builder/gmod/msetraw.py)
SE_WEAPON_BANK = 500                   # a play-sound bank of 500 = the hand's weapon bank (mine_actors.se_of)
# engine calls whose argument is a number of his tables (name, 0-based argument): the script's own literals
MOTION_CALLS = (("trap_sysobj_motion_start", 1), ("trap_sysobj_motion_change", 1), ("trap_sysobj_motion_push", 1),
                ("trap_sysobj_motion_frame_start", 1))   # (h, slot, ...) EXE
# (plan 3 Task 4 carry 4: all four read the slot from param_1[2] = argument 1 (arguments 8 bytes apart) and hand it to the
# motion start / change / push as is; a computed site's value is the script's own arithmetic, counted in motion_dynamic)
ATTACK_CALL = ("trap_attack_new", 1)   # (obj, atkp id, group, sub) EXE
# the GFR loop_end is sent at when a loop's tail is counted, where paxlife.LOOP_END_AT (60) says the wrong thing. Element 21 (motion
# 206's trigger at GFR 2): his script ends it itself (DATA his BDX L12729, effect_loop_end_kill on the handle its trigger 16 kept)
# after 206 (up to 380 GFR) and 300 GFR more of motion 216, so at GFR 678 of its life; no motion change does (its flags 0x83 lack 0x20,
# EXE). Let go before GFR 278 it plays its first round out, to GFR 387; from there on it always takes 109 GFR, and from
# 400 on it also looks as at 678 (our player, builder/gmod/ppp.py). Cut short (the act's end L17410 calls loop_end_kill too) before 278,
# KH2's goes on to 387, ours ends after the same 109 (our notes plan 5 Task 3)
FX_TAIL_AT = {21: 400}
SE_CALL = ("trap_obj_play_se", 1)      # (obj, id) EXE; id = bank x 1000 + cue (EXE)
# (obj_voice(obj, cue, prio) EXE calls the class method +0xA0 (his: EXE), the one his voice triggers
#  call (EXE cases 0xD / 0xE): the cues of both are the same bank's, n_roxas; plan 5 Task 7)
EFFECT_CALLS = (("trap_obj_effect_start", 1), ("trap_obj_effect_start_pos", 1), ("trap_obj_effect_start_bind", 1),
                ("trap_obj_effect_start_bind_other", 1))   # (h, element, ...): GUESS from use (the element of his .a.us)
HOOK_CALL = ("trap_obj_motion_hook", 1)
CMD_TOP = "trap_command_override_top"  # (id1..id4, obj) EXE
REACT_TYPE = 5                         # collision row type 5 = a reaction row: its i16 at +2 is the command id (EXE;
                                       # DATA B_EX390.mdlx: one row, group 14, cmd 675, ball r 300 at ph 115) (plan 3 Task 5)
REACTION_TRIGGER = 11                  # PUBLIC (Bdxio): trigger 11 = REACTION_CALLBACK, a switch on the command id


class BossError(Exception):
    pass


def gfr(mo):
    """(len, loop_top, start, frames) in GFR (60 Hz) from an interpolated motion's header: FrameStart / FrameEnd /
    FramesPerSecond / FrameReturn (DATA), x 60 / fps as sorabake does (s91 FPSFIX). loop_top = len: no loop (it holds)"""
    total, fs, fe, fr = kh2bin.motion_info(mo)
    fps = struct.unpack_from("<4f", mo, 0xa0 + 0x80)[2]
    k = 60.0 / fps if fps > 0 else 2.0
    length = int(round((fe - fs) * k))
    top = int(round((fr - fs) * k)) if fr < fe else length
    return length, max(0, min(top, length)), int(round(fs * k)), total


def motion_set(data, set_no, digests=None):
    """{slot: row} of every motion entry of a set (a BAR of ANB entries); {slot: name} of the nested (type 20) entries.
    digests (a dict) gets {slot: sha1 of the entry's bytes}"""
    rows, nested = {}, {}
    for i, (t, nm, e) in enumerate(kh2bin.bar(data)):
        if not e:
            continue
        if t == 20:
            nested[i] = nm
            continue
        try:
            inner = kh2bin.bar(e)
        except ValueError:
            continue
        mo = next((x[2] for x in inner if x[0] == kh2bin.T_MOTION), None)
        tr = next((x[2] for x in inner if x[0] == kh2bin.T_TRIGGERS), None)
        if not mo:
            continue
        length, top, start, total = gfr(mo)
        rg, ft = kh2bin.triggers(tr) if tr else ([], [])
        if digests is not None:
            digests[i] = hashlib.sha1(e).hexdigest()
        rows[i] = {"len": length, "loop_top": top, "set": set_no, "name": nm,
                   "rg": [[ty, a, b, list(p)] for ty, a, b, p in rg], "ft": [[ty, f, list(p)] for ty, f, p in ft]}
        if start:
            rows[i]["start"] = start
        if total != length:
            rows[i]["frames"] = total
    return rows, nested


def capture_rows(data, nested, skip):
    """{slot: row} of the nested entries that are another object's motions (plan 3 Task 5: his file's AR10 / AR11 / AR12 /
    AR22 / AR20 at 252..256 = Sora's halves of his reaction commands, DATA; his script captures the player into them):
    each is a BAR of anb entries; DATA: two non-empty, "0010" (with the triggers) and "0011" (the same length, no triggers).
    GUESS-light: the first one is the one KH2 plays (which variant KH2 picks, by the player's form or costume, was not
    traced); "variants" = how many there were. skip = the hooked set's entry (161)."""
    out = {}
    top = kh2bin.bar(data)
    for slot, nm in sorted(nested.items()):
        if slot == skip:
            continue
        rows, _ = motion_set(top[slot][2], 0)
        if not rows:
            raise BossError("capture entry %d (%s): no motion" % (slot, nm))
        out[slot] = dict(rows[min(rows)], variants=len(rows))
    return out


def hurt_rows(path, kind=HURT_TYPE):
    """the rows he is hit on (type 2; kind: another type's): [group, type, shape, bone, x, y, z, ph, r, h, arg], arg = the row's word at +2 (EXE
    -> EXE: into the hit's record +0x24; EXE picks the flinch by it). DATA B_EX390.mdlx: 0, 1, 1, 1, 0"""
    with open(path, "rb") as f:
        d = f.read()
    out = []
    for t, _nm, e in kh2bin.bar(d):
        if t != 23:
            continue
        for k in range(struct.unpack_from("<i", e, 0)[0]):   # (its length: kbreach.col_rows has looked)
            g, _b, arg, ty, sh, bone, x, y, z, ph, r, h = struct.unpack_from("<BBhBBhhhhhhh", e, 0x40 + 20 * k)
            if ty == kind:
                out.append([g, ty, sh, bone, x, y, z, ph, r, h, arg])
    return out


def reaction_rows(path):
    """his mdlx's reaction collision rows (type 5) with their command id: [group, cmd, shape, bone, x, y, z, ph, r, h]
    (DATA <obj>.mdlx BAR type 23, 20-byte rows `<BBhBBhhhhhhh`: group, ?, cmd, type, shape, bone, ...; EXE reads
    the type at +4 and the command at +2)"""
    with open(path, "rb") as f:
        d = f.read()
    out = []
    for t, _nm, e in kh2bin.bar(d):
        if t != 23:
            continue
        n = struct.unpack_from("<i", e, 0)[0]
        if not 0 < n < 256 or 0x40 + 20 * n > len(e):
            raise BossError("%s: odd collision table (%d rows)" % (path, n))
        for k in range(n):
            g, _b, cmd, ty, sh, bone, x, y, z, ph, r, h = struct.unpack_from("<BBhBBhhhhhhh", e, 0x40 + 20 * k)
            if ty == REACT_TYPE:
                out.append([g, cmd, sh, bone, x, y, z, ph, r, h])
    return out


def nested_entry(data, index):
    """the bytes of entry `index` of a BAR (the nested set 2 of B_EX390.mset)"""
    b = kh2bin.bar(data)
    if index >= len(b) or b[index][0] != 20 or not b[index][2]:
        raise BossError("mset entry %d is not a nested motion set" % index)
    return b[index][2]


def same_set(a, b):
    """slots and their len / loop_top / triggers equal (PS2's B_EX390_2.mset differs from entry 161 by 12 bytes, DATA)"""
    key = lambda rows: {s: (r["len"], r["loop_top"], r["name"], r["rg"], r["ft"]) for s, r in rows.items()}   # noqa: E731
    return key(a) == key(b)


def enmp(battle):
    """{Id: {id, level, hp[32], w44, w46, elem[7]}} of 00battle enmp (header: version, count)"""
    d = bar_entry(battle, "enmp")
    n = struct.unpack_from("<i", d, 4)[0]
    if 8 + n * ENMP_ROW.size > len(d):
        raise BossError("00battle enmp: %d rows do not fit" % n)
    out = {}
    for i in range(n):
        r = ENMP_ROW.unpack_from(d, 8 + i * ENMP_ROW.size)
        out[r[0]] = {"id": r[0], "level": r[1], "hp": list(r[2:34]), "w44": r[34], "w46": r[35], "elem": list(r[36:43])}
    return out


def lvpm(battle):
    d = bar_entry(battle, "lvpm")
    if len(d) < LEVELS * LVPM_ROW.size:
        raise BossError("00battle lvpm: %d bytes, want %d" % (len(d), LEVELS * LVPM_ROW.size))
    return [list(LVPM_ROW.unpack_from(d, i * LVPM_ROW.size)) for i in range(LEVELS)]


def patn(battle):
    """[[bit, [new kind by hit kind 0..30]]] of 00battle patn, file order (EXE)"""
    d = bar_entry(battle, "patn")
    n = struct.unpack_from("<i", d, 4)[0]
    if not 0 < n < 64 or 8 + n * PATN_ROW > len(d):
        raise BossError("00battle patn: %d rows do not fit" % n)
    return [[d[8 + i * PATN_ROW], list(d[9 + i * PATN_ROW:8 + (i + 1) * PATN_ROW])] for i in range(n)]


def bar_entry(data, name):
    for t, nm, e in kh2bin.bar(data):
        if nm == name:
            return e
    raise BossError("no BAR entry %s" % name)


def seb_bank(aus):
    """the SE bank number of an .a.us (type-31 entry, u16 at +8; mine_actors.py); None without one"""
    for t, _nm, e in kh2bin.bar(aus):
        if t == 31 and len(e) >= 10:
            return struct.unpack_from("<H", e, 8)[0]
    return None


def cams(aus):
    """his camera motions by name (builder/boss/evcam.py); a file that cannot be read costs only them"""
    try:
        return evcam.cameras(kh2bin.bar(aus))
    except (ValueError, struct.error) as e:
        print("WARNING boss roxas: his camera motions cannot be read (%s): left out" % e)
        return {}


def finish(mission, battle):
    """[his mission's re_deadboss, 00battle.bin's re_deadboss2] (evcam.parse), the two events of a beaten boss in their order; without
    one of them, or with one that cannot be read: [] (costs only these cameras). mission None = no such file"""
    try:
        got = [evcam.named(kh2bin.bar(b), n) if b else None for b, n in ((mission, "re_deadboss"), (battle, "re_deadboss2"))]
    except (ValueError, struct.error) as e:
        got = [None]
        print("WARNING boss roxas: the cameras of his defeat cannot be read (%s): left out" % e)
    return got if all(got) else []


def gameover(battle):
    """00battle.bin's re_gameover (evcam.parse): the camera of a beaten Sora (D-BOSS-80); a mission's own one would win (EXE), his has none.
    None: no such event, or one that cannot be read"""
    try:
        return evcam.named(kh2bin.bar(battle), "re_gameover")
    except (ValueError, struct.error) as e:
        print("WARNING boss roxas: the camera of Sora's defeat cannot be read (%s): left out" % e)
        return None


def sound_triggers(set1, set2, captures, name="roxas"):
    """{motion name: {"len", "loop_top", "rows": [[GFR, kind, id]]}} by GFR (plan 5 Task 7), motions with a sound only. kind "se"
    (id = bank x 1000 + cue), "voice" (cue of his bank); Sora's halves (captures) also "step" (se705 cue) and "row" (vtbl row, his own
    voice). Names: <name>_<slot>, a set-2 slot of its own <name>_<slot>_161, a capture <name>_cap<slot> (gmod/bosscap.py seq_name)"""
    out = {}

    def put(key, r):
        rows = []
        for ty, f, p in r["ft"]:
            if ty == F_SE and len(p) > 1:
                rows.append([f, "se", p[0] * 1000 + p[1]])
            elif ty == F_VOICE and p:
                rows.append([f, "voice", p[0]] + ([p[1]] if len(p) > 1 and p[1] else []))   # its priority (EXE), 0 left out
            elif ty == F_STEP and p:
                rows.append([f, "step", p[0] + STEP0])
            elif ty == F_VOICE2 and p:
                rows.append([f, "row", p[0]])
        if rows:
            out[key] = {"len": r["len"], "loop_top": r["loop_top"], "rows": sorted(rows, key=lambda x: x[0])}
    for s, r in set1.items():
        put("%s_%d" % (name, s), r)
    for s, r in set2.items():
        if not r.get("same"):
            put("%s_%d_%d" % (name, s, HOOK), r)
    for s, r in captures.items():
        put("%s_cap%d" % (name, s), r)
    return out


def script_scan(bdx, calls):
    """the numbers his script names itself (bdxscan): motion slots, attack rows, sounds, effects, sets, commands"""
    prog = bdxscan.load(bdx)
    code = bdxscan.reach(prog, calls)
    if code.overlaps:
        raise BossError("bdx scan: overlapping instructions at %s" % code.overlaps[:5])

    def lits(name, idx, deep=False):
        s, i = bdxscan.by_name(calls, name)
        r = (bdxscan.call_args_deep if deep else bdxscan.call_args)(prog, code, calls, s, i, idx)
        return sorted({v for _, v in r if v is not None}), sum(1 for _, v in r if v is None), len(r)

    slots, dyn, sites = set(), 0, 0
    for name, idx in MOTION_CALLS:
        v, n, m = lits(name, idx)
        slots.update(v)
        dyn, sites = dyn + n, sites + m
    cmd = set()
    s, i = bdxscan.by_name(calls, CMD_TOP)
    for k in range(4):
        cmd.update(v for _, v in bdxscan.call_args(prog, code, calls, s, i, k) if v is not None)
    react = bdxscan.switch_values(prog, code, prog.triggers[REACTION_TRIGGER]) if REACTION_TRIGGER in prog.triggers else []
    fx = set()
    for name, idx in EFFECT_CALLS:
        fx.update(lits(name, idx)[0])
    return {"reached": len(code), "entries": len(code.entries), "triggers": sorted(prog.triggers),
            "motion_slots": sorted(slots), "motion_sites": sites, "motion_dynamic": dyn,
            "atkp": lits(*ATTACK_CALL, deep=True)[0],   # final fix wave item 7: ids through a helper (L13433: 1918)
            "se": lits(*SE_CALL)[0], "fx": sorted(fx), "hooks": lits(*HOOK_CALL)[0],
            "cmd": sorted(cmd), "react_cmd": sorted(set(react))}


def trig_ids(rows, kind):
    """ids a set's triggers name: "atkp" (range 10 / 33 [0]), "cmd" (range 20 [0]), "se" (frame 8 bank x 1000 + cue),
    "voice" (frame 13 [0]), "fx" (frame 1 [0])"""
    out = set()
    for r in rows.values():
        if kind in ("atkp", "cmd"):
            want = R_ATTACK if kind == "atkp" else (R_REACT,)
            out.update(p[0] for ty, _a, _b, p in r["rg"] if ty in want and p)
        else:
            ty_want = {"se": F_SE, "voice": F_VOICE, "fx": F_EFFECT}[kind]
            for ty, _f, p in r["ft"]:
                if ty == ty_want and p:
                    out.add(p[0] * 1000 + p[1] if kind == "se" and len(p) > 1 else p[0])
    return out


def build(kh2, pkg, calls=None):
    """-> (bdx bytes, table dict); BossError on anything missing or odd"""
    k = kh2bin.Kh2(kh2)
    prefer = (pkg, "kh2_sixth", "kh2_first", "kh2_fifth")

    def read(rel):
        p = k.find(rel, prefer=prefer)
        if p is None:
            raise BossError("KH2 file missing: %s (in %s)" % (rel, kh2))
        with open(p, "rb") as f:
            return f.read()

    mdlx = k.find("obj/%s.mdlx" % OBJ, prefer=prefer)
    # fix round 1: his attack rows (collision rows of type 6, DATA <OBJ>.mdlx BAR type 23, file order: (group = the part a
    # range trigger 10 / 33 names, type, shape, bone, x, y, z, ph, r, h); builder/gmod/bossdata.py makes the windows' shapes
    cols = [list(r) for r in kbreach.col_rows(mdlx)] if mdlx else []
    hurt = hurt_rows(mdlx) if mdlx else []   # where he is hit (bossodd work round 3)
    aim = hurt_rows(mdlx, AIM_TYPE)[:1] if mdlx else []   # where he is aimed at (D-BOSS-55)
    cols = [r for r in cols if r[1] == kbreach.ATTACK_TYPE]
    reactions = reaction_rows(mdlx) if mdlx else []
    try:
        bdx = bdxextract.extract(read("obj/%s.mdlx" % OBJ))
    except ValueError as e:
        raise BossError("%s.mdlx: %s" % (OBJ, e))
    mset = read("obj/%s.mset" % OBJ)
    d1, d2 = {}, {}
    set1, nested = motion_set(mset, 1, d1)
    set2, _ = motion_set(nested_entry(mset, HOOK), 2, d2)
    for s, r in set2.items():   # the same bytes as set 1's slot: the body bake keeps one pose of it (boss_<name> pose_2)
        if d1.get(s) == d2[s]:
            r["same"] = True
    captures = capture_rows(mset, nested, HOOK)
    set2_file, _ = motion_set(read("obj/%s.mset" % SET2), 2)
    if not same_set(set2, set2_file):
        raise BossError("%s.mset entry %d and %s.mset differ" % (OBJ, HOOK, SET2))
    kb = {h: motion_set(read("obj/%s.mset" % n), 1)[0] for h, n in KEYBLADES.items()}
    ally = {}
    for h, n in KEYBLADES.items():   # its effect file missing: it has no effects, it still fights
        p = k.find("obj/%s.a.us" % n, prefer=prefer)
        el = {}
        if p:
            with open(p, "rb") as f:
                el = paxlife.elements(f.read())
        p = k.find("obj/%s.mdlx" % n, prefer=prefer)
        ai = b""
        if p:
            with open(p, "rb") as f:
                try:
                    ai = bdxextract.extract(f.read())
                except ValueError as err:   # costs only that blade (no script: it does not fight for Sora)
                    print("WARNING boss roxas: %s.mdlx: %s" % (n, err))
        ally[h] = {"model": n, "id": ALLY_ID[h], "motions": kb[h], "el": el, "ai": ai.hex()}   # its own script: moves it, shows it, its ribbon
    battle = read("00battle.bin")
    rows = enmp(battle)
    sheets = {}
    for mode, rid in SHEETS.items():
        if rid not in rows:
            raise BossError("00battle enmp has no row %d" % rid)
        sheets[mode] = rows[rid]
    scan = script_scan(bdx, calls or bdxscan.read_calls())
    if HOOK not in scan["hooks"]:
        raise BossError("his script never hooks set %d (hooks %s)" % (HOOK, scan["hooks"]))
    have = set(set1) | set(set2)
    missing = sorted(s for s in scan["motion_slots"] if s not in have)
    sets = [set1, set2] + list(kb.values())
    se = scan["se"] + sorted(set().union(*(trig_ids(r, "se") for r in sets)) - set(scan["se"]))
    aus = read("obj/%s.a.us" % OBJ)
    msn = k.find(MISSION, prefer=prefer)
    if msn:
        with open(msn, "rb") as f:
            msn = f.read()
    bank = seb_bank(aus)
    kb_bank = {}
    for h, n in KEYBLADES.items():   # DATA: neither file has a type-31 entry, so a 500xxx id stays se500's (EXE)
        p = k.find("obj/%s.a.us" % n, prefer=prefer)
        kb_bank[h] = None
        if p:
            with open(p, "rb") as f:
                kb_bank[h] = seb_bank(f.read())
    t = {
        "v": 1, "obj": OBJ, "pkg": pkg,
        "ai": {"bytes": len(bdx), "name": bdxscan.load(bdx).name},
        "motions": set1, "motion_sets": {HOOK: set2}, "nested": nested,
        "script": dict(scan, missing=missing),
        "sheets": sheets, "lv": lvpm(battle), "patn": patn(battle), "btl_bits": BTL_BITS,
        "atkp_ids": sorted(set(scan["atkp"]).union(ALLY_ATKP, *(trig_ids(r, "atkp") for r in sets))),
        "cmd_ids": sorted(set(scan["cmd"]) | set(scan["react_cmd"]) | set().union(*(trig_ids(r, "cmd") for r in sets))
                          | {r[1] for r in reactions}),
        "sounds": {"se": sorted(set(se)), "banks": sorted({x // 1000 for x in se if x // 1000 != SE_WEAPON_BANK}),
                   "seb": bank, "voice": {"bank": VOICE, "cues": sorted(trig_ids(set1, "voice") | trig_ids(set2, "voice"))}},
        "fx": {"pax": "%s.a.us" % OBJ, "ids": sorted(x for x in trig_ids(set1, "fx") | trig_ids(set2, "fx") | set(scan["fx"]) if x >= 0),   # -1 = no effect (GUESS: frame triggers with an empty caster)
               "script": scan["fx"], "kb": {h: sorted(trig_ids(r, "fx")) for h, r in kb.items()},
               "el": paxlife.elements(aus, late=FX_TAIL_AT)},
        "keyblades": {h: {"model": n, "slots": sorted(kb[h])} for h, n in KEYBLADES.items()},
        "ally": ally,
        "cols": cols, "hurt": hurt, "aim": aim,
        # plan 5 Task 7: builder/gmod/sounddata.py boss_section (gen/sounds.lua boss.<name>)
        "snd": {"bank": bank, "voice": VOICE, "kb": kb_bank, "se": sorted(set(se)), "trig": sound_triggers(set1, set2, captures)},
        "captures": captures, "reactions": reactions, "cams": cams(aus),
        "finish": finish(msn, battle), "gameover": gameover(battle),
    }
    return bdx, t


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.strip().splitlines()[0])
    ap.add_argument("--kh2", required=True)
    ap.add_argument("--pkg", default="kh2_fifth")
    ap.add_argument("--json", required=True)
    ap.add_argument("--bdx", required=True)
    a = ap.parse_args(argv)
    try:
        bdx, t = build(a.kh2, a.pkg)
    except (BossError, OSError, ValueError, KeyError, struct.error) as e:
        print("boss roxas: %s" % (e or type(e).__name__))
        return 1
    for p in (a.json, a.bdx):
        os.makedirs(os.path.dirname(os.path.abspath(p)), exist_ok=True)
    with open(a.bdx, "wb") as f:
        f.write(bdx)
    with open(a.json, "w", encoding="utf-8", newline="\n") as f:
        json.dump(t, f, indent=None, separators=(",", ":"), sort_keys=True)
    s = t["script"]
    print("boss roxas: ai %d bytes, set 1 %d motions, set %d %d motions, script slots %s (missing %s, %d of %d sites computed), "
          "sheets %s, atkp %d, cmd %s, se %d, fx %d" % (
              len(bdx), len(t["motions"]), HOOK, len(t["motion_sets"][HOOK]), s["motion_slots"], s["missing"],
              s["motion_dynamic"], s["motion_sites"], {m: r["id"] for m, r in t["sheets"].items()}, len(t["atkp_ids"]),
              t["cmd_ids"], len(t["sounds"]["se"]), len(t["fx"]["ids"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
