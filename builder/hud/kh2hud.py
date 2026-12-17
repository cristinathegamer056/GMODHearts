"""Readers for the KH2 files the HUD bake needs (offline, read-only; little-endian throughout).

Formats (field order checked against the kit's hudbake `seq` dump of the user's es0field 'gaug' / tt0command 'comw':
every sprite, part, sprite group, animation and animation group equal, HUD plan H1 builder run):
  BAR   'BAR\\x01', u32 count, 8 pad; entries {u16 type, u16 dup, char name[4], u32 off (from the file start), u32 size}
  IMGD  'IMGD' ... u16 width @0x1C, u16 height @0x1E (the PS2 texture; the PC's HD PNG is a multiple of it)
  SEQD  'SEQD', u32 version, then 5 x (u32 count, u32 offset from the SEQD start):
        sprites      44 B {i32 unk, i32 left, top, right, bottom (texture px), f32 u_scroll, v_scroll, u32 colour L, T, R, B}
        parts        20 B {i32 left, top, right, bottom (screen px around the anchor), i32 sprite}
        sprite groups 4 B {u16 first part, u16 count}
        animations  144 B {u32 flags, i32 sprite group, frame start, frame end, translate x0 x1 y0 y1, pivot x0 x1 y0 y1,
                           f32 rotation x0 x1 y0 y1 z0 z1, scale 0 1, scale x0 x1, scale y0 y1, curve x0 y0 x1 y1,
                           bounce x0 x1 y0 y1, i16 bounce x count, y count, i32 colour blend, u32 colour 0, colour 1}
        anim groups  36 B {u16 first anim, u16 count, i16 do-not-loop, i16 unk06, i32 loop start, loop end,
                           light x, text y, text scale, ui padding, text x}
  LAYD  'LAYD', u32 version, u32 n props, off, u32 n groups, off, u32 n seqs, off (offsets from the LAYD start)
        props  24 B {i32 texture, sequence, anim group, show at frame, x, y}
        groups 20 B {u16 first prop, u16 count, i32 x4 unknown}
        seqs   u32 offset each -> an embedded SEQD
  sys.bar entry 'sys': u32 version, u32 n, n x {u32 id, u32 offset (from the entry start)}; a message = bytes up to 0
  03system.bin entry 'item': u32 version, u32 n, n x 24 B {u16 id, u8 type, u8 flag0, u8 flag1, u8 rank, u8 b6, u8 b7,
        u16 name msg, u16 desc msg, ...}; for an ability row (type 19) b6 = category, b7 = AP cost (see read_abilities)
"""
import struct

SPRITE = struct.Struct("<5i2f4I")
PART = struct.Struct("<5i")
SGROUP = struct.Struct("<2H")
ANIM = struct.Struct("<I3i4i4i6f6f4f4f2hi2I")
AGROUP = struct.Struct("<2H2h7i")
PROP = struct.Struct("<6i")
LGROUP = struct.Struct("<2H4i")
assert (SPRITE.size, PART.size, SGROUP.size, ANIM.size, AGROUP.size, PROP.size, LGROUP.size) == (44, 20, 4, 144, 36, 24, 20)

# field names, in file order, of the records above (gen/hud.lua stores the rows as arrays in this order)
SPRITE_COLS = ["left", "top", "right", "bottom", "u_scroll", "v_scroll", "col_l", "col_t", "col_r", "col_b"]
PART_COLS = ["left", "top", "right", "bottom", "sprite"]
SGROUP_COLS = ["first", "count"]
ANIM_COLS = ["flags", "sg", "f0", "f1", "tx0", "tx1", "ty0", "ty1", "px0", "px1", "py0", "py1",
             "rx0", "rx1", "ry0", "ry1", "rz0", "rz1", "sc0", "sc1", "sx0", "sx1", "sy0", "sy1",
             "cx0", "cy0", "cx1", "cy1", "bx0", "bx1", "by0", "by1", "bxn", "byn", "blend", "col0", "col1"]
AGROUP_COLS = ["first", "count", "noloop", "unk06", "loop0", "loop1", "light_x", "text_y", "text_scale", "ui_pad", "text_x"]
PROP_COLS = ["tex", "seq", "ag", "show", "x", "y"]
LGROUP_COLS = ["first", "count"]

ABILITY_TYPE = 19   # 03system item type of an ability row (DATA 03system: every row of core/abil.lua's items has it)
ABILITY_SRC = ("DATA 03system item rows of type 19: byte +6 = category, byte +7 = AP cost (the AP byte equals Kairi "
               "sora_abil.h AB_TAB's VERIFIED costs for Air Combo Plus 1, Finishing Plus 5, Negative Combo 2, Combo Master 4, "
               "Aerial Recovery 2, Aerial Sweep 2, Spiral 2, Finish 3, Dive 2, Dodge Roll 3; checked on the user's files)")


def read_bar(b):
    """[(type, name, off, size)] of a BAR file"""
    if b[:4] != b"BAR\x01":
        raise ValueError("not a BAR file")
    n = struct.unpack_from("<I", b, 4)[0]
    out = []
    for i in range(n):
        t, _dup, name, off, size = struct.unpack_from("<HH4sII", b, 16 + 16 * i)
        out.append((t, name.rstrip(b"\0").decode("ascii", "replace"), off, size))
    return out


