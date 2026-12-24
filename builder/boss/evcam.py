"""A boss's own camera motions (bossodd work): the BAR entries of type 0x16 of his .a.us, small event files that trap_obj_camera_start
names ("00" the clash, "10" The End, "80" the take-back for Roxas). EXE finds them by name, EXE runs them.
The two of a beaten boss (D-BOSS-70) are the same kind of file: the mission's "re_deadboss-..", then 00battle.bin's "re_deadboss2-.." (EXE).

File = records {u16 size (with these 4 bytes), u16 type, payload}, size 0 = the end (EXE). Read here:
  8     u16 last frame                                                       (event frames: 30 a second = 2 GFR, EXE)
  0x13  a camera: u16 id, 8 x {u16 first key, u16 keys} (eye x y z, look x y z, roll, fov), then the keys, 16 bytes each at +0x28 of the
        record: u32 (bits 0..28 the time in 1/512 s, with a sign: a key may lie before 0, EXE; bits 29..31 the curve: 0 hold, 1 line, 2..4 Hermite), f32 value, f32 slope in,
        f32 slope out (a second) (EXE)
  6     s16 id, s16 first, s16 last frame: when that camera shows (EXE)
  0x12  s16 frame, s16 frames, s16 kind: a screen fade (EXE; kind 5 = from white)
  0x51  s16 frame, s16 -, s16 whom: from there on the camera goes with 1 = the player (EXE kind 3: his place and
        facing at that moment, then only his place runs on), 2 = the beaten boss (kind 4: the same, the place = his death effect's)
  0     from byte 10 on: the event's name
  0x31  s16 frame, s16 0: at the end the player's camera eases over from the last picture instead of a cut (EXE)
        s16 1: from that frame to the end the picture goes over to the player's own camera, eye, look, roll and fov each on a Hermite curve
        that begins and ends at rest (EXE: two keys a channel, curve 2, slopes 0); its own keys count no more
  0x3C  s16 frame, s16 element, s16 0: a screen effect of the file's own PAX starts there and stays to the end (EXE): the trail
The scene at a fight's start (Data Axel plan Task 20) is the mission's "re_13-..".
Values: KH cm in the player's own frame where he stood when it began (EXE kind 2), +x his left, +y up, +z ahead (KH2 turns y and z
over itself, EXE); roll and fov in degrees, fov = up and down (EXE with 1).
"""
import struct

CHANNELS = ("ex", "ey", "ez", "lx", "ly", "lz", "roll", "fov")
T_NAME, T_END, T_SHOW, T_FADE, T_CAMERA, T_EASE, T_SMEAR, T_ON = 0, 8, 6, 0x12, 0x13, 0x31, 0x3C, 0x51
NAME_AT = 10
KEYS_AT, KEY = 0x28, struct.Struct("<I3f")
GFR = 2     # a frame of an event file


def records(data):
    p = 0
    while p + 4 <= len(data):
        size, kind = struct.unpack_from("<HH", data, p)
        if size == 0:
            return
        if size < 4 or p + size > len(data):
            raise ValueError("event record at %#x: size %d" % (p, size))
        yield kind, data[p:p + size]
        p += size


def _camera(rec):
    ch = []
    for i in range(len(CHANNELS)):
        first, n = struct.unpack_from("<HH", rec, 6 + 4 * i)
        if KEYS_AT + KEY.size * (first + n) > len(rec):
            raise ValueError("camera channel %s: keys %d..%d outside the record" % (CHANNELS[i], first, first + n))
        keys = []
        for k in range(first, first + n):
            t, v, a, b = KEY.unpack_from(rec, KEYS_AT + KEY.size * k)
            at = t & 0x1FFFFFFF
            keys.append([at - 0x20000000 if at & 0x10000000 else at, t >> 29, round(v, 4), round(a, 4), round(b, 4)])
        ch.append(keys)
    return struct.unpack_from("<H", rec, 4)[0], ch


def parse(data):
    """one event file -> {"len": GFR, "ease": bool, "shots": [[first GFR, last GFR, [8 channels of [time, curve, value, in, out]]]],
    "fades": [[GFR, GFR long, kind]], "on": [[GFR, whom]] (0x51)}; None when it shows no camera"""
    end, cams, show, fades, on, ease = 0, {}, [], [], [], False
    for kind, rec in records(data):
        if kind == T_END:
            end = struct.unpack_from("<H", rec, 4)[0]
        elif kind == T_CAMERA:
            i, ch = _camera(rec)
            cams[i] = ch
        elif kind == T_SHOW:
            show.append(struct.unpack_from("<3h", rec, 4))
        elif kind == T_FADE:
            fades.append(struct.unpack_from("<3h", rec, 4))
        elif kind == T_ON:
            on.append([struct.unpack_from("<h", rec, 4)[0] * GFR, struct.unpack_from("<h", rec, 8)[0]])
        elif kind == T_EASE:
            ease = ease or struct.unpack_from("<h", rec, 6)[0] == 0
    shots = [[a * GFR, b * GFR, cams[i]] for i, a, b in show if i in cams]
    if not shots or end <= 0:
        return None
    return {"len": end * GFR, "ease": ease, "shots": shots, "fades": [[f * GFR, n * GFR, k] for f, n, k in fades], "on": on}


def name(data):
    """the name inside an event file ("re_deadboss-0a"); "" without one"""
    for kind, rec in records(data):
        return rec[NAME_AT:].split(b"\0")[0].decode("latin-1") if kind == T_NAME else ""
    return ""


def _find(bar, stem):
    """the bytes of a file's first event called <stem>-..; None: there is none"""
    return next((e for t, _nm, e in bar if t == 0x16 and name(e).split("-")[0] == stem), None)


def scene(bar, stem):
    """named() of a fight's start scene, with "home" (GFR: from there on the picture goes over to the player's own camera) and "smear" (GFR:
    the trail begins), each only when the event has it"""
    e = _find(bar, stem)
    out = parse(e) if e else None
    for kind, rec in records(e) if out else ():
        if kind == T_EASE and struct.unpack_from("<h", rec, 6)[0] == 1:
            out["home"] = struct.unpack_from("<h", rec, 4)[0] * GFR
        elif kind == T_SMEAR and struct.unpack_from("<h", rec, 8)[0] == 0:
            out["smear"] = struct.unpack_from("<h", rec, 4)[0] * GFR
    return out


def named(bar, stem):
    """parse() of a file's first event called <stem>-..; None: there is none"""
    e = _find(bar, stem)
    return parse(e) if e else None


def cameras(bar):
    """{name: parse()} of a file's (type, name, bytes) entries"""
    out = {}
    for t, nm, e in bar:
        if t == 0x16:
            c = parse(e)
            if c:
                out[nm] = c
    return out
