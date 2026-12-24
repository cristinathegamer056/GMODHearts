"""A KH2 room file (map/<room>.map, a BAR) as numbers: its background models and their pictures. The same bytes on PC and on the PS2 disc.

  parts(data)                  [(type, name, bytes)] of the BAR
  chunks(model, u)             a background model (BAR type 4, model type 2) -> [Chunk]: tex, flags and triangles
  pictures(tim)                the PS2 pictures of a texture part (BAR type 7) -> [(h, w, 4) uint8 RGBA, alpha 0..255]
  areas(tim)                   [Area at, size, turn] for each picture: the part of it that is used (0..1 of its sides) and whether it goes round there
  scrolls(tim)                 {number: (u, v)} the picture's own movement, textures per GFR (1/60 s)

Layout: PUBLIC (OpenKH ModelBackground, ModelTexture; the PS2's VIF and GS manuals), checked on map/eh21.map. EXE = the Steam build's KH2 exe.
  model     head at 0x90: i32 type (2), sub, attr, next, i32 n chunks, u16 n pictures; chunks from 0xB0, 16 bytes: u32 packet, u32 picture, u32, u32 flags
  flags     bit 0 no shadow, 1..5 picture movement (n = UVSC n - 1, 0 = still), 6 added light, 7 takes away, 8 see-through, 10..14 order, 16.. triangles
  packet    a VIF chain; what it unpacks: [1] = n corners, where; [2] = n colours, where; [3] = n points, where. A corner = u, v (4096 = 1), its
            point, 0x10 = only the next corner / 0x20 / 0x30 = a triangle with the two before it (0x30 the other way round)
  points    f32 cm, x LEFT, y UP, z forward (the fight's own space has x right, y down, z the same). Checked: at the fight's start Sora stands at z -180, Roxas
            at 170 (DATA ard/eh21.ard, there with the other sign), and the video shows them so on the picture
  colours   128 = the picture as it is; alpha 128 = full
  areas     the GS register CLAMP_1 (0x08) of each picture: kind 0 round, 1 stops (both the whole picture), 2 stops at min..max, 3 goes round in
            mask + 1 pixels from `fix` on; two bits and ten a side. The PC's HD files hold that part only (tt20: a 4 x 4 sheet in several files)
  UVSC      u32 number, f32 u, f32 v: added each GFR, 2^28 = once round (EXE)
"""
import struct
from collections import namedtuple

import numpy as np

HEAD, CHUNKS = 0x90, 0xB0
Chunk = namedtuple("Chunk", "tex scroll add sub alpha order pos uv rgba")   # pos (n, 3, 3) f32 cm, uv (n, 3, 2), rgba (n, 3, 4) 0..255 (128 = 1)
Area = namedtuple("Area", "at size turn")
MAX_CHUNKS, MAX_PIC = 20000, 1024
MAX_SCROLL = 31   # five bits name one in a model's piece


def parts(data):
    if data[:4] != b"BAR\x01":
        raise ValueError("not a BAR file")
    out = []
    for i in range(struct.unpack_from("<I", data, 4)[0]):
        t, _, name, off, size = struct.unpack_from("<HH4sII", data, 16 + 16 * i)
        if off + size > len(data):
            raise ValueError("a part of the BAR lies outside the file")
        out.append((t, name.rstrip(b"\0").decode("latin-1"), data[off:off + size]))
    return out


# ---- the model
def _chain(m, at):
    """the bytes a DMA chain hands to the VIF"""
    out = []
    while at + 16 <= len(m):
        tag, = struct.unpack_from("<I", m, at)
        size = 16 * (tag & 0xFFFF)
        out += [m[at + 8:at + 16], m[at + 16:at + 16 + size]]
        at += 16 + size
        if tag >> 28 & 7 in (0, 6, 7):   # refe, ret, end
            return b"".join(out)
    raise ValueError("a model packet has no end")


_KIND = {0: ("<i4", "<i4", 4), 1: ("<i2", "<u2", 2), 2: ("i1", "u1", 1)}


