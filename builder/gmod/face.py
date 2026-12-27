"""Sora's face (GMODHearts, user 2026-12-16): KH2 swaps his eyes and mouth as small pictures on the skin texture (texture 1 of P_EX100*.mdlx).

All from the player's own KH2 extract (<bake>.work/kh2), DATA:
  * obj/<MODEL>.mdlx, BAR type 7 (TIM): each `_DMY` `TEXA` block = { u16 ?, texture, ?, bits, first slot, last slot, scripts, pictures, u, v, w, h;
    u32 slot table, script table, pictures, default script }. slot table: u16 per slot, 0 = this block has nothing for it, n = script n - 1.
    A script is a run of { s16 op + jump << 4, u16 min, u16 max, u16 picture }: op 0 = show the picture, 1 = show the skin itself, 2 = jump, 3 = stop; each
    for min .. max frames (picked at random: the blink).
  * obj/<MODEL>.mset: range trigger 23 with one value = the slot it plays while the range holds; outside = each block's default script (the blink)
  * the colours: the skin's own CLUT in the TIM (16 x 16 in a 64 wide PSMCT32 picture, CSM1 order); which one = the one that gives the skin itself
Written (KH2-derived, gitignored): <out>/lua/kh2sora/gen/face.lua
  <body> = { eyes = B, mouth = B, motion = { [name] = { { a, b, slot }, ... } } }    (b = -1: to the end)
  B = { u, v, w, h, cols, y, n, dfl, slot = { [slot] = script }, script = { { op, min, max, picture or jump }, ... } }   (script / picture / dfl from 0)
and <out>/materials/kh2sora/face/<body>.vtf + .vmt: the pictures, eyes from y = 0, mouths below. A body without the blocks (Anti Form) is left out.
The bosses of boss/roster.py too (Data Axel plan Task 18): <body> = boss_<name>, motion = { [slot] = rows } (his motions have no names of their own); a
boss without the blocks (Roxas: his hood) has no key. One whose face is not on texture 1 (hd/roster.py Face; DATA N_HB630: 0) has tex = its number and
sw, sh = the skin's size as well.
Sora's world costumes (gmod/costumes.py): <body> = cos_<key>_<body> = Sora's fields without motions (he plays the normal body's) + skin = the material the
face is on, pic = whose pictures (material name below kh2sora/face), sw, sh = the skin's size; as = the key whose eyes / mouth it shares.
"""
import argparse
import json
import os
import re
import struct
import sys

import numpy as np

from arena import dxt
from boss import roster
from costume import roster as wardrobe

from . import board, bosscap, floating, forms, hdtex, huddata, msetraw, skrg

GEN = ("lua", "kh2sora", "gen", "face.lua")
MAT = ("materials", "kh2sora", "face")
MODELS = {"sora": "P_EX100", "valor": "P_EX100_BTLF", "wisdom": "P_EX100_MAGF", "limit": "P_EX100_KH1F", "master": "P_EX100_TRIF",
          "final": "P_EX100_ULTF", "anti": "P_EX100_HTLF"}
SKIN = 1           # the texture with the face
SHARED = 36        # Roxas (P_EX110) and Sora have the same expressions up to this slot (DATA: the two slot tables); above it each has his own numbers
# the slot of Sora's moves -> Roxas' own for that moment. 68 / 78 / 87 / 88 / 76: DATA, what P_EX110.mset has on the same motion (a300, flinch_f,
# bidle); the others GUESS: the picture nearest to Sora's (41 the glare, 42 / 73 a closed mouth, 72 / 77 / 90 teeth, 92 the smirk)
AS_ROXAS = {"eyes": {41: 159, 66: 75, 68: 75, 87: 162},
            "mouth": {42: 76, 72: 156, 73: 76, 76: 76, 77: 163, 78: 158, 88: 163, 90: 66, 92: 146}}
