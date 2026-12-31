"""A boss's gen table (plan 3 Task 1): a bake's out/boss/<name>/{<name>.json, ai.bdx} + params/{atkp,cmd}.json ->
lua/kh2sora/gen/boss_<name>.lua (KH2-derived, git-ignored; read by the server: sv_boss.lua turns it into a boss def).

  return {
    v = 1, name, obj,
    ai = "<the .bdx bytes as they are>",                     DATA <obj>.mdlx BAR entry type 3 (builder/boss/bdxextract.py)
    motions = {[slot] = {len =, loop_top =, set = 1, name =, rg = {{type, a, b, {p..}}..}, ft = {{type, gfr, {p..}}..}}},
    motion_sets = {[161] = {[slot] = {.., set = 2}}},       the hooked set (Roxas: motion_hook(obj, 161)), looked up first (EXE
                                                            EXE, core/bossobj.lua motion_len)
        len / loop_top: GFR from FrameEnd / FrameReturn (DATA mset, x 60 / fps as sorabake); loop_top = len: no loop
        rg / ft: the motion's range / frame triggers as the mset has them (DATA)
        root = {x, y, z, yaw}: 0-based by GFR (len + 1 keys), the motion's root move from GFR 0 (KH cm, +x left, +y up,
            +z forward; yaw rad): DATA the bake's motion.bin / motion_2.bin (sorabake takes it out of the pose bake);
            KH2 moves the object by it (EXE, core/bossobj.lua). Only slots that move (plan 3 Task 4)
        hits = [{start, stop, atkp, group, n, shapes}]: (fix round 1) the motion's attack windows, range triggers 10 [atkp,
            part] / 33 [atkp, part, n] (DATA mset; n = -1 for 10), GFR start <= f < stop, stop -1 = to the end (EXE
            EXE); shapes = the part's attack rows (<name>.json "cols", DATA <obj>.mdlx type 6), file order: {kind 3
            sphere / 0 upright ellipsoid (EXE), r, h (= r for a sphere), and at = [x, ph - y, -z] for a row on
            0x4000 (his object, its feet: KH2 has y down and z back there) or track = {gfr: [x, y + ph, z]} for a row on a bone: the row's point through the
            bone's posed matrix at each GFR of the window (pose.bin / pose_2.bin; combatdata.bone_point; EXE /
            EXE)}; KH cm, +x left, +y up, +z forward of his object. Only motions with a window; none without "cols"
            (a bake made before fix round 1) or without the pose file
        body = {x, y, z}: 0-based by GFR, bone 0 inside the pose (pose.bin / pose_2.bin, DATA) minus its rest (set 1 slot 0
            GFR 0), same axes: where KH2 draws his body away from the object (no object movement in KH2: EXE reads
            only the root curve; p242 goes 27 m up). Only slots where it leaves by more than BODY_EPS (core/bossobj.lua
            body_off: the server's hurtbox follows it)
        hurt = {x, y, z, x, y, z, ..}: 0-based, every ball of the top `hurt` at GFR 0, then at GFR 1 .. len: its middle through the
            bone's posed matrix as a hit's track above, same axes. Every motion the pose files have (core/bossbody.lua)
    motions[slot].rc = {[i] = {x, y, z, ..}}                (D-BOSS-362) the middle of reactions[i], a row on a bone, from GFR 0, axes as hurt's (core/bossrun.lua
                                                            prompt_at): only bosses, only motions that have its group on
    motions[slot].bones = {[bone] = {x, y, z, ax, ay, az, ..}}   the bones of roster `ways` (Xigbar's muzzles): place and own x axis from GFR 0, axes as hurt's (core/bossobj.lua
                                                            key_point)
    motions[slot].aim = {x, y, z, ..}                       (D-BOSS-55) the middle of his target part (<boss>.json "aim", DATA
                                                            <obj>.mdlx type 3) from GFR 0, axes as hurt's (core/bossobj.lua aim)
    hurt = {{bone = "b178", r = 25, arg = 0}, ..},          (bossodd work round 3) the balls he is hit on, file order (<name>.json
                                                            "hurt", DATA <obj>.mdlx type 2; EXE);
                                                            arg = which flinch (bossbake.py hurt_rows; core/bossobj.lua hurt);
                                                            shape = 0, h = 25 too: no ball but an upright ellipsoid, h up and down (Dusk; EXE,
                                                            EXE, core/bossbody.lua)
    guards = {{bone = "b031", x, y, z, r, h, group, kind, atkp, angle}, ..},   what stops an attack while its collision group is on (DATA <obj>.mdlx type 13; EXE
                                                            EXE): the Large Body's belly (group 7). kind = a hit's: 3 ball (h = r), 0 upright ellipsoid; atkp = the row
                                                            of the guard, angle = that row's ReflectRange (degrees to each side). No such key = none that ever is on
    motions[slot].guard = {x, y, z, ..}                     their middles, as hurt
    captures = {[slot] = {len =, loop_top =, name =, rg =, ft =}},   (plan 3 Task 5) another object's motions in his file
                                                            (DATA his mset's nested AR entries 252..256: Sora's halves of
                                                            his reaction commands); his script captures the player into
                                                            them (core/bossobj.lua BossObj.capture: their ranges / triggers)
        key = {trail = {{start, stop}, ..}, guard = {{start, stop, atkp, shapes}, ..}}   the Keyblade's own half while it stays in his hand (roster keyhalf):
                                                            its trail of light and what it stops there (atkp type 2), balls in his own frame by GFR
        blade = [{start, stop, atkp, group, shapes}]        (Data Axel plan Task 4) the Keyblade Sora throws in it: the windows of its own
                                                            half; shapes = its attack rows (W_EX010.mdlx) as in hits, tracks in Sora's
                                                            frame from where the capture began, his root's move in them
        root = {x, y, z, yaw}                               as motions' root: where Sora goes in it. Only for the roster's capture_roots
    groups0 = 2097155,                                      his collision groups that are always on, a bit each (EXE); no
                                                            such key = 1, only group 0
    finish = {<as one of cams, + on = {{GFR, whom}..}>, <the same>},   (D-BOSS-70) the two camera events of his defeat, in order: his
                                                            mission's re_deadboss, 00battle.bin's re_deadboss2; {} = none
    gameover = <as one of cams> | {},                       (D-BOSS-80) the camera of a beaten Sora: 00battle.bin's re_gameover
    start = {<as one of cams>, home =, smear =},            (Data Axel plan Task 20) the camera of the fight's start scene, his mission's re_13;
                                                            home / smear = GFR from which the picture goes over to the player's own camera /
                                                            the trail runs (builder/boss/evcam.py). No such key: a build from before, or no event
    reactions = {{group =, cmd =, shape =, bone =, x =, y =, z =, ph =, r =, h =}},   (Task 5) his reaction collision rows
                                                            (DATA <obj>.mdlx type 5; EXE): the command is
                                                            offered while the group is on (range 4) and the player touches it
    cams = {["00"] = {len =, ease =, shots = {{first, last, {8 channels of {{time, curve, value, in, out}..}}}..}, fades = {{first, long,
        kind}..}}},                                         (bossodd work) the camera motions his script starts on the player he
                                                            holds (DATA <obj>.a.us type 0x16; fields: builder/boss/evcam.py)
    ally = {light = {id =, model =, ai = "<the .bdx of its own .mdlx>", motions = {[slot] = {len, loop_top, rg, ft, key}}, el = {..}}, dark = {..}},   (D-BOSS-55) his Keyblades as
                                                            objects of their own; id = the number his script makes them with; key =
                                                            {x, y, z, ax, ay, az, ..} from GFR 0: bone 2's place and its own x axis (pose; same
                                                            axes as hits); el as fx.el; a blade without a pose in the bake: left out
    kin = {claymore = {id =, model =, ai = "<the .bdx of its own .mdlx>", motions, captures, reactions, hurt, groups0, el}},   objects his script makes that have a script of
                                                            their own (roster `kin`: Saix's claymore), id = the number he makes them with; the rest as his own by
                                                            the same names (captures: Sora's halves in ITS motions, sequences <boss>_<kin>_cap<slot>, `root` only for
                                                            its capture_roots), el as fx.el; scaleparts = its model's, models/kh2sora/boss/<boss>_<kin>.mdl; their attack rows and commands are in his lists. No such key: he has none
    missing_slots = {..},                                   slots his script names that neither set has (DATA: 44 / 45,
                                                            his appear routine's other appear ways)
    sheets = {story = {id, level, hp = {32}, w44, w46, elem = {7}}, data = {..}}   DATA 00battle enmp rows (boss/roster.py sheets; Roxas 213 / 242)
    lv = {[level] = {hp %, str, def, w3, w4, w5}},          DATA 00battle lvpm (EXE reads the first 5)
    patn = {{bit, {new kind by hit kind + 1 (31), 255 = keep}}..},   DATA 00battle patn, file order (EXE; plan 4
                                                            Task 1); none in a bake made before it (one WARNING line)
    btl_bits = 2,                                           his battle bits obj+0x6C8 (EXE via EXE); 0 in
                                                            an old bake (no act interrupt, as before)
    atkp = {[id] = {power, react, ks1, ks2, flags, type, effect, sound, interval, drive, boost, revenge, refself,
                    refother, reflectrc, refmotion, sub, cgroup, subs = {[SubId] = {..}}}},   DATA 00battle atkp (params/atkp.json)
    cmd = {[id] = {execute, argument, ... (params/cmd.json columns, lower case)}},  DATA 03system cmd
    sounds = {se = {bank x 1000 + cue ..}, banks = {..}, seb =, voice = {bank =, cues = {..}}},   DATA (names only)
    fx = {pax =, ids = {..}, script = {..}, kb = {light = {..}, dark = {..}},  DATA (element numbers of his .a.us)
        el = {[id] = {loop =, total =, tail =, tail_src =, bound =, bone =, flags =, fade =, off =, rot =, scale =, delay =, se =,
            ps2_missing =}}},                               every element of it (plan 5 Task 1; fields and tags:
                                                            builder/boss/paxlife.py); none in a bake made before it (one
                                                            WARNING line; core/bossgen.lua refuses such a gen).
                                                            tail_src "rec" = from the loop-end tail the PC exe's effect
                                                            recording has of it (<bake>/fx/kh2_fx.json, plan 5 Task 3)
    keyblades = {light = {model =, slots = {..}}, dark = {..}},
    script = {reached, entries, motion_slots, motion_sites, motion_dynamic, missing, atkp, se, fx, hooks, cmd, react_cmd},
    scaleparts = {v = 1, scale = <GMod units per KH cm>, ref = {set, slot, frame} (the mesh's pose),   plan 3 Task 2, builder/gmod/actor.py
        models = {"boss/<name>", "boss/<name>_2"},                 models/kh2sora/<..>.mdl; the second is bonemerged on the first
        groups = {[id] = {name = "hide<id>", model, part, bodygroup, bones}},   a part KH2 scales to zero (all axes < 0.1, GUESS):
                                                                   SetBodygroup(bodygroup, on and 0 or 1) on that model
        events = {[slot] = {[GFR] = {{id, on}, ..}}},              set 1; GFR 0 states every group, later GFRs only changes
        soft = {[slot] = {b<bone> = {min, max, frames = {{first, last}, ..}, from, f}}},  scale Source cannot show (scale vs
                                                                   the mesh's); f = per-frame ManipulateBoneScale x, y, z from
                                                                   GFR `from` to the last soft frame (plan 3 Task 3, cl_boss.lua)
        parts = {[n] = {{model =, part =, bodygroup =}, ..}},      only a boss whose script or motions switch parts of him (roster `switched`; obj_show_part /
                                                                   obj_hide_part, frame triggers 26 / 27): SetBodygroup(bodygroup, shown and 0 or 1) on each
                                                                   of those models (part = which of `models`). All are shown until something hides them
        sets = {[161] = {events = .., soft = ..}}}                 set 2's own slots (sequence p<slot>_161)
        sequences: p<slot, 3 digits> (set 1) and p<slot>_161 (set 2's own slots; its `same` slots use set 1's)
  }
No bake data for the boss = an older gen file removed, one line, "none". A broken table raises (compile.write_boss turns it
into one `WARNING boss <name>: ...` line: that convert has no such boss; the rest of the convert stands).
"""
import json
import math
import os

