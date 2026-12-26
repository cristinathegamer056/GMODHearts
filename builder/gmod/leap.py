"""KH2's two motions with which Sora gets onto the tram of Tram Common, as sequences of his own models (addon core/leap.lua, modes leap / leapon; D-TOWN-22).

DATA obj/F_TT000.mset (kh2_first; PC and PS2 disc the same bytes): slot 252 "AX70" (the reaction "Jump") and 253 "AX71" ("Jump on"), nested BARs with a motion
for each skeleton: "0010" = Sora's 228 bones (every Drive Form has them too: 00objentry, the same number for all of his bodies), "0140" = Roxas'. AX70 has a half
for the Keyblade too ("0011"), AX71 has none: there it keeps its idle grip. Build-KH2 step `leap` (builder/sorabuild/steps/bakes.py) poses them ->
out/leap_pose.bin, an SKRP like sora_pose.bin with these two slots.

Optional: a bake without the file (Tram Common is not open: then nothing is said), posed on another skeleton or without a slot (one WARNING) = no sequences; Sora then does the same in the
motion of his jump (core/animpick.lua FALLBACK). The Roxas skin plays Sora's; of his own (leap_roxas_pose.bin) only his hair and clothes are taken (roxas_poses).
"""
import os
import struct

from . import skrp

POSE, ROXAS_POSE, SLOTS = "leap_pose.bin", "leap_roxas_pose.bin", {"leap": 252, "leapon": 253}


def path(bake):
    return os.path.join(bake, "out", POSE)


def sequences(bake, n_bones, log=print):
    """{name: (poses, n_bones, 4, 4) column-form model matrices} | {}"""
    p, why = path(bake), None
    if not os.path.isfile(p):
        return {}
    try:
        pose = skrp.Pose(p)
        lack = sorted(set(SLOTS.values()) - set(pose.dir))
        if pose.n_bones != n_bones:
            why = f"{p} has {pose.n_bones} bones, Sora's pose {n_bones}"
        elif lack:
            why = f"{p} lacks slot(s) {lack}"
        else:
            out = {name: pose.slot(s) for name, s in SLOTS.items()}
    except (ValueError, struct.error, IndexError) as e:   # cut off or damaged: never the whole convert
        why = f"{p} cannot be read ({e}; run Build-KH2 again)"
    if why:
        log(f"WARNING leap: {why}: Sora gets onto the tram in the motion of his jump")
        return {}
    log("leap: sequences " + ", ".join(f"{n} ({len(fr)} poses)" for n, fr in out.items()))
    return out


def roxas_poses(bake, n_bones, log=print):
    """{name: (poses, his bones, 4, 4)} of Roxas' own motions for his hair and clothes (compile.roxas_moves) | {}: then they swing by physics there"""
    p = os.path.join(bake, "out", ROXAS_POSE)
    if not os.path.isfile(p):
        return {}
    try:
        pose = skrp.Pose(p)
        if pose.n_bones >= n_bones and set(SLOTS.values()) <= set(pose.dir):
            return {name: pose.slot(s) for name, s in SLOTS.items()}
        why = f"{pose.n_bones} bones, slots {sorted(pose.dir)}"
    except (ValueError, struct.error, IndexError) as e:
        why = str(e)
    log(f"WARNING roxas: {p} is not his motion onto the tram ({why}): his hair and clothes only swing there")
    return {}
