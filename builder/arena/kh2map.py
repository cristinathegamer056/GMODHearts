"""A KH2 room file (map/<room>.map, a BAR) as numbers: its background models and their pictures. The same bytes on PC and on the PS2 disc.

  parts(data)                  [(type, name, bytes)] of the BAR
  chunks(model, u)             a background model (BAR type 4, model type 2) -> [Chunk]: tex, flags and triangles
  pictures(tim)                the PS2 pictures of a texture part (BAR type 7) -> [(h, w, 4) uint8 RGBA, alpha 0..255]
  areas(tim)                   [Area at, size, turn] for each picture: the part of it that is used (0..1 of its sides) and whether it goes round there
  files(tim)                   the numbers of the PC's bigger pictures, counted from this part's first, and how many it has
  scrolls(tim)                 {number: (u, v)} the picture's own movement, textures per GFR (1/60 s)
  films(tim, log)              {picture: Film at (x, y), frames (n, h, w, 4) uint8 as pictures(), play [(frame | None = the picture as it is, GFR), ..]}: pictures with frames, round and
                               round. One that does not simply go round is left out: it stands still, one line

Layout: PUBLIC (OpenKH ModelBackground, ModelTexture; the PS2's VIF and GS manuals), checked on map/eh21.map. EXE = the Steam build's KH2 exe.
  model     head at 0x90: i32 type (2), sub, attr, next, i32 n chunks, u16 n pictures; chunks from 0xB0, 16 bytes: u32 packet, u16 picture, u16 (bit 0:
            shine on glass, its picture goes by the direction of the eye: EXE; one piece in tt08, more in tt00, 01, 15, 16; read as a still picture. The PC version seems to show it so too: it turns
            the pieces into corners with the file's own u, v (EXE), and its vertex programs for such corners know no direction of the eye. Not seen in the game), u32,
            u32 flags
  flags     bit 0 no shadow, 1..5 picture movement (n = UVSC n - 1, 0 = still), 6 added light, 7 takes away, 8 see-through, 10..14 order, 16.. triangles
  packet    a VIF chain; what it unpacks: [1] = n corners, where; [2] = n colours, where; [3] = n points, where. A corner = u, v (4096 = 1), its
            point, 0x10 = only the next corner / 0x20 / 0x30 = a triangle with the two before it (0x30 the other way round)
  points    f32 cm, x LEFT, y UP, z forward (the fight's own space has x right, y down, z the same). Checked: at the fight's start Sora stands at z -180, Roxas
            at 170 (DATA ard/eh21.ard, there with the other sign), and the video shows them so on the picture
  colours   128 = the picture as it is; alpha 128 = full
  sending   the GS register BITBLTBUF (0x50) of each picture, bits 56 to 61: 0 = sent as 32 bit, so its bytes lie in the PS2's own order; the picture's own
            format (0x13, 0x14) = its rows lie plainly one after the other (DATA: 47 of the town's 2830 pictures)
  areas     the GS register CLAMP_1 (0x08) of each picture: kind 0 round, 1 stops (both the whole picture), 2 stops at min..max, 3 goes round in
            mask + 1 pixels from `fix` on; two bits and ten a side. The PC's HD files hold that part only (tt20: a 4 x 4 sheet in several files)
  UVSC      u32 number, f32 u, f32 v: added each GFR, 2^28 = once round (EXE)
  TEXA      u32 size, then 12 u16: how many pictures the part has, which one, more to a row, bits, first and last slot, scripts, frames, x, y, w, h; 4 u32 from there on: slots, scripts,
            the frames' bytes (rows one after the other, the picture's own palette), the script that plays (PUBLIC: OpenKH; builder/gmod/face.py). A row of a script: i16 what (its low four
            bits: 0 this frame, 1 the picture itself, 2 jump by the upper twelve, counted from here, 3 stop), u16 least and most time, u16 frame. EXE (kn::TextureAnimationWork, EXE):
            the time counts in what the UVSC counts in, GFR; a row stays its time, one of 0 is passed over; from least to most a dice (EXE). DATA: all 25 of the town go round from
            their first row, none with a dice, each lies in its picture's used part. On the PC its frames are one file, one under the other, after their picture's (files)
"""
import functools
import struct
from collections import namedtuple

import numpy as np