from . import rootmotion, skrp
from .combatdata import _atkp_row
from .fxdata import boss_tails
from .huddata import Zero, lua
from boss import paxlife, roster, scenes  # noqa: E402  (builder/ is on sys.path: huddata puts it there)

DISC_PLAYER = "ppprec.py"         # kh2_fx.json "_meta.source" of a PS2-disc build: our own player's, not a recording
GEN_DIR = ("lua", "kh2sora", "gen")
REACTION_KEYS = ("group", "cmd", "shape", "bone", "x", "y", "z", "ph", "r", "h")   # builder/boss/bossbake.py reaction_rows


def gen_path(out, name):
    return os.path.join(out, *GEN_DIR, "boss_%s.lua" % name)


def bake_dir(bake, name):
    return os.path.join(bake, "out", "boss", name)


def clear_output(out, name):
    p = gen_path(out, name)
    if os.path.isfile(p):
        os.remove(p)


def _ikeys(d):
    """JSON object keys "12" -> 12 (slots, set numbers)"""
    return {int(k): v for k, v in d.items()}


def _motions(rows):
    out = {}
    for slot, r in _ikeys(rows).items():
        if type(r.get("len")) is not int or type(r.get("loop_top")) is not int or not 0 <= r["loop_top"] <= r["len"]:
            raise ValueError("motion %d: bad len / loop_top %r / %r" % (slot, r.get("len"), r.get("loop_top")))
        out[slot] = r
    return out


