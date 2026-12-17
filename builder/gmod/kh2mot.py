"""KH2's own poses for motions whose ConstraintActivations switch a constraint (Guard 692, Reflect 168 ...).

The pose bake (sora_pose.bin) comes from OpenKH's Kh2AnimEmu, which ignores those switches (the left arm differs on GFR
4..59 of 692, GFR 32..55 of 168). kh2mot.exe (kit tool kh2mot, = tools/sorabuild/fxrec) runs the player's KH2 exe headless
and writes sora_kh2mot.skkm: body bone matrices per GFR for the 18 motions with switches. Port of Dusklight's
core/kh2mot.cpp parse + graft (READ-ONLY reference Dusklight Hearts core\\kh2mot.cpp): every body bone whose LOCAL
(parent-relative) transform differs from the bake's by more than EPS takes KH2's local, rebuilt from the parent down; bones
under a changed bone (the Keyblade) keep the bake's local; root and bones without a parent keep the bake's (root move is
stripped in the bake). SKKM v1: u32 'SKKM', i32 version 1, i32 nMotions, i32 nBones; per motion u16 slot, u16 nFrames,
i32 offset; at offset nFrames x nBones x 12 f32 (rows r0..r3 of each bone, as sora_pose.bin).
"""
import argparse
import os
import shutil
import struct
import subprocess
import sys

import numpy as np

from . import conposes, skrp

MAGIC = 0x4D4B4B53
EPS = 1e-3


def parse(path):
    """-> (n_bones, {slot: (nFrames, offset)}, bytes)"""
    with open(path, "rb") as f:
        b = f.read()
    magic, ver, n, nb = struct.unpack_from("<IiII", b, 0)
    if magic != MAGIC or ver != 1:
        raise ValueError(f"{path}: not an SKKM v1 file")
    mots = {}
    for i in range(n):
        slot, frames, off = struct.unpack_from("<HHI", b, 16 + 8 * i)
        if off + frames * nb * 48 > len(b):
            raise ValueError(f"{path}: motion {slot} past the end")
        mots[slot] = (frames, off)
    return nb, mots, b


def frames(skkm, slot):
    """(poses, bones, 4, 4) column-form model matrices of one slot"""
    nb, mots, b = skkm
    n, off = mots[slot]
    rows = np.frombuffer(b, "<f4", n * nb * 12, off).reshape(n, nb, 4, 3)
    return skrp.rows_to_col(rows)


def _local(m, p):
    """local = inv(p) @ m per frame (column form = KH2's m_row = local_row * p_row); ok = parent not singular"""
    det = np.linalg.det(p[:, :3, :3])
    ok = np.abs(det) > 1e-12
    safe = np.where(ok[:, None, None], p, np.eye(4))
    return np.linalg.solve(safe, m), ok


def graft(bake, kh2, parents, eps=EPS):
    """bake: (F, n, 4, 4) column-form frames; kh2: (F, nk, 4, 4), nk <= n; parents[b] in FK order (-1 = root).
    -> (out like bake, took = number of bones that took KH2's local, per frame (F,))"""
    out = bake.copy()
    F, n = bake.shape[:2]
    nk = kh2.shape[1]
    changed = np.zeros((F, n), bool)
    took = np.zeros(F, int)
    for b in range(n):
        p = parents[b]
        if p < 0 or p >= b:
            continue
        lb, okb = _local(bake[:, b], bake[:, p])
        use = np.zeros(F, bool)
        lk = None
        if b < nk:
            lk, okk = _local(kh2[:, b], kh2[:, p])
            d = np.abs(lk[:, :3, :] - lb[:, :3, :]).max(axis=(1, 2))
            use = okb & okk & (d > eps)
        under = changed[:, p] & okb & ~use
        if use.any():
            out[use, b] = out[use, p] @ lk[use]
            changed[use, b] = True
            took += use
        if under.any():
            out[under, b] = out[under, p] @ lb[under]
            changed[under, b] = True
    return out, took


