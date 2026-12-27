"""PS2 KH2 FM sound-effect renderer (plan Task 11): one SEB sound -> 48 kHz stereo PCM, the way the IOP sound driver
and the SPU2 play it (our notes; voice model builder/ps2/psvoice.py; sequencer builder/ps2/seb.py).

  render_sound(bank, wds, idx, where, rng=None) -> Rendered
    bank  seb.SebBank; idx the sound id; where = "<bank rel>#<id>" (named in every SebError)
    wds   {"own": wd.Wd (the WD the sound header names), "se/wave0000.wd": wd.Wd, "se/wave0001.wd": wd.Wd}
          (the slot WDs only where the bank needs them; a sound that names a missing one fails in the sequencer)
    rng   seb.Rng or None = a FRESH driver generator (seed 0x12345678) per sound (project decision, Task 11: the
          in-game state depends on play history we cannot know; fresh = deterministic and parallel-safe)
  write_wav(path, pcm, rate=48000, loop=None)  PCM16 wav; loop = (start, end) adds a RIFF `smpl` loop [start, end)

Voices: one per track that has events, allocated in track order from voice 0 (first free; GUESS: in game other
sounds may hold voices, ps2-seb.md s1); a track's voice is re-keyed on each note (psvoice.Voice from the program's first
region with the command's pitch / volume / ADSR). PMON (`pmod`) modulates a voice by the voice before it (PUBLIC
psx-spx: voice 0 is never modulated). Mixer: each voice's output to the dry sum unless its side is "effect only"
(`mix` 1), the sum clamped to int16 per sample, MIX_GAIN unity; no reverb (our choice; the effect return
is held at 0 in the recordings too, decision 0004).
Length: a one-shot runs until every track has stopped and every voice is done (ps2-seb.md s2), at most MAX_SECONDS. A
looping sound renders [0, loop_end_sample) and its window [loop_start_sample, loop_end_sample) is checked at the seam:
the driver's own continuation past loop_end is rendered for SEAM_CHECK samples and compared with the window's start.
A jump above SEAM_TOL gets a XFADE-sample crossfade (logged in Rendered.seam).
"""
import os
import struct

import numpy as np

from ps2 import psvoice, seb
from ps2.seb import SebError

OUT_HZ = 48000
MAX_SECONDS = 40           # GUESS (project decision): runaway cap on the rendered length (se000 #153 needs 24.4 s)
RNG_SEED = 0x12345678      # the driver's seed (EXE); a fresh generator per sound (project decision)
# the play call's levels and the mixer (GUESS, Task 8 / ps2-seb.md s4; Task 13 tunes them against the recordings)
EEVOL = 0x3FFF             # voice volume the EE passes (system SE call EXE and our trigger)
EEPAN = 0x40               # centre pan
OUTPUT_MODE = 1            # stereo (the game sets 1 at sound init, EXE)
MIX_GAIN = 1.0             # unity
SEAM_CHECK = 480           # samples of the true continuation compared with the window start (10 ms)
SEAM_TOL = 256             # GUESS: |true next sample - first window sample| above this (int16 LSB) is a jump
XFADE = 480                # GUESS: crossfade length at a jumping seam (10 ms)
TAIL_CHUNK = 4800          # samples rendered at a time after the last command, until every voice is done
# DATA measured proof s6 (plan Task 13, decision 0005): the reference recordings carry a first-order DC-blocking
# high-pass y[n] = x[n] - x[n-1] + HP_A y[n-1] (about 38 Hz). Fitted on se504#0 track 0 recorded solo: corr 0.9048 ->
# 0.9995 at the peak a = 0.9950 (0.990: 0.9981, 0.998: 0.9984); the gap was the band below 250 Hz (corr 0.797, ours
# +2 dB). Across the first proof list it moved 15 -> 19 SE keys to ok. 1.0 = off.
HP_A = 0.995
# DATA measured proof s6: a key-off reaches the voice one driver tick (200 samples) before what the sequencer's
# driver-tick time says, relative to the key-on / pitch / volume writes (ps2-seb.md s2: KOFF is written at the end of
# the tick's pass, the rest at the top of the next). Solo-track recordings, corr with / without: se504#0 t1 0.9981 /
# 0.9950, se500#0 t0 0.9798 / 0.9760, t1 0.9268 / 0.9163, se510#0 t0 0.9808 / 0.9746, t1 d_len +0.2 / -3.7 ms; no
# solo track got worse. Never before the key-on it releases.
KOFF_LEAD = 200
VARIANT_TAKES = 4          # GUESS (wish: "about 4"): takes of a sound that draws from the driver Rng (render_takes)


