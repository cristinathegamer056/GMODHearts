"""PS2 KH2 FM SEB sound-effect bank (`se/seNNN.seb`, or BAR entry type 31 of an `obj/*.a.fm`): header part.

Layout: our notes (DATA, measured on the user's disc SLPM-66675). The sequence bytes of a sound are
returned raw; their opcodes are in our notes (`sebdump.py`).
  +0x00 char[8] "SeBlock\\0"   +0x08 u16 bank   +0x0A u16 count   +0x0C u32 size (= the file / entry length)
  +0x10 u32 offset[count], relative to 0x10 + 4*count; 0xFFFFFFFF = empty slot
  sound: u8 track count (EXE; 0 = nothing plays), u16 WD bank id (DATA), then the rest of the
  header and the tracks (our notes section 1).
Plan Task 10 (below SebBank): SEB_OPS (= sebdump.OPS, one table), parse() and the Sequencer that turns a sound's tracks
into timed SPU2 voice commands for the renderer (ps2-seb.md section 9), Rng (the driver's generator), loops().
"""
import struct

MAGIC = b"SeBlock\0"
EMPTY = 0xFFFFFFFF


def bar_entry(data, bar_type):
    """The first entry of a BAR file (`.a.fm` / `.a.us`) with that type (31 SEB, 32 WD, 34 voice bank), or None."""
    if len(data) < 16 or data[:4] != b"BAR\x01":
        raise ValueError("not a BAR file")
    n = struct.unpack_from("<I", data, 4)[0]
    if 16 + 16 * n > len(data):
        raise ValueError("BAR table past end")
    for i in range(n):
        t, _, _, off, sz = struct.unpack_from("<HH4sII", data, 16 + 16 * i)
        if t == bar_type:
            if off + sz > len(data):
                raise ValueError("BAR entry %d past end" % i)
            return data[off:off + sz]
    return None


class SebBank:
    def __init__(self, data):
        if len(data) < 16 or data[:8] != MAGIC:
            raise ValueError("not a SeBlock")
        self.bank, self.count, self.size = struct.unpack_from("<HHI", data, 8)
        self.base = 16 + 4 * self.count
        if self.base > len(data):
            raise ValueError("SeBlock offset table past end")
        end = min(self.size, len(data)) if self.size >= self.base else len(data)
        self.d = data[:end]
        self.offs = struct.unpack_from("<%dI" % self.count, data, 16)
        starts = sorted({o for o in self.offs if o != EMPTY})
        self._end = {}
        for k, o in enumerate(starts):
            if self.base + o + 3 > len(self.d):
                raise ValueError("SeBlock sound offset 0x%x past end" % o)
            self._end[o] = starts[k + 1] if k + 1 < len(starts) else len(self.d) - self.base

    def has(self, i):
        return 0 <= i < self.count and self.offs[i] != EMPTY

    def present(self):
        return [o != EMPTY for o in self.offs]

    def raw(self, i):
        """The sound's bytes (header + sequence), up to the next sound's start, or None for an empty slot."""
        if not self.has(i):
            return None
        o = self.offs[i]
        return self.d[self.base + o:self.base + self._end[o]]

    def sound_wd(self, i):
        """The WD bank id the sound names (u16 at sound +1), or None for an empty slot."""
        r = self.raw(i)
        return struct.unpack_from("<H", r, 1)[0] if r else None

    def wd_ids(self):
        return {self.sound_wd(i) for i in range(self.count) if self.has(i)}

    @property
    def wd_id(self):
        """The one WD every present sound names, or None (the SEB header itself names no WD; DATA)."""
        ids = self.wd_ids()
        return ids.pop() if len(ids) == 1 else None


# =====================================================================================================================
# Plan Task 10: the SEB sequencer. Rules: our notes (sections 1-7 and s9 "Sequencer output"); every
# step below is the IOP sound driver's SE path (EXE, offsets tagged) unless marked GUESS.
# =====================================================================================================================
import bisect  # noqa: E402
import math  # noqa: E402

from ps2 import pitch, psvoice  # noqa: E402
from ps2.sebdump import LOOP_STACK, OPS as SEB_OPS, SebError, header, op_byte, varlen  # noqa: E402,F401

DRIVER_HZ = 240              # driver thread tick (EXE, ps2-seb.md s2)
OUT_HZ = 48000               # SPU2 output rate
SAMPLES_PER_TICK = OUT_HZ // DRIVER_HZ   # 200
TEMPO0, TEMPO_ACC = 120, 300  # tempo at key-on (0x23c8) and the accumulator wrap (0xb5fc)
MAX_EVENTS = 100000          # GUESS: a sound that runs this many events without an end or a jump has none
MAX_TICKS = DRIVER_HZ * 600  # GUESS: 10 minutes of driver ticks without the sound ending = no end (e.g. tempo 0)
LOOP_CAP_S = 30              # GUESS (project decision): longest loop window before falling back to one period
SLOT_WD = {2: "se/wave0000.wd", 3: "se/wave0001.wd"}   # driver slots 2/3 (EXE, s5)
OWN_WD = "own"               # `program`: the WD loaded with this SEB (same-name waveNNNN.wd or the .a.fm type 32)
ADSR0 = (0x00FF, 0x5FC8)     # track ADSR at key-on / after a program change / adsr_reset (0x2198, 0x9304, 0x98fc)
TERMINAL = ("end", "jump", "goto_track")   # a track's bytes stop here (0x7638, 0x91c8, 0xa9f0)
# pan tables (EXE COS / EXE SIN, ps2-seb.md s4: the formula reproduces all 512 entries)
COS = tuple(math.floor(16383 * math.cos(k * math.pi / 256)) for k in range(256))
SIN = tuple(math.floor(16383 * math.sin(k * math.pi / 256)) for k in range(256))


def _s8(v):
    v &= 0xFF
    return v - 0x100 if v & 0x80 else v


def _s16(v):
    v &= 0xFFFF
    return v - 0x10000 if v & 0x8000 else v


def _s32(v):
    v &= 0xFFFFFFFF
    return v - 0x100000000 if v & 0x80000000 else v


def _cdiv(a, b):
    """C integer division (truncates toward zero)"""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q


def _cmod(a, b):
    """C signed remainder (sign of the dividend)"""
    return a - _cdiv(a, b) * b


