"""KH2's poses of the motions that switch a constraint, from the player's PS2 disc alone (no PC exe).

The pose bake runs the disc game's own motion code (OpenKH's Kh2AnimEmu, inside sorabake), but that code is handed one fixed
list of constraints; the game itself looks up for every frame which are on, in the motion's switch list (ConstraintActivations:
Guard lets the left hand go of the Keyblade, the ledge hang, a330 ...). So: for every set of constraints a motion goes through, a copy of
the mset with only the constraints that are on is posed by sorabake, and each frame is taken from the run that has its set. Nothing is guessed:
switches DATA <model>.mset; the rule is KH2's (EXE: before the first switch the opposite of it, after that the last one passed).

Output: the same file kh2mot.exe makes on a PC (SKKM v1, builder/gmod/kh2mot.py), read by compile.py as <Bake>/out/sora_kh2mot.skkm.
The Drive Forms' files go next to it (kh2mot.FORM_MODELS): <dir of --out>/forms/<form>_kh2mot.skkm.
  python conposes.py --sorabake <sorabake.exe> --kh2 <extract> --out <file.skkm> [--dotnet <root>]
The motions of a boss's file (his own, and Sora's halves of his reaction commands) are not in kh2mot.exe's list. The boss step poses them
again the same way, on PC and disc builds alike, right in the pose bake (into; D-BOSS-48): sorabake's SORABAKE_* come from the environment
  python conposes.py --sorabake <sorabake.exe> --into <pose.bin> --mset <the mset it was posed from>
"""
import argparse
import os
import shutil
import struct
import subprocess
import sys
import tempfile

import numpy as np

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    from gmod import skrp
else:
    from . import skrp

MOTION = 9           # BAR entry type of a motion inside a slot
HEAD = 0x90          # a motion's data starts behind its 0x90 reserved bytes; every offset counts from there
MAGIC = 0x4D4B4B53


def _bar(b, at, size):
    """entries (type, offset in b, size) of the BAR at `at`"""
    if b[at:at + 4] != b"BAR\x01":
        return []
    n = struct.unpack_from("<I", b, at + 4)[0]
    out = []
    for i in range(n):
        if 0x20 + 0x10 * i > size:
            break
        typ, _dup, _name, off, sz = struct.unpack_from("<HH4sII", b, at + 0x10 + 0x10 * i)
        out.append((typ, at + off, sz if off + sz <= size else 0))
    return out


def active(switches, flag, t):
    """is the constraint on at GFR time t? switches = [(time, on)], flag = its own byte (used when it has no switches)"""
    if not switches:
        return bool(flag)
    if t < switches[0][0]:
        return not switches[0][1]
    now = switches[0][1]
    for at, on in switches:
        if at > t:
            break
        now = on
    return bool(now)


def motion(b, at):
    """one interpolated motion -> (start, frames, [(place of the flag byte in b, flag, switches)], its data in b), None for another kind"""
    d = at + HEAD
    if struct.unpack_from("<I", b, d)[0] != 0:        # Type 0 = interpolated (1 = raw: it has no constraints)
        return None
    con, n, act = struct.unpack_from("<3I", b, d + 0x50)
    fs, fe, fps = struct.unpack_from("<3f", b, d + 0x90)
    k = 60 / fps if fps > 0 else 2
    cons = []
    for i in range(n):
        c = d + con + 12 * i
        cnt, first = struct.unpack_from("<HH", b, c + 8)
        sw = [(t, on != 0) for t, on in (struct.unpack_from("<fi", b, d + act + 8 * (first + j)) for j in range(cnt))]
        cons.append((c + 1, b[c + 1], sw))
    return round(fs * k), round((fe - fs) * k), cons, d


