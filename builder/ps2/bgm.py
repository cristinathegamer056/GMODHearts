"""PS2 KH2 FM music: a song (`KH2/bgm/musicNNN.bgm`: notes) and its bank (`KH2/bgm/waveNNNN.wd`) -> the notes the sound
driver plays, with their SPU2 registers per driver tick. Renderer: bgmrender.py. Notes: docs/formats/ps2-bgm.md.

The commands, slides, LFOs, pitch and pan rules are the sound effects' (seb.py: the driver has one command table for
both, our notes 0). This file holds what its music path does differently (EXE, offsets
tagged): one tempo for all tracks, several notes at once on a track (a voice per note out of 24), region choice by key
and velocity, region volume / pan / envelope, stereo regions (two voices), note-off by key, pedal, and the loop: the
driver saves its whole state at the mark and puts it back at the jump.
Ours on purpose: the driver runs the mark again after every jump and saves anew, so its passes differ by up to one driver
tick (4 ms) here and there; we keep the first save, so every pass after the first jump is the same to the sample and a
file can repeat it.

Song file (DATA, all 119 songs of the disc): "BGM " +04 u16 song +06 u16 bank (waveNNNN) +08 u8 tracks +0A u8 reverb
depth +0C u8 song volume +0E u16 ticks a beat +10 u32 file size; from +20 per track u32 length, then that many bytes of
events (delta, command, arguments).
"""
import struct

import numpy as np

from ps2 import pitch, seb
from ps2.psvoice import _rate
from ps2.sebdump import SebError

TICK = seb.SAMPLES_PER_TICK     # 200 samples of 48 kHz: one driver tick (240 Hz)
VOICES = 24                     # a song's voices: the second core's (EXE: 24..47)
LEVEL_MAX = 0x7FFF
NEVER = 1 << 60
LEVEL = 0x3000                  # the volume the game starts every song at (EXE)


class Song:
    def __init__(self, data, where="song"):
        if len(data) < 0x20 or data[:4] != b"BGM ":
            raise SebError("%s: not a BGM file" % where)
        self.where = where
        self.id, self.wd_id, n = struct.unpack_from("<HHB", data, 4)
        self.reverb, self.volume, self.ppq, self.size = struct.unpack_from("<HHHI", data, 0xA)
        self.volume &= 0xFF
        self.tracks, o = [], 0x20
        for k in range(n):
            if o + 4 > len(data):
                raise SebError("%s: track %d starts past the end of the song" % (where, k))
            ln = struct.unpack_from("<I", data, o)[0]
            o += 4
            if o + ln > len(data):
                raise SebError("%s: track %d runs past the end of the song" % (where, k))
            self.tracks.append(seb._parse_track(data[o:o + ln], 0, where, k) if ln else [])
            o += ln


# --- envelopes as whole curves (the same steps as psvoice.Envelope, one entry per change; tested against it) ---

def _walk(level, rate, stop, limit, out):
    """append (level, samples it lasts) from `level` until stop(level) or `limit` samples -> (level, samples)"""
    wait0, change0, expo = rate
    t = 0
    while t < limit:
        wait, change = wait0, change0
        if expo and change > 0 and level > 0x6000:
            wait *= 4
        if expo and change < 0:
            change = change * level >> 15
        out.append((level, wait))
        t += wait
        level = min(max(level + change, 0), LEVEL_MAX)
        if stop(level):
            break
    return level, t


