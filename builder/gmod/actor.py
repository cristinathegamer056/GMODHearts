"""A KH2 actor that is not Sora (a boss) -> GMod models of its own (plan 3 Task 2; from the summon / boss spikes' actor.py).

  bake     Build-KH2 step boss_<name> -> <bake>/out/boss/<name>/{model,pose,motion,skel.txt} (+ pose_2 / motion_2: the
           second motion set, motion_hook 161: its own slots only) - sorabake's SKRG / SKRP / SKRM, as Sora's
  models   models/kh2sora/boss/<name>.mdl (+ <name>_2.mdl when 128 bones are not enough: bonemerged on the first),
           materials/models/kh2sora/boss_<name>_t<n>.*; sequences p<slot, 3 digits> for every set-1 slot and
           p<slot>_161 for set 2's own (seq_name), 60 fps, once-through (the entity sets the cycle).
  scale    KH2 animates bone scale; a Source bone carries none (compile.py makes each matrix orthonormal), so a part KH2
           shrinks would stay full size. A weighted bone whose three axes are all under ZERO_SCALE at a frame is hidden
           there: its triangles go to a bodygroup ("hide<n>": the part, or blank) that scaleparts.events turns off on
           those frames. Any other scale off the reference pose's by more than SOFT_EPS is listed in scaleparts.soft (frame
           ranges) with one WARNING line: Source cannot show it (the reference pose's scale stays in the mesh).
           boss/mobs.py SHRINKS (the Creeper): it changes its shape by its bones' scale, 20 of its 24 go under ZERO_SCALE while the others make the blade. Nothing is hidden there: a
           triangle between a small bone and a big one closes the shape. All of it is soft, down to LEAST
  parts    what a script shows and hides by its number (boss/roster.py `switched`; skrg.Group.part) is a bodygroup "part<n>" in each model that has some of it:
           scaleparts.parts = {n = {{model, part, bodygroup}, ..}}, 0 = shown, 1 = off, all shown at first. What has the lowest number in a model is its body: bodygroup
           0 when it can go too. A boss without `switched`: one mesh, no `parts`
  check    tools/actor_check.py <bake>/out/boss/<name> <addon>: every vertex of the compiled models per frame vs the bake.
Output is KH2-derived: git-ignored, never commit.
"""
import json
import os

import numpy as np

from boss import mobs, roster  # noqa: E402  (builder/ is on sys.path: hdtex wants it there too)

from . import combatdata, hdtex, qc, scalekeys, skel, skrg, skrp, smd, textures

MAX_BONES = 128      # Source's limit per model (builder/gmod/split.py)
ZERO_SCALE = 0.1     # GUESS: a part KH2 shrinks under 10 % on every axis is "hidden" (research s16 counted b212's 29
                     # frames at this line); measured on Roxas: his hidden parts sit at 0.001 (DATA pose_2.bin)
LEAST = 0.001        # ours: the smallest factor of a SHRINKS one (1 m = 1 mm): a bone scaled to exactly 0 has no directions left for its light
SOFT_EPS = 0.01      # scale off the reference by more than 1 % = shown wrong in Source (compile.scale_keys' line)
SECTION_FRAMES = (30, 100000)   # studiomdl `$sectionframes`: no sections (qc.text: a still bone far out = half-float steps; p242)
SET2 = 161           # the second motion set's key (motion_hook 161, gen motion_sets[161]; DATA B_EX390 mset entry 161)


def seq_name(slot, set_id=1):
    return f"p{slot:03d}" if set_id == 1 else f"p{slot:03d}_{set_id}"


def _poses(bake_dir):
    out = {1: skrp.Pose(os.path.join(bake_dir, "pose.bin"))}
    p2 = os.path.join(bake_dir, "pose_2.bin")
    if os.path.isfile(p2):
        out[SET2] = skrp.Pose(p2)
    return out