class Rng:
    """The driver's one random generator (EXE, ps2-seb.md s7): x ^= x << 17; x ^= x >> 15
    (arithmetic), 32-bit; rand(n) = x % (n + 1), C signed remainder (can be negative). Seed 0x12345678 (EXE).
    Controller project decision (Task 11, replaces Task 8 -> 10's one generator per session): the renderer gives every sound a
    FRESH generator (in-game state unknowable; deterministic and parallel-safe; ps2-seb.md s7). Sequencer documents
    the order of draws inside a sound."""

    def __init__(self, seed=0x12345678):
        self.x = seed & 0xFFFFFFFF
        self.draws = 0                  # rand() calls so far (the renderer's "does this sound vary" test)

    def rand(self, n):
        self.draws += 1
        x = self.x
        x ^= (x << 17) & 0xFFFFFFFF
        x ^= (_s32(x) >> 15) & 0xFFFFFFFF
        self.x = x
        n = _s32(n + 1)
        if n == 0:
            raise SebError("random range -1 (the driver traps on a division by zero)")
        return _cmod(_s32(x), n)


class Tracks(list):
    """parse() result: one event list per track (an empty list = a dropped track, length 0); .header = the sound
    header (sebdump.header: tracks, wd, priority, flags, lengths, linked)."""
    header = None


def _parse_track(raw, start, where, k):
    """Events from `start` to the first end / jump / goto_track, reading on past the track's length into the next
    track's bytes as the driver does (ps2-seb.md s1, project decision: 15 sounds need it). return_check is not
    terminal (inside a call_track it falls through); if the bytes after one do not decode, the list stops after it
    with a marker the sequencer fails on if it ever runs past."""
    ev, pos, tick, rc_at = [], start, 0, None
    while True:
        try:
            if pos >= len(raw):
                raise SebError("track %d runs past the end of the sound" % k)
            d, pos = varlen(raw, pos)
            tick += d
            if pos >= len(raw):
                raise SebError("track %d runs past the end of the sound" % k)
            at, b = pos, raw[pos]
            pos += 1
            if b not in SEB_OPS:
                raise SebError("unknown opcode 0x%02x at 0x%x" % (b, at))
            name, spec = SEB_OPS[b]
            args = []
            for s in spec:
                if s == "b":
                    if pos >= len(raw):
                        raise SebError("track %d runs past the end of the sound" % k)
                    args.append(raw[pos])
                    pos += 1
                else:
                    v, pos = varlen(raw, pos)
                    args.append(v)
        except SebError as e:
            if rc_at is not None:
                del ev[rc_at + 1:]
                ev.append((ev[-1][0], "_past_return_check", ()))
                return ev
            raise SebError("%s: %s" % (where, e))
        ev.append((tick, name, tuple(args)))
        if name == "return_check":
            rc_at = len(ev) - 1
        if name in TERMINAL:
            return ev


def parse(raw, where):
    """Sound bytes (SebBank.raw) -> Tracks: one list of Event = (tick, name, args) per track; tick = the sum of the
    deltas so far (the nominal sequencer tick on a straight read), args = the raw argument values (bytes unsigned).
    An unknown opcode raises SebError("<where>: unknown opcode 0xNN at 0xOFFS"), OFFS = offset in the sound."""
    try:
        h = header(raw)
    except SebError as e:
        raise SebError("%s: %s" % (where, e))
    out = Tracks()
    out.header = h
    pos = h["body"]
    for k, ln in enumerate(h["lengths"]):
        if ln and pos >= len(raw):
            raise SebError("%s: track %d starts past the end of the sound" % (where, k))
        out.append(_parse_track(raw, pos, where, k) if ln else [])     # length 0 drops the track (0x367c)
        pos += ln
    return out


class _Slide:
    """One slide record (ps2-seb.md s2a): active, count (s16), cur, target, step (s32)."""
    __slots__ = ("active", "count", "cur", "target", "step")

    def __init__(self):
        self.active = self.count = self.cur = self.target = self.step = 0

    def clear(self):
        self.active = self.count = self.cur = self.target = self.step = 0

    def absolute(self, t, v, shift):
        """EXE"""
        if shift == 0:
            v = v << 17 if v < 0x80 else (v - 0x80) * 0x180000
        goal = _s32(v << shift)
        if t == 0:
            self.active = self.count = self.target = self.step = 0
            self.cur = goal
            return
        self.count = _s16(t)
        self.target = goal
        self.active = 1
        self.step = _cdiv(_s32(goal - self.cur), t)

    def relative(self, t, s):
        """EXE (pitch_sweep)"""
        if t == 0 or s == 0:
            self.clear()
            return
        self.target = _s32(self.target + s * 0x10000)
        self.count = _s16(t)
        self.active = 1
        self.step = _cdiv(_s32(self.target - self.cur), t)

    def portamento(self, t, d):
        """EXE"""
        if t == 0:
            self.clear()
            return
        self.active, self.count, self.target = 1, _s16(t), 0
        self.cur = _s32(d << 16)
        self.step = -_cdiv(self.cur, t)

    def tick(self):
        """EXE"""
        if self.active:
            self.count = _s16(self.count - 1)
            self.cur = _s32(self.cur + self.step)
            if self.count == 0:
                self.active = 0
                self.cur = self.target


