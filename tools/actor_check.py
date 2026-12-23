"""Per-frame vertex check of a compiled KH2 actor (plan 3 Task 2): every drawn vertex of the compiled models against the bake.

  <kit python> -I tools/actor_check.py <bake dir> <addon dir> [--name roxas] [--slots 0,201] [--tol 0.5] [--set1-only]
      <bake dir>  out/boss/<name> of a Build-KH2 output (model.bin, pose.bin, pose_2.bin, skel.txt)
      <addon dir> the convert's --out: models/kh2sora/boss/<name>*.mdl/.vvd and lua/kh2sora/gen/boss_<name>.lua (scaleparts)
  -> one line per sequence, `SOFT max_vertex_cm=.. scaled=..` (the bones scaleparts.soft lists, on their soft frames:
     not counted in CHECK; `scaled` = with the gen's per-frame factors applied as the client does, plan 3 Task 3:
     ManipulateBoneScale = the bone's matrix times diag(f) in its own axes, children not scaled - GUESS of GMod's rule)
     and the last line `CHECK max_vertex_cm=<worst> frames=<frames checked> verts=<KH2 vertices> tol=<cm> PASS|FAIL`.
     Exit 0 = PASS, 1 = FAIL, 2 = bad input.

KH2 truth: the bake's model matrices per frame (scale included) times every influence (skrg.positions). GMod: the compiled
.mdl's own animation data (studiomdl's quantised values, decoded here as the engine does: mstudioanim_t RLE / raw quats,
bone defaults, parent chain, poseToBone) times the .vvd vertices and weights. A vertex of a bodygroup that scaleparts turns
off at that frame is not drawn: its error is then how far KH2 draws it from its bone's pivot (a part KH2 shrinks to a point).
Each model is checked on its own sequence (the second part is bonemerged on the first in game: its shared bones carry the
same data). Formats: Source SDK 2013 public headers (studio.h: studiohdr_t v48/49, mstudiobone_t, mstudioanimdesc_t,
mstudioanim_t, mstudiomodel_t; optimize / vvd: vertexFileHeader_t) - PUBLIC.
"""
import argparse
import math
import os
import re
import struct
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "builder")))
from gmod import actor, skel, skrg, skrp  # noqa: E402
from gmod.compile import source_points  # noqa: E402

# Spaces: the .vvd keeps the reference SMD's space (compile.source_points: KH2 -> Source axes, then FACE = -90 deg about z);
# studiomdl turns the animations +90 deg about z (measured on the boss spike's ex390.mdl: every bone's frame-0 matrix =
# Rz(90) x its bind), so the drawn model is in skel.points_to_source's space: KH2 front +z = Source +x (compile.py FACE).

# mstudioanim_t flags (studio.h, PUBLIC)
RAWPOS, RAWROT, ANIMPOS, ANIMROT, DELTA, RAWROT2 = 0x01, 0x02, 0x04, 0x08, 0x10, 0x20


def _cstr(b, o):
    return b[o:b.index(b"\0", o)].decode("latin-1")


def quat_matrix(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)],
                     [2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)],
                     [2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)]])


def angle_quat(a):
    """RadianEuler -> Quaternion (mathlib AngleQuaternion(RadianEuler)): the SMD's Rz Ry Rx"""
    sr, cr = math.sin(a[0] * 0.5), math.cos(a[0] * 0.5)
    sp, cp = math.sin(a[1] * 0.5), math.cos(a[1] * 0.5)
    sy, cy = math.sin(a[2] * 0.5), math.cos(a[2] * 0.5)
    return (sr * cp * cy - cr * sp * sy, cr * sp * cy + sr * cp * sy, cr * cp * sy - sr * sp * cy, cr * cp * cy + sr * sp * sy)


def quat48(b, o):
    x, y, zw = struct.unpack_from("<3H", b, o)
    qx, qy, qz = (x - 32768) / 32768.0, (y - 32768) / 32768.0, ((zw & 0x7FFF) - 16384) / 16384.0
    w = math.sqrt(max(0.0, 1 - qx * qx - qy * qy - qz * qz))
    return (qx, qy, qz, -w if zw & 0x8000 else w)