ROOT_EPS = 1e-3   # cm / rad: a track whose every key is within this of 0 moves nothing (ours)


def _roots(path):
    """{slot: {x, y, z, yaw}} of the motions that move (motion.bin flags 2, not all zero); no file = {}"""
    if not os.path.isfile(path):
        return {}
    out = {}
    for s, r in rootmotion.read(path).items():
        if max(abs(v) for k in ("x", "y", "z", "yaw") for v in r[k]) <= ROOT_EPS:
            continue
        out[s] = {k: Zero(round(v, 3) if k != "yaw" else round(v, 5) for v in r[k]) for k in ("x", "y", "z", "yaw")}
    return out


def _put_roots(rows, roots, fallback=None):
    """root tracks onto their motion rows (a set-2 `same` slot without its own: set 1's); a length off the motion's = ValueError"""
    for slot, r in rows.items():
        tr = roots.get(slot)
        if tr is None and fallback is not None and r.get("same"):
            tr = fallback.get(slot)
        if tr is None:
            continue
        if len(tr["z"]) != r["len"] + 1:
            raise ValueError("root of slot %d: %d keys, the motion is %d GFR" % (slot, len(tr["z"]), r["len"]))
        r["root"] = tr


BODY_EPS = 50.0   # cm: bone 0 leaving its rest by more than this in a slot = a body track (ours: idle sway and steps stay out)


def _bodies(path, rest):
    """{slot: {x, y, z}} bone 0 minus rest per GFR (pose.bin), slots whose bone 0 leaves by more than BODY_EPS; no file = {}"""
    if not os.path.isfile(path):
        return {}
    pose = skrp.Pose(path)
    out = {}
    for s in sorted(pose.dir):
        t = pose.slot(s)[:, 0, :3, 3] - rest
        if abs(t).max() <= BODY_EPS:
            continue
        out[s] = {k: Zero(round(float(v), 1) for v in t[:, i]) for i, k in enumerate(("x", "y", "z"))}
    return out


def _put_bodies(rows, bodies, fallback=None):
    for slot, r in rows.items():
        b = bodies.get(slot)
        if b is None and fallback is not None and r.get("same"):
            b = fallback.get(slot)
        if b is None:
            continue
        if len(b["z"]) != r["len"] + 1:
            raise ValueError("body of slot %d: %d keys, the motion is %d GFR" % (slot, len(b["z"]), r["len"]))
        r["body"] = b


R_ATTACK = (10, 33)   # range triggers: attack windows (DATA mset; builder/boss/bossbake.py R_ATTACK)
ENTITY_BONE = 16384   # 0x4000: a collision row on the object itself (combatdata.BONE_ENTITY)
SHAPES = (0, 3)       # upright ellipsoid, sphere (EXE); others are not attack shapes of his


