"""The things of their own in a KH2 area file (map/<area>.map): models with bones, their motions, their places. The same bytes on PC and disc. No axes are
turned here: roombake.py (the fans over Axel's room) and town/objects.py do that.

  objects(map file)     [Thing(model, tim, motions)]: the bytes of each (BAR parts "BOB", types 4, 7, 30; a thing without motions: [])
  places(part)          [Place(at, turn, size, model, group, motion, start, look)] of the part of type 21
  model(part)           Model(pieces, bones)    Piece(tex, pos (n, 3, 3), uv (n, 3, 2), rgba (n, 3, 4), bone (n, 3), clear, add, scroll): each corner in the axes of the
                                                one bone it hangs on; clear = see-through, add = its light is added, scroll = its picture's movement as in kh2map.py
                                                Bone(parent or -1, rest: nine numbers: size, turn, place by x, y, z)
  motion(b, bones)      Motion(length in GFR, pose {(bone, channel): value}, curves {(bone, channel): [(kind, GFR, value, slope in, slope out)]})
                        channel 0 to 2 size, 3 to 5 turn, 6 to 8 place; kind (of the key before) 0 holds, 1 line, 2 Hermite, slopes a GFR
What is not known is a ValueError: the caller leaves that thing out.

A place: EXE reads a row as 9f 5i 12f, EXE use it: place, turn, size; then model, the group (it stands in the area while the
  bit of that number is set in the same mask that shows the drawing groups, town/areas.py; 0 is always set, DATA), the motion (-1 none), the frame of 1/30 s it
  starts at, two bits (`look`): 1 = Sora is seen through it when it stands before him (EXE; larxeneroom.py spots); 2 = it has the area's colour that a figure at its place would have (EXE). x, y DOWN, z: a model's own y is UP and its z the other way round (DATA map/tt05.map: only so do
  the cloths hang at their poles; map/tt04.map: and the trains stand on their rails all the way, their motion once on top of the place).
The motion runs round: its length is taken off when it is over, whatever the motion's own head says about its end (EXE).
A bone: size, then turned about x, y, z, then moved, then its parent (as Sora's: sorabuild/cs/sorabake).
Layout: PUBLIC (OpenKH ModelSkeletal, Motion). Model: head at 0x90: u32 kind (3), at 0x10 u16 bones, u16 pictures, u32 where the bones are, u32 -, u32 pieces;
  a piece = 32 bytes: u32 bits, picture, -, -, where its chain is, -, how many tags it has. The chain: a packet, its bones' matrices, a start, again.
  Its bits (EXE, the pass that draws them): 0 see-through pass (without: solid), 21 only there, 22 to 26 its picture's movement (n = UVSC n - 1), 27 added
  light, 28 takes light away, 29 a picture that goes by the direction of the eye. First all solid pieces of the area and its things are drawn, then the
  see-through ones, the area's before the things' (EXE), a model's in the file's order.
  In a packet [1] = corners, where, where the numbers of points a bone are, -; [2] third = points on more than one bone; [3] fourth = how many bones; else kh2map.py
"""
import struct
from collections import namedtuple

import numpy as np

from arena import kh2map

HEAD = kh2map.HEAD
Thing = namedtuple("Thing", "model tim motions first")   # first: the number of its first picture's file on the PC
Place = namedtuple("Place", "at turn size model group motion start look", defaults=(0,))
Model = namedtuple("Model", "pieces bones")
Piece = namedtuple("Piece", "tex pos uv rgba bone clear add scroll", defaults=(False, False, 0))
Bone = namedtuple("Bone", "parent rest")
Motion = namedtuple("Motion", "length pose curves")
ROW = 104
MOST_BONES, MOST_PIECES, MOST_TAGS, MOST_KEYS = 64, 256, 4096, 4096   # ours (the largest here: 5, 9, 30, 33)


def objects(data):
    out, first = [], 0
    for kind, name, b in kh2map.parts(data):
        if name == "BOB":
            if kind == 4:
                out.append([b, None, [], 0])
            elif out and kind == 7:
                out[-1][1], out[-1][3] = b, first
            elif out and kind == 30:
                out[-1][2] = [m for _, _, m in kh2map.parts(b)] if b else []   # DATA: four areas of the town have a part without a byte
        if kind == 7 and len(b) >= 16:
            first += kh2map.files(b)[1]
    return [Thing(*o) for o in out]


