"""The tram that drives round an area: an object of KH2's own (areas.py `tram`: its name, the spawn list that has it, its sound), not a piece of the area file. Called by
bake.py, for the PC's files and the disc's alike: way, box and model are the same bytes in both (DATA 2026-12-25).

  path(ard, spawn) -> (points, start)      its way: DATA .ard, the path of the row that has one (id, how many, flags, x y z ..). Flags: 1 = closed, 2 = straight lines
  route(points, start) -> {step, way}      where it really is: way = [x, y, z, yaw, ..], a row for every `step` u of its slow drive, closed; Garry's Mod's units and axes
  box(sounds file, mdlx) -> lo, hi         the solid one stands on: BAR type 38 of obj/<name>.a.*: (1, ?, bone, where), a collision part as an area's. In the tram's own axes:
                                           x ahead, y to the left, z up, from its place on the way
  table(..) -> {step, way, lo, hi[, react, aim]}         ground.json `tram`: every player's and the server's, so it is part of the ground's hash
  lists(mdlx, finish) -> [list]            its model in those axes, as objects.py has lists; all of it on one bone
  asks(mdlx) -> (react, aim)               where KH2 offers Sora its two reaction commands: react = [[1 "Jump" | 2 "Jump on", x, y, z, across, high]], aim = [x, y] what he jumps
                                           towards; the tram's own axes, u. BAR type 23 (rows of 20 bytes, EXE): type 5 with the command's number, type 3
  sound(read, tram, ps2[, n]) -> wav | None  a sound of its own bank: LOOP what it sounds like while it drives, with its loop marked; LEAPS those of the two reactions
  far(info, key) -> u                      how far off its sounds are silent (DATA 12soundinfo.bar, EXE)
Its script (DATA F_TT000.mdlx, BAR type 3, read with boss/bdxscan.py; the game's half is core/towntram.lua) asks each frame for the way's direction and steers there:
  the way    a curve through the points, each one's slope half the way from its neighbour to its neighbour (EXE)
  direction  from the nearest place of the curve to the one 10 cm on; farther than 100 cm off the curve: from himself to that one (EXE)
  steering   `trap_obj_hover` 0.85: every 2 GFR the speed is 0.15 x the wish + 0.85 x the old one (EXE). So it swings out
             of a turn until those 100 cm bring it back: more in the middle of its street than the drawn curve (looked at from above, 2026-12-25)
  facing     from where it was 27 frames ago to where it is (script L1081, L3423); 27 frames of 1/60 s, as the PC's exe runs. A PS2 has half as many: twice as far back
Not done: another swing at the fast speed, and the first frames from its spawn place: the way here is the one round it comes to by itself after LAPS rounds.
All with plain numbers and in one order: the table must be the same text on every PC."""
import math
import os
import struct

import numpy as np

from arena import bgobj, kh2map
from town import ground, objects

BACK = 200.0                  # KH2 cm: the tram stands so far behind its place (DATA F_TT000.mset, motions 201 and 202: its first bone; the script knows it too: -200 in this area)
SLOW, STEP, EASE = 5.0, 2, 0.85    # cm a GFR (script: speed 2.5 x 2), GFR between two steps of the steering (EXE), what stays of the old speed
AHEAD, OFF = 10.0, 100.0      # cm
BEHIND = 27                   # frames
FINE, NEAR = 100, 60          # pieces of the curve between two points; pieces looked at to either side of the last place
LAPS, ROWS = 4, 4             # rounds before the one that is kept; steps of the steering to a row
MOST, WIDE = 400, 30000.0     # points; cm from the middle (ours)


# ---- its way
def path(ard, spawn):
    for t, n, b in kh2map.parts(ard):
        if t != 12 or n != spawn or len(b) < 8:
            continue
        p = 8
        for _ in range(struct.unpack_from("<i", b, 4)[0]):
            _k, _f, _i, ne, na, nw, nr, ns = struct.unpack_from("<BBhhhhhh", b, p)
            p += 0x2C
            start = struct.unpack_from("<3f", b, p + 4) if ne > 0 else None
            p += 64 * (ne + na)
            for _ in range(nw):
                _id, n, flags = struct.unpack_from("<hhB", b, p)
                if start:
                    if flags != 1 or not 3 <= n <= MOST:
                        raise ValueError("a way of another kind (%d points, flags %d)" % (n, flags))
                    points = [struct.unpack_from("<3f", b, p + 8 + 12 * k) for k in range(n)]
                    if not all(abs(v) <= WIDE for q in [*points, start] for v in q):   # (nan fails too)
                        raise ValueError("a way that leaves the area")
                    return points, start
                p += 8 + 12 * n
            p += 16 * nr + 8 * ns
    raise ValueError("no way in the list %s" % spawn)


