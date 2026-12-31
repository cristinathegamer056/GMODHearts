#!/usr/bin/env python3
"""sorabuild "sounds": recipe -> the sound inputs of the sfx tools, from the player's OWN KH2 SCD files.

  python -E -P build_sounds.py --recipe <work/sounds_recipe.json> --kh2 <KH2 extract> --out <work/sounds>
         [--jobs N] [--vgmstream <vgmstream-cli.exe>] [--only-adpcm]

Writes the tree that fx/sndsrc.py reads (same layout as the old PHH cache, only what we use):
  mined/kh2_sounds.kh.json   the recipe's sounds/actors/effects/system (numbers and names only)
  bdx/motions.kh.json        the two mset trigger tables chickfx / stitchfx read
  kh2_hud.json               font + icon advance widths for hudbake
  kh2_sfx/<se|voice>/...wav  every sound of the recipe, decoded from <kh2>/<recipe sound .scd>

Codecs: "adpcm" (Microsoft ADPCM, SCD codec 12) is decoded here with fx/mkextra.py (bit-exact to vgmstream).
"vorbis" (SCD codec 6, the Sora/Donald/Goofy battle voices) needs vgmstream-cli (--vgmstream, or on PATH, or
<tools>/sounds/bin/vgmstream-cli[.exe] from fetch_vgmstream.py; exe sha256 pinned in VGM_KNOWN).  If it is missing the run says
"vorbis voices: vgmstream-cli missing" and exits with an error (the old --vorbis-fallback <PHH cache> option was removed in s163).
PS2 source (plan Task 6; recipe mined from a PS2 extract, sounds/mine/ps2snd.py):
  "ps2vag"  a voice: the clip (slot "stream") of the IopVoice bank in "scd" (a .vsb, or the BAR type-34 entry of an .a.us)
            is written to <out>.ps2vag/<bank>/NNN.vag and decoded by the pinned vgmstream-cli at its own disc rate (no
            resampling), then the SPU2 Gaussian interpolation's tone (VOICE_GAUSS), VOICE_GAIN and the output
            high-pass (VOICE_HP_A48; DATA measured, plan Task 13 decision 0005); the .vag dir is removed.
  "ps2seb"  a sound effect: with --ps2-sfx rendered by builder/ps2/render.py (plan Task 11: the SEB sequence on our SPU2
            model, 48 kHz stereo, dry, a fresh driver random generator per sound), one pool task per bank; prints
            "ps2 sound effects: N rendered (S s)" and one "ps2 loop <key>: ..." line per looping sound (window, seam).
            A looping sound's wav is [0, loop end) with a RIFF smpl loop over its window; its "loop" flag in
            mined/kh2_sounds.kh.json follows the PC rule (keeps_loop), the flag from
            ps2snd.loop_flag_from_render (P3: the miner never parses an SE body). Without --ps2-sfx the run says
            "ps2 sound effects: N skipped (--ps2-sfx off)" and writes no wav for them.
"""
import argparse
import hashlib
import json
import multiprocessing
import os
import re
import shutil
import struct
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)     # sorabuild starts this with -P: the script's own folder is not in the path
sys.path.insert(0, os.path.join(HERE, "..", "fx"))
sys.path.insert(0, os.path.join(HERE, ".."))
import mkextra  # noqa: E402  (our own ADPCM decoder)
import pesig    # noqa: E402  (s201: the pin also matches the exe with an Authenticode signature added, e.g. by Melty)

