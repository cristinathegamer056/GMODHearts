"""Ragdoll collision pieces: nearest-segment vertex assignment, closed convex prisms, the phys SMD (ragdoll plan Task 1).

numpy only. Positions are in the model's scale (same as the body SMD)."""
import numpy as np

from . import smd

# Collision bones (PUBLIC: max 24 elements, RAGDOLL_MAX_ELEMENTS). Root first.
PHYS_BONES = [
    "b000", "b067", "b140",
    "b078", "b079", "b080",
    "b170", "b171", "b172",
    "b010", "b012", "b015",
    "b039", "b041", "b044",
]

# Collision child joint of every piece (the segment end); None = leaf (extent of its vertices). b000 (root, pelvis)
# runs up to the chest joint; b067 chest to the head joint.
CHILD = {
    "b000": "b067", "b067": "b140", "b140": None,
    "b078": "b079", "b079": "b080", "b080": None,
    "b170": "b171", "b171": "b172", "b172": None,
    "b010": "b012", "b012": "b015", "b015": None,
    "b039": "b041", "b041": "b044", "b044": None,
}

TIE = 1e-6          # model units: distances this close count as equal
MIN_HALF = 1.5      # GUESS: smallest half-size of any piece, model units
RADIUS_PCT = 90     # GUESS: percentile of perpendicular distance
SHRINK = 0.9        # GUESS: 10 % shrink so pieces do not poke out of the skin


def segments(world_pos, bones, child_of):
    """joint -> (a, b): a = joint position, b = its collision child joint position (None for leaves).
    world_pos rows are indexed like `bones`."""
    idx = {n: i for i, n in enumerate(bones)}
    out = {}
    for n in PHYS_BONES:
        if n not in idx:
            continue
        a = np.asarray(world_pos[idx[n]], dtype=float)
        c = child_of.get(n)
        b = np.asarray(world_pos[idx[c]], dtype=float) if c is not None and c in idx else None
        out[n] = (a, b)
    return out


def _dist_point_seg(p, a, b):
    """distance from each row of p (m,3) to segment a-b (or point a when b is None)"""
    if b is None:
        return np.linalg.norm(p - a, axis=1)
    ab = b - a
    den = float(ab @ ab)
    if den < 1e-12:
        return np.linalg.norm(p - a, axis=1)
    t = np.clip(((p - a) @ ab) / den, 0.0, 1.0)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1)


def assign(verts, segs):
    """(m,) index into list(segs) of the nearest segment for every vertex. Ties (within TIE) go to the HIGHEST index:
    a vertex past a segment's end is exactly as far from that end as from the child joint's own point, and it belongs
    to the child (segs in PHYS_BONES order: parents first). With lowest-index ties a leaf (head, hand, foot) got no
    vertices at all (ragdoll T3, first Sora compile)."""
    verts = np.asarray(verts, dtype=float).reshape(-1, 3)
    if len(verts) == 0:
        return np.zeros(0, dtype=int)
    d = np.stack([_dist_point_seg(verts, a, b) for a, b in segs.values()], axis=1)
    near = d <= d.min(axis=1, keepdims=True) + TIE
    return d.shape[1] - 1 - np.argmax(near[:, ::-1], axis=1)


def _perp_basis(axis):
    helper = np.array([1.0, 0, 0]) if abs(axis[0]) < 0.9 else np.array([0, 1.0, 0])
    u = np.cross(axis, helper)
    u /= np.linalg.norm(u)
    return u, np.cross(axis, u)


