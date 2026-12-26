"""DEV, LOCAL: make lists/<area>.json (names, sizes, sha256; no game bytes) from one's own copies.

  python -I builder/town/mklist.py [--area tt07 ..] --kit <kit> --image <KH2 Image/en> --iso <PS2 disc image> --tmp <empty folder>
"""
import argparse
import hashlib
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from arena import kh2map  # noqa: E402
from hud import picklooks  # noqa: E402
from town import areas, picktown  # noqa: E402

WHAT = "An area of Twilight Town for the map (town/picktown.py): names, sizes, sha256, no KH2 bytes. Optional"
MOST = 256   # pictures of one area at most


def write(key, pc, disc):
    with open(os.path.join(picktown.LISTS, key + ".json"), "w", encoding="utf-8", newline="\n") as f:
        f.write('{"what": %s' % json.dumps(WHAT) + "".join(',\n "%s": [\n' % k + ",\n".join("  " + json.dumps(r) for r in rows) + "\n]" for k, rows in (("pc", pc), ("disc", disc))) + "}\n")


def row(b):
    return [len(b), hashlib.sha256(b).hexdigest()]


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kit", "image", "iso", "tmp"):
        ap.add_argument("--" + k, required=True)
    ap.add_argument("--area", nargs="*", default=list(areas.ALL))
    a = ap.parse_args(argv)
    which = [areas.ALL[k] for k in a.area]
    os.makedirs(a.tmp)   # an empty one: what lies there afterwards is what the game has
    ask, got = os.path.join(a.tmp, "ask.json"), os.path.join(a.tmp, "kh2")
    want = {x.key: [x.map, x.ard] + [x.hd(n) for n in range(MOST)] + list(x.telop()) for x in which}
    tram = {x.key: [n for n, _ in x.more()] + [x.obj(".mdlx/-%d.dds" % n, "remastered") for n in range(MOST)] if x.tram else [] for x in which}
    with open(ask, "w", encoding="utf-8") as f:
        json.dump({"files": [[n, 1, "0" * 64] for v in [*want.values(), *tram.values()] for n in v]}, f)
    subprocess.run([os.path.join(a.kit, "tools", "kh2pick", "kh2pick.exe"), a.image, ask, got],
                   env=dict(os.environ, DOTNET_ROOT=os.path.join(a.kit, "dotnet")), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    img, read = picklooks._open_iso(a.iso)
    with img:
        for x in which:
            pc = []
            with open(os.path.join(got, x.map), "rb") as f:
                n = sum(kh2map.files(b)[1] for t, _n, b in kh2map.parts(f.read()) if t == 7)   # (the HD files after them are the small map's)
            for rel in want[x.key][:2 + n] + want[x.key][-2:]:
                with open(os.path.join(got, rel), "rb") as f:
                    pc.append([rel] + row(f.read()))
            for rel in tram[x.key]:
                if os.path.isfile(os.path.join(got, rel)):
                    with open(os.path.join(got, rel), "rb") as f:
                        pc.append([rel] + row(f.read()))
            write(x.key, pc, [[n, d] + row(read(d)) for n, d in [(x.map, x.ps2_map), (x.ard, x.ps2_ard), *x.more()] if d])
            print("%s: %d files of the PC version" % (x.key, len(pc)))


if __name__ == "__main__":
    main()
