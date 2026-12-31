"""The HUD bake for the Lua side (HUD plan H1): <bake>/hud (builder/hud/hudbake.py) -> gen/hud.lua + VTF / VMT sheets.

Writes (all KH2-derived, git-ignored):
  <out>/lua/kh2sora/gen/hud.lua             the layout table (below)
  <out>/materials/kh2sora/hud/<sheet>.vtf   the sheets as uncompressed BGRA8888 VTF 7.2, no mips, clamped, padded to a
  <out>/materials/kh2sora/hud/<sheet>.vmt   power of two (UnlitGeneric, vertex colour + alpha: surface.SetMaterial)
gen/hud.lua = `return { v, sheets, cols, seqs, layouts, font, icons, labels, abilities, pieces, counts, ... }`:
  sheets[name]  {mat = "kh2sora/hud/<name>", w, h (the art in px), tw, th (the VTF, padded), ps2w, ps2h (the PS2 texture
                the sprite rects are in; nil for face / font / icon), scale (HD px per PS2 px), src}
  seqs[name]    {sheet, sprites, parts, sgroups, anims, agroups}: arrays indexed from 0 as KH2 counts them (sprite 106,
                sg 91, ag 38 ...); each row is an array in the order cols.<sprite|part|sgroup|anim|agroup> names
  layouts.camp  {props, groups} (0-based, cols.prop / cols.lgroup)
  font          {sheet = "font", cols, cell = {w, h} (PS2 px), first, widths[0..] (advance per cell), src}
  icons         {sheet = "icon", cols, cell, widths[0..] | nil, buttons{ps_triangle = 67, ...}, src}
  labels[key]   {msg (sys.bar id), codes = {KH2 text bytes} (draw them with the font sheet), text (readable, logs)}
  abilities     {{item, cat, cat_name, ap, name = label key, desc = label key}, ...} in 03system order
  pieces        builder/hud/pieces.py PIECES (KH2 positions / ids, each with its src tag)
The other command menu looks (menu looks plan; <bake>/hud/looks.json, optional as a whole and one by one):
  <out>/lua/kh2sora/gen/looks/<key>.lua     `return {v = 1, key, sheets = {command = <as sheets[name]>}, seqs = {command = <as
                                            seqs[name]>}}`: gen/hud.lua's shape, so core/huddata.lua / hudseq.lua read it
  <out>/materials/kh2sora/hud/look_<picture>.vtf / .vmt   (two looks with the same pixels share one picture)
  in a folder of their own: the server sends and hashes gen/*.lua only. A look that cannot be converted is left out (one line
  `kh2sora: HUD look <key> left out: <why>`); then `kh2sora: HUD looks N (M textures)`. gen/hud.lua does not depend on them.
No bake (<bake>/hud/hud.json missing: an older build) = an earlier hud.lua / sheets removed and ONE log line
`kh2sora: HUD fallback: no hud bake (...)`. Success logs `kh2sora: HUD gen sheets=N seqs=N labels=N -> <file>`.
  standalone: <kit python> -I builder/gmod/huddata.py --bake <Build-KH2 out> --out <addon dir>
"""
import argparse
import json
import math
import os
import re
import shutil
import struct
import sys

from PIL import Image

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

VTF_CLAMPS, VTF_CLAMPT, VTF_NOMIP, VTF_NOLOD, VTF_EIGHTBITALPHA = 0x4, 0x8, 0x100, 0x200, 0x2000
VTF_BGRA8888 = 12
MAT_DIR = ("materials", "kh2sora", "hud")
GEN = ("lua", "kh2sora", "gen", "hud.lua")
LOOKS_DIR = ("lua", "kh2sora", "gen", "looks")
COSTUME_DIR = ("lua", "kh2sora", "gen", "costume")
SCOPE_DIR = ("lua", "kh2sora", "gen", "scope")
ZERO_BASED_SEQ = ("sprites", "parts", "sgroups", "anims", "agroups")


class Zero(list):
    """a list written as a 0-based Lua array ({[0]=a,b,c})"""


_IDENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
_LUA_KEYWORDS = {"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if", "in", "local",
                 "nil", "not", "or", "repeat", "return", "then", "true", "until", "while"}


def _num(v):
    if v != v or v in (math.inf, -math.inf):
        raise ValueError(f"not a finite number: {v}")
    r = repr(float(v))
    return r[:-2] if r.endswith(".0") else r


def _str(s):
    out = ['"']
    for ch in s:
        o = ord(ch)
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\n":
            out.append("\\n")
        elif o < 32 or o > 126:
            out.append("\\%03d" % o if o < 256 else "?")
        else:
            out.append(ch)
    return "".join(out) + '"'