class Rendered:
    """pcm int16 (n, 2); loops; loop_start / loop_end (samples, None for a one-shot); loop_exact / loop_why (from the
    sequencer); seam = None or {"jump", "drift", "fade", "jump_after"} (jump = |first window sample - the true next
    sample| at the seam, max over channels; drift = the same over SEAM_CHECK samples; fade = None, "tail N" or
    "head N"); last_off = the sequencer's last_off_sample; draws = how many times the render drew from the Rng (0 =
    the sound never varies); rng_end = the generator state it left (render_takes)."""

    def __init__(self, pcm, loops, loop_start=None, loop_end=None, loop_exact=None, loop_why=None, seam=None,
                 last_off=None, draws=0, rng_end=None):
        self.pcm, self.loops = pcm, loops
        self.draws, self.rng_end = draws, rng_end   # Rng draws the render made; the generator state it left
        self.loop_start, self.loop_end, self.loop_exact, self.loop_why = loop_start, loop_end, loop_exact, loop_why
        self.seam, self.last_off = seam, last_off

    @property
    def seconds(self):
        return len(self.pcm) / OUT_HZ


class _Mixer:
    """the SPU2 side: voices per track, commands applied at their sample, voices mixed in voice order"""

    def __init__(self, tracks, wds, where):
        self.where, self.wds = where, wds or {}
        self.slot = {}
        for k, ev in enumerate(tracks):
            if ev:
                self.slot[k] = len(self.slot)
        n = len(self.slot)
        self.voices = [None] * n
        self.pmod = [False] * n
        self.dry = [(1, 1)] * n
        self._samples = {}
        self.last_active = 0      # first sample after the last one any voice ran

    def _sample(self, wd, prog):
        key = (wd, prog)
        if key not in self._samples:
            w = self.wds.get(wd)
            if w is None:
                raise SebError("%s: needs %s, which is not loaded" % (self.where, wd))
            r = w.first(prog)
            self._samples[key] = (w.sample(r), r)
        return self._samples[key]

    def apply(self, c):
        _, kind, k, a = c
        if k not in self.slot:
            return
        s = self.slot[k]
        v = self.voices[s]
        if kind == "on":
            data, region = self._sample(a["wd"], a["prog"])
            v = psvoice.Voice(data, region.loop_offset, *a["adsr"], a["pitch"])
            v.set_volume(*a["vol"])
            self.voices[s] = v
        elif kind == "off":
            if v:
                v.key_off()
        elif kind == "adsr":
            if v:
                v.set_envelope(*a)
        elif kind == "pitch":
            if v:
                v.set_step(a)
        elif kind == "vol":
            if v:
                v.set_volume(*a)
        elif kind == "mix":
            self.dry = self.dry[:s] + [(int(a[0] != 1), int(a[1] != 1))] + self.dry[s + 1:]
        elif kind == "pmod":
            self.pmod[s] = bool(a[0])
        elif kind == "noise":
            if a:
                raise SebError("%s: SPU2 noise is not supported (no sound on the disc uses it)" % self.where)
        elif kind in ("program", "stop", "noise_clock"):
            pass                        # the key-on carries the program; a stopped track's voice plays its release
        else:
            raise SebError("%s: command %r is not rendered" % (self.where, kind))

    def run(self, t, n):
        """n samples from sample t -> int64 (n, 2) dry sum"""
        acc = psvoice.mix(self.voices, self.pmod, [d[0] for d in self.dry], [d[1] for d in self.dry], n)
        for v in self.voices:
            if v is not None and v.ran:
                self.last_active = max(self.last_active, t + v.ran)
        return acc

    def done(self):
        return all(v is None or v.done for v in self.voices)


def _render(mixer, cmds, end, cap, where):
    """mix the commands; end = a fixed length, or None = until every voice is done after the last command"""
    try:
        return _mix_commands(mixer, cmds, end, cap, where)
    except ValueError as e:             # psvoice: voice data that cannot be played
        raise SebError("%s: %s" % (where, e))


