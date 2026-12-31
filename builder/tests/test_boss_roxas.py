"""Roxas the boss, plan 3 Task 1: builder step boss_roxas (builder/boss/roxas.py, builder/boss/bdxscan.py) and his gen table
(builder/gmod/bossdata.py -> gen/boss_roxas.lua).

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_boss_roxas.py
The unit tests use made-up BARs, scripts and tables (no KH2 data). The real checks run only with GMODSORA_BAKE = a
Build-KH2 output that has out/boss/roxas (e.g. build\\kh2-roxas-pc / -ps2); GMODSORA_BAKE_PS2 = a second one (the
PS2 disc's) adds the comparison of his two effect tables (plan 5 Task 1). Their numbers are DATA
(research 2026-12-20 section 2: AI 84,180 bytes PC = PS2, enmp 213 HP 1300, 242 HP 1750, set 2 = B_EX390_2.mset).
"""
import json
import os
import re
import struct
import sys
import tempfile
import unittest
from unittest import mock

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
REPO = os.path.normpath(os.path.join(BUILDER, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, os.path.join(BUILDER, "sorabuild"))
sys.path.insert(0, HERE)
import test_gmod_ppp as made  # noqa: E402
from boss import bdxscan, evcam, paxlife, roster, roxas  # noqa: E402
from gmod import bossdata, combatdata, fxdata  # noqa: E402

BAKE = os.environ.get("GMODSORA_BAKE") or ""
BOSS = os.path.join(BAKE, "out", "boss", "roxas")
BAKE_PS2 = os.environ.get("GMODSORA_BAKE_PS2") or ""
HAVE_BAKE = bool(BAKE) and os.path.isfile(os.path.join(BOSS, "roxas.json"))


# ---------------------------------------------------------------- made-up files
def bar(entries):
    """BAR\\x01: u32 count, 16-byte rows (u16 type, u16 dup, 4-byte name, u32 offset, u32 size) from +0x10"""
    head = 16 + 16 * len(entries)
    out, rows, off = bytearray(), [], head
    for t, name, data in entries:
        rows.append(struct.pack("<HH4sII", t, 0, name.encode("latin-1")[:4].ljust(4, b"\0"), off if data else 0, len(data)))
        out += data
        off += len(data)
    return b"BAR\x01" + struct.pack("<I", len(entries)) + bytes(8) + b"".join(rows) + bytes(out)


def motion(fe, fr, fps=30.0, fs=0.0):
    """an interpolated motion (BAR type 9) with only what kh2bin.motion_info reads"""
    m = bytearray(0x140)
    struct.pack_into("<hhi", m, 0xa0, 1, 1, int(round((fe - fs) * 60 / fps)))
    struct.pack_into("<4f", m, 0xa0 + 0x80, fs, fe, fps, fr)
    return bytes(m)


def trig(ranges=(), frames=()):
    """motion triggers (BAR type 16): u8 nr, u8 nf, u16 frame list offset; ranges i16 a, i16 b, u8 type, u8 n, i16 p[n];
    frames i16 f, u8 type, u8 n, i16 p[n]"""
    r = b"".join(struct.pack("<hhBB", a, b, t, len(p)) + struct.pack("<%dh" % len(p), *p) for t, a, b, p in ranges)
    f = b"".join(struct.pack("<hBB", g, t, len(p)) + struct.pack("<%dh" % len(p), *p) for t, g, p in frames)
    return struct.pack("<BBH", len(ranges), len(frames), 4 + len(r)) + r + f


def anb(fe, fr, ranges=(), frames=()):
    return bar([(9, "mo", motion(fe, fr)), (16, "tr", trig(ranges, frames))])


def mset(slots, n=None, nested=None):
    """a BAR of n entries: slots {index: anb bytes}, nested {index: BAR bytes} (type 20)"""
    n = n or max(list(slots) + list(nested or {})) + 1
    ents = []
    for i in range(n):
        if i in (nested or {}):
            ents.append((20, "B_EX", nested[i]))
        elif i in slots:
            ents.append((17, "%02dA" % (i % 100), slots[i]))
        else:
            ents.append((17, "DUMM", b""))
    return bar(ents)


# a tiny script, assembled: encodings PUBLIC (OpenKh Bdxio), as bdxscan.DESCS
def w(*v):
    return struct.pack("<%dH" % len(v), *[x & 0xFFFF for x in v])


def push(v):
    return w(0x0000) + struct.pack("<i", v)


def pushs(v):
    return w(0x0010) + struct.pack("<f", v)


def sysc(s, i):
    return w(0x000A | (s << 6), i)


POP_SP = lambda n: w(0x0001, n)          # noqa: E731
PUSH_D_SP = lambda n: w(0x0030, n)       # noqa: E731
BEQZ = lambda rel: w(0x0047, rel)        # noqa: E731
RET, DUP, SUB = w(0x0089), w(0x0149), w(0x0046)


class Asm:
    """code words from entry 0; labels = entries"""

    def __init__(self):
        self.code = b""

    def at(self):
        return len(self.code) // 2

    def add(self, *parts):
        for p in parts:
            self.code += p
        return self


def script(asm, triggers):
    head = b"test".ljust(16, b"\0") + struct.pack("<3i", 256, 128, 64)
    t = b"".join(struct.pack("<ii", k, v) for k, v in sorted(triggers.items())) + struct.pack("<ii", 0, 0)
    # code entry E sits at file byte 16 + 2E: the header (28 bytes + triggers) is entry 0.. too, so code starts after it
    pad = head + t
    if len(pad) % 2:
        pad += b"\0"
    base = (len(pad) - 16) // 2
    return pad, base


def build_script():
    """trigger 1: motion_hook(h, 161), motion_start(h, 201), motion_change(h, slot via frame slot 8 = 5), motion_push(h, dup'ed 7),
    motion_start(h, computed), act_table_add with entry F, push of entry G (a helper's argument); F: attack_new(o, 1839),
    obj_play_se(o, 393084); G: obj_effect_start_bind(o, 21, ...); trigger 11: switch on 672 / 675"""
    calls = bdxscan.read_calls()
    ms, mc, mp = (bdxscan.by_name(calls, n) for n in ("trap_sysobj_motion_start", "trap_sysobj_motion_change",
                                                     "trap_sysobj_motion_push"))
    add, atk, se, fx = (bdxscan.by_name(calls, n) for n in ("trap_act_table_add", "trap_attack_new", "trap_obj_play_se",
                                                           "trap_obj_effect_start_bind"))
    hook = bdxscan.by_name(calls, "trap_obj_motion_hook")
    # header first, with placeholder trigger entries, to learn where code starts
    pad, base = script(None, {1: 0, 11: 0})
    a = Asm()
    a.code = b"\0" * 0   # code words are counted from base
    main = base + a.at()
    a.add(PUSH_D_SP(0), push(161), sysc(*hook))                               # motion_hook(obj, 161)
    a.add(PUSH_D_SP(0), push(201), pushs(0.0), sysc(*ms))                    # literal
    a.add(push(5), POP_SP(8), PUSH_D_SP(0), PUSH_D_SP(8), pushs(8.0), sysc(*mc))   # through frame slot 8
    a.add(PUSH_D_SP(0), push(7), DUP, POP_SP(12), pushs(0.0), sysc(*mp))      # dup of a literal
    a.add(PUSH_D_SP(0), PUSH_D_SP(4), pushs(0.0), sysc(*ms))                  # computed (an argument): None
    fix = len(a.code)
    a.add(push(0), push(0), push(0), push(0), push(0), push(0), push(0), push(0), push(0), push(0), push(0), push(0),
          sysc(*add))                                                         # act_table_add: argument 4 = F (patched)
    fixg = len(a.code)
    a.add(push(0), POP_SP(16), RET)                                           # G handed on as a plain value
    f = base + a.at()
    a.add(POP_SP(0), PUSH_D_SP(0), push(1839), push(-1), push(0), sysc(*atk), POP_SP(4),
          PUSH_D_SP(0), push(393084), sysc(*se), RET)
    g = base + a.at()
    a.add(POP_SP(0), PUSH_D_SP(0), push(21), push(0), push(0), sysc(*fx), POP_SP(4), RET)
    r = base + a.at()
    # trigger 11: dup; push 672; sub; beqz +k; dup; push 675; sub; beqz +k; ret
    a.add(DUP, push(672), SUB, BEQZ(0), DUP, push(675), SUB, BEQZ(0), RET)
    code = bytearray(a.code)
    struct.pack_into("<i", code, fix + 3 * 6 + 2, f)       # the 4th push of act_table_add's 12 = argument index 3
    struct.pack_into("<i", code, fixg + 2, g)
    pad, base2 = script(None, {1: main, 11: r})
    assert base2 == base
    return pad + bytes(code), {"main": main, "F": f, "G": g, "R": r}


class Scan(unittest.TestCase):
    def setUp(self):
        self.calls = bdxscan.read_calls()
        self.bdx, self.at = build_script()
        self.prog = bdxscan.load(self.bdx)
        self.code = bdxscan.reach(self.prog, self.calls)

    def lits(self, name, idx=1):
        s, i = bdxscan.by_name(self.calls, name)
        return [v for _, v in bdxscan.call_args(self.prog, self.code, self.calls, s, i, idx)]

    def test_entries_from_act_table_and_handed_on(self):
        self.assertIn(self.at["F"], self.code.entries)
        self.assertIn(self.at["G"], self.code.entries)
        self.assertEqual(self.code.overlaps, [])

    def test_motion_slots(self):
        self.assertEqual(self.lits("trap_sysobj_motion_start"), [201, None])
        self.assertEqual(self.lits("trap_sysobj_motion_change"), [5])
        self.assertEqual(self.lits("trap_sysobj_motion_push"), [7])

    def test_attack_se_effect_literals(self):
        self.assertEqual(self.lits("trap_attack_new"), [1839])
        self.assertEqual(self.lits("trap_obj_play_se"), [393084])
        self.assertEqual(self.lits("trap_obj_effect_start_bind"), [21])

    def test_reaction_switch(self):
        self.assertEqual(bdxscan.switch_values(self.prog, self.code, self.at["R"]), [672, 675])

    def test_descs_match_bdxvm(self):
        """bdxscan.DESCS = core/bdxvm.lua DESCS (code, mask, name, size), in order"""
        with open(os.path.join(REPO, "addon", "kh2sora", "lua", "kh2sora", "core", "bdxvm.lua"), encoding="utf-8") as f:
            src = f.read()
        lua = [(int(c, 16), int(m, 16), n, int(s)) for c, m, n, s in
               re.findall(r'\{ (0x[0-9A-F]{4}), (0x[0-9A-F]{4}), "([\w.]+)", (\d)', src)]
        self.assertEqual(lua, [d[:4] for d in bdxscan.DESCS])


def jal32(e, size, target):
    """`jal32 size, target` placed at code entry e (target = e + 3 + rel)"""
    return w(0x000B | (size << 6)) + struct.pack("<i", target - (e + 3))


def build_helper_script():
    """final fix wave item 7: the attack row passed through a helper, as B_EX390's L13433 (made up): main calls
    H(rec, obj, 1918, -1, 0) and H(rec, obj, <a computed id>, -1, 0); H pops its five arguments (pop.sp 4 / 8 / 12 / 16 / 0)
    and calls attack_new(sp16, sp12, sp8, sp4); a second helper K(rec, obj, 1851) forwards its argument to H"""
    calls = bdxscan.read_calls()
    atk = bdxscan.by_name(calls, "trap_attack_new")
    pad, base = script(None, {1: 0})
    a = Asm()
    main = base
    calls_at = []   # (byte offset of the jal32, entry of the jal32, which helper)
    def call(which):
        calls_at.append((len(a.code), base + a.at(), which))
        a.add(w(0x000B, 0, 0))                                                # placeholder jal32 (3 words)
    a.add(PUSH_D_SP(0), PUSH_D_SP(4), push(1918), push(-1), push(0)); call("H")
    a.add(PUSH_D_SP(0), PUSH_D_SP(4), PUSH_D_SP(8), push(-1), push(0)); call("H")   # a variable id: not a literal
    a.add(PUSH_D_SP(0), PUSH_D_SP(4), push(1851)); call("K")
    a.add(RET)
    h = base + a.at()
    a.add(POP_SP(4), POP_SP(8), POP_SP(12), POP_SP(16), POP_SP(0),
          PUSH_D_SP(16), PUSH_D_SP(12), PUSH_D_SP(8), PUSH_D_SP(4), sysc(*atk), w(0x0081, 0), RET)
    k = base + a.at()
    a.add(POP_SP(8), POP_SP(4), POP_SP(0), PUSH_D_SP(0), PUSH_D_SP(4), PUSH_D_SP(8), push(-1), push(0))
    call("H")
    a.add(RET)
    code = bytearray(a.code)
    for off, e, which in calls_at:
        code[off:off + 6] = jal32(e, 20, h if which == "H" else k)
    return pad + bytes(code), {"main": main, "H": h, "K": k}


class HelperScan(unittest.TestCase):
    """final fix wave item 7: atkp 1918 reached attack_new only through the helper L13433, so the gen had no row"""
    def setUp(self):
        self.calls = bdxscan.read_calls()
        self.bdx, self.at = build_helper_script()
        self.prog = bdxscan.load(self.bdx)
        self.code = bdxscan.reach(self.prog, self.calls)

    def test_plain_scan_sees_no_literal(self):
        s, i = bdxscan.by_name(self.calls, "trap_attack_new")
        self.assertEqual([v for _, v in bdxscan.call_args(self.prog, self.code, self.calls, s, i, 1)], [None])

    def test_deep_scan_follows_the_helper_argument(self):
        s, i = bdxscan.by_name(self.calls, "trap_attack_new")
        r = bdxscan.call_args_deep(self.prog, self.code, self.calls, s, i, 1)
        self.assertEqual(sorted({v for _, v in r if v is not None}), [1851, 1918])
        self.assertEqual(sum(1 for _, v in r if v is None), 1, "the computed id stays unknown")
        self.assertEqual(self.code.overlaps, [])

    def test_script_scan_lists_helper_ids(self):
        self.assertEqual(roxas.script_scan(self.bdx, self.calls)["atkp"], [1851, 1918])


# ---------------------------------------------------------------- roxas.build on made-up files
# his model's collision rows (BAR type 23; kbreach.col_rows: 0x40 head with the count, 20-byte rows (group, -, -, type,
# shape, bone, x, y, z, ph, r, h)). Made up: row 0 a body row (type 0), rows 1-2 part 4's attack (type 6): a ball on bone 2,
# an upright ellipsoid at his feet (bone 0x4000)
HURT_ROW = (0, 2, 3, 2, 18, 0, 0, 0, 25, 0, 1)   # where he is hit (type 2): a ball on bone 2; last = its argument (+2)
AIM_ROW = (0, 3, 0, 1, -12, 0, 0, 0, 35, 60, 0)   # where he is aimed at (type 3)
COLS = [(0, 0, 3, 16384, 0, 0, 0, 115, 90, 90), AIM_ROW, HURT_ROW, (4, 6, 3, 2, -10, 0, 0, 0, 50, 50), (4, 6, 0, 16384, 0, 0, 20, 100, 300, 40)]


REACT = (14, 5, 3, 16384, 0, 0, 0, 115, 300, 300, 675)   # plan 3 Task 5: a reaction row (type 5), its command at +2


def col_entry(rows, on=1):   # on = the groups on by default, a bit each
    out = struct.pack("<iI", len(rows), on) + bytes(0x38)
    for row in rows:
        g, ty, sh, bone, x, y, z, ph, r, h = row[:10]
        out += struct.pack("<BBhBBhhhhhhh", g, 0, row[10] if len(row) > 10 else 0, ty, sh, bone, x, y, z, ph, r, h)
    return out


def write_pose(path, slots, nb=3):
    """a SKRP pose file: slots {slot: [[bone translation per bone] per frame]} (identity rotations)"""
    from gmod import skrp
    dirs, body, o = b"", b"", 16 + 8 * len(slots)
    for s, frames in sorted(slots.items()):
        dirs += struct.pack("<HHI", s, len(frames), o + len(body))
        for ts in frames:
            for b in range(nb):
                body += struct.pack("<12f", 1, 0, 0, 0, 1, 0, 0, 0, 1, *ts[b])
    with open(path, "wb") as f:
        f.write(struct.pack("<4I", skrp.MAGIC, 1, len(slots), nb) + dirs + body)


# plan 5 Task 1: a made-up effect file. element id -> (DPX row / effect number, PAX fields); effects: 0 a loop of 0x8000 whose
# only program runs 7 steps on, 1 a non-loop of 0x3C000, 2 a loop with a command ppp.py does not know, 3 a non-loop with one,
# 4 a loop of 8.5 steps whose program runs 700 steps (1400 GFR, past paxlife.MOST)
def fake_pax():
    odd = made.sprite()
    odd["commands"].append((7, [made.only(0)], (0, 0)))
    fx = [made.effect(0x8000, [made.sprite(end=7 * made.STEP, loop=2 * made.STEP, pre=0)], loops=1),
          made.effect(0x3C000, [made.sprite()]), made.effect(0x5000, [odd], loops=1), made.effect(0x5000, [odd]),
          made.effect(0x8800, [made.sprite(end=700 * made.STEP)], loops=1)]
    ids = [21, 53, 7, 8, 9]
    raw = bytearray(made.pax(made.dpd(fx, shapes=[made.shape(0, [(10, -1, (128, 128, 128, 128), 0x48)])]),
                             rows=[(i, i) for i in range(5)], elements=list(enumerate(ids)))[0x20:])   # 0x20: its BAR head
    for i, (fade, bone, flags, wait, se, off, rot, sc) in enumerate([
            (0, 96, 0x10AA1, 0.0, 0xFFFFFFFF, (1, 2, 3), (0.5, 0, 0), (1, 2, 1)),
            (200, 0x4000, 0x202, 0.0, 393060, (0, 0, 918), (0, 0, 0), (1, 1, 1)),
            (5, 0, 0, 0.5, 393033, (0, 0, 0), (0, 0, 0), (1, 1, 1)), (0, 0, 0, 1.25, 0xFFFFFFFF, (0, 0, 0), (0, 0, 0), (1, 1, 1)),
            (0, 0, 1, 0.9, 0xFFFFFFFF, (0, 0, 0), (0, 0, 0), (1, 1, 1))]):
        at = 0x10 + 0x50 * i
        struct.pack_into("<BH", raw, at + 5, fade, bone)
        struct.pack_into("<IfI9f", raw, at + 0x10, flags, wait, se, *off, *rot, *sc)
    return bytes(raw)


class PaxLife(unittest.TestCase):
    """plan 5 Task 1: builder/boss/paxlife.py on the made-up effect file"""

    def setUp(self):
        self.aus = bar([(18, "b_ex", fake_pax())])
        self.rows = paxlife.elements(self.aus)

    def test_row_fields(self):
        self.assertEqual(sorted(self.rows), [7, 8, 9, 21, 53])
        a, b = self.rows[21], self.rows[53]
        self.assertEqual((a["total"], a["loop"], a["bound"], a["bone"], a["flags"]), (16, True, True, 96, 0x10AA1))
        self.assertEqual((a["off"], a["rot"], a["scale"]), ([1, 2, 3], [0.5, 0, 0], [1, 2, 1]))
        self.assertEqual((b["total"], b["loop"], b["bound"], b["bone"], b["off"]), (120, False, False, 0x4000, [0, 0, 918]))

    def test_delay_and_se(self):
        self.assertEqual([self.rows[i]["delay"] for i in (21, 53, 7)], [1, 0, 1], "bound: + the 0.1 pad; whole empty GFR")
        self.assertEqual([self.rows[i]["delay"] for i in (8, 9)], [2, 1], "1.25: a second GFR begins; 0.9 + 0.1 in f32 = 1")
        self.assertEqual([len(f) for f in made.ppp.play(self.aus, 21)[:3]], [0, 1, 1], "as ppp.Player holds it back")
        self.assertEqual([self.rows[i]["se"] for i in (21, 53, 7)], [-1, 393060, 393033])

    def test_fade(self):
        self.assertEqual([self.rows[i]["fade"] for i in (21, 53, 7)], [0, 200, 5], "PAX row u8 +5, GFR")

    def test_tail_is_the_frames_after_loop_end(self):
        # its particle goes round over the first 2 steps of its 7 (4 GFR a round); let go it runs on to step 7: 7 steps = 14 GFR
        # when let go at the start of a round, 1 GFR less for each GFR into it. It is bound: it starts 1 GFR late (its row's delay),
        # so GFR 60 of the element is GFR 59 of its particle, 3 into a round
        a = self.rows[21]
        self.assertEqual((a["tail"], a["tail_src"]), (11, "ppp"))
        self.assertEqual(paxlife.ppp_tails(self.aus), {21: 11, 53: None, 7: None, 8: None, 9: None})
        self.assertEqual([paxlife.ppp_tails(self.aus, at=n)[21] for n in (61, 62, 63, 64)], [14, 13, 12, 11], "counted from the loop_end at `at`")

    def test_a_loop_let_go_later(self):
        """late = {element id: GFR}: these are let go there, the others at 60"""
        got = paxlife.elements(self.aus, late={21: 62})
        self.assertEqual((got[21]["tail"], got[7]), (paxlife.ppp_tails(self.aus, at=62)[21], self.rows[7]))

    def test_what_the_player_cannot_play_is_marked(self):
        self.assertEqual({i: r["ps2_missing"] for i, r in self.rows.items()}, {21: False, 53: False, 9: False, 7: True, 8: True})
        self.assertEqual([(self.rows[i]["tail"], self.rows[i]["tail_src"]) for i in (7, 8, 53)], [(None, None)] * 3)

    def test_part_of_a_step_and_a_very_long_loop(self):
        r = self.rows[9]
        self.assertEqual(r["total"], 18, "8.5 steps: over on the 9th")
        self.assertEqual((r["tail"], r["tail_src"], r["ps2_missing"]), (None, None, False), "still alive after MOST: no number")

    def test_merge_tails(self):
        ppp_tail = self.rows[21]["tail"]
        got = paxlife.merge_tails(self.rows, {7: 44, 53: 9, 21: None})
        self.assertEqual((got[7]["tail"], got[7]["tail_src"], got[7]["ps2_missing"]), (44, "rec", True))
        self.assertEqual((got[21]["tail"], got[21]["tail_src"]), (ppp_tail, "ppp"), "no recorded number: the played one stays")
        self.assertEqual((got[53]["tail"], got[53]["tail_src"]), (None, None), "not a loop: no tail")
        self.assertIsNone(self.rows[7]["tail"], "the rows given stay as they were")
        got = paxlife.merge_tails(self.rows, {21: ppp_tail + 3})
        self.assertEqual((got[21]["tail"], got[21]["tail_src"]), (ppp_tail + 3, "rec"), "the recording wins")


def fake_event(show=True, name="re_x", early=0, tags=(), more=b""):
    """a camera event file as KH2's: name, last frame 50, one camera with 8 channels (look z has a cut), shown 0..50, a fade, the ease.
    early: every key that many ticks sooner (below 0 too); tags = [(frame, whom the camera follows from there on)]; more = records before the end"""
    ch = [[(0, 2, 100.0, 0.0, 5.0), (512, 2, 110.0, -5.0, 0.0)], [(0, 1, 50.0, 0.0, 0.0)], [(0, 1, 0.0, 0.0, 0.0), (1024, 1, -9.0, 0, 0)],
          [(0, 1, 1.0, 0.0, 0.0)], [(0, 1, 2.0, 0.0, 0.0)], [(0, 0, 3.0, 0.0, 0.0), (300, 2, 4.0, 0.0, 0.0)], [(0, 2, 21.0, 0.0, 0.0)],
          [(0, 2, 41.5, 0.0, 0.0)]]
    head, keys, n = b"", b"", 0
    for c in ch:
        head += struct.pack("<HH", n, len(c))
        n += len(c)
        keys += b"".join(struct.pack("<I3f", (t - early) & 0x1FFFFFFF | m << 29, v, a, b) for t, m, v, a, b in c)

    def rec(kind, b):
        return struct.pack("<HH", 4 + len(b), kind) + b
    cam = rec(0x13, struct.pack("<H", 7) + head + b"\0\0" + keys)
    return (rec(0, b"\0" * 4 + b"\2\2" + name.encode() + b"\0") + rec(0x0F, b"") + rec(8, struct.pack("<HH", 50, 18)) + cam
            + (rec(6, struct.pack("<4h", 7, 0, 50, 0)) if show else b"") + rec(0x12, struct.pack("<3h", 1, 4, 5))
            + b"".join(rec(0x51, struct.pack("<4h", f, 2623, w, 0)) for f, w in tags) + rec(0x31, struct.pack("<2h", 1, 0)) + more + b"\0\0")


# only a start scene has these: from frame 41 on the picture goes over to the player's own camera (0x31 with 1); from 40 on the trail (0x3C)
START_MORE = struct.pack("<HH2h", 8, 0x31, 41, 1) + struct.pack("<HH3h", 10, 0x3C, 40, 0, 0)


def fake_kh2(root, bdx, set2_differs=False):
    obj5 = os.path.join(root, "kh2_fifth", "original", "obj")
    obj6 = os.path.join(root, "kh2_sixth", "original", "obj")
    first = os.path.join(root, "kh2_first", "original")
    for d in (obj5, obj6, first):
        os.makedirs(d, exist_ok=True)

    def put(d, n, b):
        with open(os.path.join(d, n), "wb") as f:
            f.write(b)
    put(obj5, "B_EX390.mdlx", bar([(4, "mdl", b"x" * 32), (3, "ai", bdx), (23, "col", col_entry(COLS + [REACT]))]))
    s1 = {0: anb(106, 0, frames=[(13, 3, [4])]), 4: anb(19, 7, ranges=[(10, 5, 9, [1822, 4])], frames=[(8, 2, [393, 17])]),
          5: anb(18, 18, frames=[(1, 0, [53])]), 201: anb(133, 133, ranges=[(33, 10, 20, [1927, 4, 0]), (20, 30, 40, [675])]),
          7: anb(4, 3)}
    s2 = {0: anb(39, 9), 4: s1[4], 212: anb(18, 18)}
    # plan 3 Task 5: a capture entry (another object's motion: one anb, the others empty), as his 252..256
    ar = bar([(17, "0000", b""), (17, "0010", anb(30, 30, ranges=[(19, 4, 12, []), (26, 0, 20, [672])], frames=[(9, 6, [])])),
              (17, "0011", anb(30, 30))])
    put(obj5, "B_EX390.mset", mset(s1, n=257, nested={161: mset(s2, n=213), 253: ar}))
    put(obj5, "B_EX390_2.mset", mset({**s2, **({212: anb(17, 17)} if set2_differs else {})}, n=213))
    put(obj5, "B_EX390.a.us", bar([(18, "b_ex", fake_pax()), (31, "se39", struct.pack("<8xH6x", 393)),
                                   (22, "10", fake_event()), (22, "xx", fake_event(show=False))]))
    for k in ("LIGHT", "DARK"):
        put(obj6, "W_EX010_ROXAS_%s.mset" % k, mset({0: anb(150, 150, frames=[(1, 4, [16])])}))
    enmp = struct.pack("<ii", 2, 3)
    for rid, lv, hp in ((1, 5, 10), (213, 0, 1300), (242, 99, 1750)):
        enmp += struct.pack("<46H", rid, lv, hp, *([0] * 31), 154, 39, 100, 50, 50, 50, 50, 100, 100, 0, 0, 0)
    lvpm = b"".join(struct.pack("<6H", 20 + L, L, L, 0, 0, 0) for L in range(99))
    # plan 4 Task 1: made-up reaction-pattern rows (version 2, count, rows of 0x20 B: bit, map[31] by kind, 255 = keep)
    patn = struct.pack("<ii", 2, 2) + bytes([3] + [255] * 3 + [0, 0] + [255] * 26) + bytes([1] + [255] * 3 + [0] * 3 + [255] * 25)
    put(first, "00battle.bin", bar([(2, "atkp", b"\0" * 8), (2, "lvpm", lvpm), (2, "enmp", enmp), (2, "patn", patn),
                                   (22, "0a", fake_event(name="re_gameover-0a")),
                                   (22, "0a", fake_event(name="re_deadboss2-0a", early=600, tags=[(0, 1)]))]))
    msn = os.path.join(root, "kh2_fifth", "original", "msn", "us")
    os.makedirs(msn, exist_ok=True)
    put(msn, "EH21_MS101.bar", bar([(2, "EH21", b"x" * 48), (22, "13a", fake_event(name="re_13-13a", more=START_MORE)),
                                    (22, "0a", fake_event(name="re_deadboss-0a", tags=[(0, 1), (25, 2)]))]))


class Build(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        self.bdx, self.at = build_script()

    def tearDown(self):
        self.tmp.cleanup()

    def test_tables(self):
        fake_kh2(self.root, self.bdx)
        bdx, t = roxas.build(self.root, "kh2_fifth")
        self.assertEqual(bdx, self.bdx)
        self.assertEqual(t["ai"]["bytes"], len(self.bdx))
        # GFR = frames x 60 / fps; FrameReturn = loop start, = end: no loop (loop_top = len)
        self.assertEqual({s: (r["len"], r["loop_top"], r["set"]) for s, r in t["motions"].items()},
                         {0: (212, 0, 1), 4: (38, 14, 1), 5: (36, 36, 1), 7: (8, 6, 1), 201: (266, 266, 1)})
        self.assertEqual(t["nested"], {161: "B_EX", 253: "B_EX"})
        # plan 3 Task 5: the capture entry's one motion, its ranges / triggers; the reaction row with its command
        self.assertEqual(t["captures"], {253: {"len": 60, "loop_top": 60, "set": 0, "name": "0010", "variants": 2,
                                               "rg": [[19, 4, 12, []], [26, 0, 20, [672]]], "ft": [[9, 6, []]]}})
        self.assertEqual(t["reactions"], [[14, 675, 3, 16384, 0, 0, 0, 115, 300, 300]])
        s2 = t["motion_sets"][161]
        self.assertEqual({s: (r["len"], r["loop_top"], r["set"], bool(r.get("same"))) for s, r in s2.items()},
                         {0: (78, 18, 2, False), 4: (38, 14, 2, True), 212: (36, 36, 2, False)})
        self.assertEqual(t["motions"][201]["rg"], [[33, 10, 20, [1927, 4, 0]], [20, 30, 40, [675]]])
        self.assertEqual(t["script"]["motion_slots"], [5, 7, 201])
        self.assertEqual(t["script"]["missing"], [])
        self.assertEqual(t["sheets"]["story"]["hp"][0], 1300)
        self.assertEqual((t["sheets"]["data"]["id"], t["sheets"]["data"]["level"], t["sheets"]["data"]["w44"]), (242, 99, 154))
        self.assertEqual(len(t["lv"]), 99)
        self.assertEqual(t["lv"][48][:3], [68, 48, 48])
        self.assertEqual(t["atkp_ids"], [1822, 1839, 1927, 1937, 1938, 1959, 1963, 1964], "and what his Keyblades hit with when they fight for Sora")
        self.assertEqual(t["cmd_ids"], [672, 675])
        self.assertEqual(t["sounds"]["se"], [393017, 393084])
        self.assertEqual((t["sounds"]["banks"], t["sounds"]["seb"], t["sounds"]["voice"]), ([393], 393, {"bank": "n_roxas", "cues": [4]}))
        self.assertEqual((t["fx"]["ids"], t["fx"]["kb"]), ([21, 53], {"light": [16], "dark": [16]}))
        self.assertEqual({i: r["total"] for i, r in t["fx"]["el"].items()}, {7: 10, 8: 10, 9: 18, 21: 16, 53: 120}, "plan 5 Task 1")
        self.assertEqual(t["cols"], [list(r) for r in COLS if r[1] == 6], "fix round 1: his attack rows (type 6), file order")
        self.assertEqual(t["hurt"], [list(HURT_ROW)], "where he is hit (type 2)")
        self.assertEqual(t["aim"], [list(AIM_ROW)], "where he is aimed at (type 3)")
        # plan 4 Task 1: 00battle patn rows in file order (DATA) and his battle bits (EXE via EXE)
        self.assertEqual([r[0] for r in t["patn"]], [3, 1])
        self.assertEqual(t["patn"][0][1][:6], [255, 255, 255, 0, 0, 255])
        self.assertEqual(len(t["patn"][1][1]), 31)
        self.assertEqual(t["btl_bits"], 2)

    def test_ally(self):
        """his Keyblades as objects of their own (KH2: after The End they fight for Sora): their motions, effects and what a hit of theirs shows"""
        fake_kh2(self.root, self.bdx)
        obj = os.path.join(self.root, "kh2_sixth", "original", "obj")
        with open(os.path.join(obj, "W_EX010_ROXAS_LIGHT.a.us"), "wb") as f:
            f.write(bar([(18, "w_ex", fake_pax())]))
        with open(os.path.join(obj, "W_EX010_ROXAS_LIGHT.mdlx"), "wb") as f:
            f.write(bar([(4, "mdl", b"x" * 32), (3, "ai", self.bdx)]))
        _, t = roxas.build(self.root, "kh2_fifth")
        a = t["ally"]
        self.assertEqual({h: (r["model"], r["id"]) for h, r in a.items()}, {"light": ("W_EX010_ROXAS_LIGHT", 2386), "dark": ("W_EX010_ROXAS_DARK", 2387)})
        self.assertEqual((a["light"]["motions"][0]["len"], a["light"]["motions"][0]["ft"]), (300, [[1, 4, [16]]]))
        self.assertEqual(sorted(a["light"]["el"]), sorted(t["fx"]["el"]), "the same made-up effect file")
        self.assertEqual((bytes.fromhex(a["light"]["ai"]), a["dark"]["ai"]), (self.bdx, ""), "each has a script of its own (it moves and shows the blade)")
        self.assertEqual(a["dark"]["el"], {}, "no effect file of its own here: it still fights")

    def test_cameras(self):
        """bossodd work: his own camera motions (BAR type 0x16 of his .a.us) by name; an event without a camera is left out"""
        fake_kh2(self.root, self.bdx)
        c = roxas.build(self.root, "kh2_fifth")[1]["cams"]
        self.assertEqual(sorted(c), ["10"])
        c = c["10"]
        self.assertEqual((c["len"], c["ease"], c["fades"]), (100, True, [[2, 8, 5]]))
        (a, b, ch), = c["shots"]
        self.assertEqual((a, b), (0, 100))
        self.assertEqual(ch[0], [[0, 2, 100.0, 0.0, 5.0], [512, 2, 110.0, -5.0, 0.0]])
        self.assertEqual(ch[2][1], [1024, 1, -9.0, 0.0, 0.0])
        self.assertEqual([len(k) for k in ch], [2, 1, 2, 1, 1, 2, 1, 1])
        self.assertEqual((ch[5][0][1], ch[6][0][2], ch[7][0][2]), (0, 21.0, 41.5))

    def test_finish_cameras(self):
        """D-BOSS-70: the two events of a beaten boss, by the name inside them: his mission's re_deadboss, then 00battle.bin's
        re_deadboss2, whose keys begin before 0; whom the camera follows from which GFR (1 = the player, 2 = the boss)"""
        fake_kh2(self.root, self.bdx)
        a, b = roxas.build(self.root, "kh2_fifth")[1]["finish"]
        self.assertEqual((a["len"], a["on"]), (100, [[0, 1], [50, 2]]))
        self.assertEqual(a["shots"][0][2][0][1][0], 512)
        self.assertEqual(b["on"], [[0, 1]])
        ch = b["shots"][0][2]
        self.assertEqual([k[0] for k in ch[0]], [-600, -88], "29 bits with a sign (EXE: << 3 >> 3)")
        self.assertEqual([k[0] for k in ch[2]], [-600, 424])
        self.assertEqual(ch[0][1][1:3], [2, 110.0])

    def test_start_scene(self):
        """Data Axel plan Task 20: the camera event of the fight's start, his mission's re_13; without it, or with one that cannot be read,
        he has none, and no other event's row gets the start scene's two times"""
        fake_kh2(self.root, self.bdx)
        t = roxas.build(self.root, "kh2_fifth")[1]
        self.assertEqual((t["start"]["len"], t["start"]["fades"], t["start"]["home"], t["start"]["smear"]), (100, [[2, 8, 5]], 82, 80))
        self.assertEqual(len(t["start"]["shots"]), 1)
        for c in t["finish"] + [t["gameover"]] + list(t["cams"].values()):
            self.assertEqual(sorted(c), ["ease", "fades", "len", "on", "shots"])
        p = os.path.join(self.root, "kh2_fifth", "original", "msn", "us", "EH21_MS101.bar")
        for entries in ([(22, "13a", struct.pack("<HH", 400, 0) + b"re_13-13a")], [(22, "0a", fake_event(name="re_deadboss-0a"))], None):
            if entries is None:
                os.remove(p)
            else:
                with open(p, "wb") as f:
                    f.write(bar(entries))
            self.assertNotIn("start", roxas.build(self.root, "kh2_fifth")[1])

    def test_gameover_camera(self):
        """D-BOSS-80: Sora beaten: 00battle.bin's re_gameover (his mission EH21_MS101 has none of its own); a battle file without one
        costs only this camera"""
        fake_kh2(self.root, self.bdx)
        g = roxas.build(self.root, "kh2_fifth")[1]["gameover"]
        self.assertEqual((g["len"], len(g["shots"])), (100, 1))
        self.assertIsNone(roxas.gameover(bar([(22, "0a", fake_event(name="re_deadboss2-0a"))])))
        self.assertIsNone(roxas.gameover(bar([(22, "0a", struct.pack("<HH", 400, 0) + b"re_gameover-0a")])), "cannot be read")

    def test_finish_cameras_missing(self):
        """no mission file, or one that cannot be read: only they are left out"""
        fake_kh2(self.root, self.bdx)
        p = os.path.join(self.root, "kh2_fifth", "original", "msn", "us", "EH21_MS101.bar")
        with open(p, "wb") as f:
            f.write(bar([(22, "0a", struct.pack("<HH", 400, 0) + b"re_deadboss-0a")]))
        self.assertEqual(roxas.build(self.root, "kh2_fifth")[1]["finish"], [])
        os.remove(p)
        t = roxas.build(self.root, "kh2_fifth")[1]
        self.assertEqual((t["finish"], sorted(t["cams"])), ([], ["10"]))

    def test_camera_file_broken(self):
        with self.assertRaises(ValueError):
            evcam.parse(struct.pack("<HH", 400, 0x13) + b"\0" * 8)
        cut = struct.pack("<HH", 0x28, 0x13) + struct.pack("<H", 0) + struct.pack("<HH", 0, 9) * 8 + b"\0\0"
        with self.assertRaises(ValueError):
            evcam.parse(cut)

    def test_sound_rows(self):
        """plan 5 Task 7: what the clients play from his drawn motion: [GFR, kind, id] by motion name, sets 1 / 161 and the captures"""
        fake_kh2(self.root, self.bdx)
        s = roxas.build(self.root, "kh2_fifth")[1]["snd"]
        self.assertEqual(s["trig"], {"roxas_0": {"len": 212, "loop_top": 0, "rows": [[3, "voice", 4]]},
                                     "roxas_4": {"len": 38, "loop_top": 14, "rows": [[2, "se", 393017]]}},
                         "slot 4 of set 2 is set 1's motion: one row; set 2's own slot 0 has no trigger, so no roxas_0_161")
        self.assertEqual(s["bank"], 393)
        self.assertEqual(s["voice"], "n_roxas")
        self.assertEqual(s["kb"], {"light": None, "dark": None}, "no .a.us of theirs here")

    def test_sound_rows_kinds(self):
        """frame triggers 8 [bank, cue], 13 [cue], 2 [step kind], 14 [vtbl row] (DATA: Sora's halves have 2 and 14); others are no
        sound. A set-2 slot of its own gets the set in its name (as its sequence p212_161), a capture is roxas_cap<slot>"""
        def m(ft, same=False):
            r = {"len": 40, "loop_top": 40, "ft": ft}
            return dict(r, same=True) if same else r
        got = roxas.sound_triggers({1: m([[8, 14, [393, 17, 0, 1]], [1, 3, [5]], [8, 2, [393, 19]]]), 3: m([[13, 0, [7, 2]], [13, 4, [7]]]), 212: m([[13, 5, [1, 0]]])},
                                   {1: m([[8, 14, [393, 17]]], same=True), 212: m([[13, 12, [27, 0]]])},
                                   {253: m([[14, 120, [5]], [8, 1, [393, 81, 0, 0]], [2, 20, [10, 0]]])})
        self.assertEqual({k: r["rows"] for k, r in got.items()}, {
            "roxas_3": [[0, "voice", 7, 2], [4, "voice", 7]],   # the second value = the priority (EXE), 0 left out
            "roxas_1": [[2, "se", 393019], [14, "se", 393017]], "roxas_212": [[5, "voice", 1]], "roxas_212_161": [[12, "voice", 27]],
            "roxas_cap253": [[1, "se", 393081], [20, "step", 26], [120, "row", 5]]})

    def test_missing_slot_listed(self):
        fake_kh2(self.root, self.bdx)
        os.remove(os.path.join(self.root, "kh2_fifth", "original", "obj", "B_EX390.mset"))
        with open(os.path.join(self.root, "kh2_fifth", "original", "obj", "B_EX390.mset"), "wb") as f:
            f.write(mset({0: anb(10, 10), 7: anb(4, 3)}, n=257, nested={161: mset({0: anb(39, 9), 212: anb(18, 18)}, n=213)}))
        with open(os.path.join(self.root, "kh2_fifth", "original", "obj", "B_EX390_2.mset"), "wb") as f:
            f.write(mset({0: anb(39, 9), 212: anb(18, 18)}, n=213))
        _, t = roxas.build(self.root, "kh2_fifth")
        self.assertEqual(t["script"]["missing"], [5, 201])   # the script names them, neither set has them

    def test_set2_file_must_match_entry_161(self):
        fake_kh2(self.root, self.bdx, set2_differs=True)
        with self.assertRaisesRegex(roxas.BossError, "differ"):
            roxas.build(self.root, "kh2_fifth")

    def test_cli_failure_is_one_line(self):
        os.makedirs(os.path.join(self.root, "kh2_fifth"))
        import io
        from contextlib import redirect_stdout
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = roxas.main(["--kh2", self.root, "--json", os.path.join(self.root, "o.json"), "--bdx", os.path.join(self.root, "o.bdx")])
        self.assertEqual(rc, 1)
        self.assertRegex(buf.getvalue(), r"^boss roxas: KH2 file missing: obj/B_EX390\.mdlx")
        self.assertFalse(os.path.exists(os.path.join(self.root, "o.json")))


# ---------------------------------------------------------------- gen/boss_roxas.lua
def lua_string(src, key):
    """the bytes of `key="..."` in Lua text written by huddata.lua (escapes \\\\ \\" \\n \\ddd)"""
    m = re.search(r'\b' + key + r'="((?:[^"\\]|\\.)*)"', src, re.S)
    out, s, i = bytearray(), m.group(1), 0
    while i < len(s):
        c = s[i]
        if c != "\\":
            out.append(ord(c))
            i += 1
        elif s[i + 1].isdigit():
            out.append(int(s[i + 1:i + 4]))
            i += 4
        else:
            out.append({"n": 10}.get(s[i + 1], ord(s[i + 1])))
            i += 2
    return bytes(out)


def fake_bake(root, kh2, ally=False):
    bdx, t = roxas.build(kh2, "kh2_fifth")
    if not ally:
        t["ally"] = {}   # (no weapon of his own: no line about one)
    d = os.path.join(root, "out", "boss", "roxas")
    os.makedirs(d)
    with open(os.path.join(d, "ai.bdx"), "wb") as f:
        f.write(bdx)
    with open(os.path.join(d, "roxas.json"), "w", encoding="utf-8") as f:
        json.dump(t, f)
    p = os.path.join(root, "params")
    os.makedirs(p)
    cols = ["SubId", "Id", "Type", "CriticalAdjust", "Power", "Team", "Element", "EnemyReaction", "EffectOnHit",
            "KnockbackStrength1", "KnockbackStrength2", "Unknown", "Flags", "RefactSelf", "RefactOther", "ReflectedMotion",
            "ReflectHitBack", "ReflectAction", "ReflectHitSound", "ReflectRC", "ReflectRange", "ReflectAngle", "DamageEffect",
            "Switch", "Interval", "FloorCheck", "DriveDrain", "RevengeDamage", "AttackTrReaction", "ComboGroup",
            "RandomEffect", "Kind", "HpDrain"]

    def row(sub, i, power, react):
        r = dict.fromkeys(cols, 0)
        r.update(SubId=sub, Id=i, Power=power, EnemyReaction=react, KnockbackStrength1=75, RevengeDamage=10, RefactSelf=2, ComboGroup=51)
        return [r[c] for c in cols]
    with open(os.path.join(p, "atkp.json"), "w", encoding="utf-8") as f:
        json.dump({"cols": cols, "rows": [row(0, 1822, 100, 3), row(1, 1822, 25, 3), row(1, 1839, 50, 4)]}, f)
    ccols = ["Id", "Execute", "Argument", "SubMenu"]
    with open(os.path.join(p, "cmd.json"), "w", encoding="utf-8") as f:
        json.dump({"cols": ccols, "rows": [[104, 0, 104, -1], [672, 672, 672, -1], [675, 675, 675, -1]]}, f)
    return bdx


class Gen(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.kh2, self.bake, self.out = (os.path.join(self.tmp.name, n) for n in ("kh2", "bake", "addon"))
        bdx, _ = build_script()
        fake_kh2(self.kh2, bdx)

    def tearDown(self):
        self.tmp.cleanup()

    def read(self):
        with open(bossdata.gen_path(self.out, "roxas"), encoding="ascii") as f:
            return f.read()

    def test_gen_table(self):
        bdx = fake_bake(self.bake, self.kh2)
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append), "ok")
        src = self.read()
        self.assertEqual(lua_string(src, "ai"), bdx)
        t = bossdata.table(self.bake, "roxas")
        self.assertEqual(sorted(t["motions"]), [0, 4, 5, 7, 201])
        self.assertEqual(sorted(t["motion_sets"][161]), [0, 4, 212])
        self.assertIn("motion_sets={[161]={[0]={", src)
        self.assertEqual((t["atkp"][1822]["cgroup"], t["atkp"][1822]["subs"][1]["cgroup"]), (51, 51))   # his hit groups (M4)
        self.assertEqual((t["atkp"][1822]["power"], t["atkp"][1822]["revenge"], sorted(t["atkp"][1822]["subs"])), (100, 10, [0, 1]))
        self.assertEqual((t["atkp"][1839]["power"], t["atkp"][1839]["sub"]), (50, 1))   # no SubId 0: its first sub on top
        self.assertEqual(t["atkp_missing"], [1927, 1937, 1938, 1959, 1963, 1964])
        self.assertEqual(t["cmd"][672], {"execute": 672, "argument": 672, "submenu": -1})
        self.assertEqual(t["lv"][1][:3], [20, 0, 0])
        self.assertRegex(lines[0], r"^kh2sora: BOSS roxas gen ai=\d+ motions=5\+161:3 ")
        # plan 5 Task 1: his effect elements by number, and what the log says of them
        self.assertEqual((sorted(t["fx"]["el"]), t["fx"]["el"][53]["off"], t["fx"]["ids"]), ([7, 8, 9, 21, 53], [0, 0, 918], [21, 53]))
        self.assertIn("el={[7]={", src)
        self.assertRegex(lines[0], r" fx=2 el=5 tails=1 ppp_missing=\[7, 8\] -> ")
        # plan 3 Task 5: Sora's halves of his reaction commands and his reaction row reach the gen
        self.assertEqual(t["captures"][253]["rg"], [[19, 4, 12, []], [26, 0, 20, [672]]])
        self.assertEqual(t["reactions"], [{"group": 14, "cmd": 675, "shape": 3, "bone": 16384, "x": 0, "y": 0, "z": 0,
                                           "ph": 115, "r": 300, "h": 300}])
        self.assertIn("captures={[253]={", src)
        self.assertIn("reactions={{", src)
        self.assertEqual((t["btl_bits"], [r[0] for r in t["patn"]]), (2, [3, 1]), "plan 4 Task 1: bits and patn reach the gen")
        self.assertEqual((sorted(t["cams"]), t["cams"]["10"]["len"]), (["10"], 100), "his camera motions reach the gen")
        self.assertEqual([c["on"] for c in t["finish"]], [[[0, 1], [50, 2]], [[0, 1]]], "D-BOSS-70")
        self.assertEqual((t["gameover"]["len"], len(t["gameover"]["shots"])), (100, 1), "D-BOSS-80")
        self.assertEqual((t["start"]["len"], t["start"]["home"], t["start"]["smear"]), (100, 82, 80), "the start scene reaches the gen")
        self.assertIn("start={", src)
        self.assertIn("btl_bits=2", src)
        self.assertIn("patn={{3,{255,", src)
        self.assertFalse([ln for ln in lines if ln.startswith("WARNING")], "a bake with cols: no warning")

    def test_gen_ally(self):
        """the gen's `ally`: motions, effect rows, what a hit shows, and bone 2 GFR by GFR (his script asks for it: the blade's place and way)"""
        import test_gmod_actor as act
        fake_bake(self.bake, self.kh2, ally=True)
        d = os.path.join(self.bake, "out", "boss", "roxas")
        with tempfile.TemporaryDirectory() as t:
            act.write_bake(t, {0: act.frames(301)}, parents=(-1, 0, 1))
            os.replace(os.path.join(t, "pose.bin"), os.path.join(d, "ally_light_pose.bin"))
        p = os.path.join(d, "roxas.json")
        with open(p, encoding="utf-8") as f:
            t = json.load(f)
        t["ally"]["light"]["ai"] = b"\x80own".hex()
        with open(p, "w", encoding="utf-8") as f:
            json.dump(t, f)
        lines = []
        a = bossdata.table(self.bake, "roxas", log=lines.append)["ally"]
        self.assertEqual((a["light"]["id"], a["light"]["motions"][0]["len"]), (2386, 300))
        k = a["light"]["motions"][0]["key"]
        self.assertEqual((len(k), list(k[:6]), list(k[-6:])), (301 * 6, [0, 20, 0, 1, 0, 0], [0, 20, 0, 1, 0, 0]), "place, then the bone's own x")
        self.assertNotIn("dark", a, "no pose of it in this bake")
        self.assertEqual(a["light"]["ai"].encode("latin-1"), b"\x80own")
        self.assertEqual([ln for ln in lines if "WARNING" in ln], ["WARNING boss roxas: his dark Keyblade is not in this bake: it does not fight for Sora (rebuild)"])
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append), "ok")
        self.assertIn("ally={light={", self.read())
        del t["ally"]
        with open(p, "w", encoding="utf-8") as f:
            json.dump(t, f)
        del lines[:]
        self.assertEqual(bossdata.table(self.bake, "roxas", log=lines.append)["ally"], {})
        self.assertEqual([ln for ln in lines if "WARNING" in ln], ["WARNING boss roxas: his Keyblades do not fight for Sora (rebuild)"], "a bake from before")

    def recording(self, source, effects):
        os.makedirs(os.path.join(self.bake, "fx"))
        with open(os.path.join(self.bake, "fx", "kh2_fx.json"), "w", encoding="utf-8") as f:
            json.dump({"_meta": {"source": source}, "effects": effects}, f)

    def played(self, i):
        """[tail, tail_src] of an element before any merge (roxas.json)"""
        with open(os.path.join(self.bake, "out", "boss", "roxas", "roxas.json"), encoding="utf-8") as f:
            r = json.load(f)["fx"]["el"][str(i)]
        self.assertEqual(r["tail_src"], "ppp")
        return [r["tail"], "ppp"]

    def test_gen_recorded_tails(self):
        """plan 5 Task 3: a loop-end tail of the recording ("bex390.<id>~<at>": frames before `at` are empty) gives the element's
        tail; one the recorder had to stop, and one of an element that does not loop, give none"""
        fake_bake(self.bake, self.kh2)
        self.recording("tools/sorabuild/fxrec/phf2write.py", {
            "bex390.7": {"frames": 600, "cut": True}, "bex390.7~60": {"frames": 104, "cut": False},
            "bex390.8~60": {"frames": 600, "cut": True}, "bex390.53~60": {"frames": 70, "cut": False},
            "sora.21~60": {"frames": 99, "cut": False}})
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append), "ok")
        el = bossdata.table(self.bake, "roxas")["fx"]["el"]
        self.assertEqual({i: (r["tail"], r["tail_src"]) for i, r in el.items()},
                         {7: (44, "rec"), 8: (None, None), 9: (None, None), 21: tuple(self.played(21)), 53: (None, None)})
        self.assertTrue(el[7]["ps2_missing"], "about our PS2 player, not about the tail")
        self.assertRegex(lines[0], r" fx=2 el=5 tails=2 ppp_missing=\[7, 8\] -> ")
        self.assertIn('tail_src="rec"', self.read())
        self.assertFalse([ln for ln in lines if ln.startswith("WARNING")])

    def test_a_late_tail(self):
        """counted from its own loop_end; one the recorder had to stop gives no number"""
        doc = {"_meta": {}, "effects": {"bex390.21~400": {"frames": 509, "cut": False}, "bex390.14~60": {"frames": 360, "cut": True}}}
        self.assertEqual(bossdata.recorded_tails(doc, "bex390"), {21: 109, 14: None})

    def test_gen_stray_recorded_tail(self):
        """a recorded id his table lacks (a recording of other files than this bake's): one WARNING line, left out, he stays"""
        fake_bake(self.bake, self.kh2)
        self.recording("tools/sorabuild/fxrec/phf2write.py", {"bex390.99~60": {"frames": 70, "cut": False},
                                                              "bex390.7~60": {"frames": 104, "cut": False}})
        lines = []
        t = bossdata.table(self.bake, "roxas", log=lines.append)
        self.assertEqual((sorted(t["fx"]["el"]), t["fx"]["el"][7]["tail"]), ([7, 8, 9, 21, 53], 44))
        self.assertEqual(lines, ["WARNING boss roxas: the recording has loop-end tails of elements [99] his table lacks: left out (rebuild)"])

    def test_gen_a_disc_build_has_no_recorded_tails(self):
        """a PS2-disc build's kh2_fx.json is our own player's (ppprec.py): its tails are the played ones already in the table"""
        fake_bake(self.bake, self.kh2)
        self.recording("builder/gmod/ppprec.py", {"bex390.21~60": {"frames": 80, "cut": False}})
        self.assertEqual([bossdata.table(self.bake, "roxas")["fx"]["el"][21][k] for k in ("tail", "tail_src")], self.played(21))

    def test_gen_broken_recording(self):
        """an unreadable kh2_fx.json costs the recorded tails only"""
        fake_bake(self.bake, self.kh2)
        os.makedirs(os.path.join(self.bake, "fx"))
        with open(os.path.join(self.bake, "fx", "kh2_fx.json"), "w") as f:
            f.write("{")
        self.assertEqual(bossdata.table(self.bake, "roxas")["fx"]["el"][21]["tail_src"], "ppp")

    def test_merge_on_his_rows(self):
        """a recording tail for bex390.14 sets el[14].tail and tail_src 'rec'"""
        rows = {14: {"loop": True, "tail": None, "tail_src": None}}
        got = paxlife.merge_tails(rows, bossdata.recorded_tails({"_meta": {}, "effects": {"bex390.14~60": {"frames": 104, "cut": False}}}, "bex390"))
        self.assertEqual((got[14]["tail"], got[14]["tail_src"]), (44, "rec"))

    def test_gen_old_bake_warns(self):
        """plan 3 Task 5 carry 2: a bake made before Task 4 fix round 1 (no "cols") says so in one line"""
        fake_bake(self.bake, self.kh2)
        jp = os.path.join(self.bake, "out", "boss", "roxas", "roxas.json")
        with open(jp, encoding="utf-8") as f:
            src = json.load(f)
        del src["cols"]
        with open(jp, "w", encoding="utf-8") as f:
            json.dump(src, f)
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append), "ok")
        self.assertEqual([ln for ln in lines if ln.startswith("WARNING")], ["WARNING boss roxas: no attack windows (rebuild)"])

    def test_gen_old_bake_no_patn(self):
        """plan 4 Task 1: a bake made before the patn rows: no hit reactions (btl_bits 0, no rows), one WARNING line"""
        fake_bake(self.bake, self.kh2)
        jp = os.path.join(self.bake, "out", "boss", "roxas", "roxas.json")
        with open(jp, encoding="utf-8") as f:
            src = json.load(f)
        del src["patn"], src["btl_bits"]
        with open(jp, "w", encoding="utf-8") as f:
            json.dump(src, f)
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append), "ok")
        t = bossdata.table(self.bake, "roxas", log=lambda _s: None)
        self.assertEqual((t["btl_bits"], t["patn"]), (0, []))
        self.assertEqual([ln for ln in lines if ln.startswith("WARNING")], ["WARNING boss roxas: no hit reaction patterns (rebuild)"])

    def test_gen_old_bake_no_effect_table(self):
        """plan 5 Task 1: a bake made before fx.el: one WARNING line and a gen without it (core/bossgen.lua refuses that one)"""
        fake_bake(self.bake, self.kh2)
        jp = os.path.join(self.bake, "out", "boss", "roxas", "roxas.json")
        with open(jp, encoding="utf-8") as f:
            src = json.load(f)
        del src["fx"]["el"]
        with open(jp, "w", encoding="utf-8") as f:
            json.dump(src, f)
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append), "ok")
        self.assertNotIn("el={", self.read())
        self.assertEqual([ln for ln in lines if ln.startswith("WARNING")], ["WARNING boss roxas: no effect table (rebuild)"])

    def test_gen_scaleparts(self):
        """plan 3 Task 2: compile.prepare_bosses' scaleparts go into the gen table as they are (tools/actor_check.py reads them back)"""
        sys.path.insert(0, os.path.join(BUILDER, "..", "tools"))
        import actor_check
        fake_bake(self.bake, self.kh2)
        sp = {"v": 1, "scale": 0.3937, "ref": [1, 0, 0], "models": ["boss/roxas", "boss/roxas_2"], "mesh": "bind",
              "groups": {1: {"name": "hide1", "model": "boss/roxas", "part": 1, "bodygroup": 1, "bones": [96, 97]}},
              "events": {0: {0: [[1, True]]}}, "soft": {201: {"b212": {"min": 0.0031, "max": 1.129, "frames": [[147, 205]]}}},
              "sets": {161: {"events": {0: {0: [[1, False]]}}, "soft": {}}}}
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append, extra={"scaleparts": sp}), "ok")
        got = actor_check.lua_value(self.read(), "scaleparts")
        self.assertEqual(got["groups"][1]["bones"], {1: 96, 2: 97})
        self.assertEqual(got["sets"][161]["events"][0][0][1], {1: 1, 2: False})
        self.assertEqual(got["soft"][201]["b212"]["frames"][1], {1: 147, 2: 205})
        self.assertRegex(lines[-1], r"^kh2sora: BOSS roxas scaleparts models=boss/roxas\+boss/roxas_2 hide=hide1:2 soft=1\+161:0 seqs$")

    def test_gen_root(self):
        """plan 3 Task 4 carry 1: each slot's root track (the bake's motion.bin / motion_2.bin, flags 2) rides with its motion
        (KH2 moves the object by it: EXE); 0-based by GFR; an all-zero track or none = no key"""
        fake_bake(self.bake, self.kh2)
        d = bossdata.bake_dir(self.bake, "roxas")
        with open(os.path.join(d, "roxas.json"), encoding="utf-8") as f:
            src = json.load(f)
        n201 = src["motions"]["201"]["len"]
        n212 = src["motion_sets"]["161"]["212"]["len"]

        def skrm(path, tracks):
            ent, data, o = b"", b"", 16 + 24 * len(tracks)
            for s, tr in sorted(tracks.items()):
                flags = 2 if tr is not None else 0
                frames = len(tr) - 1 if tr else 4
                ent += struct.pack("<4H3IHH", s, frames, 0, flags, o + len(data) if tr else 0, 0, 0, 0, 0)
                if tr:
                    data += b"".join(struct.pack("<4f", *v) for v in tr)
            with open(path, "wb") as f:
                f.write(struct.pack("<4I", combatdata.SKRM_MAGIC, 1, len(tracks), 0) + ent + data)
        skrm(os.path.join(d, "motion.bin"), {0: None, 4: [(0, 0, 0, 0)] * (src["motions"]["4"]["len"] + 1),
                                             201: [(0.5 * g, 0, 10.0 * g, 0) for g in range(n201 + 1)]})
        skrm(os.path.join(d, "motion_2.bin"), {212: [(0, 2.0 * g, 0, 0.01 * g) for g in range(n212 + 1)]})
        t = bossdata.table(self.bake, "roxas")
        r = t["motions"][201]["root"]
        self.assertEqual((len(r["z"]), r["z"][0], r["z"][3], r["x"][2], r["y"][5]), (n201 + 1, 0, 30.0, 1.0, 0))
        self.assertNotIn("root", t["motions"][0])
        self.assertNotIn("root", t["motions"][4], "an all-zero track is no track")
        r2 = t["motion_sets"][161][212]["root"]
        self.assertEqual((r2["y"][3], r2["yaw"][2]), (6.0, 0.02))
        bossdata.build(self.bake, self.out, "roxas", log=lambda _l: None)
        self.assertIn("root={x={[0]=0,0.5,1", self.read())

    def test_gen_body(self):
        """carry 1: bone 0 moving inside a pose (pose.bin, DATA) = where KH2 draws the body away from the object: motions[slot]
        .body = bone 0 minus its rest (slot 0 frame 0), 0-based by GFR, only for slots where it leaves by more than BODY_EPS"""
        from gmod import skrp
        fake_bake(self.bake, self.kh2)
        d = bossdata.bake_dir(self.bake, "roxas")
        with open(os.path.join(d, "roxas.json"), encoding="utf-8") as f:
            src = json.load(f)
        n0, n201, n4 = (src["motions"][k]["len"] for k in ("0", "201", "4"))
        nb = 3

        def pose(path, slots):   # slots {slot: [bone 0 translation per frame]}
            dirs, body, o = b"", b"", 16 + 8 * len(slots)
            for s, frames in sorted(slots.items()):
                dirs += struct.pack("<HHI", s, len(frames), o + len(body))
                for t in frames:
                    for b in range(nb):
                        body += struct.pack("<12f", 1, 0, 0, 0, 1, 0, 0, 0, 1, *(t if b == 0 else (0, 0, 0)))
            with open(path, "wb") as f:
                f.write(struct.pack("<4I", skrp.MAGIC, 1, len(slots), nb) + dirs + body)
        rest = (2.0, 70.0, 1.0)
        pose(os.path.join(d, "pose.bin"), {0: [rest] * (n0 + 1), 4: [(2.0, 70.0 + 10 * (g % 2), 1.0) for g in range(n4 + 1)],
                                           201: [(2.0, 70.0 + 100.0 * g, 1.0 + 5.0 * g) for g in range(n201 + 1)]})
        t = bossdata.table(self.bake, "roxas")
        b = t["motions"][201]["body"]
        self.assertEqual((len(b["y"]), b["y"][0], b["y"][2], b["z"][3], b["x"][5]), (n201 + 1, 0, 200.0, 15.0, 0))
        self.assertNotIn("body", t["motions"][4], "10 cm of sway is no travel")
        self.assertNotIn("body", t["motions"][0])

    def test_gen_hits(self):
        """fix round 1: each motion row's range 10 / 33 windows -> hits {start, stop, atkp, group, n, shapes}: the part's
        attack rows; a bone row's centre per GFR of the window through the pose (bone_point, ph up), an entity row's own
        point (pos + ph up); stop -1 kept (= to the end)"""
        fake_bake(self.bake, self.kh2)
        d = bossdata.bake_dir(self.bake, "roxas")
        with open(os.path.join(d, "roxas.json"), encoding="utf-8") as f:
            src = json.load(f)
        lens = {int(k): r["len"] for k, r in src["motions"].items()}
        z = (0.0, 0.0, 0.0)
        write_pose(os.path.join(d, "pose.bin"),
                   {s: [[z, z, (5.0 * g, 100.0, 2.0)] for g in range(n + 1)] for s, n in lens.items()})
        t = bossdata.table(self.bake, "roxas")
        h = t["motions"][201]["hits"]
        self.assertEqual(len(h), 1)
        w = h[0]
        self.assertEqual((w["start"], w["stop"], w["atkp"], w["group"], w["n"]), (10, 20, 1927, 4, 0))
        ball, ell = w["shapes"]
        self.assertEqual((ball["kind"], ball["r"], ball["h"]), (3, 50, 50))
        self.assertEqual(sorted(ball["track"]), list(range(10, 20)))
        self.assertEqual(ball["track"][12], [50.0, 100.0, 2.0], "bone 2 at (60, 100, 2) + its row's x -10")
        self.assertEqual((ell["kind"], ell["r"], ell["h"], ell["at"]), (0, 300, 40, [0, 100, -20]))
        self.assertNotIn("track", ell)
        w4 = t["motions"][4]["hits"][0]
        self.assertEqual((w4["start"], w4["stop"], w4["atkp"], w4["n"]), (5, 9, 1822, -1), "range 10: no n")
        self.assertNotIn("hits", t["motions"][0])
        self.assertEqual(t["motion_sets"][161][4]["hits"][0]["atkp"], 1822, "set 2's same slot: set 1's pose")

    def _hurt_bake(self, rows):
        """a bake whose json has these being-hit rows, bone 2 at (5 g, 100, 2) and bone 1 at (0, 0, g)"""
        fake_bake(self.bake, self.kh2)
        d = bossdata.bake_dir(self.bake, "roxas")
        jp = os.path.join(d, "roxas.json")
        with open(jp, encoding="utf-8") as f:
            src = json.load(f)
        if rows is None:
            src.pop("hurt", None)
        else:
            src["hurt"] = rows
        with open(jp, "w", encoding="utf-8") as f:
            json.dump(src, f)
        lens = {int(k): r["len"] for k, r in src["motions"].items()}
        z = (0.0, 0.0, 0.0)
        write_pose(os.path.join(d, "pose.bin"),
                   {s: [[z, (0.0, 0.0, float(g)), (5.0 * g, 100.0, 2.0)] for g in range(n + 1)] for s, n in lens.items()})
        return lens

    def test_gen_hurt(self):
        """the type 2 rows (where he is hit) -> hurt = {{bone, r}..} in file order, and per motion one flat list: x, y, z of every ball,
        GFR by GFR"""
        lens = self._hurt_bake([[0, 2, 3, 1, 0, 0, 0, 0, 25, 0, 0], [0, 2, 3, 2, 18, 0, 0, 4, 30, 0, 1]])
        t = bossdata.table(self.bake, "roxas")
        self.assertEqual(t["hurt"], [{"bone": "b001", "r": 25, "arg": 0}, {"bone": "b002", "r": 30, "arg": 1}])
        for s, n in lens.items():
            h = t["motions"][s]["hurt"]
            self.assertIsInstance(h, bossdata.Zero)
            self.assertEqual(len(h), 6 * (n + 1))
            self.assertEqual(list(h[6 * n:6 * n + 6]), [0, 0, n, 5 * n + 18, 104, 2])
        self.assertEqual(t["motion_sets"][161][4]["hurt"], t["motions"][4]["hurt"], "set 2's same slot: set 1's pose")

    def test_gen_aim(self):
        """his target part (type 3, any shape) -> motions[slot].aim: x, y, z GFR by GFR; no row or an older bake: none"""
        lens = self._hurt_bake([])
        jp = os.path.join(bossdata.bake_dir(self.bake, "roxas"), "roxas.json")
        with open(jp, encoding="utf-8") as f:
            src = json.load(f)
        self.assertNotIn("aim", bossdata.table(self.bake, "roxas")["motions"][0] if not src.get("aim") else {})
        src["aim"] = [[0, 3, 0, 2, -12, 0, 0, 0, 35, 60, 0]]
        with open(jp, "w", encoding="utf-8") as f:
            json.dump(src, f)
        t = bossdata.table(self.bake, "roxas")
        for s, n in lens.items():
            a = t["motions"][s]["aim"]
            self.assertIsInstance(a, bossdata.Zero)
            self.assertEqual((len(a), list(a[3 * n:])), (3 * (n + 1), [5 * n - 12, 100, 2]))
        self.assertEqual(t["motion_sets"][161][4]["aim"], t["motions"][4]["aim"], "set 2's same slot: set 1's pose")

    def test_gen_reaction_rows_on_a_bone(self):
        """a reaction row on a bone -> motions[slot].rc[the row's number]: its middle GFR by GFR as aim's, where the motion's range 4 or his collision table has its group on;
        a row on his body needs none (core/bossrun.lua prompt_at), and without a row on a bone nothing is written (Roxas', Axel's, Sephiroth's files)"""
        lens = self._hurt_bake([])
        jp = os.path.join(bossdata.bake_dir(self.bake, "roxas"), "roxas.json")
        with open(jp, encoding="utf-8") as f:
            src = json.load(f)
        body = [11, 649, 0, 0x4000, 0, 0, -239, 300, 500, 300]
        for rows, groups0, want in (([body], 1, {}), ([body, [13, 649, 0, 2, -12, 0, 0, 0, 700, 300]], 1, {4: 2}), ([[13, 649, 0, 2, -12, 0, 0, 0, 700, 300]], 1 | 1 << 13, dict.fromkeys(lens, 1))):
            src["reactions"], src["groups0"] = rows, groups0
            src["motions"]["4"]["rg"] = [[4, 0, 2, [13]]]
            with open(jp, "w", encoding="utf-8") as f:
                json.dump(src, f)
            t = bossdata.table(self.bake, "roxas")
            self.assertEqual({s for s, r in t["motions"].items() if "rc" in r}, set(want), (rows, groups0))
            for s, i in want.items():
                n, tr = lens[s], t["motions"][s]["rc"]
                self.assertEqual(list(tr), [i])
                self.assertIsInstance(tr[i], bossdata.Zero)
                self.assertEqual((len(tr[i]), list(tr[i][3 * n:])), (3 * (n + 1), [5 * n - 12, 100, 2]))
        self.assertIn("rc", t["motion_sets"][161][4])
        with mock.patch.object(bossdata.roster, "is_mob", lambda name: True):
            self.assertFalse([s for s, r in bossdata.table(self.bake, "roxas")["motions"].items() if "rc" in r], "an enemy's file is as it was")

    def test_gen_hurt_bad_rows(self):
        """a row that is no ball, not in group 0 (a range would switch it) or on a bone he has not: the boss is refused, not guessed"""
        for row, why in (([0, 2, 1, 1, 0, 0, 0, 0, 25, 60, 0], "shape 1"), ([3, 2, 3, 1, 0, 0, 0, 0, 25, 0, 0], "group 3"),
                         ([0, 2, 3, 77, 0, 0, 0, 0, 25, 0, 0], "bone 77")):
            with self.subTest(why):
                self.tearDown()
                self.setUp()
                self._hurt_bake([row])
                with self.assertRaisesRegex(ValueError, why):
                    bossdata.table(self.bake, "roxas")

    def test_gen_hurt_old_bake_warns(self):
        self._hurt_bake(None)
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append), "ok")
        self.assertEqual([ln for ln in lines if ln.startswith("WARNING")], ["WARNING boss roxas: no body balls, he is hit on a hull (rebuild)"])
        self.assertNotIn("hurt", bossdata.table(self.bake, "roxas", log=lambda _: None)["motions"][0])

    def test_gen_hits_unknown_part_fails(self):
        fake_bake(self.bake, self.kh2)
        d = bossdata.bake_dir(self.bake, "roxas")
        jp = os.path.join(d, "roxas.json")
        with open(jp, encoding="utf-8") as f:
            src = json.load(f)
        src["cols"] = [r for r in src["cols"] if r[0] != 4]
        with open(jp, "w", encoding="utf-8") as f:
            json.dump(src, f)
        lens = {int(k): r["len"] for k, r in src["motions"].items()}
        z = (0.0, 0.0, 0.0)
        write_pose(os.path.join(d, "pose.bin"), {s: [[z, z, z]] * (n + 1) for s, n in lens.items()})
        with self.assertRaisesRegex(ValueError, "part 4"):
            bossdata.table(self.bake, "roxas")

    def test_gen_root_length_must_match(self):
        fake_bake(self.bake, self.kh2)
        d = bossdata.bake_dir(self.bake, "roxas")
        with open(os.path.join(d, "motion.bin"), "wb") as f:
            f.write(struct.pack("<4I", combatdata.SKRM_MAGIC, 1, 1, 0) + struct.pack("<4H3IHH", 201, 3, 0, 2, 40, 0, 0, 0, 0)
                    + struct.pack("<4f", 0, 0, 1, 0) * 4)
        with self.assertRaisesRegex(ValueError, "root of slot 201"):
            bossdata.table(self.bake, "roxas")

    def test_no_boss_in_bake(self):
        os.makedirs(os.path.join(self.out, *bossdata.GEN_DIR))
        with open(bossdata.gen_path(self.out, "roxas"), "w") as f:
            f.write("return {}")
        lines = []
        self.assertEqual(bossdata.build(self.bake, self.out, "roxas", log=lines.append), "none")
        self.assertFalse(os.path.exists(bossdata.gen_path(self.out, "roxas")))
        self.assertEqual(len(lines), 1)

    def test_compile_warning_costs_only_roxas(self):
        """a broken bake table = one `WARNING boss roxas: ...` line, no gen file (compile.write_bosses)"""
        fake_bake(self.bake, self.kh2)
        with open(os.path.join(self.bake, "out", "boss", "roxas", "ai.bdx"), "ab") as f:
            f.write(b"x")                               # no longer the size the json names
        from gmod import compile as gcompile
        lines = []
        old = gcompile.log
        gcompile.log = lines.append
        try:
            r = gcompile.write_bosses(type("A", (), {"bake": self.bake, "out": self.out})())
        finally:
            gcompile.log = old
        self.assertEqual(r, {"roxas": "failed", **dict.fromkeys(("axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene", *roster.MOBS), "none")})   # (no Axel in this made-up bake)
        lines = [ln for ln in lines if not re.search("BOSS (?!roxas)\\w+ none", ln)]
        self.assertEqual([ln for ln in lines if "WARNING" in ln], lines)
        self.assertEqual(len(lines), 1)
        self.assertRegex(lines[0], r"^WARNING boss roxas: ")
        self.assertFalse(os.path.exists(bossdata.gen_path(self.out, "roxas")))


