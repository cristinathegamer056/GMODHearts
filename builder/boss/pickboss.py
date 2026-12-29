"""Fetch the files of the bosses and of the Heartless and Nobodies (mobs.py) into <work>/kh2. Optional: never stops a build. Only for a build from the PC version.

  <kit python> -I builder/boss/pickboss.py --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir>
List: kh2_bosses.json beside this file (names, sizes, sha256 only), apart from sorabuild's kit/kh2_files.json on purpose: there one missing or changed file stops
the whole build. A file that is not the original one is taken away again: without his model, motions or script he is left out, without a sound bank he is silent,
without his effects' pictures he has none. (Some files of theirs are in the main list: the motions, and more, of the Dusk, Large Body, Armored Knight and Samurai, whose
reaction commands sorabuild's mine_actors.py reads, obj/M_EX990.mset for the Reversal.
A disc is checked as a whole: there all of them are in its main list.) At most one `bosses and enemies: ..` line, exit 0 always. Run before sorabuild reads the
sounds. Log <work>/logs/_kh2bosses.log; <work>/done/_kh2bosses = this list and install are done.
"""
import argparse
import json
import os
import re
import sys

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from boss import roster  # noqa: E402
from hud import picklooks  # noqa: E402

LIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "kh2_bosses.json")
# what of a character is no object of his (roster.py obj, set2, hands): his sound bank (= mine_sounds.py SE_BANK), his voices, his mission
MORE = {"roxas": ("se393.win32.scd", "n_roxas.win32.scd", "EH21_MS101.bar"), "axel": ("se262.win32.scd", "n_axel_re.win32.scd", "TT20_MS603_RE.bar"),
        "sephiroth": ("se363.win32.scd", "sephiroth.win32.scd", "HB01_MS601.bar"), "shadow": ("se201.win32.scd",), "dusk": ("se214.win32.scd",),
        "soldier": ("se200.win32.scd",), "neoshadow": ("se236.win32.scd",), "largebody": ("se202.win32.scd",), "hookbat": ("se205.win32.scd",),
        "knocker": ("se288.win32.scd",), "thruster": ("se252.win32.scd",), "knight": ("se282.win32.scd",), "creeper": ("se255.win32.scd",), "samurai": ("se268.win32.scd",),
        "dancer": ("se269.win32.scd",)}
SOUND = re.compile(r"/(se|voice)/.*\.win32\.scd$")


def whose(rel):
    """the name of him whose file this is, None = of nobody here"""
    for n, more in MORE.items():
        b = roster.BOSSES[n]
        if any("/obj/%s." % o in rel for o in (b.obj, b.set2, *b.hands.values()) if o) or rel.rsplit("/", 1)[-1] in more:
            return n
    return None


def _parts(rows):
    out = {}
    for r in rows:
        out.setdefault(whose(r[0]), []).append(r)
    return out


def pick(kit, image, work, run=picklooks._run, lst=LIST):
    with open(lst, encoding="utf-8") as f:
        rows = json.load(f)["files"]
    path = lambda rel: os.path.join(work, "kh2", rel)   # noqa: E731
    sounds = lambda: {r[0] for r in rows if SOUND.search(r[0]) and os.path.isfile(path(r[0]))}   # noqa: E731
    before = sounds()
    r = picklooks.pick_list(kit, image, work, lst, "_kh2bosses", _parts, {"no tool": "bosses and enemies: kh2pick did not run ({e}): no bosses, no Heartless and Nobodies"}, run)
    if r in ("partly", "crash"):
        gone = []
        for rel, size, sha in rows:
            if not picklooks._original(path(rel), size, sha):   # kh2pick writes a changed file too
                gone.append(whose(rel).capitalize())
                if os.path.isfile(path(rel)):
                    os.remove(path(rel))
        print("bosses and enemies: the files of %s are not all there or not the original ones (modded KH2?): left out, or without sounds or effects, see %s"
              % (", ".join(dict.fromkeys(gone)) or "nobody", os.path.join(work, "logs", "_kh2bosses.log")))
    if sounds() != before:   # sorabuild's step sounds_mine is done once: a bank that comes later would stay silent (steps/sounds.py mine_stale)
        mark = os.path.join(work, "sounds_mine_mode.txt")
        if os.path.isfile(mark):
            os.remove(mark)
    return r


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("work", "kit", "image"):
        ap.add_argument("--" + k, required=True)
    a = ap.parse_args(argv)
    try:
        pick(a.kit, a.image, a.work)
    except Exception as e:  # Sora does not hang on them: the build goes on whatever happens here
        print("bosses and enemies: %s: %s: some are left out of this build" % (type(e).__name__, e))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