def _hits(rows, cols, pose, fallback=None, empty=False):
    """motions[slot]["hits"] from the rows' rg windows and the attack rows; pose = skrp.Pose of this set (fallback: set 1's,
    for a "same" slot). empty = a window whose part has no attack row is none (EXE: an attack that finds no ball is over at once; the
    Creeper's 235, part 0), else it is an error"""
    from .combatdata import bone_point
    parts = {}
    for c in cols:
        parts.setdefault(c[0], []).append(c)
    for slot, r in rows.items():
        out = []
        for ty, a, b, p in r.get("rg", []):
            if ty not in R_ATTACK or len(p) < 2:
                continue
            atkp, g = p[0], p[1]
            n = p[2] if ty == 33 and len(p) > 2 else -1
            if g not in parts:
                if empty:
                    continue
                raise ValueError("slot %d: window part %d has no attack row" % (slot, g))
            last = r["len"] if b < 0 else min(b, r["len"] + 1) - 1
            src = pose
            if r.get("same") and fallback is not None:
                src = fallback
            mats = None
            shapes = []
            for _g, _ty, sh, bone, x, y, z, ph, rad, h in parts[g]:
                if sh not in SHAPES:
                    raise ValueError("slot %d part %d: shape %d is not handled" % (slot, g, sh))
                s = {"kind": sh, "r": rad, "h": h if sh == 0 else rad}
                if bone == ENTITY_BONE:
                    s["at"] = [x, ph - y, -z]   # KH2's object frame is x left, y down, z back (EXE); ph counts up
                else:
                    if mats is None:
                        mats = src.slot(slot)
                    if bone >= mats.shape[1]:
                        raise ValueError("slot %d part %d: bone %d not in the pose (%d bones)" % (slot, g, bone, mats.shape[1]))
                    tr = {}
                    for f in range(a, last + 1):
                        if f >= len(mats):
                            break
                        q = bone_point(mats, f, bone, (x, y, z))
                        tr[f] = [round(q[0], 1), round(q[1] + ph, 1), round(q[2], 1)]
                    s["track"] = tr
                shapes.append(s)
            out.append({"start": a, "stop": b, "atkp": atkp, "group": g, "n": n, "shapes": shapes})
        if out:
            r["hits"] = out


def _blades(captures, cols, pose, roots):
    """captures[slot]["blade"]: the blade half's windows -> [{start, stop, atkp, group, shapes}], every shape a track. pose = capture_pose.bin's
    (Sora's bones, then the Keyblade's), roots = the captures' own; the held fighter stays put on the server, so his root's move is in the track"""
    from .combatdata import bone_point
    from .forms import CHAIN_LEN
    for slot, r in captures.items():
        if "blade" not in r:
            continue
        root = roots.get(slot) or {k: [0.0] * (r["len"] + 1) for k in ("x", "y", "z", "yaw")}
        mats = pose.slot(slot)
        if len(mats) != r["len"] + 1 or len(root["z"]) != r["len"] + 1:
            raise ValueError("capture %d: %d poses, %d root keys, the motion is %d GFR" % (slot, len(mats), len(root["z"]), r["len"]))
        first, out = pose.n_bones - CHAIN_LEN, []
        for _ty, a, b, p in r["blade"]:
            shapes = []
            for _g, _t, sh, bone, x, y, z, ph, rad, h in (c for c in cols if c[0] == p[1]):
                if sh not in SHAPES or not 0 <= bone < CHAIN_LEN:
                    raise ValueError("capture %d part %d: shape %d on bone %d is not handled" % (slot, p[1], sh, bone))
                tr = {}
                for f in range(a, len(mats) if b < 0 else min(b, len(mats))):
                    q = bone_point(mats, f, first + bone, (x, y, z))
                    a_ = root["yaw"][f]   # + = to his left (the Large Body's Full Swing goes once round, one of Xaldin's a quarter)
                    sn, cs = (math.sin(a_), math.cos(a_)) if a_ else (0.0, 1.0)
                    tr[f] = [round(q[0] * cs + q[2] * sn + root["x"][f], 1), round(q[1] + ph + root["y"][f], 1), round(q[2] * cs - q[0] * sn + root["z"][f], 1)]
                shapes.append({"kind": sh, "r": rad, "h": h if sh == 0 else rad, "track": tr})
            if not shapes:
                raise ValueError("capture %d: window part %d has no attack row" % (slot, p[1]))
            out.append({"start": a, "stop": b, "atkp": p[0], "group": p[1], "shapes": shapes})
        r["blade"] = out


def _key_halves(captures, cols, pose):
    """captures[slot]["key"] (roster `keyhalf`): the guard windows of a Keyblade that stays in his hand -> [{start, stop, atkp, shapes}], each ball a
    track in his own frame (his root's move and turn are the server's: it turns him itself). trail and se stay as they are"""
    from .combatdata import bone_point
    from .forms import CHAIN_LEN
    for slot, r in captures.items():
        if "key" not in r:
            continue
        mats, out = pose.slot(slot), []
        first = pose.n_bones - CHAIN_LEN
        for _ty, a, b, p in r["key"]["guard"]:
            shapes = []
            for _g, _t, sh, bone, x, y, z, ph, rad, _h in (c for c in cols if c[0] == p[1]):
                if sh != 3 or not 0 <= bone < CHAIN_LEN:
                    raise ValueError("capture %d part %d: shape %d on bone %d is not handled" % (slot, p[1], sh, bone))
                tr = {}
                for f in range(a, len(mats) if b < 0 else min(b, len(mats))):
                    q = bone_point(mats, f, first + bone, (x, y, z))
                    tr[f] = [round(q[0], 1), round(q[1] + ph, 1), round(q[2], 1)]
                shapes.append({"kind": sh, "r": rad, "track": tr})
            if not shapes:
                raise ValueError("capture %d: guard part %d has no attack row" % (slot, p[1]))
            out.append({"start": a, "stop": b, "atkp": p[0], "shapes": shapes})
        r["key"] = {"trail": r["key"]["trail"], "guard": out}


