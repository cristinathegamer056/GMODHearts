"""Sora's world costumes (builder/costume/roster.py): mesh-only models that hang on the hidden Sora, as the Roxas skin does (roxas.py), but on his own 228
bones with nothing of their own that moves.

  models/kh2sora/costume/<key>/<body>_<part>.mdl     7 bodies x split.py's 4 parts = the 28 files core/costume.lua (addon) asks for
  materials cos_<key>_t<i>[_a | _b]                  i = its number in the costume: equal pictures of the seven bodies are one file; _a, _b: see how()
            cos_<key>_s<i>, _b<i> (+ f)              the suit with its glowing lines, the glow alone (f: painted in), cubes cos_<key>_g<i>: costumeglow.py
  gen/costumes.lua = { v = 1, <key> = { tris = n } (for the log; the game decides by the 28 files), kb = { [normal material] = { <world> = its copy } },
                      glow = { yaws, pitches, mats = { <body> = { <glowing material> = the still one } } } }
  materials kbw_<world>_<set>_t<n>[_a]               the 24 Keyblades in the worlds' colours, on the normal Keyblades' models (cl_kbdress.lua)

Each part plays the same part of the normal body ($includemodel), so a costume has no motions of its own. A costume that lacks anything is not there at
all. The game looks for the .mdl alone: a .mdl is the last file that comes (compile.py compile_jobs) and the first that goes (remove_models).
"""
import os
import re
import shutil

import numpy as np

from costume import roster
from . import costumeglow, face, forms, fxgrey, hdtex, huddata, kbshared, skrg, smd, sounddata, split, textures

PREFIX = "costume_"
PARTS = ("body", "fingers", "hair", "coat")
DIR = "models/kh2sora/"
read = skrg.read


def model(key, body, part):
    return f"costume/{key}/{body}_{part}"


def rgba(tx):
    """(h, w, 4) BGRA"""
    return np.frombuffer(bytes(tx.bgra), np.uint8).reshape(tx.h, tx.w, 4)


def how(tx, attr):
    """the layers a triangle is drawn in: "solid" | "cut" + "soft" (a see-through picture: a hard core and a soft rim, our choice for the fur)"""
    if not attr & skrg.ATTR_ALPHA or rgba(tx)[..., 3].min() == 255:
        return ("solid",)
    return ("cut", "soft")


def qc_text(key, body, part, ref_smd, names):
    out = [f'$modelname "kh2sora/{model(key, body, part)}.mdl"', '$cdmaterials "models/kh2sora/"', '$surfaceprop "flesh"', '$illumposition 0 0 32',
           f'$body "body" "{ref_smd}"']
    out += [f'$bonemerge "{n}"' for n in names]
    out += [f'$includemodel "kh2sora/{body}_{part}.mdl"', f'$sequence "reference" "{ref_smd}"']
    return "\n".join(out) + "\n"


SUFFIX = {"solid": "", "cut": "_a", "soft": "_b"}