def _memory(d):
    """the VU memory (1024 x 4 words) at every start of the program: only what these models use (unpack of 32 / 16 / 8 bit, a write mask)"""
    out, mem, mask, i = [], None, 0, 0
    while i + 4 <= len(d):
        code, = struct.unpack_from("<I", d, i)
        cmd, num, imm = code >> 24 & 0x7F, code >> 16 & 0xFF or 256, code & 0xFFFF
        i += 4
        if cmd == 0x20:
            mask, = struct.unpack_from("<I", d, i)
            i += 4
        elif cmd in (0x30, 0x31):
            i += 16
        elif cmd in (0x14, 0x15, 0x17):
            if mem is not None:
                out.append(mem)
            mem = None
        elif cmd >= 0x60:
            wide, bits = (cmd >> 2 & 3) + 1, cmd & 3
            if bits not in _KIND:
                raise ValueError("a model packet unpacks 5-bit colours")
            signed, plain, size = _KIND[bits]
            n = num * wide
            v = np.frombuffer(d, plain if imm & 0x4000 else signed, n, i).astype(np.int64).reshape(num, wide)
            i = i + n * size + 3 & ~3
            v = {1: lambda: np.repeat(v, 4, 1), 2: lambda: np.tile(v, 2), 3: lambda: np.c_[v, np.zeros(num, np.int64)], 4: lambda: v}[wide]()
            mem = np.zeros((1024, 4), np.int64) if mem is None else mem
            rows = (imm & 0x3FF) + np.arange(num) & 1023
            for k in range(4):
                if not (cmd & 0x10 and mask >> 2 * k & 3):
                    mem[rows, k] = v[:, k]
        elif cmd not in (0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x10, 0x11, 0x13):
            raise ValueError("a model packet has the command 0x%02x" % cmd)
    if mem is not None:
        raise ValueError("a model packet ends without its start")
    return out


def _triangles(mem):
    (n, at), (nc, cat), (nv, vat) = mem[1, :2], mem[2, :2], mem[3, :2]
    if not (0 < n <= 1024 and 0 < nv and max(at + n, cat + nc, vat + nv) <= 1024 and nc in (0, n)):
        raise ValueError("a model packet with odd counts")
    corner = mem[at:at + n]
    pts = np.frombuffer(mem[vat:vat + nv, :3].astype("<i4").tobytes(), "<f4").reshape(-1, 3)
    if corner[:, 2].min() < 0 or corner[:, 2].max() >= nv or not np.isfinite(pts).all():
        raise ValueError("a model packet names a point it does not have")
    col = mem[cat:cat + n] & 255 if nc else np.full((n, 4), 128)
    last = np.arange(2, n)
    kind = corner[2:, 3] & 0x30
    last, turn = last[kind != 0x10], kind[kind != 0x10] == 0x30
    ix = np.c_[last - 2, np.where(turn, last, last - 1), np.where(turn, last - 1, last)]
    return pts[corner[ix, 2]], corner[ix][:, :, :2] / 4096.0, col[ix]


def chunks(m):
    if len(m) < CHUNKS or struct.unpack_from("<I", m, HEAD)[0] != 2:
        raise ValueError("not a background model")
    n, = struct.unpack_from("<I", m, HEAD + 16)
    if not 0 < n <= MAX_CHUNKS or CHUNKS + 16 * n > len(m):
        raise ValueError("a background model of %d pieces" % n)
    out = []
    for i in range(n):
        at, tex, _, f = struct.unpack_from("<4I", m, CHUNKS + 16 * i)
        got = [_triangles(x) for x in _memory(_chain(m, HEAD + at))]
        pos, uv, rgba = (np.concatenate(x) for x in zip(*got))
        out.append(Chunk(tex, f >> 1 & 31, bool(f & 0x40), bool(f & 0x80), bool(f & 0x100), f >> 10 & 31, pos, uv, rgba))
    return out


# ---- the pictures: 8 or 4 bit with palettes, sent as if they were 32 bit (hud/disc.py has the order)
_BLOCK = (0, 1, 4, 5, 16, 17, 20, 21, 2, 3, 6, 7, 18, 19, 22, 23, 8, 9, 12, 13, 24, 25, 28, 29, 10, 11, 14, 15, 26, 27, 30, 31)
_CSM1 = np.array([i & 0xE7 | (i & 8) << 1 | (i & 16) >> 1 for i in range(256)])


def _regs(t, at, size):
    """the GS registers written in t[at:at + size]: {address: value}"""
    return {a: v for v, a in (struct.unpack_from("<QQ", t, o) for o in range(at, at + size, 16)) if a in (0x06, 0x08, 0x50, 0x52)}