def _captures(captures, src, row, d, name="", log=print):
    """what a boss's row asks for beside Sora's halves themselves (roster `blade`, `capture_roots`): without one of these files he could not be
    beaten, so a missing one raises. A Heartless or a Nobody can: one line, and its captures without them"""
    if roster.is_mob(name):
        plain = {s: {k: v for k, v in r.items() if k != "blade"} for s, r in captures.items()}
        if not row.capture_roots and not any("blade" in r for r in captures.values()):
            return plain
        try:
            return _held(captures, src, row, d, name)
        except Exception as e:   # noqa: BLE001 (whatever it is: only this)
            log("WARNING enemy %s: %s: its reaction command moves nobody and its Keyblade hits nothing" % (name, e or type(e).__name__))
            return plain
    return _held(captures, src, row, d, name) if roster.chain(row) else captures


def _held(captures, src, row, d, name=""):
    for f in roster.CAPTURE_FILES[:2 if row.capture_roots or not roster.is_mob(name) else 1]:   # (the Armored Knight's Rising Sun: a blade, and no root)
        if not os.path.isfile(os.path.join(d, f)):
            raise ValueError("no %s in this bake: nobody could beat him (rebuild)" % f)
    pose, motion = (os.path.join(d, f) for f in roster.CAPTURE_FILES)
    roots = _roots(motion)
    _blades(captures, src.get("blade_cols") or [], skrp.Pose(pose), roots)
    _key_halves(captures, src.get("blade_cols") or [], skrp.Pose(pose))
    if row.blade and not any("blade" in r for r in captures.values()) and roster.chain(row):
        raise ValueError("captures %s: no blade half has an attack window: nobody could beat him" % sorted(row.blade))
    lack = [s for s in row.capture_roots if s not in captures or s not in roots]
    if lack:
        raise ValueError("captures %s: no root" % lack)
    _put_roots({s: captures[s] for s in row.capture_roots}, roots)
    return captures


def _hurt_rows(cols):
    """the type 2 rows -> the gen's top `hurt`; anything but a ball or an upright ellipsoid in group 0 (never switched: no range 4 / 5 names it) = ValueError"""
    for g, _ty, sh, _b, _x, _y, _z, _ph, _r, _h, _arg in cols:
        if sh not in SHAPES:
            raise ValueError("being-hit row: shape %d is not handled" % sh)
        if g != 0:
            raise ValueError("being-hit row: group %d is not handled" % g)
    return [dict({"bone": "b%03d" % c[3], "r": c[8], "arg": c[10]}, **({"shape": 0, "h": c[9]} if c[2] == 0 else {})) for c in cols]


def _guard_rows(cols, path):
    """the type 13 rows -> the gen's top `guards`; path = params/atkp.json, for how wide each one guards"""
    if not cols:
        return []
    with open(path, encoding="utf-8") as f:
        t = json.load(f)
    at, wide = [t["cols"].index(k) for k in ("Id", "ReflectRange")], {}
    for r in t["rows"]:
        wide.setdefault(r[at[0]], r[at[1]])
    for c in cols:
        if c[2] not in SHAPES:
            raise ValueError("guard row: shape %d is not handled" % c[2])
    return [{"bone": "b%03d" % c[3], "x": c[4], "y": c[5], "z": c[6], "r": c[8], "h": c[9] if c[2] == 0 else c[8], "group": c[0], "kind": c[2],
             "atkp": c[10], "angle": wide.get(c[10], 0)} for c in cols]


def _hurts(rows, cols, pose, fallback=None, key="hurt"):
    """motions[slot]["hurt"] (key "aim": his target part, "guard": his guards): the being-hit rows' middles, GFR by GFR (as _hits' tracks); a slot of no pose file: none"""
    if not cols:
        return
    for slot, r in rows.items():
        src = fallback if r.get("same") and fallback is not None else pose
        if src is None or slot not in src.dir:
            continue
        mats = src.slot(slot)
        if len(mats) != r["len"] + 1:
            raise ValueError("pose of slot %d: %d keys, the motion is %d GFR" % (slot, len(mats), r["len"]))
        pts = []
        for _g, _ty, _sh, bone, x, y, z, ph, _r, _h, _arg in cols:
            if bone >= mats.shape[1]:
                raise ValueError("being-hit row: bone %d not in the pose (%d bones)" % (bone, mats.shape[1]))
            pts.append((mats[:, bone] @ [x, y, z, 1.0])[:, :3] + [0, ph, 0])
        r[key] = Zero(round(float(v), 1) + 0.0 for f in range(len(mats)) for p in pts for v in p[f])


def _ways(rows, bones, pose):
    """motions[slot]["bones"] = {bone: {x, y, z, ax, ay, az, ..}}: a bone's place and its own x axis, GFR by GFR (axes as hits); a slot of no pose: none"""
    for slot, r in rows.items():
        if not bones or slot not in pose.dir:
            continue
        mats = pose.slot(slot)
        if len(mats) != r["len"] + 1:
            raise ValueError("pose of slot %d: %d keys, the motion is %d GFR" % (slot, len(mats), r["len"]))
        if max(bones) >= mats.shape[1]:
            raise ValueError("slot %d: bone %d not in the pose (%d bones)" % (slot, max(bones), mats.shape[1]))
        r["bones"] = {b: Zero(round(float(v), n) + 0.0 for f in mats[:, b] for v, n in zip([*f[:3, 3], *f[:3, 0]], (1, 1, 1, 4, 4, 4))) for b in bones}


