"""PS2 KH2 FM music renderer: bgm.Player's notes -> 48 kHz stereo, whole notes at a time in numpy (psvoice.Voice's own
arithmetic, sample for sample: tests/test_ps2_bgm.py), the SPU2's reverb, and the cut into an intro and a loop.

  render(song, wd) -> Rendered(pcm float (n, 2), loop_start, loop_len, info); the loop's first AFTER samples follow its end

Reverb: PUBLIC psx-spx "SPU Reverb Formula" / "Reverb Buffer Resampling" / the Hall preset. The driver sets preset 5
(Hall) on the music's core (EXE) and the song's own depth byte (EXE: depth <<
8 | 0xFF of 0x8000). GUESS: the unit runs at half of 48 kHz (PUBLIC for the PS1: half of 44.1 kHz) and its output
resampler has unity gain.
"""
import numpy as np

from ps2 import bgm, psvoice
from ps2.render import HP_A, _highpass

RATE = 48000
HALL = (0x01A5, 0x0139, 0x6000, 0x5000, 0x4C00, 0xB800, 0xBC00, 0xC000, 0x6000, 0x5C00, 0x15BA, 0x11BB, 0x14C2, 0x10BD,
        0x11BC, 0x0DC1, 0x11C0, 0x0DC3, 0x0DC0, 0x09C1, 0x0BC4, 0x07C1, 0x0A00, 0x06CD, 0x09C2, 0x05C1, 0x05C0, 0x041A,
        0x0274, 0x013A, 0x8000, 0x8000)      # PUBLIC psx-spx "SPU Reverb Examples", Hall
_HALF = (-1, 0, 2, 0, -10, 0, 35, 0, -103, 0, 266, 0, -616, 0, 1332, 0, -2960, 0, 10246)
FIR = np.array(_HALF + (16384,) + _HALF[::-1], dtype=np.float64) / 32768
GAUSS = np.array(psvoice.GAUSS, dtype=np.int32)


