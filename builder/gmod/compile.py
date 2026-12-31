"""KH2 bake -> GMod models (plan Task 7).

  python -m builder.gmod.compile --bake build\\kh2 --game <copy>\\garrysmod --out <addon dir>
         [--work build\\gmod] [--scale <units per KH cm>] [--no-compile] [--no-phys]

Writes <out>/models/kh2sora/sora_body.mdl, sora_<part>.mdl (split.plan), keyblade_kingdomkey.mdl and
<out>/materials/models/kh2sora/*.vtf|vmt. SMD / QC / TGA sources go to --work. The .vtf are our own (plainvtf.py, arena/dxt.py); studiomdl is the game copy's
(<game>/../bin/win64), run with -game <game>; studiomdl writes into <game>/models, the files are then MOVED to <out>.
Every model has the sequences of slots.json (idle walk run jump fall land + roll, flinch_*, airflinch_*, blow_*, a300-a304 / a330-a333 attacks) at 60 fps (GFR), root motion stripped
(sora_pose.bin has it taken out already). Source bones carry no scale: each bone matrix is made orthonormal; the
reference pose (idle frame 0) keeps its scale in the mesh; the later scale keys go to lua/kh2sora/gen/scalekeys.lua
(gitignored), which the Lua glue applies per frame with ManipulateBoneScale (D-T7-1).

Drive forms (GMODHearts drive task 2, builder/gmod/forms.py): slots.json also names drivein 210 / hjump 806 (base) and
entry 215 (a form's; P_EX100.mset lacks it: left out of the sora_* models, one `base: no slot for` line). For each form in
forms.FORMS whose bake files exist (<bake>/out/forms/<form>_*.bin, params/body_<form>.json; Valor: Build-KH2 step form_valor):
  models/kh2sora/<form>_body.mdl, <form>_fingers / _hair / _coat.mdl (same split.plan as Sora; bones b000..b227 only,
    parents from skel.txt; materials <form>_t<n>; sequences = the slots.json names the form's mset has, picked by
    forms.pick_slots; no phys, no extra hand bones)
  lua/kh2sora/gen/<form>_combat.lua (ptya / turn_lock of body_<form>.json, atkp, the form mset's ranges),
    <form>_rootmotion.lua, <form>_scalekeys.lua, and gen/forms.lua (seq frames / loop, hjump slot per form).
Keyblades (keyblades tasks 4 / 10, builder/gmod/kbshared.py): models/kh2sora/kb/anim_<body>_<hand>.mdl (the hand bone, 12 chain
  bones and the body's sequences: sora_r; per form _r (b178 + kb00..kb11) and _l (b086 + kc00..kc11)) and 24 mesh-only
  <set>_<body>_<hand>.mdl each ($includemodel), textures kb_<set>_t<n> once for all bodies.
Drive task 3: gen/<form>_blade.lua {r, l} (per hand: hits file + the recipe actor's trail windows),
  gen/<form>_sounds.lua (the recipe actor's rows, sounds.lua's shape; none -> `<form> sounds: none in the recipe`), gen/forms.lua
  keyblades (the left sets built, KB table order) and gen/kbreach.lua (builder/gmod/kbreach.py: each set's attack spheres,
  groups 1 / 2, from the KH2 extract <bake>.work/kh2; no extract -> no file, one line).
No form in the bake: `convert: forms: none in the bake`, base only, stale form outputs (and kbreach.lua) removed.
Magic stage 1 (magic task 4): the cast motions m056..m067 (slots.json, KH2 motion id = slot / 4; Sora only) and gen/magic.lua
(builder/gmod/magicdata.py); their effects: fxdata's pack `magic`, their element sounds: gen/sounds.lua `magic`.
gen/combat.lua atkp rows carry `drive` (DriveDrain, DATA 00battle atkp).
Bosses (plan 3 Task 2, builder/gmod/actor.py): a bake with out/boss/<name> also gets models/kh2sora/boss/<name>.mdl (+ <name>_2.mdl,
  bonemerged on it), materials boss_<name>_t<n>, and gen/boss_<name>.lua `scaleparts` (bodygroup events for the parts KH2 scales to
  zero, the scale Source cannot show); a failure = one `WARNING boss <name>: model: ...` line, no models for that boss.
  `--boss-only` builds just those (and the gen table) into --out. Check: tools/actor_check.py <bake>/out/boss/<name> <out>.
"""
import argparse
import json
import lzma
import os
import shutil
import subprocess
import sys
import time
from dataclasses import replace

import numpy as np

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

from arena import dxt, wallfx  # noqa: E402
from boss import roster  # noqa: E402
from . import actor, arenadata, board, bosscap, bossdata, combatdata, costumes, face, floating, forms, fxdata, fxgrey, gestures, hdtex, huddata, kbreach, kbshared, kbsounds, kbtrail, keyblades, kh2mot, leap, magicdata, msetraw, musicdata, phys, plainvtf, qc, rootmotion, roxas, roxasforms, scalekeys, skel, skrg, skrp, smd, soralevel, sounddata, soundfiles, split, textures
from . import prizefx  # noqa: E402
from . import towndata  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
KH_CM_TO_UNITS = 1 / 2.54   # GUESS: core/units.lua default (1 unit = 1 inch); our notes
KB_ALT = 1                  # DATA bake: group attr alt id 1 = Kingdom Key (sorabake SORABAKE_KB_ID / alt_main.txt)
N_BODY = 228                # DATA skel.txt: P_EX100 bones; 228.. = W_EX010 (12) on bone 178
REF_SLOT, REF_FRAME = 2, 0  # reference pose = field idle, first frame


def log(msg):
    print(f"convert: {msg}", flush=True)


def load_slots():
    # slots.json src tags (it is plain JSON, no comments): idle .. roll DATA KH2 notes §29 / P_EX100.mset;
    # "guard": 692 = DATA P_EX100.mset slot 692 (A322, Guard, 60 GFR, free from 52) and "reflect": 168 = DATA P_EX100.mset
    # slot 168 (A321, motion 42 AUTO_GUARD, 70 GFR, free from 40): Dusklight core/guard.hpp (measured 2026-12-04), re-measured
    # here from our bake (tests: GuardSeqs.test_guard_reflect_bake_numbers)
    # "a010_24": 24 / "a010_27": 27 = DATA P_EX100.mset A010 (motion 6, variants 0 / 3; 26 / 70 GFR), KH2's stance-switch
    # motion (EXE, recovery work; tests: Recovery.test_a010_bake_numbers)
    # "item": 38 = DATA P_EX100.mset A110 ITEM (50 GFR, trigger 6 at 18, range 2 from 36; items task 1). Final Form has it in slot 36
    with open(os.path.join(HERE, "slots.json"), encoding="utf-8") as f:
        return json.load(f)


# Facing: compensates studiomdl's default +90 deg z rotation of SMD references / animations. KH2 front = +z (toes,
# skel.txt: ankle 16 z -2.42, toe 17 z +13.72), which skel.to_source maps to Source +x as a GMod model wants; studiomdl
# then turned it to +y (seen on g2 in Task 13: the body showed its side to a camera on its forward axis). Turning the
# whole model -90 deg about Source z first cancels that; bone-local axes (and the scale keys) are unchanged.
FACE = np.array([[0.0, 1.0, 0.0], [-1.0, 0.0, 0.0], [0.0, 0.0, 1.0]])


def source_mats(kh2_model, scale):
    m = skel.to_source(skel.orthonormal(kh2_model), scale)
    f = np.eye(4)
    f[:3, :3] = FACE
    return f @ m


def source_points(p, scale):
    return skel.points_to_source(p, scale) @ FACE.T


def node_list(bones, parents_of):
    """bones (sorted) -> SMD parents (index into bones, -1 for none); a bone's parent must be in the set"""
    pos = {b: i for i, b in enumerate(bones)}
    out = []
    for b in bones:
        p = parents_of(b)
        if p >= 0 and p not in pos:
            raise ValueError(f"bone {b}: parent {p} not in the model's bone set")
        out.append(pos[p] if p >= 0 else -1)
    return out


def frames_for(ms_frames, bones, smd_parents):
    """[(pos, euler) per node] per frame from Source-space model matrices (frames, n_bones, 4, 4)"""
    out = []
    for ms in ms_frames:
        local = skel.to_local(ms[bones], smd_parents)
        out.append([smd.from_matrix(m) for m in local])
    return out


def keyblade_parents(bake, n):
    """parents of the Keyblade bones 228.. as indices into Sora's 240-bone list. <bake>/kb_skel.txt (`sorabake skel
    W_EX010`, same format as skel.txt) gives W_EX010's own chain (root on bone 178); without it (the Task 6 bake does
    not write it yet) every Keyblade bone hangs flat on 178: exact per frame, but not KH2's hierarchy (our notes)."""
    path = os.path.join(bake, "kb_skel.txt")
    if not os.path.isfile(path):
        log("Keyblade: no kb_skel.txt in the bake: bones flat under b178")
        return [split.KEYBLADE_BONE] * n
    kp = skel.read(path).parents
    if len(kp) != n:
        raise SystemExit(f"convert: kb_skel.txt has {len(kp)} bones, the model {n}")
    log(f"Keyblade: W_EX010 hierarchy from kb_skel.txt ({n} bones)")
    return [split.KEYBLADE_BONE if p < 0 else N_BODY + p for p in kp]


def phys_for_body(names, sp, ref_frame, bones, pos, verts_used, ref_s):
    """ragdoll collision (plan ragdoll T3): -> (phys SMD text, $collisionjoints QC text). Everything in the body SMD's
    space: joint positions from ref_s (FACE applied), mesh vertices from pos (source_points, FACE applied)."""
    idx = {n: i for i, n in enumerate(names)}
    missing = [b for b in phys.PHYS_BONES if b not in idx]
    if missing:
        raise SystemExit(f"convert: collision bones not in sora_body: {missing}")
    world = np.array([ref_s[bn][:3, 3] for bn in bones])
    segs = phys.segments(world, names, phys.CHILD)
    verts = pos[np.asarray(sorted(verts_used), dtype=np.int64)]
    near = phys.assign(verts, segs)
    pieces = {}
    for i, (bone, (a, b)) in enumerate(segs.items()):
        pv, pt = phys.prism(verts[near == i], a, b)
        pieces[bone] = (pv, pt)
        log(f"phys piece {bone}: {int((near == i).sum())} verts, {'leaf' if b is None else 'to ' + phys.CHILD[bone]}")
    m = phys.masses(pieces)
    log("phys masses (MASS_SHARE via $jointmassbias, studiomdl floor 1): " + " ".join(f"{b} {m[b]:.1f}" for b in pieces))
    # rest rotations in the compiled model's frame (studiomdl's +90 deg z undoes FACE): x forward, y left, z up =
    # phys.MODEL_AXES. A bone-local axis is the same in either frame; the model axes must match the frame of R.
    rest = {b: FACE.T @ ref_s[bones[idx[b]]][:3, :3] for b in phys.PHYS_BONES}
    return phys.phys_smd(names, sp, ref_frame, pieces), phys.qc_block(PHYS_SMD, rest, pieces, log=log), len(pieces)


PHYS_SMD = "sora_body_phys.smd"
PHYS_MODEL = "sora_body"

# Weapons (plan weapons T1, spec 6.1). GMod weapon world models bonemerge onto ValveBiped.Bip01_R_Hand (PUBLIC: the
# HL2 / GMod player rig) and the player draws them at anim_attachment_RH / _LH (PUBLIC: the names GMod's player models
# use). Sora has neither: the body model gets a vertex-free R_Hand bone on his right hand b172 (rest = b172's frame,
# kept by $bonemerge) and the two hand attachments, offset 0 (GUESS: the hold code adds the palm offset).
BODY_MODEL = "sora_body"
BODY_EXTRA_BONES = [("ValveBiped.Bip01_R_Hand", "b172")]
BODY_ATTACHMENTS = [("anim_attachment_RH", "b172", 0, 0, 0), ("anim_attachment_LH", "b080", 0, 0, 0)]


def extra_bones(names, parents, frames, extra):
    """append each (name, parent name) as a bone with no vertices and a zero local offset / rotation (it sits exactly
    on its parent) -> new (names, parents, frames); frames = [[(pos, euler) per node] per frame]. Inputs unchanged."""
    names, parents = list(names), list(parents)
    rows = []
    for name, parent in extra:
        if parent not in names:
            raise ValueError(f"extra bone {name}: parent {parent} not in the model's bones")
        if name in names:
            raise ValueError(f"extra bone {name}: already in the model")
        parents.append(names.index(parent))
        names.append(name)
        rows.append((np.zeros(3), np.zeros(3)))
    return names, parents, [list(fr) + rows for fr in frames]


def phy_solid_count(path):
    """solidCount of a .phy (phyheader_t: size, id, solidCount, checksum: int32 each)"""
    import struct
    with open(path, "rb") as f:
        b = f.read(16)
    if len(b) < 16:
        raise SystemExit(f"convert: {path} is too short for a .phy header")
    return struct.unpack_from("<i", b, 8)[0]


