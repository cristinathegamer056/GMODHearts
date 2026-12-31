"""How far KH2 draws each part of an effect nearer to the camera in depth (kbhit): what neither recording holds.

KH2 gives most effect parts a second matrix, only for the depth (ppp._depth: commands 124 / 125 and the fountains' key byte 0xE): usually 30, 40,
50 or 80 cm nearer. Without it a disc in the middle of a body is cut by that body: of the glow of an Ether only the hips' half was seen.
The recorder writes x, y and w, so a PC recording has none of it; the effect files say it. pushes() plays the elements with ppp.Player, whose
corners come in the recording's order (tools/ppp_compare.py), and returns the push of each corner of each frame, in runs. The same for a
PS2-disc build.
"""
import collections
import multiprocessing
import os

import numpy as np

from . import ppp

LIMIT = 100   # cm, rounded and cut to it: a batch has a signed byte for it (fxpack); a shift along the owner's axes has 3 x 16 bits

Mask = collections.namedtuple("Mask", "push")   # .. and of a part KH2 writes into the depth only (ppp.MASK; the recorder does not see that either)


def pushes_of(player, frame):
    """one frame's [[n corners, push or Mask(push)] ..]"""
    row = []
    for state, rows in frame:
        if state[2] & ppp.LEFT_OUT or not len(rows):
            continue
        p = np.rint(rows[:, 9])
        p = np.where(p >= ppp.ALONG, p, np.clip(p, -LIMIT, LIMIT)).astype(int)
        cut = [0, *(np.flatnonzero(np.diff(p)) + 1).tolist(), len(p)]
        for a, b in zip(cut, cut[1:]):
            v = int(p[a]) if p[a] < ppp.ALONG else tuple(round(x) for x in player.shifts[p[a] - ppp.ALONG])
            v = Mask(v) if state[2] & ppp.MASK else v
            if row and row[-1][1] == v:
                row[-1][0] += b - a
            else:
                row.append([b - a, v])
    return row


def runs(player, frames, tail=None):
    """[[n corners, push] ..] (push = cm along the view, or (x, y, z) cm along the owner's axes) of each frame, one after the other as the recording has them; None for a frame without any push"""
    out = []
    with np.errstate(over="ignore", invalid="ignore"):
        while len(out) < frames:
            if tail == len(out):
                player.loop_end()
            f = player.frame()
            if f is None:
                break
            row = pushes_of(player, f if tail is None or len(out) >= tail else ())
            out.append(row if any(v for _n, v in row) else None)
    return out


WAIT = 300          # s without an answer from the processes: one was killed


def spread(job, start, args, todo, jobs):
    """[job(t) for t in todo] by `jobs` processes, each begun with start(*args). Never raises and never waits for ever (Pool does, for a job whose process is
    gone): what was not answered is a text that says why, as the jobs themselves answer when something goes wrong"""
    got = []
    try:
        with multiprocessing.Pool(jobs, start, args) as pool:
            runs = pool.imap(job, todo)     # no chunks: with them imap gives a plain generator, without next(timeout)
            for _ in todo:
                got.append(runs.next(timeout=WAIT))
    except multiprocessing.TimeoutError:
        why = "no answer for %d s" % WAIT
    except Exception as e:   # noqa: BLE001 (whatever it is: effects are optional)
        why = "%s: %s" % (type(e).__name__, e)
    return got + [why] * (len(todo) - len(got)) if len(got) < len(todo) else got


W = {}


def _start(kh2):
    W.update(kh2=kh2, pax={})


def _job(job):
    from . import ppprec   # (it reads fxdata, which reads this module)
    rel, ident, tail, frames = job
    try:
        if rel not in W["pax"]:
            W["pax"] = {rel: ppp.Pax(ppprec.read(W["kh2"], rel))}
        pax = W["pax"][rel]
        return runs(ppp.Player(pax.effect(ident), element=pax.element(ident)), frames, tail)
    except Exception as e:
        return "%s: %s" % (type(e).__name__, e)


def pushes(kh2, effects, want, jobs=0, log=print):
    """{name: runs() of it}; effects = kh2_fx.json's rows ({name: {"file": ..}}), want = {name: how many frames}. A name whose element cannot be
    played, or has no push at all, is not in it"""
    todo = []
    for n, frames in want.items():
        rel = (effects.get(n) or {}).get("file")
        ident, _, tail = n.rpartition(".")[2].partition("~")
        if rel and ident.isdigit():
            todo.append((n, (rel, int(ident), int(tail) if tail else None, frames)))
    jobs = jobs or max(1, min(6, (os.cpu_count() or 2) - 1))
    if jobs > 1 and len(todo) > 8:
        got = spread(_job, _start, (kh2,), [j for _n, j in todo], jobs)
    else:
        _start(kh2)
        got = [_job(j) for _n, j in todo]
    out, bad = {}, []
    for (n, _j), g in zip(todo, got):
        if isinstance(g, str):
            bad.append("%s (%s)" % (n, g))
        elif any(g):
            out[n] = g
    if bad:
        log("WARNING fx: no depth for %d elements: %s" % (len(bad), "; ".join(bad[:4])))
    return out


def split(frames, runs_, name="", log=print):
    """raw PHF2 frames with every batch cut where the push changes -> [[(batch, corners, push)]]. A frame whose corners are not as many as the
    file's own play has takes the push all of that frame's parts share, else none (counted in one line)"""
    out, odd = [], 0
    for i, fr in enumerate(frames):
        row = runs_[i] if i < len(runs_) else None
        if row and sum(len(vs) for _b, vs in fr) != sum(n for n, _v in row):
            same = {v for _n, v in row}
            row, odd = [[1 << 30, same.pop()]] if len(same) == 1 else None, odd + 1
        if not row:
            out.append([(b, vs, 0) for b, vs in fr])
            continue
        left, k, bs = [n for n, _v in row], 0, []
        for b, vs in fr:
            at = 0
            while at < len(vs):
                while not left[k]:
                    k += 1
                n = min(left[k], len(vs) - at)
                bs.append((b, vs[at:at + n], row[k][1]))
                left[k] -= n
                at += n
            if not vs:
                bs.append((b, vs, 0))
        out.append(bs)
    if odd:
        log("fx: %s: %d frames have other corners than its file's own play: their depth is only a common one" % (name, odd))
    return out
