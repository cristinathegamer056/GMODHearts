"""Studiomdl SMD (version 1) writer: nodes, skeleton frames, triangles. Rotation = Rz @ Ry @ Rx (Source SMD order)."""
import math

import numpy as np


def euler(r):
    """3x3 rotation -> (rx, ry, rz) with r = Rz(rz) @ Ry(ry) @ Rx(rx)"""
    sy = -r[2, 0]
    sy = min(1.0, max(-1.0, sy))
    ry = math.asin(sy)
    if abs(sy) < 0.999999:
        rx = math.atan2(r[2, 1], r[2, 2])
        rz = math.atan2(r[1, 0], r[0, 0])
    else:   # gimbal: put everything in rz
        rx = 0.0
        rz = math.atan2(-r[0, 1], r[1, 1])
    return np.array([rx, ry, rz])


def rot_from_euler(e):
    rx, ry, rz = e
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    x = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return z @ y @ x


def from_matrix(m):
    """local 4x4 (orthonormal) -> (pos, euler)"""
    return m[:3, 3].copy(), euler(m[:3, :3])


def f(x):
    s = f"{x:.6f}"
    return "0.000000" if s == "-0.000000" else s


def write_text(names, parents, frames, triangles=None):
    """names / parents per node; frames = [[(pos, euler) per node] per frame]; triangles = [(material,
    [(bone, pos, normal, (u, v)) x 3])] or None (an animation file). bone = a node, or [(node, weight), ..]."""
    out = ["version 1", "nodes"]
    for i, (n, p) in enumerate(zip(names, parents)):
        out.append(f'{i} "{n}" {p}')
    out += ["end", "skeleton"]
    for t, fr in enumerate(frames):
        out.append(f"time {t}")
        for i, (pos, e) in enumerate(fr):
            out.append(f"{i} {f(pos[0])} {f(pos[1])} {f(pos[2])} {f(e[0])} {f(e[1])} {f(e[2])}")
    out.append("end")
    if triangles is not None:
        out.append("triangles")
        for mat, vs in triangles:
            out.append(mat)
            for bone, pos, nrm, uv in vs:
                links = bone if isinstance(bone, list) else [(bone, 1.0)]
                out.append(f"{links[0][0]} {f(pos[0])} {f(pos[1])} {f(pos[2])} {f(nrm[0])} {f(nrm[1])} {f(nrm[2])} "
                           f"{f(uv[0])} {f(uv[1])} {len(links)} " + " ".join(f"{b} {w:.6f}" for b, w in links))
        out.append("end")
    return "\n".join(out) + "\n"
