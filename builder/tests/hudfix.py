"""Synthetic KH2 HUD files for the hudbake tests (made-up numbers and pixels, no game bytes).

make_extract(root) writes a tiny fake KH2 extract with every file builder/hud/pieces.py names:
  es0field.2dd ('gaug': 3 sprites, 2 parts in 1 sprite group, 2 anims in 1 anim group, IMGD 64 x 32, HD PNG 128 x 64),
  tt0command.2dd ('comw': 1 sprite, 1 part, 1 anim, IMGD 32 x 16, HD PNG 64 x 32), camp.2ld (LAYD with 2 SEQDs, 2 props,
  1 group; IMGZ with one IMGD 32 x 32, HD PNG 64 x 64), the face DDS (8 x 8 BGRA), the font / icon PNGs, fontinfo.bar,
  three command menu looks (LOOKS: shaped like tt0command), sys.bar (every pieces.LABELS id + 4 ability name / description messages) and 03system.bin (2 abilities, 1 other item).
"""
import os
import struct

from PIL import Image


def bar(entries):
    """entries = [(type, name, bytes)] -> a BAR file (offsets from the file start)"""
    head = 16 + 16 * len(entries)
    out, body = bytearray(b"BAR\x01" + struct.pack("<I", len(entries)) + b"\0" * 8), bytearray()
    for t, name, data in entries:
        out += struct.pack("<HH4sII", t, 0, name.encode("ascii"), head + len(body), len(data))
        body += data
        body += b"\0" * (-len(body) % 16)
    return bytes(out + body)


def imgd(w, h):
    b = bytearray(0x40)
    b[0:4] = b"IMGD"
    struct.pack_into("<HH", b, 0x1C, w, h)
    return bytes(b)


def seqd(sprites, parts, sgroups, anims, agroups, version=352):
    """rows as tuples: sprite (unk, l, t, r, b, us, vs, cL, cT, cR, cB), part (l, t, r, b, sprite), sgroup (first, count),
    anim (37 values in kh2hud.ANIM_COLS order), agroup (11 values in kh2hud.AGROUP_COLS order)"""
    fmts = ["<5i2f4I", "<5i", "<2H", "<I3i4i4i6f6f4f4f2hi2I", "<2H2h7i"]
    tabs = [sprites, parts, sgroups, anims, agroups]
    off, head, body = 48, [], bytearray()
    for f, rows in zip(fmts, tabs):
        head += [len(rows), off + len(body)]
        for r in rows:
            body += struct.pack(f, *r)
    return b"SEQD" + struct.pack("<I10I", version, *head) + bytes(body)


def layd(props, groups, seqs):
    """props (tex, seq, ag, show, x, y), groups (first, count), seqs = [SEQD bytes]"""
    head = 32
    p = b"".join(struct.pack("<6i", *r) for r in props)
    g = b"".join(struct.pack("<2H4i", a, n, 0, 0, 0, 0) for a, n in groups)
    op, og = head, head + len(p)
    os_ = og + len(g)
    first = os_ + 4 * len(seqs)
    offs, blob = [], bytearray()
    for s in seqs:
        offs.append(first + len(blob))
        blob += s
        blob += b"\0" * (-len(blob) % 16)
    return (b"LAYD" + struct.pack("<7I", 256, len(props), op, len(groups), og, len(seqs), os_) + p + g
            + struct.pack(f"<{len(seqs)}I", *offs) + bytes(blob))


def imgz(w, h):
    i = imgd(w, h)
    return b"IMGZ" + struct.pack("<3I", 256, 16, 1) + struct.pack("<2I", 0x18, len(i)) + i


def msgs(table):
    """{id: bytes} -> a sys.bar ('sys' entry)"""
    ids = sorted(table)
    body, offs = bytearray(), []
    base = 8 + 8 * len(ids)
    for i in ids:
        offs.append(base + len(body))
        body += table[i] + b"\0"
    m = struct.pack("<II", 1, len(ids)) + b"".join(struct.pack("<II", i, o) for i, o in zip(ids, offs)) + bytes(body)
    return bar([(2, "sys", m)])


def item_row(iid, typ, cat, ap, name, desc):
    return struct.pack("<HBBBBBBHH", iid, typ, 0, 0, 0, cat, ap, name, desc) + b"\0" * 12