def bar_entry(b, name, magic=None):
    """bytes of the first entry called `name` (and starting with `magic` when given)"""
    for _t, n, off, size in read_bar(b):
        if n == name and (magic is None or b[off:off + len(magic)] == magic):
            return b[off:off + size]
    raise KeyError(f"BAR has no entry {name!r}" + (f" ({magic!r})" if magic else ""))


def imgd_size(b):
    if b[:4] != b"IMGD":
        raise ValueError("not an IMGD")
    return struct.unpack_from("<HH", b, 0x1C)


def _rows(b, st, count, off):
    return [st.unpack_from(b, off + st.size * i) for i in range(count)]


def read_seqd(b):
    """a SEQD -> {version, sprites, parts, sgroups, anims, agroups}: lists of tuples in the *_COLS order"""
    if b[:4] != b"SEQD":
        raise ValueError("not a SEQD")
    h = struct.unpack_from("<I10I", b, 4)
    ver, tabs = h[0], [(h[1 + 2 * i], h[2 + 2 * i]) for i in range(5)]
    sp, pa, sg, an, ag = (_rows(b, st, c, o) for st, (c, o) in zip((SPRITE, PART, SGROUP, ANIM, AGROUP), tabs))
    return {"version": ver,
            "sprites": [r[1:] for r in sp],                       # (unk00 dropped: 0 in every row of the user's files)
            "parts": pa, "sgroups": sg, "anims": an, "agroups": ag}


def read_layd(b):
    """a LAYD -> {props, groups, seqs: [read_seqd]}"""
    if b[:4] != b"LAYD":
        raise ValueError("not a LAYD")
    _ver, np_, op, ng, og, ns, os_ = struct.unpack_from("<7I", b, 4)
    seqs = []
    for i in range(ns):
        o = struct.unpack_from("<I", b, os_ + 4 * i)[0]
        seqs.append(read_seqd(b[o:]))
    return {"props": _rows(b, PROP, np_, op), "groups": [r[:2] for r in _rows(b, LGROUP, ng, og)], "seqs": seqs}


def read_msgs(sysbar, entry="sys"):
    """{id: message bytes (up to the first 0)} of a msg BAR (sys.bar)"""
    m = bar_entry(sysbar, entry)
    _ver, n = struct.unpack_from("<II", m, 0)
    out = {}
    for i in range(n):
        mid, moff = struct.unpack_from("<II", m, 8 + 8 * i)
        end = m.index(b"\0", moff)
        out[mid] = m[moff:end]
    return out


def msg(table, mid):
    """a message by id; KH2 refers to sys.bar ids with or without the 0x8000 bit (item names): try both"""
    for k in (mid, mid & 0x7FFF, mid | 0x8000):
        if k in table:
            return table[k]
    return None


# COPIED from Dusklight Hearts builder/sorabuild/hud/text/kh2_levels.py (kh2_text, PUNCT): KH2 international text,
# 0x01 space, 0x02 newline, 0x2e.. 'A'-'Z', 0x9a.. 'a'-'z', 0x90.. '0'-'9'; unknown bytes come out as {xx}. Used for log
# lines and readable names only: the HUD draws the raw codes with KH2's own font sheet.
PUNCT = {0x66: "-", 0xec: "'", 0xee: "'", 0xed: '"', 0x2b: "+", 0x86: "&"}


def kh2_text(codes):
    s = []
    for c in codes:
        if c == 0x01:
            s.append(" ")
        elif c == 0x02:
            s.append("\n")
        elif 0x2e <= c <= 0x47:
            s.append(chr(ord("A") + c - 0x2e))
        elif 0x9a <= c <= 0xb3:
            s.append(chr(ord("a") + c - 0x9a))
        elif 0x90 <= c <= 0x99:
            s.append(chr(ord("0") + c - 0x90))
        elif c in PUNCT:
            s.append(PUNCT[c])
        else:
            s.append("{%02x}" % c)
    return "".join(s)


def read_abilities(system):
    """03system.bin item rows of type 19 (abilities), in table order: [{item, cat, ap, name_msg, desc_msg}].
    cat = byte +6, ap = byte +7 of the row (DATA 03system; read here: the AP byte equals Kairi sora_abil.h AB_TAB's
    "VERIFIED" costs for Air Combo Plus 1, Finishing Plus 5, Negative Combo 2, Combo Master 4, Aerial Recovery 2,
    Aerial Sweep 2, Spiral 2, Finish 3, Dive 2, Dodge Roll 3; cat 0 / 2 / 3 = Support / Action / Growth matches its
    categories = GUESS-light)"""
    it = bar_entry(system, "item")
    _ver, n = struct.unpack_from("<II", it, 0)
    out = []
    for i in range(n):
        iid, typ, _f0, _f1, _rank, cat, ap, name, desc = struct.unpack_from("<HBBBBBBHH", it, 8 + 24 * i)
        if typ == ABILITY_TYPE:
            out.append({"item": iid, "cat": cat, "ap": ap, "name_msg": name, "desc_msg": desc})
    return out