def prism(points, a, b, sides=8, min_half=MIN_HALF):
    """Closed convex prism along a->b. Leaf (b None): axis = principal axis of points, length = their extent.
    Radius = 90th percentile perpendicular distance, shrunk 10 %, at least min_half. Returns (verts, tris),
    triangles wound outward."""
    pts = np.asarray(points, dtype=float).reshape(-1, 3)
    a = np.asarray(a, dtype=float)
    if b is not None:
        b = np.asarray(b, dtype=float)
        d = b - a
        length = float(np.linalg.norm(d))
        if length < 1e-9:
            axis, lo, hi = np.array([0, 0, 1.0]), 0.0, 0.0
        else:
            axis, lo, hi = d / length, 0.0, length
        origin = a
    else:
        if len(pts) >= 2:
            c = pts.mean(axis=0)
            _, s, vt = np.linalg.svd(pts - c, full_matrices=False)
            axis = vt[0] if s[0] > 1e-9 else np.array([0, 0, 1.0])
            t = (pts - c) @ axis
            origin, lo, hi = c, float(t.min()), float(t.max())
        else:
            axis, origin, lo, hi = np.array([0, 0, 1.0]), (pts[0] if len(pts) else a), 0.0, 0.0
    if hi - lo < 2 * min_half:      # minimum length
        mid = 0.5 * (lo + hi)
        lo, hi = mid - min_half, mid + min_half
    if len(pts):
        rel = pts - origin
        perp = rel - np.outer(rel @ axis, axis)
        radius = float(np.percentile(np.linalg.norm(perp, axis=1), RADIUS_PCT)) * SHRINK
    else:
        radius = 0.0
    radius = max(radius, min_half)
    u, v = _perp_basis(axis)
    ang = 2 * np.pi * np.arange(sides) / sides
    ring = radius * (np.outer(np.cos(ang), u) + np.outer(np.sin(ang), v))
    verts = np.vstack([origin + lo * axis + ring, origin + hi * axis + ring])
    n = sides
    tris = []
    for i in range(n):
        j = (i + 1) % n
        tris += [(i, j, n + j), (i, n + j, n + i)]          # side quad
    for i in range(1, n - 1):
        tris += [(0, i + 1, i), (n, n + i, n + i + 1)]      # bottom, top fans
    tris = np.array(tris, dtype=int)
    cen = verts.mean(axis=0)                                # orient outward
    for k, (p, q, r) in enumerate(tris):
        nrm = np.cross(verts[q] - verts[p], verts[r] - verts[p])
        if nrm @ (verts[p] - cen) < 0:
            tris[k] = (p, r, q)
    return verts, tris


def phys_smd(names, parents, ref_frame, pieces):
    """SMD text of the collision pieces; every vertex 100 % on the piece's own bone"""
    tris = []
    for bone, (verts, ts) in pieces.items():
        bi = names.index(bone)
        for t in ts:
            p = [np.asarray(verts[i], dtype=float) for i in t]
            nrm = np.cross(p[1] - p[0], p[2] - p[0])
            ln = np.linalg.norm(nrm)
            nrm = nrm / ln if ln > 1e-12 else np.array([0, 0, 1.0])
            tris.append(("phys", [(bi, q, nrm, (0.0, 0.0)) for q in p]))
    return smd.write_text(names, parents, [ref_frame], tris)