# ---------------------------------------------------------------- every constraint-switching motion (guard plan task 2c)
# DATA: the 18 P_EX100 motions kh2mot.exe writes (its own rule, fxrec_mot.c needs_kh2: a switch turns a constraint away
# from its flag during 0 .. Frames); the other 71 are the same in KH2 and the emulator (<= 0.11 cm on our slots, measured
# with kh2mot.exe --all 2026-12-11). Same list as Dusklight builder/sorabuild/dusk/kh2mot_list.txt.
SWITCH_SLOTS = (30, 34, 58, 62, 168, 236, 244, 644, 656, 660, 668, 676, 684, 688, 692, 724, 768, 784)
# bones the travel is reported on (DATA skel.txt P_EX100, +x = left): left palm 85 / hand 86, right palm 177 / hand 178
# (the Keyblade hangs on 178), the Keyblade = bones 228.. of the model
HAND = {"palm_l": (85,), "hand_l": (86,), "palm_r": (177,), "hand_r": (178,), "keyblade": "kb"}
N_BODY = 228
MIN_CM = 1.0    # GUESS: a motion whose KH2 pose moves no bone this far (KH cm) keeps the bake (sampling noise is <= 0.11)
MOVED_CM = 0.1  # a frame counts as changed past this (KH cm) for the reported GFR range


# the Drive Forms' bodies with such motions of their own (DATA their msets; Anti Form has none) -> forms/<form>_kh2mot.skkm next to
# sora_kh2mot.skkm, made by the same tool (a disc build: conposes.py)
FORM_MODELS = {"valor": "P_EX100_BTLF", "wisdom": "P_EX100_MAGF", "limit": "P_EX100_KH1F", "master": "P_EX100_TRIF",
               "final": "P_EX100_ULTF"}


def form_file(base, form):
    return os.path.join(os.path.dirname(os.path.abspath(base)), "forms", f"{form}_kh2mot.skkm")


def told(info):
    """an apply() info as the text of a log line"""
    return (f"KH2's own pose {'grafted' if info['grafted'] else f'NOT grafted (under {MIN_CM:g} cm)'}, GFR {info['gfr']}, up to "
            f"{info['bones']} bones; travel KH cm: left palm {info['palm_l']:.1f}, left hand {info['hand_l']:.1f}, right palm "
            f"{info['palm_r']:.1f}, right hand {info['hand_r']:.1f}, Keyblade {info['keyblade']:.1f}, any bone {info['any']:.1f}")


def apply(bake, skkm, slot, parents, hand=None, min_cm=MIN_CM):
    """bake frames of one slot -> (frames, info). info None = the slot is not in the file (no constraint switches: the
    bake stays). Else the travel (max over frames, KH cm) of each `hand` bone group, 'any' (every bone), 'gfr' (first,
    last frame moved > MOVED_CM), 'bones' (most bones that took KH2's local in one frame), 'grafted' (any >= min_cm;
    False keeps the bake). ValueError when the slot's frame count differs from the bake's."""
    nb, mots, _ = skkm
    if slot not in mots:
        return bake, None
    if mots[slot][0] != bake.shape[0]:
        raise ValueError(f"slot {slot}: {mots[slot][0]} frames in the skkm, {bake.shape[0]} in the bake")
    out, took = graft(bake, frames(skkm, slot), parents)
    d = np.linalg.norm(out[:, :, :3, 3] - bake[:, :, :3, 3], axis=2)   # (F, bones)
    info = {}
    for k, bones in (HAND if hand is None else hand).items():
        idx = list(range(N_BODY, bake.shape[1])) if bones == "kb" else list(bones)
        info[k] = float(d[:, idx].max()) if idx else 0.0
    info["any"] = float(d.max())
    mv = np.nonzero(d.max(axis=1) > MOVED_CM)[0]
    info["gfr"] = (int(mv[0]), int(mv[-1])) if len(mv) else None
    info["bones"] = int(took.max())
    info["grafted"] = info["any"] >= min_cm
    return (out if info["grafted"] else bake), info


