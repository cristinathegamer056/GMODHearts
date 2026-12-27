"""The town's areas from the player's files -> <out>/<area>/ground.json, picture.json, <out>/pics. KH2-derived: build folders only, never git. Optional: never stops a build.

  <kit python> -I builder/town/bake.py --kh2 <work>/kh2 --out <Out>/town [--ps2]
Files: picktown.py brings them, from a disc into the PC version's places. An area that cannot be made costs only itself: one line for the player, exit 0.
ground.json (ground.py table): {v, key, body, attack, camera, light, entries, exits}, units and axes of Garry's Mod, the area's own middle.
  body, attack   [kind, x, y, z, ..] 3 or 4 corners, counterclockwise from the open side; kind g ground, w wall, s stair step, x a wall that closes an exit,
                 l something low that only stops attacks in KH2 (D-TOWN-1)
  camera         [flags, corners ..]        light   [number of its colour (picture.json light, from 0), corners ..]
  entries        [door, x, y, z, yaw]       exits   [to, x, y, z, yaw, half across, half along the way, half up, door: the entry there]
  plate.json, plate.png  the picture of its name: plate.py
  next           only where one can walk into another area: passage.py has the fields
  tram           only where one drives round: {step, way, lo, hi}, tram.py. Its model and sounds (<area>/tram.wav, jump.wav, jumpon.wav) belong to the picture
  boards, rails  KH2's parked skateboards and the rails one grinds on: skate.py has the fields
  mobs           KH2's own groups of enemies: mobs.py has the fields. The converter gives them a file of their own (gmod/towndata.py)
picture.json (picture.py table): the layers; <out>/pics/<sha1>.dds (the PC's own bigger pictures, as they are) or .png (out of the area file; a disc build has
only these): a picture that two areas use lies there once. An area whose picture cannot be made keeps its ground.
The PC's files and the disc's give the same ground.json (2026-12-24: all parts of the area files are the same).
"""
import argparse
import hashlib
import json
import os
import shutil
import sys

from PIL import Image

if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from town import areas, gaps, glow, ground, mobs, passage, picture, plate, safe, seam, side, skate, tram  # noqa: E402
from town.picktown import TELL  # noqa: E402


COMMON = "kh2_first/original/effect/texcommon.dpd"   # the pictures many effects share; in the work folder, from a disc too (the builder needs it for more than this)


def _load(path):
    with open(path, "rb") as f:
        return f.read()


def _read(kh2, rel):
    return safe.patient(_load, os.path.join(kh2, *rel.split("/")))


def _text(t):
    """the whole table before any file is opened: a number JSON has no word for ends here"""
    return json.dumps(t, separators=(",", ":"), allow_nan=False).encode()


def _write(path, t):
    _save(path, _text(t))


def _dump(path, b):
    with open(path, "wb") as f:
        f.write(b)


def _save(path, b):
    """all of it or nothing: a picture that broke off must not serve the next area"""
    part = "%s.%d.tmp" % (path, os.getpid())   # (two areas may have the same picture at the same time)
    try:
        safe.patient(_dump, part, b)
        safe.patient(os.replace, part, path)
    except OSError:
        safe.drop(part)
        raise


def _tram(a, kh2, ard, log):
    """what the ground's table has of it | None: then there is none in this build"""
    if a.tram:
        try:
            return tram.table(ard, _read(kh2, a.obj(".mdlx")), _read(kh2, a.obj(".a.us")), a.tram[1], log)
        except Exception as e:   # a file that is not there or changed: the area stays
            log("no tram: %s: %s" % (type(e).__name__, e))
            print(TELL + "the tram of %s is not in this build%s" % (a.name, safe.why(e) and ": " + safe.why(e)))


def boards(a, ard, t, log):
    """KH2's parked skateboards and its rails into the ground's table; without them the ground is whole"""
    try:
        t.update(skate.table(a, ard))
    except Exception as e:   # a changed file
        log("no skateboards, no rails: %s: %s" % (type(e).__name__, e))


def enemies(a, ard, t, log):
    """KH2's groups of enemies into the ground's table; without them the ground is whole"""
    try:
        t.update(mobs.table(a, ard, log))
    except Exception as e:   # a changed file
        log("no enemies: %s: %s" % (type(e).__name__, e))


