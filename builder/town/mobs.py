"""KH2's own groups of enemies in an area -> ground.json (bake.py): only where the area has some; for Lua gen/mobs/<area>.lua (gmod/towndata.py). Units and axes of Garry's Mod, the area's own middle.

  mobs   [{id, set, box, more, list}, ..]
     id     KH2's number of the group         set    the list it stands in: b_00, b_10, b_20, b_21. KH2 has one of them on at a time (each program of the area names one)
     box    [x, y, z, yaw, half across, half along, half up, 1 = round]    whose feet are in it makes the group come. As an exit's; the 8th only where it is a cylinder
     more   [box, ..]   the group's other boxes, if it has some
     list   [[kind, x, y, z, yaw, delay], ..]     kind: core/mobrows.lua's name ; its feet (often high over the ground: it drops in) ; delay in KH2's frames of 1/60 s from the group's beginning
Which (DATA .ard, BAR type 12; a row: PUBLIC OpenKH SpawnPoint):
  a group    a row of kind 2 (EXE: while the player is in one of its boxes, EXE lets its things come). Box 0 = a box, 1 = a cylinder of two half widths (EXE,
             EXE)
  the delay  after each one KH2 waits that one's delay before the next (EXE: less by the frame step EXE, which is 1 for 1/60 s)
  waves      byte +0x30 of a thing: a later wave comes when what is left of the ones before costs no more than byte +0x22 of the group (EXE). In these sets none of our kinds is in a
             second wave (DATA), so only a group's first is taken
SETS = the early visits (the user's design, 2026-12-26) and the late one, b_21 (hers, 2026-12-28: one more visit in the turn). The late one is after the days as Roxas:
             core/mobtown.lua story. In the Mansion Foyer b_20 belongs to the last one (DATA .ard "btl"): its name decides.
KINDS = what the mod has; any other thing is left out, and a group with nothing else.
"""
import math
import struct

from arena import kh2map
from town import ground

SETS = ("b_00", "b_10", "b_20", "b_21")
KINDS = {302: "shadow", 318: "dusk", 301: "soldier", 120: "neoshadow",      # DATA 00objentry: M_EX020, M_EX990, M_EX010, M_EX420,
         305: "knight", 317: "creeper", 310: "samurai", 312: "dancer"}              # M_EX760, M_EX880, M_EX910, M_EX930 (no Large Body and no flyer stands in the town)
GROUP = 2
BOXES = (0, 1)


def _rows(b):
    """yields (kind, number, [(object, (x, y, z), turn, delay, wave)], [(shape, (x, y, z), turn, half sizes)])"""
    p = 8
    for _ in range(struct.unpack_from("<i", b, 4)[0] if len(b) >= 8 else 0):
        kind, _f, number, ne, na, nw, nr, ns = struct.unpack_from("<BBhhhhhh", b, p)
        p += 0x2C
        things, boxes = [], []
        for _ in range(ne):
            e = struct.unpack_from("<I6f", b, p)
            things.append((e[0], e[1:4], e[5], struct.unpack_from("<H", b, p + 0x2A)[0], b[p + 0x30]))
            p += 64
        for _ in range(na):
            a = struct.unpack_from("<hh9f", b, p)
            boxes.append((a[0], a[2:5], a[9], a[5:8]))
            p += 64
        for _ in range(nw):
            p += 8 + 12 * struct.unpack_from("<h", b, p + 2)[0]
        p += 16 * nr + 8 * ns
        yield kind, number, things, boxes


def _box(shape, mid, turn, half):
    ground._near(mid, turn, *half)
    if shape not in BOXES or not min(half) > 0:
        raise ValueError("a group's box is none")
    return ground._nums(ground.gmod(mid), math.degrees(turn) % 360, [half[2] / ground.K, half[0] / ground.K, half[1] / ground.K]) + [1] * shape


def _group(name, number, things, boxes):
    """-> (the row | None, how many are left out)"""
    waves = [t[4] for t in things if t[0] in KINDS]
    out, wait = [], 0
    for what, place, turn, delay, wave in things:
        if not waves or wave != min(waves):
            continue
        if what in KINDS:
            ground._near(place, turn)
            out.append([KINDS[what]] + ground._nums(ground.gmod(place), (math.degrees(turn) + 180) % 360) + [wait])
        wait += delay
    if not out:
        return None, len(things)
    row = {"id": number, "set": name, "box": _box(*boxes[0])}
    if boxes[1:]:
        row["more"] = [_box(*b) for b in boxes[1:]]
    return dict(row, list=out), len(things) - len(out)


def table(a, ard, log):
    there, out, less = {n: b for t, n, b in kh2map.parts(ard) if t == 12}, [], 0
    for name in SETS:
        for kind, number, things, boxes in _rows(there.get(name, b"")):
            if kind != GROUP or not things or not boxes:
                continue
            row, n = _group(name, number, things, boxes)
            less += n
            if row:
                out.append(row)
    if less:
        log("enemies: %d groups; %d left out: a kind that the mod has not, or a later wave" % (len(out), less))
    return {"mobs": out} if out else {}
