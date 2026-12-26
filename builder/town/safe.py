"""A file that cannot be written, or that another program holds: a little patience, and plain words for the player.

  patient(fn, ..)   calls it; held by another program (a virus scanner has just begun to read it): again, for about four seconds in all
  drop(path)        takes a file away if that can be done
  why(error)        what the player can do something about ("the drive is full", ..), else "". By number: Windows' own words are in the player's language
"""
import errno
import os
import time

WAITS = (0.1, 0.3, 0.6, 1.0, 2.0)   # s (ours)
FULL = (39, 112)                    # Windows' numbers for a full drive
HELD = (5, 32, 33, 225)             # no access, in use, locked, taken by the antivirus


def why(error):
    n, win = getattr(error, "errno", None), getattr(error, "winerror", None)
    if n == errno.ENOSPC or win in FULL:
        return "the drive is full"
    if isinstance(error, PermissionError) or win in HELD:
        return "another program holds one of its files, often an antivirus"
    return ""


def patient(fn, *a, **k):
    for s in WAITS:
        try:
            return fn(*a, **k)
        except PermissionError:
            time.sleep(s)
    return fn(*a, **k)


def drop(path):
    try:
        os.remove(path)
    except OSError:
        pass
