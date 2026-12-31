"""The cubes in which the members of the Organization come and go (D-BOSS-604), from the player's own files (PC and PS2 disc): one element for all of them.

  add(src, kh2, log) -> [push runs of each frame] | None     puts boss/scenes.py FX_NAME into src (fxdata.build_drive makes its pack)

Every scene has an effect file of its own, event/effect/<event>.pax, with one element. All eight are the same but for its place and its size (DATA, compared corner by corner): so one
is played here (gmod/ppp.py), at the middle and at size 1, and the server says where and how large (boss/scenes.py cubes).
Pictures: the player's HD ones where that file has them (remastered/event/effect/<event>.pax/-<n>.dds), else the file's own. Two of the eight
are pages many effects share (effect/texcommon.dpd).
"""
import os
import struct

import numpy as np

from boss import scenes

from . import fxdata, fxpush, ppp, ppprec, prizefx

MOST = 1200     # GFR


def head(raw):
    """a PAX element's row at the middle and at size 1"""
    return raw[:0x1C] + struct.pack("<9f", 0, 0, 0, *struct.unpack_from("<3f", raw, 0x28), 1, 1, 1) + raw[0x40:]


def play(raw):
    """(the pax, its frames as Player.frame() gives them, the push runs)"""
    pax = ppp.Pax(raw)
    player, frames, runs = ppp.Player(pax.effect(0), element=head(pax.element(0))), [], []
    with np.errstate(over="ignore", invalid="ignore"):
        while len(frames) < MOST:
            f = player.frame()
            if f is None:
                break
            row = fxpush.pushes_of(player, f)
            frames.append(f)
            runs.append(row if any(v for _n, v in row) else None)
    if len(frames) >= MOST:
        raise ValueError("it does not end")
    return pax, frames, runs


LIKE, SMALL = 12.0, 16     # of 255, between the two pictures made SMALL x SMALL (measured on these files: the right one up to 1, another 22 and more)


def _small(bgra, w, h):
    a = np.frombuffer(bytes(bgra), np.uint8).reshape(h, w, 4).astype(float)
    a = a[..., :3] * a[..., 3:] / 255
    return a[:h // SMALL * SMALL, :w // SMALL * SMALL].reshape(SMALL, h // SMALL, SMALL, w // SMALL, 3).mean((1, 3))


def same_picture(kh2, rel, key, bank):
    """the HD picture of a page, found by what is on it (the files are not numbered as the pages lie in the effect file) -> DDS | None"""
    pic, best = ppp.picture(key, bank), None
    if pic is None or min(pic[:2]) < SMALL:
        return None
    w, h, rgba = pic
    own = _small(np.frombuffer(rgba, np.uint8).reshape(-1, 4)[:, [2, 1, 0, 3]].tobytes(), w, h)
    for p in fxdata.PKG_ORDER:
        d = os.path.join(kh2, p, "remastered", *rel.split("/"))
        for n in sorted(os.listdir(d)) if os.path.isdir(d) else ():
            with open(os.path.join(d, n), "rb") as f:
                blob = f.read()
            try:
                hw, hh, px = fxdata.dds_bgra(blob)[:3]
                if min(hw, hh) < SMALL or hw & (hw - 1) or hh & (hh - 1) or hw * h != hh * w:
                    continue
                off = float(np.abs(_small(px, hw, hh) - own).mean())
            except (ValueError, IndexError, struct.error):
                continue
            if off < LIKE and (best is None or off < best[0]):
                best = off, blob
    return best and best[1]


def _find(kh2, rel):
    return next((p for k in fxdata.PKG_ORDER for p in [os.path.join(kh2, k, "original", *rel.split("/"))] if os.path.isfile(p)), None)


def add(src, kh2, log):
    """whatever is wrong with it costs only the cubes: one line"""
    rels = [scenes.CUBES] + [f for n in scenes.ROWS for f in scenes.files(n) if f.endswith(".pax") and f != scenes.CUBES]
    rel = next((r for r in rels if _find(kh2, r)), None)
    if rel is None:
        log("WARNING fx: no cubes when a member of the Organization comes and goes: no file of theirs is there")
        return None
    try:
        with open(_find(kh2, rel), "rb") as f:
            pax, frames, runs = play(f.read())
        own = [t for d in pax.dpds.values() for t in d.textures()]
        common = ppp.Dpd(ppprec.read(kh2, ppprec.COMMON)).textures()
        numbers, pics = {}, {}
        for s in (s for f in frames for s, _r in f if s[0] is not None):
            key = ppp.tex_key(s[0])
            if key in numbers:
                continue
            bank, where = (own, rel) if any(t.tbp == key[0] for t in own) else (common, ppprec.COMMON)
            page = where, key[0]
            if page not in pics:
                hd = same_picture(kh2, where, key, bank)
                pics[page] = None if hd is None else src.add(hd)
            if pics[page] is None:
                pic = ppp.picture(key, bank)
                if pic is None:
                    raise ValueError("a picture is missing")
                numbers[key] = src.add(ppprec.dds32(*pic))
            else:
                numbers[key] = pics[page]
        prizefx.put(src, scenes.FX_NAME, frames, numbers)
    except Exception as e:   # noqa: BLE001 (whatever it is: it costs only itself)
        log("WARNING fx: no cubes when a member of the Organization comes and goes: %s: %s" % (type(e).__name__, e))
        return None
    log("fx: %s: %d frames of %s, %d pictures (%d HD)" % (scenes.FX_NAME, len(frames), rel, len(set(numbers.values())), sum(v is not None for v in pics.values())))
    return runs