def _sounds(a, kh2, place, ps2, t, log):
    """<area>/<name>.wav: what it sounds like while it drives, and the two jumps onto it -> t = the picture's objects.tram says which are there, and how far they carry"""
    def read(rel):
        return _read(kh2, rel) if os.path.isfile(os.path.join(kh2, *rel.split("/"))) else None
    for name, number in (("tram", tram.LOOP), *tram.LEAPS.items()):
        try:
            b = tram.sound(read, a.sounds(), ps2, number)
            if b:
                _save(os.path.join(place, name + ".wav"), b)
                t["sound" if name == "tram" else name] = True
            else:
                log("the tram has no sound %s: not in these files" % name)
        except Exception as e:
            log("the tram has no sound %s: %s: %s" % (name, type(e).__name__, e))
    if any(k in t for k in ("sound", *tram.LEAPS)):
        t["far"] = tram.far(read(tram.INFO), a.key)


def _name(a, kh2, place, data, ps2, log):
    """KH2's picture of its name. Without one KH2's text"""
    try:
        if ps2:
            name = plate.read(data)
            name = name and plate.trim(*name)
        else:
            bar, large = a.telop()
            name = None
            if all(os.path.isfile(os.path.join(kh2, *n.split("/"))) for n in (bar, large)):
                with Image.open(os.path.join(kh2, *large.split("/"))) as im:
                    name = plate.trim(*plate.read(_read(kh2, bar), lambda _: im))
            else:
                log("KH2's picture of its name is not in these files")
        if name:
            plate.write(place, *name)
    except Exception as e:
        log("no picture of its name: %s: %s" % (type(e).__name__, e))