def check_phys_log(text):
    """Review Focus 5: a studiomdl run for the phys model must have built the jointed collision model"""
    bad = [ln for ln in text.splitlines() if "Can't build ragdoll" in ln or "Bad constraint" in ln]
    if bad or "Collision model completed" not in text:
        rel = [ln for ln in text.splitlines() if "ollision" in ln or "ragdoll" in ln.lower() or "onstraint" in ln
               or "hysics" in ln]
        for ln in (bad or rel)[:20]:
            print("  ! studiomdl: " + ln)
        raise SystemExit("convert: studiomdl built no ragdoll collision model for sora_body"
                         + (f": {bad[0]}" if bad else " (no 'Collision model completed')"))


def material(g, tag="sora"):
    return f"{tag}_t{g.tex}" + ("_a" if g.attr & skrg.ATTR_ALPHA else "")


def boss_sounds(bake):
    """{name: "snd" of out/boss/<name>/<name>.json} (plan 5 Task 7); a bake without the boss: none; one older than his sounds: one line"""
    out = {}
    for name in BOSSES:
        try:
            with open(os.path.join(bossdata.bake_dir(bake, name), name + ".json"), encoding="utf-8") as f:
                snd = json.load(f).get("snd")
        except OSError:
            continue
        except ValueError as e:   # write_bosses has said it: this convert has no such boss
            log(f"sounds: boss {name}: {e}")
            continue
        if snd:
            out[name] = snd
        else:
            log(f"sounds: boss {name}: none in this bake (run Build-KH2 again)")
    return out


def write_sounds(bake, slots, gen, out_dir=None, ps2_stereo=False, forms_slots=None, worn=()):
    """gen/sounds.lua from <bake>/sounds/{sounds_recipe,kh2_sounds.kh.json} (Build-KH2 keeps both); an older build without them: no file.
    Drive task 3: forms_slots = {form: picked slots} -> gen/<form>_sounds.lua (same shape) from the form's recipe actor
    (forms.FORMS actor; none in the recipe: no file, one log line); the clip subset covers both files
    worn = the costumes of this convert: costume.<key>.files = the lines their own voice has"""
    rp, tp = (os.path.join(bake, "sounds", n) for n in ("sounds_recipe.json", "kh2_sounds.kh.json"))
    out = os.path.join(gen, "sounds.lua")
    for p in [out] + [os.path.join(gen, f"{n}_sounds.lua") for n in (forms_slots or {})]:
        if os.path.isfile(p):
            os.remove(p)
    if not (os.path.isfile(rp) and os.path.isfile(tp)):
        log(f"sounds: {rp} / {tp} missing (build made before sound data was kept): no sounds.lua, rebuild with Build-KH2")
        if out_dir:   # no stale clips from an earlier convert either
            shutil.rmtree(os.path.join(out_dir, "sound", "kh2sora"), ignore_errors=True)
        return {}
    with open(rp, encoding="utf-8") as f:
        recipe = json.load(f)
    with open(tp, encoding="utf-8") as f:
        table = json.load(f)
    se_present, is_ps2 = sounddata.read_build_info(bake)
    sd = sounddata.build_sounds(recipe, table, slots, se_present, ps2_stereo=ps2_stereo, sound_dir=bake, ps2_baked=is_ps2,
                                bosses=boss_sounds(bake))   # `)` stereo prefix only with -Ps2SfxStereo
    said = ("files[key]{file,src,vol,dur,variants}; motions[name]{len,loop_from,trig[]}; vtbl[row]; step[i]; lock; hit[n]. "
            "Triggers DATA P_EX100.mset, vtbl/atkp DATA 00battle.bin, steps EXE")
    sounddata.write_lua(sd, out, said)
    log(f"sounds: {len(sd['files'])} files, {len(sd['motions'])} motions, {len(sd['vtbl'])} voice rows, "
        f"se_present={se_present} ps2={is_ps2} -> {out}")
    for name, b in sd.get("boss", {}).items():
        log(f"sounds: boss.{name} se={len(b['se'])} voice={len(b['voice'])} motions={len(b['trig'])}")
    files = dict(sd["files"])
    for name, fslots in (forms_slots or {}).items():
        actor = forms.FORMS[name]["actor"]
        if sounddata.actor_rows(recipe, actor) is None:
            log(f"{name} sounds: none in the recipe")
            continue
        fd = sounddata.build_sounds(recipe, table, fslots, se_present, ps2_stereo=ps2_stereo, sound_dir=bake,
                                    ps2_baked=is_ps2, actor=actor, shoots=bool(forms.FORMS[name].get("shoots")))
        fout = os.path.join(gen, f"{name}_sounds.lua")
        sounddata.write_lua(fd, fout, f"{name}: same shape as sounds.lua, recipe actor {actor}. Triggers DATA the form's mset, "
                                      "vtbl/atkp DATA 00battle.bin, steps EXE")
        log(f"{name} sounds: {len(fd['files'])} files, {len(fd['motions'])} motions, {len(fd['vtbl'])} voice rows, "
            f"{len(set(fd['files']) - set(files))} clips not in sounds.lua -> {fout}")
        files.update(fd["files"])
    voices = {}
    for k in worn:
        try:
            v = sounddata.costume_voice(bake, k, files, log)
        except (OSError, ValueError, KeyError, TypeError) as e:
            log(f"WARNING costume {k}: his voice: {e or type(e).__name__}: the normal one")
            continue
        if v:
            voices[k] = {"files": v}
            log(f"costume {k}: {len(v)} lines in his own voice")
    if voices:
        sounddata.write_lua(dict(sd, costume=voices), out, said)
        files.update({f"{k} {n}": r for k, v in voices.items() for n, r in v["files"].items()})
    if out_dir:   # the clips themselves: only this subset, 44100 Hz 16-bit (mono unless ps2_stereo)
        dst = os.path.join(out_dir, "sound", "kh2sora")
        if os.path.isdir(dst):
            shutil.rmtree(dst)   # no stale clips from an earlier convert
        n = soundfiles.write_subset(files, bake, dst, ps2_stereo)
        log(f"kh2sora: SOUND files n={n} stereo={'ps2-se' if ps2_stereo else 'none'} -> {dst}")
    return files


def write_kbreach(args, sets, gen):
    """gen/kbreach.lua (drive task 3): the attack spheres (every group) of each Keyblade set, read from the KH2 extract
    (<bake>.work/kh2 or --kh2). No extract: no file (an older one removed), one log line"""
    kh2 = args.kh2 or os.path.join(args.bake + ".work", "kh2")
    out = os.path.join(gen, "kbreach.lua")
    if os.path.isfile(out):
        os.remove(out)
    if not os.path.isdir(kh2):
        log(f"kbreach: no KH2 extract {kh2}: no kbreach.lua (every Keyblade keeps the Kingdom Key reach of core/params.lua)")
        return
    t = kbreach.build(kh2, sets, log)
    if not t:
        log("kbreach: no usable Keyblade in the extract: no kbreach.lua")
        return
    kbreach.write_lua(t, out)
    log(f"kbreach: {len(t)} sets -> {out}; " + "; ".join(
        f"{st} g1 {'/'.join(str(d) for d, _ in t[st][1])} r{'/'.join(sorted({str(r) for _, r in t[st][1]}))}"
        f" g2 {'/'.join(str(d) for d, _ in t[st][2])} r{'/'.join(sorted({str(r) for _, r in t[st][2]}))}" for st in sorted(t)))


def write_keyblades(args, gen):
    """gen/keyblades.lua (stat rows) + gen/kbtrail.lua (trail spans) of the 24 Keyblades (keyblades task 3). Optional: without
    params/item.json / the KH2 extract the file is left out (an older one removed), one log line each"""
    kh2 = args.kh2 or os.path.join(args.bake + ".work", "kh2")
    sets = [st for st, _, _ in forms.KEYBLADES]
    rows = keyblades.load(args.bake, kh2, sets, log)
    trails = kbtrail.build(kh2, sets, log) if os.path.isdir(kh2) else None
    for name, mod, t in (("keyblades", keyblades, rows), ("kbtrail", kbtrail, trails)):
        out = os.path.join(gen, f"{name}.lua")
        if t:
            mod.write_lua(t, out)
            log(f"{name}: {len(t)} Keyblades -> {out}")
            continue
        if os.path.isfile(out):
            os.remove(out)
        log(f"{name}: no data in the bake: no {name}.lua (every Keyblade uses the Kingdom Key's)")
    return rows


def write_prizes(args):
    """what a Heartless or Nobody leaves (00battle przt) -> gen/prize.lua; a failure is one line"""
    prizefx.write_rows(args.kh2 or os.path.join(args.bake + ".work", "kh2"), args.out, log)


def write_fx(args):
    """gen/fx.lua + materials/kh2sora/fx/*.vtf from <bake>/fx/kh2_fx.bin (fx plan Task 2). Effects are optional: no recording =
    one log line ("no fx", an older fx.lua is removed); a failure here (bad recording) is one WARNING, the convert goes on"""
    kh2 = args.kh2 or os.path.join(args.bake + ".work", "kh2")
    try:
        r = fxdata.build(args.bake, args.out, args.work, kh2=kh2, vtfs=not args.no_compile, log=log)
    except (Exception, SystemExit) as e:
        fxdata.clear_output(args.out)
        log(f"WARNING fx: {e}: no Keyblade effects")
        return "failed"
    log(f"fx: {r}")
    return r


def write_grey(args, worn):
    """the grey copies of Sora's effect pictures (builder/gmod/fxgrey.py), only with a costume that needs them; a failure: his effects keep their colours"""
    try:
        if any(k in costumes.roster.GREY for k in worn):
            fxgrey.build(args.out, [b.fx for b in roster.BOSSES.values()], log=log)
        else:
            fxgrey.clear(args.out)
    except (Exception, SystemExit) as e:
        fxgrey.clear(args.out)
        log(f"WARNING fxgrey: {e or type(e).__name__}: the effects keep their colours in Timeless River's clothes")


def write_hud(args):
    """gen/hud.lua + materials/kh2sora/hud/*.vtf from <bake>/hud (HUD plan H1). Optional: no HUD bake = one log line (an
    older hud.lua is removed); a failure here is one WARNING, the convert goes on"""
    try:
        return huddata.build(args.bake, args.out, log=log)
    except (Exception, SystemExit) as e:
        huddata.clear_output(args.out)
        log(f"WARNING hud: {e}: no KH2 HUD")
        return "failed"


def write_music(args):
    """gen/music.lua + sound/kh2sora_music/*.ogg from <bake>/music (music plan task 2). Optional, as the HUD"""
    try:
        return musicdata.build(args.bake, args.out, log=log)
    except (Exception, SystemExit) as e:
        musicdata.clear_output(args.out)
        log(f"WARNING music: {e}: no KH2 music")


def write_face(args, skins=None):
    """gen/face.lua + materials/kh2sora/face/* (builder/gmod/face.py): the moving face. Optional: a failure is one WARNING, his face stays still"""
    try:
        return face.build(args.bake, args.out, load_slots(), log=log, skins=skins)
    except (Exception, SystemExit) as e:
        face.clear_output(args.out)
        log(f"WARNING face: {e}: his face does not move")
        return "failed"


def write_arena(args):
    """gen/arena.lua + materials/kh2sora/arena/kh2_* (builder/gmod/arenadata.py): the bosses' arenas. Optional, as the HUD"""
    try:
        return arenadata.build(args.bake, args.out, log=log)
    except (Exception, SystemExit) as e:
        try:
            arenadata.clear_output(args.out)
        except OSError:   # a locked old file (perhaps the very reason): the rest of the convert stands
            pass
        log(f"WARNING arena: {e or type(e).__name__}: the boss fights stay on the map")
        return "failed"


def write_town(args):
    """gen/town_<area>.lua, gen/town_<area>_pic.lua + materials/kh2sora/town/* (builder/gmod/towndata.py): Twilight Town. Optional, as the arenas"""
    try:
        return towndata.build(args.bake, args.out, log=log, jobs=towndata.side.jobs())
    except (Exception, SystemExit) as e:
        try:
            towndata.clear_output(args.out)
        except OSError:
            pass
        log(f"town: {type(e).__name__}: {e}")
        why = towndata.safe.why(e)
        log("Twilight Town: not in this build" + (why and ": " + why))
        return []


def write_soralevel(args):
    """gen/soralevel.lua from <bake>/params/{lvup,plrp}.json (builder/gmod/soralevel.py; plan 2 Task 7, the boss fights' "Sora
    level"). Optional: no params = one line; a failure is one WARNING, the boss fights then use the mod's normal numbers"""
    try:
        return soralevel.build(args.bake, args.out, log=log)
    except (Exception, SystemExit) as e:
        soralevel.clear_output(args.out)
        log(f"WARNING soralevel: {e}: boss fights use the normal numbers")
        return "failed"


BOSSES = roster.BOSSES   # plan 3: the bosses a bake can carry (Build-KH2 step boss_<name> -> out/boss/<name>)


def write_bosses(args, scaleparts=None):
    """gen/boss_<name>.lua per boss (builder/gmod/bossdata.py; plan 3 Task 1). Optional: a bake without the boss = one line;
    a failure is one `WARNING boss <name>: ...` line and costs only that boss -> {name: "ok" | "none" | "failed"}.
    scaleparts = {name: prepare_bosses' table} (plan 3 Task 2): written as the gen's `scaleparts`; what his script makes: its own in kin.<kin>"""
    out = {}
    for name in BOSSES:
        try:
            sp = (scaleparts or {}).get(name)
            out[name] = bossdata.build(args.bake, args.out, name, log=log, extra={"scaleparts": sp} if sp else None,
                                       kin={k: (scaleparts or {}).get(f"{name}_{k}") for k in BOSSES[name].kin})
        except (Exception, SystemExit) as e:
            bossdata.clear_output(args.out, name)
            log(f"WARNING boss {name}: {e or type(e).__name__}: this convert has no {name} boss")
            out[name] = "failed"
    return out


