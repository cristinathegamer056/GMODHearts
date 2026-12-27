"""KH2's effects for a PS2-disc build: the disc's own effect files, played by ppp.py, written as the recording the PC build makes.

The PC build runs the PC exe's effect runtime and records it (steps/fxrec.py -> kh2_fx.bin + .json, PHF2 v4). A PS2-disc player
has no PC exe. record() plays the same keep list with ppp.Player and writes the same two files, so everything behind them
(fxdata, fxpack, the addon) is the same code and the same element names. Differences from a PC recording:
  pictures   the disc's own 8-bit pages (a PC build has the HD ones), as plain 32-bit DDS; their numbers follow our own order
  sampler    only the two clamp words are set (fxdata reads no other); fog and depth words stay 0 (nothing reads them), but the depth
             test of a draw over everything (ppp.OVER): 8 = ALWAYS, as recorded
  dice       ppp's, from srand(1) as the recordings start (GUESS for a PS2's own dice, see ppp.py)
A draw without a picture: the recordings give it the number of the last page bound (DATA: every such draw of the kept elements
but limit.58's first frame), and in an effect with a pass over the screen the screen itself (number 0xFFFE, the addon then draws
plain colour). last_page() does the same, so both builds look alike. In KH2 it is plain colour (Roxas' white sky): fxdata.boss_frames knows it by its texture point.
Draws marked ppp.LEFT_OUT and Player.unshown are in neither build, but the ribbons of the elements a boss's row names (boss/roster.py `whole`).
"""
import json
import multiprocessing
import os
import struct
import zlib

import numpy as np

from boss import roster   # (builder/ is on sys.path: this package is found there)

from . import fxdata, ppp

MOST = 600                  # frames of one recording, as fxrec records them
NO_TEX, SCREEN_TEX = 0xFFFF, 0xFFFE
ALWAYS = fxdata.Z_ALWAYS
SEEN = 15                   # the flag bits a recording has: 1 offsets, 2 sorted, 4 upright, 8 ribbon
COMMON = "effect/texcommon.dpd"
ROW = np.dtype([("p", "<f4", 3), ("o", "<f4", 3), ("uv", "<f4", 2), ("age", "<u2"), ("zero", "<u2"), ("c", "<u2", 4)])
assert ROW.itemsize == fxdata.VERT.size


def find(kh2, rel):
    """<kh2>/<last package that has it>/original/<rel> (phf2write.kh2_path's order); None when absent"""
    hit = None
    for p in fxdata.PKG_ORDER:
        c = os.path.join(kh2, p, "original", *rel.split("/"))
        if os.path.isfile(c):
            hit = c
    return hit


def read(kh2, rel):
    path = find(kh2, rel)
    if path is None:
        raise ValueError("%s NOT IN KH2 EXTRACT" % rel)
    with open(path, "rb") as f:
        return f.read()


def dds32(w, h, rgba):
    """a plain 32-bit BGRA DDS, the kind phf2write.dds32 writes and fxdata.dds_bgra reads"""
    words = [124, 0x100F, h, w, w * 4, 0, 1] + [0] * 11 + [32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000] + [0x1000, 0, 0, 0, 0]
    return struct.pack("<4s31I", b"DDS ", *words) + np.frombuffer(rgba, np.uint8).reshape(-1, 4)[:, [2, 1, 0, 3]].tobytes()


def keys_of(dpd):
    """every page (ppp.tex_key) the shapes and models of one block of effects name, in file order"""
    texs = [f[2] for i in dpd._shape_at for f in dpd.shape(i).frames] + [p[0] for i in dpd._model_at for p in dpd.model(i).parts]
    return list(dict.fromkeys(ppp.tex_key(t) for t in texs if t is not None))


