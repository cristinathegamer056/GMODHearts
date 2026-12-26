"""The moving things of a town area (the trains behind the houses, the cloths of the Struggle day) in Garry's Mod's axes. Called by picture.py. Reader: arena/bgobj.py.

  read(map file, on, log, finish, colour) -> (models, things): what goes into picture.json as objects = {models, things}
      on       the numbers of the groups that are there beside 0 (areas.py `moving`)
      finish   finish(lists, thing of bgobj.py) turns the numbers of the pictures into ours; what it does not know costs only that thing
      colour   colour(place in the file's axes) -> (r, g, b), 128 = as it is: of a thing that has the area's colour under it. Its models are made once a colour
  models   [{lists: [{tex, clear, add, scroll, tris, bone | on}]}]: tris as in picture.py, in units, but in the axes of the bone they hang on: all of them on
           `bone`, or corner by corner on on[..] (0-based); colours as KH2 has them (128 = 1): finish turns them. The solid lists first, then the see-through
           ones in KH2's order
  things   [{model, at, start, length, bones: [{parent, rest, curves: [[channel, [kind, GFR, value, slope in, slope out, ..]], ..]}]}]
           rest, at (the thing's own place) = nine numbers: size x, y, z; turn about x, y, z (radians); place x, y, z (u). A curve's channel 1 .. 9 is the one of
           them that it stands for. In this order: size, then the turns about Y, then Z, then X, then moved, then the parent (-1: `at`)
           length   GFR (1/60 s) of a round, 0 = it does not move      start = where in it the thing is at 0
KH2's x, y (up), z of a model are Garry's Mod's -y, z, -x: a turn stays a turn, so its x, y, z order becomes Y, Z, X (test: Axes).
A thing that cannot be read is left out: one line. A broken model costs its things, a broken place or motion only itself.
"""
import numpy as np

from arena import bgobj, kh2map
from town import ground

AXIS, SIGN = (1, 2, 0), (-1, 1, -1)   # KH2's x, y, z -> which of ours, and which way


def _channel(ch):
    """KH2's 0 .. 8 -> (ours 1 .. 9, factor)"""
    kind, k = divmod(ch, 3)
    return 3 * kind + AXIS[k] + 1, 1 if kind == 0 else SIGN[k] / (ground.K if kind == 2 else 1)


def _round(v):
    v = round(float(v), 7)
    return int(v) if v == int(v) else v


def _nine(v):
    out = [0] * 9
    for ch, x in enumerate(v):
        k, f = _channel(ch)
        out[k - 1] = _round(x * f)
    return out


def _corners(p, tint):
    pos = np.stack([-p.pos[..., 2], -p.pos[..., 0], p.pos[..., 1]], -1) / ground.K
    return np.concatenate([np.round(pos, 4), np.round(p.uv, 6), p.rgba * np.array([*tint, 128]) / 128], -1).reshape(-1, 9)


def _lists(m, tint=(128, 128, 128)):
    """solid pieces with the same picture are one list, of the see-through ones only neighbours"""
    solid, clear = {}, []
    for p in m.pieces:
        key = p.tex, p.clear, p.add, p.scroll
        if not p.clear:
            solid.setdefault(key, []).append(p)
        elif clear and clear[-1][0] == key:
            clear[-1][1].append(p)
        else:
            clear.append((key, [p]))
    out = []
    for key, ps in [*solid.items(), *clear]:
        on = np.concatenate([p.bone.reshape(-1) for p in ps]).tolist()
        l = dict(zip(("tex", "clear", "add", "scroll"), key), tris=[_round(x) for x in np.concatenate([_corners(p, tint) for p in ps]).reshape(-1)])
        l.update({"bone": on[0]} if len(set(on)) == 1 else {"on": on})
        if len(on) > 65535:
            raise ValueError("a model with too many corners")
        out.append(l)
    return out


def _bones(m, move):
    out = []
    for i, b in enumerate(m.bones):
        rest = [move.pose.get((i, ch), v) if move else v for ch, v in enumerate(b.rest)]
        curves = []
        for (bone, ch), keys in sorted(move.curves.items()) if move else ():
            if bone == i:
                k, f = _channel(ch)
                curves.append([k, [_round(x) for kind, t, v, a, z in keys for x in (kind, t, v * f, a * f, z * f)]])
        out.append({"parent": b.parent, "rest": _nine(rest), "curves": curves})
    return out


def read(data, on=(), log=print, finish=lambda lists, thing: None, colour=lambda at: (128, 128, 128)):
    parts = kh2map.parts(data)
    rows = [b for t, _n, b in parts if t == 21]
    found = bgobj.objects(data) if rows else []
    models, things, known, bad = [], [], {}, set()   # known: model, colour -> [as read, its lists, its number in models | None]

    def left_out(p, e):
        log("a moving thing is left out: object %d: %s: %s" % (p.model, type(e).__name__, e))
    for p in bgobj.places(rows[0]) if found else ():
        if p.group and p.group not in on or p.model in bad:
            continue
        try:
            if not 0 <= p.model < len(found):
                raise ValueError("the file has %d" % len(found))
            t, tint = found[p.model], tuple(colour(p.at)) if p.look & 2 else (128, 128, 128)
            if (p.model, tint) not in known:
                m = bgobj.model(t.model)
                lists = _lists(m, tint)
                finish(lists, t)
                known[p.model, tint] = [m, lists, None]
        except Exception as e:   # whatever a changed file does
            bad.add(p.model)
            left_out(p, e)
            continue
        try:
            k = known[p.model, tint]
            m = k[0]
            move = bgobj.motion(t.motions[p.motion], len(m.bones)) if 0 <= p.motion < len(t.motions) else None
            bones = _bones(m, move)
            (x, y, z), (a, b, c) = p.at, p.turn
            thing = {"at": _nine((*p.size, a, -b, -c, x, -y, -z)), "length": move.length if move else 0, "start": p.start if move else 0, "bones": bones}
            if k[2] is None:   # (a model that no thing uses is not in the table)
                k[2] = len(models)
                models.append({"lists": k[1]})
            things.append({"model": k[2], **thing})
        except Exception as e:
            left_out(p, e)
    return models, things