BOSS_MODELS = "boss"   # models/kh2sora/boss/<name>.mdl, <name>_2.mdl (plan 3 Task 2, builder/gmod/actor.py)


def remove_boss_models(root, name):
    """<root>/boss/<name>.* and <name>_2.* (root = .../models/kh2sora); the folder goes when empty. Plan 3 Task 3: and the
    boss's materials, <root>/../../materials/models/kh2sora/boss_<name>_t*.vmt / .vtf (actor.prepare's)"""
    d = os.path.join(root, BOSS_MODELS)
    for fn in os.listdir(d) if os.path.isdir(d) else ():
        if fn.split(".")[0] in (name, f"{name}_2") and os.path.isfile(os.path.join(d, fn)):
            os.remove(os.path.join(d, fn))
    if os.path.isdir(d) and not os.listdir(d):
        os.rmdir(d)
    mat = os.path.normpath(os.path.join(root, "..", "..", "materials", "models", "kh2sora"))
    pre = f"boss_{name}_t"
    for fn in os.listdir(mat) if os.path.isdir(mat) else ():
        if fn.startswith(pre) and fn.endswith((".vmt", ".vtf")) and os.path.isfile(os.path.join(mat, fn)):
            os.remove(os.path.join(mat, fn))


def prepare_bosses(args):
    """each boss's models (actor.prepare: SMD / QC / TGA / VMT) -> (jobs (form "boss_<name>"), {name: scaleparts}). A bake
    without the boss: no job (its old models go); a failure: one `WARNING boss <name>: ...` line, no models for that boss
    (the fight still has its gen table: the client draws a stand-in)"""
    jobs, sps = [], {}
    for name in BOSSES:
        d = bossdata.bake_dir(args.bake, name)
        if not os.path.isfile(os.path.join(d, "model.bin")):
            remove_boss_models(os.path.join(args.out, "models", "kh2sora"), name)
            continue
        try:
            job, sps[name] = actor.prepare(args, d, name, log=log)
            jobs.append(job)
        except (Exception, SystemExit) as e:
            log(f"WARNING boss {name}: model: {e or type(e).__name__}: this convert has no {name} model")
            remove_boss_models(os.path.join(args.out, "models", "kh2sora"), name)
    for name in BOSSES:
        for hand in BOSSES[name].hands:   # D-BOSS-55: out/boss/<name>/ally_<hand>_* -> models/kh2sora/boss/<name>_<hand>.mdl
            jobs += prepare_own(args, name, hand, "ally", roster.ALLY_FILES)[0]
        for k in BOSSES[name].kin:   # what his script makes (Saix's claymore): out/boss/<name>/kin_<kin>_* -> models/kh2sora/boss/<name>_<kin>.mdl
            job, sp = prepare_own(args, name, k, "kin", ["model.bin", "pose.bin", "motion.bin", "skel.txt"])
            jobs += job
            if sp:
                sps[f"{name}_{k}"] = sp
    return jobs, sps


def prepare_own(args, name, thing, kind, need):
    """([the job of a thing of a boss's: one of his own weapons (D-BOSS-55) or what his script makes], its scaleparts), a model of its own; none / failed = [], None, its old
    files go"""
    own, src = f"{name}_{thing}", bossdata.bake_dir(args.bake, name)
    files = [(os.path.join(src, f"{kind}_{thing}_{f}"), f) for f in need]
    try:
        if os.path.isfile(files[0][0]):
            d = os.path.join(args.work, kind, own)
            os.makedirs(d, exist_ok=True)
            for p, f in files:
                shutil.copyfile(p, os.path.join(d, f))
            job, sp = actor.prepare(args, d, own, log=log)
            return [job], sp
    except (Exception, SystemExit) as e:
        log(f"WARNING boss {own}: model: {e or type(e).__name__}: this convert has no {own} model")
    remove_boss_models(os.path.join(args.out, "models", "kh2sora"), own)
    return [], None


def scale_keys(slot_frames, slots, counts, ref_k, tag):
    """dropped scale log + {seq: {bone name: (n, 3) ManipulateBoneScale factors}} vs the reference pose (D-T7-1)"""
    lost = []
    for name, s in slots.items():
        sc = np.linalg.norm(slot_frames(name, s)[:, :, :3, :3], axis=-2)   # (frames, bones, 3) axis lengths
        for b in np.where((np.abs(sc - 1).max(axis=(0, 2)) > 0.03) & (counts > 0))[0]:
            lost.append((name, int(b)))
    if lost:
        bones = sorted({b for _, b in lost})
        log(f"{tag + ': ' if tag != 'sora' else ''}bone scale dropped (Source bones have none) on {len(bones)} skinned bones "
            f"({int(counts[bones].sum())} verts): {bones}")
    # ... given back in game per frame (D-T7-1): ManipulateBoneScale factors vs the reference pose
    keys = {}
    for name, s in slots.items():
        ms = slot_frames(name, s)
        for b in np.where(counts[:N_BODY] > 0)[0]:
            r = scalekeys.ratio(ms[:, b], ref_k[b])
            if np.abs(r - 1).max() > 0.01:
                keys.setdefault(name, {})[f"b{int(b):03d}"] = r
    return keys


# Sora's Keyblade model (the base): W_EX010 alt 1 on the chain 228..239 under b178
BASE_KB = {"model": "keyblade_kingdomkey", "hand": "r", "root": split.KEYBLADE_BONE, "first": N_BODY, "prefix": "kb",
           "alt": KB_ALT, "set": "00"}


def kb_groups(mdl, k, vbone=None):
    """the weapon groups of one Keyblade model k (BASE_KB / a kbshared plan): weapon bit, alt id k["alt"], every vertex's
    main bone on k's chain (first .. first + 11)"""
    if vbone is None:
        vbone = skrg.main_bone(mdl)
    lo, hi = k["first"], k["first"] + forms.CHAIN_LEN
    out = []
    for g in mdl.groups:
        if not g.attr & skrg.ATTR_WEAPON or g.alt != k["alt"]:
            continue
        b = vbone[mdl.idx[g.first:g.first + g.n]]
        if b.min() >= lo and b.max() < hi:
            out.append(g)
    return out


def signed_volume(pos, tris):
    """6 x the signed volume of the triangles (n, 3): negative = wound clockwise seen from outside (SMD wants the other)"""
    a, b, c = pos[tris[:, 0]], pos[tris[:, 1]], pos[tris[:, 2]]
    return float(np.einsum("ij,ij->i", a, np.cross(b, c)).sum())


def write_texture(work, stem, tx):
    """one texture's TGA + txt (plainvtf.py) in the materialsrc folder; one of the PC version's sharper ones (hdtex.py) as the finished .vtf"""
    src = os.path.join(work, "materialsrc", "models", "kh2sora")
    os.makedirs(src, exist_ok=True)
    for x in (".tga", ".txt", ".vtf"):   # none of an earlier convert's
        if os.path.isfile(os.path.join(src, stem + x)):
            os.remove(os.path.join(src, stem + x))
    if isinstance(tx, hdtex.Hd):
        px = np.frombuffer(bytes(tx.bgra), np.uint8).reshape(tx.h, tx.w, 4)[..., (2, 1, 0, 3)]
        dxt.vtf(os.path.join(src, f"{stem}.vtf"), px if tx.kind == "dxt5" else px[..., :3], tx.kind, 0)
        return
    with open(os.path.join(src, f"{stem}.tga"), "wb") as f:
        f.write(textures.tga(tx.w, tx.h, tx.bgra))
    with open(os.path.join(src, f"{stem}.txt"), "w", encoding="ascii", newline="\r\n") as f:   # (on every PC: its number is in the .vtf)
        f.write(textures.vtex_txt())


def blade_mat_dir(out):
    return os.path.join(out, "materials", "models", "kh2sora")


def clear_old(out, tex, names=()):
    """the Keyblade files of an earlier convert, just before this one's are moved in (compile_jobs: every picture and studiomdl run is
    done, so a convert that stops leaves the old build whole): all of models/kh2sora/kb (a blade left out this time must not be
    found, Forms.kb_mesh), <form>_kb_* (before keyblades task 10), and the kb_* / <form>_t* materials this convert has no
    texture for. tex = its texture stems, names = the forms it built"""
    root = os.path.join(out, "models", "kh2sora")
    shutil.rmtree(os.path.join(root, "kb"), ignore_errors=True)
    for fn in os.listdir(root) if os.path.isdir(root) else ():
        if any(fn.startswith(f"{n}_kb_") for n in names):
            os.remove(os.path.join(root, fn))
    d = blade_mat_dir(out)
    for fn in os.listdir(d) if os.path.isdir(d) else ():
        stem = os.path.splitext(fn)[0]
        if fn.startswith(("kb_",) + tuple(f"{n}_t" for n in names)) and stem not in tex and stem.removesuffix("_a") not in tex:
            os.remove(os.path.join(d, fn))


def drop_model(root, model):
    """remove <root>/<model>.mdl and its .vvd / .vtx / .phy (root = .../models/kh2sora)"""
    d, stem = os.path.split(os.path.join(root, *model.split("/")))
    for fn in os.listdir(d) if os.path.isdir(d) else ():
        if fn.split(".")[0] == stem:
            os.remove(os.path.join(d, fn))


def prepare_blades(args, mdl, parents, ref_k, seq_s, anims, meshes, strict=False, own_tex=True, required=()):
    """SMD / QC / TGA / VMT of the shared Keyblade models (keyblades tasks 2 / 4, builder/gmod/kbshared.py): anims = anim_plan
    rows (chain + every sequence of seq_s + one tiny triangle), meshes = mesh_plan rows (one reference pose). mdl / ref_k = the
    base bake (its main chain carries all 24 blades) -> a job as prepare_models' + blades = [{model, set, anim, qc, names, tex}],
    anims = [{model, qc, names}]. Textures kb_<set>_t<n>, once per blade. A blade that fails is left out with one WARNING
    (strict: the convert stops). own_tex False (a form's blades, task 10): the textures are the base blades' (none written). required = models whose failure stops the convert (a form's Kingdom Key)"""
    scale, work = args.scale, args.work
    ref_s = source_mats(ref_k, scale)
    pos = source_points(skrg.positions(mdl, ref_k), scale)
    vbone = skrg.main_bone(mdl)
    body = np.concatenate([mdl.idx[g.first:g.first + g.n].reshape(-1, 3) for g in mdl.groups if not g.attr & skrg.ATTR_WEAPON])
    flip = signed_volume(pos, body.astype(np.int64)) < 0   # as prepare_models: the body's winding decides
    qcs, models, tex, mats, blades = [], [], {}, {}, []

    def put(p, name, smd_text, qc_text):
        smdp = os.path.join(work, *f"{p['model']}.smd".split("/"))
        os.makedirs(os.path.dirname(smdp), exist_ok=True)
        with open(smdp, "w", encoding="ascii", newline="\n") as f:
            f.write(smd_text)
        qcp = os.path.join(work, f"{p['model'].replace('/', '_')}.qc")
        with open(qcp, "w", encoding="ascii", newline="\n") as f:
            f.write(qc_text)
        qcs.append(qcp)
        models.append((p["model"], name))
        return {"model": p["model"], "qc": qcp, "names": name}

    def mesh(p):
        gs = kb_groups(mdl, dict(p, model=p["model"]), vbone)
        if not gs:
            raise SystemExit(f"convert: no groups for {p['model']} (weapon bit + alt {p['alt']}) in the base model")
        chain = list(range(p["first"], p["first"] + forms.CHAIN_LEN))
        bones = chain if p["root"] is None else [p["root"]] + chain
        node = {bn: i for i, bn in enumerate(bones)}
        sp = node_list(bones, lambda bn: parents[bn] if parents[bn] in bones else -1)
        tris = [(g, t[[0, 2, 1]] if flip else t) for g in gs
                for t in mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(np.int64)]
        vn = vertex_normals(pos, np.array([t for _, t in tris]))
        stems = kbshared.texture_stems(p["set"], [g.tex for g in gs])
        smd_tris, my_mats = [], {}
        for g, t in tris:
            alpha = bool(g.attr & skrg.ATTR_ALPHA)
            m = stems[g.tex] + ("_a" if alpha else "")
            my_mats[m] = (stems[g.tex], alpha)
            smd_tris.append((m, [(node[int(vbone[v])], pos[v], vn[v],
                                  (float(mdl.verts["u"][v]), 1.0 - float(mdl.verts["v"][v]))) for v in t]))
        names = kbshared.bone_names(p)
        ref = os.path.basename(p["model"]) + ".smd"
        text = smd.write_text(names, sp, frames_for(ref_s[None], bones, sp), smd_tris)
        for t, stem in stems.items() if own_tex else ():
            write_texture(work, stem, mdl.textures[t])
        row = put(p, names, text, kbshared.mesh_qc(p, "kb/" + ref))
        mats.update(my_mats)
        tex.update({stem: t for t, stem in stems.items()})
        blades.append(dict(row, set=p["set"], anim=p["include"], tex=sorted(stems.values())))
        log(f"{p['model']}: {len(names)} bones, {len(tris)} tris, mesh only ({p['form']})")

    for p in meshes:
        try:
            mesh(p)
        except (Exception, SystemExit) as e:
            if strict or p["model"] in required:
                raise
            blade_out(p["model"], p["set"], e)
    if not blades:
        log("WARNING Keyblades: no shared Keyblade model: every Keyblade is drawn as the Kingdom Key")
        return {"qcs": [], "models": [], "tex": [], "blades": [], "anims": [], "strict": strict, "required": set(required)}

    anim_rows = []
    stub_mat = sorted(mats)[0]
    for p in anims:
        chain = list(range(p["first"], p["first"] + forms.CHAIN_LEN))
        bones = [p["root"]] + chain
        sp = node_list(bones, lambda bn: parents[bn] if parents[bn] in bones else -1)
        names = kbshared.bone_names(p)
        o = ref_s[chain[0]][:3, 3]
        up = np.array([0.0, 0.0, 1.0])
        stub = [(stub_mat, [(1, o + d * kbshared.STUB, up, (0.0, 0.0)) for d in (np.zeros(3), np.array([1.0, 0, 0]), np.array([0, 1.0, 0]))])]
        seqs = []
        stem = p["model"].replace("/", "_")
        os.makedirs(os.path.join(work, "anims"), exist_ok=True)
        for sname, ms in seq_s.items():
            rel = f"anims/{stem}_{sname}.smd"
            with open(os.path.join(work, rel), "w", encoding="ascii", newline="\n") as f:
                f.write(smd.write_text(names, sp, frames_for(ms, bones, sp)))
            seqs.append((sname, rel))
        anim_rows.append(put(p, names, smd.write_text(names, sp, frames_for(ref_s[None], bones, sp), stub),
                             kbshared.anim_qc(p, p["model"] + ".smd", seqs)))
        log(f"{p['model']}: {len(names)} bones, {len(seqs)} sequences, shared animation")

    if own_tex:
        matdir = blade_mat_dir(args.out)
        os.makedirs(matdir, exist_ok=True)
        for m, (stem, alpha) in sorted(mats.items()):
            with open(os.path.join(matdir, f"{m}.vmt"), "w", encoding="ascii", newline="\n") as f:
                f.write(textures.vmt(f"models/kh2sora/{stem}", alpha))
        log(f"Keyblade materials: {len(mats)} ({len(tex)} textures)")
    return {"qcs": qcs, "models": models, "tex": sorted(tex) if own_tex else [], "blades": blades, "anims": anim_rows,
            "strict": strict, "required": set(required)}


