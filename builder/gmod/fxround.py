"""A form's lasting light as a round without a seam (D-DF-20).

KH2 plays the loops of a form's start on and on, with new dice (core/fxbind.lua turn). The packs hold a piece, and where the client goes back in it, two ends meet
that do not fit: Final's balls of light had two heads there. An element whose source sends out balls in a steady beat, each with its own way and end, needs no seam:
  frames 0 .. L - 1        as KH2 plays them
  frames L .. L + M - 1    the balls born before L go on to their end (M = the longest life), beside those the first frames begin with
and from L + M the client goes back L frames, to the very same picture. L is a whole number of beats. Each ball is KH2's own from its first frame to its
last; ours is only that the same ones come again after L frames. Played by our own player (gmod/ppp.py) from the player's file, for a PC and a disc build alike."""
import types

import numpy as np

from . import fxpush, ppp, ppprec

ROUND = {"final.100": 240}      # element -> L in frames. 240 = 8 balls, a new one every 30 frames
LONGEST = 200                   # ours: a ball that lives longer is none


def _frames(pax, ident, most, only=None):
    """[(draws, their pushes, births so far)] of the first `most` frames; only: ppp.Player.only"""
    player, out = ppp.Player(pax.effect(ident), element=pax.element(ident)), []
    player.only = only
    with np.errstate(over="ignore", invalid="ignore"):
        for _ in range(most):
            f = [(s, r) for s, r in player.frame() or [] if len(r) and not s[2] & ppp.LEFT_OUT]
            out.append((f, fxpush.pushes_of(player, f)))
    return out, player.births


def closed(pax, ident, frames):
    """(the draws of each frame, the pushes of each: fxpush.runs' form) of the round of L = `frames`; ValueError when the element cannot be closed so"""
    if any(f for f, _p in _frames(pax, ident, frames + LONGEST, ())[0]):
        raise ValueError("its source is drawn too: it never ends")
    births = _frames(pax, ident, 2 * frames)[1]
    begin = min(births, default=0)
    first, again = [sorted(b - at for b in births if at <= b < at + frames) for at in (begin, begin + frames)]
    if not first or first[:len(again)] != again or len(first) - len(again) > first.count(first[-1]):
        raise ValueError("%d frames are not a whole number of its beats" % frames)
    old, _b = _frames(pax, ident, frames + LONGEST, (begin, begin + frames))
    seen = [i for i, (f, _p) in enumerate(old) if f]
    end = seen[-1] + 1 if seen else 0
    if end >= len(old) or not end > frames:
        raise ValueError("a part of it never ends")
    new, _b = _frames(pax, ident, end - frames)
    draws, push = [], []
    for i in range(end):
        f, p = old[i]
        if i >= frames:
            g, q = new[i - frames]
            f, p = f + g, (p + q)
        draws.append(f)
        push.append(p if any(v for _n, v in p) else None)
    return draws, push


def take(src, name, pax, ident, frames):
    """src (fxdata.Phf2) gets the round in place of its frames of `name`, on the pictures it has for them -> (how many frames, their pushes)"""
    kept = {}

    def make(numbers):
        kept["draws"], kept["push"] = closed(pax, ident, frames)
        return ppprec.pack([ppprec.frame_bytes(f, [numbers.get(None if s[0] is None else ppp.tex_key(s[0])) for s, _r in f], ppprec.NO_TEX) for f in kept["draws"]])
    off, count, bone, flags = src.effects[name]
    want = src.frames(name)
    body = ppprec.own(types.SimpleNamespace(frames=lambda _n: want), name, pax, ident, make=make)
    src.own[name] = body
    src.effects[name] = (off, len(kept["draws"]), bone, flags)
    return len(kept["draws"]), kept["push"]
