"""Sora's skeleton from the bake's skel.txt (Task 6 step gmod_skel) and pose-space helpers.

skel.txt line: idx parent depth kids infl | bind world x y z (cm, KH2 model space, +x left). Matrices here are column
form (v' = M @ [x y z 1]); model = parent_model @ local.
"""
from dataclasses import dataclass

import numpy as np

# KH2 (+x left, +y up, +z forward) -> Source (+x forward, +y left, +z up): a cyclic swap, so handedness is kept.
KH2_TO_SOURCE = np.array([[0.0, 0.0, 1.0], [1.0, 0.0, 0.0], [0.0, 1.0, 0.0]])


@dataclass
class Skel:
    parents: list
    bind: np.ndarray   # (n, 3) bind world positions, KH2 cm
    infl: list         # influences per bone (skel.txt column)

    def children(self, b):
        return [i for i, p in enumerate(self.parents) if p == b]

    def subtree(self, b):
        out, todo = [], [b]
        while todo:
            x = todo.pop()
            out.append(x)
            todo += self.children(x)
        return sorted(out)

    def ancestors(self, b):
        out, a = [], self.parents[b]
        while a >= 0:
            out.append(a)
            a = self.parents[a]
        return out


def read(path):
    parents, bind, infl = [], [], []
    with open(path, encoding="utf-8") as f:
        for ln in f:
            if ln.startswith("#") or not ln.strip():
                continue
            left, right = ln.split("|")
            c = left.split()
            if int(c[0]) != len(parents):
                raise ValueError(f"{path}: bone {c[0]} out of order")
            parents.append(int(c[1]))
            infl.append(int(c[4]))
            bind.append([float(x) for x in right.split()])
    return Skel(parents, np.array(bind), infl)


def orthonormal(m):
    """m with its 3x3 part replaced by the nearest rotation (polar decomposition): Source bones carry no scale"""
    m = np.asarray(m, dtype=np.float64)
    out = m.reshape(-1, 4, 4).copy()
    u, _s, vt = np.linalg.svd(out[:, :3, :3])
    neg = np.linalg.det(u @ vt) < 0
    u[neg, :, 2] *= -1
    out[:, :3, :3] = u @ vt
    return out.reshape(m.shape)


def to_local(model, parents):
    """(n, 4, 4) model matrices -> parent-relative locals (root bones keep their model matrix)"""
    model = np.asarray(model, dtype=np.float64)
    local = np.array(model, copy=True)
    for b, p in enumerate(parents):
        if p >= 0:
            local[b] = np.linalg.inv(model[p]) @ model[b]
    return local


def to_source(model, scale):
    """KH2 model matrices (..., 4, 4) -> Source space, positions times scale (units per KH cm): A M A^-1, A = scale * P"""
    a = np.eye(4)
    a[:3, :3] = KH2_TO_SOURCE * scale
    ai = np.linalg.inv(a)
    return a @ model @ ai


def points_to_source(p, scale):
    return (np.asarray(p) @ KH2_TO_SOURCE.T) * scale