def _mix_commands(mixer, cmds, end, cap, where):
    groups = {}
    for c in cmds:
        groups.setdefault(c[0], []).append(c)
    times = sorted(groups)
    chunks, t, i = [], 0, 0
    while True:
        while i < len(times) and times[i] <= t:
            for c in groups[times[i]]:
                mixer.apply(c)
            i += 1
        nxt = times[i] if i < len(times) else None
        if end is not None:
            if t >= end:
                break
            stop = min(nxt, end) if nxt is not None else end
        else:
            if nxt is None and mixer.done():
                break
            stop = nxt if nxt is not None else t + TAIL_CHUNK
            if stop > cap:
                raise SebError("%s: runaway render (over %d s)" % (where, cap // OUT_HZ))
        chunks.append(mixer.run(t, stop - t))
        t = stop
    acc = np.concatenate(chunks) if chunks else np.zeros((0, 2), dtype=np.int64)
    return acc


def _koff_lead(cmds, lead=None):
    """move each "off" lead samples earlier (KOFF_LEAD), not before its track's last "on"; order kept otherwise"""
    lead = KOFF_LEAD if lead is None else lead
    if not lead:
        return cmds
    last_on, out = {}, []
    for n, c in enumerate(cmds):
        t = c[0]
        if c[1] == "on":
            last_on[c[2]] = t
        elif c[1] == "off":
            t = max(t - lead, last_on.get(c[2], 0))
        out.append((t, n, c))
    out.sort(key=lambda x: (x[0], x[1]))
    return [(t,) + tuple(c[1:]) for t, _, c in out]


def _highpass(acc, a=None):
    """the reference output's DC blocker (HP_A), per channel, in float -> float array"""
    a = HP_A if a is None else a
    x = acc.astype(np.float64)
    if a >= 1.0 or not len(x):
        return x
    d = np.diff(x, axis=0, prepend=np.zeros((1, x.shape[1])))
    # blockwise: y[n0 + j] = a^(j+1) y[n0 - 1] + a^j sum_{k<=j} a^-k d[n0 + k] (block 256: a^-256 stays small)
    blk = 256
    j = np.arange(blk, dtype=np.float64)
    up, down = a ** j, a ** -j
    y = np.empty_like(d)
    prev = np.zeros(x.shape[1])
    for n0 in range(0, len(d), blk):
        b = d[n0:n0 + blk]
        m = len(b)
        out = np.cumsum(b * down[:m, None], axis=0) * up[:m, None] + (a * up[:m])[:, None] * prev
        y[n0:n0 + m] = out
        prev = out[-1]
    return y


def _to16(acc):
    acc = _highpass(acc)
    if MIX_GAIN != 1.0:
        acc = acc * MIX_GAIN
    return np.clip(np.round(acc), -0x8000, 0x7FFF).astype(np.int16)


def _seam(pcm, after, ls, le):
    """compare the window start with the true continuation; crossfade a jump. -> seam dict (pcm changed in place)"""
    w = min(len(after), le - ls)
    head = pcm[ls:ls + w].astype(np.int32)
    cont = after[:w].astype(np.int32)
    jump = int(np.abs(head[0] - cont[0]).max()) if w else 0
    drift = int(np.abs(head - cont).max()) if w else 0
    seam = {"jump": jump, "drift": drift, "fade": None, "jump_after": jump}
    if jump <= SEAM_TOL:
        return seam
    x = min(XFADE, le - ls, ls)
    if x >= 16:
        # tail: the window's last x samples fade into the x samples before its start, so the loop's last sample
        # leads into its first as the audio before the window did
        wgt = (np.arange(1, x + 1, dtype=np.float64) / x)[:, None]
        a = pcm[le - x:le].astype(np.float64)
        b = pcm[ls - x:ls].astype(np.float64)
        pcm[le - x:le] = np.clip(np.round(a * (1 - wgt) + b * wgt), -0x8000, 0x7FFF).astype(np.int16)
        seam["fade"] = "tail %d" % x
        # the sample before the window is what pcm[ls] follows on the first pass: the seam now repeats that step
        seam["jump_after"] = int(np.abs(pcm[le - 1].astype(np.int32) - pcm[ls - 1].astype(np.int32)).max())
    else:
        # head (the window starts at or near 0): the window's first x samples fade from the true continuation
        x = min(XFADE, le - ls, w)
        wgt = (np.arange(x, dtype=np.float64) / x)[:, None]
        a = cont[:x].astype(np.float64)
        b = pcm[ls:ls + x].astype(np.float64)
        pcm[ls:ls + x] = np.clip(np.round(a * (1 - wgt) + b * wgt), -0x8000, 0x7FFF).astype(np.int16)
        seam["fade"] = "head %d" % x
        seam["jump_after"] = int(np.abs(pcm[ls].astype(np.int32) - cont[0]).max())
    return seam


def render_sound(bank, wds, idx, where, rng=None, max_seconds=MAX_SECONDS, endless=0):
    """one SEB sound -> Rendered (module docstring). endless = s: a looping sound as the driver plays it on for so long, without a loop"""
    raw = bank.raw(idx)
    if raw is None:
        raise SebError("%s: empty slot" % where)
    tracks = seb.parse(raw, where)
    rng = rng if rng is not None else seb.Rng(RNG_SEED)
    d0 = rng.draws
    r = _render_sound(tracks, wds, where, rng, max_seconds, endless)
    r.draws, r.rng_end = rng.draws - d0, rng.x
    return r


def render_takes(bank, wds, idx, where, takes=VARIANT_TAKES, max_seconds=MAX_SECONDS, endless=0):
    """Follow-up project decision (random variations): [take 0, take 1, ...]. Take 0 = render_sound with the fresh seed (the
    file name it always had). Only a sound whose take 0 drew from the Rng gets more: take k starts from the generator
    state take k - 1 left (rng_end), i.e. the sound played again with nothing else drawing in between (ps2-seb.md s9).
    A take byte-identical to an earlier one is dropped, so fewer than `takes` can come back."""
    out = [render_sound(bank, wds, idx, where, max_seconds=max_seconds, endless=endless)]
    if not out[0].draws:
        return out
    seen, state = {out[0].pcm.tobytes()}, out[0].rng_end
    for _ in range(takes - 1):
        r = render_sound(bank, wds, idx, where, rng=seb.Rng(state), max_seconds=max_seconds, endless=endless)
        state = r.rng_end
        b = r.pcm.tobytes()
        if b not in seen:
            seen.add(b)
            out.append(r)
    return out


def _render_sound(tracks, wds, where, rng, max_seconds, endless=0):
    sq = seb.Sequencer(tracks, where, wds=wds, rng=rng, eevol=EEVOL, eepan=EEPAN, output_mode=OUTPUT_MODE)
    cap = int(max_seconds * OUT_HZ)
    cmds = sq.commands()
    mixer = _Mixer(tracks, wds, where)
    if endless:
        n = int(endless * OUT_HZ)
        if not sq.loops:
            raise SebError("%s: not endless" % where)
        cont = sq.continuation(max(0, n - sq.loop_end_sample))
        return Rendered(_to16(_render(mixer, _koff_lead(cmds + cont), n, n, where)[:n]), False, last_off=sq.last_off_sample)
    if not sq.loops:
        acc = _render(mixer, _koff_lead(cmds), None, cap, where)
        n = max(mixer.last_active, sq.end_sample, 1)
        if n > cap:
            raise SebError("%s: runaway render (over %d s)" % (where, cap // OUT_HZ))
        if len(acc) < n:
            acc = np.concatenate([acc, np.zeros((n - len(acc), 2), dtype=np.int64)])
        return Rendered(_to16(acc[:n]), False, last_off=sq.last_off_sample)
    ls, le = sq.loop_start_sample, sq.loop_end_sample
    if le > cap:
        raise SebError("%s: runaway render (loop ends at %.1f s, over %d s)" % (where, le / OUT_HZ, cap // OUT_HZ))
    cont = sq.continuation(SEAM_CHECK)
    full = _to16(_render(mixer, _koff_lead(cmds + cont), le + SEAM_CHECK, cap + SEAM_CHECK, where))
    pcm, after = full[:le].copy(), full[le:]
    seam = _seam(pcm, after, ls, le) if le > ls else None
    return Rendered(pcm, True, ls, le, sq.loop_exact, sq.loop_why, seam, sq.last_off_sample)


def write_wav(path, pcm, rate=OUT_HZ, loop=None):
    """PCM16 wav (channels from pcm's shape). loop = (start, end): a RIFF `smpl` chunk after the data with one
    forward loop over [start, end) (end - 1 = the last sample, the chunk's inclusive end); none on a one-shot.
    Written to <path>.tmp and moved into place."""
    pcm = np.asarray(pcm, dtype="<i2")
    ch = 1 if pcm.ndim == 1 else pcm.shape[1]
    data = pcm.tobytes()
    fmt = struct.pack("<HHIIHH", 1, ch, rate, rate * ch * 2, ch * 2, 16)
    chunks = b"fmt " + struct.pack("<I", len(fmt)) + fmt + b"data" + struct.pack("<I", len(data)) + data
    if len(data) & 1:
        chunks += b"\0"
    if loop is not None:
        start, end = loop
        smpl = struct.pack("<9I", 0, 0, 1000000000 // rate, 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, start, end - 1, 0, 0)
        chunks += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)
    os.replace(tmp, path)
