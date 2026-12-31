"""The picture of a boss's gun scope on his target's screen (Data Xigbar), from his own effect archive: its entry of type 0x2E is a BAR of an IMGZ (his pictures) and a LAYD (how they
move: one sequence player per number his script starts).

  bake(kh2, <hud bake folder>, ps2) -> <hud>/scope/<boss>.json + <boss>.png     run by hudbake.py, after everything else of the HUD
      {v, key, sheets{scope}, seqs{scope}, ags, cover, light (PC: the colours are in the picture, a layer for each pair: light())}, shaped as in hud.json; ags[n] = the animation group of the script's picture n (LAYD group n -> its one prop -> the group; DATA: every
      group has one prop, all of picture 0 and sequence 0, at the middle (256, 208) of the 512 x 416 screen)
PC: the HD picture that belongs to it; without that file the archive's own. PS2 disc: the archive's own, whose sequence is another one, drawn for 4:3 (widen).
Optional: no archive = nothing written, no line (that boss was not picked).
"""
import json
import math
import os

from PIL import Image

from hud import disc, kh2hud

DIR = "scope"
T_PICTURE = 0x2E                # DATA: the type of that entry
MIDDLE = (256, 208)
DARK = 2                        # an animation's blend: taken away from what is behind it (core/hudseq.lua)
# {boss: (archive, HD picture of its first picture)}. DATA the PC's list: 0 to 18 are the pictures of his effects, 19 and 20 those of the IMGZ, in its order
FILES = {"xigbar": ("kh2_fifth/original/obj/B_EX140_LV99.a.us", "kh2_fifth/remastered/obj/B_EX140_LV99.a.us/-19.dds")}
WIDE = 852                      # units from the middle to where the PC's own side pieces end (DATA its parts 4 and 5)


def read(b):
    """an archive's bytes -> (IMGD bytes of its first picture, sequence, [group of picture n])"""
    at = next(((o, n) for t, _nm, o, n in kh2hud.read_bar(b) if t == T_PICTURE), None)
    if at is None:
        raise ValueError("no picture in it")
    b = b[at[0]:at[0] + at[1]]
    part = {b[o:o + 4]: b[o:o + n] for _t, _nm, o, n in kh2hud.read_bar(b)}
    z, l = part[b"IMGZ"], kh2hud.read_layd(part[b"LAYD"])
    o, n = int.from_bytes(z[16:20], "little"), int.from_bytes(z[20:24], "little")   # IMGZ: count at +12, then offset and size of each
    ags = []
    for first, count in l["groups"]:
        if not count:
            break
        tex, seq, ag, show, x, y = l["props"][first]
        if count != 1 or tex or seq or show or (x, y) != MIDDLE:
            raise ValueError("picture %d is not one sequence in the middle" % len(ags))
        ags.append(ag)
    return z[o:o + n], l["seqs"][0], ags


def widen(seq):
    """the disc's sequence for a screen wider than 4:3 (changed in place): the dark round its scope goes on, as dark as at its own side, to where the PC's pieces end. The disc has
    nothing there: ours"""
    parts, groups, sprites = seq["parts"], seq["sgroups"], seq["sprites"]
    for g in sorted({a[1] for a in seq["anims"] if a[34] == DARK}):
        first, n = groups[g][:2]
        new = []
        for p in parts[first:first + n]:
            i = 0 if abs(p[0]) > abs(p[2]) else 2      # its outer side
            if abs(p[i]) < MIDDLE[0]:
                continue
            s = list(sprites[p[4]])
            s[2 - i] = s[i]
            sprites.append(s)
            new.append([-WIDE, p[1], p[i], p[3], len(sprites) - 1] if p[i] < 0 else [p[i], p[1], WIDE, p[3], len(sprites) - 1])
        if new:
            old = parts[first:first + n]
            groups[g] = [len(parts), n + len(new), *groups[g][2:]]
            parts += old + new


def cover(seq, ag):
    """units from the middle to each side that the picture of group ag hides; what flies through it does not count. The screen's half is up to 277 at 4:3, 370 at 16:9: the game draws
    this one picture as much wider as it needs"""
    first, n = seq["agroups"][ag][:2]
    w = [min(abs(p[0]), abs(p[2])) for a in seq["anims"][first:first + n] if a[8] == a[9]
         for p in seq["parts"][seq["sgroups"][a[1]][0]:sum(seq["sgroups"][a[1]][:2])]]
    return max(w)