# ---------------------------------------------------------------- the step, Build-KH2 and the file lists
class Step(unittest.TestCase):
    def test_step(self):
        import sorabuild
        st = sorabuild.load_steps({})["boss_roxas"]
        self.assertEqual(set(st.deps), {"cs_build"})
        self.assertEqual(st.outputs, ["boss/roxas/" + f for f in ("roxas.json", "ai.bdx", "model.bin", "skel.txt", "motion.bin",
                                                                  "pose.bin", "motion_2.bin", "pose_2.bin")])
        # fix round 1 (M2): the capture file is not one of the step's outputs: losing it must not lose the boss
        self.assertEqual(roster.extras("roxas"), ["capture_pose.bin"] + ["ally_%s_%s" % (h, f) for h in ("light", "dark") for f in ("model.bin", "pose.bin", "skel.txt")])

    def _run_step(self, fail=None):
        """the step with a fake ctx; fail = 'flatten' | 'pose': that call breaks (SystemExit, as ctx.run's). -> runs, pys, logs, dir"""
        from steps import bakes
        runs, pys, logs = [], [], []
        envs = self.envs = []
        old = bakes.run_tool, bakes.wd
        d = tempfile.mkdtemp()

        class Ctx:
            kh2, work = "KH2", "WORK"
            outp = staticmethod(lambda p: os.path.join(d, p))
            commit = staticmethod(lambda a, b: os.replace(a, b) if os.path.exists(a) else None)
            log = staticmethod(logs.append)

            @staticmethod
            def py(script, *a, env=None):
                pys.append((os.path.basename(script),) + a)
                envs.append(env)
                if os.path.basename(script) == "conposes.py" and fail == "con":
                    raise SystemExit("[sorabuild] boss_roxas: command failed (1): conposes")
                if os.path.basename(script) == "flatten_summon_mset.py" and fail == "flatten":
                    raise SystemExit("[sorabuild] boss_roxas: command failed (1): flatten")
                if os.path.basename(script) == "bossbake.py":
                    js = a[a.index("--json") + 1]
                    with open(js, "w", encoding="utf-8") as f:
                        json.dump({"motions": {"0": {}}, "motion_sets": {"161": {}},
                                   "captures": {str(s): {"len": 40} for s in (256, 252, 254, 253, 255)},
                                   "ally": {h: {"model": "W_EX010_ROXAS_" + h.upper(), "motions": {"0": {}, "161": {}}} for h in ("light", "dark")}}, f)

        def tool(ctx, tool, verb, outs, env=None, extra=()):
            if fail == "ally" and "W_EX010_ROXAS_DARK" in (env or {}).get("SORABAKE_MODEL", ""):
                raise SystemExit("[sorabuild] boss_roxas: command failed (1): sorabake model")
            if fail == "pose" and outs and outs[0].endswith("capture_pose.bin"):
                raise SystemExit("[sorabuild] boss_roxas: command failed (1): sorabake pose")
            runs.append((verb, [os.path.relpath(o, d) for o in outs], dict(env or {}), list(extra)))
        bakes.run_tool = tool
        bakes.wd = lambda ctx, n: os.path.join(d, "w", n)
        try:
            bakes._boss("roxas")(Ctx)
        finally:
            bakes.run_tool, bakes.wd = old
        return runs, pys, logs, d

    def test_capture_failure_keeps_the_boss(self):
        """fix round 1 (M2): the capture bake breaks (flatten or pose) -> one WARNING of its own, no capture_pose.bin, the rest of
        the boss is baked and the step does not fail"""
        for fail in ("flatten", "pose"):
            runs, _, logs, d = self._run_step(fail)
            outs = [r[1][0] for r in runs]
            for f in ("model.bin", "pose.bin", "pose_2.bin", "motion_2.bin"):
                self.assertIn(os.path.join("boss", "roxas", f), outs, fail)
            warn = [ln for ln in logs if "WARNING" in ln]
            self.assertEqual(len(warn), 1, (fail, logs))
            self.assertRegex(warn[0], r"^WARNING boss roxas: capture motions not baked .*no capture sequence")
            self.assertFalse(os.path.exists(os.path.join(d, "boss", "roxas", "capture_pose.bin")))
        _, _, logs, _ = self._run_step()
        self.assertEqual([ln for ln in logs if "WARNING" in ln], [])

    def test_ally_bake(self):
        """his two Keyblades: mesh, skeleton and pose of each, from their own files; a failure costs one WARNING and that blade's files"""
        runs, _, logs, d = self._run_step()
        for h in ("light", "dark"):
            mine = {r[0] if isinstance(r[0], str) else r[0][0]: r for r in runs if os.path.basename(r[1][0]).startswith("ally_%s_" % h)}
            self.assertEqual(set(mine), {"model", "pose", "skel"})
            n = "KH2/kh2_sixth/original/obj/W_EX010_ROXAS_" + h.upper()
            self.assertEqual((mine["pose"][2]["SORABAKE_MODEL"], mine["pose"][2]["SORABAKE_MSET"], mine["pose"][3]), (n + ".mdlx", n + ".mset", ["0", "161"]))
            self.assertEqual(mine["pose"][2]["SORABAKE_KB_JOINT"], "0", "sorabake hangs a weapon on bone 178: these have 12 bones")
        self.assertEqual([ln for ln in logs if "WARNING" in ln], [])
        runs, _, logs, d = self._run_step("ally")
        warn = [ln for ln in logs if "WARNING" in ln]
        self.assertEqual(len(warn), 1, logs)
        self.assertRegex(warn[0], r"^WARNING boss roxas: his dark Keyblade not baked .*")
        self.assertIn(os.path.join("boss", "roxas", "ally_light_pose.bin"), [r[1][0] for r in runs])

    def test_constraints_are_posed_as_kh2_does(self):
        """D-BOSS-48 (wish: Sora's left arm is not there in The End): after each pose bake its motions that switch a constraint are posed
        again (gmod/conposes.py into), from the same mset with the same SORABAKE_* environment; a failure costs one WARNING, nothing else"""
        runs, pys, logs, d = self._run_step()
        got = {}
        for p, e in zip(pys, self.envs):
            if p[0] == "conposes.py":
                a = dict(zip(p[1::2], p[2::2]))
                self.assertTrue(a["--sorabake"].startswith(os.path.join("WORK", "cs", "sorabake")))
                got[os.path.basename(a["--into"])] = (a["--mset"], e)
        posed = {os.path.basename(r[1][0]): r[2] for r in runs if r[0] == "pose" and "ally" not in r[1][0]}
        self.assertEqual(set(got), {"pose.bin", "pose_2.bin", "capture_pose.bin"}); self.assertEqual(set(got), set(posed))
        for f, (mset, env) in got.items():
            self.assertEqual(mset, posed[f]["SORABAKE_MSET"], f)
            self.assertEqual({k: env[k] for k in posed[f]}, posed[f], f)
            self.assertEqual(env["SORABAKE_KH2"], "KH2")
        self.assertEqual([ln for ln in logs if "WARNING" in ln], [])
        runs, pys, logs, d = self._run_step("con")
        warn = [ln for ln in logs if "WARNING" in ln]
        self.assertEqual(len(warn), 3, logs)
        self.assertRegex(warn[-1], r"^WARNING boss roxas: capture_pose.bin: constraint switches not posed .*keep the plain bake")
        self.assertEqual({os.path.basename(r[1][0]) for r in runs if r[0] == "pose" and "ally" not in r[1][0]}, set(got))

    def test_the_skins_poses_too(self):
        """the Roxas skin's own motions (P_EX110: his climb and Reflect switch a constraint): his sleeves turn with his arms"""
        from steps import bakes
        runs, pys = [], []

        class Ctx:
            kh2, work = "KH2", "WORK"
            outp = staticmethod(lambda p: p)
            log = staticmethod(lambda s: self.fail(s))
            py = staticmethod(lambda script, *a, env=None: pys.append((os.path.basename(script), a, env)))
        old, bakes.run_tool = bakes.run_tool, lambda ctx, tool, verb, outs, env=None, extra=(): runs.append((verb, outs))
        try:
            bakes._form_roxas(Ctx)
        finally:
            bakes.run_tool = old
        self.assertEqual([r[0] for r in runs], ["model", "pose"])
        (script, a, env), = pys
        self.assertEqual((script, a[a.index("--into") + 1]), ("conposes.py", "forms/roxas_pose.bin"))
        self.assertEqual(a[a.index("--mset") + 1].replace("\\", "/"), "KH2/kh2_first/original/obj/P_EX110.mset")
        self.assertEqual((env["SORABAKE_MODEL"], env["SORABAKE_KB_JOINT"]), ("P_EX110", "172"))

    def test_capture_pose_on_soras_skeleton(self):
        """plan 4 Task 7: his capture entries (DATA B_EX390.mset 252..256, nested BARs) flattened (the summon calls' tool) and
        posed on Sora's own skeleton (no SORABAKE_MODEL: sorabake's default P_EX100, as sora_pose.bin; no kh2mot graft: its
        slots are Sora's own mset's) -> boss/roxas/capture_pose.bin with exactly the capture slots"""
        from steps import bakes
        runs, pys = [], []
        old = bakes.run_tool, bakes.wd
        d = tempfile.mkdtemp()

        class Ctx:
            kh2, work = "KH2", "WORK"
            outp = staticmethod(lambda p: os.path.join(d, p))
            commit = staticmethod(lambda a, b: os.replace(a, b) if os.path.exists(a) else None)

            @staticmethod
            def py(script, *a, env=None):
                pys.append((os.path.basename(script),) + a)
                if os.path.basename(script) == "bossbake.py":
                    js = a[a.index("--json") + 1]
                    with open(js, "w", encoding="utf-8") as f:
                        json.dump({"motions": {"0": {}}, "motion_sets": {"161": {}},
                                   "captures": {str(s): {"len": 40} for s in (256, 252, 254, 253, 255)}}, f)
        bakes.run_tool = lambda ctx, tool, verb, outs, env=None, extra=(): runs.append((verb, [os.path.relpath(o, d) for o in outs],
                                                                                         dict(env or {}), list(extra)))
        bakes.wd = lambda ctx, n: os.path.join(d, "w", n)
        try:
            bakes._boss("roxas")(Ctx)
        finally:
            bakes.run_tool, bakes.wd = old
        flat = os.path.join(d, "w", "boss_roxas", "capture.mset")
        fl = [p for p in pys if p[0] == "flatten_summon_mset.py"]
        self.assertEqual(fl, [("flatten_summon_mset.py", "KH2/kh2_fifth/original/obj/B_EX390.mset", flat, "252", "253", "254", "255", "256")])
        cap = [r for r in runs if r[1] == [os.path.join("boss", "roxas", "capture_pose.bin")]]
        self.assertEqual(len(cap), 1)
        verb, _, env, extra = cap[0]
        self.assertEqual((verb, extra), ("pose", ["252", "253", "254", "255", "256"]))
        self.assertEqual(env.get("SORABAKE_MSET"), flat)
        self.assertNotIn("SORABAKE_MODEL", env)
        self.assertFalse([k for k in env if "KH2MOT" in k])

    def test_build_kh2_builds_it_last(self):
        with open(os.path.join(REPO, "tools", "Build-KH2.ps1"), encoding="utf-8") as f:
            src = f.read()
        lst = lambda n: re.findall(r"'([^']+)'", re.search(r"^\$" + n + r"\s*=\s*@\(([^)]*)\)", src, re.M).group(1))   # noqa: E731
        self.assertEqual(lst("Bosses"), ["roxas", "axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene"])
        self.assertNotIn("boss_roxas", lst("Steps"))
        self.assertIn("WARNING boss ${b}:", src)
        # every file of the step is checked and copied; his extra files are copied when there, a WARNING of their own when not (the boss is kept):
        # both lists come from builder/boss/roster.py (test_boss_roster.py)
        self.assertRegex(src, r"Get-BossFiles '--files' \$b")
        self.assertRegex(src, r"Get-BossFiles '--extras' \$b")
        self.assertIn("WARNING boss ${b}: no $k", src)

    def test_file_lists(self):
        with open(os.path.join(BUILDER, "boss", "kh2_bosses.json"), encoding="utf-8") as f:
            pc = {r[0] for r in json.load(f)["files"]}
        want = {"kh2_fifth/original/obj/B_EX390." + e for e in ("mdlx", "mset", "a.us")} | {"kh2_fifth/original/obj/B_EX390_2.mset"}
        want |= {"kh2_sixth/original/obj/W_EX010_ROXAS_%s.%s" % (k, e) for k in ("LIGHT", "DARK") for e in ("mdlx", "mset", "a.us")}
        self.assertLessEqual(want | {"kh2_sixth/original/se/se393.win32.scd", "kh2_sixth/original/voice/us/battle/n_roxas.win32.scd"}, pc)
        with open(os.path.join(BUILDER, "sorabuild", "kit", "kh2_files_ps2.json"), encoding="utf-8") as f:
            ps2 = {r[0]: r[1] for r in json.load(f)["files"]}
        self.assertLessEqual(want, set(ps2))
        self.assertEqual(ps2["kh2_fifth/original/obj/B_EX390.a.us"], "KH2/obj/B_EX390.a.fm")


