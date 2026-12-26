"""KH2's skateboard for Garry's Mod (addon core/board.lua, cl_board.lua): <bake>/out/board (step `board`, builder/deck) ->

  sequences()    the 14 motions with Sora on it for his own body models (compile.build; the names = Board.MODES), roxas_poses() Roxas' own for his hair and clothes,
                 faces() what they say of his eyes and mouth (face.py). The world costumes play the body's ($includemodel). No Drive Form: KH2 has none there
  prepare()      models/kh2sora/board.mdl: 8 bones, the same names (its own motion of each) and board_parked, origin and scale as the body's, so both stand at one place;
                 skins in the order of roster.DECKS, materials board_<deck>. gen/board.lua, sound/kh2sora_board/<number>.wav
  gen/board.lua  { v = 1, decks = { <key> = true, .. }, sounds = { roll = file, [number] = file, .. }, at = { <mode> = { { GFR, number }, .. }, .. },
                   loop = { <mode> = the GFR from which on it rolls }, steps = { <mode> = { GFR, .. } } }      files below sound/ ; numbers are KH2's in se334
KH2 has one mesh in eight files (compared here: a file with another is left out). Its wheels do not turn in any motion (DATA: an axle is one bone and stands still in
it; nothing moves on the picture). A deck the build lacks shows another one's picture, so that the numbers stay.

Optional: a bake without the step's files = no board and not a word (its step has said it); files that do not fit = one WARNING. Sora then rides in the motions of his
jump and run (core/animpick.lua FALLBACK).
"""
import json
import os
import shutil
import struct

import numpy as np

from deck import roster

from . import hdtex, huddata, qc, skel, skrg, skrp, smd, textures

MODEL, FORM = "board", "board"
SOUND = "kh2sora_board"
OWN = 8             # its bones; behind them sorabake puts an unused Keyblade
QUICK = tuple(roster.MODES)      # these have the cross-fade of 4 GFR too (EXE: pushing off -> rolling)


def path(bake, name):
    return os.path.join(bake, "out", "board", name)


def _poses(p, n_bones, more=0):
    """{name: poses} of a rider's file; ValueError when they are not what the game's list says"""
    pose = skrp.Pose(p)
    if pose.n_bones != n_bones if not more else pose.n_bones < n_bones:
        raise ValueError(f"{p} has {pose.n_bones} bones, not {n_bones}")
    wrong = [n for n, (s, frames, _b) in roster.MODES.items() if pose.dir.get(s, (0,))[0] != frames + 1]
    if wrong:
        raise ValueError(f"{p}: {', '.join(wrong)}: not there or of another length")
    return {n: pose.slot(s) for n, s in roster.SLOT.items()}


def _riders(bake, name, n_bones, log, what, more=0):
    p = path(bake, name)
    if not os.path.isfile(p):
        return {}
    try:
        return _poses(p, n_bones, more)
    except (ValueError, struct.error, IndexError) as e:   # cut off or damaged: never the whole convert
        log(f"WARNING board: {e}: {what}")
        return {}


def sequences(bake, n_bones, log=print):
    """{name: (poses, n_bones, 4, 4) column-form model matrices} | {}"""
    out = _riders(bake, "pose.bin", n_bones, log, "on the skateboard Sora has the motions of his run and jump")
    if out:
        log(f"board: {len(out)} sequences, {sum(map(len, out.values()))} poses")
    return out


def roxas_poses(bake, n_bones, log=print):
    return _riders(bake, "roxas_pose.bin", n_bones, log, "Roxas' hair and clothes only swing on the skateboard", more=1)


def _triggers(bake):
    with open(path(bake, "triggers.json"), encoding="ascii") as f:
        t = json.load(f)
    if t.get("v") != 1 or set(t["modes"]) != set(roster.MODES):
        raise ValueError("triggers.json of another version")
    return t["modes"]