class Curves:
    """hold(adsr, n): levels of samples 0..n-1 from key-on; release(adsr2, level): from a key-off to silence."""

    def __init__(self):
        self._hold, self._rel = {}, {}

    def hold(self, adsr, n):
        c = self._hold.get(adsr)
        if c is None or len(c) < n:
            n = max(n, 48000 * 4)
            a1, a2 = adsr
            sus = min(((a1 & 15) + 1) * 0x800, LEVEL_MAX)
            st = a2 >> 6 & 3
            fall = a2 >> 14 & 1
            out = []
            lv, t = _walk(0, _rate(a1 >> 10 & 31, 7 - (a1 >> 8 & 3), bool(a1 & 0x8000)),
                          lambda v: v == LEVEL_MAX, n, out)
            if t < n and lv > sus:
                lv, u = _walk(lv, _rate(a1 >> 4 & 15, -8, True), lambda v: v <= sus, n - t, out)
                t += u
            if t < n:
                end = 0 if fall else LEVEL_MAX
                if lv != end:
                    lv, u = _walk(lv, _rate(a2 >> 8 & 31, st - 8 if fall else 7 - st, bool(a2 & 0x8000)),
                                  lambda v: v == end, n - t, out)
                    t += u
                if t < n:
                    out.append((lv, n - t))
            v = np.array(out, dtype=np.int64)
            c = self._hold[adsr] = np.repeat(v[:, 0].astype(np.int32), v[:, 1])
        return c

    def release(self, a2, level):
        key = (a2 & 0x3F, level)
        c = self._rel.get(key)
        if c is None:
            out = []
            if level:
                _walk(level, _rate(a2 & 31, -8, bool(a2 & 0x20)), lambda v: v == 0, 48000 * 20, out)
            v = np.array(out or [(0, 1)], dtype=np.int64)
            c = self._rel[key] = np.repeat(v[:, 0].astype(np.int32), v[:, 1])
        return c


class Note:
    """One voice's note. Samples are 200 x driver tick. regs = [(tick, pitch, left, right, wet)] when one changes;
    off = key-off sample or None; cut = the sample another note took the voice, or None."""
    __slots__ = ("start", "region", "adsr", "key", "vel", "track", "regs", "off", "cut")

    def __init__(self, start, region, adsr, key, vel, track):
        self.start, self.region, self.adsr = start, region, adsr
        self.key, self.vel, self.track = key, vel, track
        self.regs, self.off, self.cut = [], None, None


class _Voice:
    __slots__ = ("on", "rel", "ped", "track", "key", "vel", "prio", "region", "note", "quiet", "seen", "wet")

    def __init__(self):
        self.wet = False
        self.clear()

    def clear(self):
        self.on = self.rel = self.ped = False
        self.track, self.key, self.vel, self.prio = -1, 0xFF, 0x7F, 0
        self.region = self.note = self.seen = None
        self.quiet = NEVER              # sample its envelope reaches 0 (known once it is released)


_SCALARS = [a for a in seb._Track(0, [], False).__dict__
            if a not in ("ev", "loops", "misc", "gen", "vol", "expr", "pan", "sweep", "porta_s", "vib", "trem", "apan")]


def _copy_slots(o):
    return tuple(_copy_slots(v) if isinstance(v, seb._Slide) else v for v in (getattr(o, s) for s in o.__slots__))


def _put_slots(o, vals):
    for s, v in zip(o.__slots__, vals):
        if isinstance(v, tuple):
            _put_slots(getattr(o, s), v)
        else:
            setattr(o, s, v)


