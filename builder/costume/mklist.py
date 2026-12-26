"""DEV, LOCAL: make kh2_costumes.json and ps2_costumes.json (names, sizes, sha256; no game bytes) from one's own copies.

  python -I builder/costume/mklist.py --kit <kit> --image <KH2 Image/en> --iso <PS2 disc image> --tmp <empty folder>
Which package of the PC version holds a file is not known beforehand: kh2pick is asked for every name in all six; it writes what is there. The PS2 rows
keep the PC's place, as kh2_files_ps2.json does; a file the disc lacks stops the run. The bodies' .mdlx are only in the PC list: on the disc, which is
checked as a whole, they stay in the main one.
"""
import argparse
import hashlib
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from costume import pickcostumes, roster  # noqa: E402

PKGS = ("kh2_first", "kh2_second", "kh2_third", "kh2_fourth", "kh2_fifth", "kh2_sixth")
FACE = {"sora": 8, "valor": 4, "wisdom": 2, "limit": 9, "master": 5, "final": 10, "anti": 3}   # DATA: the HD portrait's number in the archive, by body
DISC = ["KH2"] + ["000" + w for w in "al bb bh ca dc di eh es gumi hb he lk lm mu nm po tr tt wi wm".split()]
WHAT = "Sora's world costumes: what the main list lacks (costume/pickcostumes.py): names, sizes, sha256, no KH2 bytes. Optional"


def names(alts):
    """[the PC's name below original/ or remastered/, the disc's | None]; alts = ours/kb/alt_main.txt"""
    out = []
    for k in roster.KEYS:
        for b, sfx in roster.BODIES.items():
            n = "obj/P_EX100_%s%s" % (k.upper(), sfx)
            out += [("original/" + n + ".mdlx", None), ("original/" + n + ".a.us", n + ".a.fm"), ("remastered/%s.a.us/-%d.dds" % (n, FACE[b]), None)]
    for w in roster.WORLDS:
        out += [("original/obj/%s_%s.mdlx" % (n, w.upper()),) + ("obj/%s_%s.mdlx" % (n, w.upper()),) for n in ["W_EX010"] + [a.split("=")[1] for a in alts.split(",")]]
    return out + [("original/voice/us/battle/wi0_sora.win32.scd", "voice/us/battle/wi0_sora.vsb")]


def write(path, rows):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write('{"what": %s,\n "files": [\n' % json.dumps(WHAT) + ",\n".join("  " + json.dumps(r) for r in rows) + "\n]}\n")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kit", "image", "iso", "tmp"):
        ap.add_argument("--" + k, required=True)
    a = ap.parse_args(argv)
    from hud import picklooks
    with open(os.path.join(os.path.dirname(pickcostumes.HERE), "sorabuild", "ours", "kb", "alt_main.txt"), encoding="utf-8") as f:
        want = names(f.read().strip())
    os.makedirs(a.tmp)   # an empty one: what lies there afterwards is what the packages have
    ask = os.path.join(a.tmp, "ask.json")
    with open(ask, "w", encoding="utf-8") as f:
        json.dump({"files": [["%s/%s" % (p, n), 1, "0" * 64] for n, _d in want for p in PKGS]}, f)
    subprocess.run([os.path.join(a.kit, "tools", "kh2pick", "kh2pick.exe"), a.image, ask, os.path.join(a.tmp, "kh2")],
                   env=dict(os.environ, DOTNET_ROOT=os.path.join(a.kit, "dotnet")), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    pc, disc = [], []
    img, read = picklooks._open_iso(a.iso)
    with img:
        for n, d in want:
            here = [p for p in PKGS if os.path.isfile(os.path.join(a.tmp, "kh2", p, n))]
            if len(here) != 1:
                raise SystemExit("%s: in %s" % (n, here or "no package"))
            rel = here[0] + "/" + n
            with open(os.path.join(a.tmp, "kh2", rel), "rb") as f:
                b = f.read()
            pc.append([rel, len(b), hashlib.sha256(b).hexdigest()])
            for p in DISC if d else ():
                try:
                    b = read(p + "/" + d)
                except KeyError:
                    continue
                disc.append([rel.replace(".win32.scd", ".vsb"), p + "/" + d, len(b), hashlib.sha256(b).hexdigest()])
                break
            else:
                if d:
                    raise SystemExit("%s: not on the disc" % d)
    write(pickcostumes.LIST, pc)
    write(pickcostumes.ISO_LIST, disc)
    print(len(pc), "files of the PC version,", len(disc), "of the disc")
    return 0


if __name__ == "__main__":
    sys.exit(main())