def blade_out(model, st, e):
    """one Keyblade model left out: the WARNING (its files of an earlier convert: clear_old)"""
    log(f"WARNING Keyblade {st} ({model}): {e or type(e).__name__}: left out (drawn as the Kingdom Key)")


def prepare_models(args, tag, mdl, sk, parents, ref_k, seq_s, kbs=(), extra=None):
    """SMD / QC / TGA / VMT for one body: <tag>_body + the split.plan parts + one model per Keyblade in kbs (BASE_KB for Sora;
    none for a form: form_blades) -> {qcs, models [(name, bones)], tex [texture file stems]}. tag "sora" = the base
    (extra hand bones, attachments, phys); a form ("valor", drive task 2) gets no phys / hand bones, its own material names
    <tag>_t<n> (its textures differ). extra = {name: Source matrices} for the body's parts alone, with the quick cross-fade too (board.py). A Keyblade model = its root hand bone + its 12 chain bones (<prefix>00..11)"""
    scale, work = args.scale, args.work
    ref_s = source_mats(ref_k, scale)
    pos = source_points(skrg.positions(mdl, ref_k), scale)
    vbone = skrg.main_bone(mdl)   # the SMD gets one bone per vertex: every P_EX100 / W_EX010 vertex has one (DATA bake)
    multi = int((mdl.verts["n"] > 1).sum())
    if multi:
        log(f"WARNING: {tag}: {multi} vertices have more than one influence; only the heaviest bone is kept")
    body_groups = [g for g in mdl.groups if not g.attr & skrg.ATTR_WEAPON]
    kb_sets = []
    for k in kbs:
        gs = kb_groups(mdl, k, vbone)
        if not gs:
            raise SystemExit(f"convert: no groups for {k['model']} (weapon bit + alt {k['alt']} on bones "
                             f"{k['first']}..{k['first'] + forms.CHAIN_LEN - 1}) in the {tag} model")
        kb_sets.append((k, gs))

    def tris_of(groups):
        out = []
        for g in groups:
            t = mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(np.int64)
            out += [(g, x) for x in t]
        return out

    body_tris = tris_of(body_groups)
    kb_tris = [tris_of(gs) for _, gs in kb_sets]
    allt = np.array([t for _, t in body_tris])
    vol = signed_volume(pos, allt)
    flip = vol < 0   # SMD: counter-clockwise seen from outside (positive signed volume)
    log(f"{tag + ' ' if tag != 'sora' else ''}winding: signed volume {vol:.0f} -> {'flip' if flip else 'keep'}")
    if flip:
        body_tris = [(g, t[[0, 2, 1]]) for g, t in body_tris]
        kb_tris = [[(g, t[[0, 2, 1]]) for g, t in tt] for tt in kb_tris]

    tri_bones = [tuple(sorted({int(vbone[v]) for v in t})) for _, t in body_tris]
    if max(max(t) for t in tri_bones) >= N_BODY:
        raise SystemExit(f"convert: {tag}: a body triangle uses a weapon bone (>= {N_BODY})")
    parts = split.plan(sk, max_bones=128, tri_bones=tri_bones)
    where = split.assign(parts, tri_bones)
    if min(where) < 0:
        raise SystemExit(f"convert: {tag}: {where.count(-1)} triangles fit no part")
    for i, p in enumerate(parts):
        log(f"{tag + ' ' if tag != 'sora' else ''}part {p.name}: {len(p.bones)} owned + {len(p.shared)} shared = {len(p.all)} bones, "
            f"{where.count(i)} tris")

    os.makedirs(os.path.join(work, "anims"), exist_ok=True)
    models = []   # (model name, bones, tris); sora_body also gets BODY_EXTRA_BONES (not in bones)
    for i, p in enumerate(parts):
        models.append((f"{tag}_{p.name}", p.all, [t for t, w in zip(body_tris, where) if w == i]))
    chain_names = {}
    for (k, _), tt in zip(kb_sets, kb_tris):
        chain = list(range(k["first"], k["first"] + forms.CHAIN_LEN))
        if chain[-1] >= mdl.n_bones:
            raise SystemExit(f"convert: {k['model']}: chain {chain[0]}..{chain[-1]} beyond the model's {mdl.n_bones} bones")
        models.append((k["model"], [k["root"]] + chain, tt))
        chain_names.update({bn: f"{k['prefix']}{bn - k['first']:02d}" for bn in chain})

    def name_of(bn):
        return f"b{bn:03d}" if bn < N_BODY else chain_names[bn]

    mats_used = set()
    qcs = []
    for mname, bones, tris in models:
        if not tris:
            raise SystemExit(f"convert: model {mname} has no triangles")
        sp = node_list(bones, lambda bn: parents[bn] if parents[bn] in bones else -1)
        names = [name_of(bn) for bn in bones]
        node = {bn: i for i, bn in enumerate(bones)}
        vn = vertex_normals(pos, np.array([t for _, t in tris]))
        smd_tris = []
        for g, t in tris:
            m = material(g, tag)
            mats_used.add((m, g.tex, bool(g.attr & skrg.ATTR_ALPHA)))
            vs = []
            for v in t:
                v = int(v)
                bn = int(vbone[v])
                if bn not in node:
                    raise SystemExit(f"convert: {mname}: vertex {v} on bone {bn} outside the model")
                uv = (float(mdl.verts["u"][v]), 1.0 - float(mdl.verts["v"][v]))
                vs.append((node[bn], pos[v], vn[v], uv))
            smd_tris.append((m, vs))
        ref = os.path.join(work, f"{mname}.smd")
        ref_frames = frames_for(ref_s[None], bones, sp)
        more = BODY_EXTRA_BONES if mname == BODY_MODEL else []
        attach = BODY_ATTACHMENTS if mname == BODY_MODEL else ()
        names_x, sp_x, ref_frames = extra_bones(names, sp, ref_frames, more)
        if more:
            log(f"{mname}: extra bones {[n for n, _ in more]} (no vertices), attachments {[a[0] for a in attach]}")
        with open(ref, "w", encoding="ascii", newline="\n") as f:
            f.write(smd.write_text(names_x, sp_x, ref_frames, smd_tris))
        block = None
        if args.phys and mname == PHYS_MODEL:
            used = {int(v) for _, t in tris for v in t}
            ptxt, block, n_phys = phys_for_body(names_x, sp_x, ref_frames[0], bones, pos, used, ref_s)
            with open(os.path.join(work, PHYS_SMD), "w", encoding="ascii", newline="\n") as f:
                f.write(ptxt)
            log(f"{mname}: {n_phys} collision pieces -> {os.path.join(work, PHYS_SMD)}")
        seqs = []
        own = (extra or {}) if mname.startswith(f"{tag}_") else {}   # (not the Keyblade's)
        for sname, ms in {**seq_s, **own}.items():
            rel = f"anims/{mname}_{sname}.smd"
            with open(os.path.join(work, rel), "w", encoding="ascii", newline="\n") as f:
                f.write(smd.write_text(names_x, sp_x, extra_bones(names, sp, frames_for(ms, bones, sp), more)[2]))
            seqs.append((sname, rel))
        qcp = os.path.join(work, f"{mname}.qc")
        with open(qcp, "w", encoding="ascii", newline="\n") as f:
            f.write(qc.text(f"kh2sora/{mname}.mdl", f"{mname}.smd", seqs, keep=names_x, phys=block,
                            attachments=attach, quick=tuple(n for n in own if n in board.QUICK)))
        qcs.append(qcp)
        log(f"{mname}: {len(names_x)} bones, {len(tris)} tris, {len(seqs)} sequences -> {qcp}")

    # textures
    tex_used = sorted({t for _, t, _ in mats_used})
    tex = []
    for t in tex_used:
        stem = f"{tag}_t{t}"
        write_texture(work, stem, mdl.textures[t])
        tex.append(stem)
    matdir = os.path.join(args.out, "materials", "models", "kh2sora")
    os.makedirs(matdir, exist_ok=True)
    for m, t, alpha in sorted(mats_used):
        with open(os.path.join(matdir, f"{m}.vmt"), "w", encoding="ascii", newline="\n") as f:
            f.write(textures.vmt(f"models/kh2sora/{tag}_t{t}", alpha))
    log(f"{tag + ' ' if tag != 'sora' else ''}materials: {sorted(m for m, _, _ in mats_used)} (textures {tex_used})")
    return {"qcs": qcs, "models": [(m, bones) for m, bones, _ in models], "tex": tex}


BUILT_MARK = "gmodhearts-build.txt"   # the same name as tools/Common.ps1 $BuildMark


def remove_built(built):
    """our own folder; the mark goes last, so a removal that was stopped in the middle is still known as ours"""
    for e in list(os.scandir(built)):
        if e.name == BUILT_MARK:
            continue
        if e.is_dir(follow_symlinks=False) and not e.is_junction():
            shutil.rmtree(e.path)
        elif e.is_junction():
            os.rmdir(e.path)   # the link itself
        else:
            os.remove(e.path)
    if os.path.isfile(os.path.join(built, BUILT_MARK)):
        os.remove(os.path.join(built, BUILT_MARK))
    os.rmdir(built)


def claim_built(built):
    """<game>/models/kh2sora is where studiomdl writes; it is emptied and removed afterwards. One that is already there goes away
    only with our mark in it (a convert that was stopped in the middle); anything else is somebody's own: stop"""
    if not os.path.lexists(built):
        return
    if os.path.isdir(built) and not os.path.islink(built) and not os.path.isjunction(built):
        if not os.listdir(built) or os.path.isfile(os.path.join(built, BUILT_MARK)):
            remove_built(built)
            return
    raise SystemExit(f"convert: {built} is not from GMODHearts: not touched. Move it away, then convert again")


ROXAS_OUTFITS = tuple(roxasforms.stem(f, "") for f in roxasforms.SKINS)   # their files' names begin so


