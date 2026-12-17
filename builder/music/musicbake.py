"""KH2's field and battle music, cut for a loop without a gap (music plan task 1; method: our notes 7, 8).

  <kit python> -I builder/music/musicbake.py --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir> --out <Out>/music
                                             [--music all | tt | tt,hb | none] [--ps2 [--iso <disc image>]]
Run by tools/Build-KH2.ps1 (-Music). Writes (made from the player's own KH2: never commit):
  <out>/<nnn>_i.ogg   the track from its start to 6 s past the loop start (or to its end, if that comes first)
  <out>/<nnn>_l.ogg   the loop alone: loop start to loop end, to the sample
  <out>/music.json    {v, sets: [{id, name, field, battle}], tracks: {nnn: {rate, loop_start, loop_len, intro_len}}} (samples)
The game plays the intro file once, crossfades into the loop file in those 6 s and lets the engine repeat that file.
KH2's own Vorbis packets are copied (oggcut.py): no encoder, no loss. Sets: kh2_music.json (one main pair per world). Tool: the
kit's kh2pick (the list in the same file). Optional: whatever is missing costs the music only. One `music: ...` line; exit 0,
or 2 for a set name that does not exist. Log: <work>/logs/_kh2music.log.
A PS2 disc holds notes and instruments, not recordings: with --ps2 --iso the songs are played by our model of the PS2's sound
driver and chip and encoded by our own encoder (ps2music.py); --ps2 alone = no music.
--music all also takes every other song (kh2_music.json "extra"): boss, story and other worlds' songs, for the lists in the mod's menu.
"""
import argparse
import json
import os
import re
import shutil
import struct
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # python -I leaves the script's folder out
import oggcut  # noqa: E402

LIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "kh2_music.json")
PICK = ("tools", "kh2pick", "kh2pick.exe")
OVERLAP = 6      # s of the loop at the end of the intro file: room to align the two channels and crossfade


def load_list():
    with open(LIST, encoding="utf-8") as f:
        return json.load(f)


def number(rel):
    return re.search(r"music(\d{3})\.", rel)[1]


def choose(want):
    sets = load_list()["sets"]
    w = {s.strip().lower() for s in want.split(",") if s.strip()}
    if w <= {"none"}:
        return []
    if w == {"all"}:
        return sets
    bad = sorted(w - {s["id"] for s in sets})
    if bad:
        raise ValueError(f"unknown music set {', '.join(bad)} (there are: {', '.join(s['id'] for s in sets)}; all; none)")
    return [s for s in sets if s["id"] in w]


