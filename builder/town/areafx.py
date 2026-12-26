"""The town's own effects (BAR type 18 of map/<area>.map: PAX), those that run always: beams of light, the sun, smoke, water, lights that turn to the eye, sparks. Called by picture.py.

  table(parts, on, common, pic) -> {"layers", "sun", "loops", "faces"}, each only where there is something. on = KH2's groups that are there; common = effect/texcommon.dpd
          | None; pic(h x w x 4 uint8, turn) -> its number in picture.json `pics`; log(line): what is left out
  layers  [{how, pic, tris[, move][, bright]}]     shapes that stand still, at the most with a picture that slides: drawn as the area's own last see-through layers
  sun     {at, core: {pic, tris}, halo: {pic, x, y}, flash: {pic, x, y, far, wide}}: all added light (cl_townfx.lua)
          at      u, in the area; core = triangles as in picture.json; halo, flash: half their sides in u, seen from anywhere; their colours are in their pictures
          flash   KH2's lens light (pppKeLnsLpT, pppKeLnsFlsT): over everything, by the angle to the sun, how far it is and how much of it is seen.
                  far (u): no light from there on ; wide (u): so far beside the view's middle none is left
  loops   [{how, pic, len, drops, tris}] smoke and water: quads that face the eye. len = the round's steps (1/30 s); drops = [born, keys, ..] for each drop
          tris    KEY numbers for each key: the step of its life, x, y, z, its corners' places in the view (right, up) at (u0, v0), (u1, v0), (u0, v1), then
                  u0, v0, u1, v1, r, g, b, a. The last corner closes the parallelogram. Between two keys place and colour go in straight lines; corners
                  and part stay the earlier key's (DATA: the smoke is a flip book, each of its pictures with an outline of its own)
  faces   [{how, pic, face, at, tris[, move][, turn][, bright]}] shapes that keep their form while their picture slides or they turn round in the view (Basement Hall: the light of the way
          to Betwixt and Between; Computer Room: the light over the machine), in the order of drawing, before the loops. how: also sub = takes light away
          face    eye = lies in the view ; up = stands upright and turns to the eye ; still = as it stands in the area (then no `at`)
          tris    nine numbers a corner as in picture.json; of eye and up: to the right, up, away from the eye, round `at`
          turn    radians a GFR, counterclockwise as one sees it ; move, bright: as in picture.json
Which: a row of the PAX has at +4 the number of a drawing group and runs while that is there (EXE). Its own dice never repeat; ours do.
Sparks that come by the dice: a round of BURSTS steps, recorded once. Not made (one line of the log): the gusts of wind, and whatever else moves in another way.
The lens light (EXE, Steam): key +8 = far (cm), a byte at +0xC = near; strength = (1 - d / (far - near)) x
  (1 - (1 - cos) / 0.6) x (what part of a small square round the sun nothing covers, EXE) x (1 - beside / wide). Its height shrinks by the last factor, its
  width grows as much. FOOTAGE (Sunset Hill, 8860 s, the camera solved from the clock tower): the sun's place to a pixel, its light within 7 of 255, no number fitted.
  Its rings (pppKeLnsClmT, 7 chains of 4 faint spots each) are not made.
PC and disc have the same bytes (DATA: all areas). The pictures are the small ones on the PC too.
"""
import copy
import struct

import numpy as np

from arena import kh2map
from gmod import ppp
from town import ground

DROPS, LENS, FLASH, RIBBON = 201, 221, 225, 241
UPRIGHT, ENDS = 4, 32                    # ppp.py, a batch's flags: turns to the eye about its owner's second axis ; its picture stops at its edge
MOVES = 240                              # calls (1/60 s) over which a speed is measured
FLICKER, BURSTS = 64, 512                # steps of a round: lights that flicker ; sparks that come by KH2's dice
SKIP = frozenset((223,))                 # the lens rings: this player does not know them
KEY = 18
WARM, SEEN = 300, 40                     # steps until everything is there ; steps by which one sees what moves
ROUND = {True: 256, False: 64}           # steps of a round: long lives (smoke: KH2's own rhythm, DATA) ; short ones
NEAR = (0.75, 1.5)                       # what a key may leave out: u, colour of 255
SIDE = 128                               # pixels of the sun's pictures
ONE = 16384.0                            # ppp.py: 1.0