# DATA measured proof s6 (plan Task 13, decision 0005): the 14 proof voices recorded from the reference copy (driver
# voice route, volume 0x3fff) are 6.8 .. 11.5 dB below vgmstream's decode, median 9.8 dB -> gain 10^(-9.8/20). The spread (+-2.4 dB around
# the median) is not explained; decision 0005 lists it.
VOICE_GAIN = 0.3236
# D-BOSS-499. The spread is the clip's own volume: the low 7 bits of the u32 (big-endian) at +0x1C of its VAG header (DATA: against the 14 recordings it leaves 0.05 dB of the +-2.4).
# FIGHT: what the PS2 plays these bosses' lines at above that, against the song (FOOTAGE PS2 longplay parts 12, 16, 17: 90 lines of Xaldin, 115 of Xigbar, 173 of Saix; as far over it as the PC build is over
# the HD version, measured the same way in the game. 4.65, taken from Sephiroth's lines alone, stood 1.5 to 2.1 dB too high).
# For the four new bosses; everybody else's lines stay as they were heard and accepted (decision 0005).
VOICE_OWN = 0.327 / 85          # the gain for a volume of 1 (the recordings: 85 needs 0.327)
VOICE_FIGHT = 10 ** (2.65 / 20)
VOICE_OWN_BANKS = ("n_berserker", "n_dragoon", "n_sniper", "n_larxene")
# DATA measured proof s6: the recordings' DC blocker, as builder/ps2/render.py HP_A (0.995 at 48 kHz), scaled to the
# clip's own rate (a = 0.995 ** (48000 / rate)): genie#9 corr 0.9976 -> 0.9999, micky#0 0.9981 -> 1.0000, none worse
# by more than 0.005.
VOICE_HP_A48 = 0.995
# The SPU2 plays a voice through its Gaussian interpolation (PUBLIC psx-spx "SPU Interpolation"), which
# vgmstream's decode skips: applied as a fixed FIR at the clip's own rate with the
# kernel's response at the clip's pitch register (builder/ps2/pitch.py gauss_fir). DATA measured proof s6: before it the
# 22050 Hz voices were +2.1 .. +5.2 dB at 4-8 kHz and +5.6 .. +9.9 dB at 8-16 kHz over their recording; after it
# every voice's octave bands sit within 0.6 dB of its own level offset (decision 0005).
VOICE_GAUSS = True


def scd_audio_streams(d):
    """[(stream index, codec)] of the playable audio streams (SCD codec 12 = MS ADPCM, 6 = Ogg Vorbis) in table order =
    vgmstream's subsong numbering (subsong N = the N-th such stream; empty slots and other codecs are skipped; proven by the
    bit-exact compare in recon/S156_HELPER_SOUNDS.md)."""
    hs = struct.unpack_from("<H", d, 0x0E)[0]
    _nsnd, _ntrk, naud, _, _otrk, oaud = struct.unpack_from("<HHHHII", d, hs)   # the audio table has its own count (n_roxas: 30 sounds, 37 streams)
    offs = struct.unpack_from("<%dI" % naud, d, oaud)
    out = []
    for i, o in enumerate(offs):
        if o:
            codec = struct.unpack_from("<I", d, o + 12)[0]
            if codec in (6, 12):
                out.append((i, codec))
    return out


# s157: only this build is proven to give the PHH-identical voices (133/133 byte-identical); fetch_vgmstream.py pins its zip
VGM_KNOWN = {"29df08c557ada8269c92a6abfe3886ad2f65849b0b26ba78a0819b363bbc5b85": "r2117 win64 vgmstream-cli.exe",
             # (s280) official r2117 vgmstream-linux.zip (zip sha256 2f98c77f...) static vgmstream-cli
             "2b05458f470ac6e051848e08cbd6d31a074e1808a648e2c6007418ad4242fc58": "r2117 linux vgmstream-cli",
             # our own r2117 for the Steam Deck kit (tools/deck/mkvgmstream.sh: Vorbis alone, musl): 2,835 of 2,835 PC sounds the same as with the one above
             "0cfbfa3d490b65af1b6e742280e80015e0a40ae9b65705a196f2cb884d42d2f0": "r2117 vgmstream-cli of GMODHearts' Steam Deck kit"}


def find_vgmstream(arg, any_build=False):
    """--vgmstream path, else sounds/bin/ (fetch_vgmstream.py). No PATH search: an unpinned build is refused unless
    --vgmstream-any (dev, e.g. a Linux build on the Deck until its hash is pinned). (s201) The pinned exe with an Authenticode
    signature added (Melty signs a mod's native files at install) is the pinned build too: pesig rebuilds the unsigned bytes."""
    for c in (arg, os.path.join(HERE, "bin", "vgmstream-cli.exe"), os.path.join(HERE, "bin", "vgmstream-cli")):
        if c and os.path.isfile(c):
            sha = hashlib.sha256(open(c, "rb").read()).hexdigest()
            hit = next(((k, how) for k in VGM_KNOWN for how in [pesig.matches(c, k)] if how), None)
            if hit:
                print("vgmstream-cli: %s (%s, pinned build%s)" % (c, VGM_KNOWN[hit[0]], ", signed" if hit[1] == "signed" else ""),
                      flush=True)
            elif any_build:
                print("vgmstream-cli: %s UNPINNED build (sha256 %s, --vgmstream-any)" % (c, sha), flush=True)
            else:
                raise SystemExit("vgmstream-cli %s is not the pinned build (sha256 %s); run sounds/fetch_vgmstream.py "
                                 "or pass --vgmstream-any" % (c, sha))
            return c
    return None