class _Lfo:
    """One LFO (vibrato / tremolo / autopan / generic slot), ps2-seb.md s6: set 0x2038, restart 0x2170, step 0x8b50."""
    __slots__ = ("phase", "p", "out", "amp", "depth", "rate", "wave", "delay", "fade", "target")

    def __init__(self):
        self.depth, self.rate = _Slide(), _Slide()
        self.set(False, 0, 0, 0, 0, 1, 0)

    def set(self, on, depth=-1, rate=-1, wave=-1, delay=-1, fade=-1, target=-1):
        """0x2038; -1 = keep. on=False is the `_off` form (and the track default)."""
        if rate == 0:
            rate = 0x100
        self.p = self.out = self.amp = 0
        if not on:
            self.phase = 0
            self.depth.absolute(0, depth, 0)
            self.rate.absolute(0, rate, 16)
            self.wave, self.delay = 0, 0
            self.fade = fade if fade else 0x100
            self.target = 0
            return
        self.phase = 1
        if depth != -1:
            self.depth.absolute(0, depth, 0)
        if rate != -1:
            self.rate.absolute(0, rate, 16)
        if wave != -1:
            self.wave = wave
        if delay != -1:
            self.delay = delay << 2
        if fade != -1:
            self.fade = fade << 2
        if target != -1:
            self.target = target

    def restart(self):
        """0x2170 (real key-on)"""
        self.phase = 1 if self.delay else 2
        self.p = self.out = self.amp = 0

    def step(self, rng):
        """EXE, once per driver tick while the track's voice is sounding"""
        if self.phase == 0:
            return
        d32 = self.depth.cur
        if d32 == 0:
            return
        if self.phase == 1:
            if self.p < self.delay:
                self.p += 1
                return
            self.p = 0
            if self.wave & 8:
                w = self.wave & 7
                self.phase = 4 if w == 1 else 3 if w in (0, 3) else 2
            else:
                self.phase = 2
            return
        if self.fade == 0:
            self.amp = d32
        else:
            self.amp = _s32(self.amp + _cdiv(d32, self.fade))
            if d32 <= self.amp:
                self.amp = d32
        a = _s16(self.amp >> 16)
        r = _s16(self.rate.cur >> 16)
        w = self.wave & 7
        ph, p = self.phase, self.p
        if w == 0:
            i = min(max(_cdiv(p, 0x10000), 0), 255)
            if ph == 2:
                self.out = _cdiv(SIN[i] * a, 0x3FFF)
            elif ph == 3:
                self.out = -_cdiv(SIN[i] * a, 0x3FFF)
            p = _s32(p + _cdiv(0x800000, r))
            self.p = p
            if p > 0x1000000:
                self.p = p - 0x1000000
                self.phase = ph + 1 if ph + 1 < 4 else 2
        elif w == 1:
            if ph == 3:
                self.out = _cdiv(a * (r - p), r)
            elif ph == 2:
                self.out = _cdiv(a * p, r)
            elif ph == 4:
                self.out = -_cdiv(a * p, r)
            elif ph == 5:
                self.out = -_cdiv(a * (r - p), r)
            self.p = p + 1
            if p + 1 >= r:
                self.p = 0
                self.phase = ph + 1 if ph + 1 < 6 else 2
        elif w == 2:
            if self.wave & 8:
                self.out = a - _cdiv(a * p, 2 * r)
            else:
                self.out = _cdiv(a * p, 2 * r) - a
            self.p = p + 1
            if 4 * r < p + 1:
                self.p = 0
        elif w == 3:
            if ph == 2:
                self.out = a
            elif ph == 3:
                self.out = -a
            self.p = p + 1
            if p + 1 >= 2 * r:
                self.p = 0
                self.phase = ph + 1 if ph + 1 < 4 else 2
        elif w == 4:
            if p == 0:
                self.out = 0 if a == 0 else rng.rand(2 * a) - a
            self.p = p + 1
            if r <= p + 1:
                self.p = 0
        # waves 5-7: no case in the driver, out keeps its value (GUESS: unused; DATA: none)


class _Track:
    def __init__(self, k, events, linked):
        self.k, self.ev, self.linked = k, events, linked
        self.alive = bool(events)
        self.i = 0                      # next event
        self.ret = 0                    # call_track return: 0 none, -1 after goto_track, else (events, index)
        self.loops = []                 # loop stack: [index after loop_start, pass count, sample it was pushed at]
        self.delta = events[0][0] if events else 0     # the first delta is read at key-on (0x367c)
        self.last_op = None
        self.wd = None                  # WD name once a program is set (+0x1c), None = no program
        self.base_prog = self.prog = 0
        self.region_word = 0            # pitch word of the program's first region (+0x64)
        self.key, self.porta_key, self.vel = 0xFF, 0xFE, 0x7F
        self.sounding = False           # +0x20 bit 0x1000: keyed on (cleared only by hold_on and the track's end)
        self.hold = self.tie = self.porta = False
        self.porta_time = 0
        self.gate = 1
        self.adjust = 0                 # note_delay_adjust (+0x34)
        self.adsr1, self.adsr2 = ADSR0
        self.detune = self.transpose = 0
        self.bend = self.bend_raw = 0
        self.bend_range = 2
        self.vol, self.expr, self.pan = _Slide(), _Slide(), _Slide()
        self.vol.absolute(0, 0x7F, 16)
        self.expr.absolute(0, 0x7F, 16)
        self.pan.absolute(0, 0x40, 16)
        self.sweep, self.porta_s = _Slide(), _Slide()
        self.vib, self.trem, self.apan = _Lfo(), _Lfo(), _Lfo()
        self.gen = [_Lfo(), _Lfo(), _Lfo()]
        self.r_pitch = self.r_vol = self.r_pan = self.r_time = self.r_attack = self.r_prog = 0
        self.rand_pitch = self.rand_pan = self.rand_attack = 0
        self.rand_vol = 0x3FFF
        self.surround = False
        # what the voice gets this driver tick (Sequencer._flush)
        self.koff = self.kon = self.prog_dirty = self.adsr_dirty = self.died = False
        self.keyed = False              # keyed on and not yet keyed off (for last_off_sample only)
        self.misc = []
        self.last_pitch = self.last_vol = None


