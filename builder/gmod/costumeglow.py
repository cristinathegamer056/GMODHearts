"""Space Paranoids' suit: its glowing lines (the trial: our notes, "Answered", Task 1; our choice).

KH2 draws a round glow under the suit and the suit, with holes, over it in the same place; the glow lies by the surface's direction as the CAMERA sees it (EXE
EXE flag 0x20, the vertex shader at file EXE; only that group, flag Specular, has normals). Here it is one layer: the suit with black holes, and
through a mask of the holes a reflection ($envmap) whose surroundings are the glow, one cube for each direction of view (YAWS x PITCHES); the game picks the
one of this view and evens out the light (addon .. cl_costumeglow.lua). mat_specular 0 has no reflections: there the glow painted into the holes, standing still.

  suit(line) -> the suit with black holes, the mask of the holes      pictures = (h, w, 4) BGRA
  painted(pos, verts, pairs, line, glow) -> the suit with the glow in its holes; pairs = (suit triangle, glow triangle) in the same place
  turned(glow) -> a VTF: the cubes
"""
import struct

import numpy as np

SPECULAR = 1 << 29            # DATA: the flag of the group with the glow (OpenKh: Specular)
SIDE = 64                     # DATA: the glow is the first 64 x 64 of its picture; the rest is what lay in the PS2's memory
YAWS, PITCHES = 64, (-75, -50, -25, 0, 25, 50, 75)    # ours (the trial: one step is not seen)
N = 16                        # a face's side, ours


def glow_of(px):
    return px[:SIDE, :SIDE]


def opaque(rgb):
    return np.dstack([np.clip(rgb, 0, 255).astype(np.uint8), np.full(rgb.shape[:2], 255, np.uint8)])


def suit(line):
    a = line[..., 3:4].astype(float) / 255
    return opaque(line[..., :3] * a), opaque(np.repeat(255 - line[..., 3:4], 3, 2))


def _linear(px):
    """a reflection's picture is taken as linear light (measured in the game)"""
    v = px[..., :3].astype(float) / 255
    return opaque(np.round(np.where(v <= .04045, v / 12.92, ((v + .055) / 1.055) ** 2.4) * 255))


def painted(pos, verts, pairs, line, glow):
    """a point of the suit's picture that no triangle uses gets the glow's mean; one that several use (left and right share it): their mean"""
    h, w = line.shape[:2]
    gh, gw = glow.shape[:2]
    full = 1.0 * glow[:SIDE, :SIDE, :3]
    tot, n = np.zeros((h, w, 3)), np.zeros((h, w, 1))
    for a, b in pairs:
        b = [min(b, key=lambda x: float(np.linalg.norm(pos[x] - pos[v]))) for v in a]   # corner by corner
        x, y = verts["u"][a].astype(float) * w, verts["v"][a].astype(float) * h
        u, v = verts["u"][b].astype(float) * gw, verts["v"][b].astype(float) * gh
        d = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(d) < 1e-9:
            continue
        X, Y = np.meshgrid(np.arange(int(x.min()) - 1, int(x.max()) + 2), np.arange(int(y.min()) - 1, int(y.max()) + 2))
        A = ((y[1] - y[2]) * (X + .5 - x[2]) + (x[2] - x[1]) * (Y + .5 - y[2])) / d
        B = ((y[2] - y[0]) * (X + .5 - x[2]) + (x[0] - x[2]) * (Y + .5 - y[2])) / d
        G = 1 - A - B
        ok = (A > -.05) & (B > -.05) & (G > -.05) & (X >= 0) & (X < w) & (Y >= 0) & (Y < h)
        U = np.clip((A * u[0] + B * u[1] + G * u[2])[ok].astype(int), 0, full.shape[1] - 1)
        V = np.clip((A * v[0] + B * v[1] + G * v[2])[ok].astype(int), 0, full.shape[0] - 1)
        np.add.at(tot, (Y[ok], X[ok]), full[V, U])
        np.add.at(n, (Y[ok], X[ok]), 1)
    under = np.where(n > 0, tot / np.maximum(n, 1), full.reshape(-1, 3).mean(0))
    a = line[..., 3:4].astype(float) / 255
    return opaque(line[..., :3] * a + under * (1 - a))


def turned(glow):
    """for a view along f a reflected ray r belongs to the normal r - f; the glow's point for a normal n: (0.5 + 0.5 n.right, 0.5 - 0.5 n.up)"""
    px, a = _linear(glow_of(glow)), np.arange(N) * 2 / (N - 1) - 1
    s, t = np.meshgrid(a, a)
    one = np.ones_like(s)
    # Source's faces: +x, -x, +y, -y, up, down
    d = np.stack([np.stack(x, -1) for x in ((one, -s, -t), (-one, s, -t), (s, one, -t), (-s, -one, -t), (s, t, one), (s, -t, -one))])
    d /= np.linalg.norm(d, axis=-1, keepdims=True)
    data = []
    for p in PITCHES:
        for y in range(YAWS):
            e, h = np.radians(p), np.radians(y * 360 / YAWS)          # Source: pitch down is +
            f = np.array([np.cos(e) * np.cos(h), np.cos(e) * np.sin(h), -np.sin(e)])
            right = np.array([np.sin(h), -np.cos(h), 0.0])
            up = np.cross(right, f)
            m = d - f
            m /= np.linalg.norm(m, axis=-1, keepdims=True) + 1e-9
            u = np.clip((.5 + .5 * (m @ right)) * (px.shape[1] - 1), 0, px.shape[1] - 1).astype(int)
            v = np.clip((.5 - .5 * (m @ up)) * (px.shape[0] - 1), 0, px.shape[0] - 1).astype(int)
            c = px[v, u]
            data += [c.tobytes(), c[0].tobytes()]      # before version 7.5 a cube has a seventh face (six are refused)
    # flags: clamp s and t, no mips, no lod, cube
    head = struct.pack("<4s2IIHHIHH4x3f4xfIBIBBH", b"VTF\0", 7, 2, 80, N, N, 0x4 | 0x8 | 0x100 | 0x200 | 0x4000, YAWS * len(PITCHES), 0, 0.0, 0.0, 0.0, 1.0, 12, 1,
                       0xFFFFFFFF, 0, 0, 1)
    return head + b"\0" * (80 - len(head)) + b"".join(data)
