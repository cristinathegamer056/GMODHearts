"""Roxas (P_EX110) on Sora's skeleton (P_EX100): the mesh half of the Roxas skin (our notes).

Everything is worked out from the player's own two .mdlx files; no list of bones is kept here. Both bodies have the same joints at the same places
under other numbers (our notes), so `pairs` finds Roxas' bone -> Sora's bone by place and parent, and `rebase` writes
his mesh with Sora's bone numbers. His own bones (hair, jacket, collar, belt) get numbers from OWN_FIRST on and stay at their place under their parent.
Matrices: column form (v' = M @ [x y z 1]), KH2 model space, cm.
"""
import struct
from dataclasses import dataclass, replace

import numpy as np

from . import roxasforms, skrg, smd

OWN_FIRST = 240    # after Sora's 228 body bones and his Keyblade chain's 12
NEAR = 0.05        # cm: "the same place" (measured 0.00 on every pair, PC and PS2)


@dataclass
class Own:
    parent: int          # its parent's number
    local: np.ndarray    # its matrix under it
    bone: int            # Roxas' own number
    reach: float         # cm from its pivot to its farthest vertex
    kind: str = ""       # its row of SWING, when not the one of the bone it hangs on


def read_bones(mdlx):
    """.mdlx bytes -> (parents, bind (n, 4, 4) model matrices). BAR entry type 4; its header at +0x90: u16 bones +0x10, u32 bone offset +0x14;
    a bone = 4 int32 (index, parent, ..) + 12 floats (scale, rotation, translation, 4 each); DATA"""
    n = struct.unpack_from("<I", mdlx, 4)[0]
    at = next(struct.unpack_from("<I", mdlx, 16 + 16 * i + 8)[0] for i in range(n) if struct.unpack_from("<H", mdlx, 16 + 16 * i)[0] == 4) + 0x90
    count, off = struct.unpack_from("<H", mdlx, at + 0x10)[0], struct.unpack_from("<I", mdlx, at + 0x14)[0]
    parents, bind = [], np.zeros((count, 4, 4))
    for b in range(count):
        o = at + off + 64 * b
        p = struct.unpack_from("<i", mdlx, o + 4)[0]
        v = struct.unpack_from("<12f", mdlx, o + 16)
        m = np.eye(4)
        m[:3, :3] = smd.rot_from_euler(v[4:7]) @ np.diag(v[0:3])
        m[:3, 3] = v[8:11]
        if p >= b:
            raise ValueError(f"bone {b}: parent {p} comes after it")
        parents.append(p)
        bind[b] = bind[p] @ m if p >= 0 else m
    return parents, bind


def no_stripe(tx):
    """his small clothes picture (256 x 256, the same on the disc and in the PC's .mdlx; DATA) with the inner side of his sleeve's top in the colour of the cloth below it. It
    is painted dark there and shows as a black slanted stripe beside the checkerboard whenever the sleeve leaves the chest; the PC version's sharper picture has it in the
    cloth's colour (decided, 2026-12-26). Place: u 22 .. 73, v 20 .. 37, down to the first light point of each column; another picture: as it is"""
    if (tx.w, tx.h) != (256, 256):
        return tx
    px = np.frombuffer(bytes(tx.bgra), np.uint8).reshape(256, 256, 4).copy()
    light, some = px[..., :3].astype(float) @ (.114, .587, .299), []
    for u in range(22, 73):
        if not (light[24:35, u] < 72).any():
            continue
        v = next((v for v in range(26, 40) if light[v, u] >= 110 and light[v - 1, u] < 110), None)
        if v:
            px[20:v + 1, u, :3] = np.median([px[w, u, :3] for w in range(v, v + 3) if light[w, u] >= 110], 0)   # (the checkerboard may begin at once)
            some.append((u, v))
    if not some:
        return tx
    spot = np.frombuffer(bytes(tx.bgra), np.uint8).reshape(256, 256, 4)[24:32, 26:66, :3].reshape(-1, 3)
    px[63:79, 121:136, :3] = np.median(spot[spot @ (.114, .587, .299) < 72], 0)   # the inside of his jacket (lining): grey and black here, that dark in the PC version's
    out = px.copy()   # (each column has its own colour: softened across)
    for u, v in some:
        out[20:v + 1, u, :3] = np.round(np.mean([px[20, w, :3] for w, _ in some if abs(w - u) < 3], 0))
    return replace(tx, bgra=out.tobytes())


