"""KH2's cutscene motions for the gestures -> one motion set, as sorabake reads it, and what their heads say (step `gestures`).

  <kit python> -I builder/gesture/join.py --kh2 <extract> --mset flat.mset --out motions.json
motions.json: {"v": 1, "motions": {<file>: {"slot": its place, "frames": its length in GFR, "back": the GFR it goes back to at its end}}}, GFR from its first frame
A file that is missing or is not such a motion (a mod's) is left out with a line: it costs only its gesture (gmod/gestures.py). None at all = exit 1.
"""
import argparse
import json
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), os.path.join(os.path.dirname(HERE), "sorabuild", "sounds", "mine")]
import kh2bin  # noqa: E402
from gesture import roster  # noqa: E402

BONES, FPS = 228, 30.0   # DATA the heads of all 17: P_EX100's bones, KH2 frames a second (1 = 2 GFR)


def head(b):
    """(length, the frame it goes back to) in GFR; ValueError when it is no motion of ours"""
    m = next((x for t, _n, x in kh2bin.bar(b) if t == kh2bin.T_MOTION and x), None)
    if m is None or len(m) < 0xA0 + 0x90:
        raise ValueError("no motion in it")
    kind, bones = struct.unpack_from("<i", m, 0x90)[0], struct.unpack_from("<h", m, 0xA0)[0]
    start, end, fps, back = struct.unpack_from("<4f", m, 0xA0 + 0x80)
    if kind != 0 or bones != BONES or fps != FPS:
        raise ValueError("kind %d, %d bones, %g frames a second" % (kind, bones, fps))
    if not (end > start and start <= back <= end) or any(x != int(x) for x in (start, end, back)):
        raise ValueError("frames %g to %g, back to %g" % (start, end, back))
    return int(end - start) * 2, int(back - start) * 2


def join(kh2, log=print):
    """-> (the mset's bytes, motions.json's table)"""
    rows, ents, gone = {}, [b""] * len(roster.FILES), []
    for f, slot in roster.SLOT.items():
        p = os.path.join(kh2, roster.path(f))
        if not os.path.isfile(p):
            gone.append(f)
            continue
        with open(p, "rb") as fh:
            b = fh.read()
        try:
            frames, back = head(b)
        except (ValueError, struct.error) as e:
            log("gestures: %s is another motion than KH2's (%s): left out" % (f, e))
            continue
        rows[f], ents[slot] = {"slot": slot, "frames": frames, "back": back}, b
    if gone:
        log("gestures: not there: %s" % " ".join(gone))
    if not rows:
        raise SystemExit("gestures: no motion in %s" % kh2)
    top = 16 + 16 * len(ents)
    dirs, body = b"", b""
    for i, b in enumerate(ents):
        body += b"\0" * (-(top + len(body)) % 16)
        dirs += struct.pack("<HH4sII", kh2bin.T_ANB, 0, b"G%03d" % i, top + len(body), len(b))
        body += b
    return b"BAR\x01" + struct.pack("<3I", len(ents), 0, 0) + dirs + body, {"v": 1, "motions": rows}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kh2", "mset", "out"):
        ap.add_argument("--" + k, required=True)
    a = ap.parse_args(argv)
    b, t = join(a.kh2)
    with open(a.mset, "wb") as f:
        f.write(b)
    with open(a.out, "w", encoding="ascii", newline="\n") as f:
        json.dump(t, f)
    print("gestures: %d of %d motions" % (len(t["motions"]), len(roster.FILES)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
