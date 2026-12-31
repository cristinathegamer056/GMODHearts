"""The glass platform for the Lua side: <bake>/arena (builder/arena/glassbake.py) -> gen/arena.lua + textures. All KH2-derived, git-ignored.

  <out>/lua/kh2sora/gen/arena.lua                       return {v = 1, roxas = E}; each player's own (core/arenadata.lua reads it, never sent)
                                                        axel = A beside it when he has a room (each of them may be missing)
  <out>/lua/kh2sora/gen/arena_sephiroth.lua             return {v = 1, sephiroth = S}: large, so a file of its own: only his fight loads it
  .. arena_saix.lua, arena_xaldin.lua, arena_xigbar.lua, arena_larxene.lua     the same for each of them (OWN)
  <out>/materials/kh2sora/arena/kh2_<boss>_*.vtf / .vmt  (our own pictures in that folder have other names and stay)
  E = {glass = "<material>", side = px, r = cm, source = "pc" | "ps2",
       glow = {mat, r = cm, strength},                  added light on a larger disc over the glass
       clouds = {{mat, solid, add, u, v = pictures per GFR, tris = {x, up, z, u, v, light, alpha, ..}}, ..},   cm, 0..255; in drawing order
       wall = {the same}}                               the tower below the glass, solid
  A = {layers = {{mat, solid, add, u, v, tris = {x, up, z, u, v, r, g, b (128 = the picture as it is), alpha, ..}}, ..}, back = {r, g, b}, r = cm,
       source, fans = {mat, tris = {the same}, at = {{x, up, z}, ..}, turn = rad per GFR} | nil}     a room as it is, in drawing order, no glass (builder/arena/roombake.py)
  S = A's fields with back black, no fans, and: edge, cam = {72 distances, cm}, rock = {{left, up, ahead, ..}, ..}, middle = {x, z}, cogs = {mat, tris, at = {{at = {left, up, ahead}, size, turn}, ..}},
       light = {colours, faces}; a layer also has part = "sky" | "far" | "floor" | "near", and shade (builder/arena/depthsbake.py has all of them); Larxene's pillars: spots (larxeneroom.py). cam, cogs, light: | nil
  Saix, Xaldin, Xigbar, Larxene: S's fields, and those of MORE that the room has (their meaning: builder/arena/<boss>room.py). places = {boss, sora[, friends]} = {left, up, ahead}, cm.
       Saix, Xaldin: walls, camera = the exact corners; edge and cam are the same as 72 distances, which cut corners off.
       Xigbar: no edge of his own but shapes = {{n = 0 .. 4, name, layers = {the same}, line, holes, edge, rock, ..}, ..}: n 0 = the plain floor; one that could not be made is missing. story = {the same}: its bridges
Every material reads and writes the pictures' own numbers ($gammacolorread, $linearwrite): KH2 multiplies and adds there, not in linear light.
Places, the picture's turn and the numbers' sources: builder/arena/glassbake.py. No bake = one line, nothing written (the fight stays on the map).
The PC's glass is DXT1 (10.7 MB; compared at three times its size in KH2's brightness: no squares to be seen), the disc's softer one is kept
uncompressed (4 MB): there a pixel is 2.4 cm on the floor, and so would the squares be.
"""
import json
import os

import numpy as np
from PIL import Image

from arena import dxt

from . import huddata

GEN = ("lua", "kh2sora", "gen", "arena.lua")
OWN = ("sephiroth", "saix", "xaldin", "xigbar", "larxene")   # whose room has a file of its own, arena_<boss>.lua
MORE = ("places", "moon", "walls", "cut", "camera", "floor", "dragon", "haze", "scope", "mesh")
MATS = ("materials", "kh2sora", "arena")
PRE = "kh2_"
LARGE = 512 * 512   # pixels
_VMT = {"glass": "", "glow": '\t"$additive" "1"\n', "solid": "", "alpha": '\t"$translucent" "1"\n\t"$vertexalpha" "1"\n',
        "add": '\t"$additive" "1"\n\t"$vertexalpha" "1"\n', "cut": '\t"$alphatest" "1"\n\t"$alphatestreference" "0.5"\n'}


def _own(name):
    return GEN[:-1] + ("arena_%s.lua" % name,)