INSIDE, DARK = (34, 20, 62, 37), (122.5, 65.0, 133.5, 76.0)   # u0, v0, u1, v1 in points of 256 (DATA): where the disc's model has the inside of his jacket; the PC's place for it


def lining(mdl):
    """the disc's model takes the inside of his jacket from the same dark spot of the picture as the inner side of his sleeve, which no_stripe paints light: it goes to the
    place the PC's model has for it, which no_stripe paints in that dark (DATA). Only a piece that lies in that spot as a whole, so the sleeve stays; the PC's model: as it is"""
    pics = [mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(int) for g in mdl.groups if g.tex == 0 and not g.attr & skrg.ATTR_WEAPON]
    if not pics:
        return mdl
    tris, uv = np.concatenate(pics), np.stack([mdl.verts["u"], mdl.verts["v"]], -1).astype(float) * 256
    piece = {}   # a corner's place on the picture -> the piece it belongs to

    def top(a):
        while piece.setdefault(a, a) != a:
            a = piece[a]
        return a
    at = [tuple(p) for p in np.round(uv * 4).astype(int).tolist()]
    for a, b, c in tris:
        piece[top(at[b])] = top(at[a])
        piece[top(at[c])] = top(at[a])
    boxes = {}
    for i in np.unique(tris):
        boxes.setdefault(top(at[i]), []).append(int(i))
    move = [i for some in boxes.values() if (uv[some] >= INSIDE[:2]).all() and (uv[some] <= INSIDE[2:]).all() for i in some]
    if not move:
        return mdl
    lo, hi, v = uv[move].min(0), uv[move].max(0), mdl.verts.copy()
    new = (np.array(DARK[:2]) + (uv[move] - lo) / np.maximum(hi - lo, 1e-6) * np.subtract(DARK[2:], DARK[:2])) / 256
    v["u"][move], v["v"][move] = new[:, 0], new[:, 1]
    return replace(mdl, verts=v)


def _turn(a, b):
    return float(np.linalg.norm(a[:3, :3] - b[:3, :3]))


def pairs(sora, rox):
    """(parents, bind) of both -> {Roxas' bone: Sora's bone}. From the root down: the same place, and the nearest paired ancestor of both is a pair;
    of several, the one as many steps below it, then the closest turn. A Sora bone is used once"""
    (sp, sb), (rp, rb) = sora, rox
    out, used = {0: 0}, {0: 0}

    def up(par, b, known):
        n = 1
        b = par[b]
        while b >= 0 and b not in known:
            b, n = par[b], n + 1
        return b, n
    if np.linalg.norm(sb[0][:3, 3] - rb[0][:3, 3]) > NEAR:
        raise ValueError("the two skeletons do not start at the same place")
    for r in range(1, len(rp)):
        ra, rn = up(rp, r, out)
        best = None
        for s in np.nonzero(np.linalg.norm(sb[:, :3, 3] - rb[r][:3, 3], axis=1) <= NEAR)[0]:
            s = int(s)
            if s in used:
                continue
            sa, sn = up(sp, s, used)
            if used.get(sa) != ra:
                continue
            key = (abs(sn - rn), round(_turn(sb[s], rb[r]), 3), s)
            if best is None or key < best:
                best = key
        if best:
            out[r], used[best[2]] = best[2], r
    return out


def without(pair, theirs):
    """(pair without Sora's bones `theirs`, Roxas' bones given back). The corners of his jacket lie where Sora's coat has bones; the body in the game has
    none of those (they are in sora_coat.mdl), so nothing would move them: they are his own"""
    return {r: s for r, s in pair.items() if s not in theirs}, {r for r, s in pair.items() if s in theirs}


def between(pair, parents):
    """his bones without a Sora bone that have a paired one below them (two in the lower spine) -> {bone: the Sora bone above}: a part of the body, so
    their vertices ride on that bone and never swing"""
    out = {}
    for b in pair:
        line, p = [], parents[b]
        while p >= 0 and p not in pair:
            line.append(p)
            p = parents[p]
        out.update({x: pair[p] for x in line})
    return out


