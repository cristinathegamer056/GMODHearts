"""Twilight Town for the Lua side: <bake>/town (builder/town/bake.py) -> gen tables + textures. All KH2-derived, git-ignored.

  <out>/lua/kh2sora/gen/town_<area>.lua        the ground, read by the server and every client (core/town.lua): ground.json as it is
                                               {v = 1, key, body, attack, camera, light, entries, exits, ..}: builder/town/bake.py has the fields
  <out>/lua/kh2sora/gen/mobs/<area>.lua        {v = 1, key, mobs}: ground.json's `mobs` (builder/town/mobs.py), read by the server only (sv_mobtown.lua); no file: none.
                                               Not in the ground's table: its hash says who stands on the server's ground
  <out>/lua/kh2sora/gen/town_<area>_pic.lua    the picture, each player's own (cl_town.lua), never sent
       {v = 1, key, layers = {{cell, mat, how, order, tris, bright = true | nil, u, v = the picture's movement, rounds a GFR | nil,
                                film = {{mat, GFR}, ..} | nil: a picture with frames, these one after the other, round and round (mat = the first),
                                alone, far, edge, both = <key> | nil: builder/town/seam.py, over = 1 .. 3 | nil: builder/town/over.py}, ..}, with = {<key>, ..} | nil, sky = {{mat, how, times, u, v, fine, tris, second = true | nil}, ..},
        behind = {r, g, b} | nil, haze = {r, g, b, near, far, ends} | nil,
        light = {{r, g, b, a} x 16} | nil, shade = {after, levels, faces = {{level, x, y, z, .. three corners in 1/PLACE u}, ..}} | nil (an older bake: builder/town/picture.py has
        the fields), objects = {models, things} | nil, glow = {on = bool | nil, lists = {{mat, tris}, ..}} | nil}
        fx = {sun = {at, core = {mat, tris}, halo = {mat, x, y}, flash = {mat, x, y, far, wide} | nil} | nil, loops = {{mat, len, drops, tris}, ..}} | nil: the area's own sun, smoke
        and water (cl_townfx.lua; the fields: builder/town/areafx.py), faces = {{mat, how, face, at, turn, bright, u, v, tris}, ..} | nil, tris as a layer's; their materials end in _fx. A loop's tris: 18 for each key, its places in 1/PLACE u, its picture's part in 1/TURN
        glow: KH2's soft light (cl_townglow.lua): on = the room has it (nil: an older bake, or not to be told); lists = the lamps' faces, the same as in `layers`
        A table of more than PART bytes is cut: it keeps all but the long lists, has in the place of each `tris` that list's number, and parts = n, sum = the whole's mark;
  <out>/lua/kh2sora/gen/town_<area>_pic_<1 .. n>.lua   {v = 1, key, sum, part, tris = {{the list's number, {numbers}}, ..}}, about PART bytes each. A list may go on in the
        next part. core/town.lua Town.whole puts them together again
        objects: what moves (cl_townobj.lua draws it, core/townobj.lua reckons), as builder/town/objects.py has it, but all numbers of models and bones from 1 on
                 models = {{lists = {{mat, how, tris, bright, u, v: as a layer's; bone = n | on = {the bone of each corner}}, ..}}, ..}
                 tram = {model, sound, jump, jumpon = files | nil, far = u} | nil: what drives round (cl_towntram.lua); its way and its solid are in the ground's table (`tram`: builder/town/tram.py)
                 things = {{model, at, start, length, bones = {{parent (0: `at`), rest, curves = {{channel, {kind, GFR, value, slope in, slope out, ..}}, ..}}, ..}}, ..}
        The order of `layers` IS the order of drawing, through all cells: a see-through list may never be drawn before one that stands ahead of it
        tris: whole numbers, nine for each corner: x, y, z in 1/PLACE u (the sky: a hundredth of its size, in 1/`fine` u), u, v in 1/TURN, r, g, b, a 0 .. 255. bright: r, g, b are KH2's own, 128 = the picture
              as it is. A bright list and one whose picture moves have materials of their own (_b, _m<its movement>): Garry's Mod keeps both in the material
  <out>/lua/kh2sora/gen/town_names.lua         {v = 2, pages = {{mat, w, h}, ..}, rows = {<area> = {times, most, quads}, ..}}, KH2's pictures of the places' names (cl_townname.lua;
                                               the fields: builder/town/plate.py), many on one page plate_<n>
  <out>/data_static/kh2sora/town/<area>.dat    all these parts in one file, a tenth as large, in their place (townpack.py): the head has pack = 1 then
  <out>/materials/kh2sora/town/<picture>[_<how>].vtf / .vmt
  <out>/sound/kh2sora_town/<area>_{tram,jump,jumpon}.wav
The two builds' ground tables are the same text below the head, so that friends with a PC build and a disc build stand on the same ground.
Textures: the PC's bigger pictures keep their own blocks (DXT5; without holes the same colours as DXT1), the disc's stay uncompressed.
"""
import hashlib
import json
import os
import shutil