def prepare_roxas(args, bodies):
    """Roxas (the skin, builder/gmod/roxas.py): bodies = {"sora" / a form: its reference pose} -> one job (form "roxas") + gen/roxas.lua's rows,
    or (None, {}) with a line when this bake has no Roxas. Each body: mesh-only models that take their sequences from that body's own"""
    f = os.path.join(args.bake, "out", "forms", "roxas_model.bin")
    kh2 = args.kh2 or os.path.normpath(args.bake).rstrip("\\/") + ".work/kh2"
    files = [os.path.join(kh2, d, "original", "obj", n) for d, n in (("kh2_sixth", "P_EX100.mdlx"), ("kh2_first", "P_EX110.mdlx"))]
    lack = [p for p in [f] + files if not os.path.isfile(p)]
    if lack:
        log(f"roxas: none (no {lack[0]})")
        return None, {}
    two = []
    for p in files:
        with open(p, "rb") as fh:
            two.append(roxas.read_bones(fh.read()))
    sora, rox = two
    whole = {p.name: p for p in split.plan(skel.Skel(sora[0], sora[1][:, :3, 3], []))}
    pair, flaps = roxas.without(roxas.pairs(sora, rox), set(whole["coat"].bones))
    mdl = skrg.read(f)
    mdl = roxas.lining(mdl)
    mdl = hdtex.swap(mdl, "roxas", hdtex.source(args.bake), log)
    mdl = replace(mdl, textures=[roxas.no_stripe(t) if i == 0 else t for i, t in enumerate(mdl.textures)])   # (only the small picture has it)
    pics = roxas_outfits(args, mdl, rox[1])   # before rebase: with his own bones; their files are there before a model names them
    mdl, own = roxas.rebase(mdl, pair, sora, rox)
    own = {b: replace(o, kind="cloth") if o.bone in flaps else o for b, o in own.items()}
    log(f"roxas: {len(pair)} of {len(rox[0])} bones are Sora's, {len(own)} of his own swing")
    moves, own = roxas_moves(args, own, pair, sora, rox)
    parents = list(sora[0]) + [split.KEYBLADE_BONE] * (roxas.OWN_FIRST - N_BODY) + [own[b].parent for b in sorted(own)]
    first = np.concatenate([[0], np.cumsum(mdl.verts["n"])]).astype(int)
    links = [[(int(b), float(p[3])) for b, p in zip(mdl.infl["b"][a:z], mdl.infl["p"][a:z])] for a, z in zip(first, first[1:])]
    fingers = set(whole["fingers"].bones)
    tris = {p: [] for p in roxas.PARTS}
    for g in mdl.groups:
        for t in mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(int):
            tris[roxas.part_of([b for v in t for b, _ in links[v]], own, fingers)].append((g, t))

    def bones_of(part):
        out = set(whole["body"].bones) & set(pair.values()) if part == "body" else set()   # the fingers and his own part hang on these
        for b in {b for _, t in tris[part] for v in t for b, _ in links[v]}:
            while b >= 0 and b not in out:
                out.add(b)
                b = parents[b]
        if len(out) > 128:
            raise SystemExit(f"convert: roxas {part}: {len(out)} bones (max 128)")
        return sorted(out)

    job, rows, mats = {"qcs": [], "models": [], "tex": [], "form": "roxas"}, {}, {}
    os.makedirs(os.path.join(args.work, "roxas"), exist_ok=True)
    for body, ref_k in bodies.items():
        ref_k = roxas.pose(ref_k[:N_BODY], own)
        ref_s, pos = source_mats(ref_k, args.scale), source_points(skrg.positions(mdl, ref_k), args.scale)
        flip = signed_volume(pos, np.array([t for ts in tris.values() for _, t in ts])) < 0
        for part in [p for p in roxas.PARTS if tris[p]]:
            bones = bones_of(part)
            node = {b: i for i, b in enumerate(bones)}
            sp = node_list(bones, lambda b: parents[b])
            mine = [(g, t[[0, 2, 1]] if flip else t) for g, t in tris[part]]
            vn = vertex_normals(pos, np.array([t for ts in tris.values() for _, t in ts]) if not flip else
                                np.array([t[[0, 2, 1]] for ts in tris.values() for _, t in ts]))   # of the whole body: no seam between the parts
            out = []
            for g, t in mine:
                m = material(g, "roxas")
                mats[m] = (g.tex, bool(g.attr & skrg.ATTR_ALPHA))
                out.append((m, [([(node[b], w) for b, w in links[v]], pos[v], vn[v], (float(mdl.verts["u"][v]), 1.0 - float(mdl.verts["v"][v])))
                                for v in t]))
            name = roxas.model(body, part)
            names = [roxas.bone_name(b) for b in bones]
            skins = roxasforms.skins(sorted({m for m, _ in out}), pics)
            with open(os.path.join(args.work, f"{name}.smd"), "w", encoding="ascii", newline="\n") as fh:
                fh.write(smd.write_text(names, sp, frames_for(ref_s[None], bones, sp), out))
            qcp = os.path.join(args.work, name.replace("/", "_") + ".qc")
            with open(qcp, "w", encoding="ascii", newline="\n") as fh:
                fh.write(roxas.qc_text(body, part, f"{name}.smd", bones, own, args.scale, skins))
            job["qcs"].append(qcp)
            job["models"].append((name, names))
            rows.setdefault(body, []).append(part)
            log(f"{name}: {len(bones)} bones, {len(out)} tris, mesh only")
            if body == "sora" and part == "own" and moves:   # the same mesh with KH2's own motion of his hair and clothes, no physics
                seqs = []
                for n, loc in moves.items():
                    ms = np.repeat(ref_k[None], len(loc[min(own)]), 0)   # the bones they hang on: merged with the body in the game
                    for b in sorted(own):
                        ms[:, b] = ms[:, own[b].parent] @ loc[b]
                    rel = f"roxas/moves_{n}.smd"
                    with open(os.path.join(args.work, rel), "w", encoding="ascii", newline="\n") as fh:
                        fh.write(smd.write_text(names, sp, frames_for(source_mats(ms, args.scale), bones, sp)))
                    seqs.append((n, rel))
                qcp = os.path.join(args.work, roxas.MOVES_MODEL.replace("/", "_") + ".qc")
                with open(qcp, "w", encoding="ascii", newline="\n") as fh:
                    fh.write(qc.text(f"kh2sora/{roxas.MOVES_MODEL}.mdl", f"{name}.smd", seqs, keep=names, quick=board.QUICK) + roxasforms.texturegroup(skins))
                job["qcs"].append(qcp)
                job["models"].append((roxas.MOVES_MODEL, names))
                rows[body].append("moves")
                log(f"{roxas.MOVES_MODEL}: {len(seqs)} of his own motions")
    matdir = blade_mat_dir(args.out)
    os.makedirs(matdir, exist_ok=True)
    for m, (t, alpha) in sorted(mats.items()):
        stem = f"roxas_t{t}"
        if stem not in job["tex"]:
            write_texture(args.work, stem, mdl.textures[t])
            job["tex"].append(stem)
        with open(os.path.join(matdir, f"{m}.vmt"), "w", encoding="ascii", newline="\n") as fh:
            fh.write(textures.vmt(f"models/kh2sora/{stem}", alpha))
    job["tex"] += [roxasforms.stem(f, t) for f, t in pics]
    return job, rows


def roxas_outfits(args, mdl, bind):
    """his own clothes for each Drive Form (builder/gmod/roxasforms), files and all -> {(form, picture): texture}; whatever goes wrong: {}, his normal ones"""
    try:
        t = time.time()
        mats = {material(g, "roxas"): (g.tex, bool(g.attr & skrg.ATTR_ALPHA)) for g in mdl.groups if not g.attr & skrg.ATTR_WEAPON}
        pics = outfit_materials(args, mats, roxasforms.pictures(mdl, bind, log))
        log(f"roxas: his own clothes for {len({f for f, _ in pics})} Drive Forms ({time.time() - t:.0f} s)")
        return pics
    except Exception as e:
        log(f"WARNING roxas: {type(e).__name__}: {e}: his normal clothes in every form")
        return {}


def outfit_materials(args, mats, pics):
    """the pictures and their materials, like his own ones (mats = {material: (picture, see-through)}); none of an earlier convert's stay -> pics without the forms whose
    files could not be written (one WARNING each)"""
    matdir, pics = blade_mat_dir(args.out), dict(pics)
    os.makedirs(matdir, exist_ok=True)

    def clear():
        keep = [roxasforms.stem(f, t) for f, t in pics]
        for fn in os.listdir(matdir):
            if fn.startswith(ROXAS_OUTFITS) and fn.split(".")[0].removesuffix("_a") not in keep:
                os.remove(os.path.join(matdir, fn))
    clear()
    for (form, t), tx in list(pics.items()):
        if (form, t) not in pics:
            continue
        try:
            stem = roxasforms.stem(form, t)
            write_texture(args.work, stem, tx)
            for alpha in {a for mt, a in mats.values() if mt == t}:
                with open(os.path.join(matdir, f"{stem}{'_a' if alpha else ''}.vmt"), "w", encoding="ascii", newline="\n") as fh:
                    fh.write(textures.vmt(f"models/kh2sora/{stem}", alpha, shines=True))
        except Exception as e:
            log(f"WARNING roxas {form}: {type(e).__name__}: {e}: his normal clothes in this form")
            pics = {k: v for k, v in pics.items() if k[0] != form}
            clear()
    return pics


def roxas_moves(args, own, pair, sora, rox):
    """({move: {own bone: its matrices}}, own at KH2's rest) from out/forms/roxas_pose.bin; a bake without it: ({}, own), all by physics"""
    p = os.path.join(args.bake, "out", "forms", "roxas_pose.bin")
    if not os.path.isfile(p):
        log(f"roxas: no {p}: his hair and clothes only swing (run Setup again)")
        return {}, own
    pose, slots = skrp.Pose(p), load_slots()
    have = [n for n in roxas.MOVES if slots[n] in pose.dir]
    if "idle" not in have or pose.n_bones < len(rox[0]):
        log(f"WARNING roxas: {p} is not his: his hair and clothes only swing")
        return {}, own
    his = {n: pose.slot(slots[n]) for n in have}
    fl = floating.roxas_pose(args.bake, len(rox[0]), log=log)   # D-BOSS-91
    if fl is not None:
        his[floating.NAME] = fl
    his.update(leap.roxas_poses(args.bake, len(rox[0]), log=log))   # D-TOWN-22
    his.update(board.roxas_poses(args.bake, len(rox[0]), log=log))
    moves, own = roxas.motions(his, own, pair, sora, rox)
    long = skrp.Pose(os.path.join(args.bake, "out", "sora_pose.bin")).dir
    for n, m in roxas.HELD.items():
        if m in moves and slots[n] in long:
            moves[n] = roxas.held(moves[m], long[slots[n]][0])
    return moves, own


def try_roxas(args, bodies, gen):
    """prepare_roxas + gen/roxas.lua; a failure costs only Roxas (one WARNING) -> [job] or []"""
    try:   # his files of an earlier convert stay until this one's are made (compile_jobs)
        job, rows = prepare_roxas(args, bodies)
    except (Exception, SystemExit) as e:
        drop_roxas(args, e)
        return []
    if not job:
        remove_roxas(args.out)
        return []
    with open(os.path.join(gen, "roxas.lua"), "w", encoding="ascii", newline="\n") as f:
        f.write(roxas.lua_text(rows))
    return [job]


def drop_roxas(args, e):
    log(f"WARNING roxas: {e or type(e).__name__}: this convert has no Roxas")
    remove_roxas(args.out)


def remove_roxas(out):
    """his files of an earlier convert: gen/roxas.lua, models/kh2sora/roxas/, his materials"""
    mat = blade_mat_dir(out)
    for p in [os.path.join(out, "lua", "kh2sora", "gen", "roxas.lua")] + [os.path.join(mat, fn) for fn in (os.listdir(mat) if os.path.isdir(mat) else ())
                                                                           if fn.startswith(("roxas_t", *ROXAS_OUTFITS))]:
        if os.path.isfile(p):
            os.remove(p)
    shutil.rmtree(os.path.join(out, "models", "kh2sora", "roxas"), ignore_errors=True)


def remove_form_outputs(out, names=None):
    """no form in the bake: no stale gen/forms.lua, gen/<form>_*.lua, models/kh2sora/<form>_* or their materials from an
    earlier convert. names (wisdom task 3): only these forms' files (not in this bake, or failed)"""
    gen = os.path.join(out, "lua", "kh2sora", "gen")
    dest = os.path.join(out, "models", "kh2sora")
    mat = os.path.join(out, "materials", "models", "kh2sora")
    gone = []
    for d in (gen, dest, mat):
        if not os.path.isdir(d):
            continue
        for fn in os.listdir(d):
            if (names is None and fn in ("forms.lua", "kbreach.lua") and d == gen
                    or any(fn.startswith(f"{n}_") for n in (forms.FORMS if names is None else names))):
                os.remove(os.path.join(d, fn))
                gone.append(fn)
    if gone:
        log(f"forms: removed stale {sorted(gone)}")


def form_blade(bake, name, picked, poses=None, log=None, lines=None):
    """gen/<form>_blade.lua (drive task 3) = {r = <blade table as gen/blade.lua>, l = <same>}: each hand's windows + grip / tip
    segments from its hits file (FORMS hits: right, left), its trail windows from the recipe actor's weapon 0 / 1. lines[<form>_<hand>] = combatdata.follow_windows' rows (poses, log)"""
    f = forms.FORMS[name]
    if not f["hits"]:   # wisdom task 3: no Keyblade window at all (an empty win list: the server sweeps nothing), the trails stay
        tr = combatdata.trails(os.path.join(bake, "sounds", "kh2_sounds.kh.json"), picked, f["actor"], 0)
        return {"r": {n: {"win": [], "seg": {}, "trail": w} for n, w in tr.items()}, "l": {}}
    return {hand: combatdata.build_blade(bake, picked, hits=f"out/{f['hits'][i]}", actor=f["actor"],
                                         weapon=forms.CHAINS[hand]["weapon"], poses=poses, hand=forms.CHAINS[hand]["root"],
                                         log=log and (lambda s, h=hand: log(f"{name} {h}: {s}")), body_win=f.get("body_win", False),
                                         lines=None if lines is None else lines.setdefault(f"{name}_{hand}", {}),
                                         shapes=msetraw.body_shapes(bake, f["mset"]) if f.get("mset") else None,
                                         mset=f["mset"].replace("P_EX100", "W_EX010") if f.get("mset") else None)
            for i, hand in enumerate(f.get("chains", ("r", "l")))}


