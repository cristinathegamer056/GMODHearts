"""The wall of fire round Data Axel's ring, from the player's own files (KH2-derived: build folders only, never git).

  <kit python> -I builder/arena/wallfx.py --kh2 <work>/kh2 --out <dir> [--ps2]     by tools/Build-KH2.ps1, after glassbake.py --pick has brought the files
  write(<bake>, <addon>)                                                           by builder/gmod/compile.py, after the effects (they empty the folders)

It is no part of Axel but of his room: DATA kh2_fifth/original/map/tt20.map, BAR type 18 (a PAX), element 0, the same bytes on the PC and on the disc. Played
with our own gmod/ppp.py for both. Seven layers, always there:
  0 to 4   five round curtains at 748 cm, the highest up to 10.8 m; four turn and slide their picture, the third of the added ones stands still
  5        flames 785 cm from the middle, two more every 1/30 s at places the dice choose, 27 steps each
  6        a flat still rim, 609 to 813 cm
The six that keep their shape are kept as ONE shape each and how fast it turns and its picture slides (motion() proves that this is all they do, over WARM
steps). Not as recorded frames: KH2's own numbers never come round (the effect's 90 GFR only start its programs' keys again, turn and slide go on through that:
AngleLoop, DrawMdlLoop), so any recording jumps where it begins again. The flames are recorded: LOOP steps of births, those near the end go on at the start, so
there is no seam and never a step without them. (KH2's dice never repeat: D-BOSS-110)

<out>/tt20wall.dat     gmod/fxpack.py: "tt20wall.0" = one frame, the six shapes in KH2's order; "tt20wall.1" = the flames, a loop, 60 frames a second
<out>/tt20wall<n>.png  its pictures: a PC build's HD ones, found among kh2_fifth/remastered/map/tt20.map/-<n>.dds by their looks (the file numbers are not the
                       pictures' numbers), else those inside the .map; a disc build always the disc's own (decided, 2026-12-22)
<out>/wall.json        {"v": 1, "source": "pc" | "ps2", "pack", "r": cm, "len": frames of the flames, "layers": [{"turn": 65536ths of a round for each of KH2's
                       steps (1/30 s), + = to the left seen from above, "u", "v": pictures a step}, ..]}
write() makes  <addon>/data_static/kh2sora/fx/tt20wall.dat, materials/kh2sora/fx/tt20wall<n>.vtf and lua/kh2sora/gen/bosswall.lua =
  { v = 1, axel = { pack = "tt20wall", r = 748, len = 600, layers = { { turn =, u =, v = }, .. } } }     read by cl_bosswall.lua
Optional as a whole: whatever goes wrong is one line, no wall, and the build goes on. Lines that start with TELL are shown to the player (tools/Setup.ps1).
"""
import argparse
import json
import os
import shutil
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
if __package__ in (None, ""):
    sys.path.insert(0, os.path.dirname(HERE))
from arena import dxt, kh2map  # noqa: E402
from gmod import fxdata, fxpack, huddata, ppp, ppprec  # noqa: E402

MAP = "kh2_fifth/original/map/tt20.map"
HD = "kh2_fifth/remastered/map/tt20.map/-%d.dds"
TELL = "wall of fire: "
PACK, BOSS = "tt20wall", "axel"
SHAPES, RADIUS = 6, 748          # DATA map/tt20.map
WARM, LOOP = 300, 300            # steps of 1/30 s, ours: played before the flames are taken (they live 27), and how many are taken
FAR, OFF = 1.5, 0.001            # cm, pictures: how far a corner may lie from where turn and slide would have it (KH2 looks a turn up in 4096 steps: 1.2 cm)
ALIKE, APART = 12.0, 2.0         # mean difference of two pictures, 0..255: the same one in HD (measured 0.9 to 2.4; the next best 35 and more)
GEN = ("lua", "kh2sora", "gen", "bosswall.lua")
MATS = ("materials", "kh2sora", "fx")


def page(tex0):
    return ppp.tex_key(tex0)


def play(data, steps):
    """-> (frames, births, pictures): frames[k] = what KH2 draws in its step k, [(state, rows)] as ppp.Player gives it; births = [step, [rows of one flame in
    each step of its life]] of all flames; pictures = {page: (h, w, 4) uint8 RGBA}, those inside the file"""
    pax = ppp.Pax(next(b for t, _n, b in kh2map.parts(data) if t == 18))
    pl = ppp.Player(pax.effect(0), element=pax.element(0))
    frames, births, known = [], [], {}
    for k in range(steps):
        pl.frame()
        f = pl.frame()                       # the step's second call: the picture stays the same for two (frame 0 is the empty half step before the first)
        frames.append(f)
        live = [d for s in pl.slots for c in s.prog.commands if c.id == 201 for p in s.run for d in p.pool.get(c.work[2], {}).get("drops", ()) if d is not None and d.life]
        rows = np.concatenate([r for st, r in f if st[2] & 1] or [np.zeros((0, 14))])
        if len(rows) != 6 * len(live):
            raise ValueError("%d corners for %d flames" % (len(rows), len(live)))
        for i, d in enumerate(live):
            if id(d) not in known:
                known[id(d)] = (d, [k, []])   # (the drop is held: its id stays its own)
                births.append(known[id(d)][1])
            known[id(d)][1][1].append(rows[6 * i:6 * i + 6])
    dpd = pax.dpds[pax.rows[pax.elements[0]][0]]
    textures, pics = dpd.textures(), {}
    for key in ppprec.keys_of(dpd):
        got = ppp.picture(key, textures)
        if got:
            pics[key] = np.frombuffer(got[2], np.uint8).reshape(got[1], got[0], 4)
    return frames, births, pics