import numpy as np
from PIL import Image

from arena import dxt
from town import areas, dds, over, plate, safe, side

from . import huddata, townpack

GEN = ("lua", "kh2sora", "gen")
MOBS = "mobs"       # a folder in GEN (sh_gen.lua publishes the files beside it, and Setup.ps1 counts town_*.lua)
MATS = ("materials", "kh2sora", "town")
PACKED = ("data_static", "kh2sora", "town")   # (GMod's addon rules know data_static/*.dat ; read with file.Read(.., "GAME"), as the Drive effects)
PLAIN = "GMODSORA_TOWN_PLAIN"    # 1: a developer wants the parts as text
SOUND = ("sound", "kh2sora_town")    # (sound/kh2sora is emptied after this: compile.py write_sounds)
PLACE, TURN = 32, 4096
LOOP = 18           # numbers a row of a loop's list has (builder/town/areafx.py KEY)
PART = 500000       # bytes: the game reads and runs a file in one go, about 12 ms for a million (trial offline, 2026-12-24); it reads one a frame
FINE = 1024         # the sky's places, for it is a hundredth of its size: in 1/PLACE its viaducts would stand 3 u beside the area's own halves
ALONE = 0x100 | 0x200   # VTF flags: one size only, also with the game's textures on low
LARGE = 512 * 512   # pixels: larger ones are packed when they are not packed already (DXT1, one looks through DXT5)
AHEAD = ".ahead"
_VMT = {"solid": "", "cut": '\t"$alphatest" "1"\n\t"$alphatestreference" "0.5"\n', "alpha": '\t"$translucent" "1"\n\t"$vertexalpha" "1"\n',
        "half": '\t"$alphatest" "1"\n\t"$alphatestreference" "0.25"\n',
        "add": '\t"$additive" "1"\n\t"$vertexalpha" "1"\n'}
_VMT["sub"] = _VMT["alpha"]   # (cl_townfx.lua sets the blending)
_PLATE = '"UnlitGeneric"\n{\n\t"$basetexture" "kh2sora/town/%s"\n\t"$translucent" "1"\n\t"$vertexcolor" "1"\n\t"$vertexalpha" "1"\n\t"$ignorez" "1"\n}\n'
_HEAD = "-- GENERATED by builder/gmod/towndata.py from the player's own KH2: KH2-derived, never commit.\n-- Fields: that file's text.\nreturn %s\n"


def _ours(out):
    g, m, w, p = (os.path.join(out, *x) for x in (GEN, MATS, SOUND, PACKED))
    return [os.path.join(g, n) for n in (os.listdir(g) if os.path.isdir(g) else ()) if n.startswith("town_") and n.endswith(".lua")] + [
        os.path.join(d, n) for d in (m, w, p, os.path.join(g, MOBS)) for n in (os.listdir(d) if os.path.isdir(d) else ())]


def clear_output(out):
    for p in _ours(out):
        if os.path.isfile(p):
            safe.drop(p)   # (one that is held does not keep the others)


def _name(p):
    """a picture that goes round and one that stops at its edge are two textures, and one without its alpha a third"""
    return p["file"].split(".")[0][:16] + "_" + "".join("rs"[not t] for t in p["turn"]) + ("_whole" if p.get("alpha") == "whole" else "")