# ---------------------------------------------------------------- the real files (opt-in)
@unittest.skipUnless(HAVE_BAKE, "no Roxas in this bake (GMODSORA_BAKE with out/boss/roxas)")
class RealBake(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(os.path.join(BOSS, "roxas.json"), encoding="utf-8") as f:
            cls.t = json.load(f)
        with open(os.path.join(BOSS, "ai.bdx"), "rb") as f:
            cls.bdx = f.read()
        cls.tmp = tempfile.TemporaryDirectory()
        cls.log = []
        bossdata.build(BAKE, cls.tmp.name, "roxas", log=cls.log.append)
        with open(bossdata.gen_path(cls.tmp.name, "roxas"), encoding="ascii") as f:
            cls.src = f.read()
        print("ROXAS gen: " + cls.log[0])

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_both_msets_read(self):
        """set 2 (B_EX390_2.mset = mset entry 161, DATA) is read: its slots are in the table and its own motions baked"""
        s1, s2 = self.t["motions"], self.t["motion_sets"]["161"]
        only2 = sorted(int(s) for s in s2 if s not in s1)
        own2 = sorted(int(s) for s, r in s2.items() if not r.get("same"))
        self.assertTrue(only2, "no slot of set 2 outside set 1")
        self.assertTrue(all(r["set"] == 2 for r in s2.values()))
        self.assertIn("[161]={", self.src)
        baked2 = combatdata.skrm_slots(os.path.join(BOSS, "motion_2.bin"))
        self.assertLessEqual(set(own2), set(baked2))
        self.assertLessEqual({int(s) for s in s1}, set(combatdata.skrm_slots(os.path.join(BOSS, "motion.bin"))))
        print("ROXAS sets: set 1 %d slots, set 2 %d (own %s, only in set 2 %s)" % (len(s1), len(s2), own2, only2))

    def test_script_motion_slots_are_in_motions(self):
        """every slot a motion call of his script names (static scan: a literal push before the call) is in motions /
        motion_sets; the two his appear routine names for other appear ways are in neither set (DATA 44, 45)"""
        calls = bdxscan.read_calls()
        prog = bdxscan.load(self.bdx)
        code = bdxscan.reach(prog, calls)
        slots = set()
        for name, idx in roxas.MOTION_CALLS:
            s, i = bdxscan.by_name(calls, name)
            slots |= {v for _, v in bdxscan.call_args(prog, code, calls, s, i, idx) if v is not None}
        have = {int(s) for s in self.t["motions"]} | {int(s) for s in self.t["motion_sets"]["161"]}
        self.assertEqual(sorted(slots - have), [44, 45])
        self.assertEqual(self.t["script"]["missing"], [44, 45])
        self.assertIn("missing_slots={44,45}", self.src)
        print("ROXAS script slots: %s (%d of %d call sites computed)" % (sorted(slots), self.t["script"]["motion_dynamic"],
                                                                         self.t["script"]["motion_sites"]))

    def test_sheets(self):
        """enmp rows 213 (Story) / 242 (Data): base HP 1300 / 1750 (DATA 00battle)"""
        st, da = self.t["sheets"]["story"], self.t["sheets"]["data"]
        self.assertEqual((st["id"], st["hp"][0], da["id"], da["hp"][0], da["level"]), (213, 1300, 242, 1750, 99))
        self.assertIn("story={elem={", self.src)

    def test_reaction_commands(self):
        """plan 3 Task 5: his one reaction row (DATA mdlx type 5: group 14, cmd 675 Reversal, ball r 300 at ph 115) and Sora's
        halves of his reaction commands (DATA mset 252..256 = AR10 / AR11 / AR12 / AR22 / AR20); the clash's capture AR11
        has The End's gate (range 26 [672]) and the menu windows (range 19 = check_range 4, range 18 = check_range 3)"""
        self.assertEqual(self.t["reactions"], [[14, 675, 3, 16384, 0, 0, 0, 115, 300, 300]])
        self.assertEqual(sorted(self.t["captures"]), ["252", "253", "254", "255", "256"])
        rg = {r[0]: r for r in self.t["captures"]["253"]["rg"]}
        self.assertEqual((rg[26][3], rg[19][1:3], rg[18][1:3]), ([672], [90, 120], [80, 120]))
        self.assertIn("captures={[252]={", self.src)
        print("ROXAS captures: " + ", ".join("%s %s len %d" % (k, r["name"], r["len"]) for k, r in sorted(self.t["captures"].items())))

    def test_patn(self):
        """plan 4 Task 1: 00battle patn = 18 rows (DATA); bit 1 (his attacks' and slides' range 36) maps kinds 3..11 and
        15..18 to 0 (no reaction), keeps 0..2 and 12..14; his battle bits 2 (EXE via EXE)"""
        p = self.t["patn"]
        self.assertEqual(len(p), 18)
        self.assertTrue(all(len(r[1]) == 31 for r in p))
        b1 = next(r[1] for r in p if r[0] == 1)
        self.assertEqual([k for k in range(19) if b1[k] == 0], [3, 4, 5, 6, 7, 8, 9, 10, 11, 15, 16, 17, 18])
        self.assertEqual(self.t["btl_bits"], 2)
        self.assertIn("btl_bits=2", self.src)

    def test_effect_elements(self):
        """plan 5 Task 1: his 85 PAX elements (DATA B_EX390.a.us; tails: ppp.Player, research life_b_ex390.txt). roxas.json holds
        the rows BEFORE any recording's tails are merged (paxlife.merge_tails, Task 3). A bake made before ppp.py knew PPP command
        208 (Task 9) has no tail for el 14, one made before paxlife played an element with its PAX row (Task 8) has the bound loops'
        tails 1 GFR off: old bakes, not wrong ones"""
        el = {int(k): r for k, r in self.t["fx"]["el"].items()}
        self.assertEqual(sorted(el), list(range(85)))
        pick = lambda i, *k: tuple(el[i][x] for x in k)   # noqa: E731
        self.assertEqual(pick(0, "loop", "total", "bone"), (True, 240, 120))
        self.assertEqual(pick(71, "loop", "total", "bone", "flags", "off"), (False, 120, 0x4000, 3, [0, 0, 918]))
        self.assertEqual(pick(14, "loop", "total"), (True, 120))
        self.assertEqual(pick(19, "bone", "flags"), (96, 0x10AA1))
        self.assertEqual(pick(20, "bone", "flags"), (107, 0x10AA1))
        self.assertEqual(el[44]["tail_src"], "ppp")
        self.assertEqual([el[i]["se"] for i in (14, 70, 71, 5)], [393033, 393059, 393060, 393048])
        self.assertEqual(sum(1 for r in el.values() if r["se"] != -1), 38)
        self.assertEqual({(r["bound"], r["delay"]) for r in el.values()}, {(True, 1), (False, 0)}, "+0x14 is 0 in all of them")
        self.assertIn("el={[0]={", self.src)
        row = pick(14, "tail", "tail_src", "ps2_missing")
        if row == (None, None, True):
            self.skipTest("old bake: made before ppp.py knew PPP command 208 (plan 5 Task 9); run Build-KH2 again")
        self.assertEqual(row, (70, "ppp", False))
        tails = [el[i]["tail"] for i in (0, 1, 19, 20, 21, 44)]
        if tails == [180, 2, 10, 10, 326, 88]:
            self.skipTest("old bake: its bound loops were played without their PAX row (before plan 5 Task 8); run Build-KH2 again")
        if tails[4] == 327:
            self.skipTest("old bake: element 21 let go at GFR 60, not at 400 (plan 5 Task 3 fix round 1); run Build-KH2 again")
        self.assertEqual(tails, [181, 1, 9, 9, 109, 87], "the PC recording's numbers")

    def test_ribbons(self):
        """his Keyblade ribbons 19 / 20 (our notes "Ribbons": DATA B_EX390.a.us / .mdlx + the recording), the same on both builds"""
        near = lambda p, bone, *v: (self.assertEqual(p["bone"], bone), [self.assertAlmostEqual(p[k], x, 2) for k, x in zip("xyz", v)])   # noqa: E731
        done = 0
        for bake in filter(None, (BAKE, BAKE_PS2)):
            try:
                src = fxdata.Phf2(os.path.join(bake, "fx", "kh2_fx.bin"))
            except (OSError, ValueError):
                continue
            sets = fxdata.boss_sets(src.effects)
            if "roxas" not in sets:
                continue
            log = []
            r = fxdata.boss_ribbons(src, bake + ".work/kh2", "roxas", sets["roxas"], lambda t, _s, _t: "fx%d" % t, log.append)
            self.assertEqual((sorted(r), log), ([19, 20], []), bake)
            look = lambda i: [r[i][k] for k in ("blend", "color", "tail", "samples", "segs")]   # noqa: E731
            # KH2's own bytes, 128 = full (7181a1a2); `half` tells the client's material to bring the factor
            self.assertEqual([r[i]["half"] for i in (19, 20)], [True, True])
            self.assertEqual(look(19), [0, [128, 128, 128], [[120, 122, 128, 171], [114, 118, 128, 102], [108, 114, 128, 44]], 8, 64], bake)
            self.assertEqual(look(20), [1, [106, 110, 128], [[76, 70, 104, 187], [66, 50, 82, 122], [56, 34, 60, 60]], 6, 64], bake)
            self.assertEqual([r[i]["look"] for i in (19, 20)], [[[1, 128, 128, 128, 255]], [[1, 106, 110, 128, 255]]], bake)
            near(r[19]["a"], 96, -18.152, -2.730, 0)
            near(r[19]["b"], 96, -82.314, -3.726, 0.060)
            near(r[20]["a"], 107, -29.550, 0, 0)
            near(r[20]["b"], 107, -106.168, 0, 0)
            done += 1
        if not done:
            self.skipTest("no recording of his effects in this bake (Convert-Sora makes it)")
        print("ROXAS ribbons: %d builds equal" % done)

    def test_every_keyblades_trail_has_its_own_strength_and_end(self):
        """W_EX010*.a.us element 10 of all 24, PC = disc: the strength does not change in the window; then 3 or 4 steps, weaker each"""
        got = []
        for bake in filter(None, (BAKE, BAKE_PS2)):
            try:
                src = fxdata.Phf2(os.path.join(bake, "fx", "kh2_fx.bin"))
            except (OSError, ValueError):
                continue
            log, rows = [], {}
            for st, _item, _name in fxdata.KEYBLADES:
                n = "w_ex010.10" if st == "00" else "w_ex010_%s.10" % st
                raw = fxdata.in_extract(bake + ".work/kh2", "obj/W_EX010%s.a.us" % ("" if st == "00" else "_" + st.upper()))
                rows[st] = fxdata.kiseki_program(fxdata.kiseki_table(src, n, lambda i: "", None, log.append), src, n, raw, log.append)
            self.assertEqual(log, [])
            got.append(rows)
        if not got:
            self.skipTest("no recording in this bake")
        self.assertTrue(all({k: (r["color"], r["tail"]) for k, r in g.items()} == {k: (r["color"], r["tail"]) for k, r in got[0].items()} for g in got))
        g = got[0]
        self.assertEqual({k: r["color"][3] for k, r in g.items() if len(r["color"]) > 3},
                         {"30": 159, "50": 257, "80": 257, "a0": 191, "e0": 191, "g0": 223, "h0": 223, "j0": 223, "p0": 199})
        self.assertEqual((g["00"]["color"], g["00"]["tail"]), ([122, 112, 90], [[108, 84, 70, 179], [96, 60, 50, 112], [82, 36, 26, 52]]))
        self.assertTrue(all(3 <= len(r["tail"]) <= 4 and [c[3] for c in r["tail"]] == sorted((c[3] for c in r["tail"]), reverse=True) for r in g.values()))

    def test_every_ribbon_has_its_programs_look(self):
        """all bosses and enemies: each ribbon's own program is what the recording draws, so its colour and strength are KH2's; PC = disc"""
        rows = {}
        for bake in filter(None, (BAKE, BAKE_PS2)):
            try:
                src = fxdata.Phf2(os.path.join(bake, "fx", "kh2_fx.bin"))
            except (OSError, ValueError):
                continue
            log = []
            for name, d in fxdata.boss_sets(src.effects).items():
                for hand in (None, *d["kb"]):
                    for i, r in fxdata.boss_ribbons(src, bake + ".work/kh2", name, d, lambda *_a: "", log.append, hand).items():
                        self.assertIn("look", r, (bake, name, hand, i))
                        rows.setdefault((name, hand, i), []).append(r)
            self.assertEqual([m for m in log if "no ribbons" not in m], [], bake)
        if not rows:
            self.skipTest("no recording in this bake")
        for k, r in rows.items():
            self.assertTrue(all(x == r[0] for x in r), k)
        zero = lambda k: [x[0] for x in rows[k][0]["look"] if x[4] == 0]   # noqa: E731    from when on it is unseen (DATA N_HB630.a.us, B_EX110.a.us)
        if ("sephiroth", None, 7) in rows:
            self.assertEqual([zero(("sephiroth", None, i)) for i in (7, 53, 54)], [[31, 55, 87, 123], [9], [13]])
        if ("axel", None, 2) in rows:
            self.assertEqual([x[0] for x in rows["axel", None, 2][0]["look"]], [1, 11, 13, 15])

    def test_recorded_tails(self):
        """plan 5 Task 3, AFTER the merge: the gen's rows of a PC build with his effects recorded. Every loop has the recording's tail, whether our PS2 player
        found one (paxlife, the rows before the merge: test_effect_elements) or not (a bake made before Tasks 9 / 10: 14, 17, 21, 37, 39).
        Where it did, both agree; in a bake made before Task 8 (no PAX row in the player) the bound loops are 1 GFR off"""
        try:
            with open(os.path.join(BAKE, "fx", "kh2_fx.json"), encoding="utf-8") as f:
                doc = json.load(f)
        except OSError:
            self.skipTest("no effect recording in this bake (Convert-Sora makes it)")
        rec = bossdata.recorded_tails(doc, "bex390")
        if not rec or doc["_meta"]["source"].endswith(bossdata.DISC_PLAYER):
            self.skipTest("no recorded tails of his effects in this bake (a PS2-disc build, or one before plan 5 Task 3)")
        before = {int(k): r for k, r in self.t["fx"]["el"].items()}
        after = bossdata.table(BAKE, "roxas", log=self.log.append)["fx"]["el"]
        print("ROXAS recorded tails: %s" % rec)
        self.assertEqual({i for i, r in after.items() if r["tail_src"] == "rec"}, set(rec))
        for i in (14, 17, 21, 37, 39):
            self.assertEqual((after[i]["tail_src"], after[i]["ps2_missing"]), ("rec", before[i]["ps2_missing"]), i)
            self.assertGreater(after[i]["tail"], 0, i)
        played = {i: before[i]["tail"] for i in rec if before[i]["tail_src"] == "ppp"}
        if played.get(21) in (326, 327):   # a bake whose boss step is older than FX_TAIL_AT (fix round 1): let go at 60, not at 400
            del played[21]
        self.assertEqual({i: (rec[i], n) for i, n in played.items() if abs(rec[i] - n) > 1}, {})

    @unittest.skipUnless(BAKE_PS2, "no second bake (GMODSORA_BAKE_PS2)")
    def test_effect_elements_ps2_equal(self):
        """the disc's B_EX390.a.fm holds the same elements (DATA: research 1.3, life_ps2.txt)"""
        with open(os.path.join(BAKE_PS2, "out", "boss", "roxas", "roxas.json"), encoding="utf-8") as f:
            ps2 = json.load(f)["fx"]["el"]
        if "fade" not in ps2["0"]:
            self.skipTest("old PS2 bake: its element rows have no fade (plan 5 Task 1); run Build-KH2 -PS2Iso again")
        cut = lambda el: {i: [r[k] for k in ("loop", "total", "bone", "off", "se", "fade", "flags")] for i, r in el.items()}   # noqa: E731
        self.assertEqual(len(ps2), 85)
        self.assertEqual(cut(ps2), cut(self.t["fx"]["el"]))

    def test_ai_bytes(self):
        """the AI script: 84,180 bytes (DATA, PC = PS2), the gen string = the bytes"""
        self.assertEqual(len(self.bdx), 84180)
        self.assertEqual(lua_string(self.src, "ai"), self.bdx)


if __name__ == "__main__":
    unittest.main()
