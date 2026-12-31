"""HUD bake (HUD plan H1, spec our notes G1): KH2's own HUD art and
sequence data from the user's KH2 extract -> <out>/hud.json + <out>/sheets/*.png. Build output only: never commit it.

  <kit python> -I builder/hud/hudbake.py --kh2 <KH2 extract> --out <dir> [--recipe <sounds_recipe.json>] [--ps2]
                                         [--contact <png>]
--ps2 = the extract comes from the PS2 disc (builder/ps2/unpack.py + picklooks.py --iso): the same files and the same hud.json,
but every picture is the disc's own, at its own size (builder/hud/disc.py: sheets scale 1, font and icons 2), and the text is
English words (builder/hud/disctext.py), as the disc's is Japanese.
Run by tools/Build-KH2.ps1 (<Work>/kh2 -> <Out>/hud); Convert-Sora (builder/gmod/huddata.py) turns <Out>/hud into
lua/kh2sora/gen/hud.lua + materials/kh2sora/hud/*.vtf.

Reads (pieces.py names them): the gauge sheet es0field.2dd 'gaug', the command sheet tt0command.2dd 'comw', the camp
sheet camp.2ld (both of its sequences + the layout), their HD PNGs, Sora's portrait p_ex100 (BGRA DDS), the HD sys font
and icon sheets of fontimage.bar, fontinfo.bar 'sys' advances, sys.bar label text, the 03system ability rows (AP cost,
category, name / description), and (optional) the sounds recipe's hud.icon_widths (mined from the KH2 FM exe).
Writes hud.json: sheets (file, size, PS2 size, HD scale), seqs (rows as arrays, `cols` names the fields), layouts,
font, icons (+ button cells), labels (KH2 text codes + a readable text), abilities, pieces (pieces.PIECES) and counts.
Also writes costume/*.json + *.png, the world costumes' portraits (costumefaces.py), scope/*.json + *.png, a boss's gun scope (scopepic.py), and looks.json + looks/*.png: the other command menu looks (pieces.LOOKS), {v, sheets{key}, seqs{key}} shaped as in
hud.json, whose content does not depend on them. Optional, one by one: a look that is missing or does not read is left out
(`hud: look <key> left out: <why>`); looks with the same pixels share one picture.
A missing file (no KH2 install, a partial extract) = nothing written, ONE log line
`hud: no hud bake: ...`, exit 0. Success logs `kh2sora: HUD bake sprites=N groups=N labels=N`.
"""
import argparse
import hashlib
import json
import os
import shutil
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from hud import disc, disctext, kh2hud, pieces  # noqa: E402

from PIL import Image  # noqa: E402  (the kit's python has Pillow)


def needed(ps2=False):
    if ps2:
        return [f2d for f2d, _name, _png in pieces.SHEETS.values()] + [pieces.DISC_FACE, pieces.DISC_FONT, pieces.FONTINFO,
                                                                      pieces.SYSTEM]
    rels = []
    for f2d, _name, png in pieces.SHEETS.values():
        rels += [f2d, png]
    return rels + [pieces.FACE, pieces.FONT_PNG, pieces.ICON_PNG, pieces.FONTINFO, pieces.SYSBAR, pieces.SYSTEM]


def _read(kh2, rel):
    with open(os.path.join(kh2, rel), "rb") as f:
        return f.read()


def _seq_json(s, sheet):
    return {"sheet": sheet, "sprites": [list(r) for r in s["sprites"]], "parts": [list(r) for r in s["parts"]],
            "sgroups": [list(r) for r in s["sgroups"]], "anims": [list(r) for r in s["anims"]],
            "agroups": [list(r) for r in s["agroups"]]}


def _imgd_in(b):
    i = b.find(b"IMGD")
    if i < 0:
        raise ValueError("no IMGD")
    return kh2hud.imgd_size(b[i:])


def _copy_png(src, dst):
    with Image.open(src) as im:
        im.load()
        w, h = im.size
    shutil.copyfile(src, dst)
    return w, h


