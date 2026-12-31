"""The passes of KH2 effects that draw the picture behind them again, a little shifted (D-FX-17): no recording holds them (both builds leave
them out of the packs), so Convert works them out of the player's own .a.us files with gmod/ppp.py.
  PPP 160 pppKeShpDtt (EXE): a soft disc that faces the camera, whole in its middle, nothing at its rim. Key =
      {u32 time, f32 value, speed, accel, f32 radius x, y, ..}; each 30 Hz step: speed += accel, value += speed, and at the key's own time its three
      numbers on top. It shows the picture from (0, -value, 0) turned by the particle's matrix.
  PPP 238 pppSnoMdlDttNorm (EXE): a model that shows the picture from further along its normals. Key = {u32 time, i32 model,
      f32 value, speed, accel, ..}. Only the round one (the Drive, P_EX100 1); the flat rings (Limit 33 / 34, Magnet) stay open.
  PPP 145 pppKeMdlDtt (EXE): a model that shows the picture of the frame before ("setPrevFrameTex"), taken from
      further out by value x its corner's way from the middle, 1 long; with key byte 0x15 also x how far that way leans to the eye. Its alpha
      counts to 255. Key = {u32 time, i32 model, f32 value, speed, accel, u8, u8}. The one element that has it (Sephiroth's Flash, N_HB630 42) has
      a flat disc that faces the camera, and the byte: nothing leans, so the picture stays in its place and only lags. Any other: left out.
      Any other model (EXE) for the files of PIECES only, the older effects stay as they were seen and accepted (D-FX-12): Xaldin's Jump and
      Xigbar's warps and room change (D-BOSS-502), a clear ball and splinters of glass. Key byte 0x16: not along the normal but along a corner's way from the piece's own middle. Value x that way, 1
      long; key byte 0x15: its two parts across the picture x the one into it.
  In those files also (D-BOSS-509) PPP 145 on any model (its way out across the picture only, times the element's size: EXE) and PPP 238 that does not turn to the
      eye: key byte 0x14 0 = the picture as it is now, byte 0x17 = over everything (its depth test is off). Such a piece has its model's points once (f: v, w = their
      normals, a = their alpha) and a step only a turn: { model, x, y, z, colour, alpha, push, lean, { 3 x 3 }, false, LIES + NOW + OVER + ACROSS }. s = 1: nothing
      but such pieces; 2: and all show the picture as it is now.
gen/fxsmear.lua: { el = { [recording's name] = { n = steps, d = { [step] = { x, y, z, right, up, radius, alpha, .. } }, b = { [step] = { x, y, z, radius,
push, alpha } }, p = PPP 145's, as d, m = { [step] = { { model, x, y, z, colour (1 = as it is), alpha, push, lean, { right, down, ahead of
each point }[, { the same of each normal, 1 long }] }, .. } }, f = { [model] = { i = points by threes, a = their alpha[, n = normals] } }[,
u = { [step] = { for each piece of m: the corners of the element's own pictures that are drawn before it, so lie under it } }] } } }, cm in the packs' frame (fxdata.place), core/smear.lua draws them."""
import os
import struct

import numpy as np

from boss import roster   # (builder/ is on sys.path: this package is found there)

from . import combatdata, fxdata, ppp

DISC, MODEL, AFTER = 160, 238, 145
PIECES = {"bex130", "bex140", "bex400"}
LIES, NOW, OVER, ACROSS = 1, 2, 4, 8     # (core/smear.lua has the same)
CALLS = 320     # ours: longer than any of them
FILES = {"sora": "obj/P_EX100.a.us", "valor": "obj/P_EX100_BTLF.a.us", "wisdom": "obj/P_EX100_MAGF.a.us", "final": "obj/P_EX100_ULTF.a.us",
         "master": "obj/P_EX100_TRIF.a.us", "limit": "obj/P_EX100_KH1F.a.us", "anti": "obj/P_EX100_HTLF.a.us"}


def files():
    """{recording prefix: effect file}: FILES, then the bosses' own"""
    return dict(FILES, **{b.fx: "obj/%s.a.us" % b.obj for b in roster.BOSSES.values()}, **{roster.KIN[o].fx: "obj/%s.a.us" % o for b in roster.BOSSES.values() for o in b.kin.values()})


