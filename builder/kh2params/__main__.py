"""CLI: --kh2 <Work>/kh2 --work <Work> --out <Out> <table> ... -> <Out>/params/<table>.json (exit 0 / 2)."""
import argparse
import os
import struct
import sys

from . import TOOL, headers, jsonout, tables

# KH2 lets a later package replace a file of an earlier one, so they are searched newest first
NEWEST_FIRST = ["kh2_" + n for n in ("sixth", "fifth", "fourth", "third", "second", "first")]


class InputError(Exception):
    pass


def game_file(kh2, name):
    """Path of the copy of a KH2 data file that the game itself would use."""
    copies = (os.path.join(kh2, pkg, "original", name) for pkg in NEWEST_FIRST)
    path = next(filter(os.path.isfile, copies), None)
    if path is None:
        raise InputError("no KH2 package in %s contains %s" % (kh2, name))
    return path


def build(name, kh2, work, cache):
    if name.startswith("body_"):
        body = name[len("body_"):]
        try:
            obj = headers.read(work, body)
        except headers.HeaderMissing as e:
            raise InputError(str(e))
        except (ValueError, OSError) as e:   # HeaderError, or a header that is not UTF-8 text
            raise InputError("body %s: %s: %s" % (body, headers.header_rel(body), e))
        m = headers.meta(body)
    elif name in tables.TABLES:
        fname = tables.TABLES[name][0]
        try:
            if fname not in cache:
                with open(game_file(kh2, fname), "rb") as f:
                    cache[fname] = f.read()
            obj = tables.read(name, cache[fname])
        except (InputError, ValueError, OSError, struct.error) as e:   # struct.error: a record past its entry
            raise InputError("%s: %s" % (name, e))
        m = tables.meta(name)
    else:
        raise InputError("unknown table: %s" % name)
    m["tool"] = TOOL
    m["v"] = 1
    obj["_meta"] = m
    try:
        return jsonout.dumps(obj)
    except ValueError as e:   # a non-finite float
        raise InputError("%s: %s" % (name, e))


def main(argv=None):
    ap = argparse.ArgumentParser(prog="kh2params", description="KH2 tables + body_<name> -> <out>/params/*.json")
    ap.add_argument("--kh2", required=True, help="folder of the unpacked KH2 packages; 00battle.bin and 03system.bin are read from it")
    ap.add_argument("--work", required=True, help="the build's work tree, for the per-body headers sorabake left under bakes")
    ap.add_argument("--out", required=True, help="folder whose params subfolder receives the JSON files")
    ap.add_argument("tables", nargs="*", help="which files to make: a KH2 table (prty, lvup) or a body's numbers (body_valor)")
    a = ap.parse_args(argv)
    texts, cache = {}, {}
    try:
        for name in a.tables:
            texts[name] = build(name, a.kh2, a.work, cache)
    except InputError as e:
        print("[kh2params] %s" % e)
        return 2
    outdir = os.path.join(a.out, "params")
    os.makedirs(outdir, exist_ok=True)
    for name, text in texts.items():
        with open(os.path.join(outdir, name + ".json"), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
    print("[kh2params] tables written to %s: %s" % (outdir, " ".join(texts) or "none"))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