def places(part):
    at, size = struct.unpack_from("<2I", part)
    out = []
    for o in range(at, at + size // ROW * ROW, ROW):
        v, n = struct.unpack_from("<9f", part, o), struct.unpack_from("<5i", part, o + 36)
        if not np.isfinite(v).all():
            raise ValueError("a place that is no number")
        out.append(Place(v[:3], v[3:6], v[6:], *n[:3], 2 * n[3], n[4]))
    return out


def _packets(m, at, tags):
    """the chain -> [(packet, [its bones])]"""
    out, packet, on = [], None, []
    if not 0 < tags <= MOST_TAGS:
        raise ValueError("a model's piece with %d tags" % tags)
    for k in range(tags):
        tag, to, a, b = struct.unpack_from("<4I", m, at + 16 * k)
        size, kind = 16 * (tag & 0xFFFF), tag >> 28 & 7
        if kind == 3 and not a and not b and packet is None:
            packet = m[HEAD + to:HEAD + to + size]
            if len(packet) != size:
                raise ValueError("a model packet is cut off")
        elif kind == 3 and size == 64 and b >> 24 == 0x6C and packet is not None:
            on.append(to)
        elif kind == 1 and size == 0 and packet is not None:
            out.append((packet, on))
            packet, on = None, []
        else:
            raise ValueError("a model packet of another kind")
    if packet is not None:
        raise ValueError("a model packet without its start")
    return out


def _piece(tex, packets, bones):
    got = []
    for packet, on in packets:
        mem, = kh2map._memory(packet + struct.pack("<I", 0x14 << 24))
        pts, which, uv, rgba = kh2map.corners(mem)
        n, at = int(mem[3, 3]), int(mem[1, 2])
        if n != len(on) or n < 1 or mem[2, 2] or not 0 <= at <= at + (n + 3) // 4 <= 1024 or max(on) >= bones:
            raise ValueError("a model whose corners hang on their bones in another way")
        counts = mem[at:at + (n + 3) // 4].reshape(-1)[:n]
        if counts.min() < 0 or counts.sum() != len(pts):
            raise ValueError("a model with points on no bone")
        got.append((pts[which].astype(np.float64), uv, rgba, np.repeat(on, counts)[which]))
    return Piece(tex, *(np.concatenate(x) for x in zip(*got)))


def model(m):
    kind, n, _, at, _, pieces = struct.unpack_from("<I12x2H3I", m, HEAD)
    if kind != 3 or not 0 < n <= MOST_BONES or not 0 < pieces <= MOST_PIECES:
        raise ValueError("a model of another kind (%d, %d bones, %d pieces)" % (kind, n, pieces))
    bones = []
    for i in range(n):
        parent, v = struct.unpack_from("<i", m, HEAD + at + 64 * i + 4)[0], struct.unpack_from("<12f", m, HEAD + at + 64 * i + 16)
        if not -1 <= parent < i or not np.isfinite(v).all():
            raise ValueError("a bone that hangs on none before it")
        bones.append(Bone(parent, v[0:3] + v[4:7] + v[8:11]))
    out = []
    for i in range(pieces):
        attr, tex, _, _, chain, _, tags = struct.unpack_from("<7I", m, HEAD + 0x20 + 32 * i)
        clear = bool(attr & 1)
        if clear and not attr >> 21 & 1 or attr >> 28 & 3:
            raise ValueError("a model's piece that is drawn in another way (0x%x)" % attr)
        out.append(_piece(tex, _packets(m, HEAD + chain, tags), n)._replace(clear=clear, add=bool(attr >> 27 & 1), scroll=attr >> 22 & 31))
    return Model(out, bones)


def motion(b, bones):
    u32 = lambda o: struct.unpack_from("<I", b, HEAD + o)[0]   # noqa: E731
    n, = struct.unpack_from("<h", b, HEAD + 0x10)
    if u32(0) or n != bones:
        raise ValueError("a motion of another kind (%d, %d bones)" % (u32(0), n))
    if u32(0x54) or u32(0x64):   # (curves of the helpers for them (0x38) move nothing then: DATA, they are the bone's own once more)
        raise ValueError("a motion with rules between its bones")
    length = u32(0x14)
    if not 0 < length < 1 << 24:
        raise ValueError("a motion without a length")
    num = lambda o, k: struct.unpack_from("<f", b, HEAD + u32(o) + 4 * k)[0]   # noqa: E731
    pose, curves, open_ = {}, {}, []

    def known(bone, channel):
        if not 0 <= bone < bones or not 0 <= channel < 9 or (bone, channel) in curves:
            raise ValueError("a motion with other curves (bone %d, %d)" % (bone, channel))
        return bone, channel
    for i in range(u32(0x28)):
        bone, channel, v = struct.unpack_from("<hhf", b, HEAD + u32(0x24) + 8 * i)
        pose[known(bone, channel)] = v
    for i in range(u32(0x34)):
        bone, channel, count, first = struct.unpack_from("<HBBH", b, HEAD + u32(0x30) + 6 * i)
        rows = [struct.unpack_from("<4H", b, HEAD + u32(0x40) + 8 * (first + k)) for k in range(count)]
        keys = [(t & 3, num(0x44, t >> 2), num(0x48, v), num(0x4C, x), num(0x4C, y)) for t, v, x, y in rows]
        if not keys or max(k[0] for k in keys) > 2 or not all(k[1] < l[1] for k, l in zip(keys, keys[1:])):
            raise ValueError("a motion with keys of another kind")
        curves[known(bone, channel & 15)] = keys
        if channel >> 4 and not (keys[0][1] <= 0 and keys[-1][1] >= length):   # bits 4 to 7: what comes before the first key and after the last (PUBLIC)
            open_.append(channel)
    if open_:
        raise ValueError("a motion that goes on past its keys (0x%x)" % open_[0])
    if sum(map(len, curves.values())) > MOST_KEYS or not np.isfinite([*pose.values(), *(x for k in curves.values() for r in k for x in r)]).all():
        raise ValueError("a motion that is no number, or far too long")
    return Motion(length, pose, curves)