def plan(b):
    """mset bytes -> {slot: (frames + 1, [flags of every constraint, per frame], (the motion's data, places))} of the motions that switch one"""
    out = {}
    for slot, (_t, at, size) in enumerate(_bar(b, 0, len(b))):
        for typ, m, sz in _bar(b, at, size) if size else ():
            if typ != MOTION or not sz:
                continue
            mo = motion(b, m)
            if mo:
                start, frames, cons, data = mo
                per = [tuple(int(active(sw, fl, start + f)) if sw else fl for _p, fl, sw in cons) for f in range(frames + 1)]
                own = tuple(fl for _p, fl, _s in cons)
                if any(p != own for p in per):
                    out[slot] = (frames + 1, per, (data, [p for p, _f, _s in cons]))
            break
    return out


def patched(b, jobs):
    """a copy of the mset in which the motions of `jobs` = {slot: (flags, places)} hold only the constraints that are on (the
    emulator lacks the game's routine for one that is off; a constraint that is off does nothing, so it may as well not be there)"""
    r = bytearray(b)
    for flags, (data, places) in jobs.values():
        on = [b[p - 1:p] + b"\1" + b[p + 1:p + 11] for p, f in zip(places, flags) if f]
        at = places[0] - 1
        r[at:at + 12 * len(on)] = b"".join(on)
        struct.pack_into("<I", r, data + 0x54, len(on))
    return bytes(r)


def poses(mset, pose, want=None):
    """mset bytes, pose(mset bytes, slots) -> skrp-like object with .slot(s) (frames, bones, 4, 4) -> {slot: frames}; want = a part of plan's"""
    want = plan(mset) if want is None else want
    runs = {s: list(dict.fromkeys(per)) for s, (_n, per, _p) in want.items()}     # the sets of flags, in the order they come
    out = {}
    for k in range(max(map(len, runs.values()), default=0)):
        slots = [s for s in sorted(runs) if k < len(runs[s])]
        got = pose(patched(mset, {s: (runs[s][k], want[s][2]) for s in slots}), slots)
        for s in slots:
            fr = got.slot(s)
            n, per, _places = want[s]
            if len(fr) != n:
                raise ValueError(f"slot {s}: {len(fr)} frames posed, {n} in the motion")
            if s not in out:
                out[s] = np.array(fr)
            at = [f for f in range(n) if per[f] == runs[s][k]]
            out[s][at] = fr[at]
    return out


def write(path, frames, bones):
    """SKKM v1 (builder/gmod/kh2mot.py parse)"""
    slots = sorted(frames)
    off = 16 + 8 * len(slots)
    head, body = [struct.pack("<4I", MAGIC, 1, len(slots), bones)], []
    for s in slots:
        rows = np.swapaxes(frames[s][:, :bones, :3, :], -1, -2).astype("<f4").tobytes()
        head.append(struct.pack("<HHI", s, len(frames[s]), off))
        body.append(rows)
        off += len(rows)
    with open(path + ".tmp", "wb") as f:
        f.write(b"".join(head + body))
    os.replace(path + ".tmp", path)


def into(path, mset, pose):
    """the pose bake at `path` (skrp) with its motions that switch a constraint posed as KH2 does, every bone of them; the others stay.
    -> {slot: {gfr: (first, last that moved), cm: farthest, bones: how many moved}}; ValueError = the file is as it was"""
    old = skrp.Pose(path)
    has = {s: v for s, v in plan(mset).items() if s in old.dir}
    if not has:
        return {}
    with open(path, "rb") as f:
        b = bytearray(f.read())
    told = {}
    for s, fr in poses(mset, pose, has).items():
        n, off = old.dir[s]
        if fr.shape[:2] != (n, old.n_bones):
            raise ValueError(f"slot {s}: {fr.shape[0]} frames of {fr.shape[1]} bones posed, the bake has {n} of {old.n_bones}")
        d = np.linalg.norm(fr[:, :, :3, 3] - old.slot(s)[:, :, :3, 3], axis=2)
        mv = np.nonzero(d.max(axis=1) > 0.1)[0]
        told[s] = {"gfr": (int(mv[0]), int(mv[-1])) if len(mv) else None, "cm": float(d.max()), "bones": int((d.max(axis=0) > 0.1).sum())}
        rows = np.swapaxes(fr[:, :, :3, :], -1, -2).astype("<f4").tobytes()
        b[off:off + len(rows)] = rows
    with open(path + ".con", "wb") as f:
        f.write(b)
    os.replace(path + ".con", path)
    return told