def form_root(rm, motion):
    """the root tracks of a form's own motions for gen/<form>_combat.lua root (core/loco.lua Loco.set_root(tbl, form)): name ->
    {z, x, y, yaw = {[gfr] = cumulative}}; a motion without root motion is left out (then it has none, never base Sora's)"""
    return {n: {k: dict(enumerate(v)) for k, v in t.items()} for n, t in rm.items() if n in motion}


def form_blades(args, name, base, parents, ref_k, seq_s, sets):
    """the prepare_blades jobs of a form (keyblades task 10): per hand one animation model + the blades of `sets` (the base job's),
    skinned from the base bake `base` into the form's pose. The Kingdom Key and the animation models must build, as <form>_kb_r did"""
    jobs = []
    for hand in kbshared.BODIES[name]:
        c = forms.CHAINS[hand]
        ref, seqs = kbshared.chain_view(ref_k, seq_s, c["first"])
        anim, meshes = kbshared.form_plans(name, hand, sets)
        anim = dict(anim, first=forms.CHAINS["r"]["first"])   # chain_view's numbering
        jobs.append(prepare_blades(args, base, list(parents[:N_BODY]) + [c["root"]] * forms.CHAIN_LEN, ref, seqs, [anim], meshes,
                                   own_tex=False, required={anim["model"], f"kb/00_{name}_{hand}"}))
    return jobs


def build_form(args, name, sk, gen, all_slots, base, sets):
    """one Drive form (drive task 2): models <name>_body / _fingers / _hair / _coat (same split.plan as Sora: the form
    body has Sora's 228 body bones, parents from skel.txt), gen/<name>_{combat,rootmotion,scalekeys}.lua -> (jobs, forms.lua row,
    picked slots, the left hand's sets). base / sets = the base bake's model and the sets its blade job has. Bone parents: skel.txt (P_EX100); drive task 1 test_skeleton proves P_EX100_BTLF's first 228 equal them.
    Drive task 3: gen/<name>_blade.lua (form_blade). Keyblades task 10: its Keyblades = the shared meshes (form_blades; each
    chain's 12 bones flat under its hand bone, as the base Keyblade without kb_skel.txt)."""
    f = forms.FORMS[name]
    bake, scale = args.bake, args.scale
    mdl = hdtex.swap(skrg.read(os.path.join(bake, "out", f["model"])), name, hdtex.source(bake), log)
    pose = skrp.Pose(os.path.join(bake, "out", f["pose"]))
    motion = os.path.join("out", f["motion"])
    if mdl.n_bones != pose.n_bones or mdl.n_bones < N_BODY:
        raise SystemExit(f"convert: {name}: unexpected bake: model {mdl.n_bones} bones, pose {pose.n_bones}")
    skrm = combatdata.skrm_slots(os.path.join(bake, motion))
    present = set(pose.dir) & set(skrm)
    if f.get("slots"):   # anti task 2: names only this form has
        all_slots = {**all_slots, **f["slots"]}
    picked = forms.pick_slots(all_slots, present)
    left = [n for n in all_slots if n not in picked]
    moved = {n: s for n, s in picked.items() if s != all_slots[n]}
    log(f"{name}: {len(picked)} sequences from {len(present)} slots; variant pick {moved}; no slot for {left}")
    ref_slot = picked.get("idle")
    if ref_slot is None:
        raise SystemExit(f"convert: {name}: no idle slot")
    ref_k = pose.slot(ref_slot)[REF_FRAME]
    skkm = None   # his own constraint-switching motions, as base Sora's (kh2mot.py; Anti Form has none)
    if name in kh2mot.FORM_MODELS:
        p = kh2mot.form_file(args.kh2mot or os.path.join(bake, "out", "sora_kh2mot.skkm"), name)
        if os.path.isfile(p):
            skkm = kh2mot.parse(p)
            if skkm[0] != N_BODY:
                raise SystemExit(f"convert: {p}: {skkm[0]} bones, expected {N_BODY}")
        else:
            log(f"WARNING: {name}: no {p}: his constraint-switching motions keep the plain bake's arms")
    log(f"{name}: reference pose slot {ref_slot} frame {REF_FRAME}")
    cache = {}

    def slot_frames(n, s):
        if n not in cache:
            fr = pose.slot(s)
            if skkm is not None:
                try:
                    fr, info = kh2mot.apply(fr, skkm, s, parents)
                except ValueError as e:
                    raise SystemExit(f"convert: {name}: {n}: {e}")
                if info is not None:
                    log(f"{name}: {n} (slot {s}): {kh2mot.told(info)}")
            cache[n] = fr
        return cache[n]

    spare = f.get("spare_chains", 0)   # anti task 2: a chain the model has and nothing draws
    nc = forms.n_chains(name) + spare
    if mdl.n_bones != N_BODY + nc * forms.CHAIN_LEN:
        raise SystemExit(f"convert: {name}: {mdl.n_bones} bones, expected {N_BODY} body + {nc} Keyblade chain(s)")
    parents = list(sk.parents)
    for hand in f.get("chains", ("r", "l")):
        parents += [forms.CHAINS[hand]["root"]] * forms.CHAIN_LEN
    parents += [forms.CHAINS["r"]["root"]] * (forms.CHAIN_LEN * spare)
    counts = np.bincount(mdl.infl["b"], minlength=mdl.n_bones)
    keys = scale_keys(slot_frames, picked, counts, ref_k, name)
    with open(os.path.join(gen, f"{name}_scalekeys.lua"), "w", encoding="ascii", newline="\n") as fh:
        fh.write(scalekeys.lua_text(keys))
    rm = rootmotion.build(os.path.join(bake, motion), picked)
    rootmotion.write_lua(rm, os.path.join(gen, f"{name}_rootmotion.lua"))
    cb = combatdata.build_combat(bake, picked, body=f["body"], motion=motion.replace(os.sep, "/"), shots=f.get("shoots", False))
    if f.get("mset"):
        raw = {s: {"nohit": m["nohit"]} for s, m in msetraw.read(bake, f["mset"]).items() if "nohit" in m}
        log(f"{name}: NO_HIT windows in {msetraw.merge(cb['motion'], picked, raw)} motions")
    cb["root"] = form_root(rm, cb["motion"])   # formroot
    if f.get("shoots"):
        combatdata.shot_tips(pose, picked, cb["motion"], first=forms.CHAINS["r"]["first"])
        log(f"{name}: shots " + ", ".join(f"{n} {len(m['shots'])}" for n, m in sorted(cb["motion"].items()) if "shots" in m))
    if f.get("mset"):   # limit task 4: windows the SKRM bits do not carry (ranges 17 / 20 / 26)
        raw = msetraw.read(bake, f["mset"])
        n = msetraw.merge(cb["motion"], picked, raw)
        log(f"{name}: raw mset ranges on {n} motions")
        if not raw:
            raise SystemExit(f"convert: {name}: no follow-up windows (needs <bake>.work\\kh2)")
        combatdata.add_stats(cb["atkp"], os.path.join(bake, "params", "atkp.json"))
    combatdata.write_lua(cb, os.path.join(gen, f"{name}_combat.lua"),
                         f"{name}: ptya[idx 0-based] of params/body_{f['body']}.json; atkp[id] (shared); motion[name] ranges "
                         f"of {f['motion']} (GFR, inclusive). Ref 28.4 / 28.5 / 29")
    log(f"{name}: root motion {sorted(rm)}; combat {len(cb['ptya'])} ptya, {len(cb['motion'])} motions; "
        f"scale keys {sorted({b for k in keys.values() for b in k})} -> {gen}\\{name}_*.lua")
    if f.get("bodyvol"):
        bv = combatdata.write_form_bodyvol(bake, gen, name, f["bodyvol"], picked, pose)
        log(f"{name}: body hits {sorted(bv['motion'])} groups {sorted(bv['shape'])}")
    bl = form_blade(bake, name, picked, lambda n, s: (pose.slot(s), slot_frames(n, s)) if skkm and s in skkm[1] else None, log, args.hit_lines)
    combatdata.write_lua(bl, os.path.join(gen, f"{name}_blade.lua"),
                         f"{name}: hand (r / l) -> name -> win {{start, stop, atkp, group, power}}, seg[gfr] = {{grip xyz, tip xyz}} "
                         f"KH cm (Sora frame +x left, +y up, +z forward), win.r = a body window's sphere radius (KH cm, centre = seg; with h, up: an ellipsoid over his root), trail = weapon_trail windows. DATA {' / '.join(f['hits']) or 'no hit file'}")
    for hand in bl:
        no = sorted(n for n, v in bl[hand].items() if "trail" not in v)
        log(f"{name} blade {hand}: {len(bl[hand])} motions with windows {sorted(bl[hand])}"
            + (f"; no trail for {no}" if no else ""))
    body = [f"{n} ({picked[n]}): " + " ".join(f"[{w[0]}..{w[1]} atkp {w[2]} g{w[3]} r{w.r}{' h%d up%d' % (w.h, w.up) if hasattr(w, 'h') else ''}]" for w in v["win"] if hasattr(w, "r"))
            for n, v in sorted(bl["r"].items()) if any(hasattr(w, "r") for w in v["win"])]
    if body:   # master task 3: D334
        log(f"{name}: body windows {'; '.join(body)}")
    seq_s = {n: source_mats(slot_frames(n, s), scale) for n, s in picked.items()}
    # task 10 fix 1: a fighter held by a boss while in this form plays the capture motions on the form's own models (bosscap.for_body)
    caps = {**(getattr(args, "boss_caps", None) or {}), **(getattr(args, "leaps", None) or {})}
    bosscap.add(seq_s, bosscap.for_body(caps, ref_k, f.get("chains", ("r", "l")), spare), lambda fr: source_mats(fr, scale))
    if caps:
        log(f"{name}: capture sequences {sorted(caps)}")
    blades = form_blades(args, name, base, parents, ref_k, seq_s, sets)
    jobs = [prepare_models(args, name, mdl, sk, parents, ref_k, seq_s)] + blades
    jobs[0]["ref_k"] = ref_k   # the Roxas skin takes this pose too
    for j in jobs:   # compile_jobs: an optional form's failure takes only its own jobs
        j["form"] = name
    row = forms.form_row(skrm, picked)
    return jobs, row, picked, [b["set"] for b in blades[-1]["blades"]] if "l" in kbshared.BODIES[name] else []


def compile_blades(job, built, vtf1, studiomdl1, check, bad):
    """the pictures + studiomdl of a prepare_blades job into <built>: a texture, blade or animation model that fails takes only the blades
    that need it with it (one WARNING each); a job's required model stops the convert -> the models made. bad = {texture stem:
    error}, kept over the jobs of one convert (a form's blades use the base blades' textures)"""
    own_tex, required = bool(job["tex"]), job.get("required", ())
    for stem in job["tex"]:
        try:
            vtf1(stem)
        except (Exception, SystemExit) as e:
            bad[stem] = e
    noanim = {}
    made = []

    def one(row):
        studiomdl1(row["qc"])
        check(built, row["model"], row["names"])
        made.append(row["model"])

    for a in job["anims"]:
        try:
            one(a)
        except (Exception, SystemExit) as e:
            if a["model"] in required:
                raise
            drop_model(built, a["model"])
            noanim[f"kh2sora/{a['model']}.mdl"] = e
    for b in job["blades"]:
        try:
            e = next((bad[t] for t in b["tex"] if t in bad), None) or noanim.get(b["anim"])
            if e:
                raise SystemExit(str(e))
            one(b)
        except (Exception, SystemExit) as e:
            if b["model"] in required:
                raise
            drop_model(built, b["model"])
            blade_out(b["model"], b["set"], e)
            if own_tex:   # no model, so no textures (clear_old) and no form's copy of it either
                bad.update({t: e for t in b["tex"]})
    return made