def rebase(mdl, pair, sora, rox):
    """his baked mesh (skrg.Model) -> (the mesh with Sora's bone numbers, own). own = {number: Own} for his own bones that hold vertices; an empty one
    between (KH2's pivots) is left out. An own bone's +y points from its pivot to the middle of its vertices, so it is Source's +z, the way a jiggle
    bone swings. Every vertex keeps its place in the bind pose. The weapon groups of the bake are left out"""
    (_sp, sb), (rp, rb) = sora, rox
    body = {**between(pair, rp), **pair}
    groups = [g for g in mdl.groups if not g.attr & skrg.ATTR_WEAPON]
    live = np.zeros(len(mdl.verts), bool)
    live[np.concatenate([mdl.idx[g.first:g.first + g.n] for g in groups])] = True
    hold = np.repeat(live, mdl.verts["n"])
    old = mdl.infl["b"].astype(np.int64)
    if old[hold].max() >= len(rp):
        raise ValueError(f"a body vertex hangs on weapon bone {old[hold].max()}")
    mine = sorted(int(b) for b in np.unique(old[hold]) if int(b) not in body)
    number = {**body, **{b: OWN_FIRST + i for i, b in enumerate(mine)}}
    to, own = {b: sb[s] for b, s in body.items()}, {}
    for b in mine:
        p = mdl.infl["p"][hold & (old == b)].astype(np.float64)
        mid = p[:, :3].sum(0) / p[:, 3].sum()               # in his bone's frame
        far = float(np.linalg.norm(p[:, :3] / p[:, 3:], axis=1).max())
        m = rb[b].copy()
        m[:3, :3] = _aim(rb[b][:3, :3] @ mid)
        to[b] = m
        up = rp[b]
        while up not in number:
            up = rp[up]
        own[number[b]] = Own(number[up], np.linalg.inv(to[up]) @ m, b, far)
    infl = mdl.infl.copy()
    for b in np.unique(old):   # the old numbers: the new ones overlap them
        at, b = old == b, int(b)
        if b in to:
            infl["p"][at] = infl["p"][at] @ (np.linalg.inv(to[b]) @ rb[b]).T
        infl["b"][at] = number.get(b, 0)   # a weapon bone: no group uses it
    return replace(mdl, n_bones=OWN_FIRST + len(own), groups=groups, infl=infl), own


# ---- his own motions (P_EX110.mset, bake step form_roxas: out/forms/roxas_pose.bin) ----
# Sora's moves he has himself (DATA: the filled slots). Left out: the slots where KH2 gives him another move's motion (a160 / qrun = fall, qrun_end = land,
# hjump = jump, drivein = idle, a310 = guard; DATA: the same poses, another length than Sora's)
MOVES = ("idle walk run jump fall land flinch_f flinch_f_low flinch_b flinch_b_low airflinch_f airflinch_b blow_f blow_f_land blow_b blow_b_land "
         "a300 a301 a302 a303 guard reflect airrecover wall airwall item a330 a331 a333 bidle bwalk brun nwalk nrun a010_24 a010_27 hang climb").split()
HELD = {"hjump": "jump"}   # KH2 gives him his jump in the High Jump's slot (DATA): at its own speed, then its last pose until he falls
MOVES_MODEL = "roxas/sora_moves"   # base Sora's body only: KH2 has no Drive Form of him


def own_locals(mats, own, pair, sora, rox):   # own as rebase gives it, never at_rest's: its locals are the bind pose here
    """(n, his bones, 4, 4) model matrices of one of HIS motions -> {own bone: (n, 4, 4) its matrix under its parent}, in rebase's frames. His body's
    place is taken out: on Sora's body the hair and clothes keep what KH2 gives them against the bone they hang on"""
    back = {s: r for r, s in pair.items()}
    (_sp, sb), (_rp, rb) = sora, rox
    bind = {}

    def world(b):
        """the bone's motion in the new frame: M * (its KH2 bind)^-1 * its bind here"""
        if b in own:
            bind[b] = bind[own[b].parent] @ own[b].local
            r = own[b].bone
        else:
            bind[b], r = sb[b], back[b]
        return mats[:, r] @ np.linalg.inv(rb[r]) @ bind[b]
    out, seen = {}, {}
    for b in sorted(own):
        p = own[b].parent
        if p not in seen:
            seen[p] = world(p)
        seen[b] = world(b)
        out[b] = np.linalg.inv(seen[p]) @ seen[b]
    return out


def held(locals_, frames):
    """the same motion made `frames` long: its last pose stays (longer already: cut)"""
    return {b: m[np.minimum(np.arange(frames), len(m) - 1)] for b, m in locals_.items()}


def at_rest(own, locals_):
    """own with the place KH2 gives each bone in frame 0 of his idle: in the bind pose the seat of his trousers lies up to 18 cm off (DATA)"""
    return {b: replace(o, local=locals_[b][0]) for b, o in own.items()}