def decode_vorbis(vgm, scd, subsong, out):
    """vgmstream-cli -s <subsong> -o <wav> <scd>   (subsong is 1-based)"""
    os.makedirs(os.path.dirname(out), exist_ok=True)
    r = subprocess.run([vgm, "-s", str(subsong), "-o", out, scd], capture_output=True)
    if r.returncode or not os.path.exists(out):
        raise SystemExit("vgmstream-cli failed on %s subsong %d: %s" % (scd, subsong, r.stderr[-300:]))


def ps2_vag(kh2, src, slot):
    """the VAGp clip of slot `slot` of a PS2 IopVoice bank: a .vsb file or the BAR type-34 entry of an .a.us"""
    _ps2_path()
    from ps2.seb import bar_entry
    from ps2.vsb import Vsb
    with open(os.path.join(kh2, src), "rb") as f:
        d = f.read()
    if d[:4] == b"BAR\x01":
        d = bar_entry(d, 34)
        if d is None:
            raise SystemExit("%s: no BAR type-34 (voice bank) entry" % src)
    clip = Vsb(d).clip(slot)
    if clip is None or clip[:4] != b"VAGp":
        raise SystemExit("%s: slot %d has no VAGp clip" % (src, slot))
    return clip


def _ps2_path():
    """builder/ on sys.path once (the ps2 package)"""
    b = os.path.normpath(os.path.join(HERE, "..", ".."))
    if b not in sys.path:
        sys.path.insert(0, b)