def _loops(bake_dir, set_id):
    p = os.path.join(bake_dir, "motion.bin" if set_id == 1 else "motion_2.bin")
    return combatdata.skrm_slots(p) if os.path.isfile(p) else {}


def links(mdl):
    """[(bone, weight)] per vertex (every influence; KH2 Roxas: 1 or 2 per vertex, DATA bake)"""
    first = np.concatenate([[0], np.cumsum(mdl.verts["n"])]).astype(int)
    return [[(int(b), float(p[3])) for b, p in zip(mdl.infl["b"][a:z], mdl.infl["p"][a:z])] for a, z in zip(first, first[1:])]


def read_info(bake_dir, name=None):
    """{name, bones, meshes, seqs {seq: GFR}, keys {seq: (set, slot)}, loops {seq: loop GFR}, parents, weights (influences
    per bone), tri_bones}. Bones past skel.txt are sorabake's empty weapon chain (no parent, no weight)"""
    f = lambda n: os.path.join(bake_dir, n)   # noqa: E731
    mdl, poses = skrg.read(f("model.bin")), _poses(bake_dir)
    sk = skel.read(f("skel.txt"))
    if any(p.n_bones != mdl.n_bones for p in poses.values()) or len(sk.parents) > mdl.n_bones:
        raise ValueError(f"{bake_dir}: model {mdl.n_bones} bones, poses {[p.n_bones for p in poses.values()]}, "
                         f"skel.txt {len(sk.parents)}")
    lk = links(mdl)
    tris = mdl.idx.reshape(-1, 3)
    keys = {seq_name(s, k): (k, s) for k, p in sorted(poses.items()) for s in sorted(p.dir)}
    loops = {k: _loops(bake_dir, k) for k in poses}
    return {"name": name or os.path.basename(os.path.normpath(bake_dir)), "bones": mdl.n_bones, "meshes": len(mdl.groups),
            "seqs": {n: poses[k].dir[s][0] - 1 for n, (k, s) in keys.items()}, "keys": keys,
            "loops": {n: loops[k][s]["loop"] if s in loops[k] else 0 for n, (k, s) in keys.items()},
            "parents": list(sk.parents) + [-1] * (mdl.n_bones - len(sk.parents)),
            "weights": np.bincount(mdl.infl["b"], minlength=mdl.n_bones).tolist(),
            "tri_bones": sorted({tuple(sorted({b for v in t for b, _ in lk[int(v)]})) for t in tris})}


def _chain(parents, b):
    out = []
    while b >= 0:
        out.append(b)
        b = parents[b]
    return out


def parent_in(parents, bones, b):
    """the nearest ancestor of b in the set bones (-1: none)"""
    return next((a for a in _chain(parents, b)[1:] if a in bones), -1)


