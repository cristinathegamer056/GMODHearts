"""KH2's Drive orbs from the player's own files (PC and PS2 disc): how one looks, and the glow on the Sora who takes one.

  add(src, kh2, log) -> {name: (key in gen/fx.lua, more fields of its table, push runs | None)}     fxdata.build puts them behind the recording's elements

The orb: obj/PRIZE.mdlx holds one PAX element with one command, 203 = pppRyjMegaBirthPrize (EXE). It is no fountain: the game hands it its
list of prizes (place, kind, alpha, frame; EXE) and it draws each as the shape of its kind, facing the camera:
  key    u32 time, then 9 x { s32 shape, u8 x 4 colour (128 = full), f32 size }, one for each kind; further rows are not prizes
  kinds  0 / 1 HP small / big, 2 / 3 / 4 munny big / medium / small, 5 / 6 MP small / big, 7 / 8 Drive small / big (EXE, the order of 00battle przt)
  time   one frame of the shape on every second call: 30 a second; a new one starts on any frame (rand x (frames - 1))
DATA: Drive = shape 3, 24 frames = 0.8 s: a yellow ball that glows up and down, over it a spinning swirl that adds light; small x 0.9, big x 1.7. Both kinds
are one element here ("orb", at size 1), `small` / `big` = the sizes.
The glow: taking an HP, MP or Drive orb ties element 6 of 00effect.bar to him (EXE, bone word 0x4001) for 30 / 60 GFR (small /
big; EXE), then lets the loop end: "orbglow" / "orbglow_big", played whole with that end (gmod/ppp.py).
Pictures: the player's HD ones where there are any (PRIZE: remastered/obj/PRIZE.mdlx/-0.dds; the glow: what the recording numbered), else the file's own.
"""
import os
import struct

import numpy as np

from . import fxdata, fxpush, ppp, ppprec

PRIZE, SYSTEM = "obj/PRIZE.mdlx", "00effect.bar"
COMMAND, KINDS = 203, 9
SMALL, BIG = 7, 8
GLOW, GLOW_TIME = 6, {"orbglow": 30, "orbglow_big": 60}
SHAPE_STEPS = 2         # 60 Hz calls a frame of the shape stays
MOST = 400


def kinds(pax):
    """[(shape, colour, size)] of the nine prize kinds"""
    cmds = [c for g in pax.effect(0).programs for c in g.commands]
    if [c.id for c in cmds] != [COMMAND] or not cmds[0].keys or len(cmds[0].keys[0][1]) < 4 + 12 * KINDS:
        raise ValueError("%s is not as read (command 203)" % PRIZE)
    k = cmds[0].keys[0][1]
    return [(struct.unpack_from("<i", k, 4 + 12 * i)[0], bytes(k[8 + 12 * i:12 + 12 * i]), struct.unpack_from("<f", k, 12 + 12 * i)[0]) for i in range(KINDS)]


def orb_frames(dpd, shape, rgba):
    """the shape at size 1, facing the camera, as Player.frame() gives it: one row per 60 Hz frame"""
    out = []
    for length, _loop, tex, runs in dpd.shape(shape).frames:
        if length != 0x200:
            raise ValueError("%s: a frame of shape %d has another length" % (PRIZE, shape))
        fr = []
        for blend, xy, uv, col in runs:
            v = np.concatenate([xy, np.zeros((len(xy), 1))], 1)
            ppp.emit(fr, tex, blend, ppp.FRONT, np.zeros(3), v, uv, ppp.vertex_colours(col, rgba), clamp=ppp.CLAMP)
        out += [fr] * SHAPE_STEPS
    return out


def pages(dpd, tex, others=()):
    """the file's own picture of a page as a DDS"""
    pic = ppp.picture(ppp.tex_key(tex), dpd.textures(), *others)
    if pic is None:
        raise ValueError("a picture is missing")
    return ppprec.dds32(*pic)