def _run(cmd, env=None, stdin=None):
    r = subprocess.run(cmd, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    return r.returncode, r.stdout


class _Tools:
    def __init__(self, kit, log, run):
        self.kit, self.log, self.run = kit, log, run

    def __call__(self, tool, args, env=None):
        rc, text = self.run([os.path.join(self.kit, *tool)] + args, env=env)
        with open(self.log, "ab") as f:
            f.write(f"== {tool[-1]} {' '.join(args)} -> {rc}\n".encode("utf-8", "replace") + text + b"\n")
        if rc != 0:
            raise ValueError(f"{tool[-1]} failed ({rc})")
        return text.decode("utf-8", "replace")


def _extract(tools, image, work, need):
    """the SCD files of the track numbers -> {number: path}; a file that is there is not read again. They are written to a
    folder of their own and moved once kh2pick is done: a run that is stopped leaves no half file in <work>/kh2"""
    dst, tmp = os.path.join(work, "kh2"), os.path.join(work, "_kh2music.tmp")
    rows = [r for r in load_list()["files"] if number(r[0]) in need]

    def there(r):
        p = os.path.join(dst, r[0])
        return os.path.isfile(p) and os.path.getsize(p) > 0
    todo = [r for r in rows if not there(r)]
    if todo:
        one = os.path.join(work, "logs", "_kh2music.json")
        with open(one, "w", encoding="utf-8") as f:
            json.dump({"files": todo}, f)
        shutil.rmtree(tmp, ignore_errors=True)
        try:
            tools(PICK, [image, one, tmp], dict(os.environ, DOTNET_ROOT=os.path.join(tools.kit, "dotnet")))
        except ValueError:      # rc 1 = missing or not the original (a player's own music is fine); decided per track below
            pass
        for r in todo:
            p = os.path.join(tmp, r[0])
            if os.path.isfile(p):
                os.makedirs(os.path.dirname(os.path.join(dst, r[0])), exist_ok=True)
                os.replace(p, os.path.join(dst, r[0]))
        shutil.rmtree(tmp, ignore_errors=True)
    return {number(r[0]): os.path.join(dst, r[0]) for r in rows if there(r)}


def cut(ogg, once=False):
    """-> (intro file, loop file, the track's row in music.json); once: a song KH2 plays once (no loop in it) starts over at its end"""
    t = oggcut.Track(ogg)
    if not t.loop and not once:
        raise ValueError("no loop in this track")
    a, b = (t.loop[0], t.loop[1] + 1) if t.loop else (1, t.length)                      # KH2's loop end is the last sample itself
    if not 0 <= a < b <= t.length:
        raise ValueError(f"loop {a}..{b} does not fit a track of {t.length} samples")
    i = min(b, a + OVERLAP * t.rate)
    return t.cut(0, i), t.cut(a, b), {"rate": t.rate, "loop_start": a, "loop_len": b - a, "intro_len": i}


def _track(scd, n, out, again=None, once=False):
    """again() -> the path of a fresh extract | None: called once when this file cannot be cut (a damaged copy in <work>)"""
    with open(scd, "rb") as f:
        d = f.read()
    try:
        intro, loop, row = cut(oggcut.unwrap(d), once)
    except (ValueError, IndexError, struct.error):
        if not again:
            raise
        os.remove(scd)                                   # our own extract, never the game's file
        new = again()
        if not new:
            raise
        try:
            return _track(new, n, out, once=once)
        except (ValueError, IndexError, struct.error):
            os.remove(new)                               # the next build asks the game again
            raise
    for part, d in (("i", intro), ("l", loop)):
        with open(os.path.join(out, f"{n}_{part}.ogg"), "wb") as f:
            f.write(d)
    return row


def _ps2(iso, need, out, log):
    import ps2music

    def note(line):
        with open(log, "a", encoding="utf-8") as f:
            f.write(line + "\n")
    return ps2music.tracks(iso, need, out, OVERLAP, log=note)


def bake(kit, image, work, out, want="all", ps2=False, run=_run, iso=""):
    """"ok" | "none" (no <out>); prints one line"""
    sets = choose(want)
    shutil.rmtree(out, ignore_errors=True)

    def none(why):
        shutil.rmtree(out, ignore_errors=True)
        print(f"music: no music ({why})")
        return "none"
    if not sets:
        return none("-Music none")
    if ps2 and not iso:
        return none("a PS2 build needs --iso to play the disc's songs")
    if not ps2 and not os.path.isfile(os.path.join(kit, *PICK)):
        return none(f"{PICK[-1]} is not in this kit")
    os.makedirs(os.path.join(work, "logs"), exist_ok=True)
    log = os.path.join(work, "logs", "_kh2music.log")
    open(log, "w").close()
    tools = _Tools(kit, log, run)
    need = {n for s in sets for n in (s["field"], s["battle"])}
    extra = load_list().get("extra", []) if len(sets) == len(load_list()["sets"]) else []     # the other songs: for the lists in the menu
    need |= set(extra)
    os.makedirs(out, exist_ok=True)
    if ps2:
        done = _ps2(iso, need, out, log)
    else:
        scd = _extract(tools, image, work, need)
    tracks, good, bad = {}, [], []
    for s in sets:
        mine = {}
        try:
            for n in (s["field"], s["battle"]):
                if n not in tracks:
                    if ps2:
                        if not isinstance(done.get(n), dict):
                            raise ValueError(f"track {n}: {done.get(n)}")
                        mine[n] = done[n]
                        continue
                    if n not in scd:
                        raise ValueError(f"track {n} not found in KH2")
                    mine[n] = _track(scd[n], n, out, lambda: _extract(tools, image, work, {n}).get(n))
            tracks.update(mine)
            good.append(s)
        except (ValueError, OSError, IndexError, struct.error) as e:
            with open(log, "a", encoding="utf-8") as f:
                f.write(f"left out: {s['id']}: {e}\n")
            bad.append(s["id"])
    for n in extra if good else []:    # one by one: a missing song costs that song only (a disc has no one-time and no Steam / Epic extra songs)
        try:
            if ps2:
                if not isinstance(done.get(n), dict):
                    raise ValueError(str(done.get(n)))
                tracks[n] = done[n]
            elif n not in scd:
                raise ValueError("not found in KH2")
            else:
                tracks[n] = _track(scd[n], n, out, lambda: _extract(tools, image, work, {n}).get(n), once=True)
        except (ValueError, OSError, IndexError, struct.error) as e:
            with open(log, "a", encoding="utf-8") as f:
                f.write(f"left out: song {n}: {e}\n")
    for f in os.listdir(out):          # a set that broke off after its first track
        if f[:3] not in tracks:
            os.remove(os.path.join(out, f))
    if not good:
        return none(f"left out: {' '.join(bad)}, see {log}")
    with open(os.path.join(out, "music.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"v": 1, "sets": good, "tracks": tracks}, f, indent=1)
    mb = sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out)) / 1e6
    print(f"music: {len(good)} set{'s' if len(good) > 1 else ''} ({' '.join(s['id'] for s in good)}), {len(tracks)} tracks, {mb:.1f} MB"
          + (f"; left out: {' '.join(bad)}, see {log}" if bad else ""))
    return "ok"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kit", "image", "work", "out"):
        ap.add_argument("--" + k, required=k != "image", default="")
    ap.add_argument("--music", default="all")
    ap.add_argument("--ps2", action="store_true")
    ap.add_argument("--iso", default="", help="with --ps2: the KH2 Final Mix disc image to play the songs from")
    ap.add_argument("--check", action="store_true", help="only check the --music names")
    a = ap.parse_args(argv)
    try:
        choose(a.music)
    except ValueError as e:
        print(f"music: {e}")
        return 2
    if a.check:
        return 0
    try:
        bake(a.kit, a.image, a.work, a.out, a.music, a.ps2, iso=a.iso)
    except Exception as e:  # optional: the build goes on whatever happens here
        shutil.rmtree(a.out, ignore_errors=True)
        print(f"music: no music ({type(e).__name__}: {e})")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")
    sys.exit(main())
