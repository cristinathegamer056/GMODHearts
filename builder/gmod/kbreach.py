"""Each KH2 Keyblade's attack spheres -> lua/kh2sora/gen/kbreach.lua (GMODHearts drive task 3; gitignored: KH2-derived).

spheres() is a port of Legend of Kairi src\\tools\\kbreach_gen.py spheres() (Kairi commit fb0946e, s249 kbreach). Source (KH2 data,
the user's own extract, only read): <kh2>/<pkg>/original/obj/W_EX010[_<SET>].mdlx, BAR entry type 23 (the model's collision
table: u32 count, rows from +0x40, 20 bytes each, OpenKH ObjectCollision: u8 Group, u8 Parts, s16 Argument, u8 Type, u8 Shape,
s16 Bone, s16 X, Y, Z, PositionHeight, Radius, Height). The TYPE 6 rows are the weapon's attack shapes: while an attack window
(atkp, group) is live KH2 takes every type-6 row whose Group = the window's group (EXE via Kairi
src/runtime/sora_kbreach.h:6, src/tools/kbreach_gen.py:9). In every Keyblade model they are spheres (shape 3, Radius = Height) on bone 2 (the grip)
at (X, 0, 0), PositionHeight 0: checked, anything else stops the convert. Groups 1 / 2 differ per Keyblade, 3..7 are equal
on all of them. Form swings use 3 / 4 / 5 / 6 too (Valor a303 / a304 / a332 / a333, Master a332 = D333: master review I1), so
every group is written, for each hand's set.

gen/kbreach.lua = { ["<set>"] = { [group] = {{d, r}, ...}, ... }, ... }: every group, in file order; d = X cm (Params'
sign: 0 = the grip, negative toward the tip; = -Kairi's cm), r = radius cm. Set codes lower case (project decision): "00" = W_EX010.
"""
import os
import struct

PKG_ORDER = ["kh2_first", "kh2_second", "kh2_third", "kh2_fourth", "kh2_fifth", "kh2_sixth"]   # later packages override
GRIP_BONE = 2
ATTACK_TYPE = 6
SPHERE = 3


def die(m):
    raise SystemExit("convert: kbreach: " + m)


def set_of(mdlx_name):
    """W_EX010 -> "00", W_EX010_A0 -> "a0" (lower case, R9)"""
    base = os.path.splitext(mdlx_name)[0]
    if base.upper() == "W_EX010":
        return "00"
    if not base.upper().startswith("W_EX010_"):
        die(f"{mdlx_name} is not a W_EX010 Keyblade")
    return base[8:].lower()


def mdlx_of(st):
    return "W_EX010.mdlx" if st == "00" else f"W_EX010_{st.upper()}.mdlx"


def kh2_obj(kh2, name):
    """<kh2>/<pkg>/original/obj/<name>, the last package that has it; None when absent"""
    hit = None
    for p in PKG_ORDER:
        c = os.path.join(kh2, p, "original", "obj", name)
        if os.path.isfile(c):
            hit = c
    return hit


def col_rows(path):
    """every row of an mdlx's collision table (BAR type 23) as (group, type, shape, bone, x, y, z, ph, r, h), file order
    (master task 3: split out of spheres(); P_EX100_TRIF.mdlx row 17 = D334's body sphere)"""
    with open(path, "rb") as f:
        d = f.read()
    if d[:4] != b"BAR\x01":
        die("%s is not a BAR file" % path)
    out = None
    for i in range(struct.unpack_from("<I", d, 4)[0]):
        t, _, _, off, sz = struct.unpack_from("<HH4sII", d, 16 + 16 * i)
        if t != 23:
            continue
        if out is not None:
            die("%s: two collision entries" % path)
        n = struct.unpack_from("<i", d, off)[0]
        if not 0 < n < 256 or 0x40 + 20 * n > sz:
            die("%s: odd collision table (%d rows)" % (path, n))
        out = []
        for k in range(n):
            g, _, _, ty, sh, bone, x, y, z, ph, r, h = struct.unpack_from("<BBhBBhhhhhhh", d, off + 0x40 + 20 * k)
            out.append((g, ty, sh, bone, x, y, z, ph, r, h))
    return out or []


def spheres(path):
    """[(group, cm along the blade, radius cm)] in file order (KH2 walks them in that order); cm = -X (Kairi's sign)"""
    out = []
    for k, (g, ty, sh, bone, x, y, z, ph, r, h) in enumerate(col_rows(path)):
        if ty != ATTACK_TYPE:
            continue
        if sh != SPHERE or bone != GRIP_BONE or y or z or ph or r != h or not 0 < r < 256:
            die("%s: attack row %d is not a sphere on bone 2's x axis (shape %d bone %d (%d %d %d) ph %d r %d h %d)"
                % (path, k, sh, bone, x, y, z, ph, r, h))
        out.append((g, -x, r))
    if not out:
        die("%s: no attack spheres" % path)
    if len(out) > 32:
        die("%s: %d attack rows (KH2's attack object keeps 32)" % (path, len(out)))
    return out


def groups(sp):
    """spheres() rows -> {group: [(d, r)]} for every group there is, d = -cm (Params' sign)"""
    return {g: [(-cm, r) for gg, cm, r in sp if gg == g] for g in sorted({x[0] for x in sp})}


def build(kh2, sets, log=None):
    """{set: {group: [(d, r)]}} for each set code. A set whose mdlx is missing or damaged: with `log` one WARNING and it is
    left out (the addon then uses core/params.lua's Kingdom Key reach for it), without it the convert stops"""
    out = {}
    for st in sets:
        try:
            p = kh2_obj(kh2, mdlx_of(st))
            if not p:
                die(f"no obj/{mdlx_of(st)} in the KH2 extract {kh2}")
            out[st] = groups(spheres(p))
        except (Exception, SystemExit) as e:
            if log is None:
                raise
            log(f"WARNING kbreach: {st}: {e or type(e).__name__}: left out (the Kingdom Key's reach)")
    return out


def _n(x):
    return str(int(x))


def write_lua(tbl, path):
    lines = ["-- GENERATED by builder/gmod/kbreach.py from the user's KH2 extract: KH2-derived, never commit.",
             "-- set -> group -> {d, r}: attack spheres on the grip bone, d cm along the blade (0 = grip, negative toward",
             "-- the tip), r radius cm. DATA obj/W_EX010[_<SET>].mdlx BAR type 23, type-6 rows (EXE via Kairi src/runtime/sora_kbreach.h:6)",
             "return {"]
    for st in sorted(tbl):
        g = tbl[st]
        parts = ",".join(f"[{k}]={{" + ",".join("{" + _n(d) + "," + _n(r) + "}" for d, r in g[k]) + "}"
                         for k in sorted(g) if g[k])
        lines.append(f'["{st}"]={{{parts}}},')
    lines.append("}")
    with open(path, "w", encoding="ascii", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
