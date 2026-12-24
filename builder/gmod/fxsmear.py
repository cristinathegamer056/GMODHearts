"""The passes of KH2 effects that draw the picture behind them again, a little shifted (D-FX-17): no recording holds them (both builds leave
them out of the packs), so Convert works them out of the player's own .a.us files with gmod/ppp.py.
  PPP 160 pppKeShpDtt (EXE): a soft disc that faces the camera, whole in its middle, nothing at its rim. Key =
      {u32 time, f32 value, speed, accel, f32 radius x, y, ..}; each 30 Hz step: speed += accel, value += speed, and at the key's own time its three
      numbers on top. It shows the picture from (0, -value, 0) turned by the particle's matrix.
  PPP 238 pppSnoMdlDttNorm (EXE): a model that shows the picture from further along its normals. Key = {u32 time, i32 model,
      f32 value, speed, accel, ..}. Only the round one (the Drive, P_EX100 1); the flat rings (Limit 33 / 34, Magnet) stay open.
gen/fxsmear.lua: { el = { [recording's name] = { n = steps, d = { [step] = { x, y, z, right, up, radius, alpha, .. } }, b = { [step] = { x, y, z, radius,
push, alpha } } } } }, cm in the packs' frame (fxdata.place), core/smear.lua draws them."""
import os
import struct

from boss import roster   # (builder/ is on sys.path: this package is found there)

from . import combatdata, fxdata, ppp

DISC, MODEL = 160, 238
CALLS = 320     # ours: longer than any of them
FILES = {"sora": "obj/P_EX100.a.us", "valor": "obj/P_EX100_BTLF.a.us", "wisdom": "obj/P_EX100_MAGF.a.us", "final": "obj/P_EX100_ULTF.a.us",
         "master": "obj/P_EX100_TRIF.a.us", "limit": "obj/P_EX100_KH1F.a.us", "anti": "obj/P_EX100_HTLF.a.us"}


def files():
    """{recording prefix: effect file}: FILES, then the bosses' own"""
    return dict(FILES, **{b.fx: "obj/%s.a.us" % b.obj for b in roster.BOSSES.values()})


def radius(model):
    """a ball's radius in the model's own units; None = not a ball"""
    v = model.verts.astype(float)
    if not len(v):
        return None
    r = (v ** 2).sum(1) ** 0.5
    return float(r.mean()) if r.min() > 0.9 * r.max() and (abs(v).max(0) > 0.5 * r.max()).all() else None


def element(pax, ident):
    """{n, d, b} of one element | None: it has no such pass"""
    fx = pax.effect(ident)
    if not {DISC, MODEL} & set(fx.uses):
        return None
    row = pax.element(ident)
    flags, = struct.unpack_from("<I", row, 0x10)
    bound = bool(flags & 1) and not flags & 4
    discs, balls, seen = {}, {}, set()

    def at(v):
        return [round(c, 2) for c in fxdata.place([float(v[0]), float(v[1]), float(v[2])] + [0.0] * 5, bound)[:3]]

    def run(pl, p, c, k, step, out):
        st = p.pool.setdefault(("smear", id(c)), [0.0, 0.0, 0.0])
        o = 4 if c.id == DISC else 8
        if not p.time & 1:                  # (the first of a step's two calls)
            st[1] += st[2]
            st[0] += st[1]
            t, = struct.unpack_from("<I", k, 0)
            if t == p.time:
                for i, v in enumerate(struct.unpack_from("<3f", k, o)):
                    st[i] += v
        i = pl.calls // 2 + 1
        if (i, id(p), id(c)) in seen:       # KH2 draws a step twice: once is enough here
            return
        a = min(p.rgba(c.work[1])[3] / 128.0, 1.0)
        if a <= 0 or st[0] == 0:
            return
        seen.add((i, id(p), id(c)))
        keep.append(p)
        if c.id == DISC:
            s = p.draw[1][:, 1] * -st[0]
            r = struct.unpack_from("<f", k, 16)[0]
            discs.setdefault(i, []).extend(at(p.draw[2]) + [round(float(s[0]), 2), round(float(-s[1]), 2), round(r, 2), round(a, 3)])
        else:
            m = struct.unpack_from("<i", k, 4)[0]
            r = radius(pl.dpd.model(m)) if m != 0xFFFF else None
            if r:
                balls[i] = at(p.draw[2]) + [round(r * float((p.draw[1][:, 0] ** 2).sum() ** 0.5), 2), round(st[0], 2), round(a, 3)]

    keep, was = [], {i: ppp.DRAWN.get(i) for i in (DISC, MODEL)}
    try:
        ppp.DRAWN.update({DISC: run, MODEL: run})
        pl = ppp.Player(fx, element=row)
        for _ in range(CALLS):
            if pl.frame() is None:
                break
    finally:
        for i, f in was.items():
            if f is None:
                ppp.DRAWN.pop(i, None)
            else:
                ppp.DRAWN[i] = f
    if not discs and not balls:
        return None
    out = {"n": max(list(discs) + list(balls))}
    if discs:
        out["d"] = discs
    if balls:
        out["b"] = balls
    return out


def build(out, kh2, log=print):
    """<out>/lua/kh2sora/gen/fxsmear.lua; without the KH2 extract (or when a file is not as read) that part is left out, never an error"""
    path = os.path.join(out, "lua", "kh2sora", "gen", "fxsmear.lua")
    if os.path.isfile(path):
        os.remove(path)
    el = {}
    for pre, rel in files().items():
        raw = fxdata.in_extract(kh2, rel) if kh2 else None
        if raw is None:
            continue
        try:
            pax = ppp.Pax(raw)
            for i in pax.elements:
                e = element(pax, i)
                if e:
                    el["%s.%d" % (pre, i)] = e
        except (ValueError, KeyError, IndexError, struct.error) as e:
            log("WARNING kh2sora build: smear: %s: %s: left out" % (rel, e))
    if el:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        combatdata.write_lua({"el": el}, path, "KH2's effect passes that shift the picture (core/smear.lua). DATA *.a.us; builder/gmod/fxsmear.py")
        log("kh2sora: FX smear %d elements" % len(el))
    return el
