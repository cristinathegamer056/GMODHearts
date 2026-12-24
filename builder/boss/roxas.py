"""Roxas the boss (KH2 B_EX390, plan 3 Task 1) by his old name: the command line and the names from before the roster. The code is
builder/boss/bossbake.py, his row builder/boss/roster.py BOSSES["roxas"].

  python -I builder/boss/roxas.py --kh2 <extract root> --pkg kh2_fifth --json <out.json> --bdx <out.bdx>
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from boss import bossbake, roster  # noqa: E402
from boss.bossbake import MOTION_CALLS, BossError, script_scan  # noqa: E402, F401

ROW = roster.BOSSES["roxas"]
FX_TAIL_AT = ROW.tail_late


def sound_triggers(set1, set2, captures):
    return bossbake.sound_triggers(set1, set2, captures, "roxas", ROW.hook)


def gameover(battle):
    return bossbake.gameover(battle, "roxas")


def build(kh2, pkg, calls=None):
    return bossbake.build(ROW, kh2, pkg, calls)


def main(argv=None):
    return bossbake.main(["--boss", "roxas"] + list(sys.argv[1:] if argv is None else argv))


if __name__ == "__main__":
    sys.exit(main())