def motions(slots, own, pair, sora, rox):
    """{move: his poses (n, bones, 4, 4)}, with "idle" -> ({move: {own bone: its matrices}}, own at rest). The seat keeps its place in every move: in KH2
    it moves 2 mm against the hips (DATA, the mean of all his moves); only his run folds it, for his own legs"""
    rest = at_rest(own, own_locals(slots["idle"][:1], own, pair, sora, rox))
    out = {}
    for n, m in slots.items():
        out[n] = own_locals(m, own, pair, sora, rox)
        for b in own:
            if swing(b, own) == "seat":
                out[n][b] = np.repeat(rest[b].local[None], len(m), 0)
    return out, rest


def _aim(d):
    """a rotation whose +y is the direction d (none: upright)"""
    n = np.linalg.norm(d)
    y = d / n if n > 1e-6 else np.array([0.0, 1.0, 0.0])
    z = np.array([0.0, 0.0, 1.0]) if abs(y[2]) < 0.9 else np.array([1.0, 0.0, 0.0])
    x = np.cross(y, z)
    x /= np.linalg.norm(x)
    return np.stack([x, y, np.cross(x, y)], 1)


def pose(mats, own):
    """(n, 4, 4) model matrices of Sora's bones in some pose -> the same with his own bones after them, each stiff under its parent"""
    out = np.zeros((OWN_FIRST + len(own), 4, 4))
    out[:] = np.eye(4)
    n = min(len(mats), OWN_FIRST)
    out[:n] = mats[:n]
    for b in sorted(own):
        out[b] = out[own[b].parent] @ own[b].local
    return out


# ---- models ----
# How his own bones swing (ours, GUESS: Sora's motions hold nothing for them), by the Sora bone they hang on at last:
# stiffness, damping, the farthest turn in degrees. Source's jiggle bones pull back to their place in the pose; no weight (his shape hangs already)
SWING = {"hair": (260, 14, 12), "collar": (420, 20, 5), "cloth": (130, 9, 28), "seat": None}   # None = stiff
HEAD, CHEST, HIPS = 141, 68, 3   # split.py: the head's top joint, the chest, the hips (the seat of his trousers)
PARTS = ("body", "fingers", "own")


def swing(b, own):
    """which row of SWING an own bone uses"""
    while b in own:
        if own[b].kind:
            return own[b].kind
        b = own[b].parent
    return "hair" if b == HEAD else "collar" if b == CHEST else "seat" if b == HIPS else "cloth"


def part_of(bones, own, fingers):
    """the part a triangle belongs to, by the bones of its vertices"""
    return "own" if any(b in own for b in bones) else "fingers" if any(b in fingers for b in bones) else "body"


def bone_name(b):
    return f"b{b:03d}" if b < OWN_FIRST else f"rx{b - OWN_FIRST:02d}"


def model(body, part):
    return f"roxas/{body}_{part}"


def qc_text(body, part, ref_smd, bones, own, scale, skins=()):
    """one mesh-only model that plays <body>'s own sequences (as the Keyblades: kbshared.mesh_qc); skins = roxasforms.skins' rows"""
    out = [f'$modelname "kh2sora/{model(body, part)}.mdl"', '$cdmaterials "models/kh2sora/"', '$surfaceprop "flesh"', '$illumposition 0 0 32',
           f'$body "body" "{ref_smd}"']
    out += [f'$bonemerge "{bone_name(b)}"' for b in bones]
    for b in bones:
        if b in own and SWING[swing(b, own)]:
            k, d, a = SWING[swing(b, own)]
            out.append(f'$jigglebone "{bone_name(b)}" {{\n\tis_flexible {{\n\t\tlength {own[b].reach * scale:.2f}\n\t\ttip_mass 0\n'
                       f'\t\tyaw_stiffness {k}\n\t\tyaw_damping {d}\n\t\tpitch_stiffness {k}\n\t\tpitch_damping {d}\n\t\tangle_constraint {a}\n\t}}\n}}')
    out.append(f'$includemodel "kh2sora/{body}_{"fingers" if part == "fingers" else "body"}.mdl"')
    out.append(f'$sequence "reference" "{ref_smd}"')
    return "\n".join(out) + "\n" + roxasforms.texturegroup(skins)


def lua_text(rows):
    """gen/roxas.lua: rows = {body: [parts]}"""
    out = ["-- KH2-derived (builder/gmod/roxas.py): which of Roxas' models this build has. Do not share.", "return { bodies = {"]
    out += [f"\t{b} = {{ " + ", ".join(f'"{p}"' for p in ps) + " }," for b, ps in rows.items()]
    return "\n".join(out + ["} }", ""])
