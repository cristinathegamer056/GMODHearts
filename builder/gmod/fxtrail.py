"""Trails that lost their ages in a PC recording get them back, by a rule and not by a list (D-BOSS-106).

KH2 leaves a trail's corners where its owner was; an age (60 Hz frames) says how long ago. The PC build's recorder stands still: it cannot see that and
writes 0, "goes with its owner", for most of them, so in the addon the trail sticks to the hand. Our own player (ppp.py) knows the ages.
The rule: an element of the packs whose file uses a trail command (TRAILS), or whose fountains leave their models behind (stays_behind: Sephiroth's smoke, D-BOSS-271), is played and compared with its recording, corner by corner, to the end. When
all is equal (places, pictures, colours, blends, length) and only ages are 0 that are not 0 for us, the convert takes our frames of it, on the
recording's pictures (ppprec.own), which also gives a trail tied to its owner the width it has none of while he stands still. One that lost ages and is not equal otherwise stays as recorded, a WARNING each. All others are not touched.
Ages the recording has, but others than ours (B_EX110 24, 25), are not taken by the rule: such an element is named by hand (boss/roster.py `played`).
tools/ppp_compare.py is the same comparison over a whole recording."""
import os
import struct
import types
import zlib

import numpy as np

from . import fxdata, fxpush, ppp, ppprec

TOL = {"place": 2e-3, "uv": 1e-4, "colour": 1.0, "age": 0.0}       # cm (more beyond 2 m), page, 1/65535, frames
TRAILS = {99, 155, 157, 188, 189, 191, 200, 241}     # commands whose number of corners depends on the owner's way (or, a lens flare, on being in sight)


def stays_behind(effect):
    """has it a fountain of models (PPP 208) whose pieces keep the owner's place of their birth (key byte 0x106, EXE)? Not the
    command says so but its key: the other elements with 208 go with their owner"""
    return any(c.id == 208 and any(k[0x106] for _t, k in c.keys) for p in effect.programs for c in p.commands)


def trails(effect):
    return bool(TRAILS & set(effect.uses)) or stays_behind(effect)


def turned(yaw, pitch):
    cy, sy, cp, sp = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch)
    return np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])


CAMERAS = [np.eye(3), turned(0.7, 0.0), turned(0.4, 0.5)]


def seen(v, flags, axes):
    """where three cameras see the corners (n, 9). A recording may split a corner between point and offset in another way than we
    do (an upright draw's height sits in either); what any camera sees is the same or it is not"""
    out = []
    for r in CAMERAS:
        o = v[:, 3:6]
        if flags & 8:                       # a ribbon: o is its direction, its width lies across that on the screen
            o = o @ r.T
            o = np.stack([-o[:, 1], o[:, 0], np.zeros(len(o))], 1)
        elif flags & 4:
            up = r @ np.array(axes, float).reshape(3, 3)[1]
            up = up / np.linalg.norm(up)
            side = np.array([up[1], -up[0], 0.0]) / np.hypot(up[0], up[1])
            o = o @ np.array([side, up, np.cross(side, up)])
        out.append(v[:, :3] @ r.T + o)
    return np.hstack(out)


def rows_of(rows):
    """a batch's corners as (n, 14) numbers: ours are that, a recording's are packed (ppprec.ROW) or tuples"""
    if isinstance(rows, np.ndarray) and rows.dtype == ppprec.ROW:
        return np.hstack([rows["p"], rows["o"], rows["uv"], rows["age"][:, None], rows["zero"][:, None], rows["c"]]).astype(np.float64)
    return np.array(rows, np.float64).reshape(-1, 14)


def plain(frame, ours, strict=False):
    """one frame as [(program, sorted, blend, clamp u[, strict: clamp v, over everything]), rows (n, 17): seen 9, uv 2, colour 4, age, page]"""
    out = []
    for s, rows in frame:
        v = rows_of(rows)
        if len(v) == 0 or s[2] & ppp.LEFT_OUT:
            continue
        # no picture = -1; the recorder has one empty picture for every page without an HD one, so pages never split a batch here
        page = -1 if s[0] is None else (lambda k: k[0] << 14 | k[1])(ppp.tex_key(s[0])) if ours else s[0]
        new = np.hstack([seen(v, s[2], s[7] if ours and s[2] & 4 else s[33:42]), v[:, 6:8], v[:, 10:14], v[:, 8:9], np.full((len(v), 1), page)])
        clamp = (s[2] & ppp.CLAMP) // ppp.CLAMP
        more = (clamp, clamp, bool(s[2] & ppp.OVER)) if ours else (s[12], s[13], s[9] == fxdata.Z_ALWAYS)
        key = (s[1], s[2] & 2) + tuple(s[3:7]) + (more if strict else more[:1])
        if out and not s[2] & 2 and out[-1][0] == key:
            out[-1][1].append(new)
        else:
            out.append((key, [new]))
    return [(k, np.concatenate(v)) for k, v in out]


