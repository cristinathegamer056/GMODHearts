"""KH2's two scenes round a fight against a member of the Organization: he comes ("arrive", before the scene at the fight's start) and he goes ("leave", after
the white of his defeat). D-BOSS-604. Event files of the fight's room, DATA ard/us/<room>.ard type 0x16; the records are boss/evcam.py's, and these:

  0x02  s16 at +4, 8 f32 from +8 (x y z .. turn in degrees), s16 whom at -4: where an actor stands (0 he, 1 Sora), KH cm of the room
  0x2C  s16 first, last frame, offset, loop from, loop to (-1 = none), whom, blend, then the motion's name from +18
  0x0D  s16 frame, frame, whom, then the numbers of his parts that are shown from there on (18 numbers and more; a number the body has not says nothing)
  0x0E  s16 frame, frame, u8 whom, u8 how strong he is drawn (128 = full, 0 = not at all: Xaldin's)
  0x09  s16 frame .. : the effect of the event's own PAX: its first record starts it
  0x2A  s16 1, the bank of its sounds (se/se<bank>), the WD of that bank on the disc
  0x2B  s16 n, 0, the sound in that bank, frame: FOOTAGE: laid over it sample by sample, Saix's (sx_ap 145.33, 582.24 s) and Larxene's (ap 155.42, 291.38 s) begin with the event
  0x17  s16 frame .. : the trail over the picture while the camera flies back (GUESS from FOOTAGE: the first and the last of them are its two ends)

  files(name)                 what he needs of the player's KH2 (paths below original/)
  bake(name, find, base) -> {"arrive", "leave", "row"}, mset     base = his motion set; mset = the same with his two motions of these scenes behind his own
  A table: {len (GFR), shots, fades (evcam.parse; the camera in the ROOM's own numbers), mark = [x, z, degrees] where Sora stands in them, apart = cm between the two,
            him, sora = [[GFR, slot | name, offset (GFR), loop from, to (GFR) | -1, -1, blend (GFR)]], seen = [[GFR, hide]] (core/bossdraw.lua's number: 1 = all of him),
            fx = [GFR, x, z, scale, turn]: the cubes, from him (+x his right, +z ahead of him), smear = [GFR, GFR] | none,
            se = [GFR, KH2 sound id] | none: all that is heard in it but the song, one clip}
"""
import math
import os
import struct
import sys

sys.path[:0] = [os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), *p)) for p in ((os.pardir,), (os.pardir, "sorabuild", "sounds", "mine"))]
import kh2bin  # noqa: E402
from boss import evcam  # noqa: E402

GFR = evcam.GFR
T_PLACE, T_MOTION, T_PARTS, T_ALPHA, T_FX, T_SMEAR, T_EVENT, T_BANK, T_SE = 0x02, 0x2C, 0x0D, 0x0E, 0x09, 0x17, 0x16, 0x2A, 0x2B
HIM, SORA = 0, 1
MOTIONS = ("EEX00010C", "EEX00020A")          # he stands; what he does with his weapon
SORA_MOTIONS = ("EEX00001C", "EEX00016A")     # gesture/roster.py SCENE: they are in Sora's own models
ROWS = {   # name: (room, arrive, leave, his folder of motions)
    "saix": ("eh15", "eh_event_607", "eh_event_608", "b_ex160"), "xaldin": ("bb15", "bb_event_301", "bb_event_302", "b_ex130"),
    "xigbar": ("eh10", "eh_event_605", "eh_event_606", "b_ex140"), "larxene": ("hb33", "hb_event_739", "hb_event_740", "b_ex400")}
CUBES = "event/effect/eh_event_607.pax"       # the picture of all eight: the same but for its place and size (compared corner by corner: 5e-5)
BANK = 3315                                   # the sounds of all scenes of this kind; CUES: his two in it (arrive, leave), as his events say (test_boss_scenes.py)
CUES = {"saix": (241, 251), "xaldin": (161, 171), "xigbar": (141, 151), "larxene": (341, 351)}
FX = 250                                      # its number among a boss's effects (ours: no file has so many)
FX_NAME, FX_PACK = "bossscene.0", "bossscene"


def files(name):
    room, come, go, d = ROWS[name]
    return ["ard/us/%s.ard" % room] + ["anm/fm/ex/%s/%s.anb" % (d, m) for m in MOTIONS] + ["event/effect/%s.pax" % e for e in (come, go)]


def _text(rec, at):
    return rec[at:].split(b"\0")[0].decode("latin-1").rsplit("/", 1)[-1]


def hide(shown):
    """the numbers of the parts that are shown -> core/bossdraw.lua's: 0, a bit 2^(n + 1) for each part that is not, or 1 = all of him (part 0 is his body)"""
    if 0 not in shown:
        return 1
    return sum(2 ** (n + 1) for n in range(min(max(shown) + 1, 29)) if n not in shown)