def _curve(pts):
    n, out = len(pts), []
    slope = [[(pts[(i + 1) % n][a] - pts[i - 1][a]) * 0.5 for a in range(3)] for i in range(n)]
    for i in range(n):
        p, q, u, v = pts[i], pts[(i + 1) % n], slope[i], slope[(i + 1) % n]
        for k in range(FINE):
            t = k / FINE
            t2 = t * t
            t3 = t2 * t
            out.append([(2 * t3 - 3 * t2 + 1) * p[a] + (t3 - 2 * t2 + t) * u[a] + (3 * t2 - 2 * t3) * q[a] + (t3 - t2) * v[a] for a in range(3)])
    return out


def _nearest(c, at, i, reach):
    """-> (piece, part of it, place): the nearest place of the curve, `reach` pieces round piece i"""
    best, n = None, len(c)
    for j in range(i - reach, i + reach + 1):
        a, b = c[j % n], c[(j + 1) % n]
        dx, dz = b[0] - a[0], b[2] - a[2]
        size = dx * dx + dz * dz
        t = min(1.0, max(0.0, ((at[0] - a[0]) * dx + (at[2] - a[2]) * dz) / size)) if size > 0 else 0.0
        x, z = a[0] + t * dx - at[0], a[2] + t * dz - at[2]
        d = x * x + z * z
        if best is None or d < best[0]:
            best = d, j % n, t, [a[k] + t * (b[k] - a[k]) for k in range(3)]
    return best[1:]


def _on(c, i, at):
    """the place of the curve AHEAD cm on from `at` in piece i, as the crow flies"""
    n, last, was = len(c), at, 0.0
    for j in range(i + 1, i + 1 + n):
        q = c[j % n]
        d = math.sqrt((q[0] - at[0]) * (q[0] - at[0]) + (q[2] - at[2]) * (q[2] - at[2]))
        if d > AHEAD:
            t = (AHEAD - was) / (d - was)
            return [last[k] + t * (q[k] - last[k]) for k in range(3)]
        last, was = q, d
    raise ValueError("a way without length")


def _unit(v):
    size = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    return [x / size for x in v] if size > 0 else [0.0, 0.0, 0.0]