def radius(model):
    """a ball's radius in the model's own units; None = not a ball"""
    v = model.verts.astype(float)
    if not len(v):
        return None
    r = (v ** 2).sum(1) ** 0.5
    return float(r.mean()) if r.min() > 0.9 * r.max() and (abs(v).max(0) > 0.5 * r.max()).all() else None


def flat(model):
    """(radius, its middle's alpha) of a flat disc in the model's own units; None = not flat"""
    v = model.verts.astype(float)
    if not len(v) or v[:, 2].any():
        return None
    return float((v ** 2).sum(1).max() ** 0.5), max(float(col[:, 3].max()) for _t, _i, _uv, col in model.parts) / 128.0


def normals(raw, model_at):
    """(normals (n, 3), their numbers, one a triangle corner) of a model whose parts are all triangles without a picture and with normals; None = another kind"""
    parts, _verts, norms = struct.unpack_from("<3I", raw, model_at + 4)
    p, ids = model_at + parts, []
    while raw[p + 1] != 0xFF:
        count, = struct.unpack_from("<h", raw, p + 2)
        if raw[p + 1] != 1 or count < 0:
            return None
        for i in range(count):
            ids += struct.unpack_from("<3H", raw, p + 0x10 + i * ppp.PART_STRIDE[1] + 0x14)
        p += 16 + count * ppp.PART_STRIDE[1]
    if not ids:
        return None
    return np.frombuffer(raw, "<i2", 3 * (max(ids) + 1), model_at + norms).reshape(-1, 3).astype(float), ids


