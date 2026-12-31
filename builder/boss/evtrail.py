"""The trail at the end of a boss's start scene (D-BOSS-162; the game's side: core/evtrail.lua): the picture before stays on the screen, all but a round clear middle.

DATA: his mission's own effect file (type 0x12, `miss`), element 0; the seven missions have it byte for byte. The event begins it (op 0x3C, evcam.py "smear").
One pass, PPP 238, on a model that is a cone round the way the camera looks, in the camera's own axes: 12 rings of 64 corners, clear at the inner one.
EXE: three numbers that add up once a call, a call a picture of 1/60 s: how far the picture is pushed. EXE: a corner shows the picture before
("setPrevFrameTex" EXE, key byte 0x14) at itself + push x (nx nz, ny nz, nz) of its 1-long normal (key byte 0x15), with the alpha (2 - a) a.

  trail(bar) -> {sides, across, into: the normal, away from the middle and into the picture, rings: [[r, ahead: cm, alpha 0 .. 1]], steps: [[push cm, alpha 0 .. 1]] a KH2 frame each} | None:
                no effect file. ValueError: one of another kind
"""
import struct

import numpy as np

from gmod import fxsmear, ppp

KIND = 0x12
CALLS = 600


def rings(points, normals, alphas):
    """a corner each: (n, 3) cm, (n, 3) 1 long, (n,) of 128"""
    r = np.hypot(points[:, 0], points[:, 1])
    if not len(r) or r.min() <= 0:
        raise ValueError("a trail that is no cone")
    out, sides = [], set()
    away = (normals[:, :2] * points[:, :2]).sum(1) / r
    side = (normals[:, 1] * points[:, 0] - normals[:, 0] * points[:, 1]) / r
    across, into = float(away.mean()), float(normals[:, 2].mean())
    if max(np.abs(away - across).max(), np.abs(side).max(), np.abs(normals[:, 2] - into).max()) > 0.01:
        raise ValueError("a trail that is no cone")
    for z in sorted(set(np.round(points[:, 2], 3).tolist()), reverse=True):
        m = np.abs(points[:, 2] - z) < 2e-3
        sides.add(int(m.sum()))
        if np.ptp(r[m]) > 0.01 * r[m].mean() or np.ptp(alphas[m]) or z <= 0:
            raise ValueError("a trail that is no cone")
        out.append([round(float(r[m].mean()), 4), round(z, 4), round(float(alphas[m][0]) / 128, 4)])
    if len(sides) != 1 or len(out) < 2:
        raise ValueError("a trail that is no cone")
    return {"sides": sides.pop(), "across": round(across, 4), "into": round(into, 4), "rings": out}


def trail(bar):
    raw = next((b for t, _n, b in bar if t == KIND), None)
    if raw is None:
        return None
    try:
        fx, row = _pax(raw)
        return _read(fx, row)
    except (struct.error, IndexError, KeyError, TypeError) as e:
        raise ValueError("%s: %s" % (type(e).__name__, e))


def _pax(raw):
    pax = ppp.Pax(b"BAR\1" + struct.pack("<I8x", 1) + struct.pack("<HH4sII", KIND, 0, b"miss", 32, len(raw)) + raw)
    return pax.effect(0), pax.element(0)


def _read(fx, row):
    steps, found, st = [], [], [0.0, 0.0, 0.0]

    def run(pl, p, c, k, step, out):
        st[1] += st[2]
        st[0] += st[1]
        t, m = struct.unpack_from("<Ii", k, 0)
        if t == p.time:
            for i, v in enumerate(struct.unpack_from("<3f", k, 8)):
                st[i] += v
        size = np.asarray(p.draw[1], float)
        # the frame before, across the picture x into it, in cm as they are, plain alpha; in the camera's axes; one size every way
        if (k[0x14], k[0x15], k[0x16], k[0x1C]) != (1, 1, 0, 0) or p.draw[0] == ppp.FRONT or not np.allclose(size, np.eye(3) * size[0, 0]):
            raise ValueError("a trail of another kind")
        found.append((m, float(size[0, 0]), tuple(float(v) for v in p.draw[2])))
        steps.append([st[0] * float(size[0, 0]), min(float(p.rgba(c.work[1])[3]) / 128, 1.0)])

    was = ppp.DRAWN.get(fxsmear.MODEL)
    try:
        ppp.DRAWN[fxsmear.MODEL] = run
        pl = ppp.Player(fx, element=row)
        for _ in range(CALLS):
            if pl.frame() is None:
                break
    finally:
        if was is None:
            ppp.DRAWN.pop(fxsmear.MODEL, None)
        else:
            ppp.DRAWN[fxsmear.MODEL] = was
    if not found or len(set(found)) != 1:
        raise ValueError("a trail of another kind")
    m, size, at = found[0]
    model, own = fx.dpd.model(m), fxsmear.normals(fx.dpd.raw, fx.dpd._model_at[m])
    if own is None:
        raise ValueError("a trail without normals")
    points = [int(i) for _t, ids, _uv, _c in model.parts for i in ids]
    alpha = np.concatenate([c[:, 3] for _t, _i, _uv, c in model.parts]).astype(float)
    long = np.linalg.norm(own[0], axis=1, keepdims=True)
    ways, each = own[0] / np.where(long > 0, long, 1), {}
    for i, n, a in zip(points, own[1], alpha):
        if each.setdefault(i, (n, a))[1] != a:
            raise ValueError("a trail of another kind")
    ids = sorted(each)
    out = rings(model.verts.astype(float)[ids] * size + at, ways[[each[i][0] for i in ids]], np.array([each[i][1] for i in ids]))
    out["steps"] = [[round(v, 5), round(a, 4)] for v, a in steps]
    return out