def hd(kh2, rel, page, log):
    """the PC's own picture 0 of a file, opened once here: whatever is wrong with it must not come up later, where it would cost Sora all his effects.
    None: there is none (a PS2 disc), or it is no picture of this page (w, h)"""
    for p in fxdata.PKG_ORDER:
        f = os.path.join(kh2, p, "remastered", *rel.split("/"), "-0.dds")
        if os.path.isfile(f):
            try:
                with open(f, "rb") as h:
                    blob = h.read()
                w, h = fxdata.dds_bgra(blob)[:2]
                if w < 1 or w & (w - 1) or w * page[1] != h * page[0]:
                    raise ValueError("%d x %d" % (w, h))
                return blob
            except Exception as e:   # noqa: BLE001
                log("WARNING fx: the HD picture of %s cannot be used, the file's own is taken: %s: %s" % (rel, type(e).__name__, e))
                return None
    return None


def put(src, name, frames, numbers, bone=0, flags=0):
    body = ppprec.pack([ppprec.frame_bytes(f, [numbers.get(ppp.tex_key(s[0])) if s[0] is not None else None for s, _r in f], ppprec.NO_TEX) for f in frames])
    src.own[name] = body
    src.effects[name] = (0, len(frames), bone, flags)


def orb(src, kh2, log):
    pax = ppp.Pax(ppprec.read(kh2, PRIZE))
    ks = kinds(pax)
    (shape, rgba, small), (shape2, rgba2, big) = ks[SMALL], ks[BIG]
    if (shape, rgba) != (shape2, rgba2):
        raise ValueError("%s: the two Drive orbs do not share a shape" % PRIZE)
    dpd = next(iter(pax.dpds.values()))
    frames = orb_frames(dpd, shape, rgba)
    texs = {ppp.tex_key(s[0]): s[0] for f in frames for s, _r in f}
    if len(texs) != 1:
        raise ValueError("%s: a Drive orb of more than one picture" % PRIZE)
    (key, tex), = texs.items()
    put(src, "prize.drive", frames, {key: src.add(hd(kh2, PRIZE, key[2:], log) or pages(dpd, tex))})
    return {"small": round(small, 4), "big": round(big, 4)}


def glow(src, kh2, log):
    pax = ppp.Pax(ppprec.read(kh2, SYSTEM))
    dpd = pax.dpds[pax.rows[pax.elements[GLOW]][0]]
    numbers, el = {}, pax.element(GLOW)
    for n in [n for n in src.effects if n.startswith("system.") and "~" not in n]:      # its pictures are those of its neighbours: under the numbers they have
        try:
            for k, v in ppprec.own(src, n, pax, int(n.partition(".")[2]), make=lambda d: d).items():
                numbers.setdefault(k, v)
        except (ValueError, KeyError, IndexError):
            continue
    push = {}
    for name, ends in GLOW_TIME.items():
        player, frames, runs = ppp.Player(pax.effect(GLOW), element=el), [], []
        with np.errstate(over="ignore", invalid="ignore"):
            while len(frames) < MOST:
                if len(frames) == ends:
                    player.loop_end()
                f = player.frame()
                if f is None:
                    break
                row = fxpush.pushes_of(player, f)
                frames.append(f)
                runs.append(row if any(v for _n, v in row) else None)
        for f in frames:
            for s, _r in f:
                k = s[0] is not None and ppp.tex_key(s[0])
                if k and k not in numbers:
                    numbers[k] = src.add(pages(dpd, s[0], [d.textures() for d in pax.dpds.values()]))
                    log("fx: %s: page %d comes from the effect file itself" % (name, k[0]))
        put(src, "prize." + name, frames, numbers, *(struct.unpack_from("<h", el, 6) + (struct.unpack_from("<I", el, 0x10)[0] & 0xFFFF,)))
        push[name] = runs if any(runs) else None
    return push


def add(src, kh2, log):
    """what a file lacks is left out with one line: the addon then shows its old glow, or none on him"""
    out = {}
    try:
        out["prize.drive"] = ("orb", orb(src, kh2, log), None)
    except Exception as e:   # noqa: BLE001 (whatever it is: it costs only itself)
        log("WARNING fx: no KH2 look for the Drive orbs: %s: %s" % (type(e).__name__, e))
        return out
    try:
        for name, push in glow(src, kh2, log).items():
            out["prize." + name] = (name, {}, push)
    except Exception as e:   # noqa: BLE001 (whatever it is: it costs only itself)
        log("WARNING fx: no glow on the Sora who takes a Drive orb: %s: %s" % (type(e).__name__, e))
    return out