def _texture(src, p, dst):
    p = dict(p, clear=p["clear"] and p.get("alpha") != "whole")
    flags = dxt.ANISO | (0 if p["turn"][0] else dxt.CLAMP & 4) | (0 if p["turn"][1] else dxt.CLAMP & 8)
    with open(src, "rb") as f:
        b = f.read()
    packed = dxt.dds(b)
    if packed:
        w, h, levels = packed
        return dxt.vtf_blocks(dst, w, h, "dxt5" if p["clear"] else "dxt1", levels if p["clear"] else [dxt.as_dxt1(b) for b in levels], flags)
    with dds.picture(b) as im:
        a = np.asarray(im.convert("RGBA" if p["clear"] else "RGB"))
    large = a.shape[0] * a.shape[1] >= LARGE
    return dxt.vtf(dst, a, ("dxt5" if large else "bgra") if p["clear"] else "dxt1" if large else "bgr", flags)


def _ready(src, p, dst):
    """_texture for a process beside: 0 = it did not work, and whoever needs the picture will be told why"""
    try:
        return _texture(src, p, dst)
    except Exception:
        safe.drop(dst)
        return 0


def _ahead(src, keys, d, jobs):
    """the pictures that take long, packed side by side before anybody asks for them -> {name: size}; each lies in d as <name>AHEAD until then"""
    todo = {}
    for key in keys if jobs > 1 else ():
        try:
            with open(os.path.join(src, key, "picture.json"), encoding="utf-8") as f:
                pics = json.load(f)["pics"]
            for p in pics:
                n = _name(p)
                if n not in todo and p["w"] * p["h"] >= LARGE:
                    with open(os.path.join(src, "pics", p["file"]), "rb") as f:
                        if f.read(88)[84:] != b"DXT5":
                            todo[n] = os.path.join(src, "pics", p["file"]), p, os.path.join(d, n + AHEAD)
        except (OSError, ValueError, KeyError, TypeError):    # (said when its turn comes)
            continue
    return {n: size for n, size in zip(todo, side.each(_ready, todo.values(), jobs)) if size}


def _material(dst, name, how):
    with open(dst, "w", encoding="ascii", newline="\n") as f:
        f.write('"UnlitGeneric"\n{\n\t"$basetexture" "kh2sora/town/%s"\n\t"$vertexcolor" "1"\n\t"$nocull" "1"\n\t"$gammacolorread" "1"\n\t"$linearwrite" "1"\n%s}\n' % (name, _VMT[how]))


def _whole(tris, place=PLACE):
    a = np.asarray(tris, float).reshape(-1, 9) * (place, place, place, TURN, TURN, 1, 1, 1, 1)
    return np.round(a).astype(np.int64).reshape(-1).tolist()


def _more(l):
    """what only some lists have"""
    out = {"bright": True} if l.get("bright") else {}
    if "move" in l:
        out["u"], out["v"] = l["move"]
    out.update({k: l[k] for k in ("alone", "far", "edge", "both", "over") if k in l})   # (builder/town/seam.py, over.py)
    return out


def _own(l):
    """the end of its material's name"""
    move = "_m" + hashlib.sha1(("%.9g %.9g" % tuple(l["move"])).encode()).hexdigest()[:8] if "move" in l else ""
    return l["how"] + ("_b" if l.get("bright") else "") + move


def _objects(t, mat):
    """picture.json's moving things for Lua"""
    models = []
    for m in t["models"]:
        lists = []
        for l in m["lists"]:
            on = {"bone": l["bone"] + 1} if "bone" in l else {"on": [b + 1 for b in l["on"]]}
            lists.append({"mat": mat(l), "how": l["how"], "tris": _whole(l["tris"]), **on, **_more(l)})
        models.append({"lists": lists})
    things = [{"model": o["model"] + 1, "at": o["at"], "start": o["start"], "length": o["length"],
               "bones": [dict(b, parent=b["parent"] + 1) for b in o["bones"]]} for o in t["things"]]
    out = {"models": models, "things": things}
    if "tram" in t:
        out["tram"] = {"model": t["tram"]["model"] + 1, **({"far": t["tram"]["far"]} if "far" in t["tram"] else {})}
    return out


