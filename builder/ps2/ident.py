"""Identify the supported KH2 FM PS2 disc (SLPM-66675 v1.01)."""
import hashlib
import os
import re
import sys
from struct import error as struct_error

if __package__:
    from .iso import Iso, IsoError
else:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from iso import Iso, IsoError

# DATA measured s6: sha1s of the user's SLPM-66675 v1.01 disc (SLPM_666.75, KH2.IDX, whole ISO)
PINS = {
    "boot": "SLPM_666.75",
    "ver": "1.01",
    "slpm_sha1": "03c3a96848b6c96d10cc0f92da58552ae215a2c4",
    "idx_sha1": "c748c4a2ed013179b22eb6178c3ad6dbc8a71641",
    "iso_sha1": "81c177a374e1bddf8453c8c96493d4e715a19236",
}


class Unsupported(Exception):
    pass


def _sha1(f):
    h = hashlib.sha1()
    while True:
        b = f.read(4 << 20)
        if not b:
            return h.hexdigest()
        h.update(b)


def check(iso_path, full=False):
    with Iso(iso_path) as i:
        try:
            cnf = i.read("SYSTEM.CNF").decode("latin-1")
        except IsoError:
            raise Unsupported("no SYSTEM.CNF")
        m = re.search(r"^\s*BOOT2\s*=\s*cdrom0:\\?([^;\s]+)", cnf, re.M | re.I)
        if not m:
            raise Unsupported("SYSTEM.CNF has no BOOT2")
        if m.group(1).upper() != PINS["boot"]:
            raise Unsupported("boot file is %s, expected %s" % (m.group(1), PINS["boot"]))
        v = re.search(r"^\s*VER\s*=\s*(\S+)", cnf, re.M | re.I)
        if not v or v.group(1) != PINS["ver"]:
            raise Unsupported("VER is %s, expected %s" % (v.group(1) if v else "missing", PINS["ver"]))
        for name, key in ((PINS["boot"], "slpm_sha1"), ("KH2.IDX", "idx_sha1")):
            try:
                got = _sha1(i.open(name))
            except IsoError:
                raise Unsupported("%s missing" % name)
            if got != PINS[key]:
                raise Unsupported("%s sha1 %s, expected %s" % (name, got, PINS[key]))
        idx = PINS["idx_sha1"]
    if full:
        with open(iso_path, "rb") as f:
            got = _sha1(f)
        if got != PINS["iso_sha1"]:
            raise Unsupported("ISO sha1 %s, expected %s" % (got, PINS["iso_sha1"]))
    return "PS2 SLPM-66675 VER 1.01 KH2.IDX " + idx


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    if len(args) != 1:
        print("usage: ident.py <iso> [--full]")
        return 2
    if not os.path.isfile(args[0]):
        print("PS2 ISO not found: " + args[0])
        return 2
    try:
        print(check(args[0], "--full" in argv))
        return 0
    except (Unsupported, IsoError) as e:
        print("unsupported PS2 disc: %s" % e)
    except (OSError, ValueError, struct_error) as e:
        print("unsupported PS2 disc: unreadable (%s)" % e)
    return 2


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main(sys.argv[1:]))