def _reach(rows, src, pose, fallback=None):
    """motions[slot]["rc"] = {number of his reaction row: its middle, GFR by GFR as _hurts'}, for the rows on a bone (DATA <obj>.mdlx type 5; Xaldin's Learn on his lances): in the motions
    whose range 4 has the row's group on, or in all when his collision table has it on. One his script turns on by itself has none (a line in the game's log)"""
    for i, r in enumerate(src.get("reactions") or [], 1):
        group, bone, place, ph = r[0], r[3], r[4:7], r[7]
        if bone == 0x4000:
            continue
        on = src.get("groups0", 1) >> (group & 31) & 1
        his = {s: m for s, m in rows.items() if on or any(g[0] == 4 and g[3][:1] == [group] for g in m.get("rg") or [])}
        _hurts(his, [[group, 5, 0, bone, *place, ph, 0, 0, 0]], pose, fallback, "_rc")
        for m in his.values():
            if "_rc" in m:
                m.setdefault("rc", {})[i] = m.pop("_rc")


def atkp_rows(path, ids):
    """{id: row}: SubId 0's fields on top (first row of an (Id, SubId)), subs = {SubId: row}; ids the table lacks -> missing"""
    with open(path, encoding="utf-8") as f:
        t = json.load(f)
    cols = t["cols"]
    want = set(ids)
    by = {}
    for row in t["rows"]:
        r = dict(zip(cols, row))
        if r["Id"] not in want:
            continue
        subs = by.setdefault(r["Id"], {})
        if r["SubId"] in subs:
            continue
        e = _atkp_row(r)
        e.update(revenge=r["RevengeDamage"], refself=r["RefactSelf"], refother=r["RefactOther"], reflectrc=r["ReflectRC"],
                 refmotion=r["ReflectedMotion"], sub=r["SubId"], cgroup=r["ComboGroup"])
        subs[r["SubId"]] = e
    out = {}
    for i, subs in by.items():
        top = dict(subs[0] if 0 in subs else subs[min(subs)])
        top["subs"] = subs
        out[i] = top
    return out, sorted(want - set(out))


def cmd_rows(path, ids):
    with open(path, encoding="utf-8") as f:
        t = json.load(f)
    cols = [c.lower() for c in t["cols"]]
    want = set(ids)
    out = {}
    for row in t["rows"]:
        if row[0] in want and row[0] not in out:
            out[row[0]] = dict(zip(cols[1:], row[1:]))
    return out, sorted(want - set(out))


def recorded_tails(doc, prefix):
    """{element id: GFR from loop_end to its end | None (the recorder had to stop it)} of a kh2_fx.json's "<prefix>.<id>~<at>" rows:
    its frames before `at`, the GFR loop_end was sent at, are empty"""
    eff = doc.get("effects", {})
    return {i: None if eff[n].get("cut") else eff[n]["frames"] - int(n.partition("~")[2]) for i, n in boss_tails(eff, prefix).items()}


ALLY_BONE = 2                     # the bone his script asks for (apply_bone_matrix(obj, 2, ..), DATA L36306)


def _allies(rows, d, bake, name, log):
    """the gen's `ally` from <name>.json's (see above)"""
    out = {}
    for h, r in sorted(rows.items(), reverse=True):
        p = os.path.join(d, "ally_%s_pose.bin" % h)
        if not os.path.isfile(p):
            log("WARNING boss %s: his %s Keyblade is not in this bake: it does not fight for Sora (rebuild)" % (name, h))
            continue
        pose, motions = skrp.Pose(p), _motions(r["motions"])
        for slot, m in motions.items():
            b = pose.slot(slot)[:, ALLY_BONE]
            if len(b) != m["len"] + 1:
                raise ValueError("%s Keyblade slot %d: %d poses, the motion is %d GFR" % (h, slot, len(b), m["len"]))
            m["key"] = Zero(round(float(v), n) + 0.0 for f in b for v, n in zip([*f[:3, 3], *f[:3, 0]], (1, 1, 1, 4, 4, 4)))
        out[h] = {"id": r["id"], "model": r["model"], "ai": bytes.fromhex(r["ai"]).decode("latin-1"), "motions": motions,
                  "el": _tails(_ikeys(r["el"]), bake, name, log, roster.BOSSES[name].fx_hands[h])}
    return out


def _kins(rows, d):
    """the gen's `kin` from <name>.json's (see above); their files are outputs of his bake"""
    out = {}
    for n, r in sorted(rows.items()):
        p = os.path.join(d, "kin_%s_pose.bin" % n)
        if not os.path.isfile(p):
            raise ValueError("no kin_%s_pose.bin in this bake (rebuild)" % n)
        pose, motions = skrp.Pose(p), _motions(r["motions"])
        _put_roots(motions, _roots(os.path.join(d, "kin_%s_motion.bin" % n)))
        _hits(motions, r["cols"], pose)
        _hurts(motions, r["hurt"], pose)
        _hurts(motions, r["aim"], pose, key="aim")
        _reach(motions, r, pose)
        captures, ways = _motions(r["captures"]), roster.KIN[r["model"]].capture_roots
        roots = _roots(os.path.join(d, "kin_%s_capture_motion.bin" % n)) if ways else {}
        lack = [s for s in ways if s not in captures or s not in roots]
        if lack:
            raise ValueError("%s: captures %s: no root" % (n, lack))
        _put_roots({s: captures[s] for s in ways}, roots)
        out[n] = {"id": r["id"], "model": r["model"], "ai": bytes.fromhex(r["ai"]).decode("latin-1"), "motions": motions, "captures": captures,
                  "reactions": [dict(zip(REACTION_KEYS, x)) for x in r["reactions"]], "hurt": _hurt_rows(r["hurt"]), "el": _ikeys(r["el"])}
        if r["groups0"] != 1:
            out[n]["groups0"] = r["groups0"]
    return out


def kin_tails(kins, bake, name, log):
    """gen `kin`: the recorded loop ends of their own effect files, as his own"""
    for r in kins.values():
        r["el"] = _tails(r["el"], bake, name, log, roster.KIN[r["model"]].fx)