def lua(v):
    """Lua text: None nil, bool, int, float, str (escaped), list (1-based), Zero (0-based), dict (ident / [key] keys)"""
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return _num(v)
    if isinstance(v, str):
        return _str(v)
    if isinstance(v, Zero):
        if not v:
            return "{}"
        return "{[0]=" + ",".join(lua(x) for x in v) + "}"
    if isinstance(v, (list, tuple)):
        if len(v) > 8 and set(map(type, v)) == {int}:              # (long lists of whole numbers: the town has 20 million in them)
            return "{" + ",".join(map(str, v)) + "}"
        return "{" + ",".join(lua(x) for x in v) + "}"
    if isinstance(v, dict):
        parts = []
        for k in sorted(v, key=lambda k: (isinstance(k, str), k)):
            if isinstance(k, str) and _IDENT.match(k) and k not in _LUA_KEYWORDS:
                key = k
            elif isinstance(k, str):
                key = "[" + _str(k) + "]"
            else:
                key = f"[{k}]"
            parts.append(f"{key}={lua(v[k])}")
        return "{" + ",".join(parts) + "}"
    raise TypeError(type(v))


def _pow2(n):
    p = 1
    while p < n:
        p *= 2
    return p


def vtf_rgba_pad(w, h, rgba):
    """RGBA bytes (w x h) -> (tw, th, BGRA bytes padded with transparent px to powers of two)"""
    tw, th = _pow2(w), _pow2(h)
    im = Image.frombytes("RGBA", (w, h), bytes(rgba))
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    canvas.paste(im, (0, 0))
    return tw, th, canvas.tobytes("raw", "BGRA")


def write_vtf(path, w, h, bgra):
    """VTF 7.2, one frame, one mip, BGRA8888, no low-res image (80-byte header)"""
    flags = VTF_CLAMPS | VTF_CLAMPT | VTF_NOMIP | VTF_NOLOD | VTF_EIGHTBITALPHA
    head = struct.pack("<4s2IIHHIHH4x3f4xfIBIBBH", b"VTF\0", 7, 2, 80, w, h, flags, 1, 0, 0.0, 0.0, 0.0, 1.0,
                       VTF_BGRA8888, 1, 0xFFFFFFFF, 0, 0, 1)
    head += b"\0" * (80 - len(head))
    with open(path, "wb") as f:
        f.write(head + bgra)


def write_vmt(path, name):
    with open(path, "w", encoding="ascii", newline="\n") as f:
        f.write('"UnlitGeneric"\n{\n'
                f'\t"$basetexture" "kh2sora/hud/{name}"\n'
                '\t"$translucent" "1"\n\t"$vertexalpha" "1"\n\t"$vertexcolor" "1"\n\t"$ignorez" "1"\n\t"$nocull" "1"\n}\n')


def clear_output(out):
    p = os.path.join(out, *GEN)
    if os.path.isfile(p):
        os.remove(p)
    shutil.rmtree(os.path.join(out, *LOOKS_DIR), ignore_errors=True)
    shutil.rmtree(os.path.join(out, *COSTUME_DIR), ignore_errors=True)
    shutil.rmtree(os.path.join(out, *SCOPE_DIR), ignore_errors=True)
    shutil.rmtree(os.path.join(out, *MAT_DIR), ignore_errors=True)


def _sheet_row(s, mat, size):
    return {"mat": f"kh2sora/hud/{mat}", "w": s["w"], "h": s["h"], "tw": size[0], "th": size[1], "ps2w": s["ps2w"],
            "ps2h": s["ps2h"], "scale": s["scale"], "src": s["src"]}


def _seq_row(s, sheet):
    return dict({"sheet": sheet}, **{k: Zero(s[k]) for k in ZERO_BASED_SEQ})


def _light_row(r):
    """hud/scopepic.py light(): {n, at = {tint: {sprite colour: layer}}}; JSON made the numbers words"""
    return {"n": r["n"], "at": {int(t): {int(s): k for s, k in v.items()} for t, v in r["at"].items()}, **{k: r[k] for k in ("once", "ag") if k in r}}


def _write_sheet(png, mats, name):
    """a picture -> <mats>/<name>.vtf + .vmt; returns the VTF's size"""
    with Image.open(png) as im:
        rgba = im.convert("RGBA")
        w, h = rgba.size
        tw, th, bgra = vtf_rgba_pad(w, h, rgba.tobytes())
    write_vtf(os.path.join(mats, name + ".vtf"), tw, th, bgra)
    write_vmt(os.path.join(mats, name + ".vmt"), name)
    return tw, th