def dds32(w, h, bgra):
    words = [124, 0x100F, h, w, w * 4, 0, 1] + [0] * 11 + [32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000] + [0x1000, 0, 0, 0, 0]
    return struct.pack("<4s31I", b"DDS ", *words) + bytes(bgra)


def png(path, w, h, rgba=(200, 100, 50, 255)):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.new("RGBA", (w, h), rgba).save(path)


def anim(sg, f0=0, f1=10, tx=5, ty=-3):
    a = [0x41B70, sg, f0, f1, tx, tx, ty, ty, 0, 0, 0, 0] + [0.0] * 6 + [1.0] * 6 + [0.0, 1.0, 1.0, 1.0] + [0.0] * 4
    return tuple(a + [0, 0, 0, 0x00808080, 0x80808080])


GAUG = dict(sprites=[(0, 0, 0, 16, 8, 0.0, 0.0, 0x80808080, 0x80808080, 0x80808080, 0x80808080),
                     (0, 16, 0, 32, 8, 0.5, 0.0, 0x80FF0000, 0x80808080, 0x80808080, 0x80808080),
                     (0, 0, 8, 64, 32, 0.0, 0.0, 0x40000000, 0x40000000, 0x40000000, 0x40000000)],
            parts=[(-8, -4, 8, 4, 0), (8, -4, 24, 4, 1)], sgroups=[(0, 2)],
            anims=[anim(0), anim(0, 10, 20, 7, 1)], agroups=[(0, 2, 1, 623, 0, 0, 6, -12, 0, 45, 360)])
COMW = dict(sprites=[(0, 0, 0, 32, 16, 0.0, 0.0, 0x80808080, 0x80808080, 0x80808080, 0x80808080)],
            parts=[(0, 0, 32, 16, 0)], sgroups=[(0, 1)], anims=[anim(0)], agroups=[(0, 1, 0, 0, 0, 10, 0, 0, 0, 0, 0)])

# message codes: KH2 international text (0x2e.. 'A', 0x9a.. 'a', 0x01 space)
def kh2(s):
    out = []
    for ch in s:
        if ch == " ":
            out.append(1)
        elif "A" <= ch <= "Z":
            out.append(0x2e + ord(ch) - ord("A"))
        elif "a" <= ch <= "z":
            out.append(0x9a + ord(ch) - ord("a"))
        else:
            raise ValueError(ch)
    return bytes(out)


# an actor's HP-gauge face (made up): 2 faces on a 32 x 16 sheet, ag 0 = the low one, ag 1 = the normal one
FACE = dict(sprites=[(0, 0, 0, 16, 16, 0.0, 0.0, 0x80808080, 0x80808080, 0x80808080, 0x80808080),
                     (0, 16, 0, 32, 16, 0.0, 0.0, 0x80808080, 0x80808080, 0x80808080, 0x80808080)],
            parts=[(-8, -10, 8, 6, 0), (-8, -10, 8, 6, 1)], sgroups=[(0, 1), (1, 1)],
            anims=[anim(0, 0, 29, 0, 0), anim(1, 0, 60, 0, 0)], agroups=[(0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0), (1, 1, 0, 0, 60, 0, 0, 0, 0, 0, 0)])


def actor_face(page, face=FACE):
    """an actor archive (.a.us): its effects entry and the face IMGD + SEQD (EXE looks for entry 'face')"""
    return bar([(0x12, "p_ex", b"PAX_"), (0x18, "face", page), (0x19, "face", seqd(**face))])


FORM_FACES = (("face_valor", (120, 10, 20), FACE), ("face_limit", (10, 20, 120), dict(FACE, parts=[(-7, -9, 9, 7, 0), (-7, -9, 9, 7, 1)])))


LOOKS = {"zz0": (10, 20, 200, 255), "tt6": (90, 90, 90, 255), "wm0": (90, 90, 90, 255)}   # 3 command menu looks, 2 pictures

ABILITY_ROWS = [  # (item, type, cat, ap, name msg, desc msg): made up, 2 abilities + 1 plain item
    (269, 19, 2, 2, 0xB999, 0xB99A),
    (1, 0, 0, 40, 0xA000, 0xA001),
    (564, 19, 3, 3, 0xCE83, 0xCE84),
]