def _u(p):
    return ground.gmod(np.asarray(p, float))


def _rows(pax):
    n, = struct.unpack_from("<I", pax, 8)
    return [pax[0x10 + 0x50 * i:0x60 + 0x50 * i] for i in range(n)]


def _how(state, dark=False):
    how = {(1, 5, 2): "add", (1, 5, 6): "alpha", (3, 5, 2): "sub" if dark else None}.get(tuple(state[4:7]))
    if not state[3] or how is None:
        raise ValueError("a layer of an unknown kind %r" % (tuple(state[3:7]),))
    return how


def _along(ways, what):
    """[a number, or some, for each call] -> their speed a call, if it is an even one (KH2 keeps all things for two calls)"""
    ways, n = np.asarray(ways, float), len(ways) - 1
    speed = ways[n // 2 * 2] / (n // 2 * 2)
    even = np.arange(n + 1) // 2 * 2
    if np.abs(ways - even.reshape(-1, *[1] * (ways.ndim - 1)) * speed).max() > 0.02:
        raise ValueError("%s changes its speed" % what)
    return speed


def faces(frames):
    """[{how, face, at, tris[, move][, turn][, bright]}] of an effect whose shapes keep their form"""
    first, out = frames[0], []
    if any([s for s, _r in f] != [s for s, _r in first] or any(len(a) != len(b) for (_s, a), (_t, b) in zip(f, first)) for f in frames):
        raise ValueError("it comes and goes")
    for i, (s, a) in enumerate(first):
        rows = np.array([f[i][1] for f in frames])
        face = "still" if not s[2] & 1 else "up" if s[2] & UPRIGHT else "eye"
        if face == "up":
            axis = np.array(s[-1][3:6], float)                        # its owner's second axis
            if axis[1] <= 0.999 * np.linalg.norm(axis):
                raise ValueError("it turns about an axis that lies on its side")
        if np.abs(np.delete(rows, (3, 4, 5, 6, 7), 2) - np.delete(a, (3, 4, 5, 6, 7), 1)).max() > 1:
            raise ValueError("its place or its colours change")
        flat = rows[..., 3] + 1j * rows[..., 4]
        far, turn = int(np.abs(flat[0]).argmax()), 0.0
        if np.abs(flat - flat[0]).max() > 0.05:
            turn = float(_along(np.unwrap(np.angle(flat[:, far] / flat[0, far])), "its turn"))
            if np.abs(flat - flat[0] * np.exp(1j * turn * (np.arange(len(rows)) // 2 * 2))[:, None]).max() > 0.02 * abs(flat[0, far]) or np.abs(rows[..., 5] - a[:, 5]).max() > 0.05:
                raise ValueError("its form changes")
        ways = np.unwrap(rows[:, :, 6:8] - a[:, 6:8], axis=0, period=1)
        speed = np.round(_along(ways, "its picture"), 6).reshape(-1, 3, 2)
        if np.ptp(speed, 1).max() > 1e-5:
            raise ValueError("its picture is stretched")
        parts, places = {}, np.round(a[:, :3].reshape(-1, 3, 3), 2) if face != "still" else np.zeros((len(a) // 3, 3, 3))
        for k in range(len(a) // 3):                                  # in the order in which they come
            v = np.round(speed[k].mean(0), 5) + 0.0
            if np.ptp(places[k], 0).any():
                raise ValueError("a corner with a place of its own")
            parts.setdefault((tuple(places[k, 0]), tuple(v)), []).append(k)
        for (at, _v), which in parts.items():
            r = a.reshape(-1, 3, a.shape[1])[which].reshape(-1, a.shape[1])
            move = speed[which].mean((0, 1))
            c = r[:, 10:14] / ONE
            bright = bool(c[:, :3].max() > 1.005)
            colour = np.concatenate([np.clip(c[:, :3] * 128, 0, 255) if bright else np.clip(c[:, :3], 0, 1) * 255, np.clip(c[:, 3:], 0, 1) * 255], 1)
            place = _u(r[:, :3]) if face == "still" else r[:, 3:6] * (1, -1, 1) / ground.K
            one = {"how": _how(s, True), "face": face, "tris": np.concatenate([place, r[:, 6:8], colour], 1)}
            one.update(dict({} if face == "still" else {"at": _u(at)}, **({"move": [float(x) for x in move]} if np.abs(move).max() > 1e-6 else {})))
            one.update(dict({"turn": -turn} if turn else {}, **({"bright": True} if bright else {})))
            out.append(one)
    return out


def flicker(rows, steps):
    """rows of flat quads that face the eye and are there all the time, call by call -> (drops, tris) of a round in which each lives from its first step to its last"""
    a = np.array(rows[:4 * steps:2])
    if a.shape[1] % 6 or len(a) < 2 * steps or np.abs(a[:steps, :, 3:14] - a[steps:2 * steps, :, 3:14]).max() > 1:
        raise ValueError("its rhythm does not go into %d steps" % steps)
    head, out = [], []
    for q in range(0, a.shape[1], 6):
        k = keys(a[:steps, q:q + 6])
        head += [0, len(k)]
        out += k
    return head, np.array(out)


def bursts(frames):
    """[(the step it comes, its life (steps, 6, 14))]: flat quads that come and go; each is known by its place, which it keeps (several in one: by their order)"""
    out, now = [], {}
    for k, f in enumerate(frames[::2]):
        r = np.concatenate([x for _s, x in f]) if f else np.zeros((0, 14))
        if len(r) % 6:
            raise ValueError("sparks of another kind")
        here, many = {}, {}
        for q in r.reshape(-1, 6, 14):
            at = tuple(np.round(q[0, :3], 1))
            many[at] = many.get(at, 0) + 1
            one = here[at, many[at]] = now.get((at, many[at])) or (k, [])
            if one[0] == k:
                out.append(one)
            one[1].append(q)
        now = here
    return [(k, np.array(life)) for k, life in out]


class _Known:
    """the player, but for the lens rings"""
    def __enter__(self):
        self.was = ppp.SCREEN, ppp.KNOWN
        ppp.SCREEN, ppp.KNOWN = ppp.SCREEN | SKIP, ppp.KNOWN | SKIP

    def __exit__(self, *_):
        ppp.SCREEN, ppp.KNOWN = self.was


def _picture(state, own, common):
    """(h, w, 4) uint8, all of its page; no picture: white"""
    key = ppp.tex_key(state[0]) if state[0] is not None else None
    if key is None:
        return np.full((4, 4, 4), 255, np.uint8)
    got = ppp.picture(key, own, common)
    if got is None:
        raise ValueError("its picture is not there")
    return np.frombuffer(got[2], np.uint8).reshape(got[1], got[0], 4)


def _corners(rows):
    """triangles as in picture.json"""
    c = np.clip(rows[:, 10:14] / ONE, 0, 1) * 255
    return np.concatenate([_u(rows[:, :3]), rows[:, 6:8], c], 1)


def still(frames):
    """[(state, rows, slide a GFR | None)] of an effect whose shapes stand still; None: something moves"""
    first, last = frames[0], frames[-1]
    if any([s for s, _r in f] != [s for s, _r in first] or any(len(a) != len(b) for (_s, a), (_t, b) in zip(f, first)) for f in frames):
        return None
    out, n = [], len(frames) - 1
    for i, (s, a) in enumerate(first):
        if s[2] & 1:                                                  # turns to the eye
            return None
        ways = [f[i][1] - a for f in frames]
        if any(np.abs(np.delete(w, (6, 7), 1)).max() > 1 for w in ways) or any(np.ptp(w[:, 6:8], 0).max() > 1e-3 for w in ways):
            return None
        way = np.unwrap([w[0, 6:8] for w in ways], axis=0, period=1)
        speed = way[-1] / n
        if np.abs(way - np.arange(n + 1)[:, None] * speed).max() > 0.02:
            return None
        out.append((s, last[i][1] if not speed.any() else a, speed if np.abs(speed).max() > 1e-7 else None))
    return out


def _drops(player, steps):
    """-> state, [(born, its life: (steps, 6, 14))]; a drop whose picture is several quads (DATA: the Tower's stairs) = as many of one each"""
    known, state, quads = {}, None, None
    for k in range(steps):
        player.frame()
        f = player.frame()                                            # a step is two calls, with one picture
        here = [d for s in player.slots for c in s.prog.commands if c.id == DROPS for p in s.run
                for d in p.pool.get(c.work[2], {}).get("drops", ()) if d is not None and d.life]
        rows = np.concatenate([r for _s, r in f] or [np.zeros((0, 14))])
        states = {s for s, _r in f}
        if here:
            quads = quads or max(1, len(rows) // (6 * len(here)))
        if len(rows) != 6 * len(here) * (quads or 1) or len(states | ({state} if state else set())) > 1:
            raise ValueError("%d corners for %d drops" % (len(rows), len(here)))
        state = state or next(iter(states), None)
        for i, q in enumerate(rows.reshape(-1, 6, 14)):
            d = here[i // quads]
            known.setdefault((id(d), i % quads), (d, k, []))[2].append(q)   # (the drop is held: its id stays its own)
    return state, [(k, np.array(life)) for _d, k, life in known.values()]


def keys(life):
    """(steps, 6, 14) -> [KEY numbers], as few as NEAR allows"""
    a = life[:, 0]
    if np.ptp(life[:, :, :3], 1).max() > 0.1 or np.ptp(life[:, :, 10:14], 1).max() > 1 or np.abs(life[:, 0, 3:6] + life[:, 5, 3:6] - life[:, 1, 3:6] - life[:, 2, 3:6]).max() > 0.1:
        raise ValueError("a drop that is no flat picture")
    if life[:, :, 10:14].max() > ONE * 1.005:
        raise ValueError("a drop brighter than its picture")
    place, corners = _u(a[:, :3]), np.concatenate([life[:, c, 3:5] * (1, -1) / ground.K for c in (0, 1, 2)], 1)
    colour, part = np.clip(a[:, 10:14] / ONE, 0, 1) * 255, np.concatenate([life[:, 0, 6:8], life[:, 5, 6:8]], 1)
    n, at = len(life), [0]
    while at[-1] < n - 1:
        k = at[-1]
        best = k + 1
        for m in range(k + 2, n):
            if (part[m - 1] != part[k]).any() or np.abs(corners[m - 1] - corners[k]).max() > NEAR[0]:   # another picture from here on
                break
            t = ((np.arange(k + 1, m) - k) / (m - k))[:, None]
            if any(np.abs(x[k] + (x[m] - x[k]) * t - x[k + 1:m]).max() > most for x, most in ((place, NEAR[0]), (colour, NEAR[1]))):
                break
            best = m
        at.append(best)
    return [np.concatenate([[k], place[k], corners[k], part[k], colour[k]]) for k in at]


def rounds(drops, start, steps):
    """the drops born in `steps` steps from `start` on -> (drops, tris) of a loop"""
    head, out = [], []
    for born, life in drops:
        if start <= born < start + steps:
            k = keys(life)
            head += [born - start, len(k)]
            out += k
    if not head:
        raise ValueError("no drops")
    return head, np.array(out)


def _loop(effect, row, own, common, pic):
    player = ppp.Player(effect, element=row)
    state, drops = _drops(player, WARM + max(ROUND.values()) + 300)
    if state is None:
        raise ValueError("nothing is seen")
    img, tint = _picture(state, own, common), np.concatenate([life[:, :, 10:13].reshape(-1, 3) for _k, life in drops]) / ONE
    if tint.max() > 1.005:                                            # DATA: the Tower's entryway
        if np.ptp(tint, 0).max() > 0.01:
            raise ValueError("a fountain brighter than its picture whose colour changes")
        img = np.concatenate([np.clip(np.round(img[..., :3] * tint[0]), 0, 255).astype(np.uint8), img[..., 3:]], -1)
        drops = [(k, np.concatenate([life[:, :, :10], np.full(life.shape[:2] + (3,), ONE), life[:, :, 13:]], 2)) for k, life in drops]
    steps = ROUND[max(len(x) for _k, x in drops) > 64]
    head, tris = rounds(drops, WARM, steps)
    return {"how": _how(state), "pic": pic(img, (False, False)), "len": steps, "drops": head, "tris": tris}


def _baked(img, box, colour):
    """the part of a picture x a colour as added light, SIDE pixels: each product stops at 1 as KH2's do"""
    from PIL import Image
    x0, y0, x1, y1 = box
    a = img[y0:y1, x0:x1]
    big = np.stack([np.asarray(Image.fromarray(a[..., k]).resize((SIDE, SIDE), Image.Resampling.BICUBIC), float) for k in range(4)], -1) / 255
    out = np.clip(big[..., :3] * colour[:3], 0, 1) * np.clip(big[..., 3:] * colour[3], 0, 1)
    out[[0, -1]] = 0
    out[:, [0, -1]] = 0                                               # (it stops at its edge)
    return np.concatenate([np.round(out * 255), np.full((SIDE, SIDE, 1), 255)], -1).astype(np.uint8)


def _box(uv, w, h):
    lo, hi = uv.min(0) * (w, h), uv.max(0) * (w, h)
    return tuple(int(round(v)) for v in (*lo, *hi))


def _finer(rows):
    """each triangle as four: what is over the limit stops there and not at the next corner"""
    a, b, c = rows[0::3], rows[1::3], rows[2::3]
    d, e, f = (a + b) / 2, (b + c) / 2, (c + a) / 2
    return np.stack([a, d, f, d, b, e, f, e, c, d, e, f], 1).reshape(-1, rows.shape[1])


def _sun(effect, row, dpd, common, pic):
    own, lens, flash = dpd.textures(), None, None
    for p in effect.programs:
        for c in p.commands:
            if c.id == LENS:
                far, near = struct.unpack_from("<fB", c.keys[0][1], 8)
                lens = (far - near) / ground.K
            elif c.id == FLASH:
                shape, r, g, b, a, size, wide, across, up = struct.unpack_from("<I4BfH2B", c.keys[0][1], 4)
                if size > 0:
                    if (across, up) != (2, 1):
                        raise ValueError("a lens light of another kind")
                    flash = shape, (r / 128, g / 128, b / 128, a / 128), size, wide / ground.K
    player, last = ppp.Player(effect, element=row), None
    for _ in range(2 * SEEN):
        last = player.frame() or last
    if not last or len(last) != 2 or [s[2] & 1 for s, _r in last] != [0, 1] or [_how(s) for s, _r in last] != ["add", "add"] or len(last[1][1]) != 6 or last[0][0][0] is not None:
        raise ValueError("a sun of another kind")
    (_s, core), (state, halo) = last
    img = _picture(state, own, common)
    h, w = img.shape[:2]
    half = np.ptp(halo[:, 3:5], 0) / 2 / ground.K
    out = {"at": _u(halo[0, :3]), "core": {"pic": pic(np.full((4, 4, 4), 255, np.uint8), (False, False)), "tris": _corners(_finer(core))},
           "halo": {"pic": pic(_baked(img, _box(halo[:, 6:8], w, h), halo[0, 10:14] / ONE), (False, False)), "x": half[0], "y": half[1]}}
    if lens and flash:
        shape, colour, size, wide = flash
        _len, _flag, tex, runs = dpd.shape(shape).frames[0]
        if len(runs) != 1 or len(runs[0][1]) != 6:
            raise ValueError("a lens light of another shape")
        _b, xy, uv, _c = runs[0]
        img = _picture((tex,), own, common)
        h, w = img.shape[:2]
        half = np.ptp(xy, 0) / 2 * size * np.array(struct.unpack_from("<2f", row, 0x34)) / ground.K
        out["flash"] = {"pic": pic(_baked(img, _box(uv / 4096, w, h), colour), (False, False)), "x": half[0], "y": half[1], "far": lens, "wide": wide}
    return out


def _only(effect, wanted):
    """the effect with only some of what it draws; all else goes on in it: wanted(number of the program, command)"""
    out, out_ = copy.copy(effect), []
    for i, p in enumerate(effect.programs):
        p = copy.copy(p)
        p.commands = [c for c in p.commands if c.id not in ppp.DRAWN or wanted(i, c.id)]
        out_.append(p)
    out.programs, out.uses = out_, sorted({c.id for p in out_ for c in p.commands})
    return out


def _others(out, player, own, common, pic):
    """what does not stand still, nor is a fountain: lights that turn to the eye; sparks"""
    def painted(state):
        return pic(_picture(state, own, common), (not state[2] & ENDS,) * 2)
    frames = [player.frame() or [] for _ in range(2 * WARM)]
    if not all(frames):
        frames = [player.frame() or [] for _ in range(2 * (BURSTS + SEEN))]
        states = {s for f in frames for s, _r in f}
        if len(states) != 1 or [s[2] & (1 | UPRIGHT) for s in states] != [1]:
            raise ValueError("it moves in a way of its own")
        head, tris = rounds(bursts(frames), 1, BURSTS)                # (not from 0: what is there already would begin in its middle)
        late = len(out.get("loops", ())) * BURSTS // 3                # (the Computer Room has two of these; KH2's dice never let them flash together, our one seed would)
        head[::2] = [(k + late) % BURSTS for k in head[::2]]
        state, = states
        out.setdefault("loops", []).append({"how": _how(state), "pic": painted(state), "len": BURSTS, "drops": head, "tris": tris})
        return
    shapes, loops = [], []
    for i in range(len(frames[0])):
        mine = [[f[i]] for f in frames if len(f) > i]
        if len(mine) != len(frames):
            raise ValueError("it comes and goes")
        state = mine[0][0][0]
        try:
            shapes += [dict(o, pic=painted(state)) for o in faces(mine[:MOVES + 1])]
        except ValueError:
            if state[2] & (1 | UPRIGHT) != 1:
                raise
            head, tris = flicker([r for (_s, r), in mine], FLICKER)
            loops.append({"how": _how(state), "pic": painted(state), "len": FLICKER, "drops": head, "tris": tris})
    if shapes:
        out.setdefault("faces", []).extend(shapes)
    if loops:
        out.setdefault("loops", []).extend(loops)


def _one(out, effect, row, dpd, common, pic, log=print):
    uses = set(effect.uses)
    if DROPS in uses and uses & (set(ppp.DRAWN) - {DROPS}):           # several things at once (DATA: the door in the Tower's entryway)
        for i in [i for i, p in enumerate(effect.programs) if any(c.id == DROPS for c in p.commands)]:
            _one(out, _only(effect, lambda k, c: k == i and c == DROPS), row, dpd, common, pic, log)
        if RIBBON in uses:
            log("of an effect of its own the ribbon is not made")
        rest = _only(effect, lambda _k, c: c not in (DROPS, RIBBON))
        if set(rest.uses) & set(ppp.DRAWN):
            _one(out, rest, row, dpd, common, pic, log)
        return
    if LENS in uses:
        with _Known():
            out["sun"] = _sun(effect, row, dpd, common, pic)
    elif DROPS in uses:
        loop = _loop(effect, row, dpd.textures(), common, pic)
        out.setdefault("loops", []).append(loop)
    else:
        player, own = ppp.Player(effect, element=row), dpd.textures()
        frames = [player.frame() for _ in range(WARM)][-2 * SEEN:]
        if not all(frames) or not (rows := still(frames)):
            return _others(out, player, own, common, pic)
        for state, corners, slide in rows:
            layer = {"how": _how(state), "pic": pic(_picture(state, own, common), (True, True)), "tris": _corners(corners)}
            if corners[:, 10:13].max() > 1.005 * ONE:                 # (picture.json `bright`: 128 = as it is)
                layer["bright"] = True
                layer["tris"][:, 5:8] = np.clip(corners[:, 10:13] / ONE * 128, 0, 255)
            if slide is not None:
                layer["move"] = [float(v) for v in slide]
            same = next((l for l in out.setdefault("layers", []) if all(l.get(k) == layer.get(k) for k in ("how", "pic", "move", "bright"))), None)
            if same and same["how"] == "add":                         # (added light: the order does not count)
                same["tris"] = np.concatenate([same["tris"], layer["tris"]])
            else:
                out["layers"].append(layer)


def table(parts, on, common, pic, log=print):
    out, common = {}, ppp.Dpd(common).textures() if common else []
    for raw in (b for t, _n, b in parts if t == 18 and b[:4] == b"PAX_"):
        pax = ppp.Pax(raw)
        for i, row in enumerate(_rows(raw)):
            number, _ident, group = struct.unpack_from("<HHB", row)
            if group and group not in on:
                continue
            try:
                off, k = pax.rows[number]
                dpd = pax.dpds[off]
                with np.errstate(over="ignore", invalid="ignore"):
                    _one(out, ppp.Effect(dpd, dpd.lists[0][k]), row, dpd, common, pic, log)
            except Exception as e:                                    # one of them; the others and the area stay
                log("its own effect %d is left out: %s: %s" % (i, type(e).__name__, e))
    return out