# ---------------------------------------------------------------- making the file (Convert-Sora)
def stale(out, inputs):
    """True when out is missing or older than one of the inputs"""
    if not os.path.isfile(out):
        return True
    t = os.path.getmtime(out)
    return any(os.path.getmtime(p) > t for p in inputs)


def _run(cmd):
    return subprocess.run(cmd).returncode


def make(tool, kh2exe, mdlx, mset, out, runner=None, slots=SWITCH_SLOTS):
    """kh2mot.exe (the kit's) on the player's KH2 exe + P_EX100 -> out, only when stale. The tool is copied to
    <out dir>/tool first and run from there (the kit stays read-only); written as out.tmp, checked (SKKM v1, 228 bones,
    every slot of `slots`), then moved in. -> "up to date" / "wrote"; RuntimeError on failure (out untouched)."""
    ins = [tool, kh2exe, mdlx, mset]
    if not stale(out, ins):
        return "up to date"
    tdir = os.path.join(os.path.dirname(os.path.abspath(out)), "tool")
    os.makedirs(tdir, exist_ok=True)
    exe = os.path.join(tdir, os.path.basename(tool))
    shutil.copy2(tool, exe)
    tmp = out + ".tmp"
    try:
        rc = (runner or _run)([exe, kh2exe, mdlx, mset, tmp])
        if rc != 0:
            raise RuntimeError(f"kh2mot.exe failed (exit {rc})")
        if not os.path.isfile(tmp):
            raise RuntimeError(f"kh2mot.exe wrote no {tmp}")
        try:
            nb, mots, _ = parse(tmp)
        except (ValueError, struct.error) as e:
            raise RuntimeError(f"kh2mot.exe output: {e}")
        if nb != N_BODY:
            raise RuntimeError(f"kh2mot.exe output: {nb} bones, expected {N_BODY}")
        miss = [s for s in slots if s not in mots]
        if miss:
            raise RuntimeError("kh2mot.exe output has no slot " + " ".join(map(str, miss)))
        os.replace(tmp, out)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    return "wrote"


def main(argv=None):
    ap = argparse.ArgumentParser(description="make sora_kh2mot.skkm with the kit's kh2mot.exe when it is stale")
    ap.add_argument("--tool", required=True, help="the kit's tools/kh2mot/kh2mot.exe (read-only: copied next to --out)")
    ap.add_argument("--kh2exe", required=True, help="KINGDOM HEARTS II FINAL MIX.exe (Steam or Epic)")
    ap.add_argument("--mdlx", required=True, help="P_EX100.mdlx of the KH2 extract")
    ap.add_argument("--mset", required=True, help="P_EX100.mset of the KH2 extract")
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    try:
        r = make(a.tool, a.kh2exe, a.mdlx, a.mset, a.out)
    except (RuntimeError, OSError) as e:
        print(f"kh2mot: FAILED: {e}")
        return 1
    print(f"kh2mot: {a.out} {r}")
    obj = os.path.dirname(os.path.abspath(a.mset))
    for form, model in FORM_MODELS.items():   # a form that fails keeps the plain bake's arms, the convert goes on
        src, out = os.path.join(obj, model), form_file(a.out, form)
        if not (os.path.isfile(src + ".mdlx") and os.path.isfile(src + ".mset")):
            continue
        os.makedirs(os.path.dirname(out), exist_ok=True)
        try:
            with open(src + ".mset", "rb") as f:
                slots = sorted(conposes.plan(f.read()))
            print(f"kh2mot: {out} {make(a.tool, a.kh2exe, src + '.mdlx', src + '.mset', out, slots=slots)}")
        except (RuntimeError, OSError, ValueError, struct.error) as e:
            print(f"kh2mot: WARNING {form}: {e}: plain arms in its constraint-switching motions")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