class _Pictures:
    """the costume's pictures, equal ones once, and the materials made of them"""
    def __init__(self, key):
        self.key, self.at, self.layers = key, {}, {}
        self.tex = {}       # texture stem -> skrg.Texture (uncompressed: plainvtf.py)
        self.made = {}      # stem -> a whole VTF
        self.mats = {}      # material -> textures.vmt_costume's arguments
        self.glow = {}      # a glowing material -> the one with the glow painted in

    def _once(self, kind, *data):
        """the stem of this picture, is it a new one"""
        k = (kind, *data)
        new = k not in self.at
        if new:
            self.at[k] = f"cos_{self.key}_{kind}{sum(x[0] == kind for x in self.at)}"
        return self.at[k], new

    def materials(self, tx, attr):
        stem, new = self._once("t", tx.w, tx.h, bytes(tx.bgra))
        if new:
            self.tex[stem] = tx
        if (stem, attr) not in self.layers:
            self.layers[stem, attr] = [stem + SUFFIX[w] for w in how(tx, attr)]
            self.mats.update({stem + SUFFIX[w]: (DIR + stem, w) for w in how(tx, attr)})
        return self.layers[stem, attr]

    def _glowing(self, tx, stem, base, still, glow, mask=None):
        self.tex[stem], self.tex[stem + "f"] = (hdtex.like(tx, p) for p in (base, still))
        px = costumeglow.glow_of(rgba(glow))
        cubes, new = self._once("g", px.tobytes())
        if new:
            self.made[cubes] = costumeglow.turned(px)
        self.mats[stem] = (DIR + stem, "glow", DIR + cubes) + ((DIR + mask,) if mask else ())
        self.mats[stem + "f"] = (DIR + stem + "f", "solid")
        self.glow[stem] = stem + "f"

    def suit(self, line, glow, paint):
        """the suit over its glow; paint() -> it with the glow painted in"""
        stem, new = self._once("s", bytes(line.bgra), costumeglow.glow_of(rgba(glow)).tobytes())
        if new:
            base, mask = costumeglow.suit(rgba(line))
            self.tex[stem + "m"] = hdtex.like(line, mask)
            self._glowing(line, stem, base, paint(), glow, stem + "m")
        return [stem]

    def bare(self, glow):
        """a piece of the glow with nothing above it"""
        stem, new = self._once("b", bytes(glow.bgra))
        if new:
            self._glowing(glow, stem, costumeglow.opaque(np.zeros((8, 8, 3))), costumeglow.opaque(rgba(glow)[..., :3]), glow)
        return [stem]


def _layers(pics, mdl, tris, pos):
    """[[material ..] for each of tris]: [] = not drawn (a glow under the suit: the suit's own material shows it)"""
    keys = [tuple(sorted(map(tuple, np.round(pos[t], 3)))) for _, t in tris]
    glow = {k: (g, t) for k, (g, t) in zip(keys, tris) if g.attr & costumeglow.SPECULAR}
    if not glow:
        return [pics.materials(mdl.textures[g.tex], g.attr) for g, _ in tris]
    some = next(iter(glow.values()))[0].tex
    over, pairs = set(), {}
    for k, (g, t) in zip(keys, tris):
        if g.attr & skrg.ATTR_ALPHA:
            over.add(k)
            if k in glow:
                pairs.setdefault((g.tex, glow[k][0].tex), []).append((t, glow[k][1]))
    out = []
    for k, (g, _) in zip(keys, tris):
        tx = mdl.textures[g.tex]
        if g.attr & costumeglow.SPECULAR:
            out.append([] if k in over else pics.bare(tx))
        elif g.attr & skrg.ATTR_ALPHA:
            under = glow[k][0].tex if k in glow else some
            light, ps = mdl.textures[under], pairs.get((g.tex, under), ())
            out.append(pics.suit(tx, light, lambda: costumeglow.painted(pos, mdl.verts, ps, rgba(tx), rgba(light))))   # noqa: B023 (called at once)
        else:
            out.append(pics.materials(tx, g.attr))
    return out


def normals(pos, tris):
    """one normal for all corners in one place, of the whole body: no seam between the pieces and the parts. A triangle that is there twice, once for each
    side, counts once, the way that looks outwards: the two would cancel each other out"""
    from . import compile as c
    axis, best = pos.mean(0), {}
    for t in tris:
        k = tuple(sorted(map(tuple, np.round(pos[t], 3))))
        a, b, d = pos[t]
        out = float(np.dot(np.cross(b - a, d - a)[:2], ((a + b + d) / 3 - axis)[:2]))
        if k not in best or out > best[k][0]:
            best[k] = (out, t)
    return c.vertex_normals(pos, np.array([t for _, t in best.values()]))


