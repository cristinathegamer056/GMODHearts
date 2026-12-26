"""The picture of a KH2 area as layers: triangles, their pictures, sky, haze and the colours for figures (map/<area>.map). Called by bake.py.

  groups(map file) -> [(number, [piece])]                 KH2's drawing groups: which pieces of the model belong together, and to which state of the area
  table(key, map file, on, bigger, keep, moving, log, common, rides) -> dict   what goes into picture.json. common = the bytes of effect/texcommon.dpd | None; bigger(n) -> bytes of the PC's own picture n | None;
                                                          keep(bytes, ending) -> name: stores a picture once
  {v, key, pics: [{file, w, h, clear, turn}], layers: [{cell, pic, how, order, tris}], sky: [{pic, how, times, move, tris}], fog, light, shade: {after, levels, faces}, behind,
   objects: {models, things}, glow: {on, lists: [{pic, how, tris}]}, fx: {sun, loops, faces}}
  cell     KH2's group number; group 0: "q1" .. "q4", the quarters round the area's middle, or "far" (from FAR on)
  how      solid | cut (holes) | alpha (see-through by its corners and its picture) | add (added light)
  the order of layers = the order of drawing: solid and cut ones first, then the see-through ones by KH2's own numbers and lists, through all cells. Of
           these only neighbours with the same picture are one list. Of two solid triangles in one place the one that is later in KH2 is later here
  tris     x, y, z, u, v, r, g, b, a for each corner: GMod's units and axes (the sky's a hundredth of them); u, v of the used part of the picture (1 = its side);
           colours 0 .. 255 (255 = the picture as it is: KH2's 128; no
           colour of tt04 and tt05 is brighter, DATA; alpha is, in pieces that are not see-through: it means nothing there)
  times    the sky's solid pieces: how bright the FINISHED sky is over them, see-through pieces included, by their corners' alpha, KH2's 128 = once
           (cl_townsky.lua brighter()); a see-through piece has no mark of its own: 1. The dome of all areas of the town with a sky has 255
           (DATA); beside footage (2026-12-24) the dark sky is right with it and half as bright without. The houses' solid pieces have 128, but for a few
  bright   (only where a corner is brighter than its picture) the list's r, g, b are KH2's own numbers: 128 = the picture as it is, 255 = twice as bright
  move     the picture's movement: rounds of its used part (u, v) a GFR (1/60 s). Of a layer only where it has one: KH2 moves only a picture that goes round
           (EXE: the GS register CLAMP), and by rounds of its part, whatever that one's size (EXE). DATA: so all falls of the
           terrace run down
  film     (only where its picture has frames: kh2map.films) [[picture, GFR], ..], round and round; `pic` is the first of them. Each is a whole picture: the frame lies in its place in it
  second   true: a piece of SK1, which only a few areas have: a second sky over the first, in the area's haze (cl_townsky.lua)
  clear    the picture has see-through pixels (in the part that is used); turn = it goes round in u, v, else it stops at its edge
  alpha    (only where the PC's file has half the alpha of the area's own: KH2's 128 = full, as it is counted there; DATA: 15 pictures of the town) "whole" = the own one has no hole and
           nothing looks through it: it is drawn without its alpha; "half" = its holes are where it is under a quarter, not under a half
  light    16 colours for figures [r, g, b, a]: 128 = as his picture is; a = how dark his shadow is (EXE). Which one: ground.json light, else the first
  fog      {r, g, b, near, far (u), ends = [least, most]}: of 255 parts of its own colour a thing keeps 255 x (far - d) / (far - near), d = its depth, never less than
           `least`, never more than `most` (EXE; the vertex programs' FogParam). So it does not go on till `far`. The sky SK0 has none (EXE)
  behind   (only where no solid piece of the sky goes all round: rooms) [r, g, b], 0 .. 255: KH2's colour behind everything (EXE). DATA: a room's sky stands before its
           windows only, or there is none; past an open door or over a window's edge one sees this. In most rooms black
  glow     what shines softly over its edges beside the sky (glow.py): lists = those pieces of `layers` once more (the lamps); on = the room has KH2's glow at all (bake.py;
           not there: it cannot be told). No such key: nothing but the sky
  fx       the area's own sun, smoke and water: areafx.py has the fields. Its beams of light are the last of `layers`, cell "fx". No such key: none
  shade    where the figures' shadows lie (cl_townshadow.lua): {after, levels, faces}. KH2 draws a figure's silhouette, seen from straight above (the light stands 100 km up in
           every room: EXE), on each piece whose flags have not bit 0 and whose group is of his level, one more or one less (EXE)
    faces    [level, x, y, z, ..] three corners each, of the solid pieces that are there. The see-through ones that take shadows (patches of the street) all lie just over
             a solid one that does too (DATA, 2026-12-24), so one shadow after them does for both
    after    how many of `layers` are drawn before the shadows: the last see-through list with such a patch, or all solid ones
    levels   the level of a figure over each of ground.json's `light` faces, in their order; over none: 0 (EXE). DATA: street 0, benches 2, stage 3, its stairs 1 and 2
  objects  what moves in the area, if anything does: objects.py; here its lists have pic and how, bright and move as the layers. tram = {model, sound: true | not there}: the
           model that drives round, in its own axes (tram.py); table()'s rides(finisher) -> its lists, finisher(bigger) = objects.py finish with those bigger pictures
Layout: kh2map.py. PUBLIC (OpenKH ModelBackground, Doct): the model's u16 at 0xA6 = how many groups, u32 at 0xA8 = where their lists are (from 0x90; u16
  numbers of pieces up to 0xFFFF); BAR type 5 (DOCT), second table (offset at 0x1C, length at 0x20): 28 bytes a row, u32 flags first; row i = group i.
  Bits 16 to 23 = the group's level (EXE).
  DATA (tt04, tt05): every piece is in exactly one group, every row's box fits; bits 8 to 15 of the flags = the number (areas.py).
  The order of drawing: a piece's third word is its order, + 65536 for a see-through one (DATA: all pieces of all 42 areas of the town): solid ones first.
  BAR type 14 (EXE): the colour behind everything, 16 colours from byte 4 on, the haze's at 68, near and far at 72 and 76 (cm), least and most at 80, 84.
  The model's axes: x, y UP, z = the collision's with y and z turned round (DATA: the drawn ground lies at the entries' height).
"""
import hashlib
import io
import struct