HEAD, CHUNKS = 0x90, 0xB0
Chunk = namedtuple("Chunk", "tex scroll add sub alpha order pos uv rgba shade", defaults=(False,))   # pos (n, 3, 3) f32 cm, uv (n, 3, 2), rgba (n, 3, 4) 0..255 (128 = 1);
# shade: figures' shadows lie on it
Area = namedtuple("Area", "at size turn")
Film = namedtuple("Film", "at frames play")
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


def corners(mem):
    """-> (points (k, 3), the triangles' three points (n, 3), u and v (n, 3, 2), colours (n, 3, 4))"""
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
    return pts, corner[ix, 2], corner[ix][:, :, :2] / 4096.0, col[ix]


def _triangles(mem):
    pts, which, uv, col = corners(mem)
    return pts[which], uv, col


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
        out.append(Chunk(tex & 0xFFFF, f >> 1 & 31, bool(f & 0x40), bool(f & 0x80), bool(f & 0x100), f >> 10 & 31, pos, uv, rgba, not f & 1))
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


def _clut(t):
    """-> where the palettes begin in the PS2's memory (blocks), (h, w, 4) their colours"""
    o_send, o_colour = struct.unpack_from("<I", t, 20)[0], struct.unpack_from("<I", t, 32)[0]
    send = _regs(t, o_send, 0x90)
    wide, high = send[0x52] & 0xFFF, send[0x52] >> 32 & 0xFFF
    raw = t[o_colour:o_colour + wide * high * 4]
    return send[0x50] >> 32 & 0x3FFF, np.frombuffer(raw + bytes(wide * high * 4 - len(raw)), np.uint8).reshape(high, wide, 4)   # (the last page is not full in the file)


