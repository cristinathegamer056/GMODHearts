"""DEV, LOCAL: make kh2_hd.json (names, sizes, sha256; no game bytes) from one's own copy.

  python -I builder/hd/mklist.py --kit <kit> --image <KH2 Image/en> --tmp <empty folder>
"""
import argparse
import hashlib
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from hd import pickhd, roster  # noqa: E402

WHAT = "KH2's sharper pictures of the PC version (hd/pickhd.py): names, sizes, sha256, no KH2 bytes. Optional"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kit", "image", "tmp"):
        ap.add_argument("--" + k, required=True)
    a = ap.parse_args(argv)
    want = list(dict.fromkeys(p for who in roster.WHO for p in roster.files(who)))
    os.makedirs(a.tmp)   # an empty one
    ask, got = os.path.join(a.tmp, "ask.json"), os.path.join(a.tmp, "kh2")
    with open(ask, "w", encoding="utf-8") as f:
        json.dump({"files": [[n, 1, "0" * 64] for n in want]}, f)
    subprocess.run([os.path.join(a.kit, "tools", "kh2pick", "kh2pick.exe"), a.image, ask, got],
                   env=dict(os.environ, DOTNET_ROOT=os.path.join(a.kit, "dotnet")), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    rows = []
    for n in want:
        with open(os.path.join(got, n), "rb") as f:
            b = f.read()
        rows.append([n, len(b), hashlib.sha256(b).hexdigest()])
    with open(pickhd.LIST, "w", encoding="utf-8", newline="\n") as f:
        f.write('{"what": %s,\n "files": [\n' % json.dumps(WHAT) + ",\n".join("  " + json.dumps(r) for r in rows) + "\n]}\n")
    print(len(rows), "files,", sum(r[1] for r in rows) // 1000000, "MB")


if __name__ == "__main__":
    main()
