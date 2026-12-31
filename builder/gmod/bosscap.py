"""A boss's capture motions as sequences of Sora's own models (plan 4 Task 7; spec analysis behaviour.md (b) 3, D-BOSS-21).

KH2 puts the player into a motion of the boss's own file while the boss holds him (obj_motion_capture, the capture bit EXE
EXE): Roxas' file carries Sora's halves of the clash and the take-back, DATA B_EX390.mset entries 252..256 (AR10 /
AR11 / AR12 / AR22 / AR20, nested BARs). Build-KH2 step boss_<name> poses them on Sora's skeleton ->
out/boss/<name>/capture_pose.bin (an SKRP like sora_pose.bin, the capture slots only); here they become sequences
"<name>_cap<slot>" of every model made from Sora's seq_s (his body parts and the Keyblade animation models), after his own
ones (their order and frames stay). The server names the same sequence (core/bosscmd.lua BossCmd.hold_seq).

Optional: a bake without the boss or without the file (made before this task), a file posed on another skeleton or missing
a slot = one `WARNING boss <name>: ...` line and no capture sequence (the held fighter then keeps his idle pose; the lock
still holds him).

Task 10 fix 1: a fighter in a Drive form (or Anti) can be held too, so every form model gets the same sequences (for_body,
compile.build_form): the form bodies have Sora's 228 body bones (drive task 1 test_skeleton), so those take the capture
poses as they are; the right Keyblade chain takes the capture's own Keyblade bones (base Sora's 228..239, same 12 bones as a
form chain: kbshared.chain_view); a left chain, and Anti's spare chain, stays rigid on its hand as in the form's reference
pose (GUESS: KH2 has no capture in a form traced; the motion of B_EX390 is posed on the player's skeleton, which the forms
share). The Roxas skin's parts are mesh-only and play the body's sequences, so they need none of their own.

What a boss's script makes can hold Sora too (Saix's claymore: his halves lie in ITS motions): kin_<kin>_capture_pose.bin -> "<boss>_<kin>_cap<slot>", behind that boss's own.
"""
import json
import os

import numpy as np

from boss import roster   # (builder/ is on sys.path: this package is found there)

from . import forms, skrp

BOSSES = roster.BOSSES   # the bosses a bake can carry
POSE = "capture_pose.bin"


def seq_name(boss, slot):
    return f"{boss}_cap{int(slot)}"


def halves(js, name):
    """[(whose, {slot: row}, the pose file)] of a <name>.json: the boss's own captures, then those of what his script makes"""
    with open(js, encoding="utf-8") as f:
        t = json.load(f)
    return [(name, t.get("captures", {}), POSE)] + [(f"{name}_{k}", r.get("captures", {}), f"kin_{k}_{POSE}") for k, r in sorted(t.get("kin", {}).items())]


def sequences(bake, n_bones, log=print, bosses=BOSSES):
    """{sequence name: (poses, n_bones, 4, 4) column-form model matrices} of every boss's capture slots, sorted by boss / slot"""
    out = {}
    for name in bosses:
        d = os.path.join(bake, "out", "boss", name)
        js = os.path.join(d, f"{name}.json")
        for who, caps, pose in halves(js, name) if os.path.isfile(js) else [(name, None, POSE)]:
            _one(out, who, caps, os.path.join(d, pose), js, n_bones, who == name and (roster.is_mob(name) or not roster.BOSSES[name].holds), log)
    return out


def _one(out, name, caps, pp, js, n_bones, none, log):
    """one row of halves() into out; none = that he has no captures is no fault (the Shadow has no reaction command, Saix's are his claymore's)"""
    why, slots = None, sorted(int(s) for s in caps or ())
    if caps is None:
        why = f"no {js}"
    elif not slots:
        if none:
            return
        why = "no capture motion in his table"
    elif not os.path.isfile(pp):
        why = f"no {pp} (a bake from before plan 4 Task 7: run Build-KH2 again)"
    if why is None:
        pose = skrp.Pose(pp)
        lack = [s for s in slots if s not in pose.dir]
        if pose.n_bones != n_bones:
            why = f"{pp} has {pose.n_bones} bones, Sora's pose {n_bones}"
        elif lack:
            why = f"{pp} lacks slot(s) {lack}"
    if why:
        log(f"WARNING boss {name}: {why}: Sora's models get no capture sequence (a held fighter keeps his own pose)")
        return
    for s in slots:
        out[seq_name(name, s)] = pose.slot(s)
    log(f"boss {name}: capture sequences " + ", ".join(f"{seq_name(name, s)} ({pose.dir[s][0]} poses)" for s in slots))


def add(seq_s, caps, to_source):
    """append caps ({name: KH2 model matrices}) to seq_s ({name: Source matrices}) through to_source; a name already there
    stops the convert (it would replace one of Sora's own)"""
    for n, fr in caps.items():
        if n in seq_s:
            raise SystemExit(f"convert: capture sequence {n} has the name of one of Sora's own")
        seq_s[n] = to_source(fr)
    return seq_s


def for_body(caps, ref_k, hands, spare, n_body=228, chain_len=forms.CHAIN_LEN, chains=forms.CHAINS):
    """caps ({name: (poses, base bones, 4, 4)} KH2 model matrices of base Sora, Keyblade chain at n_body) -> the same on a form
    body whose bones are n_body body bones + one chain per hand in `hands` (FORMS chains order) + `spare` chains on the right
    hand; ref_k = the form's reference pose (its bone count). Body = the capture; the first right chain = the capture's
    Keyblade bones; any other chain = rigid on its root as in ref_k (GUESS)"""
    out = {}
    roots = [(h, chains[h]["root"]) for h in hands] + [(None, chains["r"]["root"])] * spare
    for name, fr in caps.items():
        n = len(fr)
        ms = np.empty((n, n_body + len(roots) * chain_len, 4, 4))
        ms[:, :n_body] = fr[:, :n_body]
        took = False
        for i, (h, root) in enumerate(roots):
            a = n_body + i * chain_len
            if h == "r" and not took and fr.shape[1] >= n_body + chain_len:
                ms[:, a:a + chain_len] = fr[:, n_body:n_body + chain_len]
                took = True
            else:
                rel = np.linalg.inv(ref_k[root]) @ ref_k[a:a + chain_len]   # (chain_len, 4, 4) chain relative to its hand
                ms[:, a:a + chain_len] = fr[:, root][:, None] @ rel[None]
        out[name] = ms
    return out