import numpy as np
from PIL import Image

from arena import dxt, kh2map
from town import areafx, dds, glow, ground, objects

FAR = 6000 / ground.K            # u: 60 m from the middle (ours)
MOST = 65535 // 3                # triangles of one list: a mesh of Garry's Mod takes 65535 corners
UNLIKE = 30                      # of 255. DATA: 2826 of the 2830 pictures of the town are nearer than that in colour, half of them below 1.5; of their neighbours in the file 2 of 3 are farther
HALF, HOLES = 8, 0.99             # of 255; of the pixels: a picture whose doubled alpha is so near to the own one's, and whose holes are the own one's in so many places, is right (ours)
FAINT = 4                        # of 255: a picture under UNLIKE has half the alpha when the doubled one is three times nearer; a smaller difference tells nothing (ours. DATA: so ten pictures
#                                  of stars in the Tower, none of the fifteen areas outdoors, whose nearest is 1.7 times nearer)
LARGEST = 4096                   # pixels: a side of a bigger picture (KH2's own have 1024 at the most)
SKY = 100.0                      # the sky's size is kept divided by this


def _part(parts, kind, name=None):
    b = [b for t, n, b in parts if t == kind and (name is None or n == name)]
    if not b:
        raise ValueError("no part %s (%d) in the area file" % (name or "", kind))
    return b[0]


def groups(data):
    parts = kh2map.parts(data)
    m, d = _part(parts, 4, "MAP"), _part(parts, 5)
    n, = struct.unpack_from("<H", m, 0xA6)
    at, size = struct.unpack_from("<2I", d, 0x1C)
    lists = kh2map.HEAD + struct.unpack_from("<I", m, 0xA8)[0]
    if d[:4] != b"DOCT" or n == 0 or size != 28 * n or at + size > len(d) or lists + 4 * n > len(m):
        raise ValueError("the drawing groups cannot be read")
    out, seen = [], set()
    for i in range(n):
        p, row = kh2map.HEAD + struct.unpack_from("<I", m, lists + 4 * i)[0], []
        while True:
            if p + 2 > len(m):
                raise ValueError("a list of a drawing group has no end")
            k, = struct.unpack_from("<H", m, p)
            p += 2
            if k == 0xFFFF:
                break
            row.append(k)
        if seen & set(row) or len(set(row)) != len(row):
            raise ValueError("a piece is in two drawing groups")
        seen |= set(row)
        out.append((struct.unpack_from("<I", d, at + 28 * i)[0] >> 8 & 255, row))
    pieces, = struct.unpack_from("<I", m, 0xA0)
    if seen != set(range(pieces)):
        raise ValueError("%d pieces are in no drawing group" % len(set(range(pieces)) - seen))
    return out