def _drive(c, start, steps):
    """yields (piece + part, place) before each step"""
    at, v, i = list(start), [0.0, 0.0, 0.0], _nearest(c, start, 0, len(c) // 2)[0]
    for _ in range(steps):
        i, t, near = _nearest(c, at, i, NEAR)
        yield i + t, tuple(at)
        to = _on(c, i, near)
        off = [to[k] - at[k] for k in range(3)]
        far = math.sqrt(off[0] * off[0] + off[1] * off[1] + off[2] * off[2]) > OFF
        w = _unit(off if far else [to[k] - near[k] for k in range(3)])
        v = [w[k] * SLOW * (1 - EASE) + v[k] * EASE for k in range(3)]
        at = [at[k] + v[k] * STEP for k in range(3)]


def route(points, start):
    c = _curve([list(map(float, p)) for p in points])
    long = sum(math.sqrt(sum((c[i][a] - c[i - 1][a]) ** 2 for a in range(3))) for i in range(len(c)))
    if not long > 20 * AHEAD:
        raise ValueError("a way without length")
    run, rounds, last = [], [], None
    for s, at in _drive(c, start, int((LAPS + 3) * long / (SLOW * STEP) * 1.3) + 1000):
        run.append(at)
        if last is not None and s < last - len(c) / 2:         # past the first point again: at this part of the step
            rounds.append(len(run) - 2 + (len(c) - last) / (s + len(c) - last))
            if len(rounds) == LAPS + 1:
                break
        last = s
    if len(rounds) <= LAPS:
        raise ValueError("a way it does not get round")

    def place(t):
        i = min(int(t), len(run) - 2)
        f = t - i
        return [run[i][a] + f * (run[i + 1][a] - run[i][a]) for a in range(3)]
    a, b = rounds[-2:]
    n, gap = int((b - a) / ROWS + 0.5), [x - y for x, y in zip(place(a), place(b))]
    out, blend = [], n // 10                                   # one round does not end to the millimetre where the next one begins: made even over the last tenth
    for k in range(n):
        t = a + (b - a) * k / n
        p, q = place(t), place(t - BEHIND / STEP)
        w = max(0, k - n + blend) / max(blend, 1)
        x, y, z = ground.gmod([p[i] + w * gap[i] for i in range(3)]).tolist()
        out += [round(x, 3), round(y, 3), round(z, 3), round(math.degrees(math.atan2(-(p[0] - q[0]), p[2] - q[2])), 3)]
    return {"step": round((b - a) / n * SLOW * STEP / ground.K, 6), "way": out}


# ---- its solid and its model
def _part(b, kind, name):
    got = [p for t, _n, p in kh2map.parts(b) if t == kind and p]
    if not got:
        raise ValueError("no %s in it" % name)
    return got[0]


def _stand(m):
    """each bone of the model at rest -> 3 x 4 into the tram's axes, u. A model's x is to the left, y UP, z ahead (EXE, seen from the object: x left, y down, z back)"""
    out = []
    for b in m.bones:
        (cx, cy, cz), (sx, sy, sz) = np.cos(b.rest[3:6]), np.sin(b.rest[3:6])
        turn = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
        w = np.eye(4)
        w[:3, :3], w[:3, 3] = turn * np.array(b.rest[:3]), b.rest[6:]
        out.append(w if b.parent < 0 else out[b.parent] @ w)
    ours = np.array([[0, 0, 1, -BACK], [1, 0, 0, 0], [0, 1, 0, 0]]) / ground.K
    return [ours @ w for w in out]


def _model(mdlx):
    return bgobj.model(_part(mdlx, 4, "model"))


def box(sounds, mdlx):
    b, bones = _part(sounds, 38, "solid"), _stand(_model(mdlx))
    n, _, bone, at = struct.unpack_from("<4I", b)
    if n != 1 or bone >= len(bones):
        raise ValueError("a solid of another kind (%d, bone %d)" % (n, bone))
    p = np.concatenate([f.p for f in ground._faces(b[at:], "tram")])
    p = np.stack([-p[:, 1], -p[:, 2], p[:, 0]], -1) * ground.K        # (back from Garry's Mod's axes: here they are the bone's, nothing is turned)
    p = np.c_[p, np.ones(len(p))] @ bones[bone].T
    lo, hi = p.min(0), p.max(0)
    if not (hi - lo > 1).all() or not np.abs(p).max() < 2000:
        raise ValueError("a solid without a room in it")
    return [round(float(v), 3) for v in lo], [round(float(v), 3) for v in hi]


JUMP, ON, DUMMY, REACT, AIM = 437, (438, 623), 0, 5, 3     # commands (DATA 03system cmd; the script's trigger 11): 623 = 438 out of the first one's jump, at the same places; row types


def asks(mdlx):
    b, bones = _part(mdlx, 23, "places"), _stand(_model(mdlx))
    n, on = struct.unpack_from("<2I", b)
    react, aim = [], None
    for k in range(n):
        group, _, cmd, kind, shape, bone, x, y, z, up, across, high = struct.unpack_from("<BBhBBhhhhhhh", b, 0x40 + 20 * k)
        if not on >> group & 1 or not (kind == AIM or kind == REACT and cmd in (JUMP, *ON)):
            continue
        if shape not in (0, 3) or not 0 <= bone < len(bones):       # (0 = an egg, 3 = a ball: EXE takes both the same way)
            raise ValueError("a place of another kind (%d, bone %d)" % (shape, bone))
        at = bones[bone] @ [x, y, z, 1]
        at[2] += up / ground.K
        at = [round(float(v), 3) + 0.0 for v in at]
        if kind == AIM:
            aim = aim or at[:2]
            continue
        row = [1 if cmd == JUMP else 2, *at, round(across / ground.K, 3), round(high / ground.K, 3)]
        if min(row[4:]) <= 0 or max(map(abs, row)) > 2000:
            raise ValueError("a place without a size")
        if row not in react:
            react.append(row)
    if not react or not aim:
        raise ValueError("no places in it")
    return react, aim


def table(ard, mdlx, sounds, spawn, log=lambda x: None):
    lo, hi = box(sounds, mdlx)
    out = dict(route(*path(ard, spawn)), lo=lo, hi=hi)
    try:
        out["react"], out["aim"] = asks(mdlx)
    except (ValueError, struct.error, IndexError) as e:                # (it drives all the same)
        log("nobody can jump onto the tram: %s" % e)
    return out


def lists(mdlx, finish):
    m = _model(mdlx)
    bones = _stand(m)
    out = objects._lists(m)
    for l in out:
        t = np.array(l["tris"], float).reshape(-1, 9)
        p = np.stack([-t[:, 1], t[:, 2], -t[:, 0]], -1) * ground.K   # (as above)
        on = np.array(l.pop("on", None) or [l.get("bone", 0)] * len(t))
        t[:, :3] = np.round(np.einsum("nij,nj->ni", np.array(bones)[on], np.c_[p, np.ones(len(p))]), 4)
        l.update(tris=[objects._round(v) for v in t.reshape(-1)], bone=0)
    finish(out, bgobj.Thing(None, _part(mdlx, 7, "pictures"), [], 0))
    return out


# ---- its sound
LOOP = 16        # DATA F_TT000.mset: motion 202 (it drives; 201 = it stands has none) has range 51 (0, 16, 0) all the time: the loop 16 of the object's own bank (EXE)

LEAPS = {"jump": 20, "jumpon": 21}     # DATA F_TT000.mset: motions 252 and 253 have the trigger 8 (348, 20 / 21) at GFR 1

# How far: every sound in the world is as loud as its entry says up to 560 cm (cl_towntram.lua), then falls evenly to nothing at far (EXE; EXE).
# far = sqrt(the area's number) x 142 x 2.5 cm (EXE; EXE). The number: DATA 12soundinfo.bar, a part for each world, 24 bytes a
# room, its second short; -1 = 100 (EXE). Read in the PC's exe; a disc's own driver was not read, its data are the same
INFO, USUAL = "kh2_first/original/12soundinfo.bar", 100


def far(info, key):
    n = USUAL
    try:
        b = next(p for t, name, p in kh2map.parts(info or b"") if name.rstrip("\0 ") == key[:2])
        room = int(key[2:])
        if room < struct.unpack_from("<I", b)[0]:
            n = struct.unpack_from("<h", b, 4 + 24 * room + 2)[0]
    except (StopIteration, struct.error, ValueError, IndexError):
        pass
    return round(math.sqrt(n if n > 0 else USUAL) * 142 * 2.5 / ground.K, 1)


def wav(pcm, rate, start=None, end=None):
    """int16 (n, channels) -> one channel (only such a sound has a place in the world), the loop's marks as the engine reads them (start None: it sounds once)"""
    from gmod import soundfiles
    from ps2 import render
    to = soundfiles.OUT_RATE / rate
    x = soundfiles.resample(pcm[:end].astype(np.float32).mean(axis=1, keepdims=True), rate)
    if start is None:
        with _Bytes() as f:
            render.write_wav(f.path, np.clip(np.round(x[:, 0]), -32768, 32767).astype("<i2"), soundfiles.OUT_RATE)
            return f.read()
    a, b = int(round(start * to)), min(int(round(end * to)), len(x))
    if not 0 <= a < b:
        raise ValueError("a sound without a loop")
    with _Bytes() as f:
        render.write_wav(f.path, np.clip(np.round(x[:b, 0]), -32768, 32767).astype("<i2"), soundfiles.OUT_RATE, (a, b))
        return f.read()


class _Bytes:
    def __enter__(self):
        import tempfile
        self.dir = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.dir.name, "a.wav")
        return self

    def __exit__(self, *_):
        self.dir.cleanup()

    def read(self):
        with open(self.path, "rb") as f:
            return f.read()