def clear_output(out):
    d = os.path.join(out, *MATS)
    for f in [os.path.join(out, *g) for g in (GEN, *map(_own, OWN))] + [os.path.join(d, n) for n in (os.listdir(d) if os.path.isdir(d) else ()) if n.startswith(PRE)]:
        if os.path.isfile(f):
            os.remove(f)


def _texture(src, dst, kind, flags):
    with Image.open(src) as im:
        return dxt.vtf(dst + ".vtf", np.asarray(im.convert("RGBA" if kind == "bgra" else "RGB")), kind, flags)


def _material(dst, texture, how):
    with open(dst + ".vmt", "w", encoding="ascii", newline="\n") as f:
        f.write('"UnlitGeneric"\n{\n\t"$basetexture" "kh2sora/arena/%s"\n\t"$vertexcolor" "1"\n\t"$nofog" "1"\n\t"$nocull" "1"\n\t"$gammacolorread" "1"\n\t"$linearwrite" "1"\n%s}\n' % (texture, _VMT[how]))


def _entry(src, e, d, name, log):
    at, size = (lambda n: os.path.join(d, n)), 0
    base = PRE + name
    made = {}

    def mat(n, texture, how):
        if n not in made:
            _material(at(n), texture, how)
            made[n] = True
        return "kh2sora/arena/" + n

    if e["source"] == "pc":
        log("glass platform: packing its large picture (about half a minute)")   # tools/Setup.ps1 shows it
    size += _texture(os.path.join(src, e["glass"]), at(base + "_glass"), "dxt1" if e["source"] == "pc" else "bgr", dxt.CLAMP | dxt.ANISO)
    size += _texture(os.path.join(src, e["glow"]["pic"]), at(base + "_glow"), "bgr", dxt.CLAMP)
    got = {}
    for part, word, kind in (("clouds", "cloud", "bgr"), ("wall", "wall", "dxt1" if e["source"] == "pc" else "bgr")):
        for k, p in enumerate(e[part]["pics"]):
            size += _texture(os.path.join(src, p), at("%s_%s%d" % (base, word, k)), kind, 0)
        got[part] = []
        for x in e[part]["layers"]:
            tex, how = "%s_%s%d" % (base, word, x["pic"]), "solid" if x["solid"] else "add" if x["add"] else "alpha"
            got[part].append({"mat": mat("%s_%s" % (tex, how), tex, how), "solid": x["solid"], "add": x["add"], "u": x["u"], "v": x["v"], "tris": x["tris"]})
    return {"glass": mat(base + "_glass", base + "_glass", "glass"), "side": e["side"], "r": e["r"], "source": e["source"],
            "glow": {"mat": mat(base + "_glow", base + "_glow", "glow"), "r": e["glow"]["r"], "strength": e["glow"]["strength"]},
            "clouds": got["clouds"], "wall": got["wall"], **({"shine": True} if e.get("shine") else {})}, size


def _remove(d, starts):
    for n in os.listdir(d):
        if n.startswith(starts):
            try:
                os.remove(os.path.join(d, n))
            except OSError:   # (held by another program: a file nobody asks for)
                pass