def light(im, scale, seq, ags, gs=False):
    """the PC's pictures are added light, and what is added is (D-BOSS-475, D-BOSS-503; FOOTAGE: PS4, 60 pictures a second)
        min(1, texel / 128 x V) x the texel's own strength x A        V = min(255, sprite x tint / 128) / 255, A = the sprite's strength x the tint's, 128 = 1
    and for a sprite that scrolls (the white and its streaks: another shader, it seems) V x V x 2 for V, A x A for A (sprite = the colour in the sprite's row, tint = the animation's). No blend of ours holds a colour at white before its strength, so those colours are put into the sheet: a layer of it, one under
    the other, for each pair of colours. -> (the new sheet, {"n": layers, "at": {tint: {sprite: layer}}}); (im, None) = not all of it is added light: drawn as all others.
    A sprite that scrolls comes round within its own rectangle (EXE to EXE: scroll x step x the sheet's width, GS CLAMP 3 = region repeat with the mask right - left):
    its first column is put behind its last one, so that a filtered texel there has the right neighbour
    gs: the PS2's own sum, for the white of its disc (D-BOSS-568): min(255, texel x colour / 128) x strength, also of what scrolls. Its layers come under the sheet, which its other pictures
    keep (they are not all added light); rows also has "once" and "ag", the one group it is for"""
    pairs, boxes = [], {}
    for ag in ags:
        first, n = seq["agroups"][ag][:2]
        for a in seq["anims"][first:first + n]:
            if a[34] != 1 or a[35] & 0xFFFFFF != a[36] & 0xFFFFFF:
                return im, None
            tint = 0x808080 if a[0] & 0x400 else a[35] & 0xFFFFFF
            at, count = seq["sgroups"][a[1]][:2]
            for p in seq["parts"][at:at + count]:
                s = seq["sprites"][p[4]]
                own = {c & 0xFFFFFF for c in s[6:10]}
                if len(own) != 1:
                    return im, None
                pair = (tint, own.pop())
                if pair not in pairs:
                    pairs.append(pair)
                boxes.setdefault(pair, set()).add(tuple(s[:4]) + (bool(s[4]),))
    k0 = 1 if gs else 0
    out, rows = Image.new("RGBA", (im.width, im.height * (k0 + len(pairs)))), {"n": k0 + len(pairs), "at": {}}
    if gs:
        out.paste(im, (0, 0))
        rows.update(once=True, ag=ags[0])
    for k, (tint, own) in enumerate(pairs, k0):
        rows["at"].setdefault(tint, {})[own] = k
        v = [min(255, (own >> 8 * i & 255) * (tint >> 8 * i & 255) / 128) / 255 for i in range(3)]
        layer = im.copy()
        for x0, y0, x1, y1, scrolls in sorted(boxes[(tint, own)]):
            x0, y0, x1, y1 = math.floor(x0), math.floor(y0), math.ceil(x1), math.ceil(y1)   # (disc.inset: half a pixel inside)
            box = (x0 * scale, y0 * scale, min(im.width, x1 * scale + 1), min(im.height, y1 * scale + 1))
            if scrolls:
                box = box[:2] + (min(im.width, (x1 + 1) * scale), box[3])
            lut = [[min(255, round(t / 128 * (f * f * 2 if scrolls and not gs else f) * 255)) for t in range(256)] for f in v] + [list(range(256))]
            piece = im.crop(box).point(sum(lut, []))
            layer.paste(piece, box[:2])
            if scrolls and box[2] < im.width:
                layer.paste(piece.crop((0, 0, 1, piece.height)), (box[2], box[1]))
        out.paste(layer, (0, im.height * k))
    return out, rows


def bake(kh2, out, ps2=False):
    from hud import hudbake   # (it runs this; the build starts it as a program)
    done = []
    for key, (rel, hd) in FILES.items():
        if not os.path.isfile(os.path.join(kh2, rel)):
            continue
        with open(os.path.join(kh2, rel), "rb") as f:
            imgd, s, ags = read(f.read())
        seq = hudbake._seq_json(s, "scope")
        w0, h0 = kh2hud.imgd_size(imgd)
        os.makedirs(os.path.join(out, DIR), exist_ok=True)
        dst = os.path.join(out, DIR, key + ".png")
        big, own = os.path.join(kh2, hd), {}
        if not ps2 and os.path.isfile(big):
            with Image.open(big) as im:
                im = im.convert("RGBA")
            if im.width % w0 or im.height * w0 != im.width * h0:
                raise ValueError(f"picture {im.width} x {im.height} is not a whole multiple of the IMGD {w0} x {h0}")
            src = f"DATA {rel} + {hd}"
            size = im.size
            im, rows = light(im, im.width // w0, seq, ags)
            own = {"light": rows} if rows else {}
        else:
            im = disc.picture(imgd)
            size = im.size
            disc.inset(seq)
            if ps2:
                widen(seq)
                im, rows = light(im, 1, seq, ags[-1:], gs=True)
                own = {"light": rows} if rows else {}
            src = f"DATA {rel}" + (" (PS2 disc)" if ps2 else f" (its PS2 picture: no {hd})")
        im.save(dst)
        row = {"file": f"{DIR}/{key}.png", "w": size[0], "h": size[1], "ps2w": w0, "ps2h": h0, "scale": size[0] // w0, "src": src}
        with open(os.path.join(out, DIR, key + ".json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump({"v": 1, "key": key, "sheets": {"scope": row}, "seqs": {"scope": seq}, "ags": ags, "cover": cover(seq, ags[-1]), **own}, f, indent=0, sort_keys=True)
        done.append(key)
    return done
