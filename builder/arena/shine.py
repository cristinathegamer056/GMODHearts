"""What in a boss's room does KH2's glow (dk::Glow, D-TOWN-13), for the trail of his start scene: that shows the picture before, glow and all, and the glow takes it again and
adds it to itself, so these places get twice as bright from picture to picture until they are white (D-BOSS-478; EXE; FOOTAGE).

The room must have the flag (town/glow.py `on`: DATA Roxas, Axel, Saix, Xigbar; not Sephiroth, Xaldin, Larxene). Then: the solid pieces that leave an alpha over 128 on the
screen, a corner's times its picture's, 128 = once each. Both builds take the picture's alpha from the room file itself.

  marked(pieces, most) -> {number}         most = the greatest alpha of each picture
  room(kh2, path, data, log) -> {number}   empty: a room without the glow
"""
import os
import struct

from arena import kh2map
from town import glow


def marked(chunks, most):
    return {i for i, c in enumerate(chunks) if not c.alpha and not c.add and float(c.rgba[..., 3].max()) * most[c.tex] / 128 > 128.5}


def room(kh2, path, data, log=print):
    """of the room file `path` (its bytes: data): the pieces of its model MAP. It costs only itself. (No list of rooms: nothing is said, the builder does not come this far without it)"""
    p = os.path.join(kh2, *glow.SYSTEM.split("/"))
    if not os.path.isfile(p):
        return set()
    key = os.path.basename(path)[:4]
    try:
        with open(p, "rb") as f:
            on = glow.on(f.read(), key)
        if on is None:
            raise ValueError("the list of rooms cannot be read")
        part = {(t, n): b for t, n, b in kh2map.parts(data)}
        return marked(kh2map.chunks(part[4, "MAP"]), kh2map.strongest(part[7, "MAP"])) if on else set()
    except (OSError, ValueError, LookupError, struct.error) as e:
        log("arena: the trail of the start scene in KH2's room %s does not get brighter (%s: %s)" % (key, type(e).__name__, e))
        return set()