def make_extract(root, skip=(), actor=False):
    """write the fake extract under root; rel paths in `skip` are left out; actor = also Sora's actor face (pieces.ACTOR_FACE)"""
    from hud import pieces

    def put(rel, data):
        if rel in skip:
            return
        p = os.path.join(root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(data)

    def put_png(rel, w, h):
        if rel not in skip:
            png(os.path.join(root, rel), w, h)

    g, c = pieces.SHEETS["gauge"], pieces.SHEETS["command"]
    put(g[0], bar([(0x18, "fiel", imgd(16, 16)), (0x18, "gaug", imgd(64, 32)), (0x19, "gaug", seqd(**GAUG))]))
    put_png(g[2], 128, 64)
    put(c[0], bar([(0x18, "comw", imgd(32, 16)), (0x19, "comw", seqd(**COMW))]))
    put_png(c[2], 64, 32)
    for key, rgba in LOOKS.items():
        look = pieces.LOOKS[key]
        put(look[0], bar([(0x18, "comw", imgd(32, 16)), (0x19, "comw", seqd(**COMW))]))
        if look[2] not in skip:
            png(os.path.join(root, look[2]), 64, 32, rgba)
    cp = pieces.SHEETS["camp"]
    lay = layd([(0, 1, 0, 0, 10, 20), (0, 1, 0, 5, 30, 40)], [(0, 2)], [seqd(**COMW), seqd(**GAUG)])
    put(cp[0], bar([(0x1D, "camp", imgz(32, 32)), (0x1C, "camp", lay)]))
    put_png(cp[2], 64, 64)
    put(pieces.FACE, dds32(8, 8, bytes([10, 20, 30, 255]) * 64))
    if actor:   # KH2's own HP-gauge faces (optional): Sora's with its HD picture, Roxas' archive without (its PS2 picture is used)
        rel, hd = pieces.ACTOR_FACE["face"]
        put(rel, actor_face(disc_page(32, 16, b"\x01" * 512, {1: (9, 9, 9, 0x80)})))
        put(hd, dds32(128, 64, bytes([1, 2, 3, 255]) * (128 * 64)))
        put(pieces.ACTOR_FACE["face_roxas"][0], actor_face(disc_page(32, 16, b"\x01" * 512, {1: (70, 80, 90, 0x80)})))
        for name, c, d in FORM_FACES:   # two of the forms' (optional too): Valor's as Sora's, Limit's with cells of its own
            put(pieces.ACTOR_FACE[name][0], actor_face(disc_page(32, 16, b"\x01" * 512, {1: (*c, 0x80)}), d))
            put(pieces.ACTOR_FACE[name][1], dds32(128, 64, bytes([c[2], c[1], c[0], 255]) * (128 * 64)))
    put_png(pieces.FONT_PNG, 1008, 64)
    put_png(pieces.ICON_PNG, 1008, 96)
    put(pieces.FONTINFO, bar([(2, "sys", bytes(range(5, 15)) * 28), (2, "icon", b"\x12" * 60)]))
    table = {mid & 0x7FFF: kh2("L" + "abel" * (1 + i % 3)) for i, mid in enumerate(sorted(pieces.LABELS.values()))}
    table[0xB999 & 0x7FFF] = kh2("Aerial Sweep")
    table[0xB99A & 0x7FFF] = kh2("Sweep") + b"\x02" + kh2("down")
    table[0xCE83] = kh2("Dodge Roll")   # this one under the raw id (msg() tries both)
    table[0xCE84 & 0x7FFF] = kh2("Roll")
    put(pieces.SYSBAR, msgs(table))
    items = struct.pack("<II", 1, len(ABILITY_ROWS)) + b"".join(item_row(*r) for r in ABILITY_ROWS)
    put(pieces.SYSTEM, bar([(2, "item", items)]))
    return root


# ---------------------------------------------------------------- the same from a PS2 disc: pictures inside the original/ files
def disc_page(w, h, index, palette, swizzled=False):
    """an 8-bit IMGD: index = w * h bytes in picture order, palette = {index: (r, g, b, a)} with the PS2's alpha (0x80 = full)"""
    from hud import disc
    if swizzled:
        px = bytearray(w * h)
        for i, at in enumerate(disc._swizzle8(w, h)):
            px[at] = index[i]
        index = bytes(px)
    return _disc_imgd(w, h, 0x13, 5 if swizzled else 1, bytes(index), disc_palette(palette))


def disc_palette(palette):
    pal = bytearray(1024)
    for i, c in palette.items():
        at = (i & 0xE7) | ((i & 8) << 1) | ((i & 16) >> 1)      # the PS2 stores rows 8-15 and 16-23 of each 32 swapped
        pal[4 * at:4 * at + 4] = bytes(c)
    return bytes(pal)


def _disc_imgd(w, h, psm, flags, data, pal=b""):
    b = bytearray(0x40)
    b[0:4] = b"IMGD"
    struct.pack_into("<4I", b, 8, 0x40, len(data), 0x40 + len(data), len(pal))
    struct.pack_into("<HH", b, 0x1C, w, h)
    struct.pack_into("<H", b, 0x26, psm)
    struct.pack_into("<I", b, 0x3C, flags)
    return bytes(b) + data + pal


def disc_page32(w, h, rgba):
    return _disc_imgd(w, h, 0x00, 1, bytes(rgba) * (w * h))


def disc_fontimage(glyphs):
    """a fontimage.bar: 'sys' 512 x 512 x 4 bits (two 2-bit planes of 18 x 18 cells), glyphs = {cell: rows of "0123"}; 'icon'
    256 x 160 x 8 bits, every 24 x 24 cell filled with its own number"""
    s = bytearray(512 * 256)
    for cell, rows in glyphs.items():
        row, col = divmod(cell, 28)
        plane, row = divmod(row, 28)
        for y, line in enumerate(rows):
            for x, v in enumerate(line):
                p = (row * 18 + y) * 512 + col * 18 + x
                s[p >> 1] |= int(v) << (2 * plane + 4 * (p & 1))
    icon = bytearray(256 * 160)
    for y in range(144):
        for x in range(240):
            icon[y * 256 + x] = y // 24 * 10 + x // 24
    pal = disc_palette({i: (i, 2 * i, 3 * i, 0x80) for i in range(60)})
    return bar([(0x18, "sys", bytes(s)), (0x18, "icon", bytes(icon) + pal)])


BOX = ["0" * 18] * 2 + ["00" + "3" * 10 + "0" * 6] * 14 + ["0" * 18] * 2      # a "letter": 10 wide, 14 high


def make_disc(root, skip=(), actor=False):
    """write a fake disc extract under root: the 2dd / 2ld files of make_extract with a picture inside, no HD PNG at all"""
    from hud import disc, pieces

    def put(rel, data):
        if rel in skip:
            return
        p = os.path.join(root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(data)

    def page(w, h, colour=(200, 100, 50, 0x80)):
        return disc_page(w, h, b"\x01" * (w * h), {1: colour}, swizzled=True)

    g, c, cp = (pieces.SHEETS[k] for k in ("gauge", "command", "camp"))
    put(g[0], bar([(0x18, "gaug", page(64, 32)), (0x19, "gaug", seqd(**GAUG))]))
    put(c[0], bar([(0x18, "comw", page(32, 16)), (0x19, "comw", seqd(**COMW))]))
    for key, (r, gr, b, _a) in LOOKS.items():
        put(pieces.LOOKS[key][0], bar([(0x18, "comw", page(32, 16, (r, gr, b, 0x80))), (0x19, "comw", seqd(**COMW))]))
    i = page(32, 32)
    lay = layd([(0, 1, 0, 0, 10, 20), (0, 1, 0, 5, 30, 40)], [(0, 2)], [seqd(**COMW), seqd(**GAUG)])
    put(cp[0], bar([(0x1D, "camp", b"IMGZ" + struct.pack("<5I", 256, 16, 1, 0x18, len(i)) + i), (0x1C, "camp", lay)]))
    put(pieces.DISC_FACE, b"\0" * 32 + disc_page32(8, 8, (30, 20, 10, 255)))
    if actor:
        put(pieces.ACTOR_FACE["face"][0], actor_face(page(32, 16, (40, 50, 60, 0x80))))
        put(pieces.ACTOR_FACE["face_roxas"][0], actor_face(page(32, 16, (70, 80, 90, 0x80))))
        for name, c, d in FORM_FACES:
            put(pieces.ACTOR_FACE[name][0], actor_face(page(32, 16, (*c, 0x80)), d))
    put(pieces.DISC_FONT, disc_fontimage({cell: BOX for cell in set(disc.CELLS.values()) | set(disc.SMALL.values())}))
    put(pieces.FONTINFO, bar([(2, "sys", bytes([15]) * 1568)]))
    items = struct.pack("<II", 1, len(ABILITY_ROWS)) + b"".join(item_row(*r) for r in ABILITY_ROWS)
    put(pieces.SYSTEM, bar([(2, "item", items)]))
    return root
