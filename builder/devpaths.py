"""Where things are: tools/dev-paths.json on the developer's PC (private, never in a release), else this folder only.

The Python side of tools/Common.ps1. ROOT = the work root (a player's copy: the folder Setup.cmd is in), KIT, BAKE.
BAKE = the finished build the tests look into: "bake" of dev-paths.json (the newest whole build kept; move it on with the next one), else
<ROOT>/build/kh2. A build older than a part of the mod (build/kh2 of 2026-12-14 has Valor alone) only skips or fails that part's tests.
"""
import json
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


_DEV = load(os.path.join(REPO, "tools", "dev-paths.json"))
DEV = bool(_DEV)
ROOT = os.path.normpath(_DEV.get("root") or REPO)
KIT = os.environ.get("GMODSORA_KIT") or (os.path.join(ROOT, "build", "kit") if DEV else os.path.join(ROOT, "kit"))


def pick_bake(named, root=ROOT):
    """the build dev-paths.json names, while it is there; else <root>/build/kh2"""
    return os.path.normpath(named) if named and os.path.isdir(os.path.join(named, "out")) else os.path.join(root, "build", "kh2")


BAKE = os.environ.get("GMODSORA_BAKE") or pick_bake(_DEV.get("bake"))


def in_real_gmod(path, real=None):
    """True for a path in the developer's own Garry's Mod install, which no tool may write to (a player has none)"""
    real = _DEV.get("real_gmod", "") if real is None else real
    if not real:
        return False
    p, r = (os.path.normcase(os.path.abspath(x)) for x in (path, real))
    return p == r or p.startswith(r + os.sep)
