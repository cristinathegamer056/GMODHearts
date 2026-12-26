"""Made-up moving objects of an area file (BAR parts BOB and out) for the tests of builder/arena/bgobj.py, roombake.py and builder/town/objects.py. No KH2 data."""
import struct

import glassfix as gf

GREY = (64, 64, 64, 128)


def packet(corners, points, colours, counts, mixed=0):
    """one packet of an object's model: glassfix's, and how many points hang on each of its bones, in their order"""
    vif, n, nv = gf.packet(corners, points, colours)[8:], len(corners), len(points)
    counts = list(counts) + [0] * (-len(counts) % 4)
    end = vif.rindex(b"\0\0\0\x14")
    vif = bytearray(vif[:end] + struct.pack("<I", 0x6C000000 | len(counts) // 4 << 16 | 4 + 2 * n + nv) + struct.pack("<%di" % len(counts), *counts))
    vif += bytes(-len(vif) % 16)
    struct.pack_into("<2i", vif, 4 + 4 * 6, 4 + 2 * n + nv, 4 + 2 * n + nv + len(counts) // 4)
    struct.pack_into("<i", vif, 4 + 4 * 10, mixed)
    struct.pack_into("<i", vif, 4 + 4 * 15, len([c for c in counts if c]))
    return bytes(vif)


def flat(x0, z0, x1, z1, y=0.0, colour=GREY, uv=(0, 0, 1, 1)):
    """a level square on one bone"""
    a, b, c, d = uv
    return packet([(a, b, 0, 0x10), (c, b, 1, 0x10), (a, d, 2, 0x20), (c, d, 3, 0x30)], [(x0, y, z0), (x1, y, z0), (x0, y, z1), (x1, y, z1)], [colour] * 4, [4])


def cloth(w, h, colour=GREY, mixed=0):
    """a hanging square: its upper two points on the first bone, the lower two on the second one, each beside its bone's own middle"""
    return packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], [(0, 0, 0), (w, 0, 0), (0, -h, 0), (w, -h, 0)], [colour] * 4, [2, 2], mixed)


BONE = (-1, (1, 1, 1), (0, 0, 0), (0, 0, 0))   # parent, size, turn, place


def model(pieces, bones=(BONE,), kind=3, attr=0):
    """pieces = [(picture, [(packet, [its bones])])]; attr = the piece's own bits, or a list of them"""
    at = 0x20 + 32 * len(pieces)
    skeleton = b"".join(struct.pack("<4i12f", i, p, 0, 0, *s, 0, *r, 0, *t, 0) for i, (p, s, r, t) in enumerate(bones))
    table, body, base = b"", b"", at + len(skeleton)
    for i, (tex, packets) in enumerate(pieces):
        tags = b""
        for vif, on in packets:
            tags += struct.pack("<4I", 3 << 28 | len(vif) // 16, base + len(body), 0, 0)
            tags += b"".join(struct.pack("<4I", 3 << 28 | 4, b, 0x01000101, 0x6C048000) for b in on)
            tags += struct.pack("<4I", 1 << 28, 0, 0x17000000, 0)
            body += vif
        table += struct.pack("<8I", attr if isinstance(attr, int) else attr[i], tex, 0, 0, base + len(body), 0, len(tags) // 16, 0)
        body += tags
    return bytes(0x90) + struct.pack("<4I2H3I", kind, 0, 0, 0, len(bones), len(pieces), at, 0, len(pieces)) + table + skeleton + body


def motion(curves, length, pose=(), bones=1, kind=0, constraints=0):
    """curves = [(bone, channel, [(kind, GFR, value, slope in, slope out)])], pose = [(bone, channel, value)]"""
    keys, nums = b"", {"t": [], "v": [], "s": []}
    table = b""
    for bone, channel, rows in curves:
        table += struct.pack("<HBBH", bone, channel, len(rows), len(keys) // 8)
        for k, t, v, a, b in rows:
            keys += struct.pack("<4H", k | len(nums["t"]) << 2, len(nums["v"]), len(nums["s"]), len(nums["s"]) + 1)
            nums["t"].append(t)
            nums["v"].append(v)
            nums["s"] += [a, b]
    parts = [b"".join(struct.pack("<hhf", *p) for p in pose), table, keys] + [struct.pack("<%df" % len(nums[k]), *nums[k]) for k in "tvs"]
    at, body = [], b""
    for p in parts:
        at.append(0xB0 + len(body))
        body += p + bytes(-len(p) % 4)
    head = bytearray(0xB0)
    struct.pack_into("<I", head, 0, kind)
    struct.pack_into("<2hi", head, 0x10, bones, bones + 1, length)
    struct.pack_into("<3i", head, 0x20, len(nums["t"]), at[0], len(pose))
    struct.pack_into("<2i", head, 0x30, at[1], len(curves))
    struct.pack_into("<4i", head, 0x40, *at[2:])
    struct.pack_into("<i", head, 0x54, constraints)
    return bytes(0x90) + bytes(head) + body


def line(*tv):
    """keys on straight lines: (GFR, value), .."""
    return [(1, t, v, 0, 0) for t, v in tv]


def places(*rows):
    """rows = [(place, turn, size, object, group, motion, start in frames, bits)]"""
    return struct.pack("<2I", 8, 104 * len(rows)) + b"".join(struct.pack("<9f5i", *p, *r, *s, o, g, m, f, look).ljust(104, b"\0") for p, r, s, o, g, m, f, look in rows)


def at(x=0, y=0, z=0, yaw=0, size=(1, 1, 1), model=0, group=0, motion=0, start=0, look=0):
    return (x, y, z), (0, yaw, 0), size, model, group, motion, start, look


def parts(objects, rows):
    """objects = [(model, texture part, [motion])]"""
    out = [(21, b"out", places(*rows))]
    for m, tim, motions in objects:
        out += [(4, b"BOB", m), (7, b"BOB", tim)] + ([(30, b"BOB", gf.bar([(9, b"t_0", x) for x in motions]))] if motions else [])
    return out