# ---- joint limits (ragdoll plan Task 2) -------------------------------------------------------------------------
# Model axes used for the limits (GUESS: Source model space after FACE: x forward, y left, z up). "bend" turns about
# the left-right axis (flexion), "side" about the forward axis (abduction), "twist" about the up/limb axis.
MODEL_AXES = {"bend": (0.0, 1.0, 0.0), "side": (1.0, 0.0, 0.0), "twist": (0.0, 0.0, 1.0)}   # GUESS
AXIS_ORDER = ("bend", "side", "twist")
_HINGE_SLACK = (0.0, 0.0)   # GUESS: a hinge joint's other two axes (GMod male_07.phy knees/elbows: 0 0; s6 tune)
# Sign (right hand about the model axis, limb pointing down as in the idle rest pose): + about +left (y) swings the
# lower end backward (knee flexion), - swings it forward (elbow flexion, hip flexion). + about +forward (x) swings it
# to the left (left limb out, right limb in).
# Degrees, (min, max) per axis. All GUESS (human terms; ragdoll tune s6: hips/knees/elbows/head/ankles narrowed toward
# the ranges in GMod's models/player/group01/male_07.phy), converted to local axes from the rest rotations.
# Limits count from the REST pose (the idle frame), where KH2 Sora's knees are already bent 20 (L) / 10 (R) degrees
# and his elbows 20 (DATA: sora_body_phys.smd joint angles 160 / 170 / 160), so his legs never quite straighten.
# s6 tune round 2 tried knees 0..110, round 3 knees -12..110 / elbows -145..12 (open past rest): he still crouched
# first and settled face-down in a heap, worse than round 1 (these numbers), which ends on his back.
LIMITS = {
    "b067": {"bend": (-30, 20), "side": (-20, 20), "twist": (-20, 20)},      # GUESS chest (bends forward more)
    "b140": {"bend": (-30, 25), "side": (-25, 25), "twist": (-30, 30)},      # GUESS head/neck
    "b078": {"bend": (-90, 90), "side": (-90, 90), "twist": (-40, 40)},      # GUESS L shoulder
    "b079": {"bend": (-145, 0), "side": _HINGE_SLACK, "twist": _HINGE_SLACK},  # GUESS L elbow, one way (forearm forward = - about +left)
    "b080": {"bend": (-45, 45), "side": (-30, 30), "twist": (-30, 30)},      # GUESS L wrist
    "b170": {"bend": (-90, 90), "side": (-90, 90), "twist": (-40, 40)},      # GUESS R shoulder
    "b171": {"bend": (-145, 0), "side": _HINGE_SLACK, "twist": _HINGE_SLACK},  # GUESS R elbow, one way (forearm forward = - about +left)
    "b172": {"bend": (-45, 45), "side": (-30, 30), "twist": (-30, 30)},      # GUESS R wrist
    "b010": {"bend": (-95, 30), "side": (-10, 60), "twist": (-15, 15)},      # GUESS L hip: flexes forward 95, back 30, out 60
    "b012": {"bend": (0, 125), "side": _HINGE_SLACK, "twist": _HINGE_SLACK},  # GUESS L knee, one way
    "b015": {"bend": (-30, 30), "side": (-15, 15), "twist": (-5, 5)},        # GUESS L ankle
    "b039": {"bend": (-95, 30), "side": (-60, 10), "twist": (-15, 15)},      # GUESS R hip (mirror: out = - about forward)
    "b041": {"bend": (0, 125), "side": _HINGE_SLACK, "twist": _HINGE_SLACK},  # GUESS R knee, one way
    "b044": {"bend": (-30, 30), "side": (-15, 15), "twist": (-5, 5)},        # GUESS R ankle
}
TOTAL_MASS = 85.0   # GUESS: GMod player ragdoll
# Mass of every piece, kg out of 90 (GUESS: the split of GMod's models/player/group01/male_07.phy, s6 tune; scaled to
# TOTAL_MASS). Volume alone gave a 1.9 kg pelvis under 15 kg shins: the light root let him fold straight down.
MASS_SHARE = {
    "b000": 12.8, "b067": 24.4, "b140": 5.2,                  # GUESS pelvis, chest, head
    "b078": 3.5, "b079": 1.75, "b080": 1.05,                  # GUESS L upper arm, forearm, hand
    "b170": 3.5, "b171": 1.75, "b172": 1.05,                  # GUESS R
    "b010": 10.2, "b012": 5.0, "b015": 2.4,                   # GUESS L thigh, shin, foot
    "b039": 10.2, "b041": 5.0, "b044": 2.4,                   # GUESS R
}
INERTIA, DAMPING, ROTDAMPING = 10, 0.01, 1.5    # GUESS (= male_07.phy)
# Joint friction right after death, fading out: the fresh ragdoll keeps its pose and tips over like a GMod player,
# then goes limp. GUESS (= male_07.phy: min 1 max 400 timein 0.5 timeout 0.3 timehold 0; s6 tune round 2 tried
# in 0.2 / hold 0.3 / out 0.5: no visible change, so back to GMod's). The QC order is min max timein timehold timeout
# (DATA g3 compile, s6 tune: "1 400 0.5 0.3 0" came out as timehold 0.3 timeout 0).
ANIMATED_FRICTION = (1, 400, 0.5, 0, 0.3)
# Piece pairs that collide with each other ($jointcollide; any other pair passes through). GUESS, after male_07.phy's
# collisionrules: forearms vs thighs / chest / pelvis, the legs vs each other. Pairs that already overlap in the rest
# pose are dropped (they would shove apart the moment the ragdoll is made).
COLLIDE = [
    ("b079", "b010"), ("b079", "b039"), ("b171", "b010"), ("b171", "b039"),
    ("b079", "b067"), ("b171", "b067"), ("b079", "b000"), ("b171", "b000"),
    ("b010", "b039"), ("b012", "b041"), ("b015", "b044"), ("b015", "b041"), ("b044", "b012"),
]
_LOCAL = "xyz"


def local_axis(rest_rot, model_axis):
    """Dominant local axis of R^T @ model_axis: (axis letter, sign, share = |component| / length).
    Ties (after rounding to 9 places) go to the earlier of x, y, z."""
    v = np.asarray(rest_rot, dtype=float).T @ np.asarray(model_axis, dtype=float)
    mag = np.round(np.abs(v), 9)
    i = int(np.argmax(mag))          # first maximum: x, then y, then z
    n = float(np.linalg.norm(v))
    return _LOCAL[i], (1 if v[i] >= 0 else -1), (float(abs(v[i]) / n) if n > 0 else 0.0)


def _volume(verts, tris):
    v = np.asarray(verts, dtype=float)
    t = np.asarray(tris, dtype=int)
    return abs(float(np.einsum("ij,ij->i", v[t[:, 0]], np.cross(v[t[:, 1]], v[t[:, 2]])).sum()) / 6.0)


def masses(pieces, total=TOTAL_MASS):
    """bone -> mass: MASS_SHARE scaled to total (pieces without a share get the volume rate of the others)"""
    s = sum(MASS_SHARE.get(b, 0.0) for b in pieces)
    if s <= 0:
        vol = {b: max(_volume(v, t), 1e-9) for b, (v, t) in pieces.items()}
        return {b: total * x / sum(vol.values()) for b, x in vol.items()}
    return {b: total * MASS_SHARE.get(b, 0.0) / s for b in pieces}


