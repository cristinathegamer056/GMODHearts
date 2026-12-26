"""The PC version's sharper pictures in place of the small ones a model carries (decided, 2026-12-26; who: hd/roster.py, files: hd/pickhd.py). One step for all: the model
as the bake has it goes in, the same with big pictures comes out; corners, bones and places on the picture are not touched. A file that is missing or wrong costs only its
own part (one `sharp pictures:` line), a disc build has none.

  source(bake) -> the KH2 extract | None: no build of the PC version, or none there
  swap(mdl, who, root, log) -> the model for that row of the roster (the same one when there is nothing to do)
  blades(mdl, root, log) -> the base bake's model with the 24 Keyblades' pictures
  face(who, mdl, root, tab, log) -> {"top": how many times the small skin's size, "atlas": {size: eyes and mouths}, "skin": {size: skin}} (h, w, 3) RGB | None. mdl = as the bake has
    it, tab = face.py body()'s table. Sizes 1, 2, .. top: the game paints a moving face in the size it needs, point for point (cl_face.lua); top's skin is the model's own
Hd is a skrg.Texture that says how it is kept: compile.write_texture makes its file itself (arena/dxt.py), with smaller copies averaged in light. 4 bits a point (DXT1), 8 with
see-through (DXT5): beside the uncompressed picture no difference was found at three times its size (Valor's red, Wisdom's blue, a face; 39 to 44 dB), and it is an eighth or a
quarter of the memory.
"""
import os
from dataclasses import dataclass, replace

import numpy as np
from PIL import Image

from arena import dxt
from hd import roster
from town import dds

from . import kbshared, skrg, sounddata

LARGEST = 2048
ATLAS = 512      # face.py SIZE
SEE = 250       # less than this: see-through


@dataclass
class Hd(skrg.Texture):
    kind: str = "dxt1"      # arena/dxt.py FORMATS


def like(tx, px, see=False):
    """another picture (h, w, 4) BGRA made of tx: kept the same way"""
    h, w = px.shape[:2]
    return Hd(w, h, px.tobytes(), "dxt5" if see else "dxt1") if isinstance(tx, Hd) else skrg.Texture(w, h, px.tobytes())


def source(bake):
    if not os.path.isfile(os.path.join(bake, "build-info.txt")) or sounddata.read_build_info(bake)[1]:
        return None
    with open(os.path.join(bake, "build-info.txt"), encoding="utf-8", errors="replace") as f:
        if not f.readline().startswith("source: PC"):
            return None
    root = os.path.normpath(bake).rstrip("\\/") + ".work/kh2"
    return root if os.path.isdir(root) else None


def read(root, row, n):
    """(h, w, 4) RGBA"""
    with open(os.path.join(root, *roster.path(row, n).split("/")), "rb") as f:
        return np.asarray(dds.picture(f.read()).convert("RGBA"))


def big(small, px):
    """(h, w, 4) small picture in the size of px"""
    return np.asarray(Image.fromarray(small).resize(px, Image.BICUBIC))


def used(mdl, t, w, h):
    """(h, w) bool: the points of picture t, w x h, whose middle a triangle shows"""
    out = np.zeros((h, w), bool)
    for g in mdl.groups:
        if g.tex != t:
            continue
        tri = mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(int)
        uv = np.stack([mdl.verts["u"][tri], mdl.verts["v"][tri]], -1).astype(float)
        if len(uv) and (uv.min() < -.01 or uv.max() > 1.01):
            return np.ones((h, w), bool)   # it goes round
        for (ax, ay), (bx, by), (cx, cy) in uv * (w, h):
            d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(d) < 1e-9:
                continue
            x0, x1 = max(int(min(ax, bx, cx)), 0), min(int(max(ax, bx, cx)) + 1, w)
            y0, y1 = max(int(min(ay, by, cy)), 0), min(int(max(ay, by, cy)) + 1, h)
            x, y = np.arange(x0, x1) + .5 - cx, np.arange(y0, y1)[:, None] + .5 - cy
            p, q = ((by - cy) * x + (cx - bx) * y) / d, ((cy - ay) * x + (ax - cx) * y) / d
            out[y0:y1, x0:x1] |= (p > -1e-6) & (q > -1e-6) & (p + q < 1 + 1e-6)
    return out


