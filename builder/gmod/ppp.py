"""KH2's particle programs ("PPP") from the game's own effect files, without the PC exe: a parser and a player.

Why: the PC build records effects by running the PC exe's effect runtime (steps/fxrec.py). A PS2-disc player has no PC exe,
but the disc holds the same effect data. This module reads that data and plays it. Output = the shape of
fxdata.Phf2.frames(): per 60 Hz frame a list of (batch tuple, [vertex tuple]).

How it was read: layouts are DATA (the files themselves), rules are EXE (the PC exe's runtime, described in words here; no
code of it is copied). What is not proven says GUESS. tools/ppp_compare.py holds it against the recordings of the kept elements.
A command this module does not know raises Unsupported when its effect starts: nothing is left out silently. Player.unshown names
the known ones that draw something neither the recordings nor this module hold: passes over the whole screen and lightning.

  file      a BAR with one type 0x12 entry, "PAX_": u32 n elements at +8, u32 offset of the DPX at +0xC, elements from +0x10,
            stride 0x50 (u16 id of the DPX row, u16 element id, ..)
  DPX       u32 0x82; u32 n rows at +0xC; rows from +0x10, stride 0x20: u32 DPD offset, u32 effect number in that DPD, u32 id
  DPD       u32 0x96, then five counted offset lists: effects, textures, shapes, models, point lists
  effect    0x110 bytes of head (bounding box, use masks), then the program block: u32 total time, u32 flags (1 = loops),
            u32 offset of the list of the command ids it uses, u32 offset of the program count, programs from +0x10.
            Every offset below counts from the program block
  program   s32 next program (a 0 word ends the list), .., s32 start time +0x10, u32 end time +0x14, s32 pre-run +0x18, s32 loop +0x1C,
            s32 work size +0x20, s16 draw order +0x24, s16 n commands +0x26, commands from +0x28:
            u32 command id, u16 key size, u16 n, s32 key list offset, s32 work offsets list
  key list  {u32 time, values}.. ended by 0xFFFFF000. Time: 0x1000 = one step of 1/30 s
  shape     s16 n frames +6, frames from +0x10: s16 offset, s16 length, s8 < 0 = loop. Frame: u8 flags (8 = four corners),
            s16 n quads, s32 offset of the quads' colours, TEX0 at +0x10, quads from +0x20; 1/16 cm, UV 4096 = 1
  model     u8 flags, offsets of parts / vertices +4 / +8, u8 blend +0x16; vertices s16 x 3; parts by type

  time      the runtime is called 60 times a second and keeps its programs at 30 Hz: on an even frame the commands run, on the
            odd one the particle fountains (pppRyjMegaBirth) run and the time goes on (EXE)
  random    the C library's rand() of the PC build, 15 bits; the recordings start from srand(1). GUESS: a PS2 has its own C
            library, so its dice fall differently; the rules are the same
"""
import math
import struct

import numpy as np

F = np.float32
END_KEY = 0xFFFFF000
NEVER = 0x70000000
HEAD = 0x110            # effect head before the program block
TO_COLOUR = 128.0       # KH2 colour 128 = 1.0
PART_STRIDE = {0: 0x14, 1: 0x1C, 2: 0x20, 3: 0x28, 4: 0x18, 5: 0x20, 6: 0x28, 7: 0x30}   # model part type -> bytes per primitive
BLENDS = {0x48: (1, 1, 5, 2), 0x44: (1, 1, 5, 6),      # GS ALPHA low byte -> (on, op, source, dest) as recorded: additive / alpha
          0x42: (1, 3, 5, 2), 0x88: (1, 1, 5, 1)}              # takes away; covers
QUAD = (0, 1, 2, 2, 1, 3)


class Unsupported(ValueError):
    """the file uses something this module has not been taught"""


# ---------------------------------------------------------------------------------------------------- the files
class Command:
    __slots__ = ("id", "size", "keys", "work")

    def __init__(self, cid, size, keys, work):
        self.id, self.size, self.keys, self.work = cid, size, keys, work


class Program:
    __slots__ = ("start", "end", "pre", "loop", "size", "order", "commands")