def plan(info, max_bones=MAX_BONES):
    """[{model, bones}]: one model, or two. Bones with no weight and no weighted bone below them are dropped. Over max_bones
    every weightless bone but the root goes too, its children hang on the next bone above (parent_in): the bake holds every
    bone's model matrix per frame, so the pose at each frame stays exact. Still over: split. Model 2 takes the smallest whole
    subtree that brings model 1 to max_bones, plus its ancestors (and those of every body bone a seam triangle uses); it is
    bonemerged on model 1. No single subtree does it (Sephiroth: 223 bones; wing, hair and coat are each too small): several, one
    after the other, each time the one after which the fewest bones are in both models. ValueError when that does not do either"""
    parents, name = info["parents"], info["name"]
    keep = set()
    for b, w in enumerate(info["weights"]):
        if w:
            keep.update(_chain(parents, b))
    if len(keep) <= max_bones:
        return [{"model": name, "bones": sorted(keep)}]
    keep = {b for b in keep if info["weights"][b] or parents[b] < 0}
    if len(keep) <= max_bones:
        return [{"model": name, "bones": sorted(keep)}]
    parents = [parent_in(parents, keep, b) for b in range(len(parents))]
    sub = {b: set() for b in keep}
    for b in keep:
        for a in _chain(parents, b):
            sub[a].add(b)
    for r in sorted(keep, key=lambda b: (len(sub[b]), b)):
        own = sub[r]
        if len(keep) - len(own) > max_bones:
            continue
        second = set(_chain(parents, r)) | own
        for t in info.get("tri_bones", ()):
            if own & set(t):
                for b in t:
                    second.update(_chain(parents, b))
        if len(second) <= max_bones:
            return [{"model": name, "bones": sorted(keep - own)}, {"model": f"{name}_2", "bones": sorted(second)}]
    touch = {b: set() for b in keep}
    for t in info.get("tri_bones", ()):
        for b in t:
            touch[b].update(t)
    full = lambda own: own | {a for b in own for a in _chain(parents, b)} | {a for b in own for c in touch[b] for a in _chain(parents, c)}   # noqa: E731
    own = set()
    while len(keep) - len(own) > max_bones:
        best = None
        for r in sorted(keep):
            new = own | sub[r]
            if new == own or parents[r] < 0:
                continue
            second = full(new)
            if len(second) <= max_bones:
                gain, cost = len(new) - len(own), len(second) - len(new)
                k = (cost / len(new), -gain, r)
                if best is None or k < best[0]:
                    best = (k, new)
        if best is None:
            raise ValueError(f"{name}: {len(keep)} bones fit no split into two models of {max_bones} ({len(keep) - len(own)} + {len(full(own))} at best)")
        own = best[1]
    return [{"model": name, "bones": sorted(keep - own)}, {"model": f"{name}_2", "bones": sorted(full(own))}]


def bind_pose(bake_dir, name, n_bones, kh2=None):
    """(n_bones, 4, 4) KH2 bind model matrices from the boss's own .mdlx in the build's KH2 extract (<build>.work/kh2/<pkg>/
    original/obj/<obj>.mdlx, <name>.json obj / pkg; kh2 = another extract root), bones past the .mdlx's = None rows; None when
    the file is not there"""
    from . import roxas   # the .mdlx bone reader (DATA layout: BAR entry type 4, 64-byte bones)
    jp = os.path.join(bake_dir, f"{name}.json")
    if not os.path.isfile(jp):
        return None
    with open(jp, encoding="utf-8") as f:
        src = json.load(f)
    root = kh2 or os.path.normpath(os.path.join(bake_dir, "..", "..", "..")).rstrip("\\/") + ".work/kh2"
    path = os.path.join(root, src["pkg"], "original", "obj", src["obj"] + ".mdlx")
    if not os.path.isfile(path):
        return None
    with open(path, "rb") as f:
        _parents, bind = roxas.read_bones(f.read())
    out = np.full((n_bones, 4, 4), np.nan)
    out[:min(n_bones, len(bind))] = bind[:n_bones]
    return out