def _obj(kh2, name):
    for part in ("kh2_sixth", "kh2_first"):
        p = os.path.join(kh2, part, "original", "obj", name)
        if os.path.isfile(p):
            return p
    raise ValueError(f"{name} is not in {kh2}")


def _runner(tool, env, out):
    """-> a new folder next to `out` (the caller removes it), pose(mset bytes, slots) as poses() wants it: sorabake with this environment"""
    tmp = tempfile.mkdtemp(prefix="conposes", dir=os.path.dirname(os.path.abspath(out)))
    env = dict(env, SORABAKE_MSET=tmp.replace("\\", "/") + "/m.mset")

    def pose(b, slots):
        with open(os.path.join(tmp, "m.mset"), "wb") as f:
            f.write(b)
        p = os.path.join(tmp, "pose.bin")
        r = subprocess.run([tool, "pose", p] + [str(s) for s in slots], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if r.returncode:
            raise ValueError("sorabake pose: " + r.stdout.decode("utf-8", "replace").strip()[-400:])
        return skrp.Pose(p)
    return tmp, pose


def make(tool, kh2, out, model="P_EX100", dotnet="", bones=228):
    """-> the slots written"""
    with open(_obj(kh2, model + ".mset"), "rb") as f:
        mset = f.read()
    env = dict(os.environ, SORABAKE_KH2=kh2.replace("\\", "/"), SORABAKE_MODEL=model)
    env.pop("SORABAKE_KH2MOT", None)
    if dotnet:
        env["DOTNET_ROOT"] = dotnet
    tmp, pose = _runner(tool, env, out)
    try:
        got = poses(mset, pose)
        write(out, got, bones)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return sorted(got)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--sorabake", required=True)
    ap.add_argument("--kh2", default="")
    ap.add_argument("--out", default="")
    ap.add_argument("--dotnet", default="")
    ap.add_argument("--into", default="")
    ap.add_argument("--mset", default="")
    a = ap.parse_args(argv)
    if a.into:
        tmp = None
        try:
            with open(a.mset, "rb") as f:
                mset = f.read()
            tmp, pose = _runner(a.sorabake, os.environ, a.into)
            told = into(a.into, mset, pose)
        except (ValueError, OSError, struct.error) as e:
            print(f"conposes: FAILED: {a.into}: {e}")
            return 1
        finally:
            if tmp:
                shutil.rmtree(tmp, ignore_errors=True)
        for s, i in sorted(told.items()):
            print(f"conposes: {os.path.basename(a.into)} slot {s}: a constraint switches, GFR {i['gfr']}: {i['bones']} bones, up to {i['cm']:.1f} cm")
        return 0
    if not (a.kh2 and a.out):
        ap.error("--kh2 and --out, or --into and --mset")
    from gmod import kh2mot   # (it imports this module)
    jobs = [("P_EX100", a.out)] + [(m, kh2mot.form_file(a.out, f)) for f, m in kh2mot.FORM_MODELS.items()]
    rc = 0
    for model, out in jobs:
        os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
        try:
            s = make(a.sorabake, a.kh2, out, model, a.dotnet)
        except (ValueError, OSError, struct.error) as e:
            print(f"conposes: FAILED: {model}: {e}")
            rc = 1
            continue
        print(f"conposes: {out}: {len(s)} motions switch a constraint: slots {' '.join(map(str, s))}")
    return rc


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")
    sys.exit(main())