def _levels(parts, n):
    d = _part(parts, 5)
    at, = struct.unpack_from("<I", d, 0x1C)
    return [struct.unpack_from("<I", d, at + 28 * i)[0] >> 16 & 255 for i in range(n)]


def _lying(t):
    """(n, 3, 3) triangles -> which have a width from above (a wall gets no shadow from there)"""
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    return np.abs(n[:, 2]) > 0.1 * np.maximum(np.linalg.norm(n, axis=1), 1e-9)


def _rgba(a, bright=False):
    """KH2's colours (128 = 1) -> 0 .. 255"""
    a = np.asarray(a, float)
    out = np.minimum(np.round(a * 255.0 / 128), 255)
    if bright:
        out[..., :3] = np.round(a[..., :3])
    return out


def _bright(a):
    return bool(np.max(a[..., :3]) > 128)


def _corners(c, area, shrink=1.0, bright=False):
    """a chunk -> (n, 27): three corners of nine numbers"""
    p = c.pos.astype(float)
    xyz = np.stack([-p[..., 2], -p[..., 0], p[..., 1]], -1) / ground.K / shrink
    uv = (c.uv - np.array(area.at)) / np.array(area.size)
    return np.concatenate([xyz, uv, _rgba(c.rgba, bright)], -1).reshape(-1, 27)


def _power(n):
    """the next power of two"""
    return 1 << (int(n) - 1).bit_length()