def reference(bake_dir, name, mdl, ref_k, log=print, kh2=None):
    """the models' reference: (skeleton (n, 4, 4) KH2 model matrices, mesh points (verts, 3) KH2 cm, what it is).
    KH2 skins a vertex as sum M_i p_i, p_i its own weighted point in each bone; Source as sum w_i B_i(t) Bref_i^-1 v with one
    point v. Both agree on every frame only if the p_i / w_i meet in one point at the reference: they do at KH2's bind pose
    (Roxas: 43 two-bone vertices, 0.0000 cm apart; 5 cm apart at p000 frame 0, which cost up to 1 cm on other frames). So the
    skeleton = the bind pose's rotations / places, and each point keeps the scale its bone has at ref_k (the stretch S of
    ref_k = U S, in the bone's axes): v = sum_i U(bind_i) [S_i p_i]. Frames whose scale = ref_k's are then exact.
    No .mdlx (or a bone it lacks): that bone's reference is ref_k (exact for one-bone vertices only), one line"""
    bind = bind_pose(bake_dir, name, mdl.n_bones, kh2)
    u_ref = skel.orthonormal(ref_k)
    stretch = np.einsum("bji,bjk->bik", u_ref[:, :3, :3], ref_k[:, :3, :3])       # U^T M
    if bind is None:
        log(f"boss {name}: no .mdlx in the build's KH2 extract: reference = {seq_name(0)} frame 0 (two-bone vertices inexact)")
        skel_m, what = np.array(ref_k), "frame0"
    else:
        skel_m = np.where(np.isnan(bind), u_ref, skel.orthonormal(np.nan_to_num(bind)))
        what = "bind"
    ub = skel.orthonormal(skel_m)
    p = mdl.infl["p"].astype(np.float64)
    b = mdl.infl["b"]
    loc = np.einsum("nij,nj->ni", stretch[b], p[:, :3])                             # S_i p_i (weighted)
    pos = np.einsum("nij,nj->ni", ub[b][:, :3, :3], loc) + ub[b][:, :3, 3] * p[:, 3:4]
    out = np.zeros((len(mdl.verts), 3))
    np.add.at(out, np.repeat(np.arange(len(mdl.verts)), mdl.verts["n"]), pos)
    return skel_m, out, what


def _ranges(mask):
    """[[first, last], ..] inclusive frame runs where mask is set"""
    out, a = [], None
    for t, v in enumerate(list(mask) + [False]):
        if v and a is None:
            a = t
        elif not v and a is not None:
            out.append([a, t - 1])
            a = None
    return out