R_FACE = 23        # range trigger: the expression
SIZE = 512         # the atlas
ALIKE = 2          # of 255: the skins of Sora's forms differ by 1 at the edges of his mouth (DATA)
MAX_ERR = 12.0     # mean colour error of the closest picture against the skin (measured 3.5 .. 5.6): more = not the skin's CLUT
CSM1 = np.array([(i & 0xE7) | ((i & 8) << 1) | ((i & 16) >> 1) for i in range(256)])


def tim(data):
    """the TIM entry's bytes of a .mdlx"""
    if data[:4] != b"BAR\x01":
        raise ValueError("no BAR file")
    for i in range(struct.unpack_from("<I", data, 4)[0]):
        ty, _, _, off, size = struct.unpack_from("<HH4sII", data, 16 + 16 * i)
        if ty == 7:
            return data[off:off + size]
    raise ValueError("no texture entry")


def blocks(t):
    """every TEXA block of a TIM -> [{tex, u, v, w, h, n, dfl, slot, script, px (n, h, w) indices}]"""
    out = []
    for m in re.finditer(rb"_DMY\0\0\0\0TEXA", t):
        b = t[m.end() + 4:]
        _, tex, _, bits, first, last, ns, n, u, v, w, h = struct.unpack_from("<12H", b, 0)
        oslot, oscript, opx, dfl = struct.unpack_from("<4I", b, 24)
        if bits != 8 or not (0 < n < 256 and 0 < ns < 256 and first <= last):
            raise ValueError(f"TEXA: {bits} bits, {n} pictures, {ns} scripts")
        raw = struct.unpack_from(f"<{last - first + 1}H", b, oslot)
        scripts = []
        for o in struct.unpack_from(f"<{ns}I", b, oscript):
            s = []
            while not s or s[-1][0] not in (2, 3):
                op, a, z, pic = struct.unpack_from("<hHHH", b, o + 8 * len(s))
                s.append((op & 15, a, z, op >> 4 if op & 15 == 2 else pic))
                if len(s) > 255 or s[-1][0] > 3:
                    raise ValueError("TEXA: a script without an end")
            scripts.append(s)
        px = np.frombuffer(b, np.uint8, n * w * h, opx).reshape(n, h, w)
        out.append({"tex": tex, "u": u, "v": v, "w": w, "h": h, "n": n, "dfl": dfl, "px": px, "script": scripts,
                    "slot": {first + i: s - 1 for i, s in enumerate(raw) if s}})
    return out