class Player(seb.Sequencer):
    """Plays a Song: .notes (Note, in key-on order), .marks / .jumps (driver ticks of the loop commands), .depth
    [(tick, reverb depth)], .ticks run. Runs until `passes` jumps were taken plus `tail` seconds, or the song's end."""

    def __init__(self, song, wd, passes=2, tail=8.0, level=LEVEL, max_seconds=1200):
        self.where, self.song, self.bank = song.where, song, wd
        self.wds = {seb.OWN_WD: wd}
        self.rng = seb.Rng()
        self.tracks = [_track(k, ev) for k, ev in enumerate(song.tracks)]
        self.all_events = song.tracks
        self.tempo, self.acc = seb.TEMPO0, 0
        self.track_loops, self.events_run, self.nseq, self.d = {}, 0, 0, 0
        self.level = level
        # EXE: the header's volume << 7, pan 0x40
        self.eevol = seb._s16(song.volume << 7)
        self.eepan = 0x40
        self.voices = [_Voice() for _ in range(VOICES)]
        self.curves = Curves()
        self.notes, self.marks, self.jumps = [], [], []
        self.depth = [(0, song.reverb)]
        self.clips = []                 # recorded clips (music118 only): [first tick, clip, last tick | None]
        self._lengths = {}
        self._saved, self._jump = None, False
        self.steals = self.dropped = 0
        stop = None
        while self.d < max_seconds * seb.DRIVER_HZ:
            self._pass()
            if stop is None and (len(self.jumps) >= passes or not any(t.alive for t in self.tracks)):
                stop = self.d + int(tail * seb.DRIVER_HZ)
            if stop is not None and self.d >= stop:
                break
        else:
            raise SebError("%s: neither an end nor %d loops within %d s" % (self.where, passes, max_seconds))
        self.ticks = self.d

    # --- one driver tick (EXE 0xf3c, music part: EXE then the voices EXE) ---
    def _pass(self):
        now = (self.d - 1) * TICK
        for v in self.voices:
            if v.rel and v.quiet <= now:
                v.clear()                                       # a released voice whose envelope is 0 is free again
        self.acc = seb._s16(self.acc - self.tempo)
        while self.acc < 0:
            self.acc = seb._s16(self.acc + seb.TEMPO_ACC)
            self.nseq += 1
            for t in self.tracks:
                if t.alive:
                    self._seq_tick(t)
        for t in self.tracks:
            if t.alive:
                for lfo in (t.vib, t.trem, t.apan):             # all playing tracks, sounding or not; no generic slots
                    if lfo.phase:
                        lfo.step(self.rng)
        if self._jump:
            self._jump = False
            self.jumps.append(self.d)
            self._restore()
        self._update()
        self.d += 1

    def _seq_tick(self, t):
        """EXE: no gate, no random timing"""
        while t.delta == 0:
            self._event(t)
            if not t.alive:
                return
            d = self._next_delta(t)
            if t.last_op == "key_on_key" and t.adjust:
                d = (d + t.adjust) or 1
                d = min(d, 9999) if d > 0 else 9999
            t.delta = d
        t.delta -= 1
        for s in (t.vol, t.expr, t.pan, t.sweep, t.porta_s, t.vib.depth, t.vib.rate, t.trem.depth, t.trem.rate,
                  t.apan.depth, t.apan.rate):
            if s.active:
                s.tick()

    # --- loop (EXE) ---
    def _op_bgm_loop_mark(self, t):
        if t.k != 1:
            return
        self.marks.append(self.d)
        if self._saved is not None:
            return
        t.i -= 1                                    # track 1 is saved standing on this command: it runs again
        self._saved = (self.tempo, self.acc, [
            ({a: getattr(x, a) for a in _SCALARS}, [list(q) for q in x.loops],
             [_copy_slots(getattr(x, a)) for a in ("vol", "expr", "pan", "sweep", "porta_s", "vib", "trem", "apan")])
            for x in self.tracks])
        t.i += 1

    def _op_bgm_loop_jump(self, t):
        if t.k == 1:
            self._jump = True

    def _restore(self):
        if self._saved is None:
            raise SebError("%s: loops without a loop mark" % self.where)
        self.tempo, self.acc, saved = self._saved
        for x, (sc, loops, slots) in zip(self.tracks, saved):
            for a, v in sc.items():
                setattr(x, a, v)
            x.loops = [list(q) for q in loops]
            for a, v in zip(("vol", "expr", "pan", "sweep", "porta_s", "vib", "trem", "apan"), slots):
                _put_slots(getattr(x, a), v)

    # --- notes (EXE) ---
    def _note_on(self, t, key, vel):
        if t.porta and t.sounding:
            t.porta_s.portamento(t.porta_time, t.porta_key - key)
        if t.wd is None:
            t.alive = False                         # a note without an instrument ends the track
            return
        if t.hold:
            raise self._err(t, "hold_on is not rendered in a song (no song on the disc uses it)")
        r = self.bank.pick(t.base_prog, key, vel)
        if r is None:
            raise self._err(t, "key %d velocity %d runs past the bank's regions" % (key, vel))
        regions = [r]
        if r.stereo and r.index + 1 < self.bank.n_regions:
            regions.append(self.bank.region(r.index + 1))
        first = self._allocate(len(regions), t.k)
        if first is None:
            self.dropped += 1
            return
        t.sounding = True
        if t.sweep.active == 1:
            t.sweep.active = 2
        else:
            t.sweep.clear()
        t.vib.restart()
        t.trem.restart()
        for j, r in enumerate(regions):
            v = self.voices[first + j]
            v.clear()
            v.on, v.track, v.key, v.vel, v.prio, v.region = True, t.k, key, vel, t.prio, r
            adsr = (t.adsr1, t.adsr2) if t.own_adsr else (r.adsr1, r.adsr2)
            v.note = Note(self.d * TICK, r, adsr, key, vel, t.k)
            self.notes.append(v.note)
        t.vel, t.key, t.porta_key = vel, key, key

    def _note_off(self, t, key):
        t.key = key
        for v in self.voices:
            if v.on and v.track == t.k and v.key == key:
                if t.pedal:
                    v.ped = True
                else:
                    self._release(v)
        t.hold = False

    def _release(self, v):
        v.rel = True
        n = v.note
        if n.off is None:
            # a key-off reaches the voice one driver tick before the registers of the same tick (proof s6, KOFF_LEAD)
            n.off = max(n.start, (self.d - 1) * TICK)
            held = n.off - n.start
            v.quiet = n.off + len(self.curves.release(n.adsr[1], int(self.curves.hold(n.adsr, held + 1)[held])))
            end = self._sample_end(n)
            if end is not None:
                v.quiet = min(v.quiet, end)

    def _sample_end(self, n):
        """the sample a one-shot's data runs out at, at its pitch so far (its release can only be shorter)"""
        r = n.region
        if r.index not in self._lengths:
            data = self.bank.sample(r)
            loops = len(data) >= 16 and data[-15] & 3 == 3
            self._lengths[r.index] = None if loops else len(data) // 16 * 28 << 12
        size = self._lengths[r.index]
        if size is None or not n.regs:
            return None
        pos = 0
        for a, b in zip(n.regs, n.regs[1:] + [None]):
            if a[1]:
                need = n.start + (a[0] * TICK - n.start) + (size - pos + a[1] - 1) // a[1]
                if b is None or need <= b[0] * TICK:
                    return need
                pos += (b[0] - a[0]) * TICK * a[1]
        return None

    def _level(self, v):
        """the voice's envelope now (EXE reads the SPU2's ENVX register)"""
        if not v.on:                    # a free voice beside it (a stereo note asks for two): its envelope has ended
            return 0
        n, now = v.note, (self.d - 1) * TICK
        if now < n.start:
            return 0
        if n.off is None:
            return int(self.curves.hold(n.adsr, now - n.start + 1)[now - n.start])
        if now >= v.quiet:
            return 0
        at = n.off - n.start
        rel = self.curves.release(n.adsr[1], int(self.curves.hold(n.adsr, at + 1)[at]))
        return int(rel[min(now - n.off, len(rel) - 1)])

    def _allocate(self, n, track):
        """EXE, the music's branch: n voices side by side, the first place that fits: free; released; of this
        track and released; of this track; nearly silent (envelope under EXE); any. Only priority 0 is taken."""
        vs = self.voices
        rules = (lambda v: not v.on,
                 lambda v: v.prio == 0 and v.rel,
                 lambda v: v.prio == 0 and v.track == track,
                 lambda v: v.prio == 0 and self._level(v) < 0x1001,
                 lambda v: v.prio == 0)
        for i, rule in enumerate(rules):
            for k in range(VOICES - n + 1):
                if all(rule(v) for v in vs[k:k + n]):
                    if i:
                        self.steals += 1
                        for v in vs[k:k + n]:
                            if v.on and v.note.cut is None:
                                v.note.cut = max(v.note.start, (self.d - 1) * TICK)
                    return k
        return None

    def _end(self, t):
        if t.ret not in (0, -1):
            t.ev, t.i = t.ret
            t.ret = 0
            return
        self._note_off(t, t.key)
        t.alive = False

    # --- the voices' registers (EXE) ---
    def _update(self):
        tr = {}
        for v in self.voices:
            if not v.on:
                continue
            t = self.tracks[v.track]
            if not t.alive:
                if v.seen is not None:
                    continue                        # the track has ended: the registers stay as they are
            k = tr.get(v.track)
            if k is None:
                other = (t.detune * 0x20000 + t.transpose * 0x1000000 + t.sweep.cur * 0x100 + t.porta_s.cur * 0x100
                         + t.vib.out * 0x10000 + t.bend + t.rand_pitch)
                a = 0x3FFF * self.level >> 14
                a = a * (t.vol.cur >> 9) >> 14
                a = a * (t.expr.cur >> 9) >> 14
                p = (t.pan.cur >> 16) * 0x80 + t.apan.out * 0x20 + t.rand_pan
                k = tr[v.track] = (other, a, t.trem.out, p, t.wet)
            if v.seen == k:
                continue
            v.seen = k
            other, a, trem, p, wet = k
            r = v.region
            if wet or r.mode in (1, 2):             # 0 dry, 1 effect only (no region uses it), 2 both; else as it was
                v.wet = True
            elif r.mode == 0:
                v.wet = False
            a = a * v.vel >> 7
            a = a * (r.volume & 0x7F) >> 7
            a = a * 0x3FFF >> 14
            a = a * (0xFF - trem) >> 8
            a = a * 0xFF >> 8
            a = a * t.rand_vol >> 14
            a = max(0, min(0x3FFF, a)) * self.eevol >> 14
            rp = r.pan & 0x7F if r.pan & 0x80 else 0x40
            p = ((((self.eepan & 0x1FF) + rp - 0xC0) * 0x80 + p) >> 7) + 0x40 & 0x1FF
            if p > 0x80:
                # stereo mode: 0x100 - p; below 0 the driver's table index wraps and the sign turns (as written)
                a, p = (a if p <= 0x100 else -a), 0x100 - p & 0xFF
            reg = (self.d, pitch.note_pitch(v.key, r.pitch_word, other) & 0xFFFF,
                   a * seb.COS[p] >> 14, a * seb.SIN[p] >> 14, v.wet)
            rs = v.note.regs
            if not rs or rs[-1][1:] != reg[1:]:
                rs.append(reg)

    # --- commands that differ on the music path ---
    def _program(self, t, wdname, p):
        t.wd = wdname
        if p >= self.bank.n_instruments:
            p = 0
        t.base_prog = t.prog = p
        t.hold = False

    def _adsr(self, t, a1=None, a2=None):
        super()._adsr(t, a1, a2)
        t.own_adsr = True                           # flag 0x10: the track's pair instead of the region's

    def _op_adsr_reset(self, t):
        super()._adsr(t, *seb.ADSR0)
        t.own_adsr = False

    def _op_sustain_pedal(self, t, v):
        t.pedal = v
        if v == 0:
            for x in self.voices:
                if x.ped and x.track == t.k:
                    x.ped = False
                    self._release(x)

    def _op_voice_priority(self, t, v):
        t.prio = v

    def _op_reverb_on(self, t):
        t.wet = True

    def _op_reverb_off(self, t):
        t.wet = False

    def _op_fade_out_ch1(self, t, v):
        self.depth.append((self.d, v))

    def _op_nothing(self, t, *a):
        pass

    # the voice update writes mix, pitch modulation and noise back every driver tick: no effect on a song
    _op_output_mix = _op_pitch_mod_on = _op_pitch_mod_off = _op_noise_on = _op_noise_off = _op_noise_clock = _op_nothing

    # recorded clips next to the notes (EXE: clip n of the IopVoice bank the game loads with the song, bgm/music118.vsb)
    def _op_iop_voice_play(self, t, clip):
        self.clips.append([self.d, clip, None])

    def _op_iop_voice_stop(self, t, clip):
        for c in self.clips:
            if c[1] == clip and c[2] is None:
                c[2] = self.d

    def _op_program_slot(self, t, slot, p):
        raise self._err(t, "program_slot is not rendered in a song (no song on the disc uses it)")


def _track(k, events):
    t = seb._Track(k, events, False)
    t.pedal, t.prio, t.wet, t.own_adsr = 0, 0, False, False
    return t


_SCALARS += ["pedal", "prio", "wet", "own_adsr"]