class Pictures:
    """the pages of all files, each different picture once. common = the textures of effect/texcommon.dpd"""

    def __init__(self, common):
        self.common, self.blobs, self.number, self.lost = common, [], {}, []

    def add(self, rel, pax):
        """{block offset: {page key: number}} of one effect file. Two blocks of a file may put other pictures on one page, so a
        block's own come first, then those of the file's other blocks, then the common ones"""
        banks = {o: d.textures() for o, d in pax.dpds.items()}
        out = {}
        for o, dpd in pax.dpds.items():
            out[o] = {}
            for key in keys_of(dpd):
                pic = ppp.picture(key, banks[o], *[b for q, b in banks.items() if q != o], self.common)
                if pic is None:
                    self.lost.append("%s page %d / %d" % (rel, *key[:2]))
                    continue
                blob = dds32(*pic)
                if blob not in self.number:
                    self.number[blob] = len(self.blobs)
                    self.blobs.append(blob)
                out[o][key] = self.number[blob]
        return out


def last_page(frame, last, screen):
    """[page key or None] of each draw of a frame, a draw without a picture given the page bound before it. last = the page of the
    frame before; screen = the effect copies the screen each frame, which is then what is bound first. Nothing bound yet in an
    effect without one: the last page of this frame (DATA would be the effect before it: limit.58, frame 1)"""
    own = [None if s[0] is None else ppp.tex_key(s[0]) for s, _rows in frame]
    if screen:
        last = None
    elif last is None:
        last = next((k for k in reversed(own) if k is not None), None)
    out = []
    for k in own:
        last = last if k is None else k
        out.append(last)
    return out, last


def frame_bytes(frame, pages, none):
    """one frame as phf2write.frame_bytes packs it; pages = the number of each draw's picture"""
    out, n = [b""], 0
    for (state, rows), page in zip(frame, pages):
        if state[2] & ppp.LEFT_OUT or not len(rows):
            continue
        clamp = 1 if state[2] & ppp.CLAMP else 0
        up = np.ravel(state[7]).tolist() if len(state) > 7 else [0.0] * 9
        out.append(fxdata.BATCH.pack(none if page is None else page, state[1], state[2] & SEEN, *state[3:7], 0, 0, ALWAYS if state[2] & ppp.OVER else 0, 0, 0, clamp, clamp, 0,
                                     0.0, *[0.0] * 4, *[0.0] * 4, *[0.0] * 3, *[0.0] * 3, *[0.0] * 3, *up, 0, len(rows)))
        v = np.zeros(len(rows), ROW)
        v["p"], v["o"], v["uv"] = rows[:, :3], rows[:, 3:6], rows[:, 6:8]
        v["age"], v["c"] = np.clip(rows[:, 8], 0, 0xFFFF), np.clip(rows[:, 10:14], 0, 0xFFFF)
        out.append(v.tobytes())
        n += 1
    out[0] = struct.pack("<I", n)
    return b"".join(out)


def table(chunks):
    """a recording's body: where each packed frame begins, then the frames"""
    at = np.cumsum([0] + [len(c) for c in chunks]).tolist()
    return struct.pack("<%dI" % len(at), *at) + b"".join(chunks)


def pack(frames):
    return table([zlib.compress(b, 6) for b in frames])


def one(pax, numbers, ident, tail=None, most=MOST, widths=False, whole=False):
    """play one element: (body of the recording, its frame count, unpacked size, True when it did not end by itself).
    tail = the frame its loop is told to end at: the frames before are empty, as loopend.py's recordings have them.
    widths: a trail tied to an owner who stands still here keeps its width (ppp.Player.widths); every build's frames are made so. whole: ppp.Player.whole"""
    player = ppp.Player(pax.effect(ident), element=pax.element(ident))
    player.widths, player.whole = widths, whole
    screen = bool(ppp.SCREEN_COPY & set(player.fx.uses))
    chunks, raw, last = [], 0, None
    while len(chunks) < most:
        if tail == len(chunks):
            player.loop_end()
        f = player.frame()
        if f is None:
            break
        pages, last = last_page(f, last, screen)
        if tail is not None and len(chunks) < tail:
            f = []
        b = frame_bytes(f, [numbers.get(k) for k in pages], SCREEN_TEX if screen else NO_TEX)
        raw += len(b)
        chunks.append(zlib.compress(b, 6))
    return table(chunks), len(chunks), raw, not player.over