class Effect:
    def __init__(self, dpd, at):
        raw = dpd.raw
        b = at + HEAD
        self.dpd = dpd
        # the head's own matrix: point, angles (65536 = a full turn), sizes
        h = struct.unpack_from("<3f4x3i4x3f", raw, at + 0x80)
        self.head = (h[:3], h[3:6], h[6:])
        self.total, self.flags, envs, count = struct.unpack_from("<4I", raw, b)
        n, = struct.unpack_from("<i", raw, b + envs)
        if not 0 <= n < 64:
            raise ValueError("effect: %d command ids" % n)
        self.uses = list(struct.unpack_from("<%dI" % n, raw, b + envs + 4))
        self.programs = []
        want, = struct.unpack_from("<i", raw, b + count)
        p = b + 0x10
        while struct.unpack_from("<i", raw, p)[0]:
            h = struct.unpack_from("<5iI3i2h", raw, p)
            g = Program()
            g.start, g.end, g.pre, g.loop, g.size, g.order = h[4:10]
            if not 0 <= h[10] < 256 or h[0] < 0 or len(self.programs) >= 256:
                raise ValueError("program at 0x%x: %d commands, next %d" % (p, h[10], h[0]))
            g.commands = [self._command(raw, b, p + 0x28 + 16 * k) for k in range(h[10])]
            self.programs.append(g)
            p = b + h[0]
        if len(self.programs) != want:
            raise ValueError("effect: %d programs listed, %d found" % (want, len(self.programs)))

    @staticmethod
    def _command(raw, b, q):
        cid, size, _n, keys, work = struct.unpack_from("<IHHii", raw, q)
        if size < 4 or size % 4:
            raise ValueError("command %d: key size %d" % (cid, size))
        out, o = [], b + keys
        while True:
            t, = struct.unpack_from("<I", raw, o)
            if t == END_KEY:
                break
            out.append((t, bytes(raw[o:o + size])))
            o += size
            if len(out) > 4096:
                raise ValueError("command %d: no end of its key list" % cid)
        o = b + work
        return Command(cid, size, out, struct.unpack_from("<%di" % min(8, (len(raw) - o) // 4), raw, o))


class Shape:
    """frames: (length, loop flag, TEX0, [(blend, corners (cm), uv, colour)]); the three arrays hold six corners a quad"""

    def __init__(self, raw, s):
        n, = struct.unpack_from("<h", raw, s + 6)
        self.frames = []
        for f in range(n):
            off, length, flag = struct.unpack_from("<hhb", raw, s + 16 + 8 * f)
            q = s + off
            kind, nq, col = struct.unpack_from("<BxhI", raw, q)
            tex, = struct.unpack_from("<Q", raw, q + 16)
            runs = []
            for k in range(nq):
                if kind & 8:
                    v = struct.unpack_from("<12h", raw, q + 32 + 24 * k)
                    xy, uv = [v[0:2], v[2:4], v[4:6], v[6:8]], v[8:12]
                else:
                    v = struct.unpack_from("<8h", raw, q + 32 + 16 * k)
                    xy, uv = [(v[0], v[1]), (v[2], v[1]), (v[0], v[3]), (v[2], v[3])], v[4:8]
                st = [(uv[0], uv[1]), (uv[0] + uv[2], uv[1]), (uv[0], uv[1] + uv[3]), (uv[0] + uv[2], uv[1] + uv[3])]
                c = raw[q + col + 8 * k:q + col + 8 * k + 8]
                if not runs or runs[-1][0] != c[4]:
                    runs.append((c[4], [], [], []))
                for i in QUAD:
                    runs[-1][1].append(xy[i])
                    runs[-1][2].append(st[i])
                    runs[-1][3].append(tuple(c[:4]))
            self.frames.append((length, flag, tex, [(b, np.array(xy, F) * F(0.0625), np.array(st, float), np.array(c, float))
                                                    for b, xy, st, c in runs]))


class Model:
    """verts (n, 3); parts: (TEX0 or None, vertex numbers, uv, colours), one row a triangle corner"""

    def __init__(self, raw, m):
        self.flags = raw[m]
        self.blend = raw[m + 0x16]
        parts, verts = struct.unpack_from("<2I", raw, m + 4)
        nv, = struct.unpack_from("<h", raw, m + 0x12)
        self.verts = np.frombuffer(raw, "<i2", 3 * max(nv, 0), m + verts).reshape(-1, 3)
        self.parts = []
        p = m + parts
        while raw[p + 1] != 0xFF:
            kind, n = raw[p + 1], struct.unpack_from("<h", raw, p + 2)[0]
            if kind not in PART_STRIDE or n < 0:
                raise ValueError("model part type %d" % kind)
            tex, = struct.unpack_from("<Q", raw, p + 8)
            # bit 4 = quads, 2 = with a picture, 1 = with normals behind
            size, c, order = PART_STRIDE[kind], 4 if kind & 4 else 3, QUAD if kind & 4 else (0, 1, 2)
            if n:
                d = np.frombuffer(raw, np.uint8, n * size, p + 16).reshape(n, size)
                col = d[:, :4 * c].reshape(n, c, 4)[:, order].reshape(-1, 4).astype(float)
                ids = d[:, 4 * c:6 * c].copy().view("<u2")[:, order].reshape(-1)
                if kind & 2:
                    at = 24 if c == 4 else 20
                    uv = d[:, at:at + 4 * c].copy().view("<u2").reshape(n, c, 2)[:, order].reshape(-1, 2).astype(float)
                else:
                    uv = np.full((len(ids), 2), 2048.0)
                self.parts.append((tex if kind & 2 else None, ids, uv, col))
            p += 16 + n * size


class Texture:
    """one 8-bit page: pixels + 256 colours, alpha 128 = 1.0"""

    def __init__(self, raw, o):
        self.tbp, self.cbp, _w, psm = struct.unpack_from("<4h", raw, o)
        self.tbp, self.cbp = self.tbp & 0x3FFF, self.cbp & 0x3FFF
        self.x, self.y, self.w, self.h = struct.unpack_from("<4h", raw, o + 8)
        if psm != 0x13:
            raise Unsupported("texture format 0x%x" % psm)
        n = self.w * self.h
        self.pixels = bytes(raw[o + 0x20:o + 0x20 + n])
        self.palette = bytes(raw[o + 0x20 + n:o + 0x20 + n + 0x400])
        if len(self.palette) != 0x400:
            raise ValueError("texture cut short")

    def colours(self):
        """(256, 4) uint8 RGBA: the palette in the order the pixels count in"""
        pal = np.frombuffer(self.palette, np.uint8).reshape(256, 4).copy()
        i = np.arange(256)
        pal = pal[(i & ~0x18) | ((i & 8) << 1) | ((i & 16) >> 1)]           # GS CSM1: entries 8-15 and 16-23 change places
        pal[:, 3] = np.minimum(pal[:, 3].astype(int) * 255 // 128, 255)
        return pal


def picture(key, *banks):
    """(w, h, RGBA8) of the page a tex_key names, or None. banks = lists of Texture, the first that has the page and its colours
    counts. A page is put together from all its pieces in that list (at +8 / +0xA of a texture: where on the page it goes) and
    read with this one's colours; what no piece fills is nothing. Two pieces on one place: the later one, as it is loaded over the
    other (THUNDER_3.mag has such a pair; that KH2 loads them in file order is a GUESS, the PC build knows both apart)"""
    tbp, cbp, w, h = key
    for bank in banks:
        own = [t for t in bank if t.tbp == tbp and t.cbp == cbp]
        if own:
            break
    else:
        return None
    pal, full = own[-1].colours(), np.zeros((h, w, 4), np.uint8)
    for t in sorted((t for t in bank if t.tbp == tbp), key=lambda t: t.cbp == cbp):
        img = pal[np.frombuffer(t.pixels, np.uint8)].reshape(t.h, t.w, 4)[:max(h - t.y, 0), :max(w - t.x, 0)]
        full[t.y:t.y + img.shape[0], t.x:t.x + img.shape[1]] = img
    return w, h, full.tobytes()


class Dpd:
    def __init__(self, raw):
        self.raw = raw
        if struct.unpack_from("<I", raw, 0)[0] != 0x96:
            raise ValueError("not a DPD")
        at, self.lists = 4, []
        for _ in range(5):
            n, = struct.unpack_from("<i", raw, at)
            if not 0 <= n < 4096:
                raise ValueError("DPD list of %d" % n)
            self.lists.append(struct.unpack_from("<%dI" % n, raw, at + 4))
            at += 4 + 4 * n

        def ident(o):
            return struct.unpack_from("<h", raw, o)[0]
        self._shape_at = {ident(o): o + 16 for o in self.lists[2]}
        self._model_at = {ident(o): o + 16 for o in self.lists[3]}
        self._shapes, self._models = {}, {}
        self.points = {}
        for o in self.lists[4]:
            i, model, n = struct.unpack_from("<3i", raw, o)
            self.points[i] = (model, struct.unpack_from("<%dH" % n, raw, o + 12))

    def effects(self):
        return [Effect(self, o) for o in self.lists[0]]

    def textures(self):
        return [Texture(self.raw, o) for o in self.lists[1]]

    def shape(self, i):
        if i not in self._shapes:
            self._shapes[i] = Shape(self.raw, self._shape_at[i])
        return self._shapes[i]

    def model(self, i):
        if i not in self._models:
            self._models[i] = Model(self.raw, self._model_at[i])
        return self._models[i]


class Pax:
    def __init__(self, raw):
        if raw[:4] == b"BAR\x01":
            n, = struct.unpack_from("<I", raw, 4)
            at = [struct.unpack_from("<I", raw, 0x18 + 16 * i)[0] for i in range(n)
                  if struct.unpack_from("<H", raw, 0x10 + 16 * i)[0] == 0x12]
            raw = raw[at[0]:] if at else b""
        if raw[:4] != b"PAX_":
            raise ValueError("no PAX in this file")
        n, dpx = struct.unpack_from("<2I", raw, 8)
        self.elements, self.heads = {}, {}
        for i in range(n):
            row, ident = struct.unpack_from("<2H", raw, 0x10 + 0x50 * i)
            if ident not in self.elements:
                self.elements[ident], self.heads[ident] = row, bytes(raw[0x10 + 0x50 * i:0x60 + 0x50 * i])
        d = raw[dpx:]
        if struct.unpack_from("<I", d, 0)[0] != 0x82:
            raise ValueError("not a DPX")
        rows, = struct.unpack_from("<I", d, 12)
        self.rows = {}                      # id -> (DPD offset, effect number in it)
        for i in range(rows):
            at, num, ident = struct.unpack_from("<3I", d, 16 + 32 * i)
            self.rows[ident] = (at, num)
        # a DPD's end is not written anywhere: each gets everything behind its start
        self.dpds = {o: Dpd(d[o:]) for o in sorted({r[0] for r in self.rows.values()})}

    def element(self, ident):
        """the 0x50 bytes of an element's row in the file"""
        return self.heads[ident]

    def effect(self, ident):
        off, num = self.rows[self.elements[ident]]
        dpd = self.dpds[off]
        return Effect(dpd, dpd.lists[0][num])


# ---------------------------------------------------------------------------------------------------- mathematics
class Rand:
    """the C library generator the PC build uses (PUBLIC): 15 bits a call"""

    def __init__(self, seed=1):
        self.state = seed & 0xFFFFFFFF

    def next(self):
        self.state = (self.state * 214013 + 2531011) & 0xFFFFFFFF
        return (self.state >> 16) & 0x7FFF

    def unit(self):
        """0..1 from the low bytes of three calls"""
        a, b, c = self.next(), self.next(), self.next()
        return F(F((a & 255) << 16 | (b & 255) << 8 | (c & 255)) * F(5.960465e-08))


SIN = np.sin(np.arange(4096) * (2 * math.pi / 4096)).astype(F)


def _turn(axis, s, c):
    m = np.eye(3, dtype=F)
    i, j = ((1, 2), (2, 0), (0, 1))[axis]
    m[i, i] = m[j, j] = c
    m[i, j], m[j, i] = -s, s
    return m


def turn(axis, angle):
    """rotation matrix from KH2's angle (65536 = a full turn, looked up in 4096 steps)"""
    return _turn(axis, SIN[(angle >> 4) & 0xFFF], SIN[((angle + 0x4000) >> 4) & 0xFFF])


def norm(v):
    n = F(math.sqrt(float(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])))
    return v if n == 0 else (v * F(F(1) / n)).astype(F)


def s16(x):
    return ((int(x) + 0x8000) & 0xFFFF) - 0x8000


def s8(x):
    return ((int(x) + 0x80) & 0xFF) - 0x80


# ---------------------------------------------------------------------------------------------------- the player
# a draw's axes: the world's / the camera's / a tuple = the camera's, kept upright: the owner's three axes, the second is "up"
# a batch's flags: 1 offsets, 2 sorted, 4 upright, 8 ribbon as fxdata.Phf2's, and 16 = KH2 draws it, the recorder did not catch it
CLAMP = 32              # flag: the picture ends at its border instead of going on from the other side
LEFT_OUT = 16
WORLD, FRONT, UPRIGHT = "world", "front", "upright"


class Particle:
    def __init__(self, prog):
        self.work = bytearray(max(prog.size, 0) + 0x100)    # a little longer than used: the size counts the runtime's own head
        self.keyat = [0] * len(prog.commands)
        self.time, self.born, self.again, self.looped = 0, True, False, False
        self.rot, self.pos = np.eye(3, dtype=F), np.zeros(3, F)     # the program's matrix
        self.faces = False                                          # its axes are the camera's (pppRyjMatrixNoRot)
        self.draw = (WORLD, self.rot, self.pos)                     # (axes, 3 x 3, position in the world) of a draw
        self.mime = None                                            # a model's points between two models
        self.parent = self.slot = None
        self.call, self.since = 0, None                             # the call it was born in; the same, if the owner's place is kept
        self.pool = {}                                              # what a command keeps: work offset -> state

    def f3(self, o):
        return np.frombuffer(self.work, F, 3, o)

    def i3(self, o):
        return np.frombuffer(self.work, np.int32, 3, o)

    def h4(self, o):
        return np.frombuffer(self.work, np.uint16, 4, o)

    def rgba(self, o):
        return self.work[o + 8:o + 12]


class Slot:
    def __init__(self, prog):
        self.prog, self.start, self.run = prog, prog.start, []


class Player:
    """plays one effect. frame() = one 60 Hz call -> [(state, rows)], rows = an (n, 14) array; None when the effect is over.
    state = (TEX0 or None, program, flags, blend x 4[, the owner's axes]), see the flags above; row = x y z, ox oy oz, u v, age, 0, r g b a
    The owner stands at the origin, unturned. element = the effect's 0x50-byte row in the PAX: it places, turns and sizes the
    effect and may hold it back"""

    def __init__(self, effect, seed=1, colour=(1.0, 1.0, 1.0, 1.0), element=None):
        for p in effect.programs:
            for c in p.commands:
                if c.id not in KNOWN:
                    raise Unsupported("PPP command %d" % c.id)
        self.fx, self.dpd, self.rand = effect, effect.dpd, Rand(seed)
        self.colour = [F(c) for c in colour]
        self.unshown = sorted({c.id for p in effect.programs for c in p.commands} & (SCREEN | NOT_CAUGHT))
        self.slots = [Slot(p) for p in effect.programs]
        self.alive = []                             # every particle, in the order they are aged
        self.time, self.half, self.over = 0, 0, False
        self.calls = -1
        self.ended = False                          # the owner has let a looping effect go
        self.quiet = False                          # a loop is run up to its start: nothing is born
        self.wait, self.fresh = F(0), True
        self.place(*struct.unpack("<9f", element[0x1C:0x40]) if element else (0, 0, 0, 0, 0, 0, 1, 1, 1))
        if element:
            flags, wait = struct.unpack_from("<If", element, 0x10)
            self.wait = F(F(wait) + F(0.1)) if flags & 1 else F(wait)

    def place(self, x, y, z, rx, ry, rz, sx, sy, sz):
        """the world matrix: the element's own (angles in radians), then the effect head's"""
        m = np.eye(3, dtype=F)
        for axis, a in enumerate((rx, ry, rz)):
            if a:
                m = (_turn(axis, F(math.sin(F(a))), F(math.cos(F(a)))) @ m).astype(F)
        m = (m * np.array([sx, sy, sz], F)[None, :]).astype(F)
        pos, (a, b, c), scale = self.fx.head
        self.rot = (m @ (turn(2, c) @ turn(1, b) @ turn(0, a) * np.array(scale, F)[None, :]).astype(F)).astype(F)
        self.pos = (m @ np.array(pos, F) + np.array([x, y, z], F)).astype(F)
        self.upright = tuple(self.rot.T.reshape(9).tolist())
        self.size = np.sqrt((self.rot * self.rot).sum(0)).astype(F)     # the three axes' lengths

    def world(self, v):
        return (self.rot @ v + self.pos).astype(F)

    def birth(self, slot, parent=None):
        p = Particle(slot.prog)
        p.parent, p.slot, p.call = parent, slot, self.calls
        if slot.run:                                # the oldest one keeps its place in front (EXE)
            self.alive.insert(self.alive.index(slot.run[0]) + 1, p)
        else:
            order = slot.prog.order
            self.alive.insert(next((i for i, q in enumerate(self.alive) if order <= q.slot.prog.order), len(self.alive)), p)
        slot.run.insert(1, p)
        for c in slot.prog.commands:
            if c.id in START:
                START[c.id](self, p, c)
        return p

    @staticmethod
    def key(p, i, c):
        """the key in force; a key starts on the step its time names"""
        n = p.keyat[i] + 1
        if n < len(c.keys) and c.keys[n][0] == p.time:
            p.keyat[i] = n
        return c.keys[p.keyat[i]]

    def rewind(self, p):
        """back to the first keys; what the commands add up starts again"""
        p.time = 0
        p.keyat = [0] * len(p.keyat)
        for c in p.slot.prog.commands:
            if c.id in REWIND:
                REWIND[c.id](self, p, c)

    def loop_end(self):
        self.ended = True

    def due(self, p):
        if p.again and _stepping(p):
            self.rewind(p)
            p.again = False

    def catch_up(self, p):
        """one silent step of a looped particle"""
        for i, c in enumerate(p.slot.prog.commands):
            t, k = self.key(p, i, c)
            run = UPDATE.get(c.id) or (None if c.id in (201, 208, 241) else BEFORE.get(c.id))
            if run:
                run(self, p, c, t, k)
        self.tick(p)

    @staticmethod
    def tick(p):
        p.time = min((p.time + 0x1000) & 0xFFFFF000, 0x6FFFF000)

    def frame(self):
        if self.over:
            return None
        self.calls += 1
        if self.wait > 0:
            if not self.fresh:
                self.wait = F(self.wait - F(1))
            self.fresh = False
            if self.wait > 0:
                return []
        self.fresh = False
        self.half ^= 1
        step = self.half == 0                       # the 30 Hz clock moves on every second call
        for s in self.slots:
            if s.start <= self.time:
                s.start = 0x7FFFFFFF
                self.birth(s).born = False
        for s in self.slots:
            for i, c in enumerate(s.prog.commands):
                if c.id in UPDATE:
                    run = UPDATE[c.id]
                    for p in list(s.run):
                        if not p.born:
                            self.due(p)
                            t, k = self.key(p, i, c)
                            run(self, p, c, t, k)
        out = []
        for s in self.slots:
            for i, c in enumerate(s.prog.commands):
                if c.id in DRAWN:
                    run, before = DRAWN[c.id], BEFORE.get(c.id)
                    for p in list(s.run):
                        if not p.born:
                            if before:
                                self.due(p)
                            t, k = self.key(p, i, c)
                            if before:
                                before(self, p, c, t, k)
                            run(self, p, c, k, step, out)
            for p in s.run:
                if not step:
                    p.time |= 0 if p.born else 1
                elif p.born:
                    p.born = False
                else:
                    self.tick(p)
        if step:
            self.age()
        return merge(out)

    def age(self):
        ends = 0
        for p in list(self.alive):
            g = p.slot.prog
            if not self.ended and g.loop <= p.time and g.pre < NEVER and g.loop < NEVER:
                self.rewind(p)
                p.looped = True
                self.quiet = True
                if g.pre == 0:
                    self.catch_up(p)
                    p.again = True
                while g.pre and p.time < g.pre:
                    self.catch_up(p)
                self.quiet = False
            else:
                ends |= g.end
                if g.end <= p.time:
                    self.drop(p)
        if self.fx.flags & 1 and self.ended and ends == NEVER:      # what would never end does not outlive its effect
            for p in list(self.alive):
                self.drop(p)
        self.time += 0x1000
        if not self.fx.flags & 1:
            self.over = self.fx.total <= self.time
        elif self.ended:
            self.over = not self.alive
        else:
            self.time = min(self.time, NEVER)

    def drop(self, p):
        self.alive.remove(p)
        p.slot.run.remove(p)

    def play(self, most=600):
        out = []
        while len(out) < most:
            f = self.frame()
            if f is None:
                break
            out.append([(state, [tuple(v) for v in rows.tolist()]) for state, rows in f])
        return out

    def sprite(self, out, shape, number, rgba, axes, m, at, row=False, sort=False, slip=None, since=None):
        """row = a fountain's drops: KH2 works their corners out itself and draws them in one go (its program 0x2B)"""
        _l, _f, tex, runs = self.dpd.shape(shape).frames[number]
        for blend, xy, uv, col in runs:
            v = (m[:, 0] * xy[:, :1] + m[:, 1] * xy[:, 1:]).astype(F)
            v = v if slip is None else v + slip
            c = (row_colours if row else vertex_colours)(col, rgba)
            for q in range(0, len(v), 6) if sort else [None]:           # sorted ones go quad by quad
                q = slice(q, None if q is None else q + 6)
                emit(out, tex, blend, axes, at, v[q], uv[q], c[q], 0x2B if row else 0x17, sort, 0 if since is None else self.calls - since, CLAMP)


def emit(out, tex, blend, axes, at, v, uv, colours, program=0x17, sort=False, age=0, clamp=0):
    """one draw: corners v around the point at, along the axes of the world, of the camera, or of the upright camera"""
    if blend not in BLENDS:
        raise Unsupported("blend 0x%x" % blend)
    rows = np.zeros((len(v), 14))
    if axes == WORLD:
        rows[:, :3] = (v + at).astype(F)
    else:
        rows[:, :3] = at
        rows[:, 3:6] = np.where(np.abs(v) < 1e-5, 0, v)
    rows[:, 6:8] = uv / 4096.0
    rows[:, 8] = age                        # calls since the owner's place was kept for this one
    rows[:, 10:14] = colours
    flags = (1 if rows[:, 3:6].any() else 0) | (2 if sort else 0) | clamp
    if axes != WORLD and axes != FRONT and flags & 1:
        out.append(((tex, program, flags | 4) + BLENDS[blend] + (axes,), rows))
    else:
        out.append(((tex, program, flags) + BLENDS[blend], rows))


def vertex_colours(corner, part):
    """corner bytes x particle bytes (128 = 1.0) as a recording's u16 (1.0 = 32767.5)"""
    return np.rint(np.minimum(corner / 255.0 * (np.array(list(part), float) / TO_COLOUR), 1.0) * 32767.5)


def row_colours(corner, part):
    """the same, in the 32-bit steps KH2 takes when it does the sum itself"""
    c = (corner.astype(F) * (np.array(list(part), F) / F(TO_COLOUR))).astype(F) * F(1 / 255.0)
    return np.rint(np.minimum(c.astype(F).astype(float), 1.0) * 32767.5)


def merge(draws):
    """draws with one state, one after the other, are one batch (not those KH2 sorts by depth). Fountains fill one buffer, so one
    batch holds their drops of no size too"""
    out = []
    for state, rows in draws:
        last = out[-1][0] if out else None
        if last and not state[2] & 2 and last[1] == state[1] and last[3:] == state[3:] and same_page(last[0], state[0]) \
                and (last[2] == state[2] or state[1] == 0x2B and not last[2] & 2 and not (last[2] ^ state[2]) & CLAMP):
            out[-1][1].append(rows)
            out[-1][0] = last[:2] + (last[2] | state[2],) + last[3:]
        else:
            out.append([state, [rows]])
    return [(state, np.concatenate(rows) if len(rows) > 1 else rows[0]) for state, rows in out]


def same_page(a, b):
    return a == b or a is not None and b is not None and tex_key(a) == tex_key(b)


# ---------------------------------------------------------------------------------------------------- commands (names: the PC exe's)
def _stepping(p):
    return not p.time & 1


def _zero(which, size=12):
    def run(pl, p, c):
        for i in which:
            p.work[c.work[i]:c.work[i] + size] = bytes(size)
    return run


def _add(view, fmt, loops=False):
    """Accele / Move: at a key its values join the command's own sum; every step that sum joins the target.
    loops: the target is left alone while a loop catches up"""
    def run(pl, p, c, t, k):
        if _stepping(p):
            own, to = getattr(p, view)(c.work[1]), getattr(p, view)(c.work[0])
            if t == p.time:
                own += np.frombuffer(k, fmt, own.size, 4)
            if not (loops and pl.quiet):
                to += own
    return run


def _set(view, fmt):
    """Point / Angle / Scale: a key's values join the target once"""
    def run(pl, p, c, t, k):
        if _stepping(p) and t == p.time:
            to = getattr(p, view)(c.work[0])
            to += np.frombuffer(k, fmt, to.size, 4)
    return run


def _set_loop(view, fmt):
    """PointLoop / AngleLoop / ScaleLoop: the target starts at zero and lives on through the loops"""
    def run(pl, p, c, t, k):
        if not _stepping(p):
            return
        to = getattr(p, view)(c.work[0])
        if c.work[0] not in p.pool:
            to[:] = 0
            p.pool[c.work[0]] = np.frombuffer(k, fmt, to.size, 4)
        if t == p.time:
            to += np.frombuffer(k, fmt, to.size, 4)
            if view == "i3":
                while (to > 0x10000).any():
                    to[to > 0x10000] -= 0x10000
    return run


def _unset_loop(view):
    def run(pl, p, c):
        if c.work[0] in p.pool:
            to = getattr(p, view)(c.work[0])
            to -= p.pool[c.work[0]]             # the first key is about to join again
    return run


def _colour(pl, p, c, t, k):
    v = p.h4(c.work[0])
    if _stepping(p) and t == p.time:
        v += np.frombuffer(k, "<u2", 4, 4)
    for i in range(4):
        p.work[c.work[0] + 8 + i] = int(min(F(v[i]) * pl.colour[i], F(32767.0)) / F(TO_COLOUR)) & 255


def _dice(pl, both, way):
    """0 .. 2 (way 0), 0 .. 1 (up) or -1 .. 0 (down); both = two throws, the middle is likelier"""
    r = pl.rand.unit()
    if way == 0:
        return F(r + pl.rand.unit()) if both else F(r * F(2))
    r = F(F(r + pl.rand.unit()) * F(0.5)) if both else r
    return r if way > 0 else F(-r)


def _rand(view, fmt, n=3, way=0, each=False):
    """pppRand*: a target gets its own share of the key's range: -range .. +range, 0 .. +range or -range .. 0.
    each = every number has its own dice"""
    def run(pl, p, c, t, k):
        if not _stepping(p):
            return
        target, = struct.unpack_from("<i", k, 4)
        rng = np.frombuffer(k, fmt, n, 8).astype(F)
        mine = np.frombuffer(p.work, F, n if each else 1, c.work[0])
        if p.time == 0 if view == "f3" else t == p.time:
            for i in range(len(mine)):
                mine[i] = _dice(pl, k[8 + 4 * n], way)
        elif t != p.time:
            return
        if target != -1:                    # -1 = a value nobody reads; the dice are thrown all the same
            to, add = getattr(p, view)(target)[:n], (rng * mine).astype(F)
            if way == 0:
                add = (add - rng).astype(F)
            to += add if view == "f3" else np.trunc(add).astype(np.int32)
    return run


# ---- matrices
def _matrix(a, b, d):
    """turns about the three axes (the last one first), then sizes, then the place"""
    def run(pl, p, c, t, k):
        ang = [int(x) for x in p.i3(c.work[1])]
        p.rot = ((turn(a, ang[a]) @ turn(b, ang[b])).astype(F) @ turn(d, ang[d])).astype(F) * p.f3(c.work[2])[None, :]
        p.pos, p.faces = p.f3(c.work[0]).copy(), False
    return run


def _matrix_scl(pl, p, c, t, k):
    p.rot = np.diag(p.f3(c.work[1])).astype(F)
    p.pos, p.faces = p.f3(c.work[0]).copy(), False


def _matrix_loc(pl, p, c, t, k):
    p.rot, p.pos, p.faces = np.eye(3, dtype=F), p.f3(c.work[0]).copy(), False


def _matrix_norot(pl, p, c, t, k):
    """pppRyjMatrixNoRot: the axes are the camera's whatever the owner does"""
    p.rot = np.diag(p.f3(c.work[2])).astype(F)
    p.pos, p.faces = p.f3(c.work[0]).copy(), True


def _owner_angles(pl):
    """the owner's three angles as KH2 reads them off its matrix, radians"""
    m = [norm(pl.rot[:, i]) for i in range(3)]
    return (math.atan2(-m[1][2], m[0][2]), math.asin(min(max(-float(m[2][2]), -1.0), 1.0)), math.atan2(m[2][1], m[2][0]))


def _matrix_world_start(pl, p, c):
    p.pool[c.work[3]] = _turned([int(F(F(F(a) * F(32768)) / F(math.pi))) for a in _owner_angles(pl)])


def _turned(a):
    return ((turn(2, a[2]) @ turn(1, a[1])).astype(F) @ turn(0, a[0])).astype(F)


def _matrix_world(pl, p, c, t, k):
    """pppRyjMatrixWorldXYZ: meant to keep the owner's turn of the birth. It takes the owner's turn of now back out, but hands
    those radians to a function that wants KH2's whole-number angles, so what it takes out is the numbers' bits (EXE, matches
    the recordings). GUESS: a PS2 does the same. The owner's place drops out: ours stands still"""
    bits = struct.unpack("<3i", struct.pack("<3f", *_owner_angles(pl)))
    own = _turned([int(x) for x in p.i3(c.work[1])])
    p.rot = ((_turned(bits).T @ p.pool[c.work[3]]).astype(F) @ own).astype(F)
    p.pos, p.faces = (_turned(bits).T @ (p.pool[c.work[3]] @ p.f3(c.work[0])).astype(F)).astype(F), False
    p.rot = p.rot * p.f3(c.work[2])[None, :]


def _par_matrix(pl, p, c, t, k):
    """pppParMatrix: the place counts from the particle that bore this one"""
    p.pos = (p.parent.rot @ p.pos + p.parent.pos).astype(F)


def _par_matrix_r(pl, p, c, t, k):
    """pppKeParMatR: the parent's turn as well, not its size"""
    q = p.parent
    p.pos = (q.rot @ p.pos + q.pos).astype(F)
    p.rot = (np.stack([norm(q.rot[:, i]) for i in range(3)], 1) @ p.rot).astype(F)


def _draw_matrix(pl, p, c, t, k):
    if p.faces and abs(pl.rot - np.diag([pl.rot[0, 0]] * 3)).max() < 1e-6:
        p.draw = (FRONT, (pl.rot @ p.rot).astype(F), pl.world(p.pos))
    else:
        p.draw = (WORLD, (pl.rot @ p.rot).astype(F), pl.world(p.pos))


def _draw_matrix_to(axes):
    def run(pl, p, c, t, k):
        """DrawMatrixFront / Wood: the place is the world's, the axes are the camera's, the owner's size stays"""
        p.draw = (pl.upright if axes == UPRIGHT else axes, (p.rot * pl.size[None, :]).astype(F), pl.world(p.pos))
    return run


def _kept(draw):
    def run(pl, p, c, t, k):
        """the Ryj..World ones: the owner's matrix of the particle's birth (EXE); those that face the camera keep the owner's
        place only, not its turn or size"""
        p.since = p.call
        draw(pl, p, c, t, k)
        if draw is not _draw_matrix:
            p.draw = p.draw[:2] + ((p.pos + pl.pos).astype(F),)
    return run


def _nothing(pl, p, c, t, k):
    """pppKeMatSN: a second matrix, of the angles' last change, that nobody reads (EXE);
    pppKeZCrct / pppKeZCrctShp: a second matrix that only moves the draw's depth (EXE), a recording has no depth;
    pppSMatrix: names a place nobody reads (EXE)"""


# ---- births
def _points(pl, p, number):
    """(points, which of them) of a point list: the model's own, or the ones pppVtMime moved"""
    model, ids = pl.dpd.points[number]
    return pl.dpd.model(model).verts if p.mime is None else p.mime, ids


def _born(vertex):
    def run(pl, p, c, t, k):
        """pppVertexAp / pppVertexApLc: n particles every so many steps, one model point after the other or by the dice"""
        points, n, every, dice, prog, at = struct.unpack_from("<hBBBxxxii", k, 4)
        if not _stepping(p) or pl.quiet or points < 0:
            return
        st = p.h4(c.work[0])
        if st[1] == 0:
            verts, ids = _points(pl, p, points)
            for _ in range(n if dice < 2 else 0):
                if dice:
                    i = int(F(F(len(ids)) * pl.rand.unit()))
                else:
                    i = 0 if st[0] >= len(ids) else int(st[0])
                    st[0] = i + 1
                if prog != -1:
                    v = verts[ids[i]].astype(F)
                    pl.birth(pl.slots[prog], p).f3(at)[:] = v if vertex else (p.rot @ v + p.pos).astype(F)
            st[1] = every
        st[1] = (int(st[1]) - 1) & 0xFFFF
    return run


def _born_point(pl, p, c, t, k):
    """pppPointAp: particles at this one's place"""
    if _stepping(p):
        prog, at, every, n = struct.unpack_from("<iiBB", k, 4)
        w = c.work[1] + 1
        if p.work[w] == 0:
            for _ in range(n):
                pl.birth(pl.slots[prog], p).f3(at)[:] = p.f3(c.work[0])
            p.work[w] = every
        p.work[w] = (p.work[w] - 1) & 255


def _from_points(pl, p, w, points, dice, n, make):
    verts, ids = _points(pl, p, points)
    i = pl.rand.next() % len(ids) if dice else struct.unpack_from("<H", p.work, w)[0]
    for _ in range(n):
        make(verts[ids[i]].astype(F))
        i = pl.rand.next() % len(ids) if dice else (i + 1) % len(ids)
    struct.pack_into("<H", p.work, w, i)


def _born_rnd5(pl, p, c, t, k):
    """pppKeBornRnd5: sparks leave a model's points, away from its middle"""
    if not _stepping(p) or pl.quiet:
        return
    points, = struct.unpack_from("<h", k, 4)
    speed, = struct.unpack_from("<f", k, 8)
    n, every, dice = k[12], k[13], k[14]
    prog, at, also, vel = struct.unpack_from("<4i", k, 16)
    if not every:
        return
    w = c.work[0]
    if p.work[w + 2] == 0:
        p.work[w + 2] = every
        if prog == -1 or also == -1:
            return

        def make(v):
            q = pl.birth(pl.slots[prog], p)
            place = (p.rot @ v + p.pos).astype(F)
            q.f3(at)[:] = place
            q.f3(vel)[:] = norm((place - p.pos).astype(F)) * F(speed)
        _from_points(pl, p, w, points, dice, n, make)
    p.work[w + 2] -= 1


def _facing(v, angles):
    """the angles that point an effect along v; the one about y is left"""
    far = math.sqrt(float(v[0] * v[0] + v[1] * v[1]))
    if v[0] or v[1]:
        angles[2] = int(F(math.atan2(v[0], -v[1])) * F(32768) / F(math.pi))
    if far or v[2]:
        angles[0] = int(F(math.atan2(-v[2], F(far))) * F(32768) / F(math.pi))


def _direct(pl, p, c, t, k):
    """pppKeDrct"""
    if t == p.time:
        p.f3(c.work[0])[:] = np.frombuffer(k, "<f4", 3, 4)


def _along(pl, p, c, t, k):
    """pppKeMvYpEff: it looks where it flies"""
    if _stepping(p) and p.f3(c.work[1]).any():
        _facing(p.f3(c.work[1]), p.i3(c.work[0]))


def _born_rnd6(pl, p, c, t, k):
    """pppKeBornRnd6: at a model's points, looking away from the model's middle"""
    n, every, dice = k[6], k[7], k[8]
    if not _stepping(p) or pl.quiet or not every:
        return
    w = c.work[0]
    if p.work[w + 2] == 0:
        p.work[w + 2] = every
        prog, at, also, ang = struct.unpack_from("<4i", k, 12)
        if prog == -1 or also == -1:
            return

        def make(v):
            q = pl.birth(pl.slots[prog], p)
            q.f3(at)[:] = v
            _facing(v, q.i3(ang))
            q.i3(ang)[1] = 0
        _from_points(pl, p, w, struct.unpack_from("<h", k, 4)[0], dice, n, make)
    p.work[w + 2] -= 1


def _born_rnd3(pl, p, c, t, k):
    """pppKeBornRnd3: like 5, but the dice say when: each 1 bit of the key's mask halves the chance"""
    if not _stepping(p) or pl.quiet or k[7] == 0xFF:
        return
    if k[7] & pl.rand.next() >> 8:
        return
    prog, at, also, vel = struct.unpack_from("<4i", k, 12)
    if prog == -1 or also == -1:
        return

    def make(v):
        q = pl.birth(pl.slots[prog], p)
        q.f3(at)[:] = place = (p.rot @ v + p.pos).astype(F)
        q.f3(vel)[:] = norm((place - p.pos).astype(F))
    _from_points(pl, p, c.work[0], struct.unpack_from("<h", k, 4)[0], k[8], k[6], make)


# ---- pppKeTh: lightning, a thread that looks for its target with dice in hand
# The recordings hold no lightning (the recorder could not place those draws), so it is not drawn here either. It is played all
# the same: it throws dice, and everything behind it in the effect gets other ones without that
class Target:
    __slots__ = ("pos", "far", "near", "pull", "next")          # within `far` it pulls harder, within `near` the thread has arrived


def _target(pl, prog, at):
    if prog == -1 or not pl.slots[prog].run:
        return None
    return pl.slots[prog].run[0].pool.get(at)


def _target_step(pl, p, c, t, k):
    """pppKeThTp: a point that draws lightning"""
    tp = p.pool.get(c.work[0])
    if tp is None:
        tp = p.pool[c.work[0]] = Target()
        tp.pos, tp.far, tp.near, tp.pull, tp.next = np.zeros(3, F), F(0), F(0), F(0), (-1, 0)
    if t == p.time:
        near, far, pull = np.frombuffer(k, "<f4", 3, 4)
        tp.near, tp.far, tp.pull, tp.next = near, far, pull, struct.unpack_from("<2i", k, 16)
    if _stepping(p):
        tp.pos = p.pos.copy()


class Thread:
    """adds = what moves by itself: length in steps of the way, width, smoothness, pull"""
    __slots__ = ("pts", "dirs", "head", "long", "tail", "flags", "target", "adds", "way", "angle")


def _thread(p, at):
    th = p.pool.get(at)
    if th is None:
        th = p.pool[at] = Thread()
        th.pts, th.adds, th.way, th.angle = None, np.zeros(4, F), F(0), F(0)
    return th


THREAD_ADDS = (0x48, 0x30, 0x44, 0x4C)                  # pppKeTh's key; pppKeThSft's: 0x2C, 0x24, 0x28, 0x30


def _thread_shift(pl, p, c, t, k):
    """pppKeThSft: moves the thread's numbers. Its colours and width are not played: nobody sees them"""
    if _stepping(p):
        own, th = p.pool.setdefault(c.work[0], np.zeros(4, F)), _thread(p, c.work[1])
        if t == p.time:
            own += np.frombuffer(k, "<f4", 4, 0x24)[[2, 0, 1, 3]]
            if t == 0 and not p.looped:
                return
        th.adds += own


def _thread_step(pl, p, c, t, k):
    if not _stepping(p):
        return
    th, (size, room) = _thread(p, c.work[0]), next(((POOLS[q.id], q.work[0]) for q in p.slot.prog.commands if q.id in POOLS), (0, 0))
    look = norm((p.rot @ p.f3(c.work[2])).astype(F))
    if t == p.time:
        if t == 0 and th.pts is None and size:
            th.pts, th.dirs = np.zeros((size, 3), F), np.zeros((size, 3), F)
            th.pts[0], th.dirs[0], th.head, th.long, th.tail = p.pos, look, 0, F(0), 0
            th.target = struct.unpack_from("<2i", k, 4)
            th.flags = 0x100 | (0x80 if k[0x55] else 0) | (0x200 if k[0x58] else 0) | (0 if k[0x56] else 0x400)
            # a thread ends with four words of its own. In LIMIT_EX100.a.us 55 the picture's speed-up lies right there: the ring
            # grows without its brake (DATA + EXE, matches the recording)
            struct.pack_into("<4I", p.work, room + 0x60 + size * 0x30, 0, 0x11000000, 0x14000000, 0x11000000)
        th.adds += [F(struct.unpack_from("<f", k, o)[0]) for o in THREAD_ADDS]
        th.way = F(F(struct.unpack_from("<f", k, 0x2C)[0]) / F(size - 1))
        # KH2 turns degrees into radians and then takes them times pi once more (EXE)
        th.angle = F(F(F(struct.unpack_from("<H", k, 0x50)[0]) * F(math.pi)) * F(math.pi / 180))
    if th.pts is None or th.flags & 0x10:
        return
    if th.flags & 0x200:
        th.pts[th.head], th.dirs[th.head] = p.pos, look
    _thread_grow(pl, th, size)


def _thread_grow(pl, th, size):
    flags, faster, smooth, pull = th.flags, F(th.adds[0] / th.way), th.adds[2], th.adds[3]
    if flags & 0x800:
        flags = flags & ~0x800 | 0x40
    was, new = int(th.long), F(th.long + faster)
    more = over = int(new) - was
    if not flags & 4 and size - 1 <= int(new):          # as long as it gets: it stops growing, or its end comes after
        over = int(new) - (size - 1)
        if flags & 0x80:
            flags = flags & ~0x200 | 0x24
        else:
            more, new = more - over, F(size - 1)
    tail = th.tail
    if flags & 0x20:
        tail += over
        if was <= tail:
            th.flags |= 0x10                            # gone
            return
        th.head = (th.head + over) % size
    goal = _target(pl, *th.target)
    if goal is None:                                    # KH2 then reads a place without a target: GUESS the thread goes
        th.flags |= 0x10
        return
    h, at = th.head, th.pts[th.head].copy()
    way = th.dirs[h].copy()
    old = was - tail
    last = more + old

    def steer(way):
        to = (goal.pos - at).astype(F)
        far, by = F(math.sqrt(float(to @ to))), pull
        if far < goal.far:
            by = F(F(goal.pull - F(F(F(far - goal.near) * goal.pull) / F(goal.far - goal.near))) + pull)
        way = blend(norm(to), way, by)
        way = norm(way) if flags & 0x400 else way
        u = pl.rand.next()
        a = F(F(F(u % 1001 - 500) * th.angle) / F(500))
        return (_turn(u % 3, F(math.sin(a)), F(math.cos(a))) @ way).astype(F)

    def settle(way, i):
        way = blend(way, th.dirs[i], smooth)
        return norm(way) if flags & 0x400 else way

    if flags & 0x120 == 0x100:
        way = settle(steer(way), h)
    i = 0
    while True:
        to = (goal.pos - at).astype(F)
        if F(math.sqrt(float(to @ to))) < goal.near:    # arrived: on to the next target, or the end
            onward = _target(pl, *goal.next)
            if onward is None:
                flags |= 0x800
                new = F(tail + i)
                if flags & 0x80:
                    flags |= 0x20
                break
            if i == 0:
                th.target = goal.next
            goal = onward
        if last < i + 1:
            break
        h = (h + 1) % size
        at = (at + way * th.way).astype(F)
        th.pts[h] = at
        way = steer(way)
        if i + 1 <= old:
            way = settle(way, h)
        th.dirs[h] = way
        i += 1
    th.tail, th.long, th.flags = tail, new, flags


def blend(a, b, t):
    return (b * F(F(1) - t) + a * t).astype(F)


def _thread_rewind(pl, p, c):
    _thread(p, c.work[0]).adds[:] = 0


# ---- pictures and models
def animate(shape, st, speed, late=True):
    """st = [clock, next frame, drawn frame]; a frame's length and loop flag are read one step late, as KH2 does
    (not in a trail)"""
    length, flag = shape.frames[st[2] if late else st[1]][:2]
    st[2] = st[1]
    st[0] += speed
    if st[0] >= length:
        st[0] -= length
        st[1] += 1
        if st[1] >= len(shape.frames):
            st[0] = 0
            st[1] = 0 if flag < 0 else st[1] - 1


def _shape_step(pl, p, c, t, k):
    number, speed = struct.unpack_from("<ih", k, 4)
    if number != 0xFFFF and _stepping(p):
        animate(pl.dpd.shape(number), p.pool[c.work[0]], speed)


def _shape_start(pl, p, c):
    p.pool[c.work[0]] = [0, 0, 0]


def _draw_shape(pl, p, c, k, step, out):
    number, = struct.unpack_from("<i", k, 4)
    if number != 0xFFFF:
        axes, m, at = p.draw
        pl.sprite(out, number, p.pool[c.work[0]][2], p.rgba(c.work[1]), axes, m, at, sort=not k[0xF], since=p.since)


def _model(pl, p, out, number, rgba, sort, scroll=(0.0, 0.0), blend=None):
    if number == 0xFFFF or rgba[3] == 0:
        return
    mdl = pl.dpd.model(number)
    axes, m, at = p.draw
    verts = (mdl.verts if p.mime is None else p.mime).astype(F) @ m.T
    by_face = sort & 3 == 1
    for tex, ids, uv, col in mdl.parts:
        if tex is not None and scroll != (0.0, 0.0):
            w, h = tex_key(tex)[2:]
            uv = uv + [int(F(scroll[0]) * F(65536)) // (w << 4), int(F(scroll[1]) * F(65536)) // (h << 4)]
        emit(out, tex, mdl.blend if blend is None else blend, axes, at, verts[ids], uv, vertex_colours(col, rgba), sort=not sort & 2,
             age=0 if p.since is None else pl.calls - p.since, clamp=0 if mdl.flags & 4 else CLAMP)
        if by_face:                                     # KH2 sorts its faces one by one; the recorder did not catch those
            (page, program, flags), rest = out[-1][0][:3], out[-1][0][3:]
            out[-1] = ((page, program, flags | LEFT_OUT) + rest, out[-1][1])


def _draw_model(pl, p, c, k, step, out):
    _model(pl, p, out, struct.unpack_from("<i", k, 4)[0], p.rgba(c.work[0]), k[8])


def _draw_semi3(pl, p, c, k, step, out):
    """pppDrawMdlSemi3: the key names the blend"""
    _model(pl, p, out, struct.unpack_from("<i", k, 4)[0], p.rgba(c.work[0]), k[10], blend=k[8])


def _draw_blade(pl, p, c, k, step, out):
    """pppRyjDrawShipolyBone: a model bent along the last ways of the weapon's two ends. The recorder has no weapon, so both ends
    rest at the owner and the whole band is one point without alpha. Ours is that too: the bending is not written"""
    number, rgba = struct.unpack_from("<i", k, 4)[0], p.rgba(c.work[0])
    if number != 0xFFFF and rgba[3]:
        mdl = pl.dpd.model(number)
        for tex, ids, _uv, col in mdl.parts:
            if len(ids) % 6:
                raise Unsupported("a blade's band of triangles")
            # across the page from 1/256 to 255/256; along it a band without length runs from 0 to the number before 0
            high = 0xFF0
            uv = np.tile(np.array([(0, high), (0, 16), (0xFFFF, high), (0xFFFF, high), (0, 16), (0xFFFF, 16)], float), (len(ids) // 6, 1))
            white = np.full_like(col, 255.0)
            white[:, 3] = 0
            emit(out, tex, mdl.blend, WORLD, pl.pos, np.zeros((len(ids), 3), F), uv, vertex_colours(white, rgba), sort=not k[8] & 2,
                 age=pl.calls)                          # it does not even follow the owner


def _ts3_step(pl, p, c, t, k):
    """pppDrawMdlTs3: the picture slides over the model: place, speed and speed-up for across and down"""
    if _stepping(p):
        for i in (0, 12):
            s = p.f3(c.work[2] + i)
            s[1] += s[2]
            s[0] += s[1]
        if t == p.time:
            s = np.frombuffer(p.work, F, 6, c.work[2])
            s += np.frombuffer(k, "<f4", 6, 8)


def _draw_ts3(pl, p, c, k, step, out):
    s = np.frombuffer(p.work, F, 6, c.work[2])
    _model(pl, p, out, struct.unpack_from("<i", k, 4)[0], p.rgba(c.work[0]), k[0x20], (float(s[0]), float(s[3])))


def _slide_step(pl, p, c, t, k):
    """pppDrawMdlLoop / Z: the same, on through the loops: [across, speed, speed-up, down, speed, speed-up]"""
    key = np.frombuffer(k, "<f4", 6, 8)
    s = p.pool.get(c.work[2])
    if s is None:
        s = p.pool[c.work[2]] = np.array([key[0], 0, 0, key[3], 0, 0], F)
    if _stepping(p):
        if t == p.time:
            s[[1, 2, 4, 5]] += key[[1, 2, 4, 5]]
        if not pl.quiet:
            for i in (0, 3):
                s[i + 1] += s[i + 2]
                s[i] = np.fmod(F(s[i + 1] + s[i]), F(32768))


def _slide_rewind(pl, p, c):
    if c.work[2] in p.pool:
        p.pool[c.work[2]][[1, 2, 4, 5]] = 0


def _draw_slide(pl, p, c, k, step, out):
    s = p.pool[c.work[2]]
    _model(pl, p, out, struct.unpack_from("<i", k, 4)[0], p.rgba(c.work[0]), k[0x22], (float(s[0]), float(s[3])),
           None if k[0x20] == 0xFF else k[0x20])


def _mime_step(pl, p, c, t, k):
    """pppVtMime: how far the points are from one model to the other: place, speed, speed-up"""
    if _stepping(p):
        s, key = p.f3(c.work[0]), np.frombuffer(k, "<f4", 3, 12)
        s[1] += s[2]
        s[0] += s[1]
        if t == p.time:
            s[0] += key[0]
            s[1] += key[1] if key[1] >= -1e38 else F(0)                  # the smallest number = leave it
            s[2] += key[2]


def _mime(pl, p, c, k, step, out):
    a, b = struct.unpack_from("<2i", k, 4)
    if a != 0xFFFF or b != 0xFFFF:
        v, w = pl.dpd.model(a).verts, pl.dpd.model(b).verts
        far = (w[:len(v)].astype(np.int32) - v).astype(F) * p.f3(c.work[0])[0]
        p.mime = np.trunc(far + v.astype(F)).astype(np.int32).astype(np.int16)


# ---- pppRyjMegaBirth: a fountain that keeps its own drops
class Drop:
    __slots__ = ("pos", "dir", "anim", "life", "tint", "age", "angle", "spin", "spin2", "size", "grow", "grow2", "speed", "fall", "dim", "seen",
                 "frame", "age0", "fades")


def _spread(pl, how, full):
    """a distance of 0 .. full, by the key's distribution number"""
    r = pl.rand.unit
    if how == 1:
        r()
        return F(r() * full)
    if how == 2:
        a = r()
        return F(F(a * full) * r())
    if how == 3:
        a = r()
        return F(full - F(F(F(full * a) * r()) * F(0.7)))
    if how == 4:
        a, b, d, e = r(), r(), r(), r()
        return F(F(F(F(a * full) * b) * d) * e)
    if how == 5:
        a, b, d = r(), r(), r()
        return F(full - F(F(F(F(full * a) * b) * d) * F(0.5)))
    return full


def _share(pl, how):
    """which model point, 0 .. 1, by the same number"""
    r = pl.rand.unit
    if how == 1:
        r()
        return r()
    if how in (2, 3):
        a, b, d = r(), r(), r()
        return F(F(d * b) * a) if how == 2 else F(F(1) - F(F(d * b) * a))
    if how == 4:
        a, b, d, e = r(), r(), r(), r()
        return F(F(F(e * b) * a) * d)
    a, b, d, e, g = r(), r(), r(), r(), r()
    return F(F(1) - F(F(F(F(g * b) * a) * d) * e))


def _getf(k):
    return lambda o: F(struct.unpack_from("<f", k, o)[0])


def _drop(pl, p, k, alpha, st):
    f, unit, d = _getf(k), pl.rand.unit, Drop()
    kind, how = k[0x26], k[0xC8]
    stretch = np.array([f(0xBC), f(0xC0), f(0xC4)], F)
    d.pos, d.dir = np.zeros(3, F), np.zeros(3, F)
    if kind < 8:
        wide = F(k[0x27])
        turns = [F(F(F(F(unit() * F(wide + wide)) - wide) * F(math.pi)) / F(180.0)) for _ in range(3)]
        if kind in (2, 3):
            turns[0] = turns[1] = F(0)
        m = np.eye(3, dtype=F)
        for axis in (2, 1, 0):
            if turns[axis] != 0:
                m = (_turn(axis, F(math.sin(turns[axis])), F(math.cos(turns[axis]))) @ m).astype(F)
        d.dir = norm((m @ np.array([f(0x8C), f(0x90), f(0x94)], F) * stretch).astype(F))
    far = f(0xB8)
    if 6 <= kind <= 9:
        points, = struct.unpack_from("<h", k, 0xD0)
        if points >= 0:
            verts, ids = _points(pl, p, points)
            if 1 <= how <= 5:
                i = int(F(F(len(ids)) * _share(pl, how)))
            else:
                i = 0 if st["point"] >= len(ids) else st["point"]
                st["point"] = i + 1
            d.pos = (verts[ids[i]].astype(F) * stretch).astype(F)
            if kind > 7:
                d.dir = norm(d.pos)
    elif kind < 4 or kind > 9:
        if far != 0:
            d.pos = (d.dir * _spread(pl, how, far)).astype(F)
    else:
        if far != 0:
            if how == 1:
                unit()
            half = F(far * F(0.5))
            d.pos = (np.array([F((_spread(pl, how, far) if how in (2, 3, 4, 5) else F(unit() * far)) - half) for _ in range(3)], F)
                     * stretch).astype(F)
    d.tint = [s8(F(unit() * F(b * 2)) - F(b >> 1)) for b in k[0x48:0x4C]]
    d.dim = F(alpha) if k[0x24] else F(0)
    d.seen = F(0) if k[0xD3] else F(1)
    d.fades = k[0x24], k[0x25], k[0xD3], k[0xD4]                    # steps to fade in / out, to grow / shrink: those of its birth
    d.angle, d.spin, d.spin2 = s16(F(f(0x7C) * F(32768)) / F(180)), s16(F(f(0x80) * F(32768)) / F(180)), 0
    bits = k[0xCB]
    if bits:
        d.spin2 = s16(F(F(unit() * f(0x88)) * F(32768)) / F(180))
        if (bits & 3 == 3 and unit() > F(0.5)) or bits & 3 == 2:
            d.spin2 = -d.spin2
    if bits & 4:
        d.angle = s16(d.angle + d.spin2)
    if bits & 8:
        d.spin = s16(d.spin + d.spin2)
    d.size, d.grow, d.grow2 = [f(0x4C), f(0x50)], [f(0x58), f(0x5C)], [F(0), F(0)]
    bits = k[0xCA]
    if bits:
        a = F(f(0x70) * unit())
        b = a if bits & 0x20 else F(unit() * f(0x74))
        if bits & 3 == 2:
            a, b = -a, -b
        elif bits & 3 == 3 and bits & 0x20:
            if unit() > F(0.5):
                a, b = -a, -b
        elif bits & 3 == 3:
            a = -a if unit() > F(0.5) else a
            b = -b if unit() > F(0.5) else b
        d.grow2 = [a, b]
    for i in range(2):
        if bits & 4:
            d.size[i] = F(d.grow2[i] + d.size[i])
        if bits & 8:
            d.grow[i] = F(d.grow2[i] + d.grow[i])
    for i in range(2):
        if k[0xD2] in (i + 1, 3) and unit() > F(0.5):
            d.size[i] = -d.size[i]
    d.speed, d.fall = f(0xA4), f(0xB0)
    if f(0xAC) != 0:
        d.speed = F(F(F(F(f(0xAC) * F(2)) * unit()) - f(0xAC)) + d.speed)
    if f(0xD8) != 0:
        d.fall = F(F(F(F(f(0xD8) * F(2)) * unit()) - f(0xD8)) + d.fall)
    d.life = (struct.unpack_from("<h", k, 0x22)[0] or -1) & 0xFFFF
    d.age, d.anim = 0, [0, 0, 0]
    return d


def _drop_step(d, k, down, alpha):
    f = _getf(k)
    d.angle = s16(d.angle + d.spin)
    d.spin = s16(F(F(d.spin) + (F(F(d.spin2) + f(0x84)) if k[0xCB] & 0x10 else f(0x84))))
    for i in range(2):
        d.size[i] = F(d.grow[i] + d.size[i])
        d.grow[i] = F(d.grow[i] + (F(d.grow2[i] + f(0x64 + 4 * i)) if k[0xCA] & 0x10 else f(0x64 + 4 * i)))
    d.speed = F(d.speed + f(0xA8))
    if not k[0xCE]:                         # a brake stops at rest, it does not turn the drop round
        v0, a = f(0xA4), f(0xA8)
        if (v0 > 0 > a and d.speed < 0) or (v0 < 0 < a and d.speed > 0):
            d.speed = F(0)
    d.fall = F(f(0xB4) + d.fall)
    d.pos = ((d.pos + d.dir * d.speed).astype(F) + down * d.fall).astype(F)
    if struct.unpack_from("<h", k, 0x22)[0]:
        d.life = (d.life - 1) & 0xFFFF
    d.age = (d.age + 1) & 255
    fin, fout, sin, sout = d.fades
    if fin and d.age <= fin:
        d.dim = F(d.dim - F(F(alpha) / F(fin)))
    if fout and d.life <= fout:
        d.dim = F(F(F(alpha) / F(k[0x25])) + d.dim) if k[0x25] else F(math.inf)      # divides by the key in force (EXE): gone at once
    if sin and d.age <= sin:
        d.seen = F(F(d.age) / F(sin))
    if sout and d.life <= sout:
        d.seen = F(F(d.life) / F(sout))


def _mega_birth(pl, p, c, k, step, out):
    number, speed = struct.unpack_from("<ih", k, 4)
    if k[0xC9]:
        raise Unsupported("a fountain with colours of its own")
    st = p.pool.get(c.work[2])
    if st is None:
        st = p.pool[c.work[2]] = {"drops": [None] * struct.unpack_from("<H", k, 0x1C)[0], "wait": 0, "point": 0,
                                  "down": norm(np.array(struct.unpack_from("<3f", k, 0x98), F))}
    if number == 0xFFFF:
        return
    base, shape, drops, own = p.rgba(c.work[1]), pl.dpd.shape(number), st["drops"], k[0xCC]
    source = (np.diag(pl.size).astype(F) if k[0x26] in (1, 3, 5, 7, 9) else pl.rot, pl.pos)
    mine = (p.rot, p.pos)
    if step:
        each, every = struct.unpack_from("<2H", k, 0x1E)
        st["wait"] = (st["wait"] + 1) & 0xFFFF
        n = 0
        for i, d in enumerate(drops):
            if d is not None and d.life:
                _drop_step(d, k, st["down"], base[3])
                animate(shape, d.anim, speed)
            elif every <= st["wait"] and n < each:
                d = drops[i] = _drop(pl, p, k, base[3], st)
                # its own matrix, kept from its birth: 1 = the source's, 2 = the particle's, 3 = both
                d.frame = {1: source, 2: mine}.get(own) or (_both(source, mine) if own == 3 else None)
                d.age0 = pl.calls if own in (1, 3) else None
                n += 1
        if n:
            st["wait"] = 0
    now = _both(source, mine)
    for d in drops:
        if d is None or not d.life:
            continue
        sx, sy = (F(s * d.seen) if d.seen < 1 else s for s in d.size)
        m = np.diag(np.array([sx * pl.size[0], sy * pl.size[1], sx * pl.size[0]], F))
        if d.angle:
            m = (m @ turn(2, d.angle)).astype(F)
        if own:
            now = _both(source, d.frame) if own == 2 else _both(d.frame, mine)
        rgba = [min(max(d.tint[i] + base[i], 0), 255) for i in range(3)]
        rgba.append(min(max(int(F(F(d.tint[3]) + F(base[3])) - d.dim) if d.dim < 1e9 else 0, 0), 0x7F))
        at, slip = (now[0] @ d.pos + now[1]).astype(F), None
        if p.faces and not own:                     # the drops fly along the camera's axes
            at, slip = now[1], (now[0] @ d.pos).astype(F)
        pl.sprite(out, number, d.anim[2], rgba, FRONT, m, at, bool(k[0xF]), not k[0xF], slip, d.age0)


def _both(a, b):
    """matrix a after matrix b"""
    return (a[0] @ b[0]).astype(F), (a[0] @ b[1] + a[1]).astype(F)


# ---- trails: pictures in a row along the way a particle went
class Trail:
    __slots__ = ("points", "born", "head", "anim", "clock", "seed", "tint")

    def __init__(self, n, seed=0):
        self.points, self.born = np.zeros((n, 3), F), [0] * n
        self.head, self.anim, self.clock, self.seed = 0, [0, 0, 0], 0, seed
        self.tint = np.zeros((6, 4), np.int16)          # both ends' colours, then first and second step of the one and of the other

    def keep(self, pl, p, world):
        """notes where the particle is, the newest at head; a new trail is all one point"""
        at = pl.world(p.pos) if world else p.pos
        if p.time == 0 and not p.looped:
            self.points[:] = at
            self.born = [pl.calls] * len(self.born)
        self.head = (self.head or len(self.points)) - 1
        self.points[self.head], self.born[self.head] = at, pl.calls


def _walk(tr, gap, shrink, count, first):
    """the trail's places, `gap` apart along the line through the noted points (each gap `shrink` smaller than the last);
    yields (number, place, the call of the note in front of it)"""
    pts, n = tr.points, len(tr.points)
    i = (tr.head + 1) % n
    at, old, new = pts[tr.head].copy(), pts[tr.head], pts[i]
    way = (new - old).astype(F)
    size = far = F(math.sqrt(float(way @ way)))
    left, was = gap, (tr.born[tr.head], tr.born[i])
    if first:
        yield 0, at, tr.born[tr.head]
    for k in range(1, count if gap != 0 else 1):
        gap = F(gap - shrink)
        if gap <= 0:
            return
        while far < gap:
            i = (i + 1) % n
            if i == tr.head:
                return
            old, new, was = new, pts[i], (was[1], tr.born[i])
            way = (new - old).astype(F)
            left = F(left - size)
            size = F(math.sqrt(float(way @ way)))
            far = F(far + size)
        at = ((way * F(left / size)).astype(F) + old).astype(F)
        left, far = F(left + gap), F(far - gap)
        yield k, at, was[0]


def _row(pl, p, out, c, k, ends, gap, count, first, world, sort, look, one_go):
    """draws a trail. ends = (colour now, colour at the end); look(number of the picture) -> (frame, size, turn)"""
    tr = p.pool[c.work[0]]
    number, = struct.unpack_from("<i", k, 4)
    s0, s1 = struct.unpack_from("<2f", k, 0xC)
    own = F(F(p.rgba(c.work[1])[3]) * F(1 / 128))
    tint, end = np.array(ends[0], F), np.array(ends[1], F)
    tint[3], end[3] = tint[3] * own, end[3] * own
    n = F(count - 1)
    step, thin = ((tint - end).astype(F) * F(F(1) / n)).astype(F), F(F(F(s0) - F(s1)) / n)
    done, size = 0, F(s0)
    for i, at, since in _walk(tr, F(gap), F(F(thin / F(s0)) * F(gap)), count, first):
        while done < i:
            tint, size, done = (tint - step).astype(F), F(size - thin), done + 1
        frame, big, angle = look(size)
        m = (p.rot * pl.size[None, :] * big).astype(F)
        if angle:
            s, co = SIN[angle >> 4 & 0xFFF], SIN[(angle + 0x4000) >> 4 & 0xFFF]
            x, y = m[:, 0].copy(), m[:, 1].copy()
            m[:, 0], m[:, 1] = x * co + y * s, y * co - x * s
        pl.sprite(out, number, frame, [int(x) & 255 for x in tint], FRONT, m, at if world else pl.world(at), one_go, sort, None, since if world else None)


def _tail2_start(pl, p, c):
    p.pool[c.work[0]] = Trail(31)


def _tail2_step(pl, p, c, t, k):
    """pppKeShpTail2X"""
    if _stepping(p):
        tr = p.pool[c.work[0]]
        tr.keep(pl, p, k[0x26])
        number, speed = struct.unpack_from("<ih", k, 4)
        animate(pl.dpd.shape(number), tr.anim, speed, False)


def _draw_tail2(pl, p, c, k, step, out):
    if struct.unpack_from("<i", k, 4)[0] != 0xFFFF:
        tr = p.pool[c.work[0]]
        _row(pl, p, out, c, k, (list(k[0x14:0x18]), list(k[0x18:0x1C])), struct.unpack_from("<f", k, 0x1C)[0],
             struct.unpack_from("<H", k, 0x20)[0], k[0x22], k[0x26], not k[0x27], lambda size: (tr.anim[2], size, 0), True)


def _tail3_start(pl, p, c):
    p.pool[c.work[0]] = Trail(28, pl.rand.next())


def _tail3_rewind(pl, p, c):
    p.pool[c.work[0]].tint[:] = 0


def _tail3_step(pl, p, c, t, k):
    """pppKeShpTail3X: every picture has its own frame, size and turn; the two end colours move by themselves"""
    if _stepping(p):
        tr = p.pool[c.work[0]]
        tr.keep(pl, p, k[0x53])
        s = tr.tint
        s[2] += s[3]
        s[0] += s[2]
        s[4] += s[5]
        s[1] += s[4]
        if t == p.time:
            s += np.frombuffer(k, "<i2", 24, 0x20).reshape(6, 4)


def _draw_tail3(pl, p, c, k, step, out):
    number, speed = struct.unpack_from("<2i", k, 4)
    if number == 0xFFFF:
        return
    tr, shape, few, turns = p.pool[c.work[0]], pl.dpd.shape(number), F(struct.unpack_from("<f", k, 0x14)[0]), struct.unpack_from("<H", k, 0x1E)[0]
    dice = [tr.seed]

    def look(size):
        u = dice[0] = (dice[0] * 0x80D + 7) & 0xFFFF
        return ((tr.clock + u) // shape.frames[0][0] % len(shape.frames), F(F(F(1) - F(F(F(u) / F(65535)) * few)) * size), u if turns else 0)
    _row(pl, p, out, c, k, (tr.tint[0] >> 7, tr.tint[1] >> 7), struct.unpack_from("<f", k, 0x18)[0], k[0x1C], k[0x1D], k[0x53], not k[0x54], look, False)
    if _stepping(p):
        tr.clock += speed


# ---- pppEiDrawShipoly: a ribbon along the way a particle went
class Ribbon:
    __slots__ = ("pts", "born", "n", "head", "key", "push", "shift", "pull", "force", "scroll", "m")

    def __init__(self):
        self.pts, self.born, self.n, self.head, self.key = None, None, 0, 0, None
        self.push, self.force = np.zeros(3, F), np.zeros(3, F)                  # value, step, step's step
        self.shift, self.pull = np.zeros((3, 3), F), np.zeros((3, 3), F)
        self.scroll = [F(0), F(0)]                                              # across, down


def _ribbon_step(pl, p, c, t, k):
    if not _stepping(p):
        return
    rb = p.pool.setdefault(c.work[3], None) or Ribbon()
    p.pool[c.work[3]] = rb
    rb.key = rb.key or k
    if k[9] == 0 or k[0x11] > 1:
        raise Unsupported("a ribbon of kind %d / %d" % (k[9], k[0x11]))
    if not k[10]:
        rb.m = p.rot.copy()
    if rb.pts is None:
        size = min(max(k[11], 4), 128)
        rb.pts, rb.born = np.zeros((size, 4), F), [0] * size
        for bit, i in ((1, 0), (2, 1)):                                         # the picture starts anywhere
            if k[0x9F] & bit:
                rb.scroll[i] = pl.rand.unit()
    size = len(rb.pts)
    if not k[10]:
        rb.pts[rb.head] = (*(pl.world(p.pos) if k[0x11] else p.pos), rb.push[0] if k[0x1C] else 1)
        rb.born[rb.head] = pl.calls
        rb.n = min(rb.n + 1, size)
    key = np.frombuffer(k, "<f4", 0x24, 0)
    at_key = t == p.time
    old = [(rb.head - i) % size for i in range(1, rb.n)]
    if k[0x1C]:                                         # the notes drift away from their middle, each at its own speed
        # once the ribbon takes no more notes the first one counted is a slot never written: KH2 finds old memory there, we zeros.
        # That is all that keeps P_EX100.a.us 56 from its recording (0.2 cm after 0.3 s); nobody could play those bytes back
        mid = np.zeros(3, F)
        for i in range(rb.n):
            mid = (mid + rb.pts[(rb.head - i) % size][:3]).astype(F)
        mid = (mid * F(F(1) / F(rb.n))).astype(F)
        for i in old[:max(rb.n - 3, 0)]:
            rb.pts[i, :3] += norm((rb.pts[i, :3] - mid).astype(F)) * rb.pts[i, 3]
        rb.push[1] += rb.push[2]
        rb.push[0] += rb.push[1]
        if at_key:
            rb.push += key[0xB:0xE]
    if k[0x1D]:                                         # all of them drift one way
        rb.pts[old, :3] += rb.shift[0]
        rb.shift[1] += rb.shift[2]
        rb.shift[0] += rb.shift[1]
        if at_key:
            rb.shift += key[0xE:0x17].reshape(3, 3)
    if k[0x1E]:                                         # a point draws them
        to = rb.pull[0] if k[0x1E] == 2 else (rb.m @ rb.pull[0]).astype(F)        # turned with the particle, not moved (EXE)
        for i in old:
            way = (to - rb.pts[i, :3]).astype(F)
            far = F(F(math.sqrt(float(way @ way))) / key[0x23])
            rb.pts[i, :3] += norm(way) * F(F(F(1) - min(max(far, F(0)), F(1))) * rb.force[0])
        rb.pull[1] += rb.pull[2]
        rb.pull[0] += rb.pull[1]
        rb.force[1] += rb.force[2]
        rb.force[0] += rb.force[1]
        if at_key:
            rb.pull += key[0x17:0x20].reshape(3, 3)
            rb.force += key[0x20:0x23]
    if not k[10]:
        rb.head = (rb.head + 1) % size


def _ribbon_rewind(pl, p, c):
    rb = p.pool.get(c.work[3])
    if rb:
        key = np.frombuffer(rb.key, "<f4", 0x24, 0)
        rb.push[0] -= key[0xB]
        rb.shift[0] -= key[0xE:0x11]
        rb.pull[0] -= key[0x17:0x1A]
        rb.force[0] -= key[0x20]
        for a in (rb.push, rb.shift, rb.pull, rb.force):
            a[1:] = 0


def spline(pts):
    """a natural cubic curve through the points: what at() needs besides them"""
    n = len(pts)
    d = (pts[1:] - pts[:-1]).astype(F)
    out, w = np.zeros_like(pts), [F(4)] * n
    out[1] = d[1] - d[0]
    for i in range(1, n - 2):
        c = F(F(1) / w[i])
        out[i + 1] = (d[i + 1] - d[i]).astype(F) - out[i] * c
        w[i + 1] = F(F(4) - c)
    for i in range(n - 2, 0, -1):
        out[i] = (out[i] - out[i + 1]).astype(F) / w[i]
    return out


def at(pts, bend, t):
    i = int(t)
    f = F(t - F(i))
    if i + 1 >= len(pts):
        return pts[-1].copy()
    a, b = bend[i], bend[i + 1]
    x = ((b - a).astype(F) * f + a * F(3)).astype(F)
    x = (x * f + ((pts[i + 1] - pts[i]).astype(F) - (a * F(2) + b).astype(F)).astype(F)).astype(F)
    return (x * f + pts[i]).astype(F)


def _draw_ribbon(pl, p, c, k, step, out):
    rb = p.pool.get(c.work[3])
    number, = struct.unpack_from("<i", k, 4)
    getf = _getf(k)
    if k[8]:
        raise Unsupported("a ribbon of shape pictures")
    if rb is None or rb.n < 3:
        return
    n, segs, rows = rb.n, k[0x12], k[0x13] + 1
    order = [(rb.head - 1 - i) % len(rb.pts) for i in range(n)]
    pts = rb.pts[order, :3]
    bend = spline(pts)
    line = np.array([at(pts, bend, F(F(F(j) / F(segs)) * F(n - 1))) for j in range(segs + 1)], F)
    ages = [pl.calls - rb.born[order[0]] + 2.0 * j / segs * (n - 1) if k[0x11] else 0 for j in range(segs + 1)]     # two calls a note
    if not k[0x11]:
        line = (line @ pl.rot.T + pl.pos).astype(F)
    way = np.array([norm(line[min(j, segs - 1)] - line[min(j, segs - 1) + 1]) for j in range(segs + 1)], F)
    wide = (way * F(F(getf(0xC) * p.f3(c.work[1])[0]) * pl.size[0])).astype(F)
    if k[0x10]:                                         # ends in a point
        f = F(1)
        for j in range(segs + 1):
            wide[j] *= f
            f = max(F(f - F(F(1) / F(segs))), F(0))
    # the picture: u along the ribbon (or down it), v the other way; KH2 keeps 0.01 away from its edges
    part = (F(1), F(0.5), F(0.25))
    if k[0x9E] or k[0xA0] & 1:
        raise Unsupported("a ribbon picture laid %d / %d" % (k[0x9E], k[0xA0]))
    lo, hi, deep = F(0.01), F(part[k[0x9C]] - F(0.01)), F(F(part[k[0x9D]] - F(0.01)) - F(0.01))
    full = F(hi - lo)
    u, du = lo, F((F(F(n) / F(len(rb.pts))) * full if k[0xA1] else full) / F(segs))
    long = getf(0x90)
    rgba = p.rgba(c.work[2])
    alpha, f, up, down, over = F(rgba[3]), F(1), F(0), F(0), False
    if k[0x17]:                                         # comes in over the first part, goes out over the rest
        first = F(int(F(F(segs) * getf(0x18))))
        rest = F(F(segs) - first)
        if first > 0:
            f, up = F(0), F(F(1) / first)
        if rest > 0:
            down = F(F(1) / rest)
    corners, uv, col, centre, age = [], [], [], [], []
    for j in range(segs):
        near = far = alpha
        if k[0x17]:
            near = F(alpha * f)
            over = over or bool(f >= 1)
            f = min(max(F(f - down) if over else F(f + up), F(0)), F(1))
            far = F(alpha * f)
        if long > 0:
            d = (line[j] - line[j + 1]).astype(F)
            u1 = F(u + F(F(F(math.sqrt(float(d @ d))) / long) * full))
            after = F(F(u1 - hi) + lo) if u1 > hi else u1
        else:
            u1 = F(u + du)
            after = min(u1, hi)
        side, dside = F(0), F(F(2) / F(rows - 1))
        points = []
        for i in range(rows):
            v = F(F(F(deep * F(F(i) / F(rows - 1))) + F(0.01)) + rb.scroll[1])
            a, b = near, far
            if k[0x16]:                                 # and fades to its sides
                a, b = F(near * side), F(far * side)
                nxt = F(side + dside)
                if nxt < 1:
                    side = max(nxt, F(0))
                else:
                    side, dside = F(1), -dside
            w = F(1 - 2 * i / (rows - 1))
            for e, x, al in ((j, u, a), (j + 1, u1, b)):
                x = F(x + rb.scroll[0])
                points.append((line[e], wide[e] * w, (v, x) if k[0xA0] > 1 else (x, v), (*rgba[:3], int(al)), ages[e]))
        for i in range(rows - 1):
            for q in (0, 1, 2, 2, 1, 3):
                a = points[2 * i + q]
                centre.append(a[0]), corners.append(a[1]), uv.append(a[2]), col.append(a[3]), age.append(a[4])
        u = after
    tex = None if number == 0xFFFF else pl.dpd.model(number).parts[0][0]
    rows = np.zeros((len(centre), 14))
    rows[:, :3], rows[:, 3:6], rows[:, 6:8], rows[:, 8] = centre, corners, uv, np.rint(age)
    rows[:, 10:14] = np.rint((np.array(col, F) * F(1 / 225)).astype(float) * 32767.5)       # 225: EXE, not 255
    blend = {0: 0x44, 1: 0x48, 2: 0x42}.get(k[0x15])
    if blend is None:
        raise Unsupported("a ribbon's blend %d" % k[0x15])
    out.append(((tex, 0x2B, 9 if k[9] == 1 else 9 | LEFT_OUT) + BLENDS[blend], rows))
    for i, o in ((0, 0x94), (1, 0x98)) if step else ():
        s = F(rb.scroll[i] + getf(o))
        while s > 1:
            s = F(s - F(1))
        while s < 0:
            s = F(s + F(1))
        rb.scroll[i] = s


def _zero_pool(pl, p, c):
    p.pool.pop(c.work[0], None)


POOLS = {6: 16, 11: 32}             # pppKeThRes16 / 32: room for one thread of so many points
UPDATE = {
    6: _nothing, 11: _nothing, 48: _direct, 126: _target_step, 128: _thread_shift, 129: _thread_step,
    28: _add("f3", "<f4"), 29: _add("i3", "<i4"), 30: _add("f3", "<f4"), 31: _add("h4", "<u2"),            # Accele Ang Scl Col
    36: _add("f3", "<f4"), 37: _add("i3", "<i4"), 38: _add("f3", "<f4"), 39: _add("h4", "<u2"),            # Move Ang Scl Col
    40: _set("f3", "<f4"), 41: _set("i3", "<i4"), 42: _set("f3", "<f4"), 43: _colour,                      # Point Angle Scale Color
    51: _rand("f3", "<f4", 1), 63: _rand("f3", "<f4"), 66: _rand("i3", "<i4"),                             # RandFloat RandFV RandIV
    65: _rand("f3", "<f4", 3, -1), 75: _rand("f3", "<f4", 3, 0, True),                                     # RandDownFV SRandFV
    76: _rand("f3", "<f4", 3, 1, True), 77: _rand("f3", "<f4", 3, -1, True),                               # SRandUpFV SRandDownFV
    47: _along, 84: _nothing, 85: _nothing, 87: _matrix(2, 1, 0), 89: _matrix(0, 2, 1), 90: _matrix(2, 0, 1), 91: _matrix(1, 0, 2),  # Matrix XYZ YZX YXZ ZXY
    93: _matrix_loc, 94: _matrix_scl, 96: _matrix_norot, 99: _matrix_world, 105: _par_matrix, 106: _par_matrix_r,
    112: _draw_matrix, 113: _draw_matrix_to(FRONT), 115: _draw_matrix_to(UPRIGHT), 116: _draw_matrix, 117: _draw_matrix_to(FRONT),
    # the Ryj..World ones count from where the owner stood at the birth: ours stands still
    120: _kept(_draw_matrix), 121: _kept(_draw_matrix_to(FRONT)), 123: _kept(_draw_matrix_to(UPRIGHT)),
    124: _nothing, 125: _nothing, 172: _born_point, 174: _born(False), 177: _born(True), 181: _born_rnd3, 183: _born_rnd5, 184: _born_rnd6,
    210: _add("f3", "<f4", True), 211: _add("i3", "<i4", True), 212: _add("f3", "<f4", True),              # Move Ang Scl Loop
    213: _set_loop("f3", "<f4"), 214: _set_loop("i3", "<i4"), 215: _set_loop("f3", "<f4"),                 # Point Angle Scale Loop
    216: _matrix(2, 1, 0), 217: _draw_matrix, 232: _matrix(2, 0, 1), 234: _matrix(1, 0, 2), 236: _born(True),
}
BEFORE = {49: _mime_step, 139: _ts3_step, 142: _shape_step, 155: _tail2_step, 157: _tail3_step,
          218: _slide_step, 219: _slide_step, 241: _ribbon_step}     # right before its own draw
DRAWN = {49: _mime, 137: _draw_model, 138: _draw_semi3, 139: _draw_ts3, 142: _draw_shape, 155: _draw_tail2, 157: _draw_tail3, 200: _draw_blade, 201: _mega_birth, 218: _draw_slide, 219: _draw_slide,
         241: _draw_ribbon}
REWIND = {**{i: _zero([1]) for i in (28, 29, 30, 36, 37, 38, 210, 211, 212)}, 31: _zero([1], 8), 39: _zero([1], 8),
          **{i: _zero([0]) for i in (40, 41, 42, 49)}, 43: _zero([0], 8), 139: _zero([2], 24), 142: _shape_start,
          128: _zero_pool, 129: _thread_rewind, 155: _tail2_start, 157: _tail3_rewind, 177: _zero([0], 4), 213: _unset_loop("f3"), 214: _unset_loop("i3"), 215: _unset_loop("f3"),
          218: _slide_rewind, 219: _slide_rewind, 241: _ribbon_rewind}
START = {99: _matrix_world_start, 142: _shape_start, 155: _tail2_start, 157: _tail3_start}         # everything else starts from zero anyway
# They bend the picture behind them (pppKeShpDtt, pppSnoMdlDttNorm) or put a lens flare over it (pppKeLns..): passes over the whole
# screen, not drawings. The recordings have none either, so nor does the mod; Player.unshown names those an effect uses
SCREEN = frozenset((160, 188, 189, 191, 238))
SCREEN_COPY = frozenset((160, 238))            # .. of these the two that read the picture behind them
NOT_CAUGHT = frozenset((129,))                  # lightning, see pppKeTh
KNOWN = frozenset(UPDATE) | frozenset(DRAWN) | SCREEN


def commands_of(raw):
    """{command id: uses} over every program of a file"""
    count = {}
    for dpd in Pax(raw).dpds.values():
        for e in dpd.effects():
            for p in e.programs:
                for c in p.commands:
                    count[c.id] = count.get(c.id, 0) + 1
    return count


def play(raw, ident, seed=1, most=600):
    """one element of an effect file -> [[(state, [vertex])]] per 60 Hz frame. state and vertex: see
    Player; the texture is the GS register TEX0, tex_key() names its page"""
    pax = Pax(raw)
    return Player(pax.effect(ident), seed, element=pax.element(ident)).play(most)


def tex_key(tex0):
    """(page address, colours' address, width, height) of a TEX0 word: what picture() finds, and the size the UVs count in"""
    return tex0 & 0x3FFF, tex0 >> 37 & 0x3FFF, 1 << (tex0 >> 26 & 15), 1 << (tex0 >> 30 & 15)