def _effects(t, mat):
    """picture.json's sun and loops for Lua"""
    out, times = {}, np.array([1] + [PLACE] * 9 + [TURN] * 4 + [1] * 4)
    if "sun" in t:
        s = t["sun"]
        out["sun"] = {"at": s["at"], "core": {"mat": mat(dict(s["core"], how="add"), True), "tris": _whole(s["core"]["tris"])},
                      **{k: dict({x: v for x, v in s[k].items() if x != "pic"}, mat=mat(dict(s[k], how="add"), True)) for k in ("halo", "flash") if k in s}}
    if t.get("faces"):
        out["faces"] = [{"mat": mat(l, fx=True), "how": l["how"], "face": l["face"], "tris": _whole(l["tris"]), **{k: l[k] for k in ("at", "turn") if k in l}, **_more(l)} for l in t["faces"]]
    out["loops"] = [{"mat": mat(l, True), "len": l["len"], "drops": l["drops"], "tris": np.round(np.asarray(l["tris"], float).reshape(-1, len(times)) * times).astype(np.int64).reshape(-1).tolist()}
                    for l in t.get("loops", [])]
    return out


def _sound(src, key, out, p, log):
    """the tram's sounds to their place, their names into the table; without them the tram is silent"""
    for wav, field in (("tram", "sound"), ("jump", "jump"), ("jumpon", "jumpon")):
        name = "%s_%s.wav" % (key, wav)
        if not os.path.isfile(os.path.join(src, key, wav + ".wav")):
            continue
        try:
            os.makedirs(os.path.join(out, *SOUND), exist_ok=True)
            safe.patient(shutil.copyfile, os.path.join(src, key, wav + ".wav"), os.path.join(out, *SOUND, name))
            p["objects"]["tram"][field] = "/".join(SOUND[1:]) + "/" + name
        except (OSError, KeyError) as e:
            log("town: %s: the tram has no sound %s: %s: %s" % (key, wav, type(e).__name__, e))


def _undo(d, before, made):
    """takes away what was made since `before` (a copy of made)"""
    for n in os.listdir(d):
        if os.path.splitext(n)[0] not in before and not n.endswith(AHEAD):
            safe.drop(os.path.join(d, n))
    made.clear()
    made.update(before)


