"""Motion windows of a form's BODY mset that the bake's motion file (SKRM bits) does not keep (GMODHearts limit task 4).

Read from the KH2 extract the bake left in <bake>.work/kh2 (obj/<MSET>.mset through builder/sorabuild/sounds/mine/kh2bin.py);
nothing of it is written anywhere but into the form's gen/<form>_combat.lua (gitignored). Per slot:
  nohit = {{a, b}, ...}        range 27 NO_HIT (every run)
  fu1 / fu2 = {a, b}           range 16 / 17: the first / second follow-up window (Limit: the next Rave or Raid / the finish)
  noland = {{a, b}, ...}       range 49: a touchdown leaves the motion running; move = {a, b} range 41: the stick moves him
  react = {{a, b, cmd}, ...}   range 20: the reaction command offered in it (a 03system cmd id)
  lcmd = cmd                   range 26: the Limit command this motion belongs to
  t7 = {{gfr, p1}, ...}        frame trigger 7, t9 = {gfr, ...} frame trigger 9 (the `limi` script makes its projectiles on them)
GFR as the mset has them. A window holds for a <= gfr < b (EXE); an end of -1 = to the motion's end, written as
frames - 1, which the Lua reads as "to the end" (core/combo.lua in_range), as the bake writes its own windows.
"""
import os
import sys

MINE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sorabuild", "sounds", "mine"))
R_FOLLOW1, R_FOLLOW2, R_REACT, R_CMD, R_NO_HIT, R_MOVE, R_KEEP = 16, 17, 20, 26, 27, 41, 49
F_SHOT, F_THROW = 7, 9


def _kh2bin():
    if MINE not in sys.path:
        sys.path.insert(0, MINE)
    import kh2bin
    return kh2bin


def fields(ranges, frames, length):
    """kh2bin.triggers() lists + the motion's GFR count -> the fields above (only those the motion has)"""
    end = lambda b: length - 1 if b < 0 else b   # noqa: E731
    out = {}
    for ty, a, b, p in ranges:
        if ty == R_NO_HIT:
            out.setdefault("nohit", []).append((a, end(b)))
        elif ty == R_KEEP:
            out.setdefault("noland", []).append((a, end(b)))
        elif ty == R_MOVE:
            out.setdefault("move", (a, end(b)))
        elif ty == R_FOLLOW1:
            out.setdefault("fu1", (a, end(b)))
        elif ty == R_FOLLOW2:
            out.setdefault("fu2", (a, end(b)))
        elif ty == R_REACT and p:
            out.setdefault("react", []).append((a, end(b), p[0]))
        elif ty == R_CMD and p:
            out.setdefault("lcmd", p[0])
    for ty, f, p in frames:
        if ty == F_SHOT:
            out.setdefault("t7", []).append((f, p[0] if p else 0))
        elif ty == F_THROW:
            out.setdefault("t9", []).append(f)
    return out


def parse(data):
    """the bytes of a .mset -> {slot: fields}"""
    kb = _kh2bin()
    out = {}
    for slot, _nm, mo, tr in kb.mset(data):
        if mo is None or tr is None:
            continue
        r, f = kb.triggers(tr)
        out[slot] = fields(r, f, kb.motion_info(mo)[0])
    return out


def read(bake, mset):
    """{slot: fields} of obj/<mset>.mset in <bake>.work/kh2, {} when the extract or the file is not there"""
    root = os.path.normpath(bake).rstrip("\\/") + ".work"
    root = os.path.join(root, "kh2")
    rel = f"obj/{mset}.mset"
    if not os.path.isdir(root):
        return {}
    k = _kh2bin().Kh2(root)
    if k.find(rel) is None:
        return {}
    return parse(k.read(rel))


def merge(motion, slots, raw):
    """adds raw's fields to motion[name] (gen combat `motion` table) by the name's slot -> how many motions got some"""
    n = 0
    for name, m in motion.items():
        e = raw.get(slots.get(name))
        if e:
            m.update(e)
            n += 1
    return n


def body_shapes(bake, model):
    """{group: (r, h, up)} of obj/<model>.mdlx: the attack rows (type 6) that hang on the body's root (bone 0x4000, no side offset), one
    per group: shape 0 = an upright ellipsoid (EXE), up = its centre over the root; KH cm. Groups 0..7 are
    the Keyblade's own (W_EX010.mdlx) and left out. {} without the extract"""
    from . import kbreach
    root = os.path.join(os.path.normpath(bake).rstrip("\\/") + ".work", "kh2")
    p = _kh2bin().Kh2(root).find(f"obj/{model}.mdlx") if os.path.isdir(root) else None
    out, seen = {}, {}
    for g, ty, sh, bone, x, y, z, ph, r, h in kbreach.col_rows(p) if p else ():
        if ty != kbreach.ATTACK_TYPE or g < 8:
            continue
        seen[g] = seen.get(g, 0) + 1
        if sh == 0 and bone == 0x4000 and not x and not z:
            out[g] = (r, h, y + ph)
    return {g: v for g, v in out.items() if seen[g] == 1}