def element(pax, ident, pieces=False):
    """{n, d, b, p, m, f} of one element | None: it has no such pass. pieces: PPP 238 on any model too"""
    fx = pax.effect(ident)
    if not {DISC, MODEL, AFTER} & set(fx.uses):
        return None
    row = pax.element(ident)
    flags, = struct.unpack_from("<I", row, 0x10)
    bound = bool(flags & 1) and not flags & 4
    discs, balls, after, seen, glass, faces, under = {}, {}, {}, set(), {}, {}, {}

    def below(i, out):
        """KH2 draws an element's parts in the file's order: how many corners of its own pictures lie under this piece"""
        under.setdefault(i, []).append(sum(len(rows) for _s, rows in out))

    def at(v):
        return [round(c, 2) for c in fxdata.place([float(v[0]), float(v[1]), float(v[2])] + [0.0] * 5, bound)[:3]]

    def moved(pl, p, m, i, rgb, a, push, lean, bits, own, out):
        """one piece that is written as its model's points and a turn"""
        model, turn = pl.dpd.model(m), p.draw[1]
        if p.draw[0] == ppp.WORLD:
            bits, turn = bits | LIES, np.array(fxdata.place([1.0, 1.0, 1.0] + [0.0] * 5, bound)[:3])[:, None] * turn
        elif p.draw[0] != ppp.FRONT:
            return
        if m not in faces:
            corners = [(int(v), int(col[3])) for _t, ids, _uv, cols in model.parts for v, col in zip(ids, cols)]
            corners = [c + (n,) for c, n in zip(corners, own[1] if own else [0] * len(corners))]
            points = {c: j + 1 for j, c in enumerate(dict.fromkeys(corners))}
            faces[m] = {"i": [points[c] for c in corners], "a": [round(c[1] / 128.0, 3) for c in points],
                        "v": [int(x) for c in points for x in model.verts[c[0]]]}
            if own:
                faces[m]["w"] = [int(x) for c in points for x in own[0][c[2]]]
        elif "v" not in faces[m]:
            raise ValueError("model %d is drawn in two ways" % m)
        keep.append(p)
        plain.append(bool(bits & NOW))
        below(i, out)
        glass.setdefault(i, []).append([m] + at(p.draw[2]) + [round(float(sum(rgb)) / 384.0, 3), round(a, 3), round(float(push), 2), int(bool(lean)),
                                                              [round(float(v), 6) for v in turn.reshape(-1)], False, bits])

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
            if m != 0xFFFF and radius(pl.dpd.model(m)) is None:
                own = None if k[0x16] or not pieces else normals(pl.dpd.raw, pl.dpd._model_at[m])
                if pieces and (own or k[0x16]) and k[0x14] and not k[0x1C] and p.draw[0] == ppp.FRONT:   # (the frame before, plain alpha)
                    model = pl.dpd.model(m)
                    if m not in faces:
                        faces[m] = {"i": [int(v) + 1 for _t, ids, _uv, _col in model.parts for v in ids],
                                    "a": [round(float(v) / 128.0, 3) for _t, _i, _uv, col in model.parts for v in col[:, 3]]}
                        if own:
                            faces[m]["n"] = [v + 1 for v in own[1]]
                    rgb = p.rgba(c.work[1])[:3]
                    below(i, out)
                    glass.setdefault(i, []).append([m] + at(p.draw[2]) + [round(float(sum(rgb)) / 384.0, 3), round(a, 3), round(st[0] * (float(pl.size[0]) if k[0x16] else 1), 2), int(bool(k[0x15])),
                                                   [round(float(v), 2) for v in (model.verts.astype(float) @ p.draw[1].T).reshape(-1)]])
                    old.append(1)
                    if own:
                        way = own[0] @ p.draw[1].T
                        long = (way ** 2).sum(1, keepdims=True) ** 0.5
                        glass[i][-1].append([round(float(v), 3) for v in (way / np.where(long > 0, long, 1)).reshape(-1)])
                elif pieces and (own or k[0x16]) and not k[0x1C]:
                    moved(pl, p, m, i, p.rgba(c.work[1])[:3], a, st[0] * (float(pl.size[0]) if k[0x16] else 1), k[0x15], (0 if k[0x14] else NOW) | (OVER if k[0x17] else 0), own, out)
                return
            r = radius(pl.dpd.model(m)) if m != 0xFFFF else None
            if r:
                balls[i] = at(p.draw[2]) + [round(r * float((p.draw[1][:, 0] ** 2).sum() ** 0.5), 2), round(st[0], 2), round(a, 3)]

    def run_after(pl, p, c, k, step, out):
        if pieces:
            st = p.pool.setdefault(("smear", id(c)), [0.0, 0.0, 0.0])
            if not p.time & 1:
                st[1] += st[2]
                st[0] += st[1]
                if struct.unpack_from("<I", k, 0)[0] == p.time:
                    for i, v in enumerate(struct.unpack_from("<3f", k, 8)):
                        st[i] += v
            i, m, rgba = pl.calls // 2 + 1, struct.unpack_from("<i", k, 4)[0], p.rgba(c.work[1])
            if m != 0xFFFF and rgba[3] > 0 and (i, id(p), id(c)) not in seen:
                seen.add((i, id(p), id(c)))
                moved(pl, p, m, i, [v * 128.0 / 255.0 for v in rgba[:3]], min(rgba[3] / 255.0, 1.0), st[0] * float(pl.size[0]), k[0x15], ACROSS, None, out)
            return
        i, m, a = pl.calls // 2 + 1, struct.unpack_from("<i", k, 4)[0], p.rgba(c.work[1])[3]
        disc = flat(pl.dpd.model(m)) if m != 0xFFFF and k[0x15] and a and p.draw[0] == ppp.FRONT else None
        if disc and (i, id(p), id(c)) not in seen:
            seen.add((i, id(p), id(c)))
            keep.append(p)
            size = float((p.draw[1][:, 0] ** 2).sum() ** 0.5)
            after.setdefault(i, []).extend(at(p.draw[2]) + [0, 0, round(disc[0] * size, 2), round(min(disc[1], 1.0) * a / 255.0, 3)])

    hooks = {DISC: run, MODEL: run, AFTER: run_after}
    keep, plain, old, was = [], [], [], {i: ppp.DRAWN.get(i) for i in hooks}
    try:
        ppp.DRAWN.update(hooks)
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
    if not discs and not balls and not after and not glass:
        return None
    out = {"n": max([*discs, *balls, *after, *glass])}
    if discs:
        out["d"] = discs
    if balls:
        out["b"] = balls
    if after:
        out["p"] = after
    if glass:
        out["m"], out["f"] = glass, faces
        if any(n for l in under.values() for n in l):
            out["u"] = under
        if plain and not old:
            out["s"] = 2 if all(plain) else 1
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
                e = element(pax, i, pre in PIECES)
                if e:
                    el["%s.%d" % (pre, i)] = e
        except (ValueError, KeyError, IndexError, struct.error) as e:
            log("WARNING kh2sora build: smear: %s: %s: left out" % (rel, e))
    if el:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        combatdata.write_lua({"el": el}, path, "KH2's effect passes that shift the picture (core/smear.lua). DATA *.a.us; builder/gmod/fxsmear.py")
        log("kh2sora: FX smear %d elements" % len(el))
    return el