class Samples:
    """decoded regions: the samples once through, and the loop that follows as long as it is needed"""

    def __init__(self, wd):
        self.wd, self._c = wd, {}

    def get(self, region, n):
        """at least n samples with three zeros before them; `size` = where a one-shot stops (else None)"""
        key = (region.sample_offset, region.loop_offset)
        c = self._c.get(key)
        if c is None:
            c = self._c[key] = self._decode(region)
        pcm, loop, size = c
        if loop is not None and len(pcm) < n + 3:
            m = (n + 3 - len(pcm)) // len(loop) + 1
            pcm = np.concatenate([pcm, np.tile(loop, m + max(0, len(pcm) // len(loop) // 2))])
            self._c[key] = (pcm, loop, size)
        return pcm, size

    def _decode(self, region):
        data = self.wd.sample(region)
        count = len(data) // 16
        if not count:
            raise ValueError("region %d has no sample data" % region.index)
        repeat = min(region.loop_offset // 16, count - 1)
        out, a, b, n, seen, starts = [0, 0, 0], 0, 0, 0, {}, []
        while True:
            block = data[n * 16:n * 16 + 16]
            flags = block[1]
            if flags & 4:
                repeat = n
            starts.append(len(out))
            s, a, b = psvoice.decode_block(block, a, b)
            out += s
            n += 1
            if flags & 1 or n >= count:
                if flags & 3 != 3:
                    return np.array(out, dtype=np.int32), None, len(out) - 3
                n = repeat
                # the decoder goes on from its last two samples: the loop has settled when they come back
                state = (n, a, b)
                if state in seen or len(seen) > 64:
                    at = seen.get(state, list(seen.values())[-1])
                    return np.array(out, dtype=np.int32), np.array(out[at:], dtype=np.int32), None
                seen[state] = len(out)


def _note(n, end, samples, curves):
    """(first sample, voice output before its volumes, per-tick registers) of one note up to song sample `end`"""
    stop = min(end, n.cut if n.cut is not None else end)
    if n.off is not None:
        held = n.off - n.start
        level = int(curves.hold(n.adsr, held + 1)[held])
        rel = curves.release(n.adsr[1], level)
        stop = min(stop, n.off + len(rel))
    if stop <= n.start or not n.regs:
        return None
    m = stop - n.start
    at = np.array([r[0] * bgm.TICK - n.start for r in n.regs] + [m], dtype=np.int64)
    at = np.clip(at, 0, m)
    at[0] = 0
    ln = np.diff(at)
    step = np.minimum(np.array([r[1] for r in n.regs], dtype=np.int64), psvoice._STEP_MAX)
    pos = np.empty(m + 1, dtype=np.int64)
    pos[0] = 0
    np.cumsum(np.repeat(step, ln), out=pos[1:])
    total = int(pos[-1])
    pcm, size = samples.get(n.region, (total >> 12) + 1)
    if size is not None and total >> 12 >= size:
        m = int(np.searchsorted(pos, size << 12))           # a one-shot that has run out
        if m <= 0:
            return None
    pos = pos[:m]
    i = pos >> 12
    f = pos >> 4 & 255
    out = (GAUSS[255 - f] * pcm[i] >> 15) + (GAUSS[511 - f] * pcm[i + 1] >> 15)
    out += (GAUSS[256 + f] * pcm[i + 2] >> 15) + (GAUSS[f] * pcm[i + 3] >> 15)
    if n.off is None:
        out *= curves.hold(n.adsr, m)[:m]
    else:
        h = min(held, m)
        out[:h] *= curves.hold(n.adsr, h + 1)[:h]
        out[h:] *= rel[:m - h]
    out >>= 15
    return out, np.minimum(at, m)


def voices(player, wd, end):
    """(dry, wet) int32 sums (end, 2) of every note"""
    samples = Samples(wd)
    dry = np.zeros((end, 2), dtype=np.int32)
    wet = np.zeros((end, 2), dtype=np.int32)
    for n in player.notes:
        if n.start >= end:
            continue
        r = _note(n, end, samples, player.curves)
        if r is None:
            continue
        out, at = r
        for k, (_, _, left, right, is_wet) in enumerate(n.regs):
            a, b = int(at[k]), int(at[k + 1])
            if a >= b:
                continue
            x = out[a:b]
            s = slice(n.start + a, n.start + b)
            y = np.stack((x * left >> 14, x * right >> 14), axis=1)
            dry[s] += y
            if is_wet:
                wet[s] += y
    return dry, wet


# --- reverb ---

def _s(v):
    return (v - 0x10000 if v & 0x8000 else v) / 32768


def _onepole(x, g, prev):
    """y[n] = g x[n] + (1 - g) y[n - 1]"""
    k = 1 - g
    taps = 64 if abs(k) < 0.6 else 512
    y = np.convolve(x * g, k ** np.arange(taps))[:len(x)]
    return y + prev * k ** np.arange(1, len(x) + 1)


def reverb_unit(x, preset=HALL):
    """the reverb at its own rate: x (n, 2) -> (n, 2), both in int16 units. Every read of the work area is a delay
    of the signal last written there, so it runs in blocks no longer than the shortest delay."""
    r = preset
    writes = {"sl": r[10], "sr": r[11], "dl": r[18], "dr": r[19], "al": r[26], "ar": r[27], "bl": r[28], "br": r[29]}
    order = sorted(writes.items(), key=lambda kv: kv[1])

    def tap(addr):
        for name, w in order:
            if w >= addr:
                return name, (w - addr) * 4
        raise ValueError("a reverb address above every write")
    iir, wall, v1, v2 = _s(r[2]), _s(r[7]), _s(r[8]), _s(r[9])
    comb = [_s(v) for v in r[3:7]]
    side = [dict(c=[tap(r[k + j]) for k in (12, 14, 20, 22)], same=tap(r[16 + j]), diff=tap(r[24 + 1 - j]),
                 a=tap(r[26 + j] - r[0]), b=tap(r[28 + j] - r[1])) for j in (0, 1)]
    lags = [t[1] for s in side for t in s["c"] + [s["same"], s["diff"], s["a"], s["b"]]]
    blk, pad, n = min(lags), max(lags), len(x)
    if blk < 1:
        raise ValueError("a reverb delay of 0")
    sig = {k: np.zeros(pad + n) for k in writes}
    out = np.zeros((n, 2))
    gain = (_s(r[30]), _s(r[31]))
    prev = {}

    def rd(t, p, m):
        return sig[t[0]][p - t[1]:p - t[1] + m]
    for s0 in range(0, n, blk):
        m, p = min(blk, n - s0), pad + s0
        for j, (same, diff, a, b) in enumerate((("sl", "dl", "al", "bl"), ("sr", "dr", "ar", "br"))):
            s = side[j]
            inp = x[s0:s0 + m, j] * gain[j]
            for name, t in ((same, s["same"]), (diff, s["diff"])):
                y = _onepole(inp + rd(t, p, m) * wall, iir, prev.get(name, 0.0))
                prev[name] = y[-1]
                sig[name][p:p + m] = np.clip(y, -32768, 32767)
        for j, (a, b) in enumerate((("al", "bl"), ("ar", "br"))):
            s = side[j]
            y = sum(g * rd(t, p, m) for g, t in zip(comb, s["c"]))
            d = rd(s["a"], p, m)
            y = y - v1 * d
            sig[a][p:p + m] = y
            y = y * v1 + d
            d = rd(s["b"], p, m)
            y = y - v2 * d
            sig[b][p:p + m] = y
            out[s0:s0 + m, j] = y * v2 + d
    return out


def reverb(wet, preset=HALL):
    """48 kHz in, 48 kHz out: 39-tap low-pass, every second sample, the unit, zeros between, the same low-pass (x 2)"""
    n = len(wet)
    x = np.stack([np.convolve(wet[:, c], FIR)[:n:2] for c in (0, 1)], axis=1)
    y = np.zeros((n, 2))
    y[::2] = reverb_unit(np.clip(x, -32768, 32767), preset)[:len(y[::2])]
    return np.stack([np.convolve(y[:, c], FIR * 2)[:n] for c in (0, 1)], axis=1)


# --- a song ---

class Rendered:
    def __init__(self, pcm, loop_start, loop_len, info):
        self.pcm, self.loop_start, self.loop_len, self.info = pcm, loop_start, loop_len, info


def _depth(player, n):
    """the reverb's output level per sample: a new depth is reached over 240 driver ticks (EXE, 0x6ac); the
    first is there from the start (GUESS: the game set it up before the song)"""
    def reg(v):
        v = v >> 8 if v > 0x7F else v
        return (v << 8 | 0xFF) / 32768 if v else 0.0
    g = np.full(n, reg(player.depth[0][1]))
    for tick, v in player.depth[1:]:
        at = tick * bgm.TICK
        if at < n:
            ramp = np.linspace(g[at], reg(v), 240 * bgm.TICK)[:n - at]
            g[at:at + len(ramp)] = ramp
            g[at + len(ramp):] = reg(v)
    return g


SETTLE = 12.0        # s after the loop mark within which the cut must lie
STEP, WINDOW = RATE // 40, RATE // 10        # the places tried, and how much of the sound is compared at each
FADE = RATE // 50    # 20 ms: from the first pass into the repeating one
AFTER = 4096        # samples kept past the loop's end (an encoder looks ahead)
CLEAN = -60.0        # dB below the music: good enough to stop looking


def _diff(x, y, ref):
    return 20 * float(np.log10(max(float(np.sqrt(np.mean((x - y) ** 2))) / ref, 1e-6)))


def cut(pcm, mark, again, length):
    """Where to leave the first pass (its loop mark at `mark`) for the second (`again`), which repeats after `length`.
    -> (sample in the first pass, sample in the second, dB of the difference there, dB of it one pass later). What rang
    before the loop must have died away (the second number), and the two passes should sound alike at the cut (the
    first): they may differ by a driver tick."""
    ref = float(np.sqrt(np.mean(pcm[again:again + length] ** 2))) or 1.0
    best = None
    for b in range(again + FADE, again + int(SETTLE * RATE), STEP):
        if b + length + WINDOW > len(pcm) or b - again + WINDOW > length:
            break
        later = _diff(pcm[b - FADE:b + WINDOW], pcm[b + length - FADE:b + length + WINDOW], ref)
        if best and later > best[0]:
            continue
        for lag in (0, -bgm.TICK, bgm.TICK):
            a = b - again + mark + lag
            if a < FADE:
                continue
            here = _diff(pcm[a - FADE:a + FADE], pcm[b - FADE:b + FADE], ref)
            score = max(here, later, CLEAN)
            if best is None or score < best[0] - 0.5:
                best = (score, a, b, here, later)
        if best and best[0] <= CLEAN:
            break
    if best is None:
        raise ValueError("the render is too short to cut a loop")
    return best[1:]


CLIP_LEVEL = 0x3FFF     # a clip's volume, in the middle (the game's other recorded voices: ADR 0005 s6; GUESS for a song's clips)


def clips(player, bank, end):
    """the recorded clips a song plays (player.clips) -> (end, 2); one at its own rate, dry (GUESS: no reverb), 2 ms fade where it is stopped"""
    out, done = np.zeros((end, 2)), {}
    for a, n, b in player.clips:
        if n not in done:
            d, rate = bank.clip(n), bank.rate(n)
            if d is None:
                raise ValueError("clip %d is empty" % n)
            pcm, x, y = [0, 0, 0], 0, 0
            for k in range(48, len(d) - 15, 16):        # after the VAG header
                if d[k + 1] == 7:                       # the end mark: no sound in it
                    break
                s, x, y = psvoice.decode_block(d[k:k + 16], x, y)
                pcm += s
            pcm = np.array(pcm, dtype=np.int64)
            step = round(rate * 4096 / RATE)
            pos = np.arange(max(0, (len(pcm) - 3 << 12) // step), dtype=np.int64) * step
            i, f = pos >> 12, pos >> 4 & 255
            done[n] = ((GAUSS[255 - f] * pcm[i] >> 15) + (GAUSS[511 - f] * pcm[i + 1] >> 15) + (GAUSS[256 + f] * pcm[i + 2] >> 15)
                       + (GAUSS[f] * pcm[i + 3] >> 15)) * (CLIP_LEVEL / 32768)
        s0 = a * bgm.TICK
        s1 = min(end, s0 + len(done[n]), b * bgm.TICK if b is not None else end)
        if s1 <= s0:
            continue
        x = done[n][:s1 - s0].copy()
        k = min(96, len(x))
        x[-k:] *= np.arange(k, 0, -1) / k
        out[s0:s1] += x[:, None]
    return out


def render(song, wd, with_reverb=True, clip_bank=None):
    p = bgm.Player(song, wd, passes=2, tail=SETTLE + 1)
    if len(p.jumps) < 2:
        raise ValueError("%s: the song does not loop" % song.where)
    end = p.ticks * bgm.TICK
    dry, wet = voices(p, wd, end)
    acc = dry.astype(np.float64)
    if with_reverb:
        acc += reverb(wet) * _depth(p, end)[:, None]
    if p.clips:
        if clip_bank is None:
            raise ValueError("%s: the song needs its recorded clips" % song.where)
        acc += clips(p, clip_bank, end)
    pcm = _highpass(acc, HP_A)
    mark, again, length = (v * bgm.TICK for v in (p.marks[0], p.marks[1], p.jumps[1] - p.jumps[0]))
    a, b, here, later = cut(pcm, mark, again, length)
    w = (np.arange(1, FADE + 1) / FADE)[:, None]
    out = np.concatenate([pcm[:a], pcm[b:b + length]])
    out[a - FADE:a] = out[a - FADE:a] * (1 - w) + pcm[b - FADE:b] * w
    out[-FADE:] = out[-FADE:] * (1 - w) + pcm[b - FADE:b] * w       # nothing changes when the passes are the same
    out = np.concatenate([out, out[a:a + AFTER]])
    return Rendered(out, a, length, dict(notes=len(p.notes), steals=p.steals, dropped=p.dropped, mark=mark,
                                         join_db=round(here, 1), seam_db=round(later, 1),
                                         peak=round(float(np.abs(out).max()))))
