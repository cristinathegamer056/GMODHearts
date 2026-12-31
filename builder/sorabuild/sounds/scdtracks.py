"""A PC sound as its SCD entry plays it, not only the first clip it names (Sephiroth plan Task 13; mine/mine_sounds.py TRACK_BANKS).

  takes(scd bytes, sound[, seconds]) -> ([pcm float32 (n, channels), 48000 Hz, 1.0 = full], gain)
      several takes where KH2 throws dice: each play in GMod picks one of them evenly (core/sndvariant.lua), so a clip KH2 plays twice as often
      is in the list twice. gain > 1: all takes were turned down by it, their volume must go up by it. seconds: of an endless sound
  needs(scd bytes, sound) -> False where that would only be its first clip from the start, at its own volume and pitch: such a sound (and an endless one
      without a written length) stays the clip as it is (codec "adpcm")

DATA (the sounds of se363, se393, se262, the enemies' se201, se214, se200, se236 and the 86 of se000 that Setup takes; the waits after a key-on are the clips' own lengths, so times are ms). A sound entry's rows are tracks, a track is a
small program that plays one clip. Entry types: 1 = all rows at once; 12 = KH2's dice: each row {track, clip, end of its share of 100, slot};
13 = {track, clip, 0, slot}, one slot after the other (every one gets a take: which one is next is not kept, GUESS); rows of one slot belong together.
Commands (names PUBLIC, VFXEditor's reading of SCD tracks; u16 number, then):
  1 volume, 2 pitch {value, ms}: there at once, or in a line over so long (the line: GUESS)      3 wait {ms}        5 release {ms}
  7 key on     0xC key off: the clip goes out over the release (a line: GUESS)      9 random pitch {highest, lowest factor} (even dice: GUESS)
  8 random volume {highest, lowest} (se266 64, 1 to 0.97; even dice: GUESS)      0x24 the clip stops at once (se322 29, where the key off stands in all others, its
      volume gone down to nothing: GUESS)
  0xD .. 0xE a loop without an end: the clip goes round between its own two loop points      0 the end
  6, 0x21 pan: the middle, or -2 = the speakers behind (GUESS from what follows): the late, quiet copy in se000 19 and 23, se393 34, 36 and 38. Such a track is
      left out beside another one: in the sound of the HD version in stereo it is not there (FOOTAGE: three recordings, all five sounds), nor on the disc. 0x1D, 0x2F, 0x3F: the same bytes in every track, left out
Only for a bank whose sounds use nothing else (another command: ValueError). ADPCM clips only.
"""
import os
import struct
import sys
from functools import reduce
from math import gcd

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "fx"))
import mkextra  # noqa: E402

RATE = 48000
PITCH_TAKES = 4        # of a sound whose only dice are its pitch (as many as the PS2 build makes, ps2/render.py VARIANT_TAKES)
GOLDEN = 0.6180339887  # spreads the takes' pitches evenly, the same in every build
LOBES = 8
ARGS = {0: "", 1: "fi", 2: "fi", 3: "i", 5: "i", 6: "fi", 7: "", 8: "ff", 9: "ff", 0xC: "", 0xD: "ii", 0x1D: "i", 0x21: "fi", 0x24: "", 0x2F: "H", 0x3F: "3H"}


def _program(d, o):
    """a track -> {"on", "off" (ms, None = endless), "release", "dice" (highest, lowest) pitch, "loud" the same of its volume, 1: [(ms, ms, value)], 2: the same}"""
    p, t = {"on": None, "off": None, "release": 0, "dice": None, "loud": None, "back": False, 1: [], 2: []}, 0
    while True:
        n, = struct.unpack_from("<H", d, o)
        if n not in ARGS:
            raise ValueError("sound track command %#x is not known" % n)
        a = struct.unpack_from("<" + ARGS[n], d, o + 2)
        o += 2 + struct.calcsize("<" + ARGS[n])
        if n in (1, 2):
            p[n].append((t, t + a[1], a[0]))
        elif n == 3:
            t += a[0]
        elif n == 6:
            p["back"] = a[0] < -1
        elif n == 5:
            p["release"] = a[0]
        elif n == 7:
            p["on"] = t
        elif n == 9:
            p["dice"] = a
        elif n == 8:
            p["loud"] = a
        elif n in (0xC, 0x24) and p["off"] is None:
            p["off"] = t
            if n == 0x24:
                p["release"] = 0
        if n in (0, 0xC, 0xD, 0x24):
            if p["on"] is None:
                raise ValueError("a sound track without a key on")
            return p


