"""Each Keyblade's own sounds -> sound/kh2sora/kb/se<bank>/<n>.wav (MS-ADPCM) + lua/kh2sora/gen/kbsounds.lua (keyblades task 5;
project decision; gitignored: KH2-derived).

KH2 plays every se500 cue of a Keyblade (hit, whoosh, wall clank) from the bank of the blade that made it (EXE /
EXE via Kairi; research R6). cues() = the se500 cues the addon ships (gen/sounds.lua and the forms'),
plan() = for every bank but 500 the same cue numbers, with the bank's own volume (kh2_sounds.kh.json: it differs per bank). A
cue a bank lacks is left out: the Kingdom Key's plays (GUESS).

gen/kbsounds.lua = { ["501"] = { [10] = { file = "kh2sora/kb/se501/10.wav", vol = 0.83, dur = 1.6 [, variants = {..}] } } }: an
entry has the shape of gen/sounds.lua's files entries, so core/sndvariant.lua picks a PS2 build's random take (<n>_v<k>.wav)
the same way. Clips: 44100 Hz (soundfiles.resample, as the other clips), mono; with -Ps2SfxStereo the stereo ones stay stereo and
get the `)` prefix, as the Kingdom Key's. Then adpcm.encode: 4 bits a sample, a lossy re-encode, not the codec of the KH2 file.

A missing or damaged clip or bank is left out with one WARNING (the Kingdom Key's sound plays); the convert goes on."""
import json
import os
import re
import shutil

import numpy as np

from . import adpcm, combatdata, sounddata, soundfiles

KK_BANK = 500
CUE = re.compile(r"^se/se500\.win32\.scd#(\d+)$")


def cues(files_tables):
    """the se500 cue numbers in the files tables of gen/sounds.lua + gen/<form>_sounds.lua, sorted"""
    return sorted({int(m.group(1)) for t in files_tables for k in t for m in [CUE.match(k)] if m})


def plan(ns, banks, table, baked_vol=False):
    """banks = {set: bank}, table = kh2_sounds.kh.json "sounds" -> {bank: {n: ([wav paths in the bake: take 0, variants..],
    volume)}}. baked_vol = a PS2 build (its clips carry their level, as sounddata.build_sounds ps2_baked)"""
    out = {}
    for b in sorted(set(banks.values()) - {KK_BANK}):
        got = {}
        for n in ns:
            e = table.get(f"se/se{b}.win32.scd#{n}")
            if e:
                got[n] = (["sounds/" + f for f in [e["file"]] + list(e.get("variants") or [])],
                          1.0 if baked_vol else float(e.get("volume", 1.0)))
        if got:
            out[b] = got
    return out


def _pcm(path, stereo):
    x, rate = soundfiles.read_wav(path)
    if not len(x):
        raise ValueError("no samples")
    if x.shape[1] != 2 or not stereo:
        x = x.mean(axis=1, keepdims=True)
    return np.clip(np.round(soundfiles.resample(x, rate) * 32767.0), -32768, 32767).astype(np.int16)


def _write_bank(b, got, bake, d, stereo, log):
    clips = []   # (n, take, pcm)
    for n, (srcs, _) in got.items():
        for k, src in enumerate(srcs):
            try:
                clips.append((n, k, _pcm(os.path.join(bake, *src.split("/")), stereo)))
            except Exception as e:
                log(f"WARNING kbsounds: {src}: {e or type(e).__name__}: left out"
                    + (f" (se{b} #{n}: the Kingdom Key's sound plays)" if k == 0 else " (one random take less)"))
                if k == 0:
                    break
    rows, size = {}, 0
    os.makedirs(d, exist_ok=True)
    for ch in (1, 2):
        same = [c for c in clips if c[2].shape[1] == ch]
        for (n, k, x), data in zip(same, adpcm.encode_many([c[2] for c in same], soundfiles.OUT_RATE)):
            name = f"{n}.wav" if k == 0 else f"{n}_v{k}.wav"
            with open(os.path.join(d, name), "wb") as f:
                f.write(data)
            size += len(data)
            path = (")" if ch == 2 else "") + f"kh2sora/kb/se{b}/{name}"
            r = rows.setdefault(n, {"vol": got[n][1], "dur": 0})
            r["dur"] = max(r["dur"], round(len(x) / soundfiles.OUT_RATE, 3))   # the longest take, as sounddata
            if k == 0:
                r["file"] = path
            else:
                r.setdefault("variants", {})[k] = path
    for r in rows.values():
        if "variants" in r:
            r["variants"] = [r["variants"][k] for k in sorted(r["variants"])]
    return rows, size


def write_banks(pl, bake, dst, stereo=False, log=print):
    """the clips of plan() under dst -> (the gen table, bytes written)"""
    out, size = {}, 0
    for b, got in pl.items():
        d = os.path.join(dst, f"se{b}")
        try:
            rows, n = _write_bank(b, got, bake, d, stereo, log)
        except Exception as e:
            log(f"WARNING kbsounds: bank se{b}: {e or type(e).__name__}: left out (the Kingdom Key's sounds play)")
            rows = {}
        if not rows:
            shutil.rmtree(d, ignore_errors=True)
            continue
        out[str(b)] = rows
        size += n
    return out, size


def write_lua(rows, path):
    combatdata.write_lua({f'["{b}"]': r for b, r in rows.items()}, path,
                         "bank -> se500 cue -> file, vol, dur, variants (builder/gmod/kbsounds.py): each Keyblade's own hit / whoosh / wall "
                         "sounds, MS-ADPCM. DATA kh2_sounds.kh.json, EXE via Kairi")


def build(args, rows, gen, log, files_tables=()):
    """rows = gen/keyblades.lua's (set, bank); after write_sounds (it empties sound/kh2sora)"""
    out = os.path.join(gen, "kbsounds.lua")
    dst = os.path.join(args.out, "sound", "kh2sora", "kb")
    shutil.rmtree(dst, ignore_errors=True)
    if os.path.isfile(out):
        os.remove(out)
    if args.no_kb_sounds:
        return log("kbsounds: off (--no-kb-sounds): every Keyblade uses the Kingdom Key's sounds")
    tp = os.path.join(args.bake, "sounds", "kh2_sounds.kh.json")
    pl = {}
    if rows and os.path.isfile(tp):
        try:
            with open(tp, encoding="utf-8") as f:
                table = json.load(f)
            pl = plan(cues(files_tables), {r["set"]: r["bank"] for r in rows}, table.get("sounds", table),
                      sounddata.read_build_info(args.bake)[1])
        except Exception as e:
            log(f"WARNING kbsounds: {tp}: {e or type(e).__name__}")
    t, size = write_banks(pl, args.bake, dst, getattr(args, "ps2_sfx_stereo", False), log)
    if not t:
        return log("kbsounds: no Keyblade sound banks in the bake: every Keyblade uses the Kingdom Key's sounds")
    write_lua(t, out)
    takes = sum(len(e.get("variants", ())) for v in t.values() for e in v.values())
    log(f"kbsounds: {len(t)} banks, {sum(len(v) for v in t.values())} clips + {takes} random takes, {size / 1e6:.1f} MB MS-ADPCM -> "
        f"{dst}; cues per bank " + " ".join(f"{b}:{len(v)}" for b, v in t.items()))