def clut(t, blks, skin):
    """(256, 3) RGB of the CLUT the skin uses, its error. skin = (h, w, 3) RGB"""
    off, n = struct.unpack_from("<I", t, 32)[0], struct.unpack_from("<I", t, 4)[0]
    c = np.frombuffer(t, np.uint8, 4 * n, off).reshape(n, 4)[:, :3].astype(int)
    best = None
    for cy in range(0, n // 64 + 1):   # every start: the test below leaves out what does not fit (Roxas' table has 15.5 rows, Sora's more)
        for cx in range(0, 64, 16):
            k = (cy + CSM1 // 16) * 64 + cx + CSM1 % 16
            if k.max() >= n:
                continue
            err = [np.abs(c[k][b["px"]] - skin[b["v"]:b["v"] + b["h"], b["u"]:b["u"] + b["w"]][None]).mean((1, 2, 3)).min() for b in blks]
            e = max(err)
            if best is None or e < best[1]:
                best = (c[k], float(e))
    return best


def motions(data, all_slots, form):
    """{name: [(a, b, slot)]} of a .mset for slots.json's names (a form's: KH2's variant rule, forms.pick_slots)"""
    kb, by = msetraw._kh2bin(), {}
    rows = [x for x in kb.mset(data) if x[2] is not None]
    have = {x[0] for x in rows}
    for n, s in (forms.pick_slots(all_slots, have) if form else all_slots).items():
        by.setdefault(s, []).append(n)
    out = {}
    for slot, _nm, _mo, tr in rows:
        if slot in by and tr is not None:
            r = [(a, b, p[0]) for ty, a, b, p in kb.triggers(tr)[0] if ty == R_FACE and len(p) == 1]
            for n in by[slot] if r else ():
                out[n] = r
    return out


def captures(bake):
    """{sequence: [(a, b, slot)]}: Sora's halves of a boss's reaction commands (bosscap.py's names; the ranges of boss/<name>.json, DATA the boss's
    .mset): the same trigger, in no .mset of his own"""
    out = {}
    for name in bosscap.BOSSES:
        p = os.path.join(bake, "out", "boss", name, name + ".json")
        if os.path.isfile(p):
            with open(p, encoding="utf-8") as f:
                caps = json.load(f).get("captures", {})
            for slot, m in caps.items():
                r = [(a, b, v[0]) for ty, a, b, v in m.get("rg", ()) if ty == R_FACE and len(v) == 1]
                if r:
                    out[bosscap.seq_name(name, slot)] = r
    return out


def pair(t, tex=SKIN):
    """a TIM's two face blocks, eyes and mouth | None. The eyes have the lower expression numbers (DATA: 0 .. and 30 .., all bodies). Their place on the
    skin says nothing: Sora's eyes are above his mouth, Axel's below it"""
    blks = [b for b in blocks(t) if b["tex"] == tex]
    return sorted(blks, key=lambda b: min(b["slot"])) if len(blks) == 2 and all(b["slot"] for b in blks) else None


def boss_motions(bake, name):
    """{slot: [(a, b, expression)]}: a boss's motions with ranges of trigger 23 (one value), as captures()"""
    with open(os.path.join(bake, "out", "boss", name, name + ".json"), encoding="utf-8") as f:
        rows = json.load(f)["motions"]
    out = {int(s): [(a, b, v[0]) for ty, a, b, v in m.get("rg", ()) if ty == R_FACE and len(v) == 1] for s, m in rows.items()}
    return {s: r for s, r in out.items() if r}


def body(kh2, model, skin, tex=SKIN):
    """one body's table (without its motions) + its atlas RGB; None = no face blocks"""
    t = tim(kh2.read(f"obj/{model}.mdlx"))
    blks = pair(t, tex)
    if blks is None:
        return None
    pal, err = clut(t, blks, skin)
    if err > MAX_ERR:
        raise ValueError(f"{model}: the skin's colours were not found (error {err:.1f})")
    atlas, y, tab = np.zeros((SIZE, SIZE, 3), np.uint8), 0, {}
    for name, b in zip(("eyes", "mouth"), blks):
        cols = SIZE // b["w"]
        for i in range(b["n"]):
            x0, y0 = i % cols * b["w"], y + i // cols * b["h"]
            atlas[y0:y0 + b["h"], x0:x0 + b["w"]] = pal[b["px"][i]]
        tab[name] = {k: b[k] for k in ("u", "v", "w", "h", "n", "dfl")} | {"cols": cols, "y": y, "slot": b["slot"], "script": b["script"]}
        y += -(-b["n"] // cols) * b["h"]
    return tab, atlas, err


def skin_of(path, tex=SKIN):
    """(h, w, 3) RGB of a baked model's skin"""
    tx = skrg.read(path).textures[tex]
    return np.frombuffer(bytes(tx.bgra), np.uint8).reshape(tx.h, tx.w, 4)[:, :, [2, 1, 0]].astype(int)


def write_pics(mats, key, atlas):
    bgra = np.dstack([atlas[:, :, ::-1], np.full((SIZE, SIZE), 255, np.uint8)])
    huddata.write_vtf(os.path.join(mats, f"{key}.vtf"), SIZE, SIZE, bgra.tobytes())
    write_vmt(mats, key)


def write_vmt(mats, key):
    with open(os.path.join(mats, f"{key}.vmt"), "w", encoding="ascii", newline="\n") as f:
        f.write(f'"UnlitGeneric"\n{{\n\t"$basetexture" "kh2sora/face/{key}"\n\t"$ignorez" "1"\n}}\n')


def write_sharp(mats, key, f, seen):
    """hdtex.face()'s pictures as <name>[_2, _4].vtf and <name>_skin<1, 2>.vtf -> the row's fields: hd = the biggest size, pic / sk = whose files (equal ones, or no more than ALIKE apart, once; seen = {} for
    one convert). As the game paints them point for point they stay uncompressed; only the biggest eyes and mouths take 4 bits a point"""
    os.makedirs(mats, exist_ok=True)

    def files(kind, sizes, name_of):
        same = next((n for n, z in seen.get(kind, ()) if z.keys() == sizes.keys() and all(
            z[s].shape == px.shape and int((np.maximum(z[s], px) - np.minimum(z[s], px)).max()) <= ALIKE for s, px in sizes.items())), None)
        if same is None:
            seen.setdefault(kind, []).append((key, sizes))
            for s, px in sizes.items():
                n = name_of(s)
                if s < 4:
                    huddata.write_vtf(os.path.join(mats, n + ".vtf"), px.shape[1], px.shape[0], np.dstack([px[:, :, ::-1], np.full(px.shape[:2], 255, np.uint8)]).tobytes())
                else:
                    dxt.vtf(os.path.join(mats, n + ".vtf"), px, "dxt1", dxt.CLAMP | dxt.NOLOD)
                write_vmt(mats, n)
        return same or key
    return {"hd": f["top"], "pic": files("atlas", f["atlas"], lambda s: key + (f"_{s}" if s > 1 else "")), "sk": files("skin", f["skin"], lambda s: f"{key}_skin{s}")}


def sharp(mats, key, who, path, tab, root, seen, log):
    """write_sharp for that body when the PC version's face is there | {}: the small pictures it is"""
    f = hdtex.face(who, skrg.read(path), root, tab, log) if root else None
    return write_sharp(mats, key, f, seen) if f else {}


def lua_text(tabs):
    out = ["-- KH2-derived (builder/gmod/face.py): Sora's eye and mouth scripts and which motion plays which. Do not share.", "return {"]
    for key, t in tabs.items():
        own = ", ".join(f'{k} = "{t[k]}"' if isinstance(t[k], str) else f"{k} = {t[k]}" for k in ("as", "skin", "tex", "pic", "sw", "sh", "hd", "sk") if k in t)   # a costume's, a boss's
        if "as" in t:
            out.append(f"{key} = {{ {own} }},")
            continue
        out.append(f"{key} = {{ {own}," if own else f"{key} = {{")
        for n in ("eyes", "mouth"):
            b = t[n]
            out.append(f"{n} = {{ " + ", ".join(f"{k} = {b[k]}" for k in ("u", "v", "w", "h", "cols", "y", "n", "dfl")) + ",")
            out.append("slot = { " + ", ".join(f"[{k}] = {v}" for k, v in sorted(b["slot"].items())) + " },")
            out.append("script = { " + ", ".join("{ " + ", ".join("{ %d, %d, %d, %d }" % f for f in s) + " }" for s in b["script"]) + " } },")
        out.append("motion = {")
        out += [f"{n if isinstance(n, str) else '[%d]' % n} = {{ " + ", ".join("{ %d, %d, %d }" % r for r in rs) + " }," for n, rs in sorted(t["motion"].items())]
        out.append("} },")
    return "\n".join(out + ["}", ""])


def clear_output(out):
    import shutil
    p = os.path.join(out, *GEN)
    if os.path.isfile(p):
        os.remove(p)
    shutil.rmtree(os.path.join(out, *MAT), ignore_errors=True)


def roxas_slots(name, slot):
    """his slot table (name eyes | mouth) under the numbers Sora's moves ask for"""
    out = {k: v for k, v in slot.items() if k <= SHARED}
    out.update({k: slot[his] for k, his in AS_ROXAS[name].items() if his in slot})
    return out


def boss_tex(name):
    """the texture with that boss's face"""
    row = hdtex.roster.WHO.get(f"boss_{name}")
    return row.face.tex if row and row.face else SKIN


def bosses(bake, kh2, mats, log, root=None, seen=None):
    """{boss_<name>: table} + their pictures. A boss whose face cannot be made has none; Sora's and the others' stay"""
    out = {}
    for name in roster.names():
        key, row, his = f"boss_{name}", roster.BOSSES[name], os.path.join(bake, "out", "boss", name)
        if not all(os.path.isfile(os.path.join(his, f)) for f in roster.outputs(name)) or kh2.find(f"obj/{row.obj}.mdlx") is None:
            continue   # a build without him
        try:
            tex = boss_tex(name)
            skin = skin_of(os.path.join(his, "model.bin"), tex)
            r = body(kh2, row.obj, skin, tex)
            if r is None:
                log(f"face: {key}: KH2 has no moving face for him")
                continue
            tab, atlas, err = r
            tab["motion"] = boss_motions(bake, name)
            if tex != SKIN:
                tab.update(tex=tex, sw=skin.shape[1], sh=skin.shape[0])
            own = sharp(mats, key, key, os.path.join(his, "model.bin"), tab, root, seen, log)
            tab.update(own)
            if not own:
                write_pics(mats, key, atlas)
        except (Exception, SystemExit) as e:
            log(f"WARNING face: {key}: {type(e).__name__}: {e}: his face does not move")
            continue
        out[key] = tab
        log(f"face: {key}: {tab['eyes']['n']} eyes, {tab['mouth']['n']} mouths, {len(tab['motion'])} motions, colour error {err:.1f}")
    return out


def costumes(bake, kh2, mats, skins, log, root=None, seen=None):
    """{cos_<key>_<body>: table} + their pictures. skins = {key: {body: material | None}} (gmod/costumes.py). One that cannot be made has none"""
    out = {}
    for key in [k for k in wardrobe.KEYS if k in skins]:
        tables, pics = {}, {}   # what is equal in several bodies is written once
        for b, rel in zip(wardrobe.BODIES, wardrobe.outputs(key)):
            name, tex, skin = f"cos_{key}_{b}", wardrobe.FACE[key], skins[key].get(b)
            if b == "anti" or not skin:   # DATA: no blocks in Anti Form
                continue
            try:
                path = os.path.join(bake, "out", *rel.split("/"))
                px = skin_of(path, tex)
                r = body(kh2, f"P_EX100_{key.upper()}{wardrobe.BODIES[b]}", px, tex)
                if r is None:
                    log(f"face: {name}: no moving face in it")
                    continue
                tab, atlas, err = r
                fine = sharp(mats, name, f"{key}_{b}", path, tab, root, seen, log)
                pic = fine.get("pic") or pics.get(atlas.tobytes())
                if fine:
                    pics[pic] = pic
                elif pic is None:
                    write_pics(mats, name, atlas)
                    pic = pics[atlas.tobytes()] = name
            except (Exception, SystemExit) as e:
                log(f"WARNING face: {name}: {type(e).__name__}: {e}: that face does not move")
                continue
            own = {"skin": skin, "pic": pic, "sw": px.shape[1], "sh": px.shape[0]} | fine
            first = tables.setdefault(repr(tab), name)
            out[name] = {**own, **tab, "motion": {}} if first == name else {"as": first, **own}
        log(f"face: costume {key}: {sum(n.startswith(f'cos_{key}_') for n in out)} faces, {len(pics)} pictures")
    return out


def drop_costume(out, key):
    """a costume that failed later: its rows (the costumes' stand last in the file) and pictures"""
    p, d = os.path.join(out, *GEN), os.path.join(out, *MAT)
    if os.path.isfile(p):
        with open(p, encoding="ascii", newline="") as f:
            t = f.read()
        with open(p, "w", encoding="ascii", newline="") as f:
            f.write(re.sub(rf"^cos_{key}_\w+ = \{{.*?(?=^cos_\w+ = \{{|^\}}\r?\n?\Z)", "", t, flags=re.M | re.S))
    for fn in os.listdir(d) if os.path.isdir(d) else ():
        if fn.startswith(f"cos_{key}_"):
            os.remove(os.path.join(d, fn))


def build(bake, out, all_slots, log=print, skins=None):
    """all_slots = slots.json. No extract = no face (one log line), as no HUD bake"""
    clear_output(out)
    root = os.path.join(os.path.normpath(bake).rstrip("\\/") + ".work", "kh2")
    kh2 = msetraw._kh2bin().Kh2(root) if os.path.isdir(root) else None
    if kh2 is None or kh2.find("obj/P_EX100.mdlx") is None:
        log("face: no KH2 extract: his face does not move")
        return "none"
    tabs, mats = {}, os.path.join(out, *MAT)
    rox = os.path.join(bake, "out", "forms", "roxas_model.bin")
    bodies = {**MODELS, **({"roxas": "P_EX110"} if os.path.isfile(rox) else {})}
    os.makedirs(mats, exist_ok=True)
    hd, seen = hdtex.source(bake), {}   # the PC version's sharper faces
    have, caps = forms.available(bake), {**captures(bake), **floating.faces(bake), **board.faces(bake)}
    for key, model in bodies.items():
        if key not in ("sora", "roxas") and key not in have:
            continue
        if any(kh2.find(f"obj/{model}.{x}") is None for x in ("mdlx", "mset")):
            log(f"face: {key}: no {model} in the extract")
            continue
        try:
            path = os.path.join(bake, "out", "sora_model.bin" if key == "sora" else "forms/roxas_model.bin" if key == "roxas" else forms.FORMS[key]["model"])
            r = body(kh2, model, skin_of(path))
            if r is not None:
                r[0]["motion"] = motions(kh2.read(f"obj/{model}.mset"), all_slots, key != "sora")
        except (Exception, SystemExit) as e:
            if key != "roxas":
                raise
            log(f"face: roxas: {type(e).__name__}: {e}: his face does not move")   # the skin never costs Sora his face
            continue
        if r is None:
            log(f"face: {key}: KH2 has no moving face for it")
            continue
        tabs[key], atlas, err = r
        tabs[key]["motion"].update(caps)
        if key == "roxas":   # he plays Sora's motions: cl_face.lua takes their rows
            tabs[key]["motion"] = {}
            for n in ("eyes", "mouth"):
                tabs[key][n]["slot"] = roxas_slots(n, tabs[key][n]["slot"])
        tabs[key].update(sharp(mats, key, key, path, tabs[key], hd, seen, log))
        if "hd" not in tabs[key]:
            write_pics(mats, key, atlas)
        log(f"face: {key}: {tabs[key]['eyes']['n']} eyes, {tabs[key]['mouth']['n']} mouths, {len(tabs[key]['motion'])} motions, colour error {err:.1f}{', sharp' if 'hd' in tabs[key] else ''}")
    tabs.update(bosses(bake, kh2, mats, log, hd, seen))
    tabs.update(costumes(bake, kh2, mats, skins or {}, log, hd, seen))
    p = os.path.join(out, *GEN)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="ascii", newline="\n") as f:
        f.write(lua_text(tabs))
    return f"{len(tabs)} bodies"


def main(argv=None):
    """standalone (an addon folder that is converted already): python -m builder.gmod.face --bake <Build-KH2 out> --out <addon dir>"""
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--bake", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "slots.json"), encoding="utf-8") as f:
        print(build(a.bake, a.out, json.load(f)))


if __name__ == "__main__":
    sys.exit(main())