def differ(ours, theirs, pages, trail, tally, strict=False):
    """(field, size, text) of the first field of one frame that differs, or None; pages = {page ours: page theirs} so far.
    trail: a trail gets longer behind a moving owner; the recorder cannot line such a frame up with its own runs and writes age 0
    for all of it: counted, not a difference of the frame. tally = {"worst": {field: size}, "lost": corners whose age is 0 and not for us,
    "corners"} so far; the lost ones of a frame count whatever else is different, as long as it has as many corners.
    strict: the depth test too (DATA: five elements' recordings draw a part over everything where our player does not, bex110.61 one; none of them lost ages)"""
    a, b = plain(ours, True, strict), plain(theirs, False, strict)
    la, lb = [len(v) for _k, v in a], [len(v) for _k, v in b]
    if trail and a and sum(la) == sum(lb):
        x, y = (np.concatenate([v[:, 15] for _k, v in t]) for t in (a, b))
        tally["corners"] += len(x)
        tally["lost"] += int(((y == 0) & (x > 0)).sum())
    if la != lb:
        return "count" if sum(la) != sum(lb) else "batches", abs(sum(la) - sum(lb)), "vertices %s / recording %s" % (la[:9], lb[:9])
    for i, name in ((0, "program"), (1, "sorted"), (slice(2, 6), "blend"), (slice(6, 8), "clamp"), (slice(8, 9), "over")):
        for k, (x, y) in enumerate(zip(a, b)):
            if x[0][i] != y[0][i]:
                return name, 0, "batch %d: %s / recording %s" % (k, x[0][i], y[0][i])
    for k, ((_s, x), (_t, y)) in enumerate(zip(a, b)):
        for one, other in set(zip(x[:, 16].tolist(), y[:, 16].tolist())):
            if one != -1 and pages.setdefault(one, other) != other:     # -1 = no picture: the recording has the last one's number
                return "texture", 0, "batch %d: page %d was %d, now %d" % (k, one, pages[one], other)
        big = max(1.0, float(np.abs(y[:, :9]).max()) / 200.0)
        for name, c in (("place", slice(0, 9)), ("uv", slice(9, 11)), ("colour", slice(11, 15)), ("age", slice(15, 16))):
            d = np.abs(x[:, c] - y[:, c])
            if name == "age" and trail:     # 0 for corners that do not follow the owner rigidly
                d = np.where(y[:, c] == 0, 0.0, d)
            d = np.where(np.isnan(x[:, c]) & np.isnan(y[:, c]), 0.0, d)
            m = float(d.max())
            scale = big if name == "place" else 1.0
            if not m <= TOL[name] * scale:
                n = int(d.max(1).argmax())
                return name, m, "batch %d vertex %d: %s / recording %s" % (k, n, np.round(x[n, c][:4], 4).tolist(), np.round(y[n, c][:4], 4).tolist())
            tally["worst"][name] = max(tally["worst"].get(name, 0.0), m)
    return None


def body_of(src, name):
    """the packed frames of one element of a recording (fxdata.Phf2)"""
    off, nf = src.effects[name][:2]
    return src.raw[off:off + 4 * (nf + 1) + struct.unpack_from("<I", src.raw, off + 4 * nf)[0]]


def frames_of(body, count, same):
    """fxdata.Phf2.frames with the corners packed as they are (a long trail's take gigabytes as Python numbers)"""
    table, base, out = struct.unpack_from("<%dI" % (count + 1), body), 4 * (count + 1), []
    for i in range(count):
        d, q, fr = zlib.decompress(body[base + table[i]:base + table[i + 1]]), 4, []
        for _ in range(struct.unpack_from("<I", d)[0]):
            b = fxdata.BATCH.unpack_from(d, q)
            q += fxdata.BATCH.size
            fr.append(((same.get(b[0], b[0]),) + b[1:], np.frombuffer(d, ppprec.ROW, b[43], q)))
            q += ppprec.ROW.itemsize * b[43]
        out.append(fr)
    return out