class Sequencer:
    """Runs one SE sound through the driver's sequencer and returns timed voice commands for the renderer (Task 11).

    Sequencer(tracks, where="sound", wds=None, rng=None, eevol=0x3FFF, eepan=0x40, output_mode=1)
      tracks: parse() result. wds: {"own" | "se/wave0000.wd" | "se/wave0001.wd": wd.Wd} or None (then programs are
      not checked against a WD and the region pitch word is 0: enough for .loops and timing). rng: the Rng to draw
      from; None = a fresh Rng() (the renderer passes a fresh one per sound, project decision). eevol / eepan / output_mode: ps2-seb.md s4 (GUESS until Task 13).
    .commands() -> [Cmd]; Cmd = (sample, kind, track, args), sample = 48 kHz samples from the sound's key-on (200 per
      240 Hz driver tick), in the order the driver issues them. Kinds and args:
        "program" (wd, prog)      program applied: the voice's start/loop address = wds[wd].first(prog)
        "adsr"    (adsr1, adsr2)  the track's ADSR written to its voice (random attack folded in)
        "off"     None            key off (release)
        "on"      {"wd", "prog", "key", "pitch", "vol": (l, r), "adsr": (a1, a2)}  key on: a new note from the
                                  program's first region with these registers
        "pitch"   reg             SPU2 pitch register (0x1000 = 48 kHz) when it changes (slides, LFOs, legato)
        "vol"     (l, r)          SPU2 voice volume registers (fixed mode, 15-bit) when they change
        "mix"     (l, r)          per side 0 dry, 1 effect only, 2 both (output_mix / reverb_on / reverb_off)
        "pmod"    (on, source)    SPU2 pitch modulation (PMON) by the previous voice: source = track - 1 when this
                                  track is allocated with it (bit 15 of its length), else None (GUESS: unknown voice)
        "noise" on / "noise_clock" n   SPU2 noise (0 uses on the disc)
        "stop"    None            the track ended
      Slides and LFOs are not handed over as parameters: the sequencer steps them as the driver does (slides per
      sequencer tick, LFOs per driver tick) and emits the resulting "pitch" / "vol" registers per driver tick.
    .loops / .loop_start_sample / .loop_end_sample / .loop_exact / .loop_why / .track_loops: a `jump` is an endless
      loop (counted loop_end loops are not). A track that jumps goes on looping. The loop window [loop_start_sample,
      loop_end_sample) is seamless for a looping wav (project decision, fix round 1; rule in _loop_window): it
      starts once every one-shot track's release is done and every looping track is inside its loop body, and lasts
      the LCM of the looping tracks' periods (cap LOOP_CAP_S). commands() then stop at loop_end_sample (render
      [0, loop_end_sample), loop [loop_start_sample, loop_end_sample)). loop_exact = False (loop_why says why) when
      the cap was hit or the commands do not repeat. track_loops = {track: (sample of its outermost loop_start,
      sample of its first jump)}. loop_sample = loop_end_sample (older name).
      .end_sample: when the last track stopped (= loop_end_sample for a loop). .last_off_sample: the last
      "off" that released a keyed voice (the driver also sends KOFF to a voice already released, e.g. at `end`;
      those repeats are emitted but do not count here; on a loop only releases before loop_end_sample); None if no
      voice was keyed. .continuation(n): the driver's own commands in [loop_end_sample, loop_end_sample + n) (the
      renderer's seam check, Task 11).
      Errors: "no end" (MAX_EVENTS / MAX_TICKS without an end or a jump), "loops, but no loop window within ..."
      (the loop window search reached MAX_TICKS), "zero-time loop" (a jump back with no delta in its body).

    Random draws (self.rng), in the driver's order: per driver tick, each sequencer tick runs the tracks in
    order and each track its events in order; a note-on draws pitch, volume, pan, attack, then program (each only
    while that random kind is on); the delta read after an event draws timing (kind 3, non-zero deltas). After the
    sequencer ticks of the driver tick, each sounding track in order steps vibrato, tremolo, autopan, generic slots
    0-2 (wave 4 draws)."""

    def __init__(self, tracks, where="sound", wds=None, rng=None, eevol=0x3FFF, eepan=0x40, output_mode=1):
        self.where, self.wds = where, wds
        self.rng = rng if rng is not None else Rng()
        self.eevol, self.eepan, self.mode = eevol, eepan, output_mode
        h = getattr(tracks, "header", None)
        linked = h["linked"] if h else [False] * len(tracks)
        self.tracks = [_Track(k, ev, linked[k]) for k, ev in enumerate(tracks)]
        self.all_events = list(tracks)
        self.tempo, self.acc = TEMPO0, 0
        self.loops, self.loop_sample, self.loop_start_sample = False, None, None
        self.track_loops = {}
        self._loop_ticks = {}
        self.loop_end_sample, self.loop_exact, self.loop_why = None, None, None
        self.nseq = 0
        self.cmds = []
        self.events_run = 0
        self.d = 0
        self._releases = []
        self._tail = []
        self._run()
        rel = [r for r in self._releases if self.loop_end_sample is None or r < self.loop_end_sample]
        self.last_off_sample = rel[-1] if rel else None

    def commands(self):
        return list(self.cmds)

    def _err(self, t, msg):
        return SebError("%s: track %d: %s" % (self.where, t.k, msg))

    # --- the driver loop (EXE) ---
    def _tick(self):
        """one driver tick: the sequencer ticks the accumulator allows, then every track's flush"""
        if self.d >= MAX_TICKS:
            if self.track_loops:            # Task 11: a sound that loops is not "no end"
                raise SebError("%s: loops, but no loop window within %d driver ticks (MAX_TICKS)" % (self.where, MAX_TICKS))
            raise SebError("%s: no end" % self.where)
        self.acc = _s16(self.acc - self.tempo)
        while self.acc < 0:
            self.acc = _s16(self.acc + TEMPO_ACC)
            self.nseq += 1
            for t in self.tracks:
                if t.alive:
                    self._seq_tick(t)
        for t in self.tracks:
            self._flush(t)
        self.d += 1

    def _run(self):
        while any(t.alive and t.k not in self.track_loops for t in self.tracks):
            self._tick()
        self.end_sample = max(0, self.d - 1) * SAMPLES_PER_TICK if self.cmds else 0
        if self.track_loops:
            self._loop_window()

    def _period(self, seq_ticks):
        """driver ticks after which `seq_ticks` sequencer ticks AND the tempo accumulator repeat (300 m p = tempo D)"""
        if self.tempo <= 0:
            raise SebError("%s: a loop at tempo %d" % (self.where, self.tempo))
        if seq_ticks <= 0:
            raise SebError("%s: a loop of %d sequencer ticks" % (self.where, seq_ticks))
        m = 1
        while (TEMPO_ACC * m * seq_ticks) % self.tempo:
            m += 1
        return TEMPO_ACC * m * seq_ticks // self.tempo

    def _release_end(self, k):
        """first sample after track k's last command at which its voice envelope is 0 (psvoice.Envelope replay of on /
        adsr / off; a one-shot sample that ends earlier is not taken into account: the bound is safe)"""
        env, s, last = None, 0, 0
        for c in self.cmds:
            if c[2] != k:
                continue
            last = c[0]
            if env is None:
                if c[1] != "on":
                    continue
                env, s = psvoice.Envelope(*c[3]["adsr"]), c[0]
            while s < c[0]:
                if env.state == "off":
                    s = c[0]
                    break
                env.step()
                s += 1
            if c[1] == "on":
                env.set(*c[3]["adsr"])
                env.key_on()
            elif c[1] == "adsr":
                env.set(*c[3])
            elif c[1] == "off":
                env.key_off()
        if env is None:
            return last + 1
        guard = s + OUT_HZ * 600
        while env.state != "off" and s < guard:
            env.step()
            s += 1
        return max(s, last + 1)             # also past its last command (a repeat KOFF, its "stop")

    def _window_periodic(self, start, period):
        """do the commands of [start, start + period) repeat in [start + period, start + 2 period)? (early exit)"""
        if len(self._samples) != len(self.cmds):
            self._samples = [c[0] for c in self.cmds]
        sm, cm = self._samples, self.cmds
        a0, a1 = bisect.bisect_left(sm, start), bisect.bisect_left(sm, start + period)
        b1 = bisect.bisect_left(sm, start + 2 * period)
        if b1 - a1 != a1 - a0:
            return False
        for x, y in zip(range(a0, a1), range(a1, b1)):
            if cm[x][0] + period != cm[y][0] or cm[x][1:] != cm[y][1:]:
                return False
        return True

    def _run_to(self, sample):
        while self.d * SAMPLES_PER_TICK < sample + SAMPLES_PER_TICK:
            self._tick()

    def _loop_window(self):
        """Controller project decision (Task 10 fix 1): a seamless window for a GMod looping wav. loop_start = the first sample
        at or after every one-shot track's release is done at which every looping track is inside its loop body
        (past its outermost loop_start); length = LCM of the looping tracks' periods (sequencer ticks, then the
        driver ticks that also repeat the tempo accumulator), capped at LOOP_CAP_S (GUESS): over it, the longest
        single period and loop_exact = False.
        Checked, not assumed: the commands of [start, start + P) must repeat in [start + P, start + 2P). An LFO that
        is not restarted inside the loop body runs on the 240 Hz clock with its own period, so P is tried as LCM x n
        (n = 1, 2, ... within the cap); a state that settles late (a slide running across passes) is met by moving
        the start to the point every looping track has passed its first jump, then on one LCM at a time. If nothing
        repeats within the cap (random draws, transpose_add each pass) a project decision's start and the LCM are kept and
        loop_exact = False."""
        self.loops = True
        self._samples = []
        loopers = sorted(self.track_loops)
        oneshot = max([self._release_end(t.k) for t in self.tracks if t.k not in self.track_loops] or [0])
        body = max(self.track_loops[k][0] for k in loopers)
        passed = max(self.track_loops[k][1] for k in loopers)
        lcm = 1
        for k in loopers:
            lcm = lcm * self._loop_ticks[k] // math.gcd(lcm, self._loop_ticks[k])
        base = self._period(lcm) * SAMPLES_PER_TICK
        cap = LOOP_CAP_S * OUT_HZ
        s0, s1 = max(oneshot, body), max(oneshot, passed)
        found = None
        if base <= cap:
            for st in [s0] + [s1 + k * base for k in range(cap // base + 1)]:
                n = 1
                while n * base <= cap:
                    self._run_to(st + 2 * n * base)
                    if self._window_periodic(st, n * base):
                        found = (st, n * base)
                        break
                    n += 1
                if found:
                    break
        if found:
            (start, period), exact, why = found, True, None
        elif base > cap:
            start, exact = s0, False
            period = max(self._period(self._loop_ticks[k]) for k in loopers) * SAMPLES_PER_TICK
            why = "LCM of the periods over %d s: longest single period" % LOOP_CAP_S
        else:
            start, period, exact = s0, base, False
            why = ("commands do not repeat within %d s (random draws or a state that keeps changing, e.g. "
                   "transpose_add each pass)" % LOOP_CAP_S)
        self._run_to(start + period)
        self.loop_start_sample, self.loop_end_sample = start, start + period
        self.loop_exact, self.loop_why = exact, why
        self.loop_sample = self.end_sample = self.loop_end_sample
        self._tail = [c for c in self.cmds if c[0] >= self.loop_end_sample]
        self.cmds = [c for c in self.cmds if c[0] < self.loop_end_sample]

    def continuation(self, n):
        """Task 11 seam check: the driver's own commands in [loop_end_sample, loop_end_sample + n), from running the
        sequencer on past the window (not a copy of the window). commands() is unchanged. [] if the sound does not
        loop."""
        if not self.loops:
            return []
        keep, end = self.cmds, self.loop_end_sample
        self.cmds = keep + self._tail
        try:
            self._run_to(end + n)
            full = self.cmds
        finally:
            self.cmds = keep
        self._tail = [c for c in full if c[0] >= end]
        return [c for c in self._tail if c[0] < end + n]

    def _emit(self, t, kind, args=None):
        self.cmds.append((self.d * SAMPLES_PER_TICK, kind, t.k, args))

    def _flush(self, t):
        """End of the driver tick: what the tick did reaches the voice (KOFF at the end of this pass, the rest at the
        top of the next: one instant here, ps2-seb.md s2), then the per-tick update EXE of a sounding track."""
        for kind, args in t.misc:
            self._emit(t, kind, args)
        t.misc = []
        if t.koff:
            self._emit(t, "off")
            if t.keyed:                         # the key-off that releases a keyed voice (not a repeat KOFF)
                t.keyed = False
                self._releases.append(self.d * SAMPLES_PER_TICK)
        if t.prog_dirty:
            self._emit(t, "program", (t.wd, t.prog))
        adsr = self._voice_adsr(t)
        if t.adsr_dirty:
            self._emit(t, "adsr", adsr)
        if t.alive and t.sounding:
            for lfo in (t.vib, t.trem, t.apan, *t.gen):
                lfo.step(self.rng)
            pitch, vol = self._pitch(t), self._volume(t)
            if t.kon:
                t.keyed = True
                self._emit(t, "on", {"wd": t.wd, "prog": t.prog, "key": t.key, "pitch": pitch, "vol": vol,
                                     "adsr": adsr})
            else:
                if pitch != t.last_pitch:
                    self._emit(t, "pitch", pitch)
                if vol != t.last_vol:
                    self._emit(t, "vol", vol)
            t.last_pitch, t.last_vol = pitch, vol
        if t.died:
            self._emit(t, "stop")
        t.koff = t.kon = t.prog_dirty = t.adsr_dirty = t.died = False

    def _voice_adsr(self, t):
        """0xad60: ADSR1 with the random attack folded in (the attack mode bit 15 is written as 0 while it is on)"""
        a1 = t.adsr1
        if t.r_attack:
            a1 = (a1 & 0xFF) | ((((a1 >> 8) & 0x7F) + (t.rand_attack & 0xFF)) << 8 & 0x7F00)
        return a1, t.adsr2

    def _pitch(self, t):
        """EXE (ps2-seb.md s5) through pitch.note_pitch"""
        gen = sum(g.out for g in t.gen if g.target == 0)
        other = (t.detune * 0x20000 + t.transpose * 0x1000000 + t.sweep.cur * 0x100 + t.porta_s.cur * 0x100
                 + t.vib.out * 0x10000 + t.bend + t.rand_pitch + gen * 0x10000)
        return pitch.note_pitch(t.key, t.region_word, other)

    def _volume(self, t):
        """EXE (ps2-seb.md s4): volume chain, pan position and pan law -> (L, R) registers"""
        lv = sum(g.out for g in t.gen if g.target == 1)
        lp = sum(g.out for g in t.gen if g.target == 2)
        a = 0x3FFF * 0x3FFF >> 14                  # SE master (0x10c54) x S44 (0x3FFF)
        a = a * (t.vol.cur >> 9) >> 14
        a = a * (t.expr.cur >> 9) >> 14
        a = a * 0x7F >> 7
        a = a * 0x7F >> 7
        a = a * 0x3FFF >> 14                       # S5C
        a = a * (0xFF - t.trem.out) >> 8
        a = a * (0xFF - lv) >> 8
        a = a * t.rand_vol >> 14
        a = max(0, min(0x3FFF, a))
        p = (((((self.eepan & 0x1FF) + 0x40 + (t.pan.cur >> 16) - 0xC0) * 0x80 + t.apan.out * 0x20 + t.rand_pan
               + lp * 0x20) >> 7) + 0x40) & 0x1FF
        a = a * self.eevol >> 14
        if self.mode == 0:
            p = 0x40
        elif self.mode == 1:
            if p > 0x80:
                p = (0x100 - p) & 0xFFFFFFFF       # unsigned in the driver: p > 0x100 lands in the flipped half
        elif t.surround:
            raise self._err(t, "surround_pan in output mode 2 is not rendered (0 uses on the disc)")
        if p < 0x100:
            return (a * COS[p] >> 14) & 0x7FFF, (a * SIN[p] >> 14) & 0x7FFF
        return (a * -COS[p & 0xFF] >> 14) & 0x7FFF, (a * -SIN[p & 0xFF] >> 14) & 0x7FFF

    # --- one sequencer tick of one track (EXE) ---
    def _seq_tick(self, t):
        if not t.tie and not t.hold and t.delta == t.gate:
            self._note_off(t, t.key)                         # the gate = key_off_prev (0x7b5c)
        while t.delta == 0:
            self._event(t)
            if not t.alive:
                return
            d = self._next_delta(t)
            if t.last_op == "key_on_key" and t.adjust:
                d = min(9999, max(1, d + t.adjust))
            if t.r_time and d:
                d += self.rng.rand(max(1, ((d * t.r_time) & 0xFFFFFFFF) >> 8))
            t.delta = d
        t.delta -= 1
        for s in (t.vol, t.expr, t.pan, t.sweep, t.porta_s, t.vib.depth, t.vib.rate, t.trem.depth, t.trem.rate,
                  t.apan.depth, t.apan.rate, t.gen[0].depth, t.gen[0].rate, t.gen[1].depth, t.gen[1].rate,
                  t.gen[2].depth, t.gen[2].rate):
            s.tick()
        if t.prog_dirty:
            if t.wd is None:                                 # a program applied with no WD drops the track
                t.alive, t.died, t.prog_dirty = False, True, False
                return
            t.region_word = self._region(t).pitch_word if self.wds is not None else 0

    def _next_delta(self, t):
        ev = t.ev
        if t.i >= len(ev):
            raise self._err(t, "runs past its bytes")
        return ev[t.i][0] - (ev[t.i - 1][0] if t.i else 0)

    def _wd(self, t):
        w = self.wds.get(t.wd)
        if w is None:
            raise self._err(t, "needs %s, which is not loaded" % t.wd)
        return w

    def _region(self, t):
        return self._wd(t).first(t.prog)

    def _end(self, t):
        """0x7638 on the SE path: return from a call_track, else key off, free the voice and stop the track"""
        if t.ret not in (0, -1):
            t.ev, t.i = t.ret
            t.ret = 0
            return
        t.koff, t.kon = True, False
        t.alive, t.died = False, True

    def _event(self, t):
        self.events_run += 1
        if self.events_run > MAX_EVENTS:
            if t.k in self.track_loops:
                raise self._err(t, "zero-time loop (a jump back with no delta in its body)")
            raise SebError("%s: no end" % self.where)
        if t.i >= len(t.ev):
            raise self._err(t, "runs past its bytes")
        _, name, a = t.ev[t.i]
        t.i += 1
        t.last_op = name
        h = getattr(self, "_op_" + name, None)
        if h is None:
            raise self._err(t, "%s is not rendered (0 uses on the disc)" % name)
        h(t, *a)

    # --- notes (EXE note-on, EXE note-off) ---
    def _note_on(self, t, key, vel):
        rng = self.rng
        if t.r_pitch:
            t.rand_pitch = rng.rand(t.r_pitch * 0x180000) - t.r_pitch * 0xC0000
        if t.r_vol:
            t.rand_vol = 0x3FFF - rng.rand(t.r_vol * 0x40 - 1)
        if t.r_pan:
            t.rand_pan = (rng.rand(2 * t.r_pan) - t.r_pan) * 0x40
        if t.r_attack:
            t.rand_attack = rng.rand(t.r_attack) & 0xFF     # range read unsigned (0x92cc lbu, no sign extension)
            t.adsr_dirty = True
        if t.porta and t.sounding:
            t.porta_s.portamento(t.porta_time, t.porta_key - key)
        if t.wd is None:
            return                          # SE path without a program: nothing plays, the key is not stored
        if t.r_prog:
            v = (t.base_prog + rng.rand(t.r_prog)) & 0xFF
            n = None if self.wds is None else self._wd(t).n_instruments
            if n is not None and n <= v:
                v %= n
            t.prog = v
            t.prog_dirty = t.adsr_dirty = True
        if not (t.hold and t.sounding):
            t.sounding = True
            t.kon = True
            if t.sweep.active == 1:
                t.sweep.active = 2
            else:
                t.sweep.clear()
            t.vib.restart()
            t.trem.restart()
            for g in t.gen:
                if g.phase and g.target < 2:
                    g.restart()
        t.vel, t.key, t.porta_key = vel, key, key

    def _note_off(self, t, key):
        t.key = key
        t.koff, t.kon = True, False
        t.hold = False

    def _program(self, t, wdname, p):
        """0x9304: the WD in that slot; prog >= its instrument count -> 0; SE path: ADSR back to the default"""
        t.wd = wdname
        if self.wds is not None and p >= self._wd(t).n_instruments:
            p = 0
        t.base_prog = t.prog = p
        t.prog_dirty = t.adsr_dirty = True
        t.adsr1, t.adsr2 = ADSR0

    # --- opcode handlers (ps2-seb.md s3; args are raw bytes / varlen values) ---
    def _op_end(self, t):
        self._end(t)

    def _op__past_return_check(self, t):
        raise self._err(t, "runs past a return_check into bytes that do not decode")

    def _op_nop(self, t, *a):
        pass

    # BGM-side or bookkeeping only on the SE path (GUESS for bgm_loop_*: no effect on the sound)
    _op_bgm_loop_mark = _op_bgm_loop_jump = _op_time_signature = _op_beat_mark = _op_nop
    _op_voice_priority = _op_sustain_pedal = _op_nop
    _op_nop_09 = _op_nop_0b = _op_nop_0d = _op_nop_66 = _op_nop_67 = _op_nop_6a = _op_nop_6b = _op_nop_7f = _op_nop

    def _op_loop_start(self, t):
        if len(t.loops) >= LOOP_STACK:
            self._end(t)                    # a 5th push ends the track (0x90c8 -> 0x7638)
            return
        t.loops.append([t.i, 0, self.d * SAMPLES_PER_TICK, self.nseq])

    def _op_loop_end(self, t, count):
        if not t.loops:
            raise self._err(t, "loop_end without loop_start")
        top = t.loops[-1]
        top[1] = (top[1] + 1) & 0xFF
        if top[1] < count:
            t.i = top[0]
        else:
            t.loops.pop()

    def _op_jump(self, t):
        if not t.loops:
            raise self._err(t, "jump without loop_start")
        if t.k not in self.track_loops:
            self.track_loops[t.k] = (t.loops[0][2], self.d * SAMPLES_PER_TICK)
            self._loop_ticks[t.k] = self.nseq - t.loops[0][3]      # first pass, sequencer ticks
        del t.loops[1:]                     # 0x91c8: keep the outermost level and go back to it
        t.i = t.loops[0][0]

    def _op_tempo(self, t, v):
        self.tempo = v

    def _op_key_on_prev(self, t):
        self._note_on(t, t.key, t.vel)

    def _op_key_on(self, t, key, vel):
        self._note_on(t, key, vel)

    def _op_key_on_key(self, t, key):
        self._note_on(t, key, t.vel)

    def _op_key_on_vel(self, t, vel):
        self._note_on(t, t.key, vel)

    def _op_key_off_prev(self, t):
        self._note_off(t, t.key)

    def _op_key_off(self, t, key, vel):
        self._note_off(t, key)

    def _op_key_off_key(self, t, key):
        self._note_off(t, key)

    def _op_key_off_vel(self, t, vel):
        self._note_off(t, t.key)

    def _op_program(self, t, p):
        self._program(t, OWN_WD, p)

    def _op_program_slot(self, t, slot, p):
        if slot >= 0x10:
            name = OWN_WD           # "the WD whose id is the sound header's" = the bank's own WD (GUESS, 0 uses)
        elif slot in SLOT_WD:
            name = SLOT_WD[slot]
        else:
            raise self._err(t, "program_slot %d: no WD known for that driver slot (DATA: only 2 and 3)" % slot)
        self._program(t, name, p)

    def _op_volume(self, t, v):
        t.vol.absolute(0, _s8(v), 16)

    def _op_volume_slide(self, t, n, v):
        t.vol.absolute(n, _s8(v), 16)

    def _op_expression(self, t, v):
        t.expr.absolute(0, v, 16)

    def _op_expression_slide(self, t, n, v):
        t.expr.absolute(n, v, 16)

    def _op_pan(self, t, v):
        t.pan.absolute(0, v, 16)

    def _op_pan_slide(self, t, n, v):
        t.pan.absolute(n, v, 16)

    def _op_portamento_on(self, t, n):
        t.porta_time = _s16(n)
        t.porta = True

    def _op_portamento_off(self, t):
        t.porta_s.clear()
        t.porta = False

    def _op_hold_on(self, t):
        t.sounding = False                  # 0x9898 clears 0x1000: the next note keys on, later ones are legato
        t.hold = True

    def _op_hold_off(self, t):
        t.hold = False

    def _op_pitch_sweep(self, t, n, s):
        if not t.hold:
            t.sweep.clear()
        t.sweep.relative(n, _s8(s))

    def _op_surround_pan(self, t, v):
        t.surround = bool(v)

    def _op_tie_on(self, t):
        t.tie = True

    def _op_tie_off(self, t):
        t.tie = False

    def _adsr(self, t, a1=None, a2=None):
        if a1 is not None:
            t.adsr1 = a1 & 0xFFFF
        if a2 is not None:
            t.adsr2 = a2 & 0xFFFF
        t.adsr_dirty = True

    def _op_adsr_reset(self, t):
        self._adsr(t, *ADSR0)

    def _op_attack_rate(self, t, v):
        self._adsr(t, a1=(t.adsr1 & 0x80FF) | (v & 0x7F) << 8)

    def _op_decay_rate_clear(self, t, v):
        self._adsr(t, a1=t.adsr1 & 0xFF0F)  # the argument is ignored (as written, 0x9954)

    def _op_sustain_level(self, t, v):
        self._adsr(t, a1=(t.adsr1 & 0xFFF0) | (v & 0xF))

    def _op_sustain_rate(self, t, v):
        self._adsr(t, a2=(t.adsr2 & 0xE03F) | (v & 0x7F) << 6)

    def _op_release_rate(self, t, v):
        self._adsr(t, a2=(t.adsr2 & 0xFFE0) | (v & 0x1F))

    def _op_attack_mode(self, t, v):
        self._adsr(t, a1=(t.adsr1 & 0x7FFF) | (v & 4) << 13)

    def _op_sustain_mode(self, t, v):
        self._adsr(t, a2=(t.adsr2 & 0x1FFF) | (v & 6) << 13)

    def _op_release_mode(self, t, v):
        self._adsr(t, a1=(t.adsr1 & 0xFFDF) | (v & 4) << 3)   # ADSR1, as written (0x9a64)

    def _op_decay_sustain(self, t, d, s):
        self._adsr(t, a1=(t.adsr1 & 0xFF00) | (d & 0xF) << 4 | (s & 0xF))

    def _lfo_ops(attr):
        """the vibrato / tremolo / autopan op family (0x9ae8.., 0x9d9c.., 0xa058..): the setters go through 0x2038
        (target 0), the _slide forms only set the depth / rate slide (no restart)"""
        def on(self, t, depth, rate, wave):
            getattr(t, attr).set(True, depth, rate or 0x100, wave, target=0)

        def off(self, t):
            getattr(t, attr).set(False, 0, 0, 0, 0, 1, 0)

        def depth(self, t, v):
            getattr(t, attr).set(True, depth=v, target=0)

        def depth_slide(self, t, n, v):
            getattr(t, attr).depth.absolute(n, v, 0)

        def rate(self, t, v):
            getattr(t, attr).set(True, rate=v or 0x100, target=0)

        def rate_slide(self, t, n, v):
            getattr(t, attr).rate.absolute(n, v or 0x100, 16)

        def wave(self, t, v):
            getattr(t, attr).set(True, wave=v, target=0)

        def delay(self, t, dl, fade):
            getattr(t, attr).set(True, delay=dl, fade=fade, target=0)
        return on, off, depth, depth_slide, rate, rate_slide, wave, delay

    (_op_vibrato, _op_vibrato_off, _op_vibrato_depth, _op_vibrato_depth_slide, _op_vibrato_rate,
     _op_vibrato_rate_slide, _op_vibrato_wave, _op_vibrato_delay) = _lfo_ops("vib")
    (_op_tremolo, _op_tremolo_off, _op_tremolo_depth, _op_tremolo_depth_slide, _op_tremolo_rate,
     _op_tremolo_rate_slide, _op_tremolo_wave, _op_tremolo_delay) = _lfo_ops("trem")
    (_op_autopan, _op_autopan_off, _op_autopan_depth, _op_autopan_depth_slide, _op_autopan_rate,
     _op_autopan_rate_slide, _op_autopan_wave, _no_autopan_delay) = _lfo_ops("apan")
    del _lfo_ops, _no_autopan_delay

    def _op_detune(self, t, v):
        t.detune = _s8(v)

    def _op_detune_add(self, t, v):
        t.detune = _s16(t.detune + _s8(v))

    def _op_transpose(self, t, v):
        t.transpose = _s8(v)

    def _op_transpose_add(self, t, v):
        t.transpose = _s16(t.transpose + _s8(v))

    def _op_pitch_bend(self, t, lsb, msb):
        t.bend_raw = _s16(lsb + msb * 0x80 - 0x2000)
        t.bend = _s32(t.bend_raw * t.bend_range * 0x800)

    def _op_bend_range(self, t, v):
        t.bend_range = v
        t.bend = _s32(v * t.bend_raw * 8)          # x 8, not x 0x800 (as written, 0xa368)

    def _op_reverb_on(self, t):
        t.misc.append(("mix", (2, 2)))

    def _op_reverb_off(self, t):
        t.misc.append(("mix", (0, 0)))

    def _op_output_mix(self, t, left, right):
        t.misc.append(("mix", (left, right)))

    def _op_pitch_mod_on(self, t):
        t.misc.append(("pmod", (True, t.k - 1 if t.linked and t.k else None)))

    def _op_pitch_mod_off(self, t):
        t.misc.append(("pmod", (False, None)))

    def _op_noise_on(self, t):
        t.misc.append(("noise", True))

    def _op_noise_off(self, t):
        t.misc.append(("noise", False))

    def _op_noise_clock(self, t, v):
        t.misc.append(("noise_clock", v))

    def _op_note_delay_adjust(self, t, v):
        t.adjust = 0 if v == 0 else _s16(t.adjust + _s8(v))

    def _op_gate(self, t, v):
        t.gate = v

    def _slot(self, t, s):
        if s > 2:
            raise self._err(t, "generic LFO slot %d (the driver has 0-2)" % s)
        return t.gen[s]

    def _op_lfo_off(self, t, s):
        self._slot(t, s).set(False, 0, 0, 0, 0, 1, 0)

    def _op_lfo_delay(self, t, s, dl, fade):
        self._slot(t, s).set(True, delay=dl, fade=fade)

    def _op_lfo_wave(self, t, s, target, wave):
        self._slot(t, s).set(True, wave=wave, target=target)

    def _op_lfo_depth_rate(self, t, s, depth, rate):
        self._slot(t, s).set(True, depth=depth, rate=rate or 0x100)

    def _op_lfo_depth_slide(self, t, s, n, v):
        self._slot(t, s).depth.absolute(n, v, 0)

    def _op_lfo_rate_slide(self, t, s, n, v):
        self._slot(t, s).rate.absolute(n, v or 0x100, 16)

    def _op_random(self, t, kind, rng):
        r = rng or 0x100                    # a range of 0 is stored as 256 (0xa66c)
        if kind == 0:
            t.r_pitch = r
        elif kind == 1:
            t.r_vol = r
        elif kind == 2:
            t.r_pan = r
        elif kind == 3:
            t.r_time = r
        elif kind == 4:
            t.r_attack = r & 0xFF           # kept as a byte: 0 = off
        elif kind == 5:
            t.r_prog = r

    def _op_random_off(self, t, kind):
        if kind == 0:
            t.r_pitch, t.rand_pitch = 0, 0
        elif kind == 1:
            t.r_vol, t.rand_vol = 0, 0x3FFF
        elif kind == 2:
            t.r_pan, t.rand_pan = 0, 0
        elif kind == 3:
            t.r_time = 0
        elif kind == 4:
            t.r_attack = 0
        elif kind == 5:
            t.r_prog = 0
            t.prog = t.base_prog
            t.prog_dirty = t.adsr_dirty = True

    def _op_goto_track(self, t, n):
        if n >= len(self.all_events) or n == t.k:
            t.ret = 0
            self._end(t)
            return
        t.ret = -1
        t.ev, t.i = self.all_events[n], 0

    def _op_call_track(self, t, n):
        if n >= len(self.all_events) or n == t.k:
            t.ret = 0
            self._end(t)
            return
        t.ret = (t.ev, t.i)
        t.ev, t.i = self.all_events[n], 0

    def _op_return_check(self, t):
        if t.ret == 0:
            self._end(t)


def loops(raw, where):
    """True if the sound ends in an endless loop (a `jump`): the recipe's _loop_flag (plan Task 10 Step 3)."""
    return Sequencer(parse(raw, where), where).loops
