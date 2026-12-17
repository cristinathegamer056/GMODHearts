"""PS2 sound proof (plan Task 12): compare our rendered PS2 sounds with PCSX2 recordings of the same sounds.

  proof.py pick    --recipe <sounds_recipe.json> --list builder/sorabuild/kit/kh2_files_ps2.json
                   --renders <work/sounds> --out <scratch>/proof_list.json
  proof.py extra   --kh2 <work/kh2> --list <proof_list.json> --renders <work/sounds> --out <scratch>/extra
  proof.py compare --renders <work/sounds> --recs <rec dir> --list <proof_list.json> --out <report.md> [--json <f>]
                   [--extra <extra dir>]
  proof.py listen  --json <compare --json> --recs <rec dir> --out <scratch>/listen

LOCAL only (the --out folder is a scratch): the list holds keys only; renders, recordings and the report
never go into git.

<renders> is a build_sounds output dir (mined/kh2_sounds.kh.json + kh2_sfx/<file>); a key's take 0 is its "file",
its random takes (Task 11 follow-up) its "variants". A recording is <recs>/<rec_name(key)>, e.g.
se/se500.win32.scd#35 -> se500_035.wav, voice/us/battle/hb0_sora.win32.scd#3 -> hb0_sora_003.wav (Task 13 writes them).

compare(render, recording): both mixed to mono; the recording must be 48000 Hz (else ValueError, project decision); a
render at another rate (a voice at its disc rate, 22050 Hz) is resampled to 48000 by FFT for the comparison only.
Each is trimmed to its onset (onset_len: first/last sample above SILENCE_DB), aligned (align: FFT cross-correlation,
at most max_lag_s), and corr = the normalised dot product over the overlap.
  ok = |d_len_ms| <= MAX_D_LEN_MS and corr >= MIN_CORR; rms_db_diff (render - recording, over the overlap) is
  reported and flagged (rms_flag) above RMS_FLAG_DB; it is not part of ok.
  loop:   a render with a RIFF smpl loop is [0, loop_end) (Task 11); it is compared over that pass (onset trim at the
          start only) against the same length of the recording from its onset (the recording keeps looping).
          d_len_ms is then 0 unless the recording is shorter than one pass. Marked "loop".
  random: a recording is one play of a random sound, so with variants= every take is compared; the result is the best
          take (an ok take first, then the highest corr), marked "random", with "take" and the per-take numbers
          "takes". It passes when its best take passes.
"""
import argparse
import json
import os
import struct
import sys

import numpy as np

RATE = 48000          # the SPU2 output rate; recordings must be at it (project decision)
SILENCE_DB = -50.0    # GUESS: onset / end threshold, dBFS
MAX_D_LEN_MS = 10.0   # GUESS (spec 6): length tolerance
MIN_CORR = 0.95       # GUESS (spec 6): aligned waveform correlation
RMS_FLAG_DB = 1.0     # GUESS: loudness difference flagged (not part of ok)
MAX_LAG_S = 0.5       # GUESS: alignment search window, s
ENV_FRAME = 240       # GUESS: 5 ms frames for the loudness-envelope correlation (diagnostic, not part of ok)
BAND_EDGES = (63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000)   # octave bands of the band-level check (diagnostic)
BAND_FLOOR_DB = 40.0  # GUESS: bands more than this below the loudest band are not compared