def _rgba(px, pal):
    out = pal[px].copy()
    out[..., 3] = np.minimum(out[..., 3].astype(int) * 255 // 128, 255)
    return out


@functools.lru_cache(64)
def _order(kind, w, h):
    """hud/disc.py's order of a page, worked out once for each size (an area has up to a hundred pictures, of a dozen sizes)"""
    from hud import disc
    at = np.asarray(disc._swizzle8(w, h) if kind == 0x13 else disc._swizzle4(w, h))
    at.flags.writeable = False
    return at


def pictures(t, own=False):
    """own: the alpha as the file has it, 0 .. 255 with 128 = once; else 128 and more are 255"""
    n, o_index, o_send, o_reg = (struct.unpack_from("<I", t, o)[0] for o in (12, 16, 20, 24))
    if not 0 < n < 256:
        raise ValueError("a texture part of %d pictures" % n)
    base, clut = _clut(t)
    out = []
    for k in range(n):
        at = o_send + 0x90 * (t[o_index + k] + 1)
        how, size, data = *(_regs(t, at, 0x90)[r] for r in (0x50, 0x52)), struct.unpack_from("<I", t, at + 0x74)[0]
        tex0 = _regs(t, o_reg + 0xA0 * k, 0xA0)[0x06]
        kind, w, h, cbp, csa = tex0 >> 20 & 63, 1 << (tex0 >> 26 & 15), 1 << (tex0 >> 30 & 15), tex0 >> 37 & 0x3FFF, tex0 >> 56 & 31
        if kind not in (0x13, 0x14) or max(w, h) > MAX_PIC:
            raise ValueError("picture %d: kind 0x%x, %d x %d" % (k, kind, w, h))
        sent, wide, bits = how >> 56 & 63, size & 0xFFF, 4 if kind == 0x14 else 8
        if sent not in (0, kind) or sent and wide != w:
            raise ValueError("picture %d: sent as 0x%x, %d wide, for 0x%x, %d wide" % (k, sent, wide, kind, w))
        body = np.frombuffer(t[data:data + wide * (size >> 32 & 0xFFF) * (bits if sent else 32) // 8], np.uint8)
        if kind == 0x14:
            body = np.stack([body & 15, body >> 4], 1).reshape(-1)
        at, gone = np.arange(w * h) if sent else _order(kind, w, h), None
        if body.size < w * h:   # its last rows are not sent (DATA: 33 pictures of the town): only what is used must be there
            gone, used = (at >= body.size).reshape(h, w), areas(t)[k]
            x, y, cw, ch = (int(round(v)) for v in (used.at[0] * w, used.at[1] * h, used.size[0] * w, used.size[1] * h))
            if gone[y:y + ch, x:x + cw].any():
                raise ValueError("picture %d: %d of %d pixels, not all of what is used" % (k, body.size, w * h))
            at = np.where(gone.reshape(at.shape), 0, at)
        px = body[at]
        pal = _colours(clut, cbp - base, csa * 16, 16 if kind == 0x14 else 256)
        rgba = pal[px.reshape(h, w)].copy() if own else _rgba(px.reshape(h, w), pal)
        if gone is not None:
            rgba[gone] = 0
        out.append(rgba)
    return out


def strongest(t):
    """the greatest alpha of each picture, in the part of it that is used: 128 = once"""
    out = []
    for p, a in zip(pictures(t, True), areas(t)):
        h, w = p.shape[:2]
        x, y = round(a.at[0] * w), round(a.at[1] * h)
        out.append(int(p[y:y + max(round(a.size[1] * h), 1), x:x + max(round(a.size[0] * w), 1), 3].max()))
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


def _texa(t):
    """[(picture, where its TEXA's head begins)]"""
    n, = struct.unpack_from("<I", t, 12)
    out, at = [], t.find(b"TEXA")
    while at >= 0:
        if at + 12 <= len(t):
            size, count, k = struct.unpack_from("<I2H", t, at + 4)
            if count == n and k < n and size <= len(t) - at - 8:   # else the four letters are a picture's own bytes
                out.append((k, at + 8))
        at = t.find(b"TEXA", at + 4)
    return out


def _film(t, k, b, clut):
    _n, _k, more, bits, _first, _last, scripts, n, x, y, w, h, _slots, o_script, o_frames, plays = struct.unpack_from("<12H4I", t, b)
    tex0 = _regs(t, struct.unpack_from("<I", t, 24)[0] + 0xA0 * k, 0xA0)[0x06]
    kind, cbp, csa = tex0 >> 20 & 63, tex0 >> 37 & 0x3FFF, tex0 >> 56 & 31
    if more or bits != {0x13: 8, 0x14: 4}.get(kind) or not 0 < n < 256 or not 0 < w * h <= MAX_PIC ** 2 or x + w > 1 << (tex0 >> 26 & 15) or y + h > 1 << (tex0 >> 30 & 15) or plays >= scripts:
        raise ValueError("frames of an unknown kind")
    at, rows = b + struct.unpack_from("<I", t, b + o_script + 4 * plays)[0], []
    while not rows or rows[-1][0] not in (2, 3):
        what, least, most, frame = struct.unpack_from("<h3H", t, at + 8 * len(rows))
        rows.append((what & 15, least, most, what >> 4 if what & 15 == 2 else frame))
        if rows[-1][0] > 3 or len(rows) > 255:
            raise ValueError("a script without an end")
    *steps, (end, _a, _b, back) = rows
    if end != 2 or back != -len(steps) or any(a != b for _w, a, b, _f in steps) or any(what == 0 and f >= n for what, _a, _b, f in steps) or not any(a for _w, a, _b, _f in steps):
        raise ValueError("a script that does not simply go round")
    size = w * h * bits // 8 * n
    px = np.frombuffer(t[b + o_frames:b + o_frames + size], np.uint8)
    if px.size != size:
        raise ValueError("not all frames are there")
    if bits == 4:
        px = np.stack([px & 15, px >> 4], 1).reshape(-1)
    pal = _colours(clut[1], cbp - clut[0], csa * 16, 16 if bits == 4 else 256)
    return Film((x, y), _rgba(px.reshape(n, h, w), pal), [(None if what else f, a) for what, a, _b, f in steps if a])


def films(t, log=print):
    out, clut = {}, None
    for k, b in _texa(t):
        try:
            clut = clut or _clut(t)
            out[k] = _film(t, k, b, clut)
        except (ValueError, struct.error, KeyError, IndexError) as e:
            log("picture %d stands still: %s" % (k, e))
    return out


def files(t):
    """-> ([the number of each picture's file], how many files): the PC's own bigger pictures of this part. The frames of a picture (TEXA, PUBLIC: OpenKH) have
    a file of their own right after their picture's. DATA: so in all eight town areas that have such pictures"""
    n, = struct.unpack_from("<I", t, 12)
    frames = [k for k, _b in _texa(t)]
    return [k + sum(f < k for f in frames) for k in range(n)], n + len(frames)


def scrolls(t):
    out, at = {}, t.find(b"UVSC")
    while at >= 0:
        n, u, v = struct.unpack_from("<Iff", t, at + 8)
        if n <= MAX_SCROLL:   # else the four letters are a picture's own bytes (tt20 has them once)
            out[n] = (u / 2 ** 28, v / 2 ** 28)
        at = t.find(b"UVSC", at + 4)
    return out
