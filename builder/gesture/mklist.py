"""DEV, LOCAL: make kh2_gestures.json and ps2_gestures.json (names, sizes, sha256; no game bytes) from one's own copies.

  python -I builder/gesture/mklist.py --kit <kit> --image <KH2 Image/en> --iso <PS2 disc image> --tmp <empty folder>
"""
import argparse
import hashlib
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from gesture import pickgestures, roster  # noqa: E402
from hud import picklooks  # noqa: E402

WHAT = "The cutscene motions of the gestures (gesture/pickgestures.py): names, sizes, sha256, no KH2 bytes. Optional"


def write(path, rows):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write('{"what": %s,\n "files": [\n' % json.dumps(WHAT) + ",\n".join("  " + json.dumps(r) for r in rows) + "\n]}\n")


def row(b):
    return [len(b), hashlib.sha256(b).hexdigest()]


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kit", "image", "iso", "tmp"):
        ap.add_argument("--" + k, required=True)
    a = ap.parse_args(argv)
    os.makedirs(a.tmp)   # an empty one
    ask, got, pc = os.path.join(a.tmp, "ask.json"), os.path.join(a.tmp, "kh2"), []
    with open(ask, "w", encoding="utf-8") as f:
        json.dump({"files": [[roster.path(n), 1, "0" * 64] for n in roster.FILES]}, f)
    subprocess.run([os.path.join(a.kit, "tools", "kh2pick", "kh2pick.exe"), a.image, ask, got],
                   env=dict(os.environ, DOTNET_ROOT=os.path.join(a.kit, "dotnet")), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for n in roster.FILES:
        with open(os.path.join(got, roster.path(n)), "rb") as f:
            pc.append([roster.path(n)] + row(f.read()))
    img, read = picklooks._open_iso(a.iso)
    with img:
        disc = [[roster.path(n), roster.disc_path(n)] + row(read(roster.disc_path(n))) for n in roster.FILES]
    write(pickgestures.LIST, pc)
    write(pickgestures.ISO_LIST, disc)
    print(len(pc), "files of the PC version,", len(disc), "of the disc")


if __name__ == "__main__":
    main()