def _dds_png(b, dst):
    """an uncompressed 32-bit BGRA DDS (the KH2 PC pkgs' shopface faces: 128-byte header, height @12, width @16)"""
    h, w = int.from_bytes(b[12:16], "little"), int.from_bytes(b[16:20], "little")
    if len(b) < 128 + w * h * 4:
        raise ValueError("face DDS is not uncompressed BGRA8")
    Image.frombytes("RGBA", (w, h), b[128:128 + w * h * 4], "raw", "BGRA").save(dst)
    return w, h


def _disc_png(imgd, dst):
    im = disc.picture(imgd)
    im.save(dst)
    return im.size


def _actor_face(kh2, rel, hd, dst, name, ps2=False, faces=None):
    """KH2's HP-gauge face of an actor archive (entry 'face': IMGD + SEQD) -> (sheet row, sequence row of sheet `name`); its
    picture to dst.
    PC: the HD picture `hd` (a whole multiple of the IMGD), or the IMGD's own picture at scale 1 when `hd` is missing (then the
    row has "hd_missing"); PS2: the IMGD itself, or `hd` below `faces` (the player's own PC copy, picklooks.py --faces) when it is there: the
    archives are the same ones, so the disc's cells fit it. Raises on anything else missing / unreadable"""
    b = _read(kh2, rel)
    imgd = kh2hud.bar_entry(b, "face", b"IMGD")
    ps2w, ps2h = kh2hud.imgd_size(imgd)
    s = kh2hud.read_seqd(kh2hud.bar_entry(b, "face", b"SEQD"))
    for k in ("sprites", "parts", "sgroups", "anims", "agroups"):
        if not s[k]:
            raise ValueError(f"no {k}")
    seq = _seq_json(s, name)
    own = ps2 and faces and os.path.isfile(os.path.join(faces, hd))
    if (ps2 and not own) or not os.path.isfile(os.path.join(faces if own else kh2, hd)):
        w, h = _disc_png(imgd, dst)
        disc.inset(seq)
        src = f"DATA {rel} 'face' " + ("(PS2 disc)" if ps2 else f"(its PS2 picture: no {hd})")
        row = {"w": w, "h": h, "ps2w": ps2w, "ps2h": ps2h, "scale": 1, "src": src}
        if not ps2:
            row["hd_missing"] = True
        return row, seq
    w, h = _dds_png(_read(faces if own else kh2, hd), dst)
    if not ps2w or w % ps2w or h * ps2w != w * ps2h:
        raise ValueError(f"picture {w} x {h} is not a whole multiple of the IMGD {ps2w} x {ps2h}")
    return {"w": w, "h": h, "ps2w": ps2w, "ps2h": ps2h, "scale": w // ps2w, "src": f"DATA {rel} 'face' + {hd}" + (" (HD, the player's own PC copy)" if own else "")}, seq


def _look(kh2, key, dst, ps2=False):
    """one look -> (sheet row, sequence, sha256 of its pixels); its picture is copied to dst. Raises on anything unreadable"""
    f2d, ent, png = pieces.LOOKS[key]
    b = _read(kh2, f2d)
    ps2w, ps2h = kh2hud.imgd_size(kh2hud.bar_entry(b, ent, b"IMGD"))
    s = kh2hud.read_seqd(kh2hud.bar_entry(b, ent, b"SEQD"))
    for k in ("sprites", "parts", "sgroups", "anims", "agroups"):
        if not s[k]:
            raise ValueError(f"no {k}")
    if ps2:
        im = disc.picture(kh2hud.bar_entry(b, ent, b"IMGD"))
        im.save(dst)
        seq = _seq_json(s, key)
        disc.inset(seq)
        return ({"w": im.width, "h": im.height, "ps2w": ps2w, "ps2h": ps2h, "scale": 1, "src": f"DATA {f2d} '{ent}' (PS2 disc)"},
                seq, hashlib.sha256(repr(im.size).encode() + im.tobytes()).hexdigest())
    with Image.open(os.path.join(kh2, png)) as im:
        w, h = im.size
        sha = hashlib.sha256(repr(im.size).encode() + im.convert("RGBA").tobytes()).hexdigest()
    if not ps2w or w < ps2w:
        raise ValueError(f"picture {w} px wide, the PS2 sheet {ps2w}")
    shutil.copyfile(os.path.join(kh2, png), dst)
    return ({"w": w, "h": h, "ps2w": ps2w, "ps2h": ps2h, "scale": w // ps2w,
             "src": f"DATA {f2d} '{ent}' + {os.path.basename(png)}"}, _seq_json(s, key), sha)


def bake_looks(kh2, out, ps2=False):
    """<out>/looks.json + looks/*.png from what the extract has; never raises for a bad look. Returns the looks baked"""
    d = os.path.join(out, "looks")
    os.makedirs(d)
    sheets, seqs, owner, missing = {}, {}, {}, []
    for key, (f2d, _ent, png) in pieces.LOOKS.items():
        if not all(os.path.isfile(os.path.join(kh2, rel)) for rel in ((f2d,) if ps2 else (f2d, png))):
            missing.append(key)
            continue
        dst = os.path.join(d, key + ".png")
        try:
            row, seq, sha = _look(kh2, key, dst, ps2)
        except Exception as e:  # whatever a damaged file makes the readers raise costs this look only
            print(f"hud: look {key} left out: {type(e).__name__}: {e}")
            if os.path.isfile(dst):
                os.remove(dst)
            continue
        if owner.setdefault(sha, key) != key:
            os.remove(dst)
        sheets[key], seqs[key] = dict(row, file=f"looks/{owner[sha]}.png"), seq
    with open(os.path.join(out, "looks.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"v": 1, "what": "KH2's other command menu looks from the player's own KH2 files; never commit",
                   "sheets": sheets, "seqs": seqs}, f, indent=0, sort_keys=True)
    n = f"hud: looks {len(seqs)} of {len(pieces.LOOKS)}"
    if len(missing) == len(pieces.LOOKS):
        print(n + ": none in this KH2 extract")
    else:
        print(f"{n} ({len(owner)} pictures)" + (f", not in this KH2 extract: {' '.join(missing)}" if missing else ""))
    return list(seqs)


def bake(kh2, out, recipe=None, ps2=False, faces=None):
    """bake into `out` (replaced); returns the counts, or None when skipped (one `hud: no hud bake:` line)"""
    if not os.path.isdir(kh2):
        print(f"hud: no hud bake: no KH2 extract at {kh2} (GMod HUD stays)")
        return None
    for rel in needed(ps2):
        if not os.path.isfile(os.path.join(kh2, rel)):
            print(f"hud: no hud bake: {rel} missing in {kh2} (GMod HUD stays)")
            return None

    tmp = out + ".tmp"
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(os.path.join(tmp, "sheets"))
    sheets, seqs, layouts = {}, {}, {}

    def sheet(name, w, h, ps2wh, src):
        sw = (w // ps2wh[0]) if ps2wh else 1
        sheets[name] = {"file": f"sheets/{name}.png", "w": w, "h": h, "ps2w": ps2wh[0] if ps2wh else None,
                        "ps2h": ps2wh[1] if ps2wh else None, "scale": sw, "src": src}

    marks = [pieces.MARK] if all(os.path.isfile(os.path.join(kh2, r)) for r in pieces.MARK[:2 if ps2 else 3:2]) else []
    if not marks:
        print("hud: no target marks in this extract (the plain ones stay)")
    saix = [pieces.BERSERK] if all(os.path.isfile(os.path.join(kh2, r)) for r in pieces.BERSERK[:2 if ps2 else 3:2]) else []
    for name, (f2d, ent, png) in [(n, pieces.SHEETS[n]) for n in ("gauge", "command")] + [("mark", m) for m in marks]:
        b = _read(kh2, f2d)
        imgd = kh2hud.bar_entry(b, ent, b"IMGD")
        ps2wh, dst = kh2hud.imgd_size(imgd), os.path.join(tmp, "sheets", name + ".png")
        try:
            w, h = _disc_png(imgd, dst) if ps2 else _copy_png(os.path.join(kh2, png), dst)
        except ValueError as e:
            if name != "mark":
                raise
            print(f"hud: target marks left out: {e} (the plain ones stay)")
            continue
        sheet(name, w, h, ps2wh, f"DATA {f2d} '{ent}' " + ("(PS2 disc)" if ps2 else f"+ {os.path.basename(png)}"))
        seqs[name] = _seq_json(kh2hud.read_seqd(kh2hud.bar_entry(b, ent, b"SEQD")), name)

    for f2d, ent, png in saix:
        dst = os.path.join(tmp, "sheets", "berserk.png")
        try:
            b, ent = _read(kh2, f2d), pieces.BERSERK_DISC if ps2 else ent
            imgd, seq = kh2hud.bar_entry(b, ent, b"IMGD"), _seq_json(kh2hud.read_seqd(kh2hud.bar_entry(b, ent, b"SEQD")), "berserk")
            w, h = _disc_png(imgd, dst) if ps2 else _copy_png(os.path.join(kh2, png), dst)
            sheet("berserk", w, h, kh2hud.imgd_size(imgd), f"DATA {f2d} '{ent}' " + ("(PS2 disc)" if ps2 else f"+ {os.path.basename(png)}"))
            seqs["berserk"] = seq
        except Exception as e:  # his alone: whatever a damaged file makes the readers raise costs only this
            print(f"hud: Saix's gauge left out: {type(e).__name__}: {e} (a plain one is drawn)")
            if os.path.isfile(dst):
                os.remove(dst)

    f2d, ent, png = pieces.SHEETS["camp"]
    b = _read(kh2, f2d)
    imgz, dst = kh2hud.bar_entry(b, ent, b"IMGZ"), os.path.join(tmp, "sheets", "camp.png")
    ps2wh = _imgd_in(imgz)
    w, h = _disc_png(imgz[imgz.find(b"IMGD"):], dst) if ps2 else _copy_png(os.path.join(kh2, png), dst)
    sheet("camp", w, h, ps2wh, f"DATA {f2d} " + ("(PS2 disc)" if ps2 else f"+ {os.path.basename(png)}"))
    lay = kh2hud.read_layd(kh2hud.bar_entry(b, ent, b"LAYD"))
    for i, s in enumerate(lay["seqs"]):
        seqs[f"camp{i}"] = _seq_json(s, "camp")
    if ps2 and not ("camp1" in seqs and disc.widen(seqs["camp1"])):
        print("hud: the disc's Abilities page keeps its 4:3 sides (not the page that was measured)")
    for name, s in seqs.items() if ps2 else ():
        if name == "gauge":
            with Image.open(os.path.join(tmp, "sheets", "gauge.png")) as im:
                disc.inset(s, im.convert("RGBA"))
            if not disc.seat_bar(s):
                print("hud: the disc's HP bar is not the one that was measured: drawn by its numbers")
        else:
            disc.inset(s)
    layouts["camp"] = {"props": [list(r) for r in lay["props"]], "groups": [list(r) for r in lay["groups"]],
                       "src": f"DATA {f2d} LAYD"}

    def to(name):
        return os.path.join(tmp, "sheets", name + ".png")

    widths = list(kh2hud.bar_entry(_read(kh2, pieces.FONTINFO), "sys"))
    if ps2:
        b = _read(kh2, pieces.DISC_FACE)
        w, h = _disc_png(b[b.find(b"IMGD"):], to("face"))
        sheet("face", w, h, None, f"DATA {pieces.DISC_FACE} (PS2 disc)")
        b = _read(kh2, pieces.DISC_FONT)
        font_im, widths = disc.font_sheet(b, widths)
        icon_im = disc.icon_sheet(b, font_im)
        font_im.save(to("font"))
        icon_im.save(to("icon"))
        font_src = icon_src = f"DATA {pieces.DISC_FONT} (PS2 disc)"
        (fw, fh), (iw, ih) = font_im.size, icon_im.size
    else:
        w, h = _dds_png(_read(kh2, pieces.FACE), to("face"))
        sheet("face", w, h, None, f"DATA {pieces.FACE}")
        fw, fh = _copy_png(os.path.join(kh2, pieces.FONT_PNG), to("font"))
        iw, ih = _copy_png(os.path.join(kh2, pieces.ICON_PNG), to("icon"))
        font_src, icon_src = f"DATA {pieces.FONT_PNG}", f"DATA {pieces.ICON_PNG}"
    rel = pieces.DISC_FACE_ROXAS if ps2 else pieces.FACE_ROXAS   # the Roxas skin's portrait: without it the HUD keeps Sora's
    try:
        b = _read(kh2, rel)
        w, h = _disc_png(b[b.index(b"IMGD"):], to("face_roxas")) if ps2 else _dds_png(b, to("face_roxas"))
        sheet("face_roxas", w, h, None, f"DATA {rel}")
    except (OSError, ValueError) as e:
        print(f"hud: no portrait of Roxas ({type(e).__name__}): Sora's is shown")
    for name, (rel, hd) in pieces.ACTOR_FACE.items():   # KH2's own HP-gauge face over the shop portrait, when the files have it
        try:
            try:
                row, seq = _actor_face(kh2, rel, hd, to(name + "_new"), name, ps2, faces)
            except (OSError, ValueError, KeyError) as e:
                if not faces:
                    raise
                print(f"hud: {name}: the HD picture cannot be used ({type(e).__name__}): the disc's own")
                row, seq = _actor_face(kh2, rel, hd, to(name + "_new"), name, ps2)
            # the shop portrait stays until this one is whole
            os.replace(to(name + "_new"), to(name))
        except (OSError, ValueError, KeyError) as e:
            if os.path.isfile(to(name + "_new")):
                os.remove(to(name + "_new"))
            shown = "the shop portrait is shown" if name in sheets else "Sora's is shown"
            if name == "face":
                print(f"hud: WARNING: no HUD face in {rel} ({type(e).__name__}: {e}): {shown}")
            else:   # Roxas' and the forms' faces are optional
                print(f"hud: no HUD face of {name[5:].replace('roxas', 'Roxas')} in {rel} ({type(e).__name__}): {shown}")
            continue
        if row.pop("hd_missing", False):
            print(f"hud: {name}: no HD picture {hd}: its PS2 picture is used (scale 1)")
        sheets[name] = dict(row, file=f"sheets/{name}.png")
        seqs[name] = seq
    sheet("font", fw, fh, None, font_src)
    sheets["font"]["scale"] = fw // (pieces.FONT["cols"] * pieces.FONT["cell"][0])
    sheet("icon", iw, ih, None, icon_src)
    sheets["icon"]["scale"] = iw // (pieces.ICON["cols"] * pieces.ICON["cell"][0])
    for n in ("font", "icon"):
        if sheets[n]["scale"] < 1:
            raise SystemExit(f"hud: {n} sheet {sheets[n]['w']} px wide is narrower than its cell grid (not the KH2 PC sheet?)")

    icon_w = None
    if recipe and os.path.isfile(recipe):
        with open(recipe, encoding="utf-8") as f:
            icon_w = (json.load(f).get("hud") or {}).get("icon_widths")
    font = dict(pieces.FONT, sheet="font", widths=widths)
    icons = dict(pieces.ICON, sheet="icon", widths=icon_w, buttons=dict(pieces.BUTTONS), buttons_src=pieces.BUTTONS_SRC)

    table = None if ps2 else kh2hud.read_msgs(_read(kh2, pieces.SYSBAR))
    labels = {}

    def label(key, mid, english=None):
        if ps2:
            if english:     # an ability the mod never shows has no words of ours: no label, the game side uses its own name
                labels[key] = {"msg": mid, "codes": disctext.encode(english), "text": disctext.plain(english)}
            return
        m = kh2hud.msg(table, mid)
        if m is None:
            raise SystemExit(f"hud: sys.bar has no message {mid:#x} ({key})")
        labels[key] = {"msg": mid, "codes": list(m), "text": kh2hud.kh2_text(m)}

    for key, mid in pieces.LABELS.items():
        label(key, mid, disctext.LABELS.get(key))
    abilities = []
    for a in kh2hud.read_abilities(_read(kh2, pieces.SYSTEM)):
        nk, dk = f"item{a['item']}_name", f"item{a['item']}_desc"
        name, help_ = disctext.ABILITIES.get(a["item"], (None, None))
        label(nk, a["name_msg"], name)
        label(dk, a["desc_msg"], help_)
        abilities.append({"item": a["item"], "cat": a["cat"], "cat_name": pieces.ABILITY_CATS.get(a["cat"]),
                          "ap": a["ap"], "name": nk, "desc": dk})

    counts = {"sprites": sum(len(s["sprites"]) for s in seqs.values()),
              "groups": sum(len(s["agroups"]) for s in seqs.values()),
              "sprite_groups": sum(len(s["sgroups"]) for s in seqs.values()),
              "labels": len(labels), "abilities": len(abilities), "sheets": len(sheets)}
    hud = {"v": 1, "what": "KH2's HUD art + sequence data from the player's own KH2 files (HUD plan H1); never commit",
           "sheets": sheets, "seqs": seqs, "layouts": layouts,
           "cols": {"sprite": kh2hud.SPRITE_COLS, "part": kh2hud.PART_COLS, "sgroup": kh2hud.SGROUP_COLS,
                    "anim": kh2hud.ANIM_COLS, "agroup": kh2hud.AGROUP_COLS, "prop": kh2hud.PROP_COLS,
                    "lgroup": kh2hud.LGROUP_COLS},
           "font": font, "icons": icons, "labels": labels, "labels_src": disctext.SRC if ps2 else pieces.LABELS_SRC, "abilities": abilities,
           "abilities_src": kh2hud.ABILITY_SRC + "; " + pieces.ABILITY_CATS_SRC,
           "pieces": pieces.PIECES, "counts": counts}
    with open(os.path.join(tmp, "hud.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(hud, f, indent=0, sort_keys=True)
    try:
        bake_looks(kh2, tmp, ps2)
    except Exception as e:  # cosmetic: hud.json and its sheets stand without the looks
        print(f"hud: looks 0 of {len(pieces.LOOKS)}: {type(e).__name__}: {e}")
        shutil.rmtree(os.path.join(tmp, "looks"), ignore_errors=True)
        if os.path.isfile(os.path.join(tmp, "looks.json")):
            os.remove(os.path.join(tmp, "looks.json"))
    try:
        from hud import costumefaces
        costumefaces.bake(kh2, tmp, ps2, faces)
    except Exception as e:  # cosmetic too
        print(f"hud: costume portraits: none ({type(e).__name__}: {e})")
        shutil.rmtree(os.path.join(tmp, "costume"), ignore_errors=True)
    try:
        from hud import scopepic
        scopepic.bake(kh2, tmp, ps2)
    except Exception as e:  # and this one
        print(f"hud: scope picture: none ({type(e).__name__}: {e})")
        shutil.rmtree(os.path.join(tmp, "scope"), ignore_errors=True)
    shutil.rmtree(out, ignore_errors=True)
    os.replace(tmp, out)
    print(f"kh2sora: HUD bake sprites={counts['sprites']} groups={counts['groups']} labels={counts['labels']}")
    print(f"hud: {counts['sheets']} sheets, {len(seqs)} sequences ({counts['sprite_groups']} sprite groups), "
          f"{counts['abilities']} abilities -> {out}")
    return counts


# ---------------------------------------------------------------- contact sheet (a look at what was baked; dev only)
def _compose_sg(seq, sheet_img, scale, sg):
    """one sprite group drawn at 1:1 HD px (parts placed by their rects; colours / animation ignored)"""
    first, count = seq["sgroups"][sg]
    parts = seq["parts"][first:first + count]
    if not parts:
        return None
    x0 = min(min(p[0], p[2]) for p in parts)
    y0 = min(min(p[1], p[3]) for p in parts)
    x1 = max(max(p[0], p[2]) for p in parts)
    y1 = max(max(p[1], p[3]) for p in parts)
    if x1 - x0 <= 0 or y1 - y0 <= 0 or (x1 - x0) * (y1 - y0) > 4096 * 4096:
        return None
    img = Image.new("RGBA", ((x1 - x0) * scale, (y1 - y0) * scale), (0, 0, 0, 0))
    for l, t, r, b, si in parts:
        if si >= len(seq["sprites"]):
            continue
        sl, st, sr, sb = seq["sprites"][si][:4]
        crop = sheet_img.crop((min(sl, sr) * scale, min(st, sb) * scale, max(sl, sr) * scale, max(st, sb) * scale))
        if sr < sl:
            crop = crop.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        if sb < st:
            crop = crop.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        pw, ph = abs(r - l) * scale, abs(b - t) * scale
        if pw <= 0 or ph <= 0 or crop.size[0] <= 0 or crop.size[1] <= 0:
            continue
        crop = crop.resize((pw, ph), Image.Resampling.NEAREST)
        img.alpha_composite(crop, ((min(l, r) - x0) * scale, (min(t, b) - y0) * scale))
    return img


def contact_sheet(hud_dir, png, tile=128, width=1600):
    """every sheet, then every sprite group of every sequence (labelled by its id), on a grey canvas"""
    from PIL import ImageDraw
    with open(os.path.join(hud_dir, "hud.json"), encoding="utf-8") as f:
        hud = json.load(f)
    imgs = {n: Image.open(os.path.join(hud_dir, s["file"])).convert("RGBA") for n, s in hud["sheets"].items()}
    blocks = []   # (title, image)
    for n, im in imgs.items():
        t = im.copy()
        t.thumbnail((width // 3 - 16, 520))
        blocks.append((f"sheet {n} {im.size[0]}x{im.size[1]}", t, "big"))
    for sn, seq in hud["seqs"].items():
        sh = hud["sheets"][seq["sheet"]]
        for g in range(len(seq["sgroups"])):
            im = _compose_sg(seq, imgs[seq["sheet"]], sh["scale"], g)
            if im is None:
                continue
            im.thumbnail((tile, tile))
            blocks.append((f"{sn} sg{g}", im, "tile"))
    pad, lab = 6, 12
    x = y = 0
    row_h = 0
    pos = []
    for title, im, kind in blocks:
        w, h = max(im.size[0], tile if kind == "tile" else 0), im.size[1] + lab
        if x + w + pad > width:
            x, y, row_h = 0, y + row_h + pad, 0
        pos.append((x, y))
        x += w + pad
        row_h = max(row_h, h)
    canvas = Image.new("RGBA", (width, y + row_h + pad), (90, 90, 90, 255))
    d = ImageDraw.Draw(canvas)
    for (title, im, _k), (px, py) in zip(blocks, pos):
        d.text((px, py), title, fill=(255, 255, 255, 255))
        canvas.alpha_composite(im, (px, py + lab))
    os.makedirs(os.path.dirname(os.path.abspath(png)), exist_ok=True)
    canvas.convert("RGB").save(png)
    print(f"hud: contact sheet {len(blocks)} pieces -> {png}")
    return len(blocks)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--kh2", required=True, help="the KH2 extract (Build-KH2's <Work>/kh2)")
    ap.add_argument("--out", required=True, help="output folder (replaced): hud.json + sheets/")
    ap.add_argument("--recipe", default="", help="sounds_recipe.json (hud.icon_widths), optional")
    ap.add_argument("--faces", default="", help="with --ps2: the HD portraits of the player's own PC copy (picklooks.py --faces), optional")
    ap.add_argument("--ps2", action="store_true", help="the extract is the PS2 disc's: its own pictures, English words")
    ap.add_argument("--contact", default="", help="also write a contact sheet PNG of the bake")
    a = ap.parse_args(argv)
    r = bake(a.kh2, a.out, recipe=a.recipe or None, ps2=a.ps2, faces=a.faces or None)
    if r is not None and a.contact:
        contact_sheet(a.out, a.contact)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