def ours(name, want, pax, ident, tail=None):
    """our body of an element that lost ages and else is equal to its recording `want`; None when it lost none. ValueError: it lost some and
    does not fit; one whose models stay behind has no age at all and does not fit; or its ages are there but others, or a ribbon of it is nowhere wide (both not this rule's to repair: roster `played`)"""
    tally, pages, bad, field, ribbon, wide, aged = {"worst": {}, "lost": 0, "corners": 0}, {}, None, "", False, False, False
    with np.errstate(all="ignore"):
        player = ppp.Player(pax.effect(ident), element=pax.element(ident))
        for n, theirs in enumerate(want):
            if tail == n:
                player.loop_end()
            f = player.frame()
            if f is None:
                bad = bad or "ends after %d frames, the recording has %d" % (n, len(want))
                break
            d = differ(f if tail is None or n >= tail else [], theirs, pages, True, tally, True)
            if d and not bad:
                field, bad = d[0], "frame %d: %s: %s" % (n, d[0], d[2])
            aged = aged or any(rows_of(rows)[:, 8].any() for _b, rows in theirs if len(rows))
            for s, rows in f if tail is None or n >= tail else ():
                if s[2] & fxdata.RIBBON and len(rows):
                    ribbon, wide = True, wide or bool(rows[:, 3:6].any())
    if not tally["lost"]:
        if field == "age":
            raise ValueError("its ages are others than our player's: " + bad)
        if bad and not aged and stays_behind(player.fx):
            raise ValueError("it has no ages; " + bad)
        if ribbon and not wide and not bad:
            raise ValueError("a ribbon with no width")
        return None
    if bad:
        raise ValueError(bad)
    return ppprec.own(types.SimpleNamespace(frames=lambda _n: want), name, pax, ident, tail)


STAYS = "WARNING fx: %s stays as in the recording, its trail may stick to its owner (%s)"
W = {}


def _start(kh2):
    W.update(kh2=kh2, pax={})


def _job(job):
    name, rel, ident, tail, body, count, same = job
    try:
        if rel not in W["pax"]:
            W["pax"] = {rel: ppp.Pax(ppprec.read(W["kh2"], rel))}
        return ours(name, frames_of(body, count, same), W["pax"][rel], ident, tail)
    except Exception as e:   # noqa: BLE001 (whatever it is: this one's trail only, the build goes on)
        return "%s: %s" % (type(e).__name__, e)


def repair(src, kh2, rows, names, jobs=0, log=print):
    """src = fxdata.Phf2 of a PC recording; src.own gets our player's body of each of `names` that lost its ages and fits. rows = kh2_fx.json's
    ({name: {"file": ..}}). One already in src.own (a boss's `played`) is left alone"""
    files, todo = {}, []
    for n in names:
        rel = (rows.get(n) or {}).get("file")
        ident, _, tail = n.rpartition(".")[2].partition("~")
        if rel and ident.isdigit() and n not in src.own:
            files.setdefault(rel, []).append((n, int(ident), int(tail) if tail else None))
    for rel, its in files.items():
        try:
            pax = ppp.Pax(ppprec.read(kh2, rel))
        except Exception as e:   # noqa: BLE001
            log("WARNING fx: %s cannot be played (%s: %s): its %d effects stay as in the recording, a trail among them may stick to its owner" % (rel, type(e).__name__, e, len(its)))
            continue
        for n, i, t in its:
            try:                 # (each by itself: a bad one costs the others nothing)
                if i in pax.elements and trails(pax.effect(i)):
                    todo.append((n, rel, i, t, body_of(src, n), src.effects[n][1], src.same))
            except Exception as e:   # noqa: BLE001
                log(STAYS % (n, "%s: %s" % (type(e).__name__, e)))
    jobs = jobs or max(1, min(6, (os.cpu_count() or 2) - 1))
    if jobs > 1 and len(todo) > 8:
        got = fxpush.spread(_job, _start, (kh2,), todo, jobs)
    else:
        _start(kh2)
        got = [_job(j) for j in todo]
    done = []
    for (n, *_), g in zip(todo, got):
        if isinstance(g, str):
            log(STAYS % (n, g))
        elif g is not None:
            src.own[n] = g
            done.append(n)
    if done:
        log("fx: trails: %d of %d had lost their ages in the recording and have our player's: %s" % (len(done), len(todo), ", ".join(done)))
