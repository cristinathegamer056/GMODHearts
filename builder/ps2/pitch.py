"""The pitch register of the PS2 sound voices, and the tone their interpolation gives a clip (builder/ps2/psvoice.py).

Tags: PUBLIC = nocash, "PSX Specifications" (psx-spx), chapter "Sound Processing Unit (SPU)". EXE = the KH2 sound
driver (LIBSSL.IRX, our notes). DATA = measured.
"""
import numpy as np

from ps2.psvoice import GAUSS

# --- Pitch (EXE, ps2-seb.md section 5) ---
SEMI = tuple(int(0x20000 * 2 ** (k / 12)) for k in range(12))      # EXE, formula checked on all entries
FINE = tuple(int(0x10000 * 2 ** (k / 3072)) for k in range(256))    # EXE


def _s32(v):
    v &= 0xFFFFFFFF
    return v - 0x100000000 if v & 0x80000000 else v


def note_pitch(note, pitch_word, bend=0):
    """SPU2 pitch register (0x1000 = 48 kHz) for `note` on a region with `pitch_word` (s32, 1/2^24 semitone);
    `bend` = every other term of the driver's word already summed in the same units (transpose << 24, detune << 17,
    slides << 8, LFOs << 16, bend, random pitch). EXE: V = pitch_word + note << 24 + bend
    (32-bit wrap), V < 0 -> 0, n = (V >> 24) & 0x7F, f = (V >> 16) & 0xFF, p = ((SEMI[n % 12] >> (10 - n // 12)) *
    FINE[f]) >> 16. The caller (EXE) keeps p & 0xFFFF; EXE gives 0 when that has bit 15 set and 0x3FFF when it
    is above 0x3FFF. So n 84..95 clamp to 0x3FFF but n >= 96 wraps (EXE as written; DATA: no SE reaches it)."""
    v = _s32(pitch_word + (note << 24) + bend)
    if v < 0:
        v = 0
    n = (v >> 24) & 0x7F
    p = ((SEMI[n % 12] >> (10 - n // 12)) * FINE[(v >> 16) & 0xFF]) >> 16
    p &= 0xFFFF
    if p & 0x8000:
        return 0
    return min(p, 0x3FFF)


# --- The interpolation's tone ---

def gauss_response(f, pitch):
    """|frequency response| of the Gaussian interpolation (psvoice.interpolate) at a fixed pitch register, f in
    cycles per source sample (array). The counter steps by pitch each output sample, so output n uses phase ((n * pitch) >> 4) & 0xFF;
    the response is the 4-tap kernel's response averaged over the phases visited (pitch 0x1000: phase 0 only).
    PUBLIC psx-spx "SPU Interpolation" kernel; the averaging is our derivation (plan Task 13, decision 0005)."""
    f = np.atleast_1d(np.asarray(f, dtype=np.float64))
    n = np.arange(4096, dtype=np.int64)
    hist = np.bincount(((n * int(pitch)) >> 4) & 0xFF, minlength=256) / 4096.0
    g = np.asarray(GAUSS, dtype=np.float64) / 32768.0
    acc = np.zeros(len(f), dtype=np.complex128)
    for i in np.nonzero(hist)[0]:
        w = np.array([g[0xFF - i], g[0x1FF - i], g[0x100 + i], g[i]])
        pos = np.arange(4) - i / 256.0
        acc += hist[i] * (w[None, :] * np.exp(-2j * np.pi * np.outer(f, pos))).sum(axis=1)
    return np.abs(acc)


def voice_pitch(rate):
    """the SPU2 pitch register a clip at rate Hz plays at (truncated; DATA measured proof s6: 22050 Hz -> 0x759)"""
    return int(rate) * 0x1000 // 48000


def gauss_fir(pitch, taps=63):
    """a zero-phase FIR (odd length) at the source rate with gauss_response(pitch) (frequency sampling, Hann
    window): the Gaussian interpolation's tone, applied to a clip kept at its own rate (decision 0005)"""
    m = 1024
    h = np.fft.irfft(gauss_response(np.arange(m // 2 + 1) / m, pitch), m)
    h = np.roll(h, taps // 2)[:taps] * np.hanning(taps + 2)[1:-1]
    return h / h.sum() * gauss_response([0.0], pitch)[0]