def _copy_png(png, mats, name):
    """a picture -> <mats>/<name>.png, which GMod reads as it is; returns its size. Pixel for pixel what _write_sheet's shows (measured in the game,
    2026-12-24: 28 of 28 the same) in a ninth of the size; read one a frame (cl_hud.lua): about 7 ms each. Sides that are no power of two: padded"""
    os.makedirs(mats, exist_ok=True)
    to = os.path.join(mats, name + ".png")
    with Image.open(png) as im:
        w, h = im.size
        if not (w & (w - 1) or h & (h - 1)):
            shutil.copyfile(png, to)
            return w, h
        rgba = im.convert("RGBA")
        tw, th, bgra = vtf_rgba_pad(w, h, rgba.tobytes())
    Image.frombytes("RGBA", (tw, th), bytes(bgra), "raw", "BGRA").save(to)
    return tw, th


def _write_gen(path, t):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    lines = ["-- GENERATED by builder/gmod/huddata.py from the KH2 HUD bake: KH2-derived, never commit.",
             "-- Layout: builder/gmod/huddata.py docstring. Sources: each sheet / piece carries its src tag.",
             "return {"]
    for k in sorted(t):
        lines.append(f"{k}={lua(t[k])},")
    lines.append("}")
    with open(path, "w", encoding="ascii", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def build_looks(src, out, log=print):
    """<bake>/hud/looks.json -> gen/looks/*.lua + look_*.vtf; a bad look costs only itself. Returns the looks written"""
    js = os.path.join(src, "looks.json")
    if not os.path.isfile(js):
        log("kh2sora: HUD looks 0 (no looks in this bake)")
        return []
    try:
        with open(js, encoding="utf-8") as f:
            k = json.load(f)
        sheets, seqs = dict(k["sheets"]), dict(k["seqs"])
    except (OSError, ValueError, KeyError, TypeError) as e:
        log(f"kh2sora: HUD looks 0 (looks.json does not read: {e})")
        return []
    mats, pictures, done = os.path.join(out, *MAT_DIR), {}, []
    for key in sorted(sheets):
        mat = None
        try:
            s = sheets[key]
            pic = s["file"]
            mat = "look_" + os.path.splitext(os.path.basename(pic))[0]
            seq = _seq_row(seqs[key], "command")
            if pic not in pictures:
                pictures[pic] = _write_sheet(os.path.join(src, pic), mats, mat)
            _write_gen(os.path.join(out, *LOOKS_DIR, key + ".lua"),
                       {"v": 1, "key": key, "sheets": {"command": _sheet_row(s, mat, pictures[pic])}, "seqs": {"command": seq}})
            done.append(key)
        except Exception as e:  # cosmetic: the HUD and the other looks stay
            log(f"kh2sora: HUD look {key} left out: {type(e).__name__}: {e}")
            old = [os.path.join(out, *LOOKS_DIR, key + ".lua")]
            if mat and s["file"] not in pictures:
                old += [os.path.join(mats, mat + x) for x in (".vtf", ".vmt")]
            for p in old:
                if os.path.isfile(p):
                    os.remove(p)
    log(f"kh2sora: HUD looks {len(done)} ({len(pictures)} textures)")
    return done


def build_costumes(src, out, log=print):
    return build_extra(src, out, ("costume", "cos_", COSTUME_DIR, "costume portraits"), log)


def build_scopes(src, out, log=print):
    """<bake>/hud/scope/<boss>.json (hud/scopepic.py) -> gen/scope/<boss>.lua, the same with ags and cover + scope_<boss>.png"""
    return build_extra(src, out, ("scope", "scope_", SCOPE_DIR, "scope pictures"), log)


def build_extra(src, out, what, log=print):
    """<bake>/hud/costume/<key>.json (hud/costumefaces.py) -> gen/costume/<key>.lua {v, key, sheets, seqs} + cos_<key>_<n>.png; one that does not read costs
    only itself. As the looks: never sent, never hashed, each PC's own. Returns the keys written"""
    sub, pre, gen, word = what
    d, mats, done = os.path.join(src, sub), os.path.join(out, *MAT_DIR), []
    for fn in sorted(os.listdir(d)) if os.path.isdir(d) else ():
        key, ext = os.path.splitext(fn)
        if ext != ".json":
            continue
        try:
            with open(os.path.join(d, fn), encoding="utf-8") as f:
                k = json.load(f)
            sheets, sizes = {}, {}
            for name, s in k["sheets"].items():
                mat = pre + os.path.splitext(os.path.basename(s["file"]))[0]
                if mat not in sizes:
                    sizes[mat] = _copy_png(os.path.join(src, s["file"]), mats, mat)
                sheets[name] = _sheet_row(s, mat + ".png", sizes[mat])
            t = {"v": 1, "key": key, "sheets": sheets, "seqs": {n: _seq_row(q, n) for n, q in k["seqs"].items()}}
            _write_gen(os.path.join(out, *gen, key + ".lua"), dict(t, **{n: k[n] for n in ("ags", "cover") if n in k}, **({"light": _light_row(k["light"])} if k.get("light") else {})))
            done.append(key)
        except Exception as e:  # cosmetic: his normal portraits are shown
            log(f"kh2sora: HUD {word} {key} left out: {type(e).__name__}: {e}")
            for p in os.listdir(mats):
                if p.startswith((f"{pre}{key}_", f"{pre}{key}.")):
                    os.remove(os.path.join(mats, p))
    if done:
        log(f"kh2sora: HUD {word} {len(done)} ({', '.join(done)})")
    return done


def drop_costume(out, key):
    """a costume that failed later: its portraits"""
    d = os.path.join(out, *MAT_DIR)
    for p in [os.path.join(out, *COSTUME_DIR, key + ".lua")] + [os.path.join(d, fn) for fn in (os.listdir(d) if os.path.isdir(d) else ()) if fn.startswith(f"cos_{key}_")]:
        if os.path.isfile(p):
            os.remove(p)


def table(hud, sizes):
    """hud.json + {sheet: (tw, th)} -> the gen/hud.lua table"""
    sheets = {n: _sheet_row(s, n, sizes[n]) for n, s in hud["sheets"].items()}
    seqs = {n: _seq_row(s, s["sheet"]) for n, s in hud["seqs"].items()}
    layouts = {n: {"props": Zero(l["props"]), "groups": Zero(l["groups"]), "src": l["src"]} for n, l in hud["layouts"].items()}
    font = dict(hud["font"], widths=Zero(hud["font"]["widths"]))
    icons = dict(hud["icons"])
    if icons.get("widths") is not None:
        icons["widths"] = Zero(icons["widths"])
    return {"v": hud["v"], "sheets": sheets, "cols": hud["cols"], "seqs": seqs, "layouts": layouts, "font": font,
            "icons": icons, "labels": hud["labels"], "labels_src": hud["labels_src"], "abilities": hud["abilities"],
            "abilities_src": hud["abilities_src"], "pieces": hud["pieces"], "counts": hud["counts"]}


def build(bake, out, log=print):
    """returns "ok" or "no hud" (nothing written, old output removed, one log line)"""
    src = os.path.join(bake, "hud")
    hj = os.path.join(src, "hud.json")
    clear_output(out)
    if not os.path.isfile(hj):
        log(f"kh2sora: HUD fallback: no hud bake ({hj} missing: made before the HUD bake; GMod HUD stays)")
        return "no hud"
    with open(hj, encoding="utf-8") as f:
        hud = json.load(f)
    mats = os.path.join(out, *MAT_DIR)
    os.makedirs(mats, exist_ok=True)
    sizes = {n: _write_sheet(os.path.join(src, s["file"]), mats, n) for n, s in hud["sheets"].items()}
    t = table(hud, sizes)
    gen = os.path.join(out, *GEN)
    _write_gen(gen, t)
    log(f"kh2sora: HUD gen sheets={len(sizes)} seqs={len(t['seqs'])} labels={len(t['labels'])} -> {gen}")
    try:
        build_looks(src, out, log)
    except Exception as e:  # cosmetic: gen/hud.lua and its sheets stand without the looks
        log(f"kh2sora: HUD looks 0 ({type(e).__name__}: {e})")
        shutil.rmtree(os.path.join(out, *LOOKS_DIR), ignore_errors=True)
        for n in os.listdir(mats):
            if n.startswith("look_"):
                os.remove(os.path.join(mats, n))
    build_costumes(src, out, log)
    build_scopes(src, out, log)
    return "ok"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--bake", required=True, help="Build-KH2 output folder (hud/hud.json)")
    ap.add_argument("--out", required=True, help="addon folder: lua/kh2sora/gen/hud.lua + materials/kh2sora/hud")
    a = ap.parse_args(argv)
    if devpaths.in_real_gmod(a.out):
        raise SystemExit(f"hud: {a.out} is in the real GMod install (never write there)")
    build(a.bake, a.out)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