def _curve(steps, t):
    """the value at each time t (ms)"""
    at, v, now = [-1.0], [1.0], 1.0
    for a, b, x in steps:
        at += [a, max(b, a)]
        v += [now, x]
        now = x
    out = np.interp(t, at, v)
    return np.where(t >= at[-1], now, out)


def _clip(d, i, seconds):
    """stream i -> float (n, channels) and its rate; an endless one goes round between its loop points until `seconds` are full"""
    ch, rate, ba, coefs, data = mkextra.scd_stream(None, i, d)
    x = np.frombuffer(mkextra.decode_msadpcm(ch, ba, coefs, data), "<i2").reshape(-1, ch).astype(np.float64) / 32768
    if seconds:
        hs, = struct.unpack_from("<H", d, 0x0E)
        at, = struct.unpack_from("<I", d, struct.unpack_from("<I", d, hs + 12)[0] + 4 * i)
        a, b = struct.unpack_from("<II", d, at + 0x10)
        b = min(b, len(x))
        if not 0 <= a < b:
            raise ValueError("an endless sound whose clip has no loop")
        more = int(seconds * rate) + LOBES + 1 - b
        if more > 0:
            x = np.concatenate([x[:b], np.tile(x[a:b], (more // (b - a) + 1, 1))])
    return x, rate


def _at(x, pos, fastest):
    """x read at the places pos (a windowed sinc, its low pass at the fastest speed)"""
    fc, half = min(1.0, 1 / fastest), int(np.ceil(LOBES * max(1.0, fastest)))
    out = np.empty((len(pos), x.shape[1]))
    for a in range(0, len(pos), 4096):
        p = pos[a:a + 4096]
        k = np.floor(p).astype(np.int64)[:, None] + np.arange(1 - half, half + 1)
        u = k - p[:, None]
        w = fc * np.sinc(u * fc) * (0.5 + 0.5 * np.cos(np.pi * np.clip(u / half, -1, 1)))
        w = np.where((k >= 0) & (k < len(x)), w, 0) / w.sum(axis=1, keepdims=True)
        out[a:a + 4096] = np.einsum("nk,nkc->nc", w, x[np.clip(k, 0, len(x) - 1)])
    return out


def _track(p, clip, factor, seconds):
    """(first sample, pcm) of one track"""
    x, rate = clip
    on, off = p["on"], p["off"]
    long = seconds * 1000 - on if seconds else off - on + p["release"]
    t = np.arange(int(round(long * RATE / 1000))) * 1000 / RATE          # ms since the key on
    step = _curve(p[2], t + on) * factor * rate / RATE
    pos = np.concatenate([[0.0], np.cumsum(step)[:-1]])
    n = int(np.searchsorted(pos, len(x)))
    if n == 0:
        return 0, np.zeros((0, x.shape[1]))
    t, y = t[:n], _at(x, pos[:n], step[:n].max())
    v = _curve(p[1], t + on)
    if off is not None and p["release"]:
        v = v * np.clip(1 - (t - (off - on)) / p["release"], 0, 1)
    return int(round(on * RATE / 1000)), y * v[:, None]


def _entry(d, sound):
    """-> its type, its rows, {track: its program}"""
    hs, = struct.unpack_from("<H", d, 0x0E)
    _ns, _nt, _na, _, otrk, _ = struct.unpack_from("<HHHHII", d, hs)
    o, = struct.unpack_from("<I", d, hs + 0x20 + 4 * sound)
    n, kind = d[o], d[o + 3]
    if kind not in (1, 12, 13):
        raise ValueError("sound %d: entry type %d is not known" % (sound, kind))
    core = o + 0x10 + (0x30 if struct.unpack_from("<I", d, 8)[0] >= 4 else 0)     # (kh2snd.py Scd.sound)
    rows = [struct.unpack_from("<4H" if kind != 1 else "<2H", d, core + (8 if kind != 1 else 4) * k) for k in range(n)]
    prog = {r[0]: _program(d, struct.unpack_from("<I", d, otrk + 4 * r[0])[0]) for r in rows}
    rows = [r for r in rows if not prog[r[0]]["back"]] or rows
    return kind, rows, {r[0]: prog[r[0]] for r in rows}


def needs(d, sound):
    _kind, rows, prog = _entry(d, sound)
    p = prog[rows[0][0]]
    if any(q["off"] is None for q in prog.values()):
        return False
    if len(rows) > 1 or p["on"] or p["dice"] or p["loud"] or any(v != 1 for k in (1, 2) for _a, _b, v in p[k]):
        return True
    ch, rate, ba, _c, data = mkextra.scd_stream(None, rows[0][1], d)
    frames = len(data) // ba * ((ba - 7 * ch) * 2 // ch + 2)
    return p["off"] < frames * 1000 / rate - 2      # (KH2 writes a clip's length in whole ms)


def around(d, sound):
    """an endless sound -> how long its clip is (s), one round of it in GMod; any other: 0"""
    _kind, rows, prog = _entry(d, sound)
    if all(q["off"] is not None for q in prog.values()):
        return 0
    ch, rate, ba, _c, data = mkextra.scd_stream(None, rows[0][1], d)
    return len(data) // ba * ((ba - 7 * ch) * 2 // ch + 2) / rate


def takes(d, sound, seconds=0):
    kind, rows, prog = _entry(d, sound)
    if any(p["off"] is None for p in prog.values()) != bool(seconds):
        raise ValueError("sound %d is %s" % (sound, "not endless" if seconds else "endless: how many seconds?"))
    dice = any(p["dice"] or p["loud"] for p in prog.values())
    if kind == 1:
        plays = [rows] * (PITCH_TAKES if dice else 1)
    else:
        slots, ends = {}, {}
        for r in rows:
            slots.setdefault(r[3], []).append(r)
            ends[r[3]] = r[2]
        share, last = {}, 0
        for s in sorted(slots):
            share[s], last = (ends[s] - last, ends[s]) if kind == 12 else (1, 0)
        g = reduce(gcd, share.values())
        plays = [slots[s] for s in sorted(slots) for _ in range(share[s] // g)]
    fastest = max([1.0] + [p["dice"][0] for p in prog.values() if p["dice"]])       # (a higher pitch reads more of it)
    clips = {i: _clip(d, i, seconds * fastest) for i in {r[1] for r in rows}}
    out = []
    for k, mine in enumerate(plays):
        parts = []
        for j, r in enumerate(mine):
            p, at = prog[r[0]], ((k + 0.5) * GOLDEN + j * 0.5) % 1
            (hi, lo), (loud, soft) = p["dice"] or (1.0, 1.0), p["loud"] or (1.0, 1.0)
            a, y = _track(p, clips[r[1]], lo + (hi - lo) * at, seconds)
            parts.append((a, y * (soft + (loud - soft) * at) if p["loud"] else y))
        ch, size = max(y.shape[1] for _, y in parts), max(a + len(y) for a, y in parts)
        mix = np.zeros((size, ch))
        for a, y in parts:
            mix[a:a + len(y)] += y          # (a mono one goes to both sides)
        out.append(mix.astype(np.float32))
    gain = max(1.0, max(float(np.abs(x).max(initial=0)) for x in out) * 32768 / 32767)
    return [x / gain for x in out], gain