def motion(rows):
    """a layer's rows in each step -> {turn, u, v} a step; refused if anything else of it changes"""
    a = np.stack(rows)
    first, n = a[0], len(a) - 1
    k = int(np.hypot(first[:, 0], first[:, 2]).argmax())
    way = np.unwrap(np.arctan2(-a[:, k, 0], a[:, k, 2]))        # seen from above in GMod: x = KH2's z, y = -x (core/ring.lua)
    turn = int(round((way[-1] - way[0]) / n / (2 * np.pi) * 65536))
    step = np.diff(a[:, k, 6:8], axis=0)
    slide = (step - np.round(step)).mean(0)
    at = np.arange(n + 1) * turn / 65536 * 2 * np.pi            # (from above KH2's x to z turns the same way)
    c, s = np.cos(at)[:, None], np.sin(at)[:, None]
    x, z = first[:, 0] * c - first[:, 2] * s, first[:, 0] * s + first[:, 2] * c
    uv = a[:, :, 6:8] - first[:, 6:8] - np.arange(n + 1)[:, None, None] * slide
    if max(np.abs(a[:, :, 0] - x).max(), np.abs(a[:, :, 2] - z).max()) > FAR or np.abs(a[:, :, 1] - first[:, 1]).max() > FAR / 10 \
            or np.abs(uv - np.round(uv)).max() > OFF or np.abs(a[:, :, 10:] - first[:, 10:]).max() > 0 or a[:, :, 3:6].any():
        raise ValueError("a layer that is no fixed shape")
    return {"turn": turn, "u": round(float(slide[0]), 7) or 0, "v": round(float(slide[1]), 7) or 0}


def loop(births, start, steps):
    """the flames born in `steps` steps from `start` on, as a round: [rows] a step. One that lives past the end goes on at the beginning"""
    out = [[] for _ in range(steps)]
    for born, life in births:
        if start <= born < start + steps:
            if len(life) > steps:
                raise ValueError("a flame of %d steps in a round of %d" % (len(life), steps))
            for age, rows in enumerate(life):
                out[(born - start + age) % steps].append(rows)
    if not all(out):
        raise ValueError("a step without flames")
    return [np.concatenate(x) for x in out]


def nearest(small, pics):
    """which of the pictures is this one in HD; None = none for certain"""
    h, w = small.shape[:2]
    want, got = small.astype(float), []
    for i, p in enumerate(pics):
        if p is None or p.shape[0] * w != p.shape[1] * h or p.shape[0] < h:
            continue
        p = np.asarray(Image.fromarray(p).resize((w, h), Image.Resampling.BOX), float)
        got.append((float(np.abs(p - want).mean()), i))
    got.sort()
    return got[0][1] if got and got[0][0] < ALIKE and (len(got) == 1 or got[1][0] > APART * got[0][0]) else None


def _hd(kh2):
    d, out = os.path.dirname(os.path.join(kh2, *HD.split("/"))), []
    names = sorted(os.listdir(d)) if os.path.isdir(d) else []
    for n in names:
        try:
            with Image.open(os.path.join(d, n)) as im:
                out.append(np.asarray(im.convert("RGBA")))
        except (OSError, ValueError, NotImplementedError):
            pass                             # one that is not read is not one of ours, or the small one is taken
    return out


def _batch(state, rows, names):
    blend = fxdata.SORA_BLENDS.get(tuple(state[4:7]))
    if not state[3] or blend not in (0, 1, fxdata.TAKES) or state[2] & (ppp.OVER | fxdata.UPRIGHT) or rows[:, 9].any():
        raise ValueError("a layer of an unknown kind")
    return names[page(state[0])], blend, state[2] & ppprec.SEEN, [fxdata.place(q, False) + fxdata.rgba(q) for q in rows.tolist()]