def _colours(clut, block, first, count):
    """a palette that starts `block` blocks into the colour area, from its entry `first` on -> (count, 4)"""
    pal = np.zeros((16, 16, 4), np.uint8)
    for j in range(4):
        page, b = divmod(block + j, 32)
        k = _BLOCK.index(b)
        y, x = page * 32 + k // 8 * 8, k % 8 * 8
        got = clut[y:y + 8, x:x + 8]
        pal[j // 2 * 8:j // 2 * 8 + got.shape[0], j % 2 * 8:j % 2 * 8 + 8] = got
    return pal.reshape(256, 4)[_CSM1][first:first + count]


def pictures(t):
    from hud import disc
    n, o_index, o_send, o_reg, _, o_colour = (struct.unpack_from("<I", t, o)[0] for o in (12, 16, 20, 24, 28, 32))
    if not 0 < n < 256:
        raise ValueError("a texture part of %d pictures" % n)
    send = _regs(t, o_send, 0x90)
    base, wide, high = send[0x50] >> 32 & 0x3FFF, send[0x52] & 0xFFF, send[0x52] >> 32 & 0xFFF
    raw = t[o_colour:o_colour + wide * high * 4]
    clut = np.frombuffer(raw + bytes(wide * high * 4 - len(raw)), np.uint8).reshape(high, wide, 4)   # (the last page is not full in the file)
    out = []
    for k in range(n):
        at = o_send + 0x90 * (t[o_index + k] + 1)
        size, data = _regs(t, at, 0x90)[0x52], struct.unpack_from("<I", t, at + 0x74)[0]
        tex0 = _regs(t, o_reg + 0xA0 * k, 0xA0)[0x06]
        kind, w, h, cbp, csa = tex0 >> 20 & 63, 1 << (tex0 >> 26 & 15), 1 << (tex0 >> 30 & 15), tex0 >> 37 & 0x3FFF, tex0 >> 56 & 31
        if kind not in (0x13, 0x14) or max(w, h) > MAX_PIC:
            raise ValueError("picture %d: kind 0x%x, %d x %d" % (k, kind, w, h))
        body = np.frombuffer(t, np.uint8, (size & 0xFFF) * (size >> 32 & 0xFFF) * 4, data)
        if kind == 0x14:
            body = np.stack([body & 15, body >> 4], 1).reshape(-1)
        if body.size < w * h:
            raise ValueError("picture %d: %d of %d pixels" % (k, body.size, w * h))
        px = body[np.asarray(disc._swizzle8(w, h) if kind == 0x13 else disc._swizzle4(w, h))]
        pal = _colours(clut, cbp - base, csa * 16, 16 if kind == 0x14 else 256)
        rgba = pal[px].reshape(h, w, 4).copy()
        rgba[..., 3] = np.minimum(rgba[..., 3].astype(int) * 255 // 128, 255)
        out.append(rgba)
    return out


def areas(t):
    n, o_reg = struct.unpack_from("<I", t, 12)[0], struct.unpack_from("<I", t, 24)[0]
    if not 0 < n < 256:
        raise ValueError("a texture part of %d pictures" % n)
    out = []
    for k in range(n):
        r = _regs(t, o_reg + 0xA0 * k, 0xA0)
        tex0, clamp, got = r[0x06], r.get(0x08, 0), []
        for i in (0, 1):
            side = 1 << (tex0 >> 26 + 4 * i & 15)
            kind, a, b = clamp >> 2 * i & 3, clamp >> 4 + 20 * i & 1023, clamp >> 14 + 20 * i & 1023
            at, size = {2: (a, b + 1 - a), 3: (b, a + 1)}.get(kind, (0, side))
            if size <= 0 or at + size > side:
                raise ValueError("picture %d uses %d from %d on, of %d" % (k, size, at, side))
            got.append((at / side, size / side, kind in (0, 3)))
        out.append(Area(*zip(*got)))
    return out


def scrolls(t):
    out, at = {}, t.find(b"UVSC")
    while at >= 0:
        n, u, v = struct.unpack_from("<Iff", t, at + 8)
        if n <= MAX_SCROLL:   # else the four letters are a picture's own bytes (tt20 has them once)
            out[n] = (u / 2 ** 28, v / 2 ** 28)
        at = t.find(b"UVSC", at + 4)
    return out