def mass_bias(pieces, total=TOTAL_MASS):
    """bone -> $jointmassbias that makes studiomdl's volume split come out at masses(): it gives a piece
    total * volume * bias / sum(volume * bias) (DATA g3 compile, ragdoll T3: volume biases gave mass ~ volume^2).
    Normalised so the mean bias is 1."""
    m = masses(pieces, total)
    raw = {b: m[b] / max(_volume(v, t), 1e-9) for b, (v, t) in pieces.items()}
    mean = sum(raw.values()) / len(raw)
    return {b: x / mean for b, x in raw.items()}


def _inside(points, verts, tris, eps=1e-6):
    """bool per point: inside the closed convex mesh (outward-wound tris)"""
    v = np.asarray(verts, dtype=float)
    t = np.asarray(tris, dtype=int)
    n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    ok = np.linalg.norm(n, axis=1) > 1e-12
    n, p0 = n[ok], v[t[ok, 0]]
    d = np.einsum("pk,fk->pf", np.asarray(points, dtype=float), n) - np.einsum("fk,fk->f", p0, n)[None]
    return (d <= eps * np.linalg.norm(n, axis=1)[None]).all(axis=1)


def _samples(verts, tris):
    v = np.asarray(verts, dtype=float)
    t = np.asarray(tris, dtype=int)
    edges = np.vstack([(v[t[:, i]] + v[t[:, (i + 1) % 3]]) / 2 for i in range(3)])
    return np.vstack([v, edges, v[t].mean(axis=1), v.mean(axis=0, keepdims=True)])


def overlap(pa, pb):
    """True when two convex pieces (verts, tris) overlap: a sample (vertices, edge middles, face and body centres) of
    one lies inside the other"""
    return bool(_inside(_samples(*pa), *pb).any() or _inside(_samples(*pb), *pa).any())


def collide_pairs(pieces, log=None):
    """COLLIDE pairs of pieces that exist and do not overlap in the rest pose"""
    out = []
    for a, b in COLLIDE:
        if a not in pieces or b not in pieces:
            continue
        if overlap(pieces[a], pieces[b]):
            if log is not None:
                log(f"phys collide {a} {b}: overlap at rest, left out")
            continue
        out.append((a, b))
    return out


def qc_block(smd_name, rest_rots, pieces, log=None):
    """$collisionjoints text. rest_rots: bone -> 3x3 rotation (local to model). log(msg) gets the chosen local axis
    of every joint axis whose share is < 0.9 (Review Focus 3)."""
    out = [f'$collisionjoints "{smd_name}" {{',
           f"    $mass {TOTAL_MASS:g}",
           f"    $inertia {INERTIA:g}", f"    $damping {DAMPING:g}", f"    $rotdamping {ROTDAMPING:g}",
           f'    $rootbone "{PHYS_BONES[0]}"']
    for bone in PHYS_BONES[1:]:
        if bone not in pieces:
            continue
        rot = np.asarray(rest_rots.get(bone, np.eye(3)), dtype=float)
        used = set()
        for key in AXIS_ORDER:
            lo, hi = LIMITS[bone][key]
            ax, sign, share = local_axis(rot, MODEL_AXES[key])
            if ax in used:      # two model axes on one local axis: take the best unused one, deterministically
                v = np.abs(rot.T @ np.asarray(MODEL_AXES[key], dtype=float))
                ax = next(a for a in sorted(_LOCAL, key=lambda a: (-round(v[_LOCAL.index(a)], 9), _LOCAL.index(a)))
                          if a not in used)
                sign = 1 if (rot.T @ np.asarray(MODEL_AXES[key], dtype=float))[_LOCAL.index(ax)] >= 0 else -1
                share = float(v[_LOCAL.index(ax)] / max(np.linalg.norm(v), 1e-12))
            used.add(ax)
            if share < 0.9 and log is not None:
                log(f"phys joint {bone} {key} -> local {ax} sign {sign:+d} share {share:.2f}")
            a, b = (lo, hi) if sign > 0 else (-hi, -lo)
            a, b = a + 0.0, b + 0.0     # no "-0" in the QC
            out.append(f'    $jointconstrain "{bone}" {ax} limit {a:g} {b:g} 0')
    # studiomdl splits $mass by volume x bias (floor 1 kg a piece): the bias turns that into masses() (s6 tune)
    for bone, x in mass_bias(pieces).items():
        out.append(f'    $jointmassbias "{bone}" {x:.4f}')
    out.append("    $animatedfriction " + " ".join(f"{x:g}" for x in ANIMATED_FRICTION))
    for a, b in collide_pairs(pieces, log=log):
        out.append(f'    $jointcollide "{a}" "{b}"')
    out.append("}")
    return "\n".join(out) + "\n"
