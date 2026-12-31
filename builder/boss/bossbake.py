"""A boss's AI bytes and his tables from the player's own KH2 files, for any row of builder/boss/roster.py (plan 3 Task 1 made it for Roxas).

  python -I builder/boss/bossbake.py --boss <name> --kh2 <extract root> [--pkg <pkg>] --json <out.json> --bdx <out.bdx>

Run by the sorabuild steps boss_<name> (builder/sorabuild/steps/bakes.py), which also bakes his body with sorabake.
Reads (PC extract or the PS2 files unpacked into the PC layout; the same names; obj, hook, .. = his row):
  <pkg>/original/obj/<obj>.mdlx           his AI script = the BAR entry of type 3 (builder/boss/bdxextract.py)
  <pkg>/original/obj/<mset>.mset          motion set 1 (mset = his row's, mostly <obj>); its entry <hook> = set 2 (a nested BAR, type 20)
  <pkg>/original/obj/<set2>.mset          set 2 as its own file (checked against that entry: same slots, same lengths)
  obj/<hands>.mset                        his weapons' motions (attack rows, sounds, effects they name)
  obj/<kin>.mdlx, .a.us, their .mset      the things with a script of their own that his script makes (roster `kin`)
  obj/W_EX010.mdlx                        only with `blade` windows: the collision rows of the Keyblade that Sora throws
  obj/<obj>.a.us                          his effect / sound file (the SE bank number of its type-31 entry; its PAX elements:
                                          builder/boss/paxlife.py; its camera motions: builder/boss/evcam.py)
  <mission>                               his mission: the camera of the fight's start (`start`: the event's name, D-BOSS-32) and of the scene when he is beaten (evcam.py, D-BOSS-70; the other
                                          half is in 00battle.bin). 37 missions hold the same bytes as Roxas'
  00battle.bin                            enmp rows <sheets>, lvpm (the level rows), patn (reaction patterns), re_gameover
                                          (the camera of a beaten Sora: D-BOSS-80)
Writes the .bdx bytes as they are and one JSON (contract: builder/gmod/bossdata.py, which makes gen/boss_<name>.lua).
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
from boss import bdxextract, bdxscan, evcam, evtrail, mobs, paxlife, roster, scenes  # noqa: E402
from gmod import kbreach  # noqa: E402
import kh2bin  # noqa: E402

# what a weapon of a boss hits with when it fights for Sora (D-BOSS-55), by its object id (roster ally_ids). DATA Roxas' script's table L39735 /
# L40661 (which of Sora's motions they answer, and with what): the same rows for both
ALLY_ATKP = dict.fromkeys((2386, 2387), (1937, 1938, 1959, 1963, 1964))
ENMP_ROW = struct.Struct("<46H")       # PUBLIC (OpenKH Enmp): Id, Level, Health[32], MaxDamage, MinDamage, weakness[7],
                                       # Experience, Prize, BonusLevel; read as EXE reads it (+0x44 / +0x46 = w44 / w46)
LVPM_ROW = struct.Struct("<6H")        # EXE: level L = the 12-byte row L - 1, no header (DATA 99 rows)
BLADE = "W_EX010"                      # the Kingdom Key: whose collision rows a Keyblade thrown in a capture hits with
LEVELS = 99                            # DATA 00battle lvpm: 99 level rows of 12 bytes (no header)
PATN_ROW = 0x20                        # DATA 00battle patn: header (version, count), rows of 0x20 B = byte 0 the pattern bit,
                                       # bytes 1..31 the new reaction kind by the hit's own kind (255 = keep); EXE
                                       # walks them in file order (loaded EXE) (plan 4 Task 1)
HURT_TYPE = 2   # a collision row an attack of others is tested on (EXE: the list obj+0x640)
GUARD_TYPE = 13   # what stops an attack while its group is on (EXE: every frame a guard out of each such row, its word at +2 = the attack row): the Large Body's belly
R_GROUP_ON = 4                         # range trigger: a collision group on [group]
AIM_TYPE = 3    # his target part: where others aim at him (EXE; DATA B_EX390.mdlx row 2: bone 118)
BTL_BITS = 2                           # EXE: obj+0x6C8 bit 1, ORed by the battle-character constructor EXE, called by
                                       # the battle-object constructor EXE whose class table EXE holds the hit
                                       # handler EXE that fires his trigger 6 (behaviour.md (b) 1 Fix 5): the act
                                       # interrupt, the karma-drain pause and range 22 / 36 / 37 (plan 4 Task 1)
# frame / range trigger types (PUBLIC OpenKH motion triggers; builder/sorabuild/sounds/mine/mine_actors.py reads them so)
F_EFFECT, F_SE, F_VOICE = 1, 8, 13     # effect caster [element], play sound [bank, cue], voice [cue]
F_STEP, F_VOICE2, STEP0 = 2, 14, 16    # footstep [kind] = se705 #kind + 16, voice [vtbl row] (mine_actors.py): in Sora's halves only (DATA)
R_ATTACK = (10, 33)                    # attack windows [atkp id, group(, n)]
R_TRAIL, WEAPON_BANK = 12, 500         # the weapon's trail of light (EXE case 0xC); the bank a Keyblade's sounds are named in
R_REACT = 20                           # reaction command window [cmd id] (builder/gmod/msetraw.py)
SE_WEAPON_BANK = 500                   # a play-sound bank of 500 = the hand's weapon bank (mine_actors.se_of)
# engine calls whose argument is a number of his tables (name, 0-based argument): the script's own literals
MOTION_CALLS = (("trap_sysobj_motion_start", 1), ("trap_sysobj_motion_change", 1), ("trap_sysobj_motion_push", 1),
                ("trap_sysobj_motion_frame_start", 1))   # (h, slot, ...) EXE
# (plan 3 Task 4 carry 4: all four read the slot from param_1[2] = argument 1 (arguments 8 bytes apart) and hand it to the
# motion start / change / push as is; a computed site's value is the script's own arithmetic, counted in motion_dynamic)
ATTACK_CALL = ("trap_attack_new", 1)   # (obj, atkp id, group, sub) EXE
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


SORA_HALF = "001"                      # the name of a half begins with whose body it is for: DATA 0010 = P_EX100's 228 bones, 0200 = the lion's 133 (P_LK100), 0140 = 229, 0270 = 238


class BossError(Exception):
    pass


def gfr(mo):
    """(len, loop_top, start, frames) in GFR (60 Hz) from an interpolated motion's header: FrameStart / FrameEnd /
    FramesPerSecond / FrameReturn (DATA), x 60 / fps as sorabake does (s91 FPSFIX). loop_top = len: no loop (it holds).
    A raw motion (Larxene's set 161) has its length in GFR itself, and its first pose is its start whatever FrameStart says (EXE,
    EXE). A type nobody knows: ValueError"""
    if kh2bin.is_raw(mo):
        length, fs, fe, fps, fr = kh2bin.raw_info(mo)
        top = int(round((fr - fs) * 60.0 / fps)) if fr < fe else length
        return length, max(0, min(top, length)), 0, length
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
        try:
            length, top, start, total = gfr(mo)
        except ValueError as err:
            raise BossError("motion %d (%s): %s" % (i, nm, err))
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


def capture_rows(data, nested, skip, blade=None, keyhalf=None):
    """{slot: row} of the nested entries that are another object's motions (plan 3 Task 5: his file's AR10 / AR11 / AR12 /
    AR22 / AR20 at 252..256 = Sora's halves of his reaction commands, DATA; his script captures the player into them):
    each is a BAR of anb entries; DATA: two non-empty, "0010" (with the triggers) and "0011" (the same length, no triggers).
    GUESS-light: the first one is the one KH2 plays (which variant KH2 picks, by the player's form or costume, was not
    traced); "variants" = how many there were. skip = the hooked set's entry (Roxas: 161; None = there is none).
    blade_ft = the sounds of the blade's half (frame trigger 8), if it has any and the row names it (build() puts them among the capture's own).
    blade = {slot: entry of its inner file} (roster `blade`): that entry is the Keyblade's half, the weapon's own motion while he holds Sora;
    its attack windows (Axel's 252: Burst Frontier's throw) come as "blade" = [[type, start, stop, [atkp id, part]]], none = no key.
    keyhalf = the same for a Keyblade that stays in his hand (roster `keyhalf`): "key" = {"trail": [[start, stop]], "guard": its attack windows as
    in "blade", "se": [[GFR, cue of the weapon's own bank (500)]]}"""
    out = {}
    top = kh2bin.bar(data)
    for slot, nm in sorted(nested.items()):
        if slot == skip:
            continue
        rows, _ = motion_set(top[slot][2], 0)
        if not rows:
            raise BossError("capture entry %d (%s): no motion" % (slot, nm))
        out[slot] = dict(rows[min(rows)], variants=len(rows))
        if slot in (blade or {}):
            if blade[slot] not in rows:
                raise BossError("capture entry %d (%s): no blade's half at %d" % (slot, nm, blade[slot]))
            wins = [r for r in rows[blade[slot]]["rg"] if r[0] in R_ATTACK and len(r[3]) > 1]
            if wins:
                out[slot]["blade"] = wins
            snd = [r for r in rows[blade[slot]]["ft"] if r[0] == F_SE]
            if snd:
                out[slot]["blade_ft"] = snd
        if slot in (keyhalf or {}):
            half = rows.get(keyhalf[slot])
            if half is None:
                raise BossError("capture entry %d (%s): no Keyblade's half at %d" % (slot, nm, keyhalf[slot]))
            out[slot]["key"] = {"trail": [[a, b] for ty, a, b, _p in half["rg"] if ty == R_TRAIL],
                                "guard": [r for r in half["rg"] if r[0] in R_ATTACK and len(r[3]) > 1],
                                "se": [[f, p[1]] for ty, f, p in half["ft"] if ty == F_SE and len(p) > 1 and p[0] == WEAPON_BANK]}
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


def guard_rows(path, set1, base):
    """the type 13 rows (as hurt_rows) whose group is ever on: always (base = groups_on's word) or by a range trigger of a motion. The Creeper has five in groups 5 and 6
    that nothing of its own switches on (DATA M_EX880.mset, .bdx)"""
    on = {p[0] for r in set1.values() for ty, _a, _b, p in r["rg"] if ty == R_GROUP_ON and p}
    return [r for r in hurt_rows(path, GUARD_TYPE) if r[0] in on or base >> r[0] & 1]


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


def groups_on(path):
    """the collision groups that are on without any motion or script, a bit each: the word at +4 of his collision table (EXE reads it
    where neither names the group). DATA B_EX390.mdlx 1 = group 0, B_EX110_LV99.mdlx EXE = 0, 1, 21"""
    with open(path, "rb") as f:
        d = f.read()
    return next((struct.unpack_from("<I", e, 4)[0] for t, _nm, e in kh2bin.bar(d) if t == 23), 1)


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
    """the SE bank number of an .a.us (type-31 entry, u16 at +8; mine_actors.py); None without one. The PC's entry is a stub, "ORIGIN": the number
    is at +0xC there, and at +8 in most (B_EX390.a.us), but 0 in B_EX110_LV99.a.us (DATA)"""
    for t, _nm, e in kh2bin.bar(aus):
        if t == 31 and len(e) >= 10:
            n = struct.unpack_from("<H", e, 8)[0]
            return struct.unpack_from("<H", e, 12)[0] if not n and e[:6] == b"ORIGIN" and len(e) >= 14 else n
    return None


def cams(aus, name):
    """his camera motions by name (builder/boss/evcam.py); a file that cannot be read costs only them"""
    try:
        return evcam.cameras(kh2bin.bar(aus))
    except (ValueError, struct.error) as e:
        print("WARNING boss %s: his camera motions cannot be read (%s): left out" % (name, e))
        return {}


def finish(mission, battle, name):
    """[his mission's re_deadboss, 00battle.bin's re_deadboss2] (evcam.parse), the two events of a beaten boss in their order; without
    one of them, or with one that cannot be read: [] (costs only these cameras). mission None = no such file"""
    try:
        got = [evcam.named(kh2bin.bar(b), n) if b else None for b, n in ((mission, "re_deadboss"), (battle, "re_deadboss2"))]
    except (ValueError, struct.error) as e:
        got = [None]
        print("WARNING boss %s: the cameras of his defeat cannot be read (%s): left out" % (name, e))
    return got if all(got) else []


def start(mission, stem, name):
    """his mission's start scene (evcam.scene); None: no such file or event, or one that cannot be read (costs only this scene)"""
    try:
        bar = kh2bin.bar(mission) if mission and stem else None
        out = evcam.scene(bar, stem) if bar else None
    except (ValueError, struct.error) as e:
        print("WARNING boss %s: the camera of the fight's start cannot be read (%s): left out" % (name, e))
        return None
    if out and "smear" in out:
        try:
            t = evtrail.trail(bar)
            if t:
                out["trail"] = t
        except ValueError as e:
            print("WARNING boss %s: the trail of the fight's start cannot be read (%s): an even blur instead" % (name, e))
    return out


def gameover(battle, name):
    """00battle.bin's re_gameover (evcam.parse): the camera of a beaten Sora (D-BOSS-80); a mission's own one would win (EXE), his has none.
    None: no such event, or one that cannot be read"""
    try:
        return evcam.named(kh2bin.bar(battle), "re_gameover")
    except (ValueError, struct.error) as e:
        print("WARNING boss %s: the camera of Sora's defeat cannot be read (%s): left out" % (name, e))
        return None


def sound_triggers(set1, set2, captures, name, hook):
    """{motion name: {"len", "loop_top", "rows": [[GFR, kind, id]]}} by GFR (plan 5 Task 7), motions with a sound only. kind "se"
    (id = bank x 1000 + cue), "voice" (cue of his bank); Sora's halves (captures) also "step" (se705 cue) and "row" (vtbl row, his own
    voice). Names: <name>_<slot>, a set-2 slot of its own <name>_<slot>_<hook>, a capture <name>_cap<slot> (gmod/bosscap.py seq_name)"""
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
        rows += [[f, "swing", i] for f, i in (r.get("key") or {}).get("se", [])]   # his own Keyblade's (EXE)
        if rows:
            out[key] = {"len": r["len"], "loop_top": r["loop_top"], "rows": sorted(rows, key=lambda x: x[0])}
    for s, r in set1.items():
        put("%s_%d" % (name, s), r)
    for s, r in set2.items():
        if not r.get("same"):
            put("%s_%d_%d" % (name, s, hook), r)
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


def kin_table(obj, k, prefer, read, calls):
    """the tables of an object that a boss's script makes and that runs a script of its own (roster `kin`): as his, by the same names"""
    path, who = k.find("obj/%s.mdlx" % obj, prefer=prefer), roster.KIN[obj]
    try:
        ai = bdxextract.extract(read("obj/%s.mdlx" % obj))
    except ValueError as e:
        raise BossError("%s.mdlx: %s" % (obj, e))
    mset = read("obj/%s.mset" % who.mset)
    motions, nested = motion_set(mset, 1)
    return {"model": obj, "id": who.id, "ai": ai.hex(), "motions": motions, "captures": capture_rows(mset, nested, None), "script": script_scan(ai, calls),
            "cols": [list(r) for r in kbreach.col_rows(path) if r[1] == kbreach.ATTACK_TYPE], "hurt": hurt_rows(path), "aim": hurt_rows(path, AIM_TYPE)[:1], "reactions": reaction_rows(path),
            "groups0": groups_on(path), "el": paxlife.elements(read("obj/%s.a.us" % obj))}


def build(row, kh2, pkg, calls=None, more=None):
    """row = one of roster.BOSSES -> (bdx bytes, table dict); BossError on anything missing or odd. more (a dict) gets "mset": his motion set with those of his
    arrival and farewell behind its own (boss/scenes.py), when he has them"""
    name, hook = roster.name_of(row), row.hook
    k = kh2bin.Kh2(kh2)
    prefer = (pkg, "kh2_sixth", "kh2_first", "kh2_fifth")

    def read(rel):
        p = k.find(rel, prefer=prefer)
        if p is None:
            raise BossError("KH2 file missing: %s (in %s)" % (rel, kh2))
        with open(p, "rb") as f:
            return f.read()

    mdlx = k.find("obj/%s.mdlx" % row.obj, prefer=prefer)
    # fix round 1: his attack rows (collision rows of type 6, DATA <OBJ>.mdlx BAR type 23, file order: (group = the part a
    # range trigger 10 / 33 names, type, shape, bone, x, y, z, ph, r, h); builder/gmod/bossdata.py makes the windows' shapes
    cols = [list(r) for r in kbreach.col_rows(mdlx)] if mdlx else []
    hurt = hurt_rows(mdlx) if mdlx else []   # where he is hit (bossodd work round 3)
    aim = hurt_rows(mdlx, AIM_TYPE)[:1] if mdlx else []   # where he is aimed at (D-BOSS-55)
    cols = [r for r in cols if r[1] == kbreach.ATTACK_TYPE]
    reactions = reaction_rows(mdlx) if mdlx else []
    try:
        bdx = bdxextract.extract(read("obj/%s.mdlx" % row.obj))
    except ValueError as e:
        raise BossError("%s.mdlx: %s" % (row.obj, e))
    mset = read("obj/%s.mset" % roster.mset(row))
    d1, d2 = {}, {}
    def loose(rel):   # (not an object's file: another package)
        p = k.find(rel)
        if p is None:
            return None
        with open(p, "rb") as f:
            return f.read()

    coming, longer = scenes.bake(name, loose, mset)
    set1, nested = motion_set(longer or mset, 1, d1)
    if coming and any(r[1] not in set1 for t in (coming["arrive"], coming["leave"]) for r in t["him"]):
        raise BossError("the motions of his arrival cannot be read")
    if longer and more is not None:
        more["mset"] = longer
    set2 = {} if hook is None else motion_set(nested_entry(mset, hook), 2, d2)[0]
    for s, r in set2.items():   # the same bytes as set 1's slot: the body bake keeps one pose of it (boss_<name> pose_2)
        if d1.get(s) == d2[s]:
            r["same"] = True
    if roster.is_mob(name):   # (what its script never starts is no sequence on Sora's bodies: mobs.py CAPTURES)
        halves = {s: n for s, n in nested.items() if s in mobs.CAPTURES[name]}
    else:
        halves = nested
    captures = capture_rows(mset, halves, hook, row.blade, row.keyhalf)
    for s, r in captures.items() if roster.is_mob(name) else ():
        if r["name"][:3].isdigit() and r["name"][:3] != SORA_HALF:
            raise BossError("capture entry %d: %s is for another body than Sora's own" % (s, r["name"]))
    sounding = {s: dict(r, ft=r["ft"] + r.pop("blade_ft", [])) for s, r in captures.items()}   # as they are heard: Sora's half and the blade's
    chain = {}   # only what this boss has: Roxas' table stays as it was
    if mdlx and groups_on(mdlx) != 1:
        chain["groups0"] = groups_on(mdlx)
    guards = guard_rows(mdlx, set1, groups_on(mdlx)) if mdlx and roster.is_mob(name) else []   # (Roxas has one too, 1819: his guard is core/bossrun.lua's own)
    if guards:
        chain["guards"] = guards
    thrown = [w for c in captures.values() for w in c.get("blade", []) + (c.get("key") or {}).get("guard", [])]
    if thrown:   # the blade's own attack rows: the Kingdom Key's; part 4 is the same in every Keyblade of Sora's (DATA W_EX010*.mdlx, 29 files)
        p = k.find("obj/%s.mdlx" % BLADE, prefer=prefer)
        if p is None:
            raise BossError("KH2 file missing: obj/%s.mdlx (in %s)" % (BLADE, kh2))
        chain["blade_cols"] = [list(r) for r in kbreach.col_rows(p) if r[1] == kbreach.ATTACK_TYPE and r[0] in {w[3][1] for w in thrown}]
    if row.set2 and not same_set(set2, motion_set(read("obj/%s.mset" % row.set2), 2)[0]):
        raise BossError("%s.mset entry %d and %s.mset differ" % (roster.mset(row), hook, row.set2))
    kb = {h: motion_set(read("obj/%s.mset" % n), 1)[0] for h, n in row.hands.items()}
    ally = {}
    for h, n in row.hands.items():   # its effect file missing: it has no effects, it still fights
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
                    print("WARNING boss %s: %s.mdlx: %s" % (name, n, err))
        ally[h] = {"model": n, "id": row.ally_ids[h], "motions": kb[h], "el": el, "ai": ai.hex()}   # its own script: moves it, shows it, its ribbon
        if row.ally_ids[h] not in ALLY_ATKP:
            print("WARNING boss %s: what his %s weapon (object %d) hits with is not known: no attack rows of it (bossbake.py ALLY_ATKP)" % (name, h, row.ally_ids[h]))
    battle = read("00battle.bin")
    rows = enmp(battle)
    sheets = {}
    for mode, rid in row.sheets.items():
        if rid not in rows:
            raise BossError("00battle enmp has no row %d" % rid)
        sheets[mode] = rows[rid]
    calls = calls or bdxscan.read_calls()
    scan = script_scan(bdx, calls)
    kin = {n: kin_table(o, k, prefer, read, calls) for n, o in row.kin.items()}
    if kin:
        chain["kin"] = kin
    if hook is not None and hook not in scan["hooks"]:
        raise BossError("his script never hooks set %d (hooks %s)" % (hook, scan["hooks"]))
    have = set(set1) | set(set2)
    missing = sorted(s for s in scan["motion_slots"] if s not in have)
    sets = [set1, set2] + list(kb.values()) + [r[k] for r in kin.values() for k in ("motions", "captures")]
    held = [captures] if roster.is_mob(name) else []   # (Sora's halves of a boss's commands name no row of their own: DATA)
    se = scan["se"] + sorted(set().union(*(trig_ids(r, "se") for r in sets), *(r["script"]["se"] for r in kin.values())) - set(scan["se"]))
    aus = read("obj/%s.a.us" % row.obj)
    msn = row.mission and k.find(row.mission, prefer=prefer)   # (a Heartless or a Nobody has none)
    if msn:
        with open(msn, "rb") as f:
            msn = f.read()
    opening = start(msn, row.start, name)
    if opening:
        chain["start"] = opening
    bank = seb_bank(aus)
    kb_bank = {}
    for h, n in row.hands.items():   # DATA: neither file has a type-31 entry, so a 500xxx id stays se500's (EXE)
        p = k.find("obj/%s.a.us" % n, prefer=prefer)
        kb_bank[h] = None
        if p:
            with open(p, "rb") as f:
                kb_bank[h] = seb_bank(f.read())
    el = paxlife.elements(aus, late=row.tail_late)
    if coming and scenes.FX in el:
        raise BossError("he has an effect %d of his own" % scenes.FX)
    if coming:
        chain.update(arrive=coming["arrive"], leave=coming["leave"])
        el[scenes.FX] = coming["row"]
        se = [*se, *(coming[k]["se"][1] for k in ("arrive", "leave") if "se" in coming[k])]
    shared = {r["se"] for r in el.values() if 0 < r["se"] < 1000}   # (the bank for everything, se000: the enemies' coming, leaving and end)
    t = {
        "v": 1, "obj": row.obj, "pkg": pkg,
        "ai": {"bytes": len(bdx), "name": bdxscan.load(bdx).name},
        "motions": set1, "motion_sets": {} if hook is None else {hook: set2}, "nested": nested,
        "script": dict(scan, missing=missing),
        "sheets": sheets, "lv": lvpm(battle), "patn": patn(battle), "btl_bits": BTL_BITS,
        "atkp_ids": sorted(set(scan["atkp"]).union(row.atkp, *(r["script"]["atkp"] for r in kin.values()), *(ALLY_ATKP.get(i, ()) for i in row.ally_ids.values()), *(trig_ids(r, "atkp") for r in sets + held), {w[3][0] for w in thrown}, {r[10] for r in guards})),
        "cmd_ids": sorted(set(scan["cmd"]) | set(scan["react_cmd"]) | set().union(*(trig_ids(r, "cmd") for r in sets + held))
                          | {r[1] for r in reactions} | {i for r in kin.values() for i in r["script"]["cmd"] + r["script"]["react_cmd"] + [x[1] for x in r["reactions"]]}),
        "sounds": {"se": sorted(set(se)), "banks": sorted({x // 1000 for x in se if x // 1000 != SE_WEAPON_BANK}),
                   "seb": bank, "voice": {"bank": row.voice, "cues": sorted(trig_ids(set1, "voice") | trig_ids(set2, "voice"))}},
        "fx": {"pax": "%s.a.us" % row.obj, "ids": sorted(x for x in trig_ids(set1, "fx") | trig_ids(set2, "fx") | set(scan["fx"]) if x >= 0),   # -1 = no effect (GUESS: frame triggers with an empty caster)
               "script": scan["fx"], "kb": {h: sorted(trig_ids(r, "fx")) for h, r in kb.items()},
               "el": el},
        "keyblades": {h: {"model": n, "slots": sorted(kb[h])} for h, n in row.hands.items()},
        "ally": ally,
        "cols": cols, "hurt": hurt, "aim": aim,
        # plan 5 Task 7: builder/gmod/sounddata.py boss_section (gen/sounds.lua boss.<name>)
        "snd": {"bank": bank, "voice": row.voice, "kb": kb_bank, "se": sorted(set(se) | shared | {i for i in trig_ids(sounding, "se") if roster.is_mob(name)}),
                "trig": dict(sound_triggers(set1, set2, sounding, name, hook),
                             **{s: x for n, r in kin.items() for s, x in sound_triggers(r["motions"], {}, r["captures"], "%s_%s" % (name, n), None).items()})},
        "captures": captures, "reactions": reactions, "cams": cams(aus, name),
        "finish": finish(msn, battle, name), "gameover": gameover(battle, name),
        **chain,
    }
    return bdx, t


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.strip().splitlines()[0])
    ap.add_argument("--boss", required=True, choices=tuple(roster.BOSSES))
    ap.add_argument("--kh2", required=True)
    ap.add_argument("--pkg", help="default: his row's")
    ap.add_argument("--json", required=True)
    ap.add_argument("--bdx", required=True)
    ap.add_argument("--mset", help="his motion set with two more behind its own; the file is there only when he has them")
    a = ap.parse_args(argv)
    row = roster.BOSSES[a.boss]
    try:
        more = {}
        bdx, t = build(row, a.kh2, a.pkg or row.pkg, more=more)
    except (BossError, OSError, ValueError, KeyError, struct.error) as e:
        print("boss %s: %s" % (a.boss, e or type(e).__name__))
        return 1
    for p in (a.json, a.bdx):
        os.makedirs(os.path.dirname(os.path.abspath(p)), exist_ok=True)
    with open(a.bdx, "wb") as f:
        f.write(bdx)
    if a.mset and os.path.exists(a.mset):
        os.remove(a.mset)   # never an older bake's
    if a.mset and "mset" in more:
        with open(a.mset, "wb") as f:
            f.write(more["mset"])
    with open(a.json, "w", encoding="utf-8", newline="\n") as f:
        json.dump(t, f, indent=None, separators=(",", ":"), sort_keys=True)
    s = t["script"]
    print("boss %s: ai %d bytes, set 1 %d motions%s, script slots %s (missing %s, %d of %d sites computed), "
          "sheets %s, atkp %d, cmd %s, se %d, fx %d" % (
              a.boss, len(bdx), len(t["motions"]), "".join(", set %d %d motions" % (n, len(r)) for n, r in t["motion_sets"].items()), s["motion_slots"], s["missing"],
              s["motion_dynamic"], s["motion_sites"], {m: r["id"] for m, r in t["sheets"].items()}, len(t["atkp_ids"]),
              t["cmd_ids"], len(t["sounds"]["se"]), len(t["fx"]["ids"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