def _room(src, e, d, name, log):
    """a room of layers. The PC's large solid pictures are DXT1, as the tower's; what has see-through parts or is small stays uncompressed"""
    base, size, how = PRE + name, 0, []
    fans = e.get("fans")

    def picture(k):
        p = e["pics"][k]
        flags = dxt.ANISO | (0 if p["turn"][0] else dxt.CLAMP & 4) | (0 if p["turn"][1] else dxt.CLAMP & 8)
        if p["pic"].endswith(".dds"):   # KH2's own blocks (depthsbake.py): not packed anew
            with open(os.path.join(src, p["pic"]), "rb") as f:
                w, h, levels = dxt.dds(f.read())
            kind = "dxt5" if p["clear"] else "dxt1"
            return dxt.vtf_blocks(os.path.join(d, "%s_%d.vtf" % (base, k)), w, h, kind, levels if p["clear"] else [dxt.as_dxt1(b) for b in levels], flags)
        with Image.open(os.path.join(src, p["pic"])) as im:
            large, clear = im.width * im.height >= LARGE, im.mode == "RGBA"
        return _texture(os.path.join(src, p["pic"]), os.path.join(d, "%s_%d" % (base, k)), "bgra" if clear else "dxt1" if large else "bgr", flags)

    for k, p in enumerate(e["pics"]):
        size += 0 if fans and k == fans["pic"] else picture(k)
        how.append("cut" if p["cut"] else "solid")

    def layers(rows):
        out = []
        for l in rows:
            kind = "add" if l["add"] else how[l["pic"]] if l["solid"] else "alpha"
            mat = "%s_%d_%s" % (base, l["pic"], kind)
            _material(os.path.join(d, mat), "%s_%d" % (base, l["pic"]), kind)
            out.append(dict({k: l[k] for k in ("solid", "add", "u", "v", "tris", "part", "shade", "spots", "shine") if k in l}, mat="kh2sora/arena/" + mat))
        return out
    row = {"layers": layers(e["layers"]), "back": e["back"], "r": e["r"], "source": e["source"]}
    row.update({k: e[k] for k in ("edge", "cam", "rock", "middle", "light") + MORE if k in e})
    if "shapes" in e:
        row["shapes"] = [dict(s, name=k, layers=layers(s["layers"])) for k, s in sorted(e["shapes"].items(), key=lambda q: q[1]["n"])]
    if e.get("story"):
        row["story"] = layers(e["story"])
    if "cogs" in e:
        c = dict(e["cogs"])
        k = c.pop("pic")
        mat = "%s_%d_%s" % (base, k, how[k])
        _material(os.path.join(d, mat), "%s_%d" % (base, k), how[k])
        row["cogs"] = dict(c, mat="kh2sora/arena/" + mat)
    if fans:
        tex = "%s_%d" % (base, fans["pic"])
        try:
            more = picture(fans["pic"])
            _material(os.path.join(d, tex + "_cut"), tex, "cut")
            row["fans"] = {"mat": "kh2sora/arena/" + tex + "_cut", "tris": fans["tris"], "at": fans["at"], "turn": fans["turn"]}
            size += more
        except Exception as x:   # they cost only themselves
            _remove(d, (tex + ".", tex + "_"))
            log("arena: %s's room without its fans (%s: %s)" % (name.capitalize(), type(x).__name__, x))
    return row, size


def build(bake, out, log=print):
    clear_output(out)
    src = os.path.join(bake, "arena")
    p = os.path.join(src, "arena.json")
    if not os.path.isfile(p):
        log("arena: none (no glass platform in this bake)")
        return "none"
    with open(p, encoding="utf-8") as f:
        j = json.load(f)
    if j.get("v") != 1:
        raise ValueError("arena.json: version %r" % j.get("v"))
    d = os.path.join(out, *MATS)
    os.makedirs(d, exist_ok=True)
    made, size = {}, {}
    for name, make in (("roxas", _entry), ("axel", _room), *((n, _room) for n in OWN)):
        if name in j:
            try:
                made[name], size[name] = make(src, j[name], d, name, log)
            except Exception as x:   # a room that cannot be made costs only itself
                _remove(d, PRE + name + "_")
                log("WARNING arena: %s: the fight against %s stays on the map" % (x or type(x).__name__, name.capitalize()))
    if not made:
        return "failed"   # (each one's line is said)
    gen = os.path.join(out, *GEN)
    os.makedirs(os.path.dirname(gen), exist_ok=True)
    for g, names in [(GEN, [n for n in sorted(made) if n not in OWN])] + [(_own(n), [n]) for n in OWN if n in made]:
        if names:
            with open(os.path.join(out, *g), "w", encoding="ascii", newline="\n") as f:
                f.write("-- GENERATED by builder/gmod/arenadata.py from the player's own KH2: KH2-derived, never commit.\n-- Fields: that file's text.\n"
                        "return {v=1%s}\n" % "".join(",%s=%s" % (n, huddata.lua(made[n])) for n in names))
    if "roxas" in made:
        e = made["roxas"]
        log("arena: roxas %s %d px, %d cloud layers, textures %.1f MB -> %s" % (e["source"], e["side"], len(e["clouds"]), size["roxas"] / 1e6, gen))
    for n in ("axel",) + OWN:
        if n in made:
            log("arena: %s %s, %d layers, textures %.1f MB -> %s" % (n, made[n]["source"], len(made[n]["layers"]), size[n] / 1e6, os.path.join(out, *_own(n)) if n in OWN else gen))
    return "ok"