def analyse(bake_dir, name, log=print):
    """the bake -> {info, parts, mdl, links, frames {seq: (n, bones, 4, 4)}, ref (set, slot, frame), ref_k, tris [(group,
    tri, model index, hide group id or 0, or -1 - n: the switched part n)], base [each model's body part], scaleparts}. ValueError: a part hidden in the reference pose"""
    info = read_info(bake_dir, name)
    parts = plan(info)
    mdl, poses = skrg.read(os.path.join(bake_dir, "model.bin")), _poses(bake_dir)
    lk = links(mdl)
    seqs = list(info["keys"].items())
    ref = (1, 0 if 0 in poses[1].dir else min(poses[1].dir), 0)
    frames = {n: poses[k].slot(s) for n, (k, s) in seqs}
    ref_k = frames[seq_name(ref[1])][ref[2]]
    weighted = [b for b, w in enumerate(info["weights"]) if w]
    ref_ax = np.linalg.norm(ref_k[weighted, :3, :3], axis=-2)                # (wb, 3) axis lengths
    if (ref_ax.max(axis=1) < ZERO_SCALE).any():
        bad = [weighted[i] for i in np.where(ref_ax.max(axis=1) < ZERO_SCALE)[0]]
        raise ValueError(f"{name}: bones {bad} are hidden (scale < {ZERO_SCALE}) in the reference pose {seq_name(ref[1])} "
                         f"frame {ref[2]}: their mesh would be a point")
    hidden, soft = {}, {}
    for n, _ in seqs:
        ax = np.linalg.norm(frames[n][:, weighted, :3, :3], axis=-2)         # (frames, wb, 3)
        hid = ax.max(axis=2) < (ZERO_SCALE if name not in mobs.SHRINKS else 0)
        ratio = ax / ref_ax[None]
        off = (np.abs(ratio - 1).max(axis=2) > SOFT_EPS) & ~hid
        for i, b in enumerate(weighted):
            if hid[:, i].any():
                hidden.setdefault(b, {})[n] = hid[:, i]
            if off[:, i].any():
                r = ratio[off[:, i], i]
                runs = _ranges(off[:, i])
                a0, a1 = runs[0][0], runs[-1][1]
                # plan 3 Task 3: per-frame ManipulateBoneScale factors over the soft span, given back in game (D-T7-1)
                keys = scalekeys.ratio(frames[n][a0:a1 + 1, b], ref_k[b])
                if name in mobs.SHRINKS:
                    keys = np.maximum(keys, LEAST)
                soft.setdefault(n, {})[f"b{b:03d}"] = {"min": round(float(r.min()), 4), "max": round(float(r.max()), 4),
                                                       "frames": runs, "from": a0,
                                                       "f": [round(float(v), 4) for v in keys.reshape(-1)]}
    # bones that hide on the same frames of every sequence: one pattern
    pattern, pats = {}, []
    for b in sorted(hidden):
        key = tuple((n, hidden[b][n].tobytes() if n in hidden[b] else b"") for n, _ in seqs)
        if key not in pats:
            pats.append(key)
        pattern[b] = pats.index(key)
    sets = [set(p["bones"]) for p in parts]
    tris = []
    for g in mdl.groups:
        for t in mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(np.int64):
            bs = {b for v in t for b, _ in lk[int(v)]}
            where = min(i for i, s in enumerate(sets) if bs <= s)
            hp = next((pattern[b] for b in sorted(bs) if b in pattern), None)
            tris.append((g, t, where, hp))
    # a hide group per (pattern, model) that has triangles; bodygroup index = 1 + its place among the model's groups
    gid, groups = {}, {}
    for _, _, where, hp in tris:
        if hp is not None and (hp, where) not in gid:
            gid[(hp, where)] = None
    for k, (hp, where) in enumerate(sorted(gid, key=lambda x: (x[1], x[0])), 1):
        gid[(hp, where)] = k
        mname = "boss/" + parts[where]["model"]
        groups[k] = {"name": f"hide{k}", "model": mname, "part": where + 1,
                     "bodygroup": 1 + sum(1 for g in groups.values() if g["model"] == mname),
                     "bones": sorted(b for b, p in pattern.items() if p == hp and b in sets[where])}
    tris = [(g, t, where, gid[(hp, where)] if hp is not None else 0) for g, t, where, hp in tris]
    for k, (hp, where) in [(v, kk) for kk, v in gid.items()]:
        if not any(w == where and h == 0 for _, _, w, h in tris):
            raise ValueError(f"{name}: every triangle of {parts[where]['model']} is in hide group {k}: no body left")
    rep = {hp: next(b for b in sorted(pattern) if pattern[b] == hp) for hp in set(pattern.values())}
    events = {}
    for n, (k, s) in seqs:
        ev = {}
        prev = {}
        for (hp, where), g in sorted(gid.items(), key=lambda x: x[1]):
            on = ~hidden[rep[hp]][n] if n in hidden[rep[hp]] else np.ones(len(frames[n]), bool)
            for t in range(len(on)):
                if t == 0 or bool(on[t]) != prev[g]:
                    ev.setdefault(t, []).append([g, bool(on[t])])
                prev[g] = bool(on[t])
        events.setdefault(k, {})[s] = ev
    sp = {"v": 1, "ref": [ref[0], ref[1], ref[2]], "models": ["boss/" + p["model"] for p in parts], "groups": groups,
          "events": events.get(1, {}), "soft": {}, "sets": {}}
    for n, (k, s) in seqs:
        if n in soft:
            (sp["soft"] if k == 1 else sp["sets"].setdefault(k, {}).setdefault("soft", {}))[s] = soft[n]
    for k in events:
        if k != 1:
            sp["sets"].setdefault(k, {})["events"] = events[k]
            sp["sets"][k].setdefault("soft", {})
    for k, g in groups.items():
        off = [n for n, _ in seqs if any(hidden[b].get(n, np.zeros(1, bool)).any() for b in g["bones"])]
        log(f"boss {name}: scale-to-zero part {g['name']} ({g['model']} bodygroup {g['bodygroup']}): bones {g['bones']}, "
            f"off in {off}")
    if soft:
        per = {}
        for n, d in soft.items():
            for b, r in d.items():
                lo, hi, c = per.get(b, (9.0, 0.0, 0))
                per[b] = (min(lo, r["min"]), max(hi, r["max"]), c + 1)
        log(f"WARNING boss {name}: bone scale left out on {len(per)} bones (Source cannot scale a bone; scaleparts.soft "
            "lists the frames): " + ", ".join(f"{b} x{lo:g}-{hi:g} in {c} seqs" for b, (lo, hi, c) in sorted(per.items())))
    switch = set(roster.switched(name))
    base = [min((g.part for g, _, w, _ in tris if w == i), default=0) for i in range(len(parts))]   # (Xaldin has nothing but numbered parts)
    if switch:
        both = sorted({(g.part, tuple(groups[h]["bones"])) for g, _, w, h in tris if h and g.part in switch})
        if both:
            raise ValueError(f"{name}: part {both[0][0]} is switched and shrinks to nothing: bones {list(both[0][1])}")
        tris = [(g, t, w, -1 - g.part if h == 0 and g.part in switch and g.part != base[w] else h) for g, t, w, h in tris]
        if any(not any(w == i and h == 0 for _, _, w, h in tris) for i in range(len(parts))):
            raise ValueError(f"{name}: no body left beside its switched parts")
        sp["parts"] = {}
        for i, p in enumerate(parts):
            n0 = 1 + sum(1 for g in groups.values() if g["part"] == i + 1)
            rows = ([(base[i], 0)] if base[i] in switch else []) + [(n, n0 + k) for k, n in enumerate(sorted({-1 - h for _, _, w, h in tris if w == i and h < 0}))]
            for n, bg in rows:
                sp["parts"].setdefault(n, []).append({"model": "boss/" + p["model"], "part": i + 1, "bodygroup": bg})
    skel_m, mesh, what = reference(bake_dir, name, mdl, ref_k, log=log)
    return {"base": base, "info": info, "parts": parts, "mdl": mdl, "links": lk, "frames": frames, "ref": ref, "ref_k": ref_k,
            "ref_skel": skel_m, "ref_mesh": mesh, "ref_what": what,
            "tris": tris, "scaleparts": sp}


