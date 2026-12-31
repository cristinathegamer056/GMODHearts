"""KH2's own stained glass, the floor of the fight against Roxas, from the player's own files: <out>/arena.json + pictures (KH2-derived: build folders
only, never git). Run by tools/Build-KH2.ps1; builder/gmod/arenadata.py makes the game's files of it.

  <kit python> -I builder/arena/glassbake.py --pick --kit <kit> --image <KH2 Image/en or Image/dt> --work <work dir>     the PC's files -> <work>/kh2
  <kit python> -I builder/arena/glassbake.py --pick --iso <PS2 disc image> --work <work dir>                             the disc's file -> <work>/kh2
  <kit python> -I builder/arena/glassbake.py --kh2 <work>/kh2 --out <dir> [--ps2]

Reads kh2_fifth/original/map/eh21.map (Roxas' room, Story and Data; the platform itself, not a street: DATA) and, on a PC build, its HD pictures
kh2_fifth/remastered/map/eh21.map/-<n>.dds. --ps2: the disc's own pictures, inside the .map, and never an HD one, even if it lies there (decided,
2026-12-22). Optional as a whole: the rest of the build stands. The file lists (kh2_glass.json, ps2_glass.json: hashes of the Epic copy and of the one
known disc) are apart from sorabuild's on purpose: there one changed file (a player's retextured floor) stops the whole build. Here other bytes (Steam's
copy, a mod) are used if they read as KH2's floor: PIECES pieces laid on a flat circle of RADIUS, all their pictures square and of one size. Only a
missing or unreadable file means no platform. Either way one line that starts with TELL, in plain words: tools/Setup.ps1 shows those to the player.

Data Axel's room (map/tt20.map, no glass: a floor and a ceiling in layers) is read by roombake.py, Sephiroth's (map/hb01.map: rock, sky, the line of its cliffs) by
depthsbake.py, both written beside it; each room is optional alone. So are those of Saix, Xaldin, Xigbar and Larxene (LANDS: <boss>room.py; what they share: landbake.py).

arena.json = {"v": 1, "axel": roombake.py's entry, "sephiroth": depthsbake.py's, "saix", "xaldin", "xigbar", "larxene": their modules', "roxas": {glass: "<png>", side: px, r: cm, source: "pc" | "ps2",
    glow: {pic, r, strength},                                a blurred copy, for added light over the glass: strength x its colour
    clouds: {pics: ["<png>"..], layers: [{pic (0-based), solid, add, u, v (pictures per GFR), tris: [x, up, z, u, v, light, alpha, ..]}]},
    wall: the same, all solid and still: the tower the glass is the top of, r 1213 to 1250 cm, 124 m down into the dark (its light goes to 0)}}
  places   cm, the room model's axes: x LEFT, up, z forward (the fight's own x is right: core/arenadata.lua gmod). The glass picture covers -r .. r both ways: its column grows with x, its row with z.
           At the fight's start Sora stands at z -180 and Roxas at z 170 (DATA ard/eh21.ard, FOOTAGE): from Sora to Roxas = down the picture
  light, alpha   0..255 = none .. the picture as it is
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from collections import namedtuple

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(HERE))
from arena import depthsbake, kh2map, larxeneroom, roombake, saixroom, shine, xaldinroom, xigbarroom  # noqa: E402

MAP = "kh2_fifth/original/map/eh21.map"
HD = "kh2_fifth/remastered/map/eh21.map/-%d.dds"
LANDS = {"sephiroth": depthsbake, "saix": saixroom, "xaldin": xaldinroom, "xigbar": xigbarroom, "larxene": larxeneroom}   # rooms with a sky: MAP and bake(kh2, out, ps2, log)
AREA = {"roxas": "/map/eh21.map", "axel": "/map/tt20.map", **{n: m.MAP[m.MAP.index("/map/"):] for n, m in LANDS.items()}}   # whose files are whose in the lists
TELL = "glass platform: "
PIECES, RADIUS = 16, 1250.0          # DATA map/eh21.map
SIDE = {"pc": 4096, "ps2": 1024}     # the glass put together: its 4 x 4 pictures of 1024 / 256 px in about their own sharpness
FLAT = 0.5                           # cm: what of the model counts as the floor
FIT = 0.03                           # how far a corner may lie from where a straight picture would have it (of its side; measured up to 0.01 = 6 cm at the rim)
# FOOTAGE (one frame of the Data fight, camera fitted): the video = the picture + a copy blurred by 9 px of a 960 px wide view, about 20 cm there. How
# strong: measured in the game with arenadata.py's materials against that frame (best 0.60 with the PC's, 0.55 with the disc's pictures; at 0.87, the
# offline fit, 46 % of the glass was burnt out, in the video 28 %)
GLOW, BLUR, OVER, GLOW_SIDE = 0.55, 20.0, 70.0, 512
Piece = namedtuple("Piece", "tex ux uz xz uv")   # ux = (a, b): u = a x + b, uz: v = a z + b, about; xz, uv (n, 3, 2): its triangles, exactly
Floor = namedtuple("Floor", "pieces r")


def _laid(pos, uv, axis):
    x, u = pos[:, 0 if axis == 0 else 2].astype(np.float64), uv[:, axis]
    a, b = np.polyfit(x, u, 1)
    if a <= 0 or np.abs(a * x + b - u).max() > FIT:
        raise ValueError("the floor's pictures are not laid straight")
    return a, b


def floor(data):
    by = {}
    for c in kh2map.chunks(_part(data, 4, "MAP")):
        p = c.pos.reshape(-1, 3)
        if np.abs(p[:, 1]).max() < FLAT:
            by.setdefault(c.tex, []).append((p, c.uv.reshape(-1, 2)))
    if not by:
        raise ValueError("no flat floor in the room")
    pieces, r = [], 0.0
    for tex, got in sorted(by.items()):
        p, uv = (np.concatenate(x) for x in zip(*got))
        pieces.append(Piece(tex, _laid(p, uv, 0), _laid(p, uv, 1), p[:, (0, 2)].reshape(-1, 3, 2).astype(np.float64), uv.reshape(-1, 3, 2)))
        r = max(r, float(np.hypot(p[:, 0], p[:, 2]).max()))
    if len(pieces) != PIECES or abs(r - RADIUS) > RADIUS / 100:
        raise ValueError("a floor of %d pieces, r %.0f cm" % (len(pieces), r))
    return Floor(pieces, r)


def _sizes(shapes, low, one):
    """the pictures' (h, w): sides that are powers of two; one: square, and all the same"""
    for h, w in shapes:
        if min(h, w) < low or max(h, w) > 4096 or h & h - 1 or w & w - 1 or one and (h != w or (h, w) != shapes[0]):
            raise ValueError("a picture of %d x %d" % (w, h))


