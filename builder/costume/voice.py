"""Sora's voice in a costume that has one of its own (roster.VOICE: Timeless River's, the muffled old-film voice) -> wavs.

  <kit python> -I builder/costume/voice.py --kh2 <extract> --out <work>/out/outfits --key wi --vgmstream <vgmstream-cli>
    -> voice_<key>_<n>.wav, voice_<key>.json = { v, key, vol = { <n>: volume } }
n = the bank's own sound number, which means the same line in every world's bank (DATA: the streams' order differs, the numbers do not); the volume is
this file's own (DATA 0.72 .. 1.00, the normal one has 0.50 .. 0.85). A PS2 disc's clips carry their level, as Sora's others (sounds/build_sounds.py).
Run as step costume_voice_<key>, after pickcostumes.py; no recipe names these clips (sounds/mine/mine_sounds.py leaves the bank out).
"""
import argparse
import glob
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(HERE))
SOUNDS = os.path.join(HERE, "..", "sorabuild", "sounds")
sys.path[:0] = [p for p in (os.path.normpath(SOUNDS), os.path.normpath(os.path.join(SOUNDS, "mine"))) if p not in sys.path]
import build_sounds  # noqa: E402
import kh2snd  # noqa: E402
import ps2snd  # noqa: E402
from costume import roster  # noqa: E402
from ps2.vsb import Vsb  # noqa: E402


def clips(kh2, bank):
    """bank = "voice/us/battle/<name>" -> its file below kh2, [(sound number, subsong | slot, volume)]"""
    rel = kh2snd.find_scd(kh2, bank + ".win32.scd")
    if rel:
        scd = kh2snd.Scd(os.path.join(kh2, rel))
        hits = [(n, scd.playable(n)) for n in range(len(scd.snd_offs))]
        rows = [(n, scd.subsong[h[1]], round(h[0]["volume"], 2)) for n, h in hits if h]
        if any(h[2][2] != 6 for _, h in hits if h):
            raise ValueError("%s: not all of it is Vorbis" % rel)
        return rel, rows
    rel = kh2snd.find_scd(kh2, bank + ".vsb")
    if not rel:
        raise ValueError("no %s in the extract" % bank)
    with open(os.path.join(kh2, rel), "rb") as f:
        v = Vsb(f.read())
    return rel, [(n, n, ps2snd.VOLUME) for n in range(v.count) if v.clip(n) is not None]


def build(kh2, out, key, vgm):
    os.makedirs(out, exist_ok=True)
    for p in glob.glob(os.path.join(glob.escape(out), "voice_%s*" % key)):
        os.remove(p)
    rel, rows = clips(kh2, roster.VOICE[key])
    if not rows:
        raise ValueError("%s: no clips" % rel)
    name = lambda n: "voice_%s_%03d.wav" % (key, n)   # noqa: E731
    if rel.endswith(".scd"):
        for n, sub, _vol in rows:
            build_sounds.decode_vorbis(vgm, os.path.join(kh2, rel), sub, os.path.join(out, name(n)))
    else:
        tmp = os.path.join(out, "voice_%s.ps2vag" % key)
        try:
            build_sounds.decode_ps2vag(vgm, kh2, [(rel, slot, os.path.join(out, name(n)), name(n)) for n, slot, _vol in rows], tmp)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    with open(os.path.join(out, "voice_%s.json" % key), "w", encoding="utf-8", newline="\n") as f:   # last: without it there is no voice
        json.dump({"v": 1, "key": key, "vol": {str(n): vol for n, _s, vol in rows}}, f)
    print("costume voice %s: %d clips from %s" % (key, len(rows), rel))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kh2", "out", "key"):
        ap.add_argument("--" + k, required=True)
    ap.add_argument("--vgmstream")
    a = ap.parse_args(argv)
    vgm = build_sounds.find_vgmstream(a.vgmstream)
    if not vgm:
        raise SystemExit("vgmstream-cli missing")
    build(a.kh2, a.out, a.key, vgm)


if __name__ == "__main__":
    main()