def _grown(a, times):
    """a picture whose edge goes on until its sides are powers of two (each `times` as large as the small one's)"""
    h, w = a.shape[:2]
    H, W = times * _power(h // times), times * _power(w // times)
    return a if (H, W) == (h, w) else np.pad(a, ((0, H - h), (0, W - w), (0, 0)), "edge")


def doubled(im):
    """a picture with twice its alpha, 255 at the most"""
    a = np.array((im if isinstance(im, Image.Image) else Image.fromarray(im)).convert("RGBA"))
    a[..., 3] = np.minimum(a[..., 3].astype(int) * 2, 255)
    return Image.fromarray(a)


def _doubled(big):
    """(a DXT5 .dds with twice its alpha, its ending): its blocks as they are, but for the alpha | None: another kind of file"""
    packed = dxt.dds(big)
    return (big[:dds.HEAD] + b"".join(dxt.double_alpha(b) for b in packed[2]), ".dds") if packed else None


def _png(im):
    f = io.BytesIO()
    im.save(f, "PNG")
    return f.getvalue()


class _Pictures:
    """the pictures of a texture part; first = the number its first one's file has on the PC"""
    def __init__(self, tim, first, bigger, keep, rows, log=print):
        self.own, self.parts, self.first, self.bigger, self.keep, self.rows, self.at = kh2map.pictures(tim), kh2map.areas(tim), first, bigger, keep, rows, {}
        self.log = log
        self.areas = [self._whole(k) for k in range(len(self.own))]   # what the corners' u, v are counted in
        self.files, n = kh2map.files(tim)
        self.next = first + n            # the first file of the part after this one
        self.films = {k: f for k, f in kh2map.films(tim, log).items() if self._shows(k, f)}
        self.pc, self.shown = {}, {}     # of those: the PC's bigger one where it is used ; film()
        self.soft = set(range(len(self.own)))   # those one may look through; the others are drawn solid, with holes at the most

    def _box(self, k):
        (h, w), a_ = self.own[k].shape[:2], self.parts[k]
        return tuple(int(round(v)) for v in (a_.at[0] * w, a_.at[1] * h, a_.size[0] * w, a_.size[1] * h))

    def _part(self, k, a=None):
        x, y, cw, ch = self._box(k)
        return (self.own[k] if a is None else a)[y:y + ch, x:x + cw]

    def _shows(self, k, film):
        """does a frame lie in the used part, wholly (DATA: all of the town do)"""
        (x, y, cw, ch), (h, w) = self._box(k), film.frames.shape[1:3]
        return x <= film.at[0] and y <= film.at[1] and film.at[0] + w <= x + cw and film.at[1] + h <= y + ch

    def _whole(self, k):
        """the used part, larger where a side of it is no power of two, as Garry's Mod wants it (DATA: eleven pictures of the town, 96 or 192 pixels and the like,
        all stop at their edge)"""
        a, (h, w) = self.parts[k], self._part(k).shape[:2]
        return a._replace(size=(a.size[0] * _power(w) / w, a.size[1] * _power(h) / h)) if (_power(w), _power(h)) != (w, h) else a

    def used(self, k):
        """the part of picture k that the model may use"""
        return _grown(self._part(k), 1)

    def _big(self, k):
        """(the PC's own bigger picture | None, the ending of its name)"""
        big, (h, w) = self.bigger(self.first + self.files[k]), self._part(k).shape[:2]
        if not big or (_power(w), _power(h)) == (w, h):
            return big, ".dds"               # (fits() looks at it)
        try:
            with dds.picture(big) as im:
                a = np.asarray(im.convert("RGBA"))
            if a.shape[1] % w or a.shape[0] % h or a.shape[1] // w != a.shape[0] // h or max(a.shape) > LARGEST:
                return self.refused(k, "%d x %d for %d x %d" % (a.shape[1], a.shape[0], w, h)), ".png"
            f = io.BytesIO()
            Image.fromarray(_grown(a, a.shape[1] // w)).save(f, "PNG")
            return f.getvalue(), ".png"
        except Exception as e:           # a changed file
            return self.refused(k, "it cannot be read: %s" % type(e).__name__), ".png"

    def clear(self, k):
        return bool(self.used(k)[..., 3].min() < 255) or k in self.films and bool(self.films[k].frames[..., 3].min() < 255)

    def refused(self, k, why):
        self.log("the PC's picture %d is not used: %s" % (self.first + self.files[k], why))

    def fits(self, k, big, w, h):
        """a bigger picture that can take the place of w x h, read, else None: the area file's own is used then"""
        try:
            with dds.picture(big) as im:
                W, H = im.size
                if W % w or H % h or W // w != H // h or W & W - 1 or H & H - 1 or max(W, H) > LARGEST:
                    return self.refused(k, "%d x %d for %d x %d" % (W, H, w, h))
                return im.convert("RGBA")   # all of it is read: a file that is cut off opens too
        except Exception as e:           # a changed file
            return self.refused(k, "it cannot be read: %s" % type(e).__name__)

    @staticmethod
    def unlike(a, big):
        """big: an RGBA picture -> (colours, see-through): how far two pictures are from each other, 0 .. 255, both as 8 x 8 fields. A field's colour counts as far as a shows there"""
        def field(x):
            return np.asarray(Image.fromarray(np.asarray(x, np.float32)).resize((8, 8), Image.Resampling.BOX))
        b = np.asarray(big)
        seen = field(a[..., 3]) / 255 + 0.001
        colours = [float((np.abs(field(a[..., c]) - field(b[..., c])) * seen).sum() / seen.sum()) for c in range(3)]
        return sum(colours) / 3, float(np.abs(field(a[..., 3]) - field(b[..., 3])).mean())

    @classmethod
    def half(cls, a, big, through=None):
        """is the PC's alpha counted to 128 while the difference is still under UNLIKE: a small shape. through = the difference, if it is known"""
        through = cls.unlike(a, big)[1] if through is None else through
        return through > FAINT and cls.unlike(a, doubled(big))[1] < through / 3

    def same(self, k, big):
        """the PC's picture shows what the area file's own does -> its row's `alpha`, "" = nothing to say, "double" = its alpha has to be doubled | None: not used. Its
        see-through counts only where the own has some: else nothing asks for it"""
        a = self.used(k)
        colours, through = self.unlike(a, big)
        if colours <= UNLIKE:
            fits = not self.clear(k) or through <= UNLIKE
            if fits and (not self.clear(k) or through <= FAINT):
                return ""
            b = doubled(big)
            twice = self.unlike(a, b)[1]
            if not fits or twice < through / 3:
                holes = np.asarray(b.getchannel("A").resize((a.shape[1], a.shape[0]), Image.Resampling.BOX)) < 128
                if twice < HALF and (holes == (a[..., 3] < 128)).mean() >= HOLES:
                    return "double" if k in self.soft else "half" if (a[..., 3] < 128).any() else "whole"
            if fits:
                return ""
        return self.refused(k, "colours %.1f, see-through %.1f of 255 away from the area's own" % (colours, through))

    def row(self, k):
        if k not in self.at:
            if not 0 <= k < len(self.own):
                raise ValueError("a piece names picture %d of %d" % (k, len(self.own)))
            a, (big, ending) = self.used(k), self._big(k)
            h, w = a.shape[:2]
            im = self.fits(k, big, w, h) if big else None
            alpha = self.same(k, im) if im else None
            if alpha == "double":
                big, ending = _doubled(big) or (_png(doubled(im)), ".png")
            if alpha is not None:
                (w, h), name = im.size, self.keep(big, ending)
            else:
                name = self._kept(k, a)
            if k in self.films and alpha in ("", "double") and a.shape == self._part(k).shape:
                self.pc[k] = doubled(im) if alpha else im
            self.at[k] = self._row(k, name, w, h, {"alpha": alpha} if alpha in ("whole", "half") else {})
        return self.at[k]

    def _kept(self, k, a):
        return self.keep(_png(Image.fromarray(a if self.clear(k) else a[..., :3])), ".png")

    def _row(self, k, name, w, h, more={}):
        row = {"file": name, "w": w, "h": h, "clear": self.clear(k), "turn": [bool(t) for t in self.areas[k].turn], **more}
        if row not in self.rows:
            self.rows.append(row)
        return self.rows.index(row)

    def _strip(self, k):
        """the PC's own frames of picture k, each beside the area file's own looked at -> [(h, w, 4)] | None"""
        film = self.films[k]
        big = self.bigger(self.first + self.files[k] + 1) if k in self.pc else None
        if not big:
            return None
        (n, h, w), s = film.frames.shape[:3], self.pc[k].size[0] // self._box(k)[2]
        try:
            with dds.picture(big) as im:
                a = np.asarray(im.convert("RGBA"))
        except Exception as e:           # a changed file
            return self.refused(k, "its frames cannot be read: %s" % type(e).__name__)
        if a.shape[:2] != (n * h * s, w * s):
            return self.refused(k, "its frames are %d x %d for %d of %d x %d" % (a.shape[1], a.shape[0], n, w, h))
        if self.clear(k) and self.half(film.frames.reshape(n * h, w, 4), a):   # (on its own: DATA: two of the Tower's have it in the frames only)
            a = np.asarray(doubled(a))
        out = [a[i * h * s:(i + 1) * h * s] for i in range(n)]
        for own, b in zip(film.frames, out):
            colours, through = self.unlike(own, b)
            if colours > UNLIKE or through > UNLIKE and self.clear(k):
                return self.refused(k, "colours %.1f, see-through %.1f of 255 away from the area's own, one of its frames" % (colours, through))
        return out

    def film(self, k):
        """-> ((picture, GFR), ..) | None: it has no frames"""
        if k in self.films and k not in self.shown:
            film, still = self.films[k], self.row(k)
            big, (x, y) = self._strip(k), self._box(k)[:2]
            at = {}
            for i in {f for f, _n in film.play}:
                if big and i is None:
                    at[i] = still
                    continue
                if big:
                    a, s = np.array(self.pc[k]), self.pc[k].size[0] // self._box(k)[2]
                    (h, w), left, top = big[i].shape[:2], (film.at[0] - x) * s, (film.at[1] - y) * s
                    a[top:top + h, left:left + w] = big[i]
                else:
                    a = self.own[k].copy()
                    if i is not None:
                        h, w = film.frames.shape[1:3]
                        a[film.at[1]:film.at[1] + h, film.at[0]:film.at[0] + w] = film.frames[i]
                    a = _grown(self._part(k, a), 1)
                at[i] = self._row(k, self._kept(k, a), a.shape[1], a.shape[0])
            self.shown[k] = tuple((at[f], n) for f, n in film.play)
        return self.shown.get(k)


def _how(c, pics):
    return "add" if c.add else "alpha" if c.alpha else "cut" if pics.clear(c.tex) else "solid"


def _nums(a):
    a = np.round(a, 4)
    return [int(x) if x == int(x) else float(x) for x in a.reshape(-1)]


def _split(t):
    return [t[k:k + MOST] for k in range(0, len(t), MOST)]


def _joined(pieces):
    """[(key, piece)] in KH2's order -> [(key, [piece])]: only neighbours of one key become one list. What is seen through what depends on the order, from
    every place to look from, so nothing is moved past another piece"""
    out = []
    for key, t in pieces:
        if out and out[-1][0] == key:
            out[-1][1].append(t)
        else:
            out.append((key, [t]))
    return out


def _light_together(pieces, last):
    """[(key, chunk)] in KH2's order; added light that follows on added light, sorted by its lists: light on light is the same sum in any order. Never past a piece one looks
    through, nor past the place where the shadows lie (after the first `last` pieces). For the rooms with many stars: a list for each of them costs the game more than their light"""
    out, run, first = [], {}, {}

    def flush():
        for k, cs in run.items():
            out.extend((k, c) for c in cs)
        run.clear()
    for i, (key, c) in enumerate(pieces):
        if i == last or key[2] != "add":
            flush()
            first.clear()
        if key[2] != "add":
            out.append((key, c))
            continue
        run.setdefault(first.setdefault(key[1:], key), []).append(c)     # (a list of that kind keeps the first one's number of KH2's order)
    flush()
    return out


def _speeds(tim, log):
    """kh2map.scrolls without those that are no number (a changed file): such a picture stands still"""
    got = kh2map.scrolls(tim)
    for n in [n for n, v in got.items() if not np.isfinite(v).all()]:
        log("movement %d is no number: its pictures stand still" % n)
        del got[n]
    return got


def _move(scroll, area, moves):
    """-> (u, v) | None: rounds of the used part a GFR"""
    v = moves.get(scroll - 1) if scroll and area.turn[0] else None
    return v if v and any(v) else None


class _Solid:
    """the solid pieces, taken in KH2's order: those of one key are one list, the lists as they are first met. Only where a piece has a triangle that an earlier one
    has as well, in a list that is drawn later, it begins a new list for its key: of two in one place the later one is seen, in KH2 (GUESS: the depth test lets
    equal depth pass) as in Garry's Mod. DATA: 5 triangles of the terrace, 11 of Sunset Hill; none in tt04, tt05"""
    def __init__(self):
        self.rows, self.now, self.last = [], {}, {}

    def add(self, key, c):
        places = [(key[0], *sorted(p)) for p in map(lambda t: [tuple(x) for x in t], np.round(c.pos.astype(float), 1).tolist())]
        k = self.now.get(key)
        if k is None or k < max((self.last.get(p, 0) for p in places), default=0):
            k = self.now[key] = len(self.rows)
            self.rows.append((key, []))
        self.rows[k][1].append(c)
        self.last.update((p, k) for p in places)


def _layers(data, parts, on, pics, log=print):
    """-> layers, shade without its levels"""
    chunks, solid, clear, faces = kh2map.chunks(_part(parts, 4, "MAP")), _Solid(), [], []
    moves, drawn = _speeds(_part(parts, 7, "MAP"), log), groups(data)
    there = [chunks[i] for number, row in drawn if number == 0 or number in on for i in row if i < len(chunks)]
    pics.soft = {c.tex for c in there if c.alpha or c.add}
    for level, (number, row) in zip(_levels(parts, len(drawn)), drawn):
        if number != 0 and number not in on:
            continue
        for i in row:
            c = chunks[i]
            if c.sub:
                raise ValueError("a piece that takes light away")   # none in the town
            t = _corners(c, pics.areas[c.tex])
            mid = t.reshape(-1, 9)[:, :2].mean(0)
            cell = number or ("far" if np.abs(mid).max() >= FAR else "q%d" % (1 + (mid[0] < 0) + 2 * (mid[1] < 0)))
            film = pics.film(c.tex)
            key = (c.order, str(cell), _how(c, pics), film[0][0] if film else pics.row(c.tex), _move(c.scroll, pics.areas[c.tex], moves), film)
            if key[2] in ("alpha", "add"):
                clear.append((key, c))
                continue
            solid.add(key, c)
            if c.shade and np.abs(mid).max() < FAR:   # (some hills round the town take them too: nobody gets there)
                p = t.reshape(-1, 3, 9)[..., :3]
                faces += [[level] + _nums(f) for f in p[_lying(p)]]
    out = []

    def put(key, cs):
        order, cell, how, pic, move, film = key
        bright = any(_bright(c.rgba) for c in cs)
        more = dict({"bright": True} if bright else {}, **({"move": list(move)} if move else {}), **({"film": [list(x) for x in film]} if film else {}))
        for t in _split(np.concatenate([_corners(c, pics.areas[c.tex], bright=bright) for c in cs])):
            out.append({"cell": cell, "pic": pic, "how": how, "order": order, "tris": _nums(t), **more})
    for key, cs in sorted(solid.rows, key=lambda x: x[0][0]):
        put(key, cs)
    clear.sort(key=lambda x: x[0][0])   # (sort keeps KH2's order among equal numbers)
    after, last, seen = len(out), max([i + 1 for i, x in enumerate(clear) if x[1].shade], default=0), 0
    for key, cs in _joined(_light_together(clear, last)):
        put(key, cs)
        if seen < last:
            seen, after = seen + len(cs), len(out)
    return out, {"after": after, "faces": faces}


def _glow(data, parts, on, pics):
    chunks = kh2map.chunks(_part(parts, 4, "MAP"))
    there, out = [i for number, row in groups(data) if number == 0 or number in on for i in row], {}
    for i in glow.pieces(chunks, there, lambda c: int(pics.used(c.tex)[..., 3].max())):
        c = chunks[i]
        out.setdefault((_how(c, pics), pics.row(c.tex)), []).append(_corners(c, pics.areas[c.tex]))
    return [{"pic": pic, "how": how, "tris": _nums(t)} for (how, pic), ts in sorted(out.items()) for t in _split(np.concatenate(ts))]


def _effects(parts, on, common, keep, rows, layers, log):
    """areafx.py: the shapes that stand still become the last of `layers`, the rest -> {sun, loops, faces}, each only where there is one"""
    def pic(a, turn):
        clear = bool((a[..., 3] < 255).any())
        f = io.BytesIO()
        Image.fromarray(a if clear else a[..., :3]).save(f, "PNG")
        row = {"file": keep(f.getvalue(), ".png"), "w": a.shape[1], "h": a.shape[0], "clear": clear, "turn": list(turn)}
        if row not in rows:
            rows.append(row)
        return rows.index(row)
    try:
        t = areafx.table(parts, on, common, pic, log)
        still = [dict(l, cell="fx", order=layers[-1]["order"] + 1 + i if layers else i, tris=_nums(l["tris"])) for i, l in enumerate(t.pop("layers", []))]
        for l in t.get("loops", []) + t.get("faces", []):
            l["tris"] = _nums(l["tris"])
            if "at" in l:
                l["at"] = _nums(l["at"])
        sun = t.get("sun")
        if sun:
            sun["at"], sun["core"]["tris"] = _nums(sun["at"]), _nums(sun["core"]["tris"])
    except Exception as e:   # the area does not hang on them
        log("its own effects are left out: %s: %s" % (type(e).__name__, e))
        return {}
    layers += still
    return t


def _sky(parts, pics, log=print, name="SK0"):
    """In the order of drawing: the solid pieces from far to near (their depth counts too, as in KH2, but nearly equal ones stay in order so), then the see-through
    ones by KH2's numbers"""
    move, out = _speeds(_part(parts, 7, name), log), []
    for c in sorted(kh2map.chunks(_part(parts, 4, name)), key=lambda c: (1, c.order) if c.alpha or c.add else (0, -np.linalg.norm(c.pos, axis=-1).max())):
        size, v = pics.areas[c.tex].size, move.get(c.scroll - 1, (0.0, 0.0)) if c.scroll else (0.0, 0.0)
        how = _how(c, pics)
        times = 1 if how in ("alpha", "add") else round(float(c.rgba[..., 3].max()) / 128, 4)
        out.append({"pic": pics.row(c.tex), "how": how, "times": times, "move": [v[0] / size[0], v[1] / size[1]], "tris": _nums(_corners(c, pics.areas[c.tex], SKY))})
    return out


def _round(sky):
    """does a solid piece of the sky lie on all sides"""
    for l in sky:
        p = np.reshape(l["tris"], (-1, 9))[:, :2]
        if l["how"] in ("solid", "cut") and (p.min(0) < 0).all() and (p.max(0) > 0).all():
            return True
    return False


def lights(data, on):
    """-> colour(place in the file's axes) -> (r, g, b): what a figure there would have. The light face whose height is nearest, if the place is on its open side
    (core/townsky.lua Sky.number; EXE); none: the first colour (EXE)"""
    b = [b for t, _n, b in kh2map.parts(data) if t == 14 and len(b) >= 68]
    if not b:
        return lambda at: (128, 128, 128)
    faces = ground.sets(ground.read(data), on)["light"]
    T, own = ground.soup(faces)

    def colour(at):
        p, best, number = ground.gmod(at), None, 0
        for down in (-1, 1):
            t = ground.cast(T, p + (0, 0, 1e-3), (0, 0, down * ground.WIDE))[0] if len(T) else np.zeros(0)
            for i in np.nonzero(np.isfinite(t))[0]:
                f = faces[own[i]]
                if f.n @ (p - f.p[0]) >= -1 and (best is None or t[i] < best):   # (1 u: core/townsky.lua SLACK)
                    best, number = t[i], f.colour
        return tuple(b[0][4 + 4 * number:7 + 4 * number]) if number < 16 else tuple(b[0][4:7])
    return colour


def _finisher(bigger, keep, rows, log):
    """objects.py finish: the numbers of a thing's pictures -> ours; what goes wrong leaves nothing behind"""
    ready = {}

    def finish(lists, thing):
        tim = thing.first
        if tim not in ready:
            ready[tim] = _Pictures(thing.tim or b"", tim, bigger, keep, rows, log)
        pics, before, moves = ready[tim], len(rows), _speeds(thing.tim or b"", log)
        try:
            for l in lists:
                if not 0 <= l["tex"] < len(pics.own):
                    raise ValueError("a piece names picture %d of %d" % (l["tex"], len(pics.own)))
                a = pics.areas[l["tex"]]
                t = np.array(l["tris"], float).reshape(-1, 9)
                tex, clear, add, move, bright = l.pop("tex"), l.pop("clear"), l.pop("add"), _move(l.pop("scroll"), a, moves), _bright(t[:, 5:])
                if not clear and np.round(t[:, 8].min() * 255 / 128) < 255:
                    raise ValueError("a solid model with see-through corners")
                t[:, 3:5] = (t[:, 3:5] - a.at) / a.size
                t[:, 5:] = _rgba(t[:, 5:], bright)
                l.update(tris=_nums(t), pic=pics.row(tex), how="add" if add and clear else "alpha" if clear else "cut" if pics.clear(tex) else "solid")
                l.update(dict({"bright": True} if bright else {}, **({"move": list(move)} if move else {})))
        except Exception:
            del rows[before:]
            raise
    return finish


def _moving(data, on, bigger, keep, rows, log, colour):
    """{models, things}, or None when nothing moves here. Whatever is wrong with them, the houses stay"""
    try:
        models, things = objects.read(data, on, log, _finisher(bigger, keep, rows, log), colour)
    except Exception as e:   # a changed file, no memory left
        log("the moving things are left out: %s: %s" % (type(e).__name__, e))
        return None
    return {"models": models, "things": things} if things else None


def table(key, data, on, bigger=lambda n: None, keep=None, moving=(), log=print, common=None, rides=None):
    parts, rows = kh2map.parts(data), []
    if keep is None:
        def keep(b, ending):
            return hashlib.sha1(b).hexdigest() + ending
    tim = _part(parts, 7, "MAP")
    main = _Pictures(tim, 0, bigger, keep, rows, log)
    layers, shade = _layers(data, parts, on, main, log)
    shade["levels"] = [f.level for f in ground.sets(ground.read(data), on)["light"]]
    sky, after = [], main.next
    try:   # the parts for the look round about cost only themselves
        for name in ("SK0", "SK1"):
            if name == "SK0" or any(t == 4 and n == name for t, n, _b in parts):
                pics = _Pictures(_part(parts, 7, name), after, bigger, keep, rows, log)
                sky, after = sky + [dict(l, second=True) if name == "SK1" else l for l in _sky(parts, pics, log, name)], pics.next
    except (ValueError, struct.error, IndexError):
        pass
    out = {"v": 1, "key": key, "pics": rows, "layers": layers, "sky": sky, "shade": shade}
    lamps = _glow(data, parts, on, main)
    if lamps:
        out["glow"] = {"lists": lamps}
    try:
        colour = lights(data, on)
    except (ValueError, struct.error, IndexError):   # (some areas have no such faces)
        colour = lambda at: (128, 128, 128)   # noqa: E731
    moves = _moving(data, moving, bigger, keep, rows, log, colour)
    if moves:
        out["objects"] = moves
    if rides:
        try:
            lists = rides(lambda big: _finisher(big, keep, rows, log))
            o = out.setdefault("objects", {"models": [], "things": []})
            o["tram"] = {"model": len(o["models"])}
            o["models"].append({"lists": lists})
        except Exception as e:   # a changed file: the houses stay, and the trains
            log("the tram has no picture: %s: %s" % (type(e).__name__, e))
    fx = _effects(parts, on, common, keep, rows, layers, log)
    if fx:
        out["fx"] = fx
    f = [b for t, _n, b in parts if t == 14 and len(b) >= 88]
    if f and not _round(sky):
        out["behind"] = list(f[0][:3])
    if f:
        near, far, a, b = struct.unpack_from("<4f", f[0], 72)
        if np.isfinite([near, far, a, b]).all() and far > near:
            out["light"] = [list(f[0][4 + 4 * i:8 + 4 * i]) for i in range(16)]
            out["fog"] = dict(zip("rgb", f[0][68:71]), near=near / ground.K, far=far / ground.K, ends=[a, b])
    return out