def _tails(rows, bake, name, log, prefix):
    """the element rows (int ids) of the effect file recorded as `prefix`, with the PC recording's loop-end tails put in; as they are without a
    recording. An id his table lacks is left out with a WARNING line: the recording is of another file than this bake's, which must not cost the boss"""
    try:
        with open(os.path.join(bake, "fx", "kh2_fx.json"), encoding="utf-8") as f:
            doc = json.load(f)
    except (OSError, ValueError):
        return rows
    if str(doc.get("_meta", {}).get("source", "")).endswith(DISC_PLAYER):
        return rows
    rec = recorded_tails(doc, prefix)
    stray = sorted(set(rec) - set(rows))
    if stray:
        log("WARNING boss %s: the recording has loop-end tails of elements %s his table lacks: left out (rebuild)" % (name, stray))
    return paxlife.merge_tails(rows, {i: t for i, t in rec.items() if i in rows})


def table(bake, name, log=print):
    """the gen table of one boss -> dict; None when the bake has none of it"""
    d = bake_dir(bake, name)
    jp, bp = os.path.join(d, name + ".json"), os.path.join(d, "ai.bdx")
    if not (os.path.isfile(jp) and os.path.isfile(bp)):
        return None
    with open(jp, encoding="utf-8") as f:
        src = json.load(f)
    with open(bp, "rb") as f:
        bdx = f.read()
    if src.get("v") != 1 or len(bdx) != src["ai"]["bytes"]:
        raise ValueError("%s: version %r / ai %d bytes, json says %r" % (jp, src.get("v"), len(bdx), src.get("ai")))
    lv = src["lv"]
    # DATA 00battle lvpm: 99 level rows of 6 words (builder/boss/bossbake.py LVPM_ROW, EXE)
    if len(lv) != 99 or any(len(r) != 6 for r in lv):
        raise ValueError("lvpm: %d rows" % len(lv))
    for mode in roster.BOSSES[name].sheets:
        s = src["sheets"][mode]
        # DATA 00battle enmp (PUBLIC OpenKH Enmp): Health[32], then the 7 weakness words
        if len(s["hp"]) != 32 or len(s["elem"]) != 7:
            raise ValueError("sheet %s: bad row" % mode)
    if src.get("cols") is None:   # Task 4 re-review minor a (plan 3 Task 5 carry 2): a bake made before Task 4 fix round 1
        log("WARNING boss %s: no attack windows (rebuild)" % name)
    if src.get("hurt") is None:   # bossodd work round 3: a bake made before his body balls
        log("WARNING boss %s: no body balls, he is hit on a hull (rebuild)" % name)
    if src.get("cams") is not None and not src.get("finish") and roster.BOSSES[name].mission:   # D-BOSS-70
        log("WARNING boss %s: no cameras of his defeat (rebuild)" % name)
    if src.get("cams") is not None and not src.get("gameover"):   # D-BOSS-80
        log("WARNING boss %s: no camera of Sora's defeat (rebuild)" % name)
    if src.get("cams") is not None and roster.BOSSES[name].start and not src.get("start"):   # Data Axel plan Task 20
        log("WARNING boss %s: no start scene, the fight begins with our own shot (rebuild)" % name)
    if name in scenes.ROWS and not src.get("arrive"):   # D-BOSS-604
        log("WARNING boss %s: his arrival and his farewell are not in this build (rebuild)" % name)
    if src.get("patn") is None:   # plan 4 Task 1: a bake made before the patn rows
        log("WARNING boss %s: no hit reaction patterns (rebuild)" % name)
    if src.get("cams") is None:   # bossodd work: a bake made before his camera motions
        log("WARNING boss %s: no camera motions (rebuild)" % name)
    if src.get("ally") is None:   # D-BOSS-55: a bake made before his Keyblades fought for Sora
        log("WARNING boss %s: his Keyblades do not fight for Sora (rebuild)" % name)
    fx = dict(src["fx"])
    if fx.get("el") is None:   # plan 5 Task 1: a bake made before his effect elements
        log("WARNING boss %s: no effect table (rebuild)" % name)
    else:
        fx["el"] = _tails(_ikeys(fx["el"]), bake, name, log, roster.BOSSES[name].fx)
    params = os.path.join(bake, "params")
    atkp, a_miss = atkp_rows(os.path.join(params, "atkp.json"), src["atkp_ids"])
    cmd, c_miss = cmd_rows(os.path.join(params, "cmd.json"), src["cmd_ids"])
    sets = {int(k): _motions(v) for k, v in src["motion_sets"].items()}
    motions = _motions(src["motions"])
    roots1 = _roots(os.path.join(d, "motion.bin"))
    _put_roots(motions, roots1)
    for _k, rows in sets.items():   # the hooked set (161): its own bake
        _put_roots(rows, _roots(os.path.join(d, "motion_2.bin")), roots1)
    hurt = src.get("hurt") or []
    balls = _hurt_rows(hurt)
    aim = src.get("aim") or []   # none in a bake made before it: one height for every motion (core/bossobj.lua aim)
    guards = src.get("guards") or []
    shields = _guard_rows(guards, os.path.join(params, "atkp.json"))
    p1 = os.path.join(d, "pose.bin")
    if os.path.isfile(p1):
        pose1 = skrp.Pose(p1)
        rest = pose1.slot(0 if 0 in pose1.dir else min(pose1.dir))[0, 0, :3, 3]
        del pose1
        bodies1 = _bodies(p1, rest)
        _put_bodies(motions, bodies1)
        for _k, rows in sets.items():
            _put_bodies(rows, _bodies(os.path.join(d, "pose_2.bin"), rest), bodies1)
        if hurt or aim or src.get("cols") is not None:
            pz1 = skrp.Pose(p1)
            if src.get("cols") is not None:
                _hits(motions, src["cols"], pz1, empty=roster.is_mob(name))
            _hurts(motions, hurt, pz1)
            _hurts(motions, aim, pz1, key="aim")
            _hurts(motions, guards, pz1, key="guard")
            _ways(motions, () if roster.is_mob(name) else roster.BOSSES[name].ways, pz1)
            if not roster.is_mob(name):
                _reach(motions, src, pz1)
            p2 = os.path.join(d, "pose_2.bin")
            pz2 = skrp.Pose(p2) if os.path.isfile(p2) else None
            for _k, rows in sets.items():
                if src.get("cols") is not None:
                    _hits(rows, src["cols"], pz2 or pz1, pz1)
                _hurts(rows, hurt, pz2, pz1)
                _hurts(rows, aim, pz2, pz1, key="aim")
                if not roster.is_mob(name):
                    _reach(rows, src, pz2, pz1)
    captures = _captures(_motions(src.get("captures") or {}), src, roster.BOSSES[name], d, name, log)
    out = {
        "v": 1, "name": name, "obj": src["obj"],
        "ai": bdx.decode("latin-1"),
        "motions": motions, "motion_sets": sets, "hurt": balls,
        "missing_slots": src["script"]["missing"],
        "sheets": src["sheets"], "lv": {i + 1: r for i, r in enumerate(lv)},
        "patn": src.get("patn") or [], "btl_bits": src.get("btl_bits", 0) if src.get("patn") else 0,
        "atkp": atkp, "atkp_missing": a_miss, "cmd": cmd, "cmd_missing": c_miss,
        "sounds": src["sounds"], "fx": fx, "keyblades": src["keyblades"], "script": src["script"],
        "finish": src.get("finish") or [], "gameover": src.get("gameover") or {}, "captures": captures,
        "reactions": [dict(zip(REACTION_KEYS, r)) for r in src.get("reactions") or []],
        "cams": src.get("cams") or {},
        "ally": _allies(src.get("ally") or {}, d, bake, name, log),
    }
    if src.get("groups0", 1) != 1:
        out["groups0"] = src["groups0"]
    if shields:
        out["guards"] = shields
    if src.get("kin"):
        out["kin"] = _kins(src["kin"], d)
        kin_tails(out["kin"], bake, name, log)
    for k in ("start", "arrive", "leave"):
        if src.get(k):
            out[k] = src[k]
    return out


