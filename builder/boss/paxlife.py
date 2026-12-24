"""The elements of an object's effect file as a table: how long each lives, where it sits, what it sounds (plan 5 Task 1).

builder/boss/bossbake.py puts elements() into <name>.json "fx"."el"; builder/gmod/bossdata.py hands it on to gen/boss_<name>.lua.

  elements(aus, late=)        {element id: row} of an .a.us / .a.fm (a BAR with a PAX) or of a bare PAX
  ppp_tails(aus, at)          {element id: GFR | None}: only the tails, loop_end sent at GFR `at`
  merge_tails(rows, recorded) new rows with the recorded tails {element id: GFR | None} put over the played ones

A row (GFR = 60 Hz frames, KH cm, rad):
  loop         the DPD effect's flags bit 0 (DATA; EXE render part +0x90: EXE)
  total        the DPD effect's u32 total time T (DATA): T / 0x1000 steps of 30 Hz = x 2 GFR (EXE +0xB0, a step
               every 2.0). A non-loop ends then; a loop only after loop_end
  tail         a loop: GFR from loop_end until its last program is over (EXE: no restart after it). None: not a loop,
               or ppp.py cannot play it
  tail_src     "ppp" = played by ppp.Player (as our notes), "rec" = from a recording, None = no tail
  bound        flags bit 0 (EXE): it follows its bone
  bone         DATA PAX row u16 +6 (0x4000 = the object itself)
  flags        DATA u32 +0x10. Bits 0 + 0x20: it ends when its owner's next motion starts (EXE), by a
               loop_end_kill (0x80) or a fade (0x40) (EXE)
  fade         DATA u8 +5: GFR of that fade (EXE: byte +5 -> the frames of EXE)
  off, rot, scale   DATA 3 x f32 +0x1C, +0x28, +0x34 (EXE copies them into the effect)
  delay        whole GFR nothing is drawn: DATA f32 +0x14, + 0.1 when bound (EXE), rounded up. EXE
               EXE counts it (+0xBC) down by the frame time its 30 Hz step (+0xB0) adds up, so the unit is GFR; the
               first GFR does not count down (EXE sets +0x92 bit 3, EXE clears it): 0.1 = one empty GFR, as
               ppp.Player does
  se           DATA i32 +0x18 = bank x 1000 + cue (EXE splits it so), -1 = none
  ps2_missing  ppp.py cannot play it (ppp.Unsupported): a PS2-disc build has no picture of it yet
"""
import math
import os
import struct
import sys

sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
from gmod import ppp  # noqa: E402

STEP, GFR = 0x1000, 2   # EXE: a time of 0x1000 = one 30 Hz step = 2 GFR
LOOP_END_AT = 60    # ours: the GFR loop_end is sent at when a tail is counted (as the research's life.py)
MOST = 1200         # ours: no element is played longer than this many GFR
BOUND = 1           # PAX flags bit 0 (EXE)
BOUND_PAD = 0.1     # EXE


def _play(effect, head, at):
    """(tail | None, ps2_missing) of one effect: played to its end with its PAX row `head` (a bound one starts 1 GFR late, as in the
    PC recording), a loop let go at GFR `at` of the element"""
    loop, n = effect.flags & 1, 0
    try:
        p = ppp.Player(effect, element=head)
        while n < MOST and p.frame() is not None:
            n += 1
            if loop and n == at:
                p.loop_end()
    except ppp.Unsupported:
        return None, True
    return (n - at if loop and p.ended and n < MOST else None), False


def elements(aus, at=LOOP_END_AT, late=None):
    """late = {element id: GFR}: loops let go there, not at `at`"""
    pax = ppp.Pax(aus)
    out = {}
    for i in sorted(pax.elements):
        head, fx = pax.element(i), pax.effect(i)
        flags, wait, se = struct.unpack_from("<Ifi", head, 0x10)
        v = [round(x, 6) for x in struct.unpack_from("<9f", head, 0x1C)]
        tail, missing = _play(fx, head, (late or {}).get(i, at))
        bound = bool(flags & BOUND)
        out[i] = {"loop": bool(fx.flags & 1), "total": -(-fx.total // STEP) * GFR,
                  "tail": tail, "tail_src": None if tail is None else "ppp",
                  "bound": bound, "bone": struct.unpack_from("<H", head, 6)[0], "flags": flags, "fade": head[5],
                  "off": v[:3], "rot": v[3:6], "scale": v[6:],
                  "delay": math.ceil(ppp.F(wait) + ppp.F(BOUND_PAD if bound else 0)), "se": se, "ps2_missing": missing}
    return out


def ppp_tails(aus, at=LOOP_END_AT):
    return {i: r["tail"] for i, r in elements(aus, at).items()}


def merge_tails(rows, rec_tails):
    """a recorded tail wins over the played one; ids without a number, and elements that do not loop, stay as they are"""
    out = {i: dict(r) for i, r in rows.items()}
    for i, tail in rec_tails.items():
        if tail is not None and out[i]["loop"]:
            out[i].update(tail=tail, tail_src="rec")
    return out