def prepare(args, bake_dir, name, log=print):
    """SMD / QC / TGA / VMT of the boss's models -> (job for compile.compile_jobs (form "boss_<name>"), scaleparts with
    `scale` (units per KH cm)). args: scale, work, out"""
    from . import compile as gc
    a = analyse(bake_dir, name, log=log)
    info, parts, lk, tris = a["info"], a["parts"], a["links"], a["tris"]
    mdl = hdtex.swap(a["mdl"], "boss_" + name, hdtex.source(args.bake), log)   # the PC version's sharper pictures
    parents = info["parents"]
    scale, work = args.scale, args.work
    log(f"boss {name}: {info['bones']} bones ({sum(1 for w in info['weights'] if w)} with vertices), {info['meshes']} meshes, "
        f"{len(info['seqs'])} sequences; models {[(p['model'], len(p['bones'])) for p in parts]}")
    seq_s = {n: gc.source_mats(fr, scale) for n, fr in a["frames"].items()}
    ref_s = gc.source_mats(a["ref_skel"], scale)
    pos = gc.source_points(a["ref_mesh"], scale)
    idx = np.array([t for _, t, _, _ in tris])
    flip = float(np.einsum("ij,ij->i", pos[idx[:, 0]], np.cross(pos[idx[:, 1]], pos[idx[:, 2]])).sum()) < 0
    if flip:   # SMD: counter-clockwise seen from outside
        tris = [(g, t[[0, 2, 1]], w, h) for g, t, w, h in tris]
    vn = gc.vertex_normals(pos, np.array([t for _, t, _, _ in tris]))
    uv = lambda v: (float(mdl.verts["u"][v]), 1.0 - float(mdl.verts["v"][v]))   # noqa: E731
    sub = os.path.join(work, "boss")
    os.makedirs(os.path.join(sub, "anims"), exist_ok=True)
    groups = a["scaleparts"]["groups"]
    job, mats = {"qcs": [], "models": [], "tex": [], "form": f"boss_{name}"}, set()
    tag = f"boss_{name}"
    for i, p in enumerate(parts):
        bones, node = p["bones"], {b: k for k, b in enumerate(p["bones"])}
        sp = gc.node_list(bones, lambda b: parent_in(parents, node, b))
        names = [f"b{b:03d}" for b in bones]

        def tri_rows(sel):
            out = []
            for g, t, _, _ in sel:
                lit = g.part in roster.lit(name)
                m = gc.material(g, tag) + ("_lit" if lit else "")
                mats.add((m, g.tex, bool(g.attr & skrg.ATTR_ALPHA), lit))
                out.append((m, [([(node[b], w) for b, w in lk[int(v)]], pos[v], vn[v], uv(int(v))) for v in t]))
            return out

        def put(rel, ms, t=None):
            with open(os.path.join(work, rel), "w", encoding="ascii", newline="\n") as f:
                f.write(smd.write_text(names, sp, gc.frames_for(ms, bones, sp), t))

        model = p["model"]
        put(f"boss/{model}.smd", ref_s[None], tri_rows([x for x in tris if x[2] == i and x[3] == 0]))
        bgs = []
        for k, g in sorted(groups.items()):
            if g["part"] == i + 1:
                rel = f"boss/{model}_{g['name']}.smd"
                put(rel, ref_s[None], tri_rows([x for x in tris if x[2] == i and x[3] == k]))
                bgs.append((g["name"], rel))
        for n in sorted({-1 - x[3] for x in tris if x[2] == i and x[3] < 0}):
            rel = f"boss/{model}_part{n}.smd"
            put(rel, ref_s[None], tri_rows([x for x in tris if x[2] == i and x[3] == -1 - n]))
            bgs.append((f"part{n}", rel))
        seqs = []
        for n, ms in seq_s.items():
            rel = f"boss/anims/{model}_{n}.smd"
            put(rel, ms)
            seqs.append((n, rel))
        qcp = os.path.join(work, f"boss_{model}.qc")
        with open(qcp, "w", encoding="ascii", newline="\n") as f:
            f.write(qc.text(f"kh2sora/boss/{model}.mdl", f"boss/{model}.smd", seqs, keep=names, bodygroups=bgs,
                            sectionframes=SECTION_FRAMES, body_off=a["base"][i] in roster.switched(name)))
        job["qcs"].append(qcp)
        job["models"].append((f"boss/{model}", bones))
        log(f"boss/{model}: {len(bones)} bones, {sum(1 for x in tris if x[2] == i)} tris "
            f"({', '.join(f'{n} {sum(1 for x in tris if x[2] == i and x[3] == k)}' for k, n in [(k, g['name']) for k, g in groups.items() if g['part'] == i + 1]) or 'no hide groups'}), "
            f"{len(seqs)} sequences -> {qcp}")
    matdir = os.path.join(args.out, "materials", "models", "kh2sora")
    os.makedirs(matdir, exist_ok=True)
    for t in sorted({t for _, t, _, _ in mats}):
        gc.write_texture(work, f"{tag}_t{t}", mdl.textures[t])
        job["tex"].append(f"{tag}_t{t}")
    for m, t, alpha, lit in sorted(mats):
        with open(os.path.join(matdir, f"{m}.vmt"), "w", encoding="ascii", newline="\n") as f:
            f.write(textures.vmt(f"models/kh2sora/{tag}_t{t}", alpha, lit=lit))
    sp = dict(a["scaleparts"], scale=scale, mesh=a["ref_what"])
    return job, sp