def faces(bake):
    """{sequence: [(a, b, script)]} for the face table"""
    try:
        return {n: [tuple(f) for f in m["face"]] for n, m in _triggers(bake).items() if m["face"]} if os.path.isfile(path(bake, "pose.bin")) else {}
    except (OSError, ValueError, KeyError, TypeError):
        return {}


def _sounds(args, log):
    """-> {number: file below sound/}"""
    d, out = os.path.join(args.out, "sound", SOUND), {}
    shutil.rmtree(d, ignore_errors=True)
    p = path(args.bake, "sounds.json")
    if not os.path.isfile(p):
        log("board: no sounds in this bake")
        return out
    with open(p, encoding="ascii") as f:
        files = json.load(f)["files"]
    os.makedirs(d, exist_ok=True)
    for n, name in sorted(files.items(), key=lambda x: int(x[0])):
        src = path(args.bake, os.path.basename(name))
        if os.path.isfile(src):
            shutil.copyfile(src, os.path.join(d, "%d.wav" % int(n)))
            out[int(n)] = f"{SOUND}/{int(n)}.wav"
    return out


def _decks(bake, log):
    """{deck: its mesh and picture}, all of one mesh"""
    out, first = {}, None
    for k in roster.DECKS:
        p = path(bake, k + "_model.bin")
        if not os.path.isfile(p):
            continue
        try:
            m = hdtex.swap(skrg.read(p), "deck_" + k, hdtex.source(bake), log)   # the PC version's sharper picture
            if len(m.textures) != 1 or not len(m.idx) or int(m.infl["b"].max()) >= OWN:
                raise ValueError("not a skateboard's mesh")
            if first is not None and not (np.array_equal(m.verts, first.verts) and np.array_equal(m.infl, first.infl) and np.array_equal(m.idx, first.idx)):
                raise ValueError("another mesh than the other decks'")
        except (ValueError, struct.error, IndexError) as e:
            log(f"WARNING board: the deck {k} is left out: {e}")
            continue
        first = first or m
        out[k] = m
    if not out:
        raise ValueError("no deck")
    return out


def _qc(seqs, names, stems):
    t = qc.text(f"kh2sora/{MODEL}.mdl", f"{MODEL}.smd", seqs, keep=names, surfaceprop="wood", quick=QUICK).replace("$illumposition 0 0 32", "$illumposition 0 0 8")
    return t + '$texturegroup "decks"\n{\n' + "".join('\t{ "%s" }\n' % s for s in stems) + "}\n"


