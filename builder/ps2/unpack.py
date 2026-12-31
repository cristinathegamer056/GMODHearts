"""Unpack the PS2 KH2 files named by kit/kh2_files_ps2.json from the user's ISO into the PC layout.

The list rows are [pc_path, ps2_path, size, sha256]. pc_path is `kh2_<pkg>/original/<rel>` (the layout the
sorabuild kit reads); ps2_path is the Kh2Img form (`KH2/<name>` or `<sub>/<name>`); sha256 is of the PS2 bytes.

RENAMES (PS2 name -> PC name, applied to the part after `KH2/` or `<sub>/`; PUBLIC OpenKH IdxImg names the PS2
folders `jp`/`fm`, the PC extract names them `us`):
  .a.fm        -> .a.us          player/party objects (end of the name)
  msg/jp/      -> msg/us/
  msn/jp/      -> msn/us/       (DATA: 000eh/msn/jp/EH21_MS101.bar = the PC file, byte for byte)
  menu/fm/     -> menu/us/       (DATA cmp_all.json: menu/fm/camp.2ld = PC menu/us/camp.2ld)
  field2d/jp/  -> field2d/us/    (DATA cmp_all.json: 000es, 000tt sub-IDX)
  ard/         -> ard/us/        (DATA the rooms of the four members of D-BOSS-604)
  anm/         -> anm/fm/        (DATA the same bytes)
  `KH2/` or `000xx/` (the sub-IDX) -> `kh2_<pkg>/original/`, pkg taken from the PC row.
"""
import argparse
import hashlib
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from ps2 import iso as _iso, idximg  # noqa: E402

RENAMES = [
    # (kind, ps2, pc)
    ("suffix", ".a.fm", ".a.us"),
    ("prefix", "msg/jp/", "msg/us/"),
    ("prefix", "msn/jp/", "msn/us/"),
    ("prefix", "menu/fm/", "menu/us/"),
    ("prefix", "field2d/jp/", "field2d/us/"),
    ("prefix", "ard/", "ard/us/"),
    ("prefix", "anm/", "anm/fm/"),
]


class UnpackError(Exception):
    pass


def pc_path(ps2_path, pkg):
    """The PC-layout path of a PS2 path, by RENAMES."""
    _, _, rel = ps2_path.partition("/")
    for kind, a, b in RENAMES:
        if kind == "suffix" and rel.endswith(a):
            rel = rel[:-len(a)] + b
        elif kind == "prefix" and rel.startswith(a):
            rel = b + rel[len(a):]
    return "%s/original/%s" % (pkg, rel)


def _safe(rel):
    parts = rel.split("/")
    if os.path.isabs(rel) or ":" in rel or any(p in ("", ".", "..") for p in parts):
        raise UnpackError("bad path in list: %r" % rel)
    return os.path.join(*parts)


def _rmtree(p):
    if os.path.isdir(p):
        shutil.rmtree(p, ignore_errors=False)


def unpack(iso_path, list_path, dst):
    """Extract `files` + `sources` into dst + '.tmp', check size and sha256, write ps2_banks.json, then replace dst
    atomically (an existing dst is moved aside first and removed after). Returns the number of files written."""
    with open(list_path, encoding="utf-8") as f:
        lst = json.load(f)
    tmp = dst + ".tmp"
    old = dst + ".old"
    _rmtree(tmp)
    _rmtree(old)
    n = 0
    try:
        os.makedirs(tmp)
        with _iso.Iso(iso_path) as iso:
            img = idximg.Kh2Img(iso)
            for pc, ps2, size, sha in list(lst["files"]) + list(lst.get("sources", [])):
                try:
                    data = img.read(ps2)
                except KeyError:
                    raise UnpackError("PS2 file missing in KH2.IDX: %s" % ps2)
                got = hashlib.sha256(data).hexdigest()
                if len(data) != size or got != sha:
                    raise UnpackError("PS2 file differs: %s (sha256 %s)" % (ps2, got))
                out = os.path.join(tmp, _safe(pc))
                os.makedirs(os.path.dirname(out), exist_ok=True)
                with open(out, "wb") as f:
                    f.write(data)
                n += 1
        with open(os.path.join(tmp, "ps2_banks.json"), "w", encoding="utf-8") as f:
            json.dump(lst.get("banks", {}), f, indent=1, sort_keys=True)
        if os.path.exists(dst):
            os.rename(dst, old)
            try:
                os.rename(tmp, dst)
            except BaseException:
                os.rename(old, dst)
                raise
            _rmtree(old)
        else:
            os.rename(tmp, dst)
    except UnpackError:
        _rmtree(tmp)
        raise
    except (OSError, ValueError, _iso.IsoError) as e:
        _rmtree(tmp)
        raise UnpackError("%s: %s" % (type(e).__name__, e))
    except BaseException:
        _rmtree(tmp)
        raise
    return n


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--iso", required=True)
    ap.add_argument("--list", required=True)
    ap.add_argument("--dst", required=True)
    a = ap.parse_args(argv)
    try:
        n = unpack(a.iso, a.list, a.dst)
    except UnpackError as e:
        print(str(e), file=sys.stderr)
        return 1
    print("unpacked %d files into %s" % (n, a.dst))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main(sys.argv[1:]))