def compile_jobs(args, jobs, names=(), failed=None, only_bosses=False):
    """the pictures + studiomdl for every job (prepare_models / prepare_blades) and the bone count check -> (model files moved, models
    dir). A failure stops the convert, but in a prepare_blades job (not strict) only its Keyblade is left out, and a failure of an
    optional form's job (forms.FORMS optional; failed = {form: error}, filled here) leaves out that whole form. Nothing of the
    addon changes before every run is done: textures wait in <work>/vtf, models in the game copy; then clear_old (names = the
    forms of this convert) and the moves"""
    matdir = os.path.join(args.out, "materials", "models", "kh2sora")
    src = os.path.join(args.work, "materialsrc", "models", "kh2sora")
    bindir = args.bin or os.path.join(os.path.dirname(os.path.abspath(args.game)), "bin", "win64")
    stage = os.path.join(args.work, "vtf")
    shutil.rmtree(stage, ignore_errors=True)
    os.makedirs(stage)
    soft = [j for j in jobs if "blades" in j and not j["strict"]]
    hard = [j for j in jobs if j not in soft]
    failed = {} if failed is None else failed

    def each(todo, which):
        """todo(job) for every job of a form that has not failed; an optional form's failure drops that form only"""
        for j in which:
            if j.get("form") in failed:
                continue
            try:
                todo(j)
            except (Exception, SystemExit) as e:
                if j.get("form") not in ("roxas", "board") and not str(j.get("form") or "").startswith(("boss_", costumes.PREFIX)) \
                        and not forms.FORMS.get(j.get("form"), {}).get("optional"):
                    raise
                failed[j["form"]] = e

    def vtf1(stem):
        if os.path.isfile(os.path.join(src, f"{stem}.vtf")):   # (write_texture has made it)
            shutil.copyfile(os.path.join(src, f"{stem}.vtf"), os.path.join(stage, f"{stem}.vtf"))
            return
        try:
            plainvtf.make(os.path.join(src, f"{stem}.txt"), stage)
        except (OSError, ValueError) as e:
            raise SystemExit(f"convert: no {stem}.vtf: {e}")

    def studiomdl1(qcp):
        run([studiomdl, "-game", args.game, qcp], cwd=args.work)

    def check(root, mname, bones):
        mp = os.path.join(root, *f"{mname}.mdl".split("/"))
        if not os.path.isfile(mp):
            raise SystemExit(f"convert: studiomdl made no {mname}.mdl")
        h = mdl_header(mp)
        log(f"{mname}.mdl: {h['numbones']} bones, hull min {h['hull_min']} max {h['hull_max']}")
        n_smd = len(bones) + (len(BODY_EXTRA_BONES) if mname == BODY_MODEL else 0)
        if h["numbones"] != n_smd:
            raise SystemExit(f"convert: {mname}.mdl has {h['numbones']} bones, the SMD {n_smd} (studiomdl dropped some)")

    each(lambda j: [vtf1(stem) for stem in j["tex"]], hard)
    each(lambda j: [shutil.copyfile(p, os.path.join(stage, f"{stem}.vtf")) for stem, p in j.get("made", {}).items()], hard)
    studiomdl = os.path.join(bindir, "studiomdl.exe")
    built = os.path.join(args.game, "models", "kh2sora")
    dest = os.path.join(args.out, "models", "kh2sora")
    os.makedirs(dest, exist_ok=True)
    claim_built(built)
    made_models = not os.path.isdir(os.path.dirname(built))
    os.makedirs(built)
    with open(os.path.join(built, BUILT_MARK), "w", encoding="ascii") as f:
        f.write("Made by GMODHearts for a moment; GMODHearts removes this folder itself.\n")
    n = 0
    try:   # studiomdl can only write into <game>/models: never leave a (partial) models/kh2sora in the copy
        each(lambda j: [studiomdl1(qcp) for qcp in j["qcs"]], hard)
        bad = {}
        each(lambda j: compile_blades(j, built, vtf1, studiomdl1, check, bad), soft)
        # the Sora / form models too, before an old file goes
        each(lambda j: [check(built, mname, bones) for mname, bones in j["models"]], hard)
        for n_ in failed:   # nothing of a failed form is moved
            drop_form_models(built, n_)
        tex = {t for j in jobs if j.get("form") not in failed for t in [*j["tex"], *j.get("made", ())]} - set(bad)
        if not only_bosses:   # --boss-only: nothing but the boss files changes
            clear_old(args.out, tex, names)
            drop_form_models(dest, "roxas")   # all of an earlier convert's: a form left out now must not keep his old model
        for f in {j["form"] for j in jobs if str(j.get("form") or "").startswith(costumes.PREFIX)}:
            drop_form_models(dest, f)   # before the new pictures come: never an old model with them
            costumes.remove_materials(args.out, f[len(costumes.PREFIX):], tex)
        os.makedirs(matdir, exist_ok=True)
        for t in sorted(tex):
            os.replace(os.path.join(stage, f"{t}.vtf"), os.path.join(matdir, f"{t}.vtf"))
        for d, _, files in os.walk(built):   # models/kh2sora/kb/ too (keyblades task 2)
            if os.path.basename(os.path.dirname(d)) == "costume":   # the game asks for their .mdl alone: those last
                files.sort(key=lambda n: n.endswith(".mdl"))
            to = os.path.normpath(os.path.join(dest, os.path.relpath(d, built)))
            os.makedirs(to, exist_ok=True)
            for fn in files:
                if fn == BUILT_MARK:
                    continue
                shutil.move(os.path.join(d, fn), os.path.join(to, fn))
                n += 1
    finally:
        if os.path.isdir(built):
            remove_built(built)   # ours: claim_built made sure that it was not there before
        if made_models and os.path.isdir(os.path.dirname(built)) and not os.listdir(os.path.dirname(built)):
            os.rmdir(os.path.dirname(built))
    return n, dest


SENT_MAX = 60000             # bytes, LZMA: GMod sends a client no Lua file over 64 KB compressed (public wiki, not measured); some room left
NOT_SENT = ("fx.lua", "boss_")   # name starts; each client reads its own build's (autorun/kh2sora_init.lua, cl_boss.lua)


def gen_sizes(gen, log=log):
    """the gen tables a client would not get from the server (kh2sora_feature_ownbuild 0): [(file, compressed bytes)], one WARNING each"""
    out = []
    for fn in sorted(os.listdir(gen)):
        if not fn.endswith(".lua") or fn.startswith(NOT_SENT) or not os.path.isfile(os.path.join(gen, fn)):
            continue
        with open(os.path.join(gen, fn), "rb") as f:
            n = len(lzma.compress(f.read(), format=lzma.FORMAT_ALONE))
        if n > SENT_MAX:
            out.append((fn, n))
            log(f"WARNING {fn}: {n} bytes compressed, over {SENT_MAX}: GMod may not send it to clients")
    return out


def drop_form_models(root, name):
    """remove a form's models from <root> (.../models/kh2sora): <form>_*, kb/*_<form>_<hand>.*; "roxas" = the skin's folder;
    "boss_<name>" = that boss's models (remove_boss_models); "costume_<key>" = that costume's"""
    if name.startswith("boss_"):
        remove_boss_models(root, name[5:])
        return
    if name.startswith(costumes.PREFIX):
        costumes.remove_models(root, name[len(costumes.PREFIX):])
        return
    if name == "roxas":
        shutil.rmtree(os.path.join(root, name), ignore_errors=True)
        return
    if name == "board":
        drop_model(root, "board")
        return
    for d, hit in ((root, lambda fn: fn.startswith(f"{name}_")), (os.path.join(root, "kb"), lambda fn: f"_{name}_" in fn)):
        for fn in os.listdir(d) if os.path.isdir(d) else ():
            if hit(fn) and os.path.isfile(os.path.join(d, fn)):
                os.remove(os.path.join(d, fn))


def drop_form(args, name, e):
    """wisdom task 3: an optional form failed: one WARNING, none of its files in the addon"""
    log(f"WARNING {name}: {e}: this convert has no {name} form")
    remove_form_outputs(args.out, [name])


def try_form(args, name, sk, gen, all_slots, base, sets):
    """build_form; None when an optional form (forms.FORMS optional) failed"""
    try:
        return build_form(args, name, sk, gen, all_slots, base, sets)
    except (Exception, SystemExit) as e:
        if not forms.FORMS[name].get("optional"):
            raise
        drop_form(args, name, e)
        return None


def build_bosses_only(args):
    """--boss-only (plan 3 Task 2): the bosses' models and gen tables into --out, nothing else (Sora's files untouched)"""
    jobs, sps = prepare_bosses(args)
    write_bosses(args, sps)
    if args.no_compile or not jobs:
        return 0
    failed = {}
    n, dest = compile_jobs(args, jobs, failed=failed, only_bosses=True)
    for b, e in failed.items():
        log(f"WARNING boss {b[5:]}: model: {e or 'failed'}: this convert has no {b[5:]} model")
        remove_boss_models(dest, b[5:])
    log(f"moved {n} files -> {dest}")
    return 1 if failed else 0