def scene(event, slots):
    """one event file -> its table; slots = {his motion's name: its slot}"""
    out = evcam.parse(event)
    if out is None or len(out["shots"]) != 1:
        raise ValueError("not one camera")
    at, him, sora, seen, fx, smear, bank, se = {}, [], [], [], [], [], [], []
    for kind, r in evcam.records(event):
        if kind == T_PLACE:
            v = struct.unpack_from("<8f", r, 8)
            at[struct.unpack_from("<h", r, len(r) - 4)[0]] = v
        elif kind == T_MOTION:
            first, _last, off, a, b, whom, blend = struct.unpack_from("<7h", r, 4)
            row = [first * GFR, _text(r, 18), off * GFR, a * GFR if a >= 0 else -1, b * GFR if b >= 0 else -1, blend * GFR]
            if whom == HIM:
                him.append([row[0], slots[row[1]]] + row[2:])
            elif whom == SORA:
                if row[1] not in SORA_MOTIONS:
                    raise ValueError("Sora's motion %s" % row[1])
                sora.append(row)
        elif kind == T_PARTS:
            f, _g, whom, *shown = struct.unpack_from("<%dh" % ((len(r) - 4) // 2), r, 4)
            if whom == HIM:
                seen.append([f * GFR, hide(shown)])
        elif kind == T_ALPHA:
            f, _g, whom, a = struct.unpack_from("<2h2B", r, 4)
            if whom == HIM:
                seen.append([f * GFR, 0 if a else 1])
        elif kind == T_FX:
            fx.append(struct.unpack_from("<h", r, 4)[0] * GFR)
        elif kind == T_SMEAR:
            smear.append(struct.unpack_from("<h", r, 4)[0] * GFR)
        elif kind == T_BANK:
            bank.append(struct.unpack_from("<h", r, 6)[0])
        elif kind == T_SE:
            se.append(struct.unpack_from("<2h", r, 8))
    if not (HIM in at and SORA in at and him and sora and fx):
        raise ValueError("no place, motion or effect")
    place = {k: (v[0], v[2], v[YAW]) for k, v in at.items()}
    sx, sz, _yaw = place[SORA]
    out.update(mark=[round(sx, 4), round(-sz, 4), round(180.0 - _yaw, 4)], him=sorted(him), sora=sorted(sora), seen=sorted(seen), fx=[min(fx)], apart=round(math.hypot(sx - place[HIM][0], sz - place[HIM][1]), 3))
    if smear:
        out["smear"] = [min(smear), max(smear)]
    if len(bank) == len(se) == 1:
        out["se"] = [se[0][1] * GFR, bank[0] * 1000 + se[0][0]]
    del out["on"], out["ease"]
    return out, place[HIM]


# mark: in the camera's own axes. boss/evcam.py turns y and z over (the files have y down), so a place's z too, and with it the way he looks: seen in the first pictures
# made of it, where Sora stood in the boss's place (FOOTAGE sx_ap 152: Sora near, Saix far)
YAW = 4       # of a place's eight numbers (x, y, z, then the turn about x, y, z)


def cube_row(pax):
    """the row of the cubes' effect as builder/boss/paxlife.py makes them, at the middle and at size 1: where and how large it is, is said when it starts"""
    from boss import paxlife
    return dict(paxlife.elements(pax)[0], off=[0.0, 0.0, 0.0], scale=[1.0, 1.0, 1.0], ps2_missing=False)


def cubes(pax, him):
    """[x, z, scale, turn] of an event's effect, from him"""
    from boss import paxlife
    row = paxlife.elements(pax)[0]
    x, z, yaw = row["off"][0] - him[0], row["off"][2] - him[1], math.radians(him[2])
    if len({round(s, 3) for s in row["scale"]}) != 1:
        raise ValueError("the effect is not as wide as it is high")
    return [round(math.cos(yaw) * x - math.sin(yaw) * z, 3), round(math.sin(yaw) * x + math.cos(yaw) * z, 3), round(row["scale"][0], 4), round(-yaw, 6)]


def joined(mset, more):
    """a motion set with more motions (their files) behind its own -> bytes, the first one's slot"""
    n = struct.unpack_from("<I", mset, 4)[0]
    push = 16 * len(more)
    push += -push % 16
    dirs = b"".join(mset[16 + 16 * i:24 + 16 * i] + struct.pack("<II", o + push, s) for i in range(n) for o, s in [struct.unpack_from("<II", mset, 24 + 16 * i)])
    body, new = mset[16 + 16 * n:], b""
    for k, b in enumerate(more):
        body += b"\0" * (-len(body) % 16)
        new += struct.pack("<HH4sII", kh2bin.T_ANB, 0, b"SC%02d" % k, 16 + 16 * n + push + len(body), len(b))
        body += b
    return mset[:4] + struct.pack("<I", n + len(more)) + mset[8:16] + dirs + new + body, n


def bake(name, find, base):
    """find(path) -> bytes | None; -> {"arrive", "leave", "row" (cube_row)}, the motion set. (None, None): he has no such scenes, or something of them is missing or not KH2's (said in one line): he comes and goes as before"""
    if name not in ROWS:
        return None, None
    got = {f: find(f) for f in files(name)}
    gone = [f for f, b in got.items() if b is None]
    if gone:
        print("boss %s: no arrival and no farewell: not there: %s" % (name, " ".join(gone)))
        return None, None
    ard, m1, m2, *pax = got.values()
    try:
        mset, n = joined(base, [m1, m2])
        slots, out = {MOTIONS[0]: n, MOTIONS[1]: n + 1}, {}
        bar = kh2bin.bar(ard)
        for key, ev, p in zip(("arrive", "leave"), ROWS[name][1:3], pax):
            e = next((x for t, _nm, x in bar if t == T_EVENT and evcam.name(x) == ev), None)
            if e is None:
                raise ValueError("no event %s" % ev)
            t, him = scene(e, slots)
            t["fx"] += cubes(p, him)
            out[key], out["row"] = t, cube_row(p)
    except (ValueError, KeyError, IndexError, struct.error) as err:
        print("WARNING boss %s: no arrival and no farewell: %s: %s" % (name, type(err).__name__, err))
        return None, None
    return out, mset