def _picture(src, key, d, made, log, ready={}):
    """-> the Lua table; made = {name: its size in bytes}, shared by the areas; ready = _ahead's"""
    with open(os.path.join(src, key, "picture.json"), encoding="utf-8") as f:
        t = json.load(f)
    if t.get("v") != 1:
        raise ValueError("picture.json: version %r" % t.get("v"))

    after = t["shade"]["after"] if "shade" in t else None
    t["layers"], after = over.lift(t["layers"], after)
    if after is not None:
        t["shade"]["after"] = after

    def film(l):
        return {"film": [[mat(dict(l, pic=p)), n] for p, n in l["film"]]} if "film" in l else {}

    def mat(l, sky=False, fx=False):
        p = t["pics"][l["pic"]]
        name = _name(p)
        if name not in made:
            to = os.path.join(d, name + ".vtf")
            if name in ready and os.path.isfile(os.path.join(d, name + AHEAD)):
                safe.patient(os.replace, os.path.join(d, name + AHEAD), to)
                made[name] = ready[name]
            else:
                made[name] = _texture(os.path.join(src, "pics", p["file"]), p, to)
        kind = "solid" if p.get("alpha") == "whole" else "half" if p.get("alpha") else l["how"]     # (picture.py `alpha`: only pictures of cut lists have one)
        m = name + "_" + (l["how"] + "_sky" if sky else _own(l) + "_fx" * fx) + ("_half" if kind == "half" else "")     # (the game sets brightness and movement of the sky's on their own)
        if m not in made:
            _material(os.path.join(d, m + ".vmt"), name, kind)
            made[m] = 0
        return "kh2sora/town/" + m
    out = {"v": 1, "key": key, "layers": [{"cell": l["cell"], "mat": mat(l), "how": l["how"], "order": l["order"], "tris": _whole(l["tris"]), **_more(l), **film(l)} for l in t["layers"]],
           "sky": [{"mat": mat(l, True), "how": l["how"], "times": l.get("times", 1), "u": l["move"][0], "v": l["move"][1], "fine": FINE, "tris": _whole(l["tris"], FINE),
                    **({"second": True} if l.get("second") else {})} for l in t["sky"]]}
    if "with" in t:
        out["with"] = t["with"]
    if "fog" in t:
        out["haze"], out["light"] = t["fog"], t["light"]
    if "behind" in t:
        out["behind"] = t["behind"]
    if "shade" in t:
        out["shade"] = dict(t["shade"], faces=[[f[0]] + np.round(np.asarray(f[1:], float) * PLACE).astype(np.int64).tolist() for f in t["shade"]["faces"]])
    if "glow" in t:
        out["glow"] = dict({k: v for k, v in t["glow"].items() if k == "on"}, lists=[{"mat": mat(l), "tris": _whole(l["tris"])} for l in t["glow"]["lists"]])
    if "fx" in t:
        before = dict(made)
        try:
            out["fx"] = _effects(t["fx"], mat)
        except Exception as x:   # the houses do not hang on them
            _undo(d, before, made)
            log("town: %s: without its sun, smoke and water: %s: %s" % (key, type(x).__name__, x))
    if "objects" in t:
        before = dict(made)
        try:
            out["objects"] = _objects(t["objects"], mat)
        except Exception as x:   # the houses do not hang on them
            _undo(d, before, made)
            log("town: %s: without its moving things: %s: %s" % (key, type(x).__name__, x))
    return out


def _put(out, name, t):
    p = os.path.join(out, *GEN, name)
    with open(p, "w", encoding="ascii", newline="\n") as f:
        f.write(_HEAD % huddata.lua(t))


def _dump(path, b):
    with open(path, "wb") as f:
        f.write(b)


def _packed(t, head, parts, log):
    """the parts' numbers as one file (townpack.py) | None: they stay text"""
    if not parts or os.environ.get(PLAIN) == "1":
        return None
    loops = {id(l) for l in t.get("fx", {}).get("loops", ())}
    try:
        return townpack.pack(t["key"], head["sum"], [p["tris"] for p in parts], {n: LOOP for n, l in enumerate(_lists(t), 1) if id(l) in loops})
    except Exception as x:   # (nothing is lost: the game reads both)
        log("town: %s: its numbers are not packed: %s: %s" % (t["key"], type(x).__name__, x))
        return None


def _lists(t):
    return [*t["layers"], *t["sky"], *(l for m in t.get("objects", {"models": ()})["models"] for l in m["lists"]), *t.get("glow", {"lists": ()})["lists"],
            *([t["fx"]["sun"]["core"]] if "sun" in t.get("fx", ()) else ()), *t.get("fx", {"loops": ()})["loops"], *t.get("fx", {}).get("faces", ())]


def _cut(t):
    """-> (the head, [part, ..]); a small table: (it, [])"""
    text = huddata.lua(t)
    if len(text) <= PART:
        return t, []
    step, parts, now, size = 9 * 3 * 32, [], [], 0        # (whole triangles; many are looked at together)
    mark = {"v": t["v"], "key": t["key"], "sum": hashlib.sha1(text.encode()).hexdigest()[:12]}
    for n, l in enumerate(_lists(t), 1):
        for k in range(0, len(l["tris"]), step):
            some = l["tris"][k:k + step]
            more = sum(map(len, map(str, some))) + len(some)
            if now and size + more > PART:
                parts.append(now)
                now, size = [], 0
            if now and now[-1][0] == n:
                now[-1][1].extend(some)
            else:
                now.append([n, some])
            size += more
    parts.append(now)
    number = iter(range(1, 1 << 30))

    def short(ls):
        return [dict(l, tris=next(number)) for l in ls]
    head = dict(t, parts=len(parts), sum=mark["sum"], layers=short(t["layers"]), sky=short(t["sky"]))
    if "objects" in t:
        head["objects"] = dict(t["objects"], models=[dict(m, lists=short(m["lists"])) for m in t["objects"]["models"]])
    if "glow" in t:
        head["glow"] = dict(t["glow"], lists=short(t["glow"]["lists"]))
    if "fx" in t:                                              # (all in the order of _lists)
        fx = head["fx"] = dict(t["fx"])
        if "sun" in fx:
            fx["sun"] = dict(fx["sun"], core=short([fx["sun"]["core"]])[0])
        fx["loops"] = short(fx["loops"])
        if "faces" in fx:
            fx["faces"] = short(fx["faces"])
    return head, [dict(mark, part=i, tris=p) for i, p in enumerate(parts, 1)]


