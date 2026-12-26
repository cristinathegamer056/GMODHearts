"""A made-up KH2 area file for the tests of builder/town: a square room. No KH2 numbers. Lengths in KH2 cm, axes as in the file: x, y DOWN, z."""
import struct

import numpy as np

UP = (0, -1, 0)
R = 508.0       # 200 GMod units: the room goes from -R to R
GROUND, WALL, SHOT, STEP = 0x3F1, 0x172, 0x82, 0x284


def flat(x0, z0, x1, z1, y=0.0):
    """the four corners of a floor, seen from above"""
    return [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)]


def wall(x0, z0, x1, z1, h=508.0):
    return [(x0, 0, z0), (x1, 0, z1), (x1, -h, z1), (x0, -h, z0)]


def room():
    """[(corners, normal, flags, group)]: ground and four walls that look inwards; the last one stands at x = R (GMod: y = -200)"""
    return [(flat(-R, -R, R, R), UP, GROUND, 0), (wall(-R, -R, R, -R), (0, 0, 1), WALL, 0), (wall(-R, R, R, R), (0, 0, -1), WALL, 0),
            (wall(-R, -R, -R, R), (1, 0, 0), WALL, 0), (wall(R, -R, R, R), (-1, 0, 0), WALL, 0)]


def box(x0, z0, x1, z1, h, flag, group=0):
    """a box that stands on the ground: four sides and its top"""
    return [(wall(x0, z0, x1, z0, h), (0, 0, -1), flag, group), (wall(x0, z1, x1, z1, h), (0, 0, 1), flag, group),
            (wall(x0, z0, x0, z1, h), (-1, 0, 0), flag, group), (wall(x1, z0, x1, z1, h), (1, 0, 0), flag, group),
            (flat(x0, z0, x1, z1, -h), UP, flag, group)]


def coct(faces):
    """the collision part: eight tables behind a head of 0x50 bytes. A fifth value of a face = the two bytes it begins with (0)"""
    corners, table, planes, flags, groups, n = b"", b"", b"", b"", b"", 0
    for i, (p, nrm, flag, group, *first) in enumerate(faces):
        corners += b"".join(struct.pack("<4f", *q, 1) for q in p)
        idx = [n + k for k in range(len(p))] + [-1] * (4 - len(p))
        n += len(p)
        table += struct.pack("<8h", *(first or [0]), *idx, i, -1, i)
        planes += struct.pack("<4f", *nrm, -float(np.dot(nrm, p[0])))
        flags += struct.pack("<I", flag)
        groups += struct.pack("<6h4H", 0, 0, 0, 0, 0, 0, i, i + 1, group, 0)
    tables, at, head = [b"", b"", groups, table, corners, planes, b"", flags], 0x50, b""
    for t in tables:
        head += struct.pack("<ii", at, len(t))
        at += len(t)
    return b"COCT" + struct.pack("<3I", 1, 6, 0) + head + b"".join(tables)


def bar(parts):
    """[(type, name, bytes)] -> a BAR file"""
    at, head, body = 16 + 16 * len(parts), b"", b""
    for t, name, b in parts:
        head += struct.pack("<HH4sII", t, 0, name.encode(), at + len(body), len(b))
        body += b
    return b"BAR\x01" + struct.pack("<3I", len(parts), 0, 0) + head + body


def area(body, camera=None, light=None):
    return bar([(6, "ID_t", coct(body)), (11, "CH_t", coct(camera or room())), (15, "COL_", coct(light or room()[:1]))])


def spawns(entries=(), exits=()):
    """the .ard: entries = [(door, x, y, z, yaw)], exits = [(to | (to, the entry there), x, y, z, yaw, half x, half y, half z)]; angles in radians"""
    rows = b""
    for door, x, y, z, yaw in entries:
        e = struct.pack("<i6fBBhiihhhhBB", 0, x, y, z, 0, yaw, 0, 1, door, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        rows += struct.pack("<BBhhhhhh", 0, 0, 0, 1, 0, 0, 0, 0) + bytes(0x2C - 14) + e.ljust(64, b"\0")
    for to, x, y, z, yaw, hx, hy, hz in exits:
        a = struct.pack("<hh9fihBB", 0, 0, x, y, z, hx, hy, hz, 0, yaw, 0, 0, 0, 0, 0)
        head = bytearray(struct.pack("<BBhhhhhh", 1, 0, 0, 0, 1, 0, 0, 0) + bytes(0x2C - 14))
        head[0x1C:0x1E] = to if isinstance(to, tuple) else (to, 0)
        rows += bytes(head) + a.ljust(64, b"\0")
    return bar([(12, "m_00", struct.pack("<ii", 2, len(entries) + len(exits)) + rows)])


# ---- the picture (the model and the texture part are glassfix.py's)
def model(rows, lists):
    """rows as glassfix.model's; lists = [[piece, ..]] of each drawing group"""
    import glassfix
    m = bytearray(glassfix.model(rows))
    at = len(m) - 0x90
    offs, body = b"", b""
    for l in lists:
        offs += struct.pack("<I", at + 4 * len(lists) + len(body))
        body += struct.pack("<%dH" % (len(l) + 1), *l, 0xFFFF)
    struct.pack_into("<H", m, 0xA6, len(lists))
    struct.pack_into("<I", m, 0xA8, at)
    return bytes(m) + offs + body


def doct(flags):
    """BAR type 5: a head of 44 bytes that says where its second table is, then 28 bytes for each drawing group"""
    head = bytearray(b"DOCT" + bytes(40))
    struct.pack_into("<2I", head, 0x1C, 44, 28 * len(flags))
    return bytes(head) + b"".join(struct.pack("<I6f", f, *[0.0] * 6) for f in flags)


def light():
    """BAR type 14: 16 colours, the haze's colour, near, far, two numbers"""
    return struct.pack("<I", 0) + b"".join(bytes((i, 2 * i, 3 * i, 128)) for i in range(16)) + bytes((10, 20, 30, 128)) + struct.pack("<4f", 254, 2540, 100, 200)


def with_picture(rows, lists, flags, images, sky=None, sky1=None, **tim):
    """the made-up room with a picture. sky = (rows, images, scrolls); sky1 = the same for the second one"""
    import glassfix as gf
    s_rows, s_images, s_move = sky or ([(0, 0x4001, gf.quad(-9000, -9000, 9000, 9000, 25400.0))], [np.full((128, 128, 3), 8, np.uint8)], ())
    return gf.bar([(6, b"ID_t", coct(room())), (11, b"CH_t", coct(room())), (15, b"COL_", coct(room()[:1])), (4, b"MAP", model(rows, lists)), (5, b"tt_0", doct(flags)),
                   (7, b"MAP", gf.tim(images, **tim)), (4, b"SK0", gf.model(s_rows)), (7, b"SK0", gf.tim(s_images, s_move))] +
                  ([(4, b"SK1", gf.model(sky1[0])), (7, b"SK1", gf.tim(sky1[1], sky1[2]))] if sky1 else []) + [(14, b"tt_0", light())])
