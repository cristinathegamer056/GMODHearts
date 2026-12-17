"""Writes Sora's clip subset into the addon (sound plan Task 2): every files[key] / variant of gen/sounds.lua, converted to
44100 Hz 16-bit mono wav (Source plays 44100 Hz). With ps2_stereo, clips whose `file` carries the `)` prefix stay stereo.
KH2-derived output: never committed. The wav is written fresh (header only fmt + data), so a `smpl` loop chunk is dropped."""
import os
import wave

import numpy as np

OUT_RATE = 44100
HALF = 16   # sinc lobes each side


def read_wav(path):
    """-> (float32 array (n, channels) in -1..1, rate)"""
    with wave.open(path, "rb") as w:
        ch, sw, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    if sw == 2:
        x = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
    elif sw == 1:
        x = (np.frombuffer(raw, dtype=np.uint8).astype(np.float32) - 128.0) / 128.0
    else:
        raise ValueError(f"{path}: {8 * sw}-bit wav not supported")
    return x.reshape(-1, ch), rate


def resample(x, rate_in, rate_out=OUT_RATE):
    """windowed-sinc (Hann) resampler, x (n, ch) -> (m, ch), m = round(n * rate_out / rate_in)"""
    if rate_in == rate_out or len(x) == 0:
        return x
    n = len(x)
    m = int(round(n * rate_out / rate_in))
    fc = min(1.0, rate_out / rate_in)          # lowpass at the lower Nyquist when downsampling
    half = HALF / fc
    taps = int(np.ceil(half)) * 2
    out = np.zeros((m, x.shape[1]), dtype=np.float32)
    step = rate_in / rate_out
    for a in range(0, m, 2048):
        b = min(m, a + 2048)
        t = np.arange(a, b, dtype=np.float64) * step                 # source position of each output sample
        k0 = np.floor(t).astype(np.int64) - taps // 2 + 1
        k = k0[:, None] + np.arange(taps)[None, :]                   # (chunk, taps)
        d = k - t[:, None]
        wgt = fc * np.sinc(d * fc) * (0.5 + 0.5 * np.cos(np.pi * np.clip(d / half, -1, 1)))
        valid = (k >= 0) & (k < n)
        wgt = np.where(valid, wgt, 0.0)
        kc = np.clip(k, 0, n - 1)
        for c in range(x.shape[1]):
            out[a:b, c] = (x[kc, c] * wgt).sum(axis=1)
    return out


def write_wav(path, x, rate=OUT_RATE):
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(x.shape[1])
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm.tobytes())


def convert(src, dst, keep_stereo):
    x, rate = read_wav(src)
    if x.shape[1] > 1 and not keep_stereo:
        x = x.mean(axis=1, keepdims=True)
    write_wav(dst, resample(x, rate))


def _dst(dst_root, file):
    """addon path `[)]kh2sora/se/se705/020.wav` -> <dst_root>/se/se705/020.wav; None when the path leaves the root"""
    f = file.lstrip(")")
    if not f.startswith("kh2sora/"):
        return None
    rel = f[len("kh2sora/"):]
    if ".." in rel.split("/"):
        return None
    return os.path.join(dst_root, *rel.split("/"))


def write_subset(files, src_root, dst_root, ps2_stereo=False):
    """files = gen/sounds.lua files table; src_root = build folder (src paths are relative to it); dst_root = the addon's
    sound/kh2sora folder. Returns the number of clips written (every key plus every variant)."""
    jobs = []
    for key, e in files.items():
        jobs.append((key, e["src"], e["file"]))
        for s, f in zip(e.get("variants_src", []), e.get("variants", [])):
            jobs.append((key, s, f))
    n = 0
    for key, src, file in jobs:
        dst = _dst(dst_root, file)
        if dst is None:
            raise ValueError(f"sound path {file!r} is outside kh2sora/")
        try:
            convert(os.path.join(src_root, *src.split("/")), dst, ps2_stereo and file.startswith(")"))
        except (ValueError, wave.Error, EOFError) as e:
            raise ValueError(f"sound key {key!r} {file!r} (src {src}): {e}") from e
        n += 1
    return n