def build(bake, out, name, log=print, extra=None, kin=None):
    """"ok" | "none"; raises on a broken table. extra = more top-level keys (compile.prepare_bosses: scaleparts), kin = {what his script makes: its scaleparts | None}"""
    clear_output(out, name)
    t = table(bake, name, log)
    if t is not None and extra:
        t.update(extra)
    for n, sp in (kin or {}).items():
        if t is not None and sp and n in t.get("kin", {}):
            t["kin"][n]["scaleparts"] = sp
    if t is None:
        log("kh2sora: BOSS %s none: no out/boss/%s in this build (run Build-KH2 again; no such boss in this convert)" % (name, name))
        return "none"
    dst = gen_path(out, name)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with open(dst, "w", encoding="ascii", newline="\n") as f:
        f.write("-- GMODHearts gen table (builder/gmod/bossdata.py): boss %s (%s): AI script, motions, tables.\n" % (name, t["obj"]))
        f.write("-- Made from the player's own KH2 files; never in git or a release.\n")
        f.write("return " + lua(t) + "\n")
    el = t["fx"].get("el", {})
    log("kh2sora: BOSS %s gen ai=%d motions=%d%s sheets=%s atkp=%d%s cmd=%d se=%d fx=%d el=%d tails=%d ppp_missing=%s -> %s" % (
        name, len(t["ai"]), len(t["motions"]), "".join("+%d:%d" % (k, len(v)) for k, v in sorted(t["motion_sets"].items())),
        "/".join("%s %d" % (m, r["id"]) for m, r in sorted(t["sheets"].items())), len(t["atkp"]),
        " (missing %s)" % t["atkp_missing"] if t["atkp_missing"] else "", len(t["cmd"]), len(t["sounds"]["se"]),
        len(t["fx"]["ids"]), len(el), sum(1 for r in el.values() if r["tail"] is not None),
        sorted(i for i, r in el.items() if r["ps2_missing"]), dst))
    moving = [(k, sorted(s for s, r in rows.items() if k in r)) for k in ("root", "body")
              for rows in [t["motions"]] + [v for _, v in sorted(t["motion_sets"].items())]]
    log("kh2sora: BOSS %s moves root=%s body=%s" % (name, "+".join(str(sl) for k, sl in moving if k == "root").replace(" ", ""),
                                                    "+".join(str(sl) for k, sl in moving if k == "body").replace(" ", "")))
    wins = [(s_, len(r["hits"])) for rows in [t["motions"]] + list(t["motion_sets"].values()) for s_, r in sorted(rows.items())
            if r.get("hits")]
    log("kh2sora: BOSS %s attack windows=%d in slots %s" % (name, sum(n for _, n in wins), ",".join(str(s_) for s_, _ in wins) or "none"))
    sp = t.get("scaleparts")
    if sp:
        log("kh2sora: BOSS %s scaleparts models=%s hide=%s soft=%d+%s seqs" % (
            name, "+".join(sp["models"]), ",".join("%s:%d" % (g["name"], len(g["bones"])) for _, g in sorted(sp["groups"].items())) or "none",
            len(sp["soft"]), "+".join("%d:%d" % (k, len(v.get("soft", {}))) for k, v in sorted(sp["sets"].items())) or "0"))
    return "ok"