def _area(a, kh2, out, ps2):
    data, ard = _read(kh2, a.map), _read(kh2, a.ard)
    t, ends = ground.table(a.key, data, ard, a.on, a.doors)

    def log(x):
        print("town: %s: %s" % (a.key, x))
    drives = _tram(a, kh2, ard, log)
    if drives:
        t["tram"] = drives
    boards(a, ard, t, log)
    enemies(a, ard, t, log)
    place, pics = os.path.join(out, a.key), os.path.join(out, "pics")
    os.makedirs(place, exist_ok=True)
    _write(os.path.join(place, "ground.json"), t)
    print("town: %s: ground %d faces, attacks %d, camera %d, %d entries, %d exits, %d places where the ground ends without a wall" % (
        a.key, len(t["body"]), len(t["attack"]), len(t["camera"]), len(t["entries"]), len(t["exits"]), ends))

    _name(a, kh2, place, data, ps2, log)

    def bigger(n, name=a.hd):
        p = os.path.join(kh2, *name(n).split("/"))
        return None if ps2 or not os.path.isfile(p) else _read(kh2, name(n))

    def keep(b, ending):
        name = hashlib.sha1(b).hexdigest() + ending
        os.makedirs(pics, exist_ok=True)
        if not os.path.isfile(os.path.join(pics, name)):
            _save(os.path.join(pics, name), b)
        return name
    try:
        p = picture.table(a.key, data, a.on, bigger, keep, a.moving, log,
                          _read(kh2, COMMON) if os.path.isfile(os.path.join(kh2, *COMMON.split("/"))) else None,
                          drives and (lambda finisher: tram.lists(_read(kh2, a.obj(".mdlx")), finisher(
                              lambda n: bigger(n, lambda n: a.obj(".mdlx/-%d.dds" % n, "remastered"))))))
        if "tram" in p.get("objects", ()):
            _sounds(a, kh2, place, ps2, p["objects"]["tram"], log)
        shines = glow.on(_read(kh2, glow.SYSTEM) if os.path.isfile(os.path.join(kh2, *glow.SYSTEM.split("/"))) else None, a.key)
        if shines is None:
            print("town: %s: KH2's list of rooms does not tell whether it glows" % a.key)
        else:
            p.setdefault("glow", {"lists": []})["on"] = shines
        _write(os.path.join(place, "picture.json"), p)
        print("town: %s: %d layers, %d triangles, %d pictures, %d of them the PC's bigger ones, sky %d layers, %d moving things" % (
            a.key, len(p["layers"]), sum(len(l["tris"]) for l in p["layers"]) // 27, len(p["pics"]), sum(x["file"].endswith(".dds") for x in p["pics"]), len(p["sky"]), len(p.get("objects", {"things": ()})["things"])))
    except Exception as e:   # whatever a changed file does (also no memory left): the ground stays
        print("town: %s: picture: %s: %s" % (a.key, type(e).__name__, e))
        safe.drop(os.path.join(place, "picture.json"))   # (perhaps half written)
        print(TELL + "the %s has no pictures in this build%s: it is shown in plain colours" % (a.name, safe.why(e) and " (%s)" % safe.why(e)))


def _both(files):
    """{path: bytes}: all of them or none. First they are written beside the old ones; from there on only names change, which needs no room on the drive"""
    try:
        for p, b in files.items():
            safe.patient(_dump, p + ".tmp", b)
        try:
            for p in files:
                safe.patient(os.replace, p, p + ".old")
                safe.patient(os.replace, p + ".tmp", p)
        except OSError:
            for p in files:
                try:                       # each on its own: one that is held does not keep the other
                    if os.path.isfile(p + ".old"):
                        safe.patient(os.replace, p + ".old", p)
                except OSError as e:
                    print("town: %s cannot be put back: %s" % (p, e))
            raise
    finally:
        for p in files:
            safe.drop(p + ".tmp")
            if os.path.isfile(p):          # (else the old one is all there is)
                safe.drop(p + ".old")


def _close(a, b, t, p, many):
    """walls of ours where KH2 left a passage open to the side (gaps.py) -> what there is to say"""
    ra, rb = t[a.key]["next"][-1], t[b.key]["next"][-1]
    solid, spots = passage.standing(t[a.key], ra, t[b.key], rb)
    thin = list({(int(x // 48), int(y // 48)): (x, y, z) for x, y, z in spots}.values())
    new, left = gaps.close((a.key, p[a.key], (0, 0, 0)), (b.key, p[b.key], ra["at"]), solid, thin, many)
    ra["walls"] += new
    if len(passage.standing(t[a.key], ra, t[b.key], rb)[1]) < 0.98 * len(spots):
        raise ValueError("a wall beside the passage would stand in the way")
    for part, faces in zip(("attack", "camera"), gaps.rays(new, t[a.key]["camera"])):
        t[a.key][part] += faces    # (at the end: the row's numbers stay)
    return "%d gap closed beside the way to %s, %d looks still end in nothing" % (len(new), b.key, left)


def _passage(a, b, kh2, path):
    """the way between two areas: their ground (passage.py), both pictures (seam.py), what is open beside it (gaps.py). All of it or nothing of it is written -> what there is to say"""
    for x in (a, b):
        if not os.path.isfile(path[x.key][1]):
            raise ValueError("no picture of the %s" % x.name)
    t, p = ({x.key: json.loads(safe.patient(_load, path[x.key][k])) for x in (a, b)} for k in (0, 1))
    for k, row in passage.join(*((x.key, x.number, _read(kh2, x.map), t[x.key]) for x in (a, b))).items():
        t[k].setdefault("next", []).append(row)
    u = seam.join(*((k, p[k], t[k]["next"][-1], t[k]) for k in (a.key, b.key)), mixed=b.number in a.mixed, seen=b.number in a.seen)
    say = ["one can walk to %s, both drawn together, seam %.0f u from the passage's middle" % (b.key, u)]
    many = dict(zip(a.shared, a.gaps)).get(b.key, 0)
    if many:
        say.append(_close(a, b, t, p, many))
    two = os.environ.get(areas.CHECK) == "1" and seam.twice((a.key, p[a.key], (0, 0, 0)), (b.key, p[b.key], t[a.key]["next"][-1]["at"]))
    if two:
        say.append("%d places are drawn twice in one plane with another light beside the way to %s, %.0f u2, the largest %s" % (
            len(two), b.key, sum(x[0] for x in two), [round(x) for x in max(two)]))
    _both({q: _text(x[k]) for x, n in ((t, 0), (p, 1)) for k in (a.key, b.key) for q in (path[k][n],)})
    return say


def _groups(rows, done):
    """the areas that hang together by passages, each such group a tuple in the order of rows; the others are in none"""
    there, of = {a.key: a for a in rows if a.key in done}, {}
    for a in there.values():
        for k in a.shared:
            if k in there:
                both = of.get(a.key, [a.key]) + [x for x in of.get(k, [k]) if x not in of.get(a.key, [a.key])]
                of.update((x, both) for x in both)
    seen = []
    for a in there.values():
        if a.key in of and of[a.key] not in seen:
            seen.append(of[a.key])
    return [tuple(a for a in there.values() if a.key in g) for g in seen]


def _passages(rows, done, kh2, out, ps2=False, jobs=1):
    """where one can walk from one area into another. Whatever goes wrong: the door keeps KH2's fade and both areas stay as they are; one whose table is lost over it is taken out
    of done"""
    for lost in side.each(_ways, [(g, kh2, out, ps2) for g in _groups(rows, done)], jobs):
        for k in lost:
            done.remove(k)


def _begun(at):
    """has somebody already written a passage into this area, or half of one"""
    p = os.path.join(at, "ground.json")
    return not os.path.isfile(p) or any(n.endswith((".old", ".tmp")) for n in os.listdir(at)) or b'"next":' in safe.patient(_load, p)


def _ways(rows, kh2, out, ps2):
    """the passages of areas that hang together -> the keys of those that are lost over it"""
    done, lost = [a.key for a in rows], []
    if any(_begun(os.path.join(out, k)) for k in done):        # (a process that ended in the middle of it)
        lost = [a.key for a in rows if not _make(a, kh2, out, ps2)]
        done = [k for k in done if k not in lost]
    rows = {a.key: a for a in rows}
    for a in rows.values():
        for b in (rows[k] for k in a.shared if a.key in done and k in done):
            path = {k: [os.path.join(out, k, n) for n in ("ground.json", "picture.json")] for k in (a.key, b.key)}
            had = [x for x in (a, b) if os.path.isfile(path[x.key][1])]
            try:
                for s in _passage(a, b, kh2, path):
                    print("town: %s: %s" % (a.key, s))
            except Exception as e:
                print("town: %s: the way to %s keeps KH2's fade: %s: %s" % (a.key, b.key, type(e).__name__, e))
                for x in (a, b):
                    why = safe.why(e) and ": " + safe.why(e)
                    if not os.path.isfile(path[x.key][0]):
                        done.remove(x.key)
                        lost.append(x.key)
                        print(TELL + "the %s is not in this build%s" % (x.name, why))
                    elif x in had and not os.path.isfile(path[x.key][1]):
                        print(TELL + "the %s has no pictures in this build%s: it is shown in plain colours" % (x.name, why))
    return lost


def _tidy(out, done):
    """pictures of an area that broke off half way"""
    names = set()
    for d in done:
        p = os.path.join(out, d, "picture.json")
        try:
            names |= {x["file"] for x in json.loads(_load(p))["pics"]} if os.path.isfile(p) else set()
        except (OSError, ValueError, KeyError, TypeError) as e:   # that area's pictures alone: the converter says it to the player
            print("town: %s: picture.json: %s: %s" % (d, type(e).__name__, e))
    pics = os.path.join(out, "pics")
    for n in os.listdir(pics) if os.path.isdir(pics) else ():
        if n not in names:
            safe.drop(os.path.join(pics, n))
            if os.path.isfile(os.path.join(pics, n)):   # somebody has it open: one file too many, no reason to end
                print("town: %s stays" % n)
    if os.path.isdir(pics) and not os.listdir(pics):
        os.rmdir(pics)


def _make(a, kh2, out, ps2):
    """one area -> is it made. Begins anew if there is something of it already"""
    shutil.rmtree(os.path.join(out, a.key), ignore_errors=True)
    gone = [r for r in (a.map, a.ard) if not os.path.isfile(os.path.join(kh2, *r.split("/")))]
    if gone:
        print("town: %s: not there: %s" % (a.key, " ".join(gone)))
        return False
    try:
        _area(a, kh2, out, ps2)
        return True
    except Exception as e:   # whatever a changed file does, the other areas are made
        shutil.rmtree(os.path.join(out, a.key), ignore_errors=True)
        print("town: %s: %s: %s" % (a.key, type(e).__name__, e))
        w = safe.why(e)
        print(TELL + ("the %s is not in this build: %s" % (a.name, w) if w else "the %s cannot be made from your game's files: not in this build" % a.name))
        return False


def bake(kh2, out, ps2=False, rows=None, jobs=1):
    """jobs = how many areas at a time (side.py). -> [the keys of the areas that are made], also in <out>/made.json (no such file: a build older than the town). A file that is not there: picktown.py has
    told the player"""
    shutil.rmtree(out, ignore_errors=True)
    rows = rows or tuple(areas.AREAS.values())
    os.makedirs(out, exist_ok=True)   # (a file of an earlier run may be held: made.json does not name it)
    done = [a.key for a, made in zip(rows, side.each(_make, [(a, kh2, out, ps2) for a in rows], jobs)) if made]
    _passages(rows, done, kh2, out, ps2, jobs)
    _tidy(out, done)
    _write(os.path.join(out, "made.json"), {"v": 1, "made": done})
    return done


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kh2", "out"):
        ap.add_argument("--" + k, required=True)
    ap.add_argument("--ps2", action="store_true")
    a = ap.parse_args(argv)
    try:
        bake(a.kh2, a.out, a.ps2, jobs=side.jobs())
    except Exception as e:   # only a map: the build goes on whatever happens here
        shutil.rmtree(a.out, ignore_errors=True)
        print("town: %s: %s" % (type(e).__name__, e))
        print(TELL + "not in this build" + (safe.why(e) and ": " + safe.why(e)))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")
    sys.exit(main())
