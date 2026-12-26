"""Roxas's own clothes for each Drive Form (decided, 2026-12-26: "I love all of them"; KH2 has none: D-ROX-5). Setup draws them on the player's PC over his own clothes
picture: a file for each form says how (valor.py ..), cloth.py finds the pieces of cloth, px.py has the picture tools. Nothing of KH2's pictures is kept in them.

  pictures(mdl, bind, log) -> {(form, t): hdtex.Hd}     mdl = his baked model with its own bone numbers, whatever size its pictures are; bind = his bones' bind pose.
      t = which of his pictures it stands in for: 0 clothes, 1 skin and hair (Anti Form only). A form that fails is left out with a line
  stem(form, t)                                         the texture's name
  skins(mats, have) -> [[material ..] ..]               one row a skin: 0 = his own, n = form n (SKINS). mats = the model's materials; a form not made has his own clothes
  texturegroup(rows) -> .qc text                        the rows as studiomdl wants them, "" for none
Alpha means two things in one picture: how much of a point shines by itself (the solid materials, $selfillum), and where hair and necklace are cut out (KH2's see-through
triangles, "_a"). Their places in the picture do not touch.
"""
import importlib
from concurrent.futures import ThreadPoolExecutor
from dataclasses import replace

import numpy as np

from .. import hdtex, skrg
from . import cloth

SKINS = ("valor", "wisdom", "limit", "master", "final", "anti")   # skin 1 .. 6: core/character.lua Character.OUTFITS
AT_ONCE = 2                                                       # (about 500 MB each)


def stem(form, t):
    return f"roxas_{form}_t{t}"


def _rgba(tx):
    return np.frombuffer(bytes(tx.bgra), np.uint8).reshape(tx.h, tx.w, 4)[..., (2, 1, 0, 3)]


def _body(mdl):
    """the model without the weapon it may hold"""
    return replace(mdl, groups=[g for g in mdl.groups if not g.attr & skrg.ATTR_WEAPON])


def _cut(mdl, t, see):
    return hdtex.used(replace(mdl, groups=[g for g in mdl.groups if g.tex == t and bool(g.attr & skrg.ATTR_ALPHA) == see]), t, cloth.N, cloth.N)


def _finish(mdl, t, own, color, glow):
    """one picture for the game: alpha = the shine, or the cut-out where see-through triangles lie"""
    px, solid, see = cloth.lit(color, glow), _cut(mdl, t, False), _cut(mdl, t, True)
    rgb = hdtex.pad(px[..., :3], solid | see)
    alpha = np.where(see, hdtex.big(own, (cloth.N, cloth.N))[..., 3], np.where(solid, px[..., 3], 0)).astype(np.uint8)
    return hdtex.Hd(cloth.N, cloth.N, np.dstack([rgb[..., ::-1], alpha]).tobytes(), "dxt5")


def _triangles(mdl, bind):
    """-> uv (n, 3, 2), places on the body (n, 3, 3) of his clothes"""
    mats = np.concatenate([bind, np.repeat(np.eye(4)[None], max(0, mdl.n_bones - len(bind)), 0)])
    tri = np.concatenate([mdl.idx[g.first:g.first + g.n].reshape(-1, 3).astype(np.int64) for g in mdl.groups if g.tex == 0])
    return np.stack([mdl.verts["u"], mdl.verts["v"]], -1)[tri].astype(np.float64), skrg.positions(mdl, mats)[tri]


def pictures(mdl, bind, log=print):
    mdl = _body(mdl)
    own = {t: _rgba(mdl.textures[t]) for t in (0, 1)}
    suit = cloth.Cloth(own[0][..., :3], *_triangles(mdl, bind), log)

    def one(form):
        try:
            m = importlib.import_module(f"{__name__}.{form}")
            out = {(form, 0): _finish(mdl, 0, own[0], *m.draw(suit.copy()))}
            if hasattr(m, "head"):
                out[form, 1] = _finish(mdl, 1, own[1], *m.head(own[1][..., :3]))
            return out
        except Exception as e:
            log(f"WARNING roxas {form}: {type(e).__name__}: {e}: his normal clothes in this form")
            return {}
    out = {}
    with ThreadPoolExecutor(AT_ONCE) as pool:
        for r in pool.map(one, SKINS):
            out.update(r)
    return out


def _swap(mat, form, have):
    """roxas_t0_a -> roxas_valor_t0_a"""
    who, rest = mat.split("_t", 1)
    return stem(form, rest) if (form, int(rest.split("_")[0])) in have else mat


def skins(mats, have):
    return [list(mats)] + [[_swap(m, f, have) for m in mats] for f in SKINS] if have else []


def texturegroup(rows):
    if not rows:
        return ""
    return '$texturegroup "outfits"\n{\n' + "".join("\t{ " + " ".join(f'"{m}"' for m in r) + " }\n" for r in rows) + "}\n"