SE729 = "se/se729.win32.scd"
SE729_IDS = range(16, 27)  # spec 5b call 2: se729 ids 16-26 checked against the recordings
# The named minimum (spec 6: 12 SFX, 13 with the T12 guard project decision, over swing, hit, guard, magic, menu, Keyblade, party + 3 voices). Keys are the PC
# recipe names; the evidence for each is in builder/sorabuild/fx/sfxpack.py unless tagged.
NAMED_SFX = (
    ("swing", ("key", "se/se500.win32.scd#35")),        # sfxpack swing1: A300 EX000 frame 1 (combo 1 whoosh)
    ("swing", ("key", "se/se500.win32.scd#36")),        # sfxpack swing2: A301 EX001 frame 1
    ("hit", ("key", "se/se500.win32.scd#0")),           # sfxpack hit: atkp row 126 -> se500#0 (base Keyblade hit)
    ("guard", ("effect", "reflect_1.0")),               # GUESS: Guard itself plays no SE (hit rows 161/162 = -1,
                                                        # sora_dusk recon HELPER_hitfx); Reflect = the guard spell
    ("guard", ("key", "se/se500.win32.scd#10")),        # project decision: the weapon clank of a blocked hit (se000#138 =
                                                        # Reflect above); both are picked
    ("magic", ("effect", "fire_1.0")),
    ("magic", ("effect", "blizzard_1.0")),
    ("magic", ("effect", "thunder_1.0")),
    ("menu", ("system", "cursor")),
    ("menu", ("system", "decide")),
    ("keyblade", ("kbbank", 35)),                       # another Keyblade's bank (lowest of se501..se527): swing1's id
                                                        # (project decision: se500 = Kingdom Key itself, plus se501#35)
    ("party", ("key", "se/se535.win32.scd#34")),        # sfxpack PARTY_WEAPON_SE donald_swing
    ("party", ("key", "se/se560.win32.scd#34")),        # sfxpack PARTY_WEAPON_SE goofy_swing1
)
NAMED_VOICES = ("voice/us/battle/hb0_sora.win32.scd", "voice/us/battle/hb0_donald.win32.scd",
                "voice/us/battle/hb0_goofy.win32.scd")   # each bank's lowest recipe id
KB_BANKS = ["se/se%d.win32.scd" % n for n in range(501, 528)]
# Named keys the GMod recipe does not carry (project decision): the proof renders them itself (`extra`, same renderer as the
# build) so they can still be compared. se500#10 = sfxpack "wall_hit" (an EXTRA of the Dusklight fx chain, left out here).
PROOF_ONLY = ("se/se500.win32.scd#10",)
MIN_RANDOM, MIN_LOOP = 2, 1   # GUESS (spec 6 asks for "random and looping sounds"; these are the minimum counts)


# ------------------------------------------------------------------------------------------------------------ wav

def _chunks(f):
    """[(id, offset of the body, size)] of a RIFF WAVE file"""
    head = f.read(12)
    if len(head) < 12 or head[:4] != b"RIFF" or head[8:12] != b"WAVE":
        raise ValueError("not a RIFF WAVE file")
    out, pos = [], 12
    while True:
        f.seek(pos)
        h = f.read(8)
        if len(h) < 8:
            return out
        cid, size = h[:4], struct.unpack("<I", h[4:])[0]
        out.append((cid, pos + 8, size))
        pos += 8 + size + (size & 1)