def sound(read, names, ps2, number=LOOP):
    """read(name) -> bytes | None; names = areas.py sounds(): {what: the file's name}. PC: its bigger sound file (SCD); disc: the object's own bank, played as the PS2's driver does"""
    if ps2:
        from ps2 import render, seb, wd
        b, common = read(names["own"]), read(names["wave"])
        if not b or not common:
            return None
        r = render.render_sound(seb.SebBank(seb.bar_entry(b, 31)), {"own": wd.Wd(seb.bar_entry(b, 32)), "se/wave0000.wd": wd.Wd(common)}, number, "tram#%d" % number)
        if number != LOOP:
            return wav(r.pcm, render.OUT_HZ) if len(r.pcm) and not r.loops else None
        return wav(r.pcm, render.OUT_HZ, r.loop_start, r.loop_end) if r.loops else None
    b = read(names["pc"])
    if not b:
        return None
    from sorabuild.fx import mkextra
    head, = struct.unpack_from("<H", b, 14)
    at, = struct.unpack_from("<I", b, head + 0x20 + 4 * number)
    size = 0x10 + (0x30 if struct.unpack_from("<I", b, 8)[0] >= 4 else 0)
    if not at or not b[at]:
        return None
    n, = struct.unpack_from("<H", b, at + size + 2)
    ch, rate, align, coefs, data = mkextra.scd_stream(None, n, b)
    stream, = struct.unpack_from("<I", b, struct.unpack_from("<I", b, head + 12)[0] + 4 * n)
    a, z = struct.unpack_from("<2I", b, stream + 16)
    pcm = np.frombuffer(mkextra.decode_msadpcm(ch, align, coefs, data), "<i2").reshape(-1, ch)
    if number != LOOP:
        return wav(pcm, rate)
    each = (align - 7 * ch) * 2 // ch + 2                     # samples of a block; the loop's ends are counted in bytes
    return wav(pcm, rate, a // align * each, min(-(-z // align) * each, len(pcm)))
