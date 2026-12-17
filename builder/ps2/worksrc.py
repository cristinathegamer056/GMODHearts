"""Work-tree source guard (PS2 plan Task 7): a build work tree records the KH2 source that made it.

  worksrc.py check <work> "<source line>"

The source line is build-info.txt's first line: `source: PC <store> <exe sha1>` or
`source: PS2 SLPM-66675 VER 1.01 <KH2.IDX sha1>` (the leading `source: ` may be left out).
Exit 0 and (re)write <work>/source.txt when the tree is new or was made from the same kind of source (PC or PS2;
a PC tree may switch Steam <-> Epic: both are checked against the same kit/kh2_files.json). Exit 2 when it holds
the other kind: `work tree <work> was made from <other source>; use another -Work/-Out`. Nothing is written then.
A tree from before this guard has no source.txt: `done/_kh2pick` (sorabuild's PC extract) = PC,
`done/_ps2unpack` (Build-KH2's PS2 unpack) = PS2.
"""
import os
import sys

KINDS = ("PC", "PS2")
PREFIX = "source: "


def norm(line):
    line = line.strip()
    if line.startswith(PREFIX):
        line = line[len(PREFIX):].strip()
    return line


def kind(line):
    k = norm(line).split(" ", 1)[0]
    return k if k in KINDS else None


def recorded(work):
    """the source the tree was made from (without `source: `), or None for a new tree"""
    try:
        with open(os.path.join(work, "source.txt"), encoding="utf-8") as f:
            return norm(f.readline())
    except FileNotFoundError:
        pass
    if os.path.exists(os.path.join(work, "done", "_kh2pick")):
        return "PC (an older work tree: done\\_kh2pick)"
    if os.path.exists(os.path.join(work, "done", "_ps2unpack")):
        return "PS2 (an older work tree: done\\_ps2unpack)"
    return None


def check(work, line):
    """returns (exit code, message)"""
    want = norm(line)
    if kind(want) is None:
        return 2, "worksrc: bad source line %r (needs 'source: PC ...' or 'source: PS2 ...')" % line
    have = recorded(work)
    if have is not None and kind(have) != kind(want):
        return 2, "work tree %s was made from %s; use another -Work/-Out" % (work, have)
    os.makedirs(work, exist_ok=True)
    tmp = os.path.join(work, "source.txt.tmp")
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(PREFIX + want + "\n")
    os.replace(tmp, os.path.join(work, "source.txt"))
    return 0, "work tree %s: %s%s" % (work, PREFIX + want, "" if have is None else " (same source kind as before)")


def main(argv):
    if len(argv) != 3 or argv[0] != "check":
        print('usage: worksrc.py check <work> "<source line>"')
        return 2
    rc, msg = check(os.path.abspath(argv[1]), argv[2])
    print(msg)
    return rc


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main(sys.argv[1:]))