def read_wav(path):
    """-> (pcm float64 (n, channels) in [-1, 1), rate, loop (start, end exclusive) or None). PCM 16/24/32-bit or
    float32 (format 1, 3 or extensible)."""
    with open(path, "rb") as f:
        ch = {}
        for cid, off, size in _chunks(f):
            if cid in (b"fmt ", b"data", b"smpl") and cid not in ch:
                f.seek(off)
                ch[cid] = f.read(size)
    if b"fmt " not in ch or b"data" not in ch:
        raise ValueError("%s: no fmt/data chunk" % path)
    tag, nch, rate, _, _, bits = struct.unpack_from("<HHIIHH", ch[b"fmt "])
    if tag == 0xFFFE:
        tag = struct.unpack_from("<H", ch[b"fmt "], 24)[0]
    d = ch[b"data"]
    if tag == 1 and bits == 16:
        x = np.frombuffer(d[:len(d) // 2 * 2], "<i2") / 32768.0
    elif tag == 1 and bits == 24:
        b = np.frombuffer(d[:len(d) // 3 * 3], np.uint8).reshape(-1, 3).astype(np.int32)
        v = b[:, 0] | (b[:, 1] << 8) | (b[:, 2] << 16)
        x = np.where(v >= 1 << 23, v - (1 << 24), v) / float(1 << 23)
    elif tag == 1 and bits == 32:
        x = np.frombuffer(d[:len(d) // 4 * 4], "<i4") / float(1 << 31)
    elif tag == 3 and bits == 32:
        x = np.frombuffer(d[:len(d) // 4 * 4], "<f4").astype(np.float64)
    else:
        raise ValueError("%s: unsupported wav format %d / %d bits" % (path, tag, bits))
    x = x[:len(x) // nch * nch].reshape(-1, nch)
    loop = None
    s = ch.get(b"smpl")
    if s and len(s) >= 60 and struct.unpack_from("<I", s, 28)[0] >= 1:
        start, end = struct.unpack_from("<II", s, 36 + 8)
        loop = (start, end + 1)          # the chunk's end is inclusive (render.write_wav)
    return x, rate, loop


def has_loop(path):
    """True if the wav has a smpl chunk with a loop (reads only the chunk headers and the smpl body)"""
    with open(path, "rb") as f:
        for cid, off, size in _chunks(f):
            if cid == b"smpl" and size >= 60:
                f.seek(off + 28)
                return struct.unpack("<I", f.read(4))[0] >= 1
    return False


def mono(pcm):
    pcm = np.asarray(pcm, dtype=np.float64)
    return pcm if pcm.ndim == 1 else pcm.mean(axis=1)


def resample(x, src, dst):
    """FFT resample (band-limited, periodic assumption) of mono x from src Hz to dst Hz; length round(n*dst/src)"""
    x = np.asarray(x, dtype=np.float64)
    n = len(x)
    if src == dst or n == 0:
        return x.copy()
    m = int(round(n * dst / float(src)))
    spec = np.fft.rfft(x)
    out = np.zeros(m // 2 + 1, dtype=complex)
    k = min(len(spec), len(out))
    out[:k] = spec[:k]
    return np.fft.irfft(out, m) * (m / float(n))


# -------------------------------------------------------------------------------------------------------- compare

def onset_len(pcm, rate):
    """(start, end): first sample above SILENCE_DB (GUESS) and one past the last; (0, 0) if all silent. rate is part
    of the interface (the threshold does not depend on it)."""
    x = np.abs(mono(pcm))
    idx = np.flatnonzero(x > 10 ** (SILENCE_DB / 20.0))
    if not len(idx):
        return 0, 0
    return int(idx[0]), int(idx[-1]) + 1


def align(ref, test, max_lag_s=MAX_LAG_S, rate=RATE):
    """lag with test[n + lag] ~ ref[n] (positive = test later), |lag| <= max_lag_s; FFT cross-correlation, the
    highest positive peak (polarity counts)."""
    a, b = mono(ref), mono(test)
    if not len(a) or not len(b):
        return 0
    n = 1 << int(np.ceil(np.log2(len(a) + len(b))))
    c = np.fft.irfft(np.conj(np.fft.rfft(a, n)) * np.fft.rfft(b, n), n)
    m = int(max_lag_s * rate)
    hi, lo = min(m, len(b) - 1), min(m, len(a) - 1)
    lags = np.concatenate([np.arange(0, hi + 1), np.arange(-lo, 0)])
    vals = np.concatenate([c[:hi + 1], c[n - lo:] if lo else c[:0]])
    return int(lags[int(np.argmax(vals))])


def _db(v):
    return 20 * np.log10(v) if v > 0 else -np.inf


def shape(a, b, rate=RATE):
    """two onset-aligned mono signals -> (env_corr, band_db_max): the correlation of their 5 ms RMS envelopes, and the
    largest |level difference| over the octave bands (BAND_EDGES) within BAND_FLOOR_DB of b's loudest band. High
    env_corr and small band_db_max with a low waveform corr = the same sound, its phase different (decision 0005)"""
    n = min(len(a), len(b)) // ENV_FRAME * ENV_FRAME
    if n < 2 * ENV_FRAME:
        return 0.0, 0.0
    ea = np.sqrt(np.mean(a[:n].reshape(-1, ENV_FRAME) ** 2, axis=1))
    eb = np.sqrt(np.mean(b[:n].reshape(-1, ENV_FRAME) ** 2, axis=1))
    ea, eb = ea - ea.mean(), eb - eb.mean()
    den = np.sqrt(np.dot(ea, ea) * np.dot(eb, eb))
    env = float(np.dot(ea, eb) / den) if den > 0 else 0.0
    fa, fb = np.abs(np.fft.rfft(a[:n])) ** 2, np.abs(np.fft.rfft(b[:n])) ** 2
    fr = np.fft.rfftfreq(n, 1.0 / rate)
    pa, pb = [], []
    for lo, hi in zip(BAND_EDGES[:-1], BAND_EDGES[1:]):
        m = (fr >= lo) & (fr < hi)
        pa.append(fa[m].sum())
        pb.append(fb[m].sum())
    top = max(pb) if pb else 0.0
    diffs = [abs(10 * np.log10(x / y)) for x, y in zip(pa, pb)
             if top > 0 and y > top * 10 ** (-BAND_FLOOR_DB / 10) and x > 0]
    return env, float(max(diffs)) if diffs else 0.0


def play_rate(rate):
    """the rate the SPU2 plays a clip of `rate` Hz at: the pitch register is truncated (DATA measured proof s6: a
    22050 Hz voice plays at 0x759 = 22042.97 Hz; decision 0005). The proof compares a render that is not at 48 kHz as
    played at this rate; the shipped wav keeps its own rate."""
    return (int(rate) * 0x1000 // RATE) * RATE / 4096.0


def _one(render_wav, rec, loop_ok=True):
    """one take against the recording (mono float at RATE). -> dict"""
    pcm, rate, loop = read_wav(render_wav)
    r = mono(pcm)
    is_loop = loop is not None and loop_ok
    if is_loop:
        r = r[:loop[1]]
    if rate != RATE:
        r = resample(r, play_rate(rate), RATE)
    rs, re_ = onset_len(r, RATE)
    xs, xe = onset_len(rec, RATE)
    note = []
    if is_loop:
        r = r[rs:] if re_ else r[:0]
        x = rec[xs:min(len(rec), xs + len(r))] if xe else rec[:0]
    else:
        r, x = r[rs:re_], rec[xs:xe]
    res = {"file": render_wav, "rate": rate, "loop": is_loop,
           "len_ms_render": len(r) * 1000.0 / RATE, "len_ms_rec": len(x) * 1000.0 / RATE}
    res["d_len_ms"] = res["len_ms_rec"] - res["len_ms_render"]
    if not len(r):
        note.append("silent render")
    if not len(x):
        note.append("silent recording")
    if note:
        res.update(lag=0, corr=0.0, rms_db_diff=0.0, rms_flag=False, ok=False, note=", ".join(note), env_corr=0.0,
                   band_db_max=0.0)
        return res
    lag = align(r, x)
    a, b = (r, x[lag:]) if lag >= 0 else (r[-lag:], x)
    n = min(len(a), len(b))
    a, b = a[:n], b[:n]
    den = np.sqrt(np.dot(a, a) * np.dot(b, b))
    corr = float(np.dot(a, b) / den) if den > 0 else 0.0
    ra, rb = np.sqrt(np.mean(a * a)) if n else 0.0, np.sqrt(np.mean(b * b)) if n else 0.0
    diff = float(_db(ra) - _db(rb)) if ra > 0 and rb > 0 else 0.0
    res["env_corr"], res["band_db_max"] = shape(r, x)        # onset-aligned (the corr lag is arbitrary for noise)
    res.update(lag=lag, corr=corr, rms_db_diff=diff, rms_flag=abs(diff) > RMS_FLAG_DB,
               ok=bool(abs(res["d_len_ms"]) <= MAX_D_LEN_MS and corr >= MIN_CORR), note="")
    return res


def compare(render_wav, rec_wav, variants=()):
    """render take 0 (+ its random takes) vs one PCSX2 recording -> dict(len_ms_render, len_ms_rec, d_len_ms, corr,
    rms_db_diff, rms_flag, ok, loop, random, take, takes, lag, note). ValueError if the recording is not 48000 Hz."""
    pcm, rate, _ = read_wav(rec_wav)
    if rate != RATE:
        raise ValueError("%s: recording at %d Hz, the proof needs %d Hz" % (rec_wav, rate, RATE))
    rec = mono(pcm)
    takes = [_one(p, rec) for p in [render_wav] + list(variants)]
    for k, t in enumerate(takes):
        t["take"] = k
    best = max(takes, key=lambda t: (t["ok"], t["corr"]))
    out = dict(best)
    out["random"] = bool(variants)
    out["takes"] = [{f: t[f] for f in ("take", "file", "d_len_ms", "corr", "rms_db_diff", "ok", "env_corr", "band_db_max")}
                    for t in takes]
    return out


# ----------------------------------------------------------------------------------------------------------- pick

def _load(x):
    if isinstance(x, (str, os.PathLike)):
        with open(x, encoding="utf-8") as f:
            return json.load(f)
    return x


def key_order(k):
    rel, i = k.rsplit("#", 1)
    return rel, int(i)


def rec_name(key):
    """the recording's file name of a key: <bank stem>_<NNN>.wav (se/se500.win32.scd#35 -> se500_035.wav)"""
    rel, i = key_order(key)
    return "%s_%03d.wav" % (rel.split("/")[-1].split(".")[0], i)


def _usable(banks):
    def ok(key):
        rel, i = key_order(key)
        b = banks.get(rel)
        if not b or not b.get("proven"):
            return False
        if i in (b.get("excluded_ids") or []):
            return False
        return b.get("max_id") is None or i < b["max_id"]
    return ok


def named(recipe):
    """the named minimum: [(category, key)], 13 SFX then 3 voices. ValueError naming what the recipe lacks."""
    rc = _load(recipe)
    snd = rc["sounds"]
    out, missing = [], []
    for cat, (kind, what) in NAMED_SFX:
        key = None
        if kind == "key":
            key = what
        elif kind == "effect":
            key = ((rc.get("effects") or {}).get(what) or {}).get("sounds", [None])[0]
        elif kind == "system":
            key = ((rc.get("system") or {}).get(what) or {}).get("sound")
        elif kind == "kbbank":
            key = next((b + "#%d" % what for b in KB_BANKS if b + "#%d" % what in snd), None)
        if key is None or (key not in snd and key not in PROOF_ONLY):
            missing.append("%s %s %s" % (cat, kind, what))
        else:
            out.append((cat, key))
    for rel in NAMED_VOICES:
        ids = sorted(key_order(k)[1] for k in snd if key_order(k)[0] == rel)
        if ids:
            out.append(("voice", "%s#%d" % (rel, ids[0])))
        else:
            missing.append("voice %s" % rel)
    if missing:
        raise ValueError("named proof sounds missing from the recipe: " + "; ".join(missing))
    return out


def pick(recipe, list_json, renders=None):
    """the proof list (keys, sorted): each proven bank's lowest usable recipe id, se729 ids 16-26 the recipe uses, the
    named minimum (13 SFX + 3 voices). With renders (a build_sounds dir): also at least MIN_LOOP looping sound (its
    wav has a smpl loop) and MIN_RANDOM random sounds (with variants). ValueError when a requirement cannot be met."""
    rc, lst = _load(recipe), _load(list_json)
    usable = _usable(lst["banks"])
    keys = [k for k in rc["sounds"] if usable(k)]
    pickset = set()
    lowest = {}
    for k in keys:
        rel, i = key_order(k)
        if rel not in lowest or i < lowest[rel]:
            lowest[rel] = i
    pickset.update("%s#%d" % (rel, i) for rel, i in lowest.items())
    pickset.update(k for k in keys if key_order(k)[0] == SE729 and key_order(k)[1] in SE729_IDS)
    bad = []
    for cat, k in named(rc):
        if usable(k):
            pickset.add(k)
        else:
            bad.append("%s %s (unproven bank or absent id)" % (cat, k))
    if bad:
        raise ValueError("named proof sounds not on the PS2 path: " + "; ".join(bad))
    if renders is not None:
        tab = _load(os.path.join(renders, "mined", "kh2_sounds.kh.json"))["sounds"]
        cand = sorted((k for k in keys if k in tab), key=key_order)
        rnd = [k for k in cand if tab[k].get("variants")]
        wav = {k: os.path.join(renders, "kh2_sfx", *tab[k]["file"].split("/")) for k in cand}
        loops = [k for k in cand if os.path.isfile(wav[k]) and has_loop(wav[k])]
        for want, pool, what in ((MIN_RANDOM, rnd, "random"), (MIN_LOOP, loops, "looping")):
            if len(pool) < want:
                raise ValueError("renders have %d %s sounds, the proof needs %d" % (len(pool), what, want))
            have = [k for k in pool if k in pickset]
            for k in pool:
                if len(have) >= want:
                    break
                if k not in pickset:
                    pickset.add(k)
                    have.append(k)
    return sorted(pickset, key=key_order)


# --------------------------------------------------------------------------------------------------------- listen

def _write16(path, x, rate=RATE):
    import wave
    pcm = np.clip(np.round(np.asarray(x, dtype=np.float64) * 32768.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1 if pcm.ndim == 1 else pcm.shape[1])
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm.tobytes())


def listen_pair(render_wav, rec_wav, out_ours, out_rec, rec_len=None):
    """the user's listening pair: the recording copied as is; ours (the compared take) at 48 kHz (resampled only when its
    rate differs; channels kept), a looping render repeated over its loop to the recording's length"""
    import shutil
    shutil.copyfile(rec_wav, out_rec)
    pcm, rate, loop = read_wav(render_wav)
    if loop is not None:
        want = rec_len if rec_len is not None else len(pcm)
        body = pcm[:loop[1]]
        parts = [body]
        n = len(body)
        while n < want and loop[1] > loop[0]:
            parts.append(pcm[loop[0]:loop[1]])
            n += loop[1] - loop[0]
        pcm = np.concatenate(parts)[:max(want, loop[1])]
    if rate != RATE:
        pcm = np.stack([resample(pcm[:, c], rate, RATE) for c in range(pcm.shape[1])], axis=1)
    _write16(out_ours, pcm)


def listen(results, recs, out):
    """results: compare --json rows. Writes <stem>__pcsx2.wav / <stem>__ours.wav per compared key + index.md"""
    os.makedirs(out, exist_ok=True)
    lines = ["# PS2 sound proof: listening pairs (LOCAL, not in git)", "",
             "Each key: `<name>__pcsx2.wav` = the PCSX2 recording (dry, 48 kHz), `<name>__ours.wav` = our render (the "
             "take the comparison picked; voices resampled to 48 kHz for the pair only; a loop repeated to the "
             "recording's length). Numbers: d_len = recording - ours (ms), corr = aligned correlation, rms = ours - "
             "recording (dB), env = loudness-envelope correlation, band = largest octave-band level difference (dB). "
             "\"seeded\" = our render from the random state the game had for this recording.", "",
             "| # | key | files | kind | d_len ms | corr | rms dB | env | band dB | proof | your verdict |",
             "|---|---|---|---|---|---|---|---|---|---|---|"]
    for n, row in enumerate(results, 1):
        k, r, why = row["key"], row["result"], row["why"]
        stem = rec_name(k)[:-4]
        if r is None:
            lines.append("| %d | %s | - | | | | | | | FAIL: %s | |" % (n, k, why))
            continue
        rec = os.path.join(recs, rec_name(k))
        rl = len(read_wav(rec)[0])
        listen_pair(r["file"], rec, os.path.join(out, stem + "__ours.wav"), os.path.join(out, stem + "__pcsx2.wav"),
                    rec_len=rl)
        take = "seeded" if r.get("take") == r.get("seeded_take") else "take %d" % r.get("take", 0)
        kind = ", ".join(x for x, on in (("random " + take, r.get("random")), ("loop", r.get("loop"))) if on) or "one-shot"
        lines.append("| %d | %s | %s__pcsx2 / %s__ours | %s | %.1f | %.4f | %+.2f | %.3f | %.1f | %s | |" % (
            n, k, stem, stem, kind, r["d_len_ms"], r["corr"], r["rms_db_diff"], r.get("env_corr", 0.0),
            r.get("band_db_max", 0.0), "ok" if r["ok"] else "FAIL"))
    with open(os.path.join(out, "index.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    return len(results)


# ------------------------------------------------------------------------------------------------------------ cli

def _f(v, fmt="%.1f"):
    return fmt % v if isinstance(v, (int, float)) else str(v)


def render_extra(kh2, keys, renders, out, log=print, rec_log=None):
    """Render the proof keys that are not in the build's sounds table (PROOF_ONLY) with the build's own renderer into a
    renders-shaped dir <out> (mined/kh2_sounds.kh.json + kh2_sfx). -> {key: file or error text}
    rec_log: recproof's rec_log.json. Every sound that draws from the driver's random generator is also rendered from
    the generator state the game had right before the recorded request ("rng"), as <file>_seeded.wav (table field
    "seeded"): compare then also checks the take the game played (the build's own takes start from the fixed seed)."""
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "sorabuild", "sounds",
                                    "mine"))
    import ps2snd
    from ps2 import render
    from ps2.seb import SebError
    from ps2 import seb as seb_mod
    tab = _load(os.path.join(renders, "mined", "kh2_sounds.kh.json"))["sounds"]
    states = {}
    if rec_log:
        for key, row in _load(rec_log).items():          # {key: row}
            if row.get("rng"):
                states[key] = int(row["rng"], 16)
    cache = ps2snd.Ps2Cache(kh2, log=lambda m: None)
    got, res = {}, {}
    for k in keys:
        if k in states and k.startswith("se/"):
            rel, i = key_order(k)
            _, bank = cache.get(rel)
            if bank is not None and bank.kind == "se" and bank.playable(i):
                try:
                    r = render.render_sound(bank.seb, cache.sound_wds(rel, i), i, k, rng=seb_mod.Rng(states[k]))
                except SebError as e:
                    r = None
                    log("proof extra: %s seeded render failed: %s" % (k, e))
                if r is not None and r.draws:
                    name = "%s/%03d_seeded.wav" % (rel[:-len(".win32.scd")], i)
                    dst = os.path.join(out, "kh2_sfx", *name.split("/"))
                    os.makedirs(os.path.dirname(dst), exist_ok=True)
                    render.write_wav(dst, r.pcm, loop=(r.loop_start, r.loop_end) if r.loops else None)
                    got.setdefault(k, {})["seeded"] = name
                    log("proof extra: %s seeded %08x (%d draws) -> %s" % (k, states[k], r.draws, name))
        if k in tab:
            continue
        rel, i = key_order(k)
        _, bank = cache.get(rel)
        if bank is None or bank.kind != "se" or not bank.playable(i):
            res[k] = "error: not a playable PS2 sound effect"
            continue
        try:
            takes = render.render_takes(bank.seb, cache.sound_wds(rel, i), i, k)
        except SebError as e:
            res[k] = "error: %s" % e
            continue
        f = "%s/%03d.wav" % (rel[:-len(".win32.scd")], i)
        rec = {"file": f}
        for n, t in enumerate(takes):
            name = f if n == 0 else "%s_v%d.wav" % (f[:-4], n)
            dst = os.path.join(out, "kh2_sfx", *name.split("/"))
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            render.write_wav(dst, t.pcm, loop=(t.loop_start, t.loop_end) if t.loops else None)
            if n:
                rec.setdefault("variants", []).append(name)
        got.setdefault(k, {}).update(rec)
        res[k] = f
        log("proof extra: %s -> %s (%d take%s)" % (k, f, len(takes), "s" if len(takes) > 1 else ""))
    os.makedirs(os.path.join(out, "mined"), exist_ok=True)
    with open(os.path.join(out, "mined", "kh2_sounds.kh.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"sounds": got}, f, indent=1)
    return res


def run_compare(renders, recs, keys, extra=None):
    """-> [(key, result dict or None, why)]. extra: a render_extra dir for keys the build's table lacks"""
    tab = _load(os.path.join(renders, "mined", "kh2_sounds.kh.json"))["sounds"]
    xtab = _load(os.path.join(extra, "mined", "kh2_sounds.kh.json"))["sounds"] if extra else {}
    rows = []
    for k in keys:
        src, t = (extra, xtab) if k not in tab and "file" in (xtab.get(k) or {}) else (renders, tab)
        if k not in t:
            rows.append((k, None, "not rendered (not in the sounds table)"))
            continue
        rec = os.path.join(recs, rec_name(k))
        if not os.path.isfile(rec):
            rows.append((k, None, "not recorded (%s missing)" % rec_name(k)))
            continue
        sfx = os.path.join(src, "kh2_sfx")
        take0 = os.path.join(sfx, *t[k]["file"].split("/"))
        if not os.path.isfile(take0):
            rows.append((k, None, "not rendered (%s missing)" % t[k]["file"]))
            continue
        var = [os.path.join(sfx, *v.split("/")) for v in t[k].get("variants") or []]
        seeded = (xtab.get(k) or {}).get("seeded")
        if seeded:
            var.append(os.path.join(extra, "kh2_sfx", *seeded.split("/")))
        try:
            r = compare(take0, rec, variants=var)
            if seeded:
                r["seeded_take"] = len(var)
                r["random"] = True
            rows.append((k, r, ""))
        except ValueError as e:      # a bad recording / render (wrong rate, not a wav): this key fails, the rest run
            rows.append((k, None, "error: %s" % e))
    return rows


def report(rows):
    n_ok = sum(1 for _, r, _ in rows if r and r["ok"])
    out = ["# PS2 sound proof report (LOCAL, not in git)", "",
           "%d of %d ok. Pass: |d_len| <= %g ms and corr >= %g (GUESS); rms diff (render - recording) flagged above "
           "%g dB, not part of ok; onset threshold %g dBFS (GUESS)." % (n_ok, len(rows), MAX_D_LEN_MS, MIN_CORR,
                                                                         RMS_FLAG_DB, SILENCE_DB), "",
           "env corr = correlation of the 5 ms loudness envelopes; band dB = the largest octave-band level difference "
           "(diagnostics, not part of ok).", "",
           "| key | kind | len render ms | len rec ms | d_len ms | corr | rms diff dB | env corr | band dB | ok | note |",
           "|---|---|---|---|---|---|---|---|---|---|---|"]
    for k, r, why in rows:
        if r is None:
            out.append("| %s | | | | | | | | | FAIL | %s |" % (k, why))
            continue
        kind = ", ".join(x for x, on in (("random", r["random"]), ("loop", r["loop"])) if on) or "one-shot"
        note = [r["note"]] if r["note"] else []
        if r["random"]:
            st = r.get("seeded_take")
            note.append("best take %s; takes: %s" % ("seeded" if r["take"] == st else r["take"], "; ".join(
                "%s corr %.4f d_len %.1f %s" % ("seeded" if t["take"] == st else t["take"], t["corr"], t["d_len_ms"],
                                                "ok" if t["ok"] else "fail") for t in r["takes"])))
        out.append("| %s | %s | %s | %s | %s | %s | %s%s | %s | %s | %s | %s |" % (
            k, kind, _f(r["len_ms_render"]), _f(r["len_ms_rec"]), _f(r["d_len_ms"]), _f(r["corr"], "%.4f"),
            _f(r["rms_db_diff"], "%.2f"), " FLAG" if r["rms_flag"] else "", _f(r.get("env_corr", 0.0), "%.3f"),
            _f(r.get("band_db_max", 0.0), "%.1f"), "ok" if r["ok"] else "FAIL",
            " / ".join(note)))
    return "\n".join(out) + "\n", n_ok == len(rows) and bool(rows)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("pick")
    p.add_argument("--recipe", required=True)
    p.add_argument("--list", required=True, help="builder/sorabuild/kit/kh2_files_ps2.json")
    p.add_argument("--renders", required=True, help="a --ps2-sfx build_sounds dir (loops / random sounds)")
    p.add_argument("--out", required=True)
    c = sub.add_parser("compare")
    c.add_argument("--renders", required=True)
    c.add_argument("--recs", required=True)
    c.add_argument("--list", required=True, help="proof_list.json")
    c.add_argument("--out", required=True, help="report.md")
    c.add_argument("--json", help="also write the full results as json")
    c.add_argument("--extra", help="a `proof.py extra` dir: renders of proof keys the build's table lacks")
    x = sub.add_parser("extra")
    x.add_argument("--kh2", required=True, help="the PS2 extract (<Work>/kh2)")
    x.add_argument("--list", required=True, help="proof_list.json")
    x.add_argument("--renders", required=True)
    x.add_argument("--out", required=True)
    x.add_argument("--rec-log", help="recproof's rec_log.json: also render each random sound from the recorded state")
    li = sub.add_parser("listen")
    li.add_argument("--json", required=True, help="compare --json output")
    li.add_argument("--recs", required=True)
    li.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    if a.cmd == "listen":
        n = listen(_load(a.json), a.recs, a.out)
        print("proof listen: %d keys -> %s" % (n, a.out))
        return 0
    if a.cmd == "extra":
        res = render_extra(a.kh2, _load(a.list), a.renders, a.out, rec_log=a.rec_log)
        bad = [k for k, v in res.items() if v.startswith("error")]
        for k in bad:
            print("proof extra: %s %s" % (k, res[k]), file=sys.stderr)
        print("proof extra: %d rendered, %d failed -> %s" % (len(res) - len(bad), len(bad), a.out))
        return 1 if bad else 0
    if a.cmd == "pick":
        try:
            keys = pick(a.recipe, a.list, renders=a.renders)
        except ValueError as e:
            print("proof pick: %s" % e, file=sys.stderr)
            return 2
        os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
        with open(a.out, "w", encoding="utf-8", newline="\n") as f:
            json.dump(keys, f, indent=1)
        print("proof pick: %d keys over %d banks -> %s" % (len(keys), len({key_order(k)[0] for k in keys}), a.out))
        return 0
    keys = _load(a.list)
    rows = run_compare(a.renders, a.recs, keys, extra=a.extra)
    text, all_ok = report(rows)
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    with open(a.out, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    if a.json:
        with open(a.json, "w", encoding="utf-8", newline="\n") as f:
            json.dump([{"key": k, "result": r, "why": w} for k, r, w in rows], f, indent=1)
    n_ok = sum(1 for _, r, _ in rows if r and r["ok"])
    print("proof compare: %d of %d ok -> %s" % (n_ok, len(rows), a.out))
    return 0 if all_ok else 1


if __name__ == "__main__":
    sys.exit(main())