def prepare(args, log=print):
    """SMD / QC / TGA / VMT, the sounds, gen/board.lua -> compile_jobs' job"""
    from . import compile as c   # (it imports this file)
    remove(args.out)
    modes, decks = _triggers(args.bake), _decks(args.bake, log)
    pose = skrp.Pose(path(args.bake, "board_pose.bin"))
    parents = list(skel.read(path(args.bake, "skel.txt")).parents)
    frames = {roster.PARKED[0]: pose.slot(roster.PARKED[1])}
    for n, (s, length, _back) in roster.MODES.items():
        frames[n] = pose.slot(s - roster.OWN)
        if len(frames[n]) != length + 1:
            raise ValueError(f"{n}: {len(frames[n]) - 1} GFR, not {length}")
    mdl = next(iter(decks.values()))
    if len(parents) != OWN or pose.n_bones < OWN:
        raise ValueError(f"{len(parents)} bones, not {OWN}")
    ref, bone = frames[roster.PARKED[0]][0], skrg.main_bone(mdl)
    keep = set()
    for b in np.unique(bone):       # his bones with corners and those they hang on
        b = int(b)
        while b >= 0:
            keep.add(b)
            b = parents[b]
    bones = sorted(keep)
    node, sp, names = {b: i for i, b in enumerate(bones)}, c.node_list(bones, lambda b: parents[b]), [f"b{b:03d}" for b in bones]
    pos = c.source_points(skrg.positions(mdl, ref), args.scale)
    tris = [t for g in mdl.groups for t in mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(np.int64)]
    if c.signed_volume(pos, np.array(tris)) < 0:       # SMD: counter-clockwise seen from outside
        tris = [t[[0, 2, 1]] for t in tris]
    vn = c.vertex_normals(pos, np.array(tris))
    stems = {k: f"{MODEL}_{k}" for k in decks}
    fallback = stems[next(iter(decks))]
    skins = [stems.get(k, fallback) for k in roster.DECKS]
    out = [(skins[0], [(node[int(bone[v])], pos[v], vn[v], (float(mdl.verts["u"][v]), 1.0 - float(mdl.verts["v"][v]))) for v in t]) for t in tris]
    os.makedirs(os.path.join(args.work, "anims"), exist_ok=True)

    def put(rel, ms, t=None):
        with open(os.path.join(args.work, rel), "w", encoding="ascii", newline="\n") as f:
            f.write(smd.write_text(names, sp, c.frames_for(c.source_mats(ms, args.scale), bones, sp), t))
    put(f"{MODEL}.smd", ref[None], out)
    seqs = []
    for n, ms in frames.items():
        put(f"anims/{MODEL}_{n}.smd", ms)
        seqs.append((n, f"anims/{MODEL}_{n}.smd"))
    qcp = os.path.join(args.work, f"{MODEL}.qc")
    with open(qcp, "w", encoding="ascii", newline="\n") as f:
        f.write(_qc(seqs, names, skins))
    mats = c.blade_mat_dir(args.out)
    os.makedirs(mats, exist_ok=True)
    alpha = any(g.attr & skrg.ATTR_ALPHA for g in mdl.groups)
    for k, m in decks.items():
        c.write_texture(args.work, stems[k], m.textures[0])
        with open(os.path.join(mats, stems[k] + ".vmt"), "w", encoding="ascii", newline="\n") as f:
            f.write(textures.vmt(f"models/kh2sora/{stems[k]}", alpha))
    files = _sounds(args, log)
    t = {"v": 1, "decks": {k: True for k in decks},
         "sounds": {("roll" if n == roster.ROLL else n): p for n, p in files.items()},
         "at": {n: [list(x) for x in m["at"]] for n, m in modes.items() if m["at"]}, "loop": {n: m["roll"] for n, m in modes.items() if "roll" in m},
         "steps": {n: list(m["steps"]) for n, m in modes.items() if m["steps"]}}
    p = _gen(args.out)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="ascii", newline="\n") as f:
        f.write("-- GENERATED by builder/gmod/board.py from the player's own KH2: KH2-derived, never commit.\nreturn %s\n" % huddata.lua(t))
    log(f"board: {len(names)} bones, {len(tris)} tris, {len(seqs)} sequences, decks {' '.join(decks)}, {len(files)} sounds")
    return {"qcs": [qcp], "models": [(MODEL, names)], "tex": [stems[k] for k in decks], "form": FORM}


def _gen(out):
    return os.path.join(out, "lua", "kh2sora", "gen", "board.lua")


def remove(out, root=None):
    """the board's files of an earlier convert; root = the models' folder"""
    p = _gen(out)
    if os.path.isfile(p):
        os.remove(p)
    shutil.rmtree(os.path.join(out, "sound", SOUND), ignore_errors=True)
    for d in (root or os.path.join(out, "models", "kh2sora"), os.path.join(out, "materials", "models", "kh2sora")):
        for fn in os.listdir(d) if os.path.isdir(d) else ():
            if fn.split(".")[0] == MODEL or fn.startswith(MODEL + "_"):
                os.remove(os.path.join(d, fn))


def try_prepare(args, log=print):
    """prepare | None: a bake without it, or a failure (one WARNING); then no board is in the addon"""
    try:
        if all(os.path.isfile(path(args.bake, os.path.basename(x))) for x in roster.outputs()):
            return prepare(args, log)
        log("board: none in this bake")
        remove(args.out)
    except (Exception, SystemExit) as e:
        drop(args, e, log)
    return None


def drop(args, e, log=print):
    log(f"WARNING board: {e or type(e).__name__}: this build has no skateboard")
    remove(args.out)