def fur_normals(pos, tris):
    """Christmas Town's fur is rings of blocks with cards standing up in them, and a pompon of four crossed shapes. KH2 gives it no light directions; lit each on
    its own, the cards are bright lines in the map's sun and every block has an edge. So each connected piece is lit as one round thing (ours, GUESS): a corner
    looks away from the piece's middle. (n, 3), 0 where no fur is"""
    _, at = np.unique(np.round(pos, 3), axis=0, return_inverse=True)
    at = at.reshape(-1)
    up = list(range(int(at.max()) + 1))

    def top(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i
    for t in tris:
        a, b, d = (top(at[v]) for v in t)
        up[a] = b
        up[top(d)] = top(b)
    used = np.unique(np.array(tris))
    piece, n = np.array([top(at[v]) for v in used]), np.zeros_like(pos, dtype=float)
    for p in np.unique(piece):
        vs = used[piece == p]
        n[vs] = pos[vs] - np.unique(np.round(pos[vs], 3), axis=0).mean(0)
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    n = n / np.where(ln > 0, ln, 1)
    n[used] = np.where(ln[used] > 0, n[used], (0.0, 0.0, 1.0))   # (a corner in the very middle)
    return n


def prepare(args, key, bodies, sk):
    """bodies = {body: its reference pose}, sk = his skeleton -> compile_jobs' job, its form = "costume_<key>", tris = how many triangles, skin =
    {body: the material with his face | None} for face.py, made = {texture: file} (whole VTFs), glow = {body: {glowing material: the still one}}"""
    from . import compile as c   # (it imports this file)
    files = {b: os.path.join(args.bake, "out", *p.split("/")) for b, p in zip(roster.BODIES, roster.outputs(key))}
    lack = [b for b, p in files.items() if not os.path.isfile(p)]
    if lack:
        raise ValueError(f"the bake has no {', '.join(lack)} body")
    pics = _Pictures(key)
    job = {"qcs": [], "models": [], "tex": [], "form": PREFIX + key, "tris": 0, "skin": {}, "made": {}, "glow": {}}
    os.makedirs(os.path.join(args.work, "costume", key), exist_ok=True)
    for body, path in files.items():
        mdl, ref_k = hdtex.swap(read(path), f"{key}_{body}", hdtex.source(args.bake), c.log), bodies[body][:c.N_BODY]
        if int(mdl.infl["b"].max()) >= c.N_BODY:
            raise ValueError(f"{body}: a corner hangs on a bone that is not Sora's")
        first = np.concatenate([[0], np.cumsum(mdl.verts["n"])]).astype(int)
        links = [[(int(b), float(p[3])) for b, p in zip(mdl.infl["b"][a:z], mdl.infl["p"][a:z])] for a, z in zip(first, first[1:])]
        ref_s, pos = c.source_mats(ref_k, args.scale), c.source_points(skrg.positions(mdl, ref_k), args.scale)
        tris = [(g, t) for g in mdl.groups for t in mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(np.int64)]
        if not tris:
            raise ValueError(f"{body}: no triangles")
        if c.signed_volume(pos, np.array([t for _, t in tris])) < 0:
            tris = [(g, t[[0, 2, 1]]) for g, t in tris]
        fur = [key in roster.FUR and g.tex == roster.FUR[key] and bool(g.attr & skrg.ATTR_ALPHA) for g, _ in tris]
        vn = normals(pos, [t for (_, t), f in zip(tris, fur) if not f] or [t for _, t in tris])
        vf = fur_normals(pos, [t for (_, t), f in zip(tris, fur) if f]) if any(fur) else None
        layers = _layers(pics, mdl, tris, pos)
        lines = sorted({m for ms in layers for m in ms if m in pics.glow})
        if lines:
            job["glow"][body] = {m: pics.glow[m] for m in lines}
        tri_bones = [tuple(sorted({b for v in t for b, _ in links[v]})) for _, t in tris]
        parts = split.plan(sk, max_bones=128, tri_bones=tri_bones)
        where = split.assign(parts, tri_bones)
        if min(where) < 0:
            raise ValueError(f"{body}: {where.count(-1)} triangles fit no part")
        for i, p in enumerate(parts):
            names, node = [f"b{b:03d}" for b in p.all], {b: n for n, b in enumerate(p.all)}
            sp = c.node_list(p.all, lambda b: sk.parents[b] if sk.parents[b] in node else -1)
            out = []
            for (_, t), w, mats, f in zip(tris, where, layers, fur):
                if w == i:
                    vs = [([(node[b], x) for b, x in links[v]], pos[v], (vf if f else vn)[v], (float(mdl.verts["u"][v]), 1.0 - float(mdl.verts["v"][v]))) for v in t]
                    out += [(m, vs) for m in mats]
            n = len(out)
            if not n:   # the game asks for all four files; a model wants a triangle
                o = ref_s[p.all[0]][:3, 3]
                out = [(next(m[0] for m in layers if m), [(0, o + kbshared.STUB * d, np.array([0.0, 0, 1]), (0.0, 0.0)) for d in (np.zeros(3), np.array([1.0, 0, 0]), np.array([0, 1.0, 0]))])]
            name = model(key, body, p.name)
            with open(os.path.join(args.work, f"{name}.smd"), "w", encoding="ascii", newline="\n") as f:
                f.write(smd.write_text(names, sp, c.frames_for(ref_s[None], p.all, sp), out))
            qcp = os.path.join(args.work, name.replace("/", "_") + ".qc")
            with open(qcp, "w", encoding="ascii", newline="\n") as f:
                f.write(qc_text(key, body, p.name, f"{name}.smd", names))
            job["qcs"].append(qcp)
            job["models"].append((name, names))
            job["tris"] += n
        t = roster.FACE[key]
        job["skin"][body] = next((m[0] for (g, _), m in zip(tris, layers) if g.tex == t and not g.attr & skrg.ATTR_ALPHA and m), None)
    matdir = c.blade_mat_dir(args.out)
    os.makedirs(matdir, exist_ok=True)
    for stem, tx in pics.tex.items():
        job["tex"].append(stem)
        c.write_texture(args.work, stem, tx)
    for stem, data in pics.made.items():
        job["made"][stem] = os.path.join(args.work, "costume", key, stem + ".vtf")
        with open(job["made"][stem], "wb") as f:
            f.write(data)
    for name, look in sorted(pics.mats.items()):
        with open(os.path.join(matdir, f"{name}.vmt"), "w", encoding="ascii", newline="\n") as f:
            f.write(textures.vmt_costume(*look))
    c.log(f"costume {key} ({roster.label(key)}): {len(job['models'])} models, {job['tris']} tris, {len(pics.tex)} pictures")
    return job


def gen_path(gen):
    return os.path.join(gen, "costumes.lua")


def write_lua(gen, rows, kb=None, glow=None):
    """rows = {key: triangles}, kb = {normal Keyblade material: {world: its copy}}, glow = {body: {glowing material: the still one}}; no costume: no file"""
    if not rows:
        if os.path.isfile(gen_path(gen)):
            os.remove(gen_path(gen))
        return
    out = ["-- KH2-derived (builder/gmod/costumes.py): the world costumes in this build. Do not share.", "return { v = 1,"]
    out += [f"\t{k} = {{ tris = {n} }}," for k, n in rows.items()]
    if kb:
        out += ["\tkb = {"] + [f'\t\t["{m}"] = {{ ' + ", ".join(f'{w} = "{c}"' for w, c in ws.items()) + " }," for m, ws in sorted(kb.items()) if ws] + ["\t},"]
    if glow:
        out += [f"\tglow = {{ yaws = {costumeglow.YAWS}, pitches = {{ {', '.join(map(str, costumeglow.PITCHES))} }}, mats = {{"]
        out += [f"\t\t{b} = {{ " + ", ".join(f'{m} = "{f}"' for m, f in ms.items()) + " }," for b, ms in glow.items()] + ["\t} },"]
    with open(gen_path(gen), "w", encoding="ascii", newline="\n") as f:
        f.write("\n".join(out) + "\n}\n")


def read_lua(gen):
    """what write_lua wrote -> rows, kb, glow"""
    if not os.path.isfile(gen_path(gen)):
        return {}, {}, {}
    with open(gen_path(gen), encoding="ascii") as f:
        t = f.read()
    return ({k: int(n) for k, n in re.findall(r"(\w+) = \{ tris = (\d+) \}", t)},
            {m: dict(re.findall(r'(\w+) = "(\w+)"', ws)) for m, ws in re.findall(r'^\t\t\["(\w+)"\] = \{(.*)\},$', t, re.M)},
            {b: dict(re.findall(r'(\w+) = "(\w+)"', ms)) for b, ms in re.findall(r"^\t\t(\w+) = \{(.*)\},$", t, re.M)})


def try_all(args, sk, bodies, gen):
    """every costume of this bake -> [job]; what is wrong with one costs only that one. bodies = the normal bodies this convert makes"""
    from . import compile as c
    lack = [b for b in roster.BODIES if b not in bodies]
    there = [k for k in roster.KEYS if any(os.path.isfile(os.path.join(args.bake, "out", *p.split("/"))) for p in roster.outputs(k))]
    if not there:
        c.log("costumes: none in the bake")
    elif lack:   # each part plays the normal body's own motions
        c.log(f"WARNING costumes: this convert has no {', '.join(lack)} body: no costumes")
    jobs = []
    for key in roster.KEYS:
        if there and not lack:
            try:
                jobs.append(prepare(args, key, bodies, sk))
                continue
            except (Exception, SystemExit) as e:
                warn(key, e)
        remove(args.out, key)
        face.drop_costume(args.out, key)       # its portraits have been written already
        huddata.drop_costume(args.out, key)
    if not jobs:
        for w in roster.WORLDS:
            remove_materials(args.out, "kb_" + w)
    write_lua(gen, {j["form"][len(PREFIX):]: j["tris"] for j in jobs}, None, {b: ms for j in jobs for b, ms in j["glow"].items()})
    return jobs


def try_blades(args, base, gen, jobs):
    """the 24 Keyblades in the colours of the worlds whose costumes are in jobs -> [job, one a world: pictures only]. base = the normal Sora's model with all
    of them; a world's has the same groups with other pictures (DATA). Adds to gen/costumes.lua kb = {normal material: {world: its copy}}: the game puts the
    copies on the same models. A picture equal to the normal one, or a Keyblade that does not fit, has no copy: it keeps its normal colours"""
    from . import compile as c
    have = {j["form"][len(PREFIX):] for j in jobs}
    out, kb = [], {}
    for world in [w for w in roster.WORLDS if any(roster.KB[k] == w for k in have)]:
        job = {"qcs": [], "models": [], "tex": [], "form": f"{PREFIX}kb_{world}"}
        try:
            path = os.path.join(args.bake, "out", *roster.kb_outputs(world)[0].split("/"))
            if not os.path.isfile(path):
                raise ValueError("not in the bake")
            _world_blades(args, base, read(path), world, job, kb)
        except (Exception, SystemExit) as e:
            warn("kb_" + world, e)
            for ws in kb.values():
                ws.pop(world, None)
            remove_materials(args.out, "kb_" + world)
            continue
        if job["tex"]:
            out.append(job)
    rows, _, glow = read_lua(gen)
    write_lua(gen, rows, kb, glow)
    return out


def _world_blades(args, base, mdl, world, job, kb):
    from . import compile as c
    matdir, lack = c.blade_mat_dir(args.out), []
    os.makedirs(matdir, exist_ok=True)
    for st, alt in sorted(kbshared.main_alts().items()):
        k = {"alt": alt, "first": forms.CHAINS["r"]["first"]}
        mine, theirs = c.kb_groups(base, k), c.kb_groups(mdl, k)
        if not mine:
            continue
        if [(g.attr, g.n) for g in mine] != [(g.attr, g.n) for g in theirs]:
            lack.append(st)
            continue
        stems = kbshared.texture_stems(st, [g.tex for g in mine])
        for a, b in zip(mine, theirs):
            t, n = mdl.textures[b.tex], base.textures[a.tex]
            if (t.w, t.h, bytes(t.bgra)) == (n.w, n.h, bytes(n.bgra)):
                continue
            stem, cut = f"kbw_{world}_{stems[a.tex][3:]}", bool(a.attr & skrg.ATTR_ALPHA)
            name = stem + ("_a" if cut else "")
            if stem not in job["tex"]:
                c.write_texture(args.work, stem, t)
                job["tex"].append(stem)
            with open(os.path.join(matdir, f"{name}.vmt"), "w", encoding="ascii", newline="\n") as f:
                f.write(textures.vmt(f"models/kh2sora/{stem}", cut))
            for m in [stems[a.tex] + ("_a" if cut else "")] + ([c.material(a)] if alt == c.KB_ALT else []):   # (the Kingdom Key on Sora himself)
                kb.setdefault(m, {})[world] = name
    if lack:
        c.log(f"WARNING costume kb_{world}: {', '.join(lack)}: not the shape of the normal ones: those of {roster.label('kb_' + world)} keep their normal colours")
    c.log(f"costume kb_{world}: {len(job['tex'])} pictures")


def warn(key, e):
    from . import compile as c
    if key.startswith("kb_"):
        c.log(f"WARNING costume {key}: {e or type(e).__name__}: {roster.label(key)} keep their normal colours")
        return
    c.log(f"WARNING costume {key}: {e or type(e).__name__}: this convert has no {roster.label(key)} costume")


def drop(args, key, e, gen):
    """a costume, or a world's Keyblade colours ("kb_<world>"), that failed after try_all"""
    warn(key, e)
    remove(args.out, key)
    face.drop_costume(args.out, key)       # what was written before the compiler ran
    huddata.drop_costume(args.out, key)
    if key in roster.VOICE:
        sounddata.drop_costume(args.out, gen, key)
    if key in roster.GREY:
        fxgrey.clear(args.out)
    rows, kb, glow = read_lua(gen)
    write_lua(gen, {k: n for k, n in rows.items() if k != key}, {m: {w: n for w, n in ws.items() if "kb_" + w != key} for m, ws in kb.items()},
              {b: ms for b, ms in glow.items() if not any(m.startswith(f"cos_{key}_") for m in ms)})


def remove(out, key):
    remove_models(os.path.join(out, "models", "kh2sora"), key)
    remove_materials(out, key)


def remove_models(root, key):
    """<root>/costume/<key>, the .mdl files first: one that is left alone would count as whole"""
    d = os.path.join(root, "costume", key)
    if not os.path.isdir(d):
        return
    for fn in sorted(os.listdir(d), key=lambda n: not n.endswith(".mdl")):
        if os.path.isfile(os.path.join(d, fn)):
            os.remove(os.path.join(d, fn))
    shutil.rmtree(d, ignore_errors=True)
    if not os.listdir(os.path.dirname(d)):
        os.rmdir(os.path.dirname(d))


def remove_materials(out, key, keep=()):
    """keep = texture stems whose files stay"""
    d = os.path.join(out, "materials", "models", "kh2sora")
    for fn in os.listdir(d) if os.path.isdir(d) else ():
        if fn.startswith(f"kbw_{key[3:]}_" if key.startswith("kb_") else f"cos_{key}_") and re.sub("_[ab]$", "", fn.split(".")[0]) not in keep:
            os.remove(os.path.join(d, fn))
