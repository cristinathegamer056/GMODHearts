"""KH2's glow (dk::Glow, D-TOWN-13; the game's side: cl_townglow.lua): which rooms have it, and what in a room does it.

A room: bit 16 of its flags in 03system.bin, part `arif` (EXE; PUBLIC: OpenKH Arif). PC and disc have the same (DATA: 112 of 353 rooms).
In a room: what leaves an alpha above 128 on the screen (EXE, the test 0x3080D): the solid pieces whose corners, by their picture, have more. The
sky's own are told by `times` (picture.py). In the Sandlot the lamps (DATA: 4 pieces, on the day of the Struggle 5).
"""
import struct

SYSTEM = "kh2_first/original/03system.bin"   # in the work folder, from a disc too (the builder needs it for more than this)
GLOW = 16
WORLDS = tuple("zz es tt di hb bb he al mu po lk lm dc wi nm wm ca tr eh".split())   # in the order of KH2's own numbers for its worlds
ROW = 64
MOST = 4096


def on(data, key):
    """True | False | None: it cannot be told (no such file, or a changed one)"""
    try:
        world, room = WORLDS.index(key[:2]), int(key[2:])
        n, = struct.unpack_from("<I", data, 4)
        if data[:4] != b"BAR\x01" or n > MOST:
            return None
        for i in range(n):
            _t, _d, name, at, size = struct.unpack_from("<HH4sII", data, 16 + 16 * i)
            if name != b"arif":
                continue
            b = data[at:at + size]
            _v, worlds = struct.unpack_from("<II", b, 0)
            if len(b) != size or world >= worlds:
                return None
            rooms, first = struct.unpack_from("<HH", b, 8 + 4 * world)
            return bool(struct.unpack_from("<I", b, first + ROW * room)[0] & GLOW) if room < rooms else None
    except (TypeError, ValueError, struct.error):
        pass
    return None


def pieces(chunks, there, alpha):
    """the numbers of the pieces that glow. there = those that are drawn in free play; alpha(piece) -> the greatest of its picture, 255 = once"""
    return [i for i in there if not chunks[i].alpha and not chunks[i].add and float(chunks[i].rgba[..., 3].max()) * alpha(chunks[i]) / 255 > 128.5]