def voice_post(path, gain=1.0, hp_a48=None, gauss=False):
    """a 16-bit PCM wav in place, one float pass then one round + clip to int16 (header and rate kept):
    gauss = the SPU2 Gaussian interpolation's tone at the rate's pitch register (pitch.gauss_fir, zero phase, length
    kept, also for a clip shorter than the FIR); hp_a48 = the first-order high-pass y[n] = x[n] - x[n-1] + a y[n-1]
    per channel, a = hp_a48 ** (48000 / rate); then x gain"""
    import wave
    import numpy as np
    _ps2_path()
    from ps2 import pitch, render
    with wave.open(path, "rb") as w:
        par = w.getparams()
        raw = w.readframes(par.nframes)
    if par.sampwidth != 2:
        raise SystemExit("%s: voice processing needs 16-bit PCM, got %d bytes per sample" % (path, par.sampwidth))
    y = np.frombuffer(raw, dtype="<i2").astype(np.float64).reshape(-1, par.nchannels)
    if gauss and len(y):
        h = pitch.gauss_fir(pitch.voice_pitch(par.framerate))
        c = len(h) // 2
        y = np.stack([np.convolve(y[:, k], h, "full")[c:c + len(y)] for k in range(par.nchannels)], axis=1)
    if hp_a48 is not None and hp_a48 < 1.0:
        y = render._highpass(y, hp_a48 ** (48000.0 / par.framerate))
    y = np.clip(np.round(y * gain), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setparams(par)
        w.writeframes(y.tobytes())


def gauss_wav(path):
    """the SPU2 Gaussian interpolation's tone alone (voice_post)"""
    voice_post(path, gauss=True)


def scale_wav(path, gain, hp_a48=None):
    """gain (and the high-pass) alone (voice_post)"""
    voice_post(path, gain, hp_a48)


def voice_gain(rel, vag):
    """the gain of one PS2 voice clip (its path below the sounds' root, its VAG)"""
    own = struct.unpack_from(">I", vag, 0x1C)[0] & 0x7F
    if own and os.path.basename(os.path.dirname(rel)) in VOICE_OWN_BANKS:
        return own * VOICE_OWN * VOICE_FIGHT
    return VOICE_GAIN


def decode_ps2vag(vgm, kh2, items, vagdir):
    """[(scd, stream, dst, file)] PS2 voices -> wavs through vgmstream-cli (the clip's own rate), then voice_gain"""
    for src, slot, dst, rel in items:
        vag = os.path.join(vagdir, os.path.dirname(rel), os.path.basename(rel)[:-4] + ".vag")
        os.makedirs(os.path.dirname(vag), exist_ok=True)
        clip = ps2_vag(kh2, src, slot)
        with open(vag, "wb") as f:
            f.write(clip)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        r = subprocess.run([vgm, "-o", dst, vag], capture_output=True)
        if r.returncode or not os.path.exists(dst):
            raise SystemExit("vgmstream-cli failed on %s slot %d: %s" % (src, slot, r.stderr[-300:]))
        voice_post(dst, voice_gain(rel, clip), VOICE_HP_A48, VOICE_GAUSS)


def _job(task):
    """one SCD: [(stream, out)] all ADPCM -> wavs (runs in a worker process)"""
    scd, items = task
    d = open(scd, "rb").read()
    for stream, out in items:
        ch, rate, ba, coefs, data = mkextra.scd_stream(scd, stream, d)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        mkextra.write_wav(out, ch, rate, mkextra.decode_msadpcm(ch, ba, coefs, data))
    return len(items)


def _tracks_job(task):
    """some sounds of one bank: (its path, [(key, record)], out) -> their wavs (runs in a worker process). -> [(key, channels, gain, number of takes)]"""
    import numpy as np

    import scdtracks
    scd, items, out = task
    with open(scd, "rb") as f:
        bank = f.read()
    done = []
    for key, v in items:
        plays, gain = scdtracks.takes(bank, int(key.split("#")[1]), v.get("long") or scdtracks.around(bank, int(key.split("#")[1])))
        dst = os.path.join(out, "kh2_sfx", v["file"])
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        clear_takes(dst)
        for k, x in enumerate(plays):
            pcm = np.round(x * 32767).astype("<i2")
            mkextra.write_wav(dst if k == 0 else "%s_v%d.wav" % (dst[:-4], k), x.shape[1], scdtracks.RATE, pcm.tobytes())
        done.append((key, plays[0].shape[1], gain, len(plays)))
    return done


def play_tracks(kh2, sounds, out, snd, jobs=1):
    """the sounds of codec "scdtracks" (mine_sounds.TRACK_BANKS) -> their wavs, their takes and volumes in the table snd; -> how many"""
    by, tasks, n = {}, [], 0
    for key, v in sounds.items():
        if v["codec"] == "scdtracks":
            by.setdefault(v["scd"], []).append((key, v))
    for scd, items in sorted(by.items()):
        tasks += [(os.path.join(kh2, scd), items[a:a + TRACKS_AT_ONCE], out) for a in range(0, len(items), TRACKS_AT_ONCE)]

    def tell(done):
        for key, channels, gain, plays in done:
            v = sounds[key]
            snd[key].update(channels=channels, volume=round(v["volume"] * gain, 4))
            if plays > 1:
                snd[key]["variants"] = ["%s_v%d.wav" % (v["file"][:-4], k) for k in range(1, plays)]
        return len(done)
    jobs = min(jobs, len(tasks))
    if jobs > 1:
        with multiprocessing.Pool(jobs) as pool:
            for done in _answers(pool.imap_unordered(_tracks_job, tasks), len(tasks)):
                n += tell(done)
    else:
        for t in tasks:
            n += tell(_tracks_job(t))
    return n


TRACKS_AT_ONCE = 8     # sounds a worker process gets at a time


def _ps2_job(task):
    """one PS2 SE bank: [(key, id, dst, file, s)] -> wavs (runs in a worker process). -> [(key, info or None, error)]
    A sound that draws from the driver random generator gets up to render.VARIANT_TAKES takes (follow-up project decision):
    take 0 at its own name, take k at <NNN>_v<k>.wav beside it (info["variants"] = those files, kh2_sfx-relative).
    kh2_sfx is never cleared, so every old <NNN>_v<k>.wav of a sound is removed before its takes are written (a rebuild
    that makes fewer or no takes leaves no stale take behind). s = mine_sounds.LONG's length of an endless sound, else 0."""
    kh2, rel, items = task
    _ps2_path()
    sys.path.insert(0, os.path.join(HERE, "mine"))
    import ps2snd
    from ps2 import render
    from ps2.seb import SebError
    cache = ps2snd.Ps2Cache(kh2, log=lambda m: None)
    _, bank = cache.get(rel)
    out = []
    for key, idx, dst, rf, long in items:
        t0 = time.time()
        try:
            takes = render.render_takes(bank.seb, cache.sound_wds(rel, idx), idx, key, endless=long)
            r = takes[0]
            flag = ps2snd.loop_flag_from_render(bank.seb.raw(idx), key)
            if flag != (r.loops or long > 0):
                raise SebError("%s: loop flag %s but the render says %s" % (key, flag, r.loops))
        except SebError as e:
            out.append((key, None, str(e)))
            continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        clear_takes(dst)
        render.write_wav(dst, r.pcm, loop=(r.loop_start, r.loop_end) if r.loops else None)
        variants, vbytes = [], 0
        for k, t in enumerate(takes[1:], 1):
            vf = "%s_v%d.wav" % (rf[:-4], k)
            vd = "%s_v%d.wav" % (dst[:-4], k)
            render.write_wav(vd, t.pcm, loop=(t.loop_start, t.loop_end) if t.loops else None)
            variants.append(vf)
            vbytes += os.path.getsize(vd)
        out.append((key, {"loops": r.loops, "start": r.loop_start, "end": r.loop_end, "exact": r.loop_exact,
                          "why": r.loop_why, "seam": r.seam, "samples": len(r.pcm), "draws": r.draws,
                          "variants": variants, "vbytes": vbytes, "secs": time.time() - t0}, None))
    return out


def keeps_loop(key, sys_keys):
    """does a rendered looping sound keep its "loop" mark: the PC miner's rule (mine_sounds.py: system sounds, a boss's own banks)"""
    import mine_sounds
    return key in sys_keys or not mine_sounds.LOOP_ONLY_SYSTEM or key.split("#")[0] in mine_sounds.RUNTIME_BANKS


def clear_takes(dst):
    """remove the old random takes <NNN>_v<k>.wav beside dst (<NNN>.wav); -> how many"""
    d, stem = os.path.split(dst[:-4])
    pat = re.compile(re.escape(stem) + r"_v[0-9]+\.wav\Z", re.I)
    n = 0
    for f in os.listdir(d):
        if pat.match(f):
            os.remove(os.path.join(d, f))
            n += 1
    return n


def _answers(it, n, wait=600):
    """the n results of a Pool's iterator; stops the build when none comes for `wait` s (a process Windows killed never answers)"""
    for _ in range(n):
        try:
            yield it.next(timeout=wait)
        except multiprocessing.TimeoutError:
            raise SystemExit("sounds: no answer from a build process for %d s (too little memory?)" % wait)


def render_ps2seb(kh2, keys, recipe_sounds, out, jobs):
    """--ps2-sfx: render every ps2seb sound; -> {key: info}. Exits listing every sound that failed."""
    by_bank = {}
    for key in keys:
        rel, idx = key.split("#")
        f = recipe_sounds[key]["file"]
        by_bank.setdefault(rel, []).append((key, int(idx), os.path.join(out, "kh2_sfx", f), f, recipe_sounds[key].get("long", 0)))
    tasks = sorted(((kh2, rel, items) for rel, items in by_bank.items()), key=lambda t: -len(t[2]))
    res = []
    jobs = max(1, min(jobs, len(tasks)))
    if jobs > 1:
        with multiprocessing.Pool(jobs) as pool:
            for r in _answers(pool.imap_unordered(_ps2_job, tasks), len(tasks)):
                res += r
    else:
        for t in tasks:
            res += _ps2_job(t)
    bad = sorted(e for _, _, e in res if e)
    if bad:
        raise SystemExit("ps2 sound effects: %d of %d failed:%s" % (len(bad), len(res), "".join("\n  " + e for e in bad)))
    return {k: i for k, i, _ in res}


def write_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(obj, f, separators=(",", ":"))  # key order is part of the data (pack order)
    os.replace(tmp, path)


def check_scds(kh2, want):
    """The recipe's stream numbers are only right for the same SCD files as the dev PC: compare their sha256 first."""
    if not want:
        raise SystemExit("recipe has no scd_sha256 table (mine it with sounds/mine/mine_recipe.py, step sounds_mine)")
    bad = []
    for rel, sha in sorted(want.items()):
        p = os.path.join(kh2, rel)
        if not os.path.exists(p):
            bad.append("%s: missing" % rel)
        elif hashlib.sha256(open(p, "rb").read()).hexdigest() != sha:
            bad.append("%s: different file (not the KH2 build this recipe was made from)" % rel)
    if bad:
        raise SystemExit("KH2 sound files do not match the recipe:" + "".join("\n  " + x for x in bad))
    print("source SCDs: %d match the recipe (sha256)" % len(want), flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--recipe", required=True)
    ap.add_argument("--kh2", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--jobs", type=int, default=0)
    ap.add_argument("--vgmstream")
    ap.add_argument("--vgmstream-any", action="store_true", help="accept an unpinned vgmstream-cli build (dev only)")
    ap.add_argument("--vorbis-fallback", help=argparse.SUPPRESS)  # removed (s163): refused with a message below
    ap.add_argument("--only-adpcm", action="store_true", help="decode only the ADPCM wavs (proof runs)")
    ap.add_argument("--no-scd-check", action="store_true", help="skip the sha256 check of the source SCDs (dev only)")
    ap.add_argument("--ps2-sfx", action="store_true", help="render the PS2 sound effects (codec ps2seb; plan Task 11)")
    a = ap.parse_args()
    if a.vorbis_fallback:
        raise SystemExit("--vorbis-fallback was removed: install vgmstream-cli r2117 (sounds/fetch_vgmstream.py) or pass --vgmstream")
    t0 = time.time()
    rc = json.load(open(a.recipe, encoding="utf-8"))
    assert rc["version"] == 1
    if not a.no_scd_check:
        check_scds(a.kh2, rc.get("scd_sha256") or {})
    out = a.out
    # 1. the tables (exactly the slice of kh2_sounds.kh.json the tools read)
    snd = {k: {f: v[f] for f in ("file", "rate", "channels", "volume", "loop") if f in v} for k, v in rc["sounds"].items()}
    write_json(os.path.join(out, "mined", "kh2_sounds.kh.json"),
               {"sounds": snd, "actors": rc["actors"], "effects": rc["effects"], "system": rc["system"]})
    write_json(os.path.join(out, "bdx", "motions.kh.json"), {"files": rc["motions"]})
    write_json(os.path.join(out, "kh2_hud.json"), {"font": {"widths": rc["hud"]["font_widths"]},
                                                   "icon_widths": {"widths": rc["hud"]["icon_widths"]}})
    # 2. the wavs
    by_scd, vorbis, ps2vag, ps2seb, tracks = {}, [], [], [], []
    for key, v in rc["sounds"].items():
        dst = os.path.join(out, "kh2_sfx", v["file"])
        if v["codec"] == "adpcm":
            by_scd.setdefault(v["scd"], []).append((v["stream"], dst))
        elif v["codec"] == "vorbis":
            vorbis.append((v["scd"], v["subsong"], dst, v["file"]))
        elif v["codec"] == "ps2vag":
            ps2vag.append((v["scd"], v["stream"], dst, v["file"]))
        elif v["codec"] == "ps2seb":
            ps2seb.append(key)
        elif v["codec"] == "scdtracks":
            tracks.append(key)
        else:
            raise SystemExit("unknown codec %r for %s" % (v["codec"], key))
    tasks = []
    for scd, items in sorted(by_scd.items()):
        p = os.path.join(a.kh2, scd)
        if not os.path.exists(p):
            raise SystemExit("missing KH2 file %s (recipe sound source)" % p)
        tasks.append((p, items))
    n = 0
    jobs = a.jobs or max(1, min(len(tasks), (os.cpu_count() or 2) - 1))
    if jobs > 1:
        with multiprocessing.Pool(jobs) as pool:
            for k in _answers(pool.imap_unordered(_job, tasks), len(tasks)):
                n += k
    else:
        for t in tasks:
            n += _job(t)
    print("adpcm wavs decoded: %d (%.0f s)" % (n, time.time() - t0), flush=True)
    if tracks:
        t1 = time.time()
        k = play_tracks(a.kh2, rc["sounds"], out, snd, a.jobs or max(1, (os.cpu_count() or 2) - 1))
        write_json(os.path.join(out, "mined", "kh2_sounds.kh.json"), {"sounds": snd, "actors": rc["actors"], "effects": rc["effects"], "system": rc["system"]})
        print("pc sounds by their tracks: %d (%.0f s)" % (k, time.time() - t1), flush=True)
    if a.only_adpcm:  # proof runs only: the tree is INCOMPLETE, so never report success
        print("--only-adpcm: %d vorbis voices skipped (incomplete tree, exit 3)" % len(vorbis))
        sys.exit(3)
    if ps2seb:
        if a.ps2_sfx:
            t1 = time.time()
            info = render_ps2seb(a.kh2, ps2seb, rc["sounds"], out, a.jobs or max(1, (os.cpu_count() or 2) - 1))
            print("ps2 sound effects: %d rendered (%.0f s)" % (len(info), time.time() - t1), flush=True)
            sys.path.insert(0, os.path.join(HERE, "mine"))
            sys_keys = {v["sound"] for v in rc["system"].values()}
            var = {k: i["variants"] for k, i in info.items() if i["variants"]}
            print("ps2 variants: %d sounds draw from the driver random generator, %d extra takes (%d sounds; %.1f MB; "
                  "these sounds took %.0f s with their takes)" % (
                      sum(1 for i in info.values() if i["draws"]), sum(len(v) for v in var.values()), len(var),
                      sum(i["vbytes"] for i in info.values()) / 1e6,
                      sum(i["secs"] for i in info.values() if i["draws"])), flush=True)
            for key in sorted(k for k, i in info.items() if i["loops"]):
                i, sm = info[key], info[key]["seam"] or {}
                print("ps2 loop %s: window %d..%d (%.3f..%.3f s) %s; seam jump %d drift %d%s; loop flag %s" % (
                    key, i["start"], i["end"], i["start"] / 48000, i["end"] / 48000,
                    "exact" if i["exact"] else "not exact (%s)" % i["why"], sm.get("jump", 0), sm.get("drift", 0),
                    ", crossfade %s -> jump %d" % (sm["fade"], sm["jump_after"]) if sm.get("fade") else "",
                    "on" if keeps_loop(key, sys_keys) else "off (not a system or boss sound)"), flush=True)
                if keeps_loop(key, sys_keys):
                    v = snd[key]
                    snd[key] = {f: v[f] for f in ("file", "rate", "channels", "volume")}
                    snd[key]["loop"] = True
            for key in sorted(var):          # only sounds with takes get the field (all others: today's table)
                snd[key]["variants"] = var[key]
            write_json(os.path.join(out, "mined", "kh2_sounds.kh.json"),
                       {"sounds": snd, "actors": rc["actors"], "effects": rc["effects"], "system": rc["system"]})
        else:
            print("ps2 sound effects: %d skipped (--ps2-sfx off)" % len(ps2seb), flush=True)
    vgm = find_vgmstream(a.vgmstream, a.vgmstream_any)
    if ps2vag:
        if not vgm:
            raise SystemExit("ps2 voices: vgmstream-cli missing. Run sounds/fetch_vgmstream.py or pass --vgmstream <exe>")
        vagdir = os.path.abspath(out) + ".ps2vag"
        shutil.rmtree(vagdir, ignore_errors=True)
        try:
            decode_ps2vag(vgm, a.kh2, ps2vag, vagdir)
        finally:
            shutil.rmtree(vagdir, ignore_errors=True)
        print("ps2 voices: %d wavs decoded with %s (own disc rate, Gaussian tone %s, gain %.4f, high-pass %.3f @48k)" % (len(ps2vag), vgm, "on" if VOICE_GAUSS else "off", VOICE_GAIN, VOICE_HP_A48), flush=True)
    if vorbis and not vgm:
        print("vorbis voices: vgmstream-cli missing (%d wavs)" % len(vorbis), flush=True)
        raise SystemExit("vorbis voices: vgmstream-cli missing. Run sounds/fetch_vgmstream.py or pass --vgmstream <exe>")
    else:
        for scd, sub, dst, rel in vorbis:
            decode_vorbis(vgm, os.path.join(a.kh2, scd), sub, dst)
        print("vorbis voices: %d wavs decoded with %s" % (len(vorbis), vgm))
    print("sounds tree ready: %s (%.0f s)" % (out, time.time() - t0))


if __name__ == "__main__":
    multiprocessing.freeze_support()
    main()