def quat64(b, o):
    v = struct.unpack_from("<Q", b, o)[0]
    qx, qy, qz = [(((v >> s) & ((1 << 21) - 1)) - 1048576) / 1048576.5 for s in (0, 21, 42)]
    w = math.sqrt(max(0.0, 1 - qx * qx - qy * qy - qz * qz))
    return (qx, qy, qz, -w if v >> 63 else w)


def half(h):
    return float(np.frombuffer(struct.pack("<H", h), "<f2")[0])


def anim_value(b, o, frame, scale):
    """ExtractAnimValue: RLE mstudioanimvalue_t list at o (0 = none)"""
    if not o:
        return 0.0
    k = frame
    while True:
        valid, total = b[o], b[o + 1]
        if total == 0:
            return 0.0
        if total > k:
            break
        k -= total
        o += 2 * (valid + 1)
    i = k + 1 if valid > k else valid
    return struct.unpack_from("<h", b, o + 2 * i)[0] * scale


class Mdl:
    """the parts of a studiohdr_t (v48 / v49) this check reads"""

    def __init__(self, path):
        with open(path, "rb") as f:
            b = self.b = f.read()
        if b[:4] != b"IDST" or struct.unpack_from("<i", b, 4)[0] not in (48, 49):
            raise ValueError(f"{path}: not an MDL v48 / v49")
        nb, bi = struct.unpack_from("<2i", b, 156)
        na, ai = struct.unpack_from("<2i", b, 180)
        nbp, bpi = struct.unpack_from("<2i", b, 232)
        self.bones = []
        for i in range(nb):
            o = bi + 216 * i
            self.bones.append({
                "name": _cstr(b, o + struct.unpack_from("<i", b, o)[0]), "parent": struct.unpack_from("<i", b, o + 4)[0],
                "pos": np.array(struct.unpack_from("<3f", b, o + 32)), "quat": struct.unpack_from("<4f", b, o + 44),
                "rot": np.array(struct.unpack_from("<3f", b, o + 60)), "posscale": struct.unpack_from("<3f", b, o + 72),
                "rotscale": struct.unpack_from("<3f", b, o + 84),
                "p2b": np.array(struct.unpack_from("<12f", b, o + 96)).reshape(3, 4)})
        self.anims = {}
        for i in range(na):
            o = ai + 100 * i
            name = _cstr(b, o + struct.unpack_from("<i", b, o + 4)[0])
            numframes = struct.unpack_from("<i", b, o + 16)[0]
            animblock, animindex = struct.unpack_from("<2i", b, o + 52)
            secidx, secframes = struct.unpack_from("<2i", b, o + 80)
            if animblock:
                raise ValueError(f"{name}: animation in an .ani block (not read here)")
            self.anims[name] = {"o": o, "frames": numframes, "index": animindex, "sec": (secidx, secframes)}
        self.bodyparts = []
        for i in range(nbp):
            o = bpi + 16 * i
            nameo, nm, base, mi = struct.unpack_from("<4i", b, o)
            models = []
            for k in range(nm):
                mo = o + mi + 148 * k
                models.append({"name": _cstr(b, mo), "nverts": struct.unpack_from("<i", b, mo + 80)[0],
                               "first": struct.unpack_from("<i", b, mo + 84)[0] // 48})
            self.bodyparts.append({"name": _cstr(b, o + nameo), "base": base, "models": models})

    def local(self, anim, frame):
        """[(pos (3,), quat)] per bone at an animation frame (CalcBoneQuaternion / CalcBonePosition)"""
        a, b = self.anims[anim], self.b
        frame = min(frame, a["frames"] - 1)
        o = a["o"] + a["index"]
        secidx, secframes = a["sec"]
        if secframes:
            s = frame // secframes
            block, index = struct.unpack_from("<2i", b, a["o"] + secidx + 8 * s)
            if block:
                raise ValueError(f"{anim}: section in an .ani block")
            o, frame = a["o"] + index, frame - s * secframes
        out = [(bn["pos"].copy(), bn["quat"]) for bn in self.bones]
        while True:
            bone, flags, nxt = struct.unpack_from("<BBh", b, o)
            bn = self.bones[bone]
            d = o + 4
            if flags & RAWROT:
                q = quat48(b, d)
            elif flags & RAWROT2:
                q = quat64(b, d)
            elif flags & ANIMROT:
                ang = np.array([anim_value(b, d + off if off else 0, frame, bn["rotscale"][j])
                                for j, off in enumerate(struct.unpack_from("<3h", b, d))])
                q = angle_quat(ang if flags & DELTA else ang + bn["rot"])
            else:
                q = (0.0, 0.0, 0.0, 1.0) if flags & DELTA else bn["quat"]
            if flags & RAWPOS:
                po = d + (6 if flags & RAWROT else 0) + (8 if flags & RAWROT2 else 0)
                p = np.array([half(h) for h in struct.unpack_from("<3H", b, po)])
            elif flags & ANIMPOS:
                pv = d + (6 if flags & ANIMROT else 0)
                p = np.array([anim_value(b, pv + off if off else 0, frame, bn["posscale"][j])
                              for j, off in enumerate(struct.unpack_from("<3h", b, pv))])
                if not flags & DELTA:
                    p = p + bn["pos"]
            else:
                p = np.zeros(3) if flags & DELTA else bn["pos"].copy()
            out[bone] = (p, q)
            if not nxt:
                break
            o += nxt
        return out

    def skin(self, anim, frame, scales=None):
        """(n_bones, 3, 4) BoneToWorld @ poseToBone at a frame (model space); scales = {bone index: (x, y, z)}: that bone's
        matrix times diag(scale) (GMod's ManipulateBoneScale, its children not scaled)"""
        world = []
        for (p, q), bn in zip(self.local(anim, frame), self.bones):
            m = np.eye(4)
            m[:3, :3], m[:3, 3] = quat_matrix(q), p
            world.append(m if bn["parent"] < 0 else world[bn["parent"]] @ m)
        out = np.zeros((len(world), 3, 4))
        for i, (w, bn) in enumerate(zip(world, self.bones)):
            p2b = np.eye(4)
            p2b[:3] = bn["p2b"]
            if scales and i in scales:
                w = w @ np.diag([*scales[i], 1.0])
            out[i] = (w @ p2b)[:3]
        return out


def read_vvd(path):
    """(pos (n, 3), bones (n, 3), weights (n, 3), uv (n, 2)) of every vertex in the file (all bodyparts / models)"""
    with open(path, "rb") as f:
        b = f.read()
    if b[:4] != b"IDSV":
        raise ValueError(f"{path}: not a VVD")
    vstart, tstart = struct.unpack_from("<2i", b, 56)
    n = (tstart - vstart) // 48
    dt = np.dtype([("w", "<f4", 3), ("b", "u1", 3), ("nb", "u1"), ("p", "<f4", 3), ("nrm", "<f4", 3), ("uv", "<f4", 2)])
    v = np.frombuffer(b, dt, n, vstart)
    w = v["w"].astype(np.float64)
    w[np.arange(3)[None, :] >= v["nb"][:, None]] = 0
    return v["p"].astype(np.float64), v["b"].astype(np.int64), w, v["uv"].astype(np.float64)


# ---- the gen table's scaleparts (a tiny reader for the Lua literal huddata.lua writes) -------------------------------
_TOK = re.compile(r'\s*(?:(\{)|(\})|(=)|(,)|\[|\]|("(?:\\.|[^"\\])*")|(-?[0-9][0-9.eE+-]*)|(true|false|nil)|([A-Za-z_][A-Za-z0-9_]*))')


def _unstr(s):
    out, i = [], 1
    while i < len(s) - 1:
        c = s[i]
        if c == "\\":
            n = s[i + 1]
            if n.isdigit():
                out.append(chr(int(s[i + 1:i + 4])))
                i += 4
                continue
            out.append({"n": "\n"}.get(n, n))
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


def lua_value(text, key):
    """the value of the first `key=` at the top table level of `return {...}` (dict / list / scalars)"""
    pos = [text.index("return") + 6]

    def tok():
        while True:
            m = _TOK.match(text, pos[0])
            if not m:
                raise ValueError(f"gen: cannot read at {pos[0]}")
            pos[0] = m.end()
            if m.group(0).strip() in ("[", "]"):
                return m.group(0).strip(), None
            for i, kind in enumerate(("{", "}", "=", ",", "str", "num", "kw", "id")):
                if m.group(i + 1) is not None:
                    return kind, m.group(i + 1)

    def value(t):
        k, v = t
        if k == "str":
            return _unstr(v)
        if k == "num":
            return float(v) if any(c in v for c in ".eE") else int(v)
        if k == "kw":
            return {"true": True, "false": False, "nil": None}[v]
        if k != "{":
            raise ValueError(f"gen: unexpected {k} {v}")
        d, n = {}, 1
        while True:
            t = tok()
            if t[0] == "}":
                break
            if t[0] == ",":
                continue
            if t[0] == "[":
                kk = value(tok())
                tok()   # ]
                tok()   # =
                d[kk] = value(tok())
            elif t[0] == "id":
                save = pos[0]
                if tok()[0] == "=":
                    d[t[1]] = value(tok())
                else:
                    raise ValueError("gen: bare name")
                del save
            else:
                d[n] = value(t)
                n += 1
        return d

    top = value(tok())
    return top.get(key)


def _list(d):
    return [d[i] for i in range(1, len(d) + 1)] if isinstance(d, dict) else list(d or [])


# ---- the check -------------------------------------------------------------------------------------------------------
def kh2_truth(mdl, mats):
    """(vertex positions (n, 3) cm KH2 model space, pivots of each vertex's main bone (n, 3))"""
    return skrg.positions(mdl, mats)


def pairs(vvd_pos, vvd_uv, vvd_bones, kh2_ref, kh2_uv, kh2_bones, tol):
    """(vvd index, kh2 index) arrays: every KH2 vertex at the VVD vertex's place (within tol, Source units) with its UV and
    the same influence bones (KH2 numbers; -1 padding). KH2 duplicates (same place, UV, bones) all pair with the one VVD
    vertex studiomdl welded them into; a VVD vertex with no partner is returned in the third array"""
    kb = [frozenset(int(b) for b in r if b >= 0) for r in kh2_bones]
    vi, ki, lone = [], [], []
    for a in range(0, len(vvd_pos), 512):
        d = np.linalg.norm(vvd_pos[a:a + 512, None, :] - kh2_ref[None, :, :], axis=2)
        ok = (d <= tol) & (np.abs(vvd_uv[a:a + 512, None, :] - kh2_uv[None, :, :]).max(axis=2) <= 2e-3)
        for r in range(ok.shape[0]):
            want = frozenset(int(b) for b in vvd_bones[a + r] if b >= 0)
            hit = [int(k) for k in np.where(ok[r])[0] if kb[k] == want]
            if not hit:
                lone.append(a + r)
            vi += [a + r] * len(hit)
            ki += hit
    return np.array(vi, dtype=np.int64), np.array(ki, dtype=np.int64), lone


def state_at(events, frame, groups):
    """{group: on} at a frame from the slot's {[frame] = {{group, on}..}} (frame 0 states every group)"""
    on = {g: True for g in groups}
    for f in sorted(events or {}):
        if f > frame:
            break
        for e in _list(events[f]):
            e = _list(e)
            on[int(e[0])] = bool(e[1])
    return on


def run(bake, addon, name="roxas", slots=None, tol=0.5, log=print):
    """-> (worst cm, frames checked (per model), soft worst cm, KH2 vertices covered, KH2 vertices, soft worst cm with the
    gen's per-frame factors (0 when it has none))"""
    mdl = skrg.read(os.path.join(bake, "model.bin"))
    poses = {1: skrp.Pose(os.path.join(bake, "pose.bin"))}
    if os.path.isfile(os.path.join(bake, "pose_2.bin")):
        poses[161] = skrp.Pose(os.path.join(bake, "pose_2.bin"))
    gen = os.path.join(addon, "lua", "kh2sora", "gen", f"boss_{name}.lua")
    with open(gen, encoding="latin-1") as f:
        sp = lua_value(f.read(), "scaleparts")
    if sp is None:
        raise ValueError(f"{gen}: no scaleparts")
    scale = float(sp["scale"])
    groups = {int(k): g for k, g in (sp.get("groups") or {}).items()}
    mdir = os.path.join(addon, "models", "kh2sora")
    models = _list(sp["models"])
    main = skrg.main_bone(mdl)
    first = np.concatenate([[0], np.cumsum(mdl.verts["n"])]).astype(int)
    vbones = np.full((len(mdl.verts), int(mdl.verts["n"].max())), -1)   # every influence bone per KH2 vertex (-1 = none)
    for v, (a, z) in enumerate(zip(first, first[1:])):
        vbones[v, :z - a] = mdl.infl["b"][a:z]
    ref = _list(sp["ref"])   # {set, slot, frame}
    ref_k = poses[int(ref[0])].slot(int(ref[1]))[int(ref[2])]
    _skel, mesh, what = actor.reference(bake, name, mdl, ref_k, log=log)   # the points the builder gave the SMD (place match only)
    if what != sp.get("mesh", what):
        raise ValueError(f"the models were built on a {sp.get('mesh')} reference, this bake gives {what}")
    kh2_ref = source_points(mesh, scale)
    kh2_uv = np.stack([mdl.verts["u"], mdl.verts["v"]], axis=1).astype(np.float64)   # the SMD's 1 - v, flipped back in the .vvd
    worst, soft_worst, nframes, covered = 0.0, 0.0, 0, set()
    scaled_worst = 0.0
    for mname in models:
        m = Mdl(os.path.join(mdir, *f"{mname}.mdl".split("/")))
        vp, vb, vw, vuv = read_vvd(os.path.join(mdir, *f"{mname}.vvd".split("/")))
        bone_no = np.array([int(bn["name"][1:]) for bn in m.bones])   # b<KH2 bone>
        index_of = {int(k): i for i, k in enumerate(bone_no)}
        vkb = np.where(vw > 0, bone_no[vb], -1)   # KH2 bone numbers of each VVD vertex's weights
        vi, idx, lone = pairs(vp, vuv, vkb, kh2_ref, kh2_uv, vbones, 0.02)
        if lone:
            raise ValueError(f"{mname}: {len(lone)} of {len(vp)} vertices match no KH2 vertex (place + UV + bones), "
                             f"first {lone[0]} at {vp[lone[0]]}")
        covered.update(int(i) for i in idx)
        part_of = np.zeros(len(vp), dtype=int)   # group id per VVD vertex (0 = always drawn)
        for bp in m.bodyparts:
            g = next((k for k, gg in groups.items() if gg["model"] == mname and gg["name"] == bp["name"]), 0)
            for md in bp["models"]:
                part_of[md["first"]:md["first"] + md["nverts"]] = g
        for set_id, pose in sorted(poses.items()):
            tbl = sp["events"] if set_id == 1 else (sp.get("sets") or {}).get(set_id, {}).get("events", {})
            softs = sp["soft"] if set_id == 1 else (sp.get("sets") or {}).get(set_id, {}).get("soft", {})
            for slot in sorted(pose.dir):
                if slots is not None and slot not in slots:
                    continue
                seq = actor.seq_name(slot, set_id)
                if f"a_{seq}" not in m.anims:
                    raise ValueError(f"{mname}: no sequence {seq}")
                fr = pose.slot(slot)
                ev = (tbl or {}).get(slot, {})
                srows = ((softs or {}).get(slot) or {})
                soft = {int(k[1:]): [_list(r) for r in _list(v["frames"])] for k, v in srows.items()}
                keys = {int(k[1:]): (int(v["from"]), np.array(_list(v["f"]), dtype=np.float64).reshape(-1, 3))
                        for k, v in srows.items() if isinstance(v, dict) and "f" in v}
                seq_worst, seq_soft, seq_scaled, at = 0.0, 0.0, 0.0, ""
                for t in range(len(fr)):
                    truth = skel.points_to_source(skrg.positions(mdl, fr[t]), scale)[idx]
                    sm = m.skin(f"a_{seq}", t)[vb]                       # (n, 3, 3, 4)
                    gm = np.einsum("nkij,nj->nki", sm[..., :3], vp) + sm[..., 3]
                    gm = (gm * vw[..., None]).sum(axis=1)[vi]
                    err = np.linalg.norm(gm - truth, axis=1) / scale
                    on = state_at(ev, t, groups)
                    off = np.array([not on.get(g, True) if g else False for g in part_of[vi]])
                    if off.any():
                        piv = skel.points_to_source(fr[t][main[idx], :3, 3], scale)
                        err[off] = np.linalg.norm(truth[off] - piv[off], axis=1) / scale
                    now = [b for b, rs in soft.items() if any(a <= t <= z for a, z in rs)]   # soft-scaled bones at this frame
                    ex = np.isin(vbones[idx], now).any(axis=1) if now else np.zeros(len(idx), bool)
                    if ex.any():
                        seq_soft = max(seq_soft, float(err[ex].max()))
                        sc = {index_of[b]: k[t - a] for b, (a, k) in keys.items()
                              if b in index_of and 0 <= t - a < len(k)}
                        if sc:
                            sm2 = m.skin(f"a_{seq}", t, sc)[vb]
                            g2 = np.einsum("nkij,nj->nki", sm2[..., :3], vp) + sm2[..., 3]
                            g2 = (g2 * vw[..., None]).sum(axis=1)[vi]
                            e2 = np.linalg.norm(g2 - truth, axis=1) / scale
                            if off.any():
                                e2[off] = err[off]
                            seq_scaled = max(seq_scaled, float(e2[ex].max()))
                    if (~ex).any() and float(err[~ex].max()) > seq_worst:
                        k = int(np.where(~ex)[0][err[~ex].argmax()])
                        seq_worst = float(err[k])
                        at = f" (GFR {t}, KH2 vertex {int(idx[k])} on {[int(b) for b in vbones[idx[k]] if b >= 0]}{', off' if off[k] else ''})"
                    nframes += 1
                log(f"{mname} {seq}: frames {len(fr)} max_vertex_cm={seq_worst:.3f}{at}" +
                    (f" soft {seq_soft:.3f} scaled {seq_scaled:.3f} {sorted(soft)}" if soft else ""))
                worst, soft_worst = max(worst, seq_worst), max(soft_worst, seq_soft)
                scaled_worst = max(scaled_worst, seq_scaled)
    return worst, nframes, soft_worst, len(covered), len(mdl.verts), scaled_worst


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("bake")
    ap.add_argument("addon")
    ap.add_argument("--name", default="roxas")
    ap.add_argument("--slots", default="", help="comma list (default every slot of both sets)")
    ap.add_argument("--tol", type=float, default=0.5, help="cm")
    a = ap.parse_args(argv)
    slots = {int(s) for s in a.slots.split(",")} if a.slots else None
    try:
        worst, n, soft, cov, nv, scaled = run(a.bake, a.addon, a.name, slots, a.tol)
    except (OSError, ValueError, KeyError) as e:
        print(f"CHECK error: {e}")
        return 2
    print(f"SOFT max_vertex_cm={soft:.3f} scaled={scaled:.3f} (bones scaleparts.soft lists, on their soft frames: "
          "unscaled, and with the gen's per-frame ManipulateBoneScale factors)")
    ok = worst <= a.tol and cov == nv
    print(f"CHECK max_vertex_cm={worst:.3f} frames={n} verts={cov}/{nv} tol={a.tol} {'PASS' if ok else 'FAIL'}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