def _list(ps2):
    """[[place in the extract, size, sha256]]"""
    with open(os.path.join(HERE, "ps2_glass.json" if ps2 else "kh2_glass.json"), encoding="utf-8") as f:
        return [[r[0], r[-2], r[-1]] for r in json.load(f)["files"]]


def changed(kh2, ps2, name="roxas"):
    """the files of that boss's room that are there but are not the list's"""
    out = []
    for rel, size, sha in _list(ps2):
        if next((n for n, area in AREA.items() if area in rel), "roxas") != name:
            continue
        p = os.path.join(kh2, *rel.split("/"))
        if os.path.isfile(p):
            with open(p, "rb") as f:
                b = f.read()
            if len(b) != size or hashlib.sha256(b).hexdigest() != sha:
                out.append(rel)
    return out


def _part(data, kind, name):
    for t, n, b in kh2map.parts(data):
        if (t, n) == (kind, name):
            return b
    raise ValueError("no part %s (%d) in the room file" % (name, kind))


def assemble(fl, picture, side):
    """the floor's pictures (picture(tex) -> (h, w, 3) uint8) as one, side x side for -r .. r"""
    out = Image.new("RGB", (side, side))
    step = 2 * fl.r / side
    first = lambda cm: int(np.ceil((cm + fl.r) / step - 0.5))   # noqa: E731 - the first pixel whose middle lies at or after cm

    def lay(p, pad, size, m, box, tri=None):
        """m: (u, v) = m @ (x, z, 1); box: x0, x1, z0, z1 in cm; tri: only inside it"""
        a, b, c, d = max(first(box[0]), 0), min(first(box[1]) + (tri is not None), side), max(first(box[2]), 0), min(first(box[3]) + (tri is not None), side)
        if b <= a or d <= c:
            return
        k = m * np.array([[size[0]], [size[1]]])        # -> the picture's pixels, 4 further in on the padded one
        o = k @ np.array([a * step - fl.r, c * step - fl.r, 1.0]) + 4
        got = pad.transform((b - a, d - c), Image.Transform.AFFINE, (k[0, 0] * step, k[0, 1] * step, o[0], k[1, 0] * step, k[1, 1] * step, o[1]),
                            Image.Resampling.BICUBIC)
        mask = None
        if tri is not None:
            x, z = (np.arange(a, b) + 0.5) * step - fl.r, (np.arange(c, d) + 0.5)[:, None] * step - fl.r
            t = np.linalg.inv(np.c_[tri[1] - tri[0], tri[2] - tri[0]])
            e1, e2 = (t[i, 0] * (x - tri[0, 0]) + t[i, 1] * (z - tri[0, 1]) for i in (0, 1))
            near = 1e-6
            mask = Image.fromarray(((e1 >= -near) & (e2 >= -near) & (e1 + e2 <= 1 + near)).astype(np.uint8) * 255)
        out.paste(got, (a, c), mask)

    ready = []
    for p in fl.pieces:
        im = picture(p.tex)
        # its last row again round it: nothing dark creeps in at the seams
        ready.append((p, Image.fromarray(np.pad(im, ((4, 4), (4, 4), (0, 0)), "edge")), (im.shape[1], im.shape[0])))
    for p, pad, size in ready:           # first each picture as far as it goes, past the rim too
        (ax, bx), (az, bz) = p.ux, p.uz
        lay(p, pad, size, np.array([[ax, 0, bx], [0, az, bz]]), (-bx / ax, (1 - bx) / ax, -bz / az, (1 - bz) / az))
    for p, pad, size in ready:           # then what the floor shows of it, triangle by triangle
        for xz, uv in zip(p.xz, p.uv):
            corner = np.c_[xz, np.ones(3)]
            if abs(np.linalg.det(corner)) > 1e-3:
                lay(p, pad, size, np.linalg.solve(corner, uv).T, (xz[:, 0].min(), xz[:, 0].max(), xz[:, 1].min(), xz[:, 1].max()), xz)
    return out