def build(args):
    if getattr(args, "boss_only", False):
        return build_bosses_only(args)
    bake = args.bake
    sk = skel.read(os.path.join(bake, "skel.txt"))
    small, hd = skrg.read(os.path.join(bake, "out", "sora_model.bin")), hdtex.source(bake)
    mdl = hdtex.blades(hdtex.swap(small, "sora", hd, log), hd, log)   # the PC version's sharper pictures, where there are any
    log(f"sharp pictures: {'of the PC version' if hd else 'none (a disc has none)'}")
    pose = skrp.Pose(os.path.join(bake, "out", "sora_pose.bin"))
    all_slots = load_slots()
    # drive task 2: slots.json also names the form motions; a base slot P_EX100.mset lacks (`entry` 215) is left out
    slots, missing = forms.split_present(all_slots, set(pose.dir))
    if missing:
        log(f"base: no slot for {[f'{n} ({all_slots[n]})' for n in missing]} in sora_pose.bin: left out of the sora_* models")
    if len(sk.parents) != N_BODY or mdl.n_bones != pose.n_bones or mdl.n_bones < N_BODY + 12:
        raise SystemExit(f"convert: unexpected bake: skel {len(sk.parents)} bones, model {mdl.n_bones}, pose {pose.n_bones}")
    scale = args.scale
    parents = list(sk.parents) + keyblade_parents(bake, mdl.n_bones - N_BODY)
    ref_k = pose.slot(REF_SLOT)[REF_FRAME]
    kh2_file = None
    skkm_path = args.kh2mot or os.path.join(bake, "out", "sora_kh2mot.skkm")
    if os.path.isfile(skkm_path):
        kh2_file = kh2mot.parse(skkm_path)
        if kh2_file[0] != N_BODY:
            raise SystemExit(f"convert: {skkm_path}: {kh2_file[0]} bones, expected {N_BODY}")
    else:
        log(f"WARNING: no {skkm_path}: the constraint-switching motions (" + ", ".join(
            n for n, s in slots.items() if s in kh2mot.SWITCH_SLOTS) + ") keep the plain bake's arms (KH2's constraint "
            "poses not applied; Convert-Sora makes the file with the kit's kh2mot tool)")
    cache = {}

    def slot_frames(name, s):
        """the bake's frames of a slot; a slot in the skkm (= its ConstraintActivations switch a constraint) gets KH2's
        own pose grafted in (builder/gmod/kh2mot.py apply; guard plan task 2 / 2c)"""
        if name not in cache:
            fr = pose.slot(s)
            if kh2_file is not None:
                if s in kh2mot.SWITCH_SLOTS and s not in kh2_file[1]:
                    raise SystemExit(f"convert: {skkm_path}: no slot {s} ({name}), a constraint-switching motion")
                try:
                    fr, info = kh2mot.apply(fr, kh2_file, s, parents)
                except ValueError as e:
                    raise SystemExit(f"convert: {skkm_path}: {name}: {e}")
                if info is not None:
                    log(f"{name} (slot {s}): {kh2mot.told(info)}")
            cache[name] = fr
        return cache[name]

    seq_s = {name: source_mats(slot_frames(name, s), scale) for name, s in slots.items()}
    # plan 4 Task 7: a boss's capture motions (Roxas' clash / take-back, DATA B_EX390.mset 252..256) on Sora's skeleton, after
    # his own sequences (builder/gmod/bosscap.py; none = one WARNING line, Sora's models as before)
    args.boss_caps = bosscap.sequences(bake, pose.n_bones, log=log, bosses=BOSSES)   # task 10 fix 1: build_form adds them too
    bosscap.add(seq_s, args.boss_caps, lambda fr: source_mats(fr, scale))
    bosscap.add(seq_s, floating.sequences(bake, pose.n_bones, log=log), lambda fr: source_mats(fr, scale))   # D-BOSS-89: how he floats when he died
    args.leaps = leap.sequences(bake, pose.n_bones, log=log)   # D-TOWN-22: onto the tram (build_form adds them too)
    bosscap.add(seq_s, args.leaps, lambda fr: source_mats(fr, scale))
    args.board = board.sequences(bake, pose.n_bones, log=log)   # KH2's skateboard: his body alone, no Keyblade and no form
    gest, gest_table = gestures.load(bake, pose.n_bones, log=log)   # the gestures, the same

    if args.kb_spike:   # keyblades task 2: the two ways to share the Keyblade animation, into <dir> only, then stop
        args.out = args.kb_spike
        plans = [kbshared.mesh_plan(st, form) for form in kbshared.FORM_KINDS for st in ("00", "m0")]
        compile_jobs(args, [prepare_blades(args, mdl, parents, ref_k, seq_s, [kbshared.anim_plan("sora", "r")], plans, strict=True)])
        return 0

    # dropped scale: which skinned bones carry scale in these sequences, given back per frame (D-T7-1)
    counts = np.bincount(mdl.infl["b"], minlength=mdl.n_bones)
    keys = scale_keys(slot_frames, slots, counts, ref_k, "sora")
    keys.update(scale_keys(lambda n, _s: args.board[n], dict.fromkeys(args.board), counts, ref_k, "board"))
    keys.update(scale_keys(lambda n, _s: gest[n], dict.fromkeys(gest), counts, ref_k, "gestures"))
    gen = os.path.join(args.out, "lua", "kh2sora", "gen")
    os.makedirs(gen, exist_ok=True)
    with open(os.path.join(gen, "scalekeys.lua"), "w", encoding="ascii", newline="\n") as f:
        f.write(scalekeys.lua_text(keys))
    rm = rootmotion.build(os.path.join(bake, "out", "sora_motion.bin"), slots)
    rootmotion.write_lua(rm, os.path.join(gen, "rootmotion.lua"))
    log(f"root motion: {sorted(rm)} -> {gen}\\rootmotion.lua")
    args.hit_lines = {}   # hand key -> motion -> gfr -> segment (build_blade, form_blade): gen/hitlines.lua
    cb = combatdata.build_combat(bake, slots)
    combatdata.write_lua(cb, os.path.join(gen, "combat.lua"),
                         "ptya[idx 0-based, table order]; atkp[id] (SubId 0, subs = every SubId); motion[name] ranges (GFR, inclusive). Ref 28.4 / 28.5 / 29")
    bl = combatdata.build_blade(bake, slots, poses=lambda n, s: (pose.slot(s), slot_frames(n, s)) if kh2_file and s in kh2_file[1] else None, log=log,
                                lines=args.hit_lines.setdefault("sora", {}), mset="W_EX010")
    db = combatdata.drivein_blade(bake, slot_frames("drivein", slots["drivein"])) if "drivein" in slots else None
    if db:   # formroot: read only with kh2sora_feature_formroot 1
        bl["drivein"] = db
        log(f"drive-in: hit {list(db['win'][0])} r {db['win'][0].r}, parry r {db['parry']}")
    combatdata.write_lua(bl, os.path.join(gen, "blade.lua"),
                         "name -> win {start, stop, atkp, group, power}, seg[gfr] = {grip xyz, tip xyz} KH cm (Sora frame +x left, +y up, +z forward)")
    log(f"combat: {len(cb['ptya'])} ptya, {len(cb['atkp'])} atkp, {len(cb['motion'])} motions -> {gen}\\combat.lua; "
        f"blade {sorted(bl)} -> {gen}\\blade.lua")
    gestures.write(gest_table, gen, log=log)
    magicdata.write(bake, gen, log=log)   # magic task 4: gen/magic.lua (no magi.json in the bake: none)
    bv = combatdata.write_bodyvol(bake, gen, pose=pose, frames=slot_frames)   # ground abilities stage B (core/bodyvol.lua)
    log(f"body volumes: {sorted(bv['motion'])} groups {sorted(bv['shape'])} "
        f"tracks {[f'{n}:{r}:{len(p)}' for n, t in sorted(bv.get('track', {}).items()) for r, p in t.items()]} -> {gen}\\bodyvol.lua" if bv else
        "body volumes: none (a bake made before step gmod_bodyvol)")
    # aircombo2 task 3: the existing motions the generic range 3 / air trigger 16 / repeat-hit rules change (each one is a
    # our notes row; no line = nothing existing changes)
    gr = combatdata.generic_report(cb, bl, new=combatdata.NEW_MOTIONS + combatdata.DRIVE_MOTIONS + combatdata.ABIL_A_MOTIONS
                                   + combatdata.ABIL_B_MOTIONS + combatdata.ABIL_C_MOTIONS + combatdata.TRINITY_MOTIONS)
    for ln in gr:
        log(f"generic {ln}")
    log(f"generic: {len(gr)} existing motion change(s)")
    log(f"scale keys: {sorted({b for k in keys.values() for b in k})} -> {gen}\\scalekeys.lua")
    write_fx(args)
    write_prizes(args)
    write_hud(args)
    write_music(args)
    write_arena(args)
    write_town(args)
    wallfx.write(args.bake, args.out, log=log)   # Data Axel's wall of fire (after write_fx, which empties its folders); a failure is one line
    write_soralevel(args)
    boss_jobs, boss_sp = prepare_bosses(args)   # plan 3 Task 2: models + scaleparts, before the gen table that carries them
    write_bosses(args, boss_sp)

    alone = {**args.board, **{n: gestures.halved(fr) for n, fr in gest.items()}}
    jobs = [prepare_models(args, "sora", mdl, sk, parents, ref_k, seq_s, kbs=[BASE_KB], extra={n: source_mats(fr, scale) for n, fr in alone.items()})]   # extra=args.board
    # keyblades task 4: every Keyblade as a mesh on one animation model (keyblade_kingdomkey stays: kh2sora_feature_keyblades 0)
    anims, meshes = kbshared.base_plans()
    jobs.append(prepare_blades(args, mdl, parents, ref_k, seq_s, anims, meshes))

    # drive task 2: the Drive forms in the bake (out/forms, Build-KH2 step form_<name>)
    names = forms.available(bake)
    form_slots = {}
    if names:
        rows, left = {}, []
        absent = [n for n in forms.FORMS if n not in names]
        if absent:   # (wisdom task 3) none of an earlier convert's files for a form this bake has not
            remove_form_outputs(args.out, absent)
        for name in names:
            made = try_form(args, name, sk, gen, all_slots, mdl, [b["set"] for b in jobs[1]["blades"]])
            if made is None:
                continue
            fjobs, rows[name], form_slots[name], lsets = made
            jobs += fjobs
            left += [st for st in lsets if st != "00" and st not in left]
            log(f"forms: {name} seq {len(rows[name]['seq'])}, hjump slot {rows[name].get('hjump')}")
        # drive task 3: the left-hand Keyblades built, KB table order (gen/forms.lua keyblades; the menu / ConVar pick from it)
        rows["keyblades"] = forms.keyblade_rows(left)
        forms.write_lua(rows, os.path.join(gen, "forms.lua"))
        log(f"forms: {names}, keyblades {[r['set'] for r in rows['keyblades']]} -> {gen}\\forms.lua")
    else:
        log("forms: none in the bake")
        remove_form_outputs(args.out)
    bodies = {"sora": ref_k, **{j["form"]: j["ref_k"] for j in jobs if "ref_k" in j}}
    jobs += try_roxas(args, bodies, gen)
    jobs += [j for j in (board.try_prepare(args, log),) if j]
    worn = costumes.try_all(args, sk, bodies, gen)
    jobs += worn + costumes.try_blades(args, small, gen, worn)
    write_grey(args, [j["form"][len(costumes.PREFIX):] for j in worn])
    write_face(args, {j["form"][len(costumes.PREFIX):]: j["skin"] for j in worn})
    jobs += boss_jobs
    hl = combatdata.write_hitlines({k: v for k, v in args.hit_lines.items() if k == "sora" or k.rsplit("_", 1)[0] in form_slots}, gen)
    log("hit lines: " + ("; ".join(f"{k} " + " ".join(f"{n}:{len(g)}" for n, g in sorted(v.items())) for k, v in sorted(hl.items())) or "none"))
    write_kbreach(args, [st for st, _, _ in forms.KEYBLADES], gen)   # every blade, with or without a form (keyblades task 3)
    kb_rows = write_keyblades(args, gen)
    files = write_sounds(bake, slots, gen, args.out, args.ps2_sfx_stereo, forms_slots=form_slots, worn=[j["form"][len(costumes.PREFIX):] for j in worn])
    kbsounds.build(args, kb_rows, gen, log, [files])   # after write_sounds: it empties sound/kh2sora
    gen_sizes(gen)
    if args.no_compile:
        return 0

    stale = os.path.join(args.out, "models", "kh2sora", f"{PHYS_MODEL}.phy")
    if not args.phys and os.path.isfile(stale):   # an earlier --phys build's .phy: its checksum no longer matches
        os.remove(stale)
        log(f"removed {stale} (built with --no-phys)")
    failed = {}
    n, dest = compile_jobs(args, jobs, names, failed)
    if failed:
        if "roxas" in failed:
            drop_roxas(args, failed.pop("roxas"))
        if "board" in failed:
            board.drop(args, failed.pop("board"), log)
        for b in [b for b in failed if b.startswith("boss_")]:
            log(f"WARNING boss {b[5:]}: model: {failed.pop(b) or 'failed'}: this convert has no {b[5:]} model")
            remove_boss_models(dest, b[5:])
        for f in [f for f in failed if f.startswith(costumes.PREFIX)]:
            costumes.drop(args, f[len(costumes.PREFIX):], failed.pop(f), gen)
        for name, e in failed.items():
            drop_form(args, name, e)
            rows.pop(name, None)
        if failed:
            forms.write_lua(rows, os.path.join(gen, "forms.lua"))
    if args.phys:
        with open(os.path.join(args.work, "logs", f"{PHYS_MODEL}.studiomdl.log"), encoding="utf-8") as f:
            check_phys_log(f.read())
        phy = os.path.join(dest, f"{PHYS_MODEL}.phy")
        if not os.path.isfile(phy):
            raise SystemExit(f"convert: studiomdl made no {PHYS_MODEL}.phy")
        sc = phy_solid_count(phy)
        log(f"{PHYS_MODEL}.phy: {sc} solids")
        if sc != len(phys.PHYS_BONES):
            raise SystemExit(f"convert: {PHYS_MODEL}.phy has {sc} solids, expected {len(phys.PHYS_BONES)}")
    log(f"moved {n} files -> {dest}")
    return 0


def vertex_normals(pos, idx):
    """per-vertex normal (indexed like pos) from the triangles idx, area-weighted, welded by position (KH2 meshes
    carry none)"""
    key = np.round(pos, 3)
    _, inv = np.unique(key, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    acc = np.zeros((inv.max() + 1, 3))
    a, b, c = pos[idx[:, 0]], pos[idx[:, 1]], pos[idx[:, 2]]
    fn = np.cross(b - a, c - a)
    for k in range(3):
        np.add.at(acc, inv[idx[:, k]], fn)
    n = acc[inv]
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    return n / np.where(ln > 0, ln, 1)


def mdl_header(path):
    """studiohdr_t fields we check: numbones, hull (Source units)"""
    import struct
    with open(path, "rb") as f:
        b = f.read(164)
    if b[:4] != b"IDST":
        raise SystemExit(f"convert: {path} is not an MDL")
    r = lambda o: tuple(round(x, 2) for x in struct.unpack_from("<3f", b, o))   # noqa: E731
    return {"numbones": struct.unpack_from("<i", b, 156)[0], "hull_min": r(104), "hull_max": r(116)}


def run(cmd, cwd):
    log("run " + " ".join(f'"{c}"' if " " in c else c for c in cmd))
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, errors="replace")
    out = (r.stdout or "") + (r.stderr or "")
    logdir = os.path.join(cwd, "logs")
    os.makedirs(logdir, exist_ok=True)
    lname = os.path.splitext(os.path.basename(cmd[-1]))[0] + "." + os.path.splitext(os.path.basename(cmd[0]))[0] + ".log"
    with open(os.path.join(logdir, lname), "w", encoding="utf-8") as f:
        f.write(out)
    warn = [ln for ln in out.splitlines() if "warning" in ln.lower() or "error" in ln.lower()]
    for ln in warn[:20]:
        print("  ! " + ln)
    tail = out.strip().splitlines()[-4:]
    for ln in tail:
        print("  | " + ln)
    if r.returncode != 0 or "ERROR" in out:
        raise SystemExit(f"convert: {os.path.basename(cmd[0])} failed (exit {r.returncode})")


def arg_parser():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--bake", required=True, help="Build-KH2 output folder (skel.txt, out/sora_*.bin)")
    ap.add_argument("--game", required=True, help="a game COPY's garrysmod folder (studiomdl -game)")
    ap.add_argument("--out", required=True, help="addon folder: models/ and materials/ go here")
    ap.add_argument("--work", default="", help="SMD/QC/TGA folder (default <bake>/../gmod)")
    ap.add_argument("--bin", default="", help="folder of studiomdl.exe (default <game>/../bin/win64)")
    ap.add_argument("--kh2", default="", help="the KH2 extract (default <bake>.work/kh2): W_EX010.a.us for the fx step")
    ap.add_argument("--kh2mot", default="", help="sora_kh2mot.skkm (kit tool kh2mot on P_EX100; default <bake>/out/sora_kh2mot.skkm)")
    ap.add_argument("--scale", type=float, default=KH_CM_TO_UNITS, help="GMod units per KH cm")
    ap.add_argument("--no-kb-sounds", action="store_true", help="leave out each Keyblade's own sounds (about 20 MB): the Kingdom Key's play")
    ap.add_argument("--kb-spike", default="", help="keyblades task 2: build only the shared Keyblade animation model + two test "
                    "blades in both forms into this folder")
    ap.add_argument("--no-compile", action="store_true", help="write SMD/QC/VMT only")
    ap.add_argument("--boss-only", action="store_true", help="plan 3: only the bosses (models/kh2sora/boss, gen/boss_<name>.lua)")
    ap.add_argument("--ps2-sfx-stereo", action="store_true",
                    help="keep PS2 sound effects stereo (their file path gets the `)` prefix); default mono")
    ph = ap.add_mutually_exclusive_group()
    ph.add_argument("--phys", dest="phys", action="store_true", default=True,
                    help="ragdoll collision model for sora_body (sora_body_phys.smd + $collisionjoints -> .phy); "
                         "the default since s6")
    ph.add_argument("--no-phys", dest="phys", action="store_false",
                    help="no .phy: the death ragdoll cannot simulate (the pre-s6 build)")
    return ap


def main(argv=None):
    args = arg_parser().parse_args(argv)
    if not args.work:
        args.work = os.path.join(os.path.dirname(os.path.abspath(args.bake)), "gmod")
    for p in (args.game, args.out, args.kb_spike or args.out):
        if devpaths.in_real_gmod(p):
            raise SystemExit(f"convert: {p} is in the real GMod install (never write there)")
    return build(args)


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