def own(src, name, pax, ident, tail=None, make=None):
    """the body of a recorded element (fxdata.Phf2 `own`) played anew by our player, on the pictures the recording `src` numbered. The recorder stands still
    and tells a trail's ages by where its corners go: most come out as 0, "goes with him"; the player knows them, and keeps the
    width of a trail that has no way yet (ppp.Player.widths). ValueError when the two are not
    the same element: other frames, corners or pictures. make({page key: the recording's number}) -> another body for it (gmod/fxround.py)"""
    want, numbers = src.frames(name), {}
    with np.errstate(over="ignore", invalid="ignore"):
        player = ppp.Player(pax.effect(ident), element=pax.element(ident))
        for n, theirs in enumerate(want):
            if tail == n:
                player.loop_end()
            f = player.frame()
            ours = [(s, len(rows)) for s, rows in (f if f and not (tail is not None and n < tail) else []) if len(rows) and not s[2] & ppp.LEFT_OUT]
            theirs = [(b[0], len(vs)) for b, vs in theirs if len(vs)]
            if sum(k for _s, k in ours) != sum(k for _p, k in theirs):
                raise ValueError("%s: frame %d: the recording has other corners" % (name, n))
            pages, at = np.repeat([p for p, _k in theirs], [k for _p, k in theirs]), 0   # by corner: the recorder may cut its draws at other places
            for s, k in ours:
                for page in set(pages[at:at + k].tolist()) if s[0] is not None else ():
                    if numbers.setdefault(ppp.tex_key(s[0]), page) != page:
                        raise ValueError("%s: frame %d: the recording has another picture" % (name, n))
                at += k
        if make:
            return make(numbers)
        body, frames, _raw, _cut = one(pax, numbers, ident, tail, widths=True)
    if frames != len(want):
        raise ValueError("%s: %d frames, the recording has %d" % (name, frames, len(want)))
    return body


def whole(src, name, pax, ident, tail=None):
    """the body of an element of a boss's `whole`, on the picture the recording numbered: its scraps tell the one picture it has. ValueError: no
    scrap, more than one picture (there, or in what our player draws: they could not be told apart), or other frames"""
    want = src.frames(name)
    pages = {b[0] for f in want for b, vs in f if len(vs)}
    if len(pages) != 1:
        raise ValueError("%s: %s in the recording" % (name, "%d pictures" % len(pages) if pages else "no picture"))
    page, = pages
    player, used = ppp.Player(pax.effect(ident), element=pax.element(ident)), set()
    with np.errstate(over="ignore", invalid="ignore"):
        for _ in range(MOST):
            f = player.frame()
            if f is None:
                break
            used |= {ppp.tex_key(s[0]) for s, rows in f if s[0] is not None and len(rows)}
    if len(used) != 1:
        raise ValueError("%s: %d pictures of its own, the recording's one number fits one" % (name, len(used)))
    body, frames, _raw, _cut = one(pax, dict.fromkeys(keys_of(pax.effect(ident).dpd), page), ident, tail, widths=True, whole=True)
    if frames != len(want):
        raise ValueError("%s: %d frames, the recording has %d" % (name, frames, len(want)))
    return body


W = {}


def _start(kh2, numbers):
    W.update(kh2=kh2, numbers=numbers, pax={})


def _job(job):
    rel, ident, tail = job
    try:
        if rel not in W["pax"]:
            W["pax"] = {rel: ppp.Pax(read(W["kh2"], rel))}
        pax = W["pax"][rel]
        with np.errstate(over="ignore", invalid="ignore"):      # some sizes run over in KH2 too: its numbers, not our build's worry
            return one(pax, W["numbers"][rel][pax.rows[pax.elements[ident]][0]], ident, tail, widths=True, whole=ident in roster.whole(rel))
    except (ValueError, KeyError, struct.error, IndexError) as e:
        return "%s: %s" % (type(e).__name__, e)