def glow(glass, r):
    """-> (picture, its r): blurred in KH2's own colours, reaching OVER cm past the rim"""
    big = r + OVER
    inner = round(GLOW_SIDE * r / big / 2) * 2
    small = np.asarray(glass.resize((inner, inner), Image.Resampling.BOX)).copy()
    at = (np.arange(inner) + 0.5) / inner * 2 - 1
    small[np.hypot(*np.meshgrid(at, at)) > 1] = 0
    page = Image.new("RGB", (GLOW_SIDE, GLOW_SIDE))
    page.paste(Image.fromarray(small), ((GLOW_SIDE - inner) // 2,) * 2)
    return page.filter(ImageFilter.GaussianBlur(BLUR * GLOW_SIDE / 2 / big)), big


def clouds(data):
    """the sky's layers in KH2's order"""
    return _layers(sorted(kh2map.chunks(_part(data, 4, "SK0")), key=lambda c: c.order), kh2map.scrolls(_part(data, 7, "SK0")))


def wall(data):
    """everything of the room's model that is not the floor, by picture"""
    return _layers(sorted((c for c in kh2map.chunks(_part(data, 4, "MAP")) if np.abs(c.pos[..., 1]).max() >= FLAT), key=lambda c: c.tex), {})


def _layers(chunks, move):
    """neighbours of one kind joined"""
    out = []
    for c in chunks:
        if c.sub or c.scroll and c.scroll - 1 not in move:
            raise ValueError("a layer of an unknown kind")
        u, v = move[c.scroll - 1] if c.scroll else (0, 0)
        light = np.minimum(np.rint(c.rgba[..., :3].mean(-1) * 255 / 128), 255)
        alpha = np.minimum(np.rint(c.rgba[..., 3] * 255 / 128), 255) if c.alpha else np.full(light.shape, 255)
        rows = np.concatenate([np.rint(c.pos), np.round(c.uv, 4), light[..., None], alpha[..., None]], -1).reshape(-1, 7)
        tris = [int(x) if k % 7 not in (3, 4) else round(float(x), 4) for k, x in enumerate(rows.reshape(-1).tolist())]
        row = {"pic": c.tex, "solid": not c.alpha, "add": c.add, "u": round(u, 7), "v": round(v, 7)}
        if out and all(out[-1][k] == row[k] for k in row):
            out[-1]["tris"] += tris
        else:
            out.append(dict(row, tris=tris))
    return out


def _roxas(kh2, out, ps2, log=print):
    with open(os.path.join(kh2, *MAP.split("/")), "rb") as f:
        data = f.read()
    source = "ps2" if ps2 else "pc"
    fl, sky, below = floor(data), clouds(data), wall(data)
    n_map = len(kh2map.pictures(_part(data, 7, "MAP"))) if ps2 else int(np.frombuffer(_part(data, 7, "MAP"), "<u4", 1, 12)[0])
    if ps2:
        got = {k: p[..., :3] for k, p in enumerate(kh2map.pictures(_part(data, 7, "MAP")) + kh2map.pictures(_part(data, 7, "SK0")))}
        picture = got.__getitem__
    else:
        def picture(k):
            with Image.open(os.path.join(kh2, *(HD % k).split("/"))) as im:
                return np.asarray(im.convert("RGB"))
    pics = [n_map + k for k in range(max(x["pic"] for x in sky) + 1)]
    sides = sorted({x["pic"] for x in below})
    ready = {k: picture(k) for k in [p.tex for p in fl.pieces] + pics + sides}
    _sizes([ready[p.tex].shape[:2] for p in fl.pieces], 128, True)
    _sizes([ready[k].shape[:2] for k in pics + sides], 16, False)
    os.makedirs(out)
    save = lambda im, name: im.save(os.path.join(out, name), compress_level=1) or name   # noqa: E731
    glass = assemble(fl, ready.__getitem__, SIDE[source])
    lit, big = glow(glass, fl.r)
    glows = {"shine": True} if shine.room(kh2, MAP, data, log) else {}   # (DATA: the glass and the tower below it, each piece)
    return {**glows, "glass": save(glass, "roxas_glass.png"), "side": SIDE[source], "r": round(fl.r, 3), "source": source,
            "glow": {"pic": save(lit, "roxas_glow.png"), "r": round(big, 3), "strength": GLOW},
            "clouds": {"pics": [save(Image.fromarray(ready[k]), "roxas_cloud%d.png" % i) for i, k in enumerate(pics)], "layers": sky},
            "wall": {"pics": [save(Image.fromarray(ready[k]), "roxas_wall%d.png" % i) for i, k in enumerate(sides)],
                     "layers": [dict(x, pic=sides.index(x["pic"])) for x in below]}}


def _axel(kh2, out, ps2, log):
    os.makedirs(out)
    return roombake.bake(kh2, out, ps2, log)


def _land(name, kh2, out, ps2, log):
    os.makedirs(out)
    return LANDS[name].bake(kh2, out, ps2, log)


def _room(name, kh2, out, ps2, log):
    """one boss's room, made in a folder of its own, then its pictures moved to out -> its entry | "none" | "failed", and the player's line when it is not there"""
    where, make, start = {"roxas": (MAP, _roxas, "its file was"), "axel": (roombake.MAP, _axel, "the file of Axel's room was"),
                          **{n: (m.MAP, lambda *a: _land(name, *a), "the file of %s's room was" % n.capitalize()) for n, m in LANDS.items()}}[name]
    boss, it = name.capitalize(), "it" if name == "roxas" else name.capitalize() + "'s room"
    if not os.path.isfile(os.path.join(kh2, *where.split("/"))):
        log(TELL + "%s not found in your game, so the fight against %s takes place on the normal map" % (start, boss))
        return "none"
    part, moved = os.path.join(out, name), []
    try:
        row = make(kh2, part, ps2, log)
        json.dumps(row, allow_nan=False)
        for f in os.listdir(part):
            os.replace(os.path.join(part, f), os.path.join(out, f))
            moved.append(f)
    except Exception as e:   # cosmetic: whatever a changed file does, the build goes on
        log(TELL + "your game's files for %s are missing or cannot be read, so the fight against %s takes place on the normal map (%s: %s)" % (
            it, boss, type(e).__name__, e))
        for f in moved:
            try:
                os.remove(os.path.join(out, f))
            except OSError:   # (held by another program: a picture nobody asks for)
                pass
        return "failed"
    finally:
        shutil.rmtree(part, ignore_errors=True)
    if changed(kh2, ps2, name):
        log(TELL + "your game's files for %s are not the ones this was made with (another edition, or a mod); they read well and are used" % it)
    source = "PS2 disc" if ps2 else "PC's files"
    if name == "roxas":
        log("arena: glass platform from the %s, %d px, r %.0f cm, %d cloud layers" % (source, row["side"], row["r"], len(row["clouds"]["layers"])))
    elif name in LANDS:
        shapes = list(row.get("shapes", {}).values())
        edge, layers = [v for x in [row] + shapes for v in x.get("edge", ())], row["layers"] + [l for s in shapes for l in s["layers"]]
        log("arena: %s's room from the %s, edge %.0f to %.0f cm, %d layers, %d triangles, %s" % (
            boss, source, min(edge), max(edge), len(layers), sum(len(l["tris"]) // 27 for l in layers),
            "%d shapes" % len(shapes) if shapes else "%d cogs" % len(row.get("cogs", {}).get("at", ())) if name == "sephiroth" else "%d faces of rock" % len(row["rock"])))
    else:
        log("arena: Axel's room from the %s, r %.0f cm, %d layers, %d triangles, %d fans" % (
            source, row["r"], len(row["layers"]), sum(len(l["tris"]) // 27 for l in row["layers"]), len(row.get("fans", {}).get("at", ()))))
    return row


def bake(kh2, out, ps2=False, log=print):
    """"pc" | "ps2" = at least one room is made | "none" | "failed"; the last two leave no folder. A room that cannot be made costs only itself"""
    shutil.rmtree(out, ignore_errors=True)
    rows, bad = {}, []
    for name in ("roxas", "axel", *LANDS):
        row = _room(name, kh2, out, ps2, log)
        if isinstance(row, dict):
            rows[name] = row
        else:
            bad.append(row)
    if not rows:
        shutil.rmtree(out, ignore_errors=True)
        return "failed" if "failed" in bad else "none"
    with open(os.path.join(out, "arena.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(dict({"v": 1}, **rows), f, separators=(",", ":"))
    return "ps2" if ps2 else "pc"


# ---- the files out of the player's game
def _size(p):
    try:
        return os.path.getsize(p)
    except OSError:
        return -1


def pick_pc(kit, image, work, run=subprocess.run):
    """the listed files -> <work>/kh2 with the kit's kh2pick; "done" | "ok" | "partly" (changed ones: written all the same) | "crash" """
    lst = os.path.join(HERE, "kh2_glass.json")
    dst, log, mark = os.path.join(work, "kh2"), os.path.join(work, "logs", "_kh2glass.log"), os.path.join(work, "done", "_kh2glass")
    with open(lst, "rb") as f:
        raw = f.read()
    tag = hashlib.sha256(raw).hexdigest() + " " + os.path.normcase(os.path.abspath(image))
    if os.path.isfile(mark):
        with open(mark, encoding="utf-8") as f:
            if f.read().strip() == tag and all(_size(os.path.join(dst, *r[0].split("/"))) == r[1] for r in json.loads(raw)["files"]):
                return "done"
        os.remove(mark)
    for p in (log, mark):
        os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(log, "w", encoding="utf-8") as f:
        rc = run([os.path.join(kit, "tools", "kh2pick", "kh2pick.exe"), image, lst, dst], stdout=f, stderr=subprocess.STDOUT,
                 env=dict(os.environ, DOTNET_ROOT=os.path.join(kit, "dotnet"))).returncode
    if rc == 0:
        with open(mark, "w", encoding="utf-8") as f:
            f.write(tag + "\n")
        return "ok"
    print("arena: some files are missing or not the list's, see %s" % log if rc == 1 else "arena: kh2pick broke off (%d), see %s" % (rc, log))
    return "partly" if rc == 1 else "crash"


def _disc(path):
    from ps2 import idximg, iso
    d = iso.Iso(path)
    return d, idximg.Kh2Img(d).read


def pick_iso(path, work, open_iso=_disc):
    with open(os.path.join(HERE, "ps2_glass.json"), encoding="utf-8") as f:
        rows = json.load(f)["files"]
    want = [r for r in rows if _size(os.path.join(work, "kh2", *r[0].split("/"))) != r[2]]
    if not want:
        return "done"
    disc, read = open_iso(path)
    state = "ok"
    with disc:
        for rel, name, size, sha in want:
            try:
                data = read(name)
            except KeyError:
                state = "partly"
                continue
            if len(data) != size or hashlib.sha256(data).hexdigest() != sha:
                state = "partly"             # used all the same, if it reads well (bake)
            p = os.path.join(work, "kh2", *rel.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p + ".tmp", "wb") as f:
                f.write(data)
            os.replace(p + ".tmp", p)
    return state


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for k in ("kit", "image", "iso", "work", "kh2", "out"):
        ap.add_argument("--" + k)
    ap.add_argument("--pick", action="store_true")
    ap.add_argument("--ps2", action="store_true")
    a = ap.parse_args(argv)
    if a.pick:
        if not a.work or not (a.iso or a.kit and a.image):
            ap.error("--pick needs --work and --iso, or --kit and --image")
        try:
            pick_iso(a.iso, a.work) if a.iso else pick_pc(a.kit, a.image, a.work)
        except Exception as e:   # cosmetic, as bake
            print("arena: the glass platform's files could not be read (%s: %s)" % (type(e).__name__, e))
        return 0
    if not (a.kh2 and a.out):
        ap.error("give --kh2 and --out, or --pick")
    bake(a.kh2, a.out, a.ps2)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    sys.exit(main())