def _plates(src, keys, out, d, log):
    """the pictures of the places' names. One that is broken: that place's name is written"""
    some, pages, size = {}, [], 0

    def bad(key, x):
        log("town: %s: no picture of its name: %s: %s" % (key, type(x).__name__, x))
        del some[key]
    for key in keys:
        if os.path.isfile(os.path.join(src, key, plate.TABLE)):
            try:
                with open(os.path.join(src, key, plate.TABLE), encoding="ascii") as f:
                    t = json.load(f)
                with Image.open(os.path.join(src, key, plate.PICTURE)) as im:
                    some[key] = {x: t[x] for x in ("times", "most", "quads")}, im.convert("RGBA")
            except Exception as x:
                some[key] = None
                bad(key, x)
    try:
        for n, (page, where) in enumerate(plate.pack(some, bad=bad), 1):
            name = "plate_%d" % n
            pages.append({"mat": "kh2sora/town/" + name, "w": page.width, "h": page.height})
            size += safe.patient(dxt.vtf_blocks, os.path.join(d, name + ".vtf"), *page.size, "dxt5", [plate.dxt5(page)], dxt.CLAMP | ALONE)
            with open(os.path.join(d, name + ".vmt"), "w", encoding="ascii", newline="\n") as f:
                f.write(_PLATE % name)
            for (key, i), at in where.items():
                some[key][0]["quads"][i][4:] = [*at, some[key][0]["quads"][i][8], len(pages)]
        if pages:
            safe.patient(_put, out, "town_names.lua", {"v": 2, "pages": pages, "rows": {k: t for k, (t, _) in some.items()}})
    except Exception as x:
        safe.drop(os.path.join(out, *GEN, "town_names.lua"))
        for n in range(1, len(pages) + 1):
            for e in (".vtf", ".vmt"):
                safe.drop(os.path.join(d, "plate_%d%s" % (n, e)))
        log("town: no pictures of the names: %s: %s" % (type(x).__name__, x))
        some = {}
    log("town: pictures of names: %d, %.1f MB" % (len(some), size / 1e6))


def _drop(out, key):
    """the picture's table, whole or cut or packed"""
    g = os.path.join(out, *GEN)
    safe.drop(os.path.join(out, *PACKED, key + ".dat"))
    for n in os.listdir(g):
        if n.startswith("town_%s_pic" % key):
            safe.drop(os.path.join(g, n))


def _made(src):
    """the areas the bake calls made; None = it does not say (not there, or broken)"""
    try:
        with open(os.path.join(src, "made.json"), encoding="utf-8") as f:
            made = json.load(f)["made"]
        return made if isinstance(made, list) else None
    except (OSError, ValueError, KeyError, TypeError):
        return None