def write(binp, jsonp, rows, blobs):
    """rows = [(name, file, element head (0x50 bytes), tail?, (body, frames, raw size, cut))] -> PHF2 v4 + its json"""
    nt, ne = len(blobs), len(rows)
    head = bytearray(24 + 8 * nt + fxdata.EFFENT.size * ne)
    parts, at, effects = [], len(head), {}

    def put(b):
        nonlocal at
        b += bytes(-(at + len(b)) % 16)
        parts.append(b)
        at += len(b)
    put(b"")
    start = len(head)
    for i, b in enumerate(blobs):
        fxdata.TEXENT.pack_into(head, 24 + 8 * i, at, len(b))
        put(b)
    fxdata.HEAD.pack_into(head, 0, b"PHF2", 4, nt, ne, 24, 24 + 8 * nt)
    for i, (name, rel, el, tail, (body, frames, raw, cut)) in enumerate(rows):
        bone, flags = struct.unpack_from("<h", el, 6)[0], struct.unpack_from("<I", el, 0x10)[0]
        fxdata.EFFENT.pack_into(head, 24 + 8 * nt + fxdata.EFFENT.size * i, name.encode()[:31], at, len(body), raw, frames, int(cut), bone,
                                flags & 0xFFFF, 0)
        put(body)
        effects[name] = {"index": i, "frames": frames, "loops": 0 if tail else int(cut), "cut": cut, "bone": bone, "flags": flags,
                         "fade": el[5], "file": rel, "t": [round(x, 4) for x in struct.unpack_from("<3f", el, 0x1C)]}
    with open(binp, "wb") as f:
        f.write(head)
        for b in parts:
            f.write(b)
    with open(jsonp, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"_meta": {"source": "builder/gmod/ppprec.py", "format": "PHF2 v4"}, "effects": effects}, f, indent=1)
    return start + sum(map(len, parts))


WAIT = 300          # s without an answer from the processes: one was killed


def record(kh2, binp, jsonp, files, keep, jobs=0, log=print):
    """files = {prefix: file below <pkg>/original}, keep = fxrec.keep_json(): {"elements": {prefix: ids}, "tails": {"prefix.id":
    frames}, "optional": prefixes}. An element that cannot be played is left out with one log line each, and so is an optional file that cannot be
    read (any other one stops it all). Returns the number recorded"""
    pics, numbers, heads, todo = Pictures(ppp.Dpd(read(kh2, COMMON)).textures()), {}, {}, []
    for pre, ids in keep["elements"].items():
        rel = files[pre]
        try:
            pax = ppp.Pax(read(kh2, rel))
            its = {i: pax.element(i) for i in sorted(ids) if i in pax.elements}
            numbers[rel] = pics.add(rel, pax)
        except (OSError, ValueError, KeyError, struct.error, IndexError) as e:
            if pre not in keep.get("optional", ()):
                raise
            log("WARNING kh2sora build: fx: %s could not be read: left out: %s: %s" % (rel, type(e).__name__, e))
            continue
        for i in sorted(ids):
            if i not in its:
                log("WARNING kh2sora build: fx: %s has no element %d: left out" % (rel, i))
                continue
            heads[rel, i] = its[i]
            name = "%s.%d" % (pre, i)
            todo += [("%s~%d" % (name, t), rel, i, t) for t in sorted(keep["tails"].get(name, ()))] + [(name, rel, i, None)]
    if pics.lost:
        log("WARNING kh2sora build: fx: pictures not on the disc: %s" % ", ".join(pics.lost))
    jobs = jobs or max(1, min(6, (os.cpu_count() or 2) - 1))
    work = [(rel, i, t) for _n, rel, i, t in todo]
    if jobs > 1 and len(work) > 4:
        with multiprocessing.Pool(jobs, _start, (kh2, numbers)) as pool:
            got, runs = [], pool.imap(_job, work)   # no chunks: with them imap gives a plain generator, without next(timeout)
            try:
                for _ in work:
                    got.append(runs.next(timeout=WAIT))
            except multiprocessing.TimeoutError:         # Pool waits forever for a job whose process is gone (memory)
                got += ["no answer for %d s" % WAIT] * (len(work) - len(got))
    else:
        _start(kh2, numbers)
        got = [_job(w) for w in work]
    rows = []
    for (name, rel, i, t), g in zip(todo, got):
        if isinstance(g, str):
            log("WARNING kh2sora build: fx: %s left out: %s" % (name, g))
        else:
            rows.append((name, rel, heads[rel, i], t is not None, g))
    if not rows:
        raise ValueError("no effect could be played")
    size = write(binp, jsonp, rows, pics.blobs)
    log("kh2sora build: fx: %d effects from the disc's own files, %d pictures, %.1f MB" % (len(rows), len(pics.blobs), size / 1e6))
    return len(rows)