RINGS = 16      # points


def _grown(rgb, keep):
    """rgb and keep with RINGS more points round every kept piece, each the mean of those beside it that are there already: a piece's edge goes on"""
    h, w = keep.shape
    px, has = np.zeros((h + 2, w + 2, 3), np.float32), np.zeros((h + 2, w + 2), bool)
    px[1:-1, 1:-1], has[1:-1, 1:-1] = rgb * keep[..., None], keep
    px, has, inside = px.reshape(-1, 3), has.reshape(-1), np.zeros((h + 2, w + 2), bool)
    inside[1:-1, 1:-1] = True
    inside, beside = inside.reshape(-1), np.array([-w - 3, -w - 2, -w - 1, -1, 1, w + 1, w + 2, w + 3])
    last = np.flatnonzero(has)
    for _ in range(RINGS):
        ring = np.zeros(len(has), bool)
        for b in beside:
            ring[last + b] = True
        new = np.flatnonzero(ring & inside & ~has)
        if not len(new):
            break
        near = new[:, None] + beside
        px[new] = px[near].sum(1) / has[near].sum(1)[:, None]   # (what is not there is 0)
        has[new] = True
        last = new
    return px.reshape(h + 2, w + 2, 3)[1:-1, 1:-1], has.reshape(h + 2, w + 2)[1:-1, 1:-1]