def build(bake, out, log=print, jobs=1):
    """jobs = how many pictures are packed at a time (town/side.py) -> [the areas that are made]"""
    clear_output(out)
    src, done, made = os.path.join(bake, "town"), [], {}
    keys = sorted(k for k in (os.listdir(src) if os.path.isdir(src) else ()) if os.path.isfile(os.path.join(src, k, "ground.json")))
    listed = _made(src)
    lost = [k for k in listed or () if isinstance(k, str) and k not in keys and (k not in areas.ALL or k in areas.AREAS)]
    keys = [k for k in keys if listed is None or k in listed]
    shut = [k for k in keys if k in areas.ALL and k not in areas.AREAS]   # a developer's bake: areas.py `later`
    if shut:
        log("town: not open yet, left out: %s" % " ".join(shut))
        keys = [k for k in keys if k not in shut]

    def tell(key, what):
        log("Twilight Town: %s %s" % ("the " + areas.ALL[key].name if key in areas.ALL else key, what))   # tools/Setup.ps1 shows it
    for key in lost:     # the bake made it, and its ground has gone since
        log("town: %s: its ground.json is not there" % key)
        tell(key, "is not in this build")
    if not keys:
        log("town: none (no Twilight Town in this bake)")
        return done
    d = os.path.join(out, *MATS)
    for p in (d, os.path.join(out, *GEN)):
        os.makedirs(p, exist_ok=True)

    for key in keys:   # first the grounds of all: whatever a picture does, one can stand there
        name = "town_%s.lua" % key
        try:
            with open(os.path.join(src, key, "ground.json"), encoding="utf-8") as f:
                t = json.load(f)
            if t.get("v") != 1:
                log("town: %s: another version of the bake (%r)" % (key, t.get("v")))
                tell(key, "is not in this build: its bake is of another version")
                continue
            faces, groups = [*t["body"]], t.pop("mobs", None)
            safe.patient(_put, out, name, t)
        except Exception as x:   # half a file, one that is no such table, no room, held: the other areas are made
            safe.drop(os.path.join(out, *GEN, name))
            log("town: %s: ground: %s: %s" % (key, type(x).__name__, x))
            tell(key, "is not in this build" + (safe.why(x) and ": " + safe.why(x)))
            continue
        done.append(key)
        log("town: %s: ground %d faces" % (key, len(faces)))
        if groups:
            try:
                os.makedirs(os.path.join(out, *GEN, MOBS), exist_ok=True)
                safe.patient(_put, out, MOBS + "/" + name[len("town_"):], {"v": 1, "key": key, "mobs": groups})
            except Exception as x:   # the ground does not hang on them
                safe.drop(os.path.join(out, *GEN, MOBS, key + ".lua"))
                log("town: %s: without its enemies: %s: %s" % (key, type(x).__name__, x))
    ready = _ahead(src, done, d, jobs)
    for key in done:
        if not os.path.isfile(os.path.join(src, key, "picture.json")):
            log("town: %s: ground only, no pictures in this bake" % key)
            continue
        before = dict(made)
        try:
            p = _picture(src, key, d, made, log, ready)
            _sound(src, key, out, p, log)
            head, parts = _cut(p)
            b = _packed(p, head, parts, log)
            if b:
                os.makedirs(os.path.join(out, *PACKED), exist_ok=True)
                safe.patient(_dump, os.path.join(out, *PACKED, key + ".dat"), b)
                head, parts = dict(head, pack=1), []
            for i, q in enumerate(parts, 1):
                safe.patient(_put, out, "town_%s_pic_%d.lua" % (key, i), q)
            safe.patient(_put, out, "town_%s_pic.lua" % key, head)     # (the last: where it is, all of it is)
            log("town: %s: %d layers, %d materials, sky %d, moving %d" % (key, len(p["layers"]), len({l["mat"] for l in p["layers"]}), len(p["sky"]), len(p.get("objects", {"things": ()})["things"])))
        except Exception as x:   # whatever a broken picture does (no memory left too): the ground stays, and nothing of this picture
            _drop(out, key)
            _undo(d, before, made)
            log("town: %s: picture: %s: %s" % (key, type(x).__name__, x))
            tell(key, "has no pictures in this build%s: it is shown in plain colours" % (safe.why(x) and " (%s)" % safe.why(x)))
    for n in os.listdir(d):
        if n.endswith(AHEAD):                                  # (nobody has asked for it)
            safe.drop(os.path.join(d, n))
    _plates(src, done, out, d, log)
    log("town: %s, textures %.1f MB -> %s" % (" ".join(done) or "none", sum(made.values()) / 1e6, d))
    return done