def _bake(data, hd, out, source, log):
    frames, births, pics = play(data, WARM + LOOP + 40)
    kinds = [st[2] & 1 for st, _r in frames[WARM]]
    if sum(kinds) != 1 or len(kinds) != SHAPES + 1 or any([st for st, _r in f] != [st for st, _r in frames[WARM]] for f in frames[WARM:]):
        raise ValueError("not the wall this was made for (%d layers)" % len(kinds))
    fire = kinds.index(1)
    states = [st for st, _r in frames[WARM]]
    used = list(dict.fromkeys(page(st[0]) for st in states))
    names = {k: "%s%d" % (PACK, i) for i, k in enumerate(used)}
    at = [i for i in range(len(kinds)) if i != fire]
    layers = [motion([f[i][1] for f in frames[WARM:]]) for i in at]
    shapes = [_batch(states[i], frames[WARM][i][1], names) for i in at]
    r = round(max(float(np.hypot(frames[WARM][at[0]][1][:, 0], frames[WARM][at[0]][1][:, 2]).max()), 0))
    if r != RADIUS:
        raise ValueError("a wall of r %d cm" % r)
    flames = []
    for rows in loop(births, WARM, LOOP):
        flames += [[_batch(states[fire], rows, names)]] * 2              # KH2 shows each step for two frames
    os.makedirs(out)
    size = fxpack.write_pack(os.path.join(out, PACK + ".dat"), [
        (PACK + ".0", fxpack.encode_element([shapes], False, 0, False, None, None, half=True)[0]),
        (PACK + ".1", fxpack.encode_element(flames, False, 0, True, None, None, half=True)[0])])
    small = []
    for k in used:
        i = nearest(pics[k], hd) if hd is not None else None
        if i is None and hd is not None:
            small.append(names[k])
        Image.fromarray(pics[k] if i is None else hd[i]).save(os.path.join(out, names[k] + ".png"), compress_level=1)
    if small:
        log(TELL + "its pictures in high definition were not found in your game, so it has the small ones (%s)" % ", ".join(small))
    with open(os.path.join(out, "wall.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"v": 1, "source": source, "pack": PACK, "r": r, "len": 2 * LOOP, "layers": layers, "pics": [names[k] for k in used]}, f)
    log("arena: wall of fire from the %s, %d still shapes of %d corners, flames %d frames, %.2f MB" % (
        "PS2 disc" if source == "ps2" else "PC's files", len(at), sum(len(s[3]) for s in shapes), 2 * LOOP, size / 1e6))


def bake(kh2, out, ps2=False, log=print):
    """"pc" | "ps2" | "none" | "failed"; the last two leave no folder"""
    shutil.rmtree(out, ignore_errors=True)
    p, source = os.path.join(kh2, *MAP.split("/")), "ps2" if ps2 else "pc"
    if not os.path.isfile(p):
        log(TELL + "its file was not found in your game, so the fight against Axel has none")
        return "none"
    try:
        with open(p, "rb") as f:
            data = f.read()
        with np.errstate(over="ignore", invalid="ignore"):
            _bake(data, None if ps2 else _hd(kh2), out, source, log)
    except Exception as e:   # cosmetic: whatever a changed file does, the build goes on
        shutil.rmtree(out, ignore_errors=True)
        log(TELL + "your game's file for it cannot be read, so the fight against Axel has none (%s: %s)" % (type(e).__name__, e))
        return "failed"
    return source


# ---- the game's files
def outputs(addon):
    d = os.path.join(addon, *MATS)
    return [os.path.join(addon, *GEN), fxdata.pack_path(addon, PACK)] + [os.path.join(d, "%s%d.vtf" % (PACK, i)) for i in range(4)]


def _clear(addon):
    for p in outputs(addon):
        if os.path.isfile(p):
            os.remove(p)


def write(bake_dir, addon, log=print):
    """<bake>/wall -> the addon's files; "ok" | "none" | "failed" """
    src = os.path.join(bake_dir, "wall")
    try:
        _clear(addon)
        if not os.path.isfile(os.path.join(src, "wall.json")):
            log("arena: no wall of fire in this bake")
            return "none"
        with open(os.path.join(src, "wall.json"), encoding="utf-8") as f:
            j = json.load(f)
        if j.get("v") != 1:
            raise ValueError("wall.json: version %r" % j.get("v"))
        for p in outputs(addon):
            os.makedirs(os.path.dirname(p), exist_ok=True)
        for n in j["pics"]:
            with Image.open(os.path.join(src, n + ".png")) as im:
                dxt.vtf(os.path.join(addon, *MATS, n + ".vtf"), np.asarray(im.convert("RGBA")), "bgra", 0x2000 | dxt.NOLOD)   # (0x2000: with alpha)
        shutil.copyfile(os.path.join(src, PACK + ".dat"), fxdata.pack_path(addon, PACK))
        with open(os.path.join(addon, *GEN), "w", encoding="ascii", newline="\n") as f:       # last: the client asks for this one
            f.write("-- GENERATED by builder/arena/wallfx.py from the player's own KH2: KH2-derived, never commit.\n-- Fields: that file's text.\n"
                    "return {v=1,%s=%s}\n" % (BOSS, huddata.lua({k: j[k] for k in ("pack", "r", "len", "layers")})))
        log("arena: wall of fire, %s, pack %s, %d pictures" % (j["source"], PACK, len(j["pics"])))
        return "ok"
    except Exception as e:
        try:
            _clear(addon)
        except OSError:
            pass
        log("WARNING wall of fire: %s: the fight against Axel has none" % (e or type(e).__name__))
        return "failed"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--kh2", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--ps2", action="store_true")
    a = ap.parse_args(argv)
    bake(a.kh2, a.out, a.ps2)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")
    sys.exit(main())