def pad(rgb, keep):
    """rgb with what is not kept in the colour of what is near it: else the plain ground between the pieces creeps over their edges in the smaller copies. Right beside a piece
    its own edge goes on, as the game mixes neighbours; farther out the mean of the region"""
    if keep.all() or not keep.any():
        return rgb
    kept, (rgb, keep) = (rgb, keep), _grown(rgb, keep)
    c, n = [rgb * keep[..., None].astype(np.float32)], [keep.astype(np.float32)]
    while max(n[-1].shape) > 1:
        a, b = c[-1], n[-1]
        h, w = b.shape
        a, b = np.pad(a, ((0, h % 2), (0, w % 2), (0, 0))), np.pad(b, ((0, h % 2), (0, w % 2)))
        h, w = b.shape
        c.append(a.reshape(h // 2, 2, w // 2, 2, 3).sum((1, 3)))
        n.append(b.reshape(h // 2, 2, w // 2, 2).sum((1, 3)))
    fill = c[-1] / np.maximum(n[-1], 1)[..., None]
    for a, b in zip(c[-2::-1], n[-2::-1]):
        h, w = b.shape
        fill = np.where(b[..., None] > 0, a / np.maximum(b, 1)[..., None], fill.repeat(2, 0).repeat(2, 1)[:h, :w])
    return np.where(kept[1][..., None], kept[0], np.clip(np.round(np.where(keep[..., None], rgb, fill)), 0, 255).astype(np.uint8))


def _closed(px, small, box):
    """px with its holes in that box of the small picture (h, w, 4) filled, where the small one is solid: in the small one's colour, up to the holes' own sharp edges"""
    s = px.shape[1] // small.shape[1]
    x0, y0, x1, y1 = box
    there, mine = small[y0:y1, x0:x1], px[y0 * s:y1 * s, x0 * s:x1 * s]
    share = mine[..., 3].reshape(y1 - y0, s, x1 - x0, s).mean((1, 3)) / 255
    whole = (share < .1) & (there[..., 3] > 200)     # a point that is all hole: its colour is the piece's, not mixed with its edge's
    if not whole.any():
        return px
    c = big(pad(there[..., :3], whole), (mine.shape[1], mine.shape[0]))
    near = whole
    for _ in range(2):       # and the points at its edge, half a hole (a hole of both pictures is not among them)
        n = np.pad(near, 1)
        near = near | (share > 0) & (share < 1) & np.any([n[1 + i:n.shape[0] - 1 + i, 1 + k:n.shape[1] - 1 + k] for i in (-1, 0, 1) for k in (-1, 0, 1)], 0)
    near = near[..., None].repeat(s, 0).repeat(s, 1)
    a = mine[..., 3:].astype(np.float32) / 255
    out = px.copy()
    out[y0 * s:y1 * s, x0 * s:x1 * s] = np.where(near, np.dstack([np.round(mine[..., :3] * a + c * (1 - a)), np.full(a.shape, 255)]), mine).astype(np.uint8)
    return out


def _opened(px, pic, tx):
    """a file's picture as the whole picture of the model: its see-through and its place put right"""
    if pic.half:
        px = np.dstack([px[..., :3], np.minimum(px[..., 3].astype(int) * 2, 255).astype(np.uint8)])
    if pic.place:
        x, y, w, h = pic.place
        s = px.shape[1] // w
        if px.shape[:2] != (h * s, w * s):
            raise ValueError("a picture of %d x %d for a place of %d x %d" % (px.shape[1], px.shape[0], w, h))
        page = big(np.frombuffer(bytes(tx.bgra), np.uint8).reshape(tx.h, tx.w, 4)[..., (2, 1, 0, 3)], (tx.w * s, tx.h * s)).copy()
        page[y * s:(y + h) * s, x * s:(x + w) * s] = px
        px = page
    if pic.closed and px.shape[1] % tx.w == 0 and px.shape[0] * tx.w == px.shape[1] * tx.h:
        small = np.frombuffer(bytes(tx.bgra), np.uint8).reshape(tx.h, tx.w, 4)[..., (2, 1, 0, 3)]
        for box in pic.closed:
            px = _closed(px, small, box)
    h, w = px.shape[:2]
    if w < tx.w or h < tx.h or w & w - 1 or h & h - 1 or max(w, h) > LARGEST:
        raise ValueError("a picture of %d x %d for one of %d x %d" % (w, h, tx.w, tx.h))
    return px


def rects(root, row):
    """[eyes, mouth] as face.py pair(): how big one picture is on the small skin (w, h) and how many there are (n)"""
    from . import face as f, msetraw   # (it imports this file)
    return f.pair(f.tim(msetraw._kh2bin().Kh2(root).read(f"obj/{row.obj}.mdlx")), row.face.tex)


def _strips(root, row, small, skin):
    """a ValueError when one of the two strips is not as much bigger as the skin is: skin, eyes and mouths belong together, all three or none"""
    top = skin.shape[1] // small.w
    for n, b in zip(row.face[1:], rects(root, row)):
        px = read(root, row, n)
        if px.shape[:2] != (b["h"] * b["n"] * top, b["w"] * top):
            raise ValueError("a strip of %d x %d, not %d x %d" % (px.shape[1], px.shape[0], b["w"] * top, b["h"] * b["n"] * top))


def swap(mdl, who, root, log=print):
    row = roster.WHO.get(who)
    if row is None or root is None:
        return mdl
    pics = list(mdl.textures)
    for t, pic in row.pics.items():
        try:
            tx = mdl.textures[t]
            px = _opened(read(root, row, pic.n), pic, tx)
            if row.face and row.face.tex == t:
                _strips(root, row, tx, px)
            h, w = px.shape[:2]
            keep = used(mdl, t, w, h)
            see = any(g.tex == t and g.attr & skrg.ATTR_ALPHA for g in mdl.groups) and keep.any() and px[..., 3][keep].min() < SEE
            px = np.dstack([pad(px[..., :3], keep), px[..., 3]])
            pics[t] = Hd(w, h, px[..., (2, 1, 0, 3)].tobytes(), "dxt5" if see else "dxt1")
        except Exception as e:
            log(f"sharp pictures: {who} {t}: {type(e).__name__}: {e}: stays as on the PS2")
    return replace(mdl, textures=pics)


def _halves(px, top):
    """{top: px, top / 2: .., 1: ..}"""
    out = {top: px}
    while top > 1:
        px, top = dxt.smaller(px), top // 2
        out[top] = px
    return out


EDGE = 3        # rows


FADE, PLAIN = 16, 12     # points; of 255


def _faded(px, skin):
    """a picture of a strip that goes over into the skin round it: near its borders it is some shades off (DATA: up to 5 of 255 under Sora's left eye), an edge that is seen from
    very near. What is drawn there, a brow or a lip, is more than PLAIN off and stays"""
    h, w = px.shape[:2]
    y, x = np.arange(h)[:, None], np.arange(w)[None]
    # 1 at the border itself (the first and last EDGE rows whole), 0 from FADE points inwards on
    far = np.minimum(np.minimum(y, h - 1 - y) - EDGE, np.minimum(x, w - 1 - x))
    near = np.clip(1 - far / min(FADE, h // 3, w // 3), 0, 1)
    off = skin.astype(np.float32) - px
    plain = np.clip(2 - abs(off).max(-1) / PLAIN, 0, 1)
    return np.round(px + off * (near * plain)[..., None]).astype(np.uint8)


def _strip(px, b, top, skin, keep):
    """a file with the pictures one below the other -> [(h, w, 3)]; keep = where on the skin a triangle is. Their first and last rows are the skin's: in the file each has some
    of its neighbour in them (DATA: it was made bigger as one picture; 2 rows, 4 to 50 of 255 off), a thin line across the face"""
    h, w = b["h"] * top, b["w"] * top
    if px.shape[:2] != (h * b["n"], w):
        raise ValueError("a strip of %d x %d, not %d x %d" % (px.shape[1], px.shape[0], w, h * b["n"]))
    here = slice(b["v"] * top, b["v"] * top + h), slice(b["u"] * top, b["u"] * top + w)
    out = []
    for i in range(b["n"]):
        one = _faded(px[i * h:(i + 1) * h, :, :3], skin[here])
        one[:EDGE], one[-EDGE:] = skin[here][:EDGE], skin[here][-EDGE:]
        out.append(pad(one, keep[here]))
    return out


def face(who, mdl, root, tab, log=print):
    row = roster.WHO.get(who)
    if row is None or row.face is None or root is None:
        return None
    f, small = row.face, mdl.textures[row.face.tex]
    one = replace(mdl, textures=[small], groups=[replace(g, tex=0) for g in mdl.groups if g.tex == f.tex])
    skin = swap(mdl, who, root, lambda _: None).textures[f.tex]
    if not isinstance(skin, Hd):
        return None
    try:
        top = skin.w // small.w
        if top not in (2, 4, 8) or (skin.w, skin.h) != (small.w * top, small.h * top):
            raise ValueError("a skin of %d x %d for one of %d x %d" % (skin.w, skin.h, small.w, small.h))
        keep = used(one, 0, skin.w, skin.h)
        atlas = {k: np.zeros((ATLAS * k, ATLAS * k, 3), np.uint8) for k in (1, 2, 4, 8) if k <= top}
        px = np.frombuffer(skin.bgra, np.uint8).reshape(skin.h, skin.w, 4)[..., (2, 1, 0)]
        for name, n in (("eyes", f.eyes), ("mouth", f.mouth)):
            b = tab[name]
            for i, pic in enumerate(_strip(read(root, row, n), b, top, px, keep)):
                for k, p in _halves(pic, top).items():
                    x, y = i % b["cols"] * b["w"] * k, (b["y"] + i // b["cols"] * b["h"]) * k
                    atlas[k][y:y + b["h"] * k, x:x + b["w"] * k] = p
    except Exception as e:
        log(f"sharp pictures: {who}: {type(e).__name__}: {e}: his face moves with the small ones")
        return None
    return {"top": top, "atlas": atlas, "skin": {k: p for k, p in _halves(px, top).items() if k < top}}


def blades(mdl, root, log=print):
    if root is None:
        return mdl
    pics = list(mdl.textures)
    for st, alt in kbshared.main_alts().items():
        t = {g.tex for g in mdl.groups if g.attr & skrg.ATTR_WEAPON and g.alt == alt}
        if len(t) == 1 and "kb_" + st in roster.WHO:
            t = t.pop()
            one = replace(mdl, textures=[mdl.textures[t]], groups=[replace(g, tex=0) for g in mdl.groups if g.tex == t])
            pics[t] = swap(one, "kb_" + st, root, log).textures[0]
    return replace(mdl, textures=pics)
