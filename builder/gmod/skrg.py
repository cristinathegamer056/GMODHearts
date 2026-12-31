"""Reader for sora_model.bin, magic 'SKRG' v1 (format: builder/sorabuild/cs/sorabake/Program.cs, "sora_model.bin").

KH2 model space: cm, +x left, +y up, +z forward. Every influence is (bone, x*w, y*w, z*w, w) in the bone's frame;
the vertex = sum of infl * M[bone] (row vectors). Textures are BGRA8 (OpenKh ToBgra32), alpha already 0..255.
"""
import struct
from dataclasses import dataclass

import numpy as np

MAGIC = 0x47524B53
ATTR_ALPHA = 0x1        # KH2 group bit 0: drawn in the alpha phase
ATTR_WEAPON = 0x100     # the bake's weapon-chain bit
VERT = np.dtype([("fi", "<u4"), ("n", "<u4"), ("u", "<f4"), ("v", "<f4")])
INFL = np.dtype([("b", "<u4"), ("p", "<f4", 4)])


@dataclass
class Texture:
    w: int
    h: int
    bgra: bytes


@dataclass
class Group:
    tex: int
    attr: int
    first: int
    n: int

    @property
    def alt(self):
        """Keyblade alt id (attr bits 24..29; 0 = body / no alt)"""
        return (self.attr >> 24) & 0x3F


    @property
    def part(self):
        """which part of the body, 0 = none of its own: the number that a script's obj_show_part / obj_hide_part and the frame triggers 26 / 27 name. DATA: bits 6..10 of the
        KH2 group word are Saix's 1 to 5, Xaldin's 1 to 7, Xigbar's 1 to 18, just those that their scripts and motions name; the exe's own reading was not followed"""
        return (self.attr >> 6) & 0x1F


@dataclass
class Model:
    n_bones: int
    textures: list
    groups: list
    verts: np.ndarray
    infl: np.ndarray
    idx: np.ndarray


def read(path):
    with open(path, "rb") as f:
        b = f.read()
    magic, ver, nb, ng, nt, nv, ni, nx = struct.unpack_from("<8I", b, 0)
    if magic != MAGIC or ver != 1:
        raise ValueError(f"{path}: not an SKRG v1 file")
    o = 32
    texdir = [struct.unpack_from("<4I", b, o + 16 * i) for i in range(nt)]
    o += 16 * nt
    groups = [Group(*struct.unpack_from("<4I", b, o + 16 * i)) for i in range(ng)]
    o += 16 * ng
    verts = np.frombuffer(b, VERT, nv, o)
    o += 16 * nv
    infl = np.frombuffer(b, INFL, ni, o)
    o += 20 * ni
    idx = np.frombuffer(b, "<u4", nx, o)
    textures = [Texture(w, h, b[off:off + 4 * w * h]) for (w, h, off, _addr) in texdir]
    return Model(nb, textures, groups, verts, infl, idx)


def positions(model, mats):
    """vertex positions (n, 3) in model space for column-form model matrices mats (n_bones, 4, 4), the influence sum"""
    p = model.infl["p"].astype(np.float64)
    m = mats[model.infl["b"]]
    pos = np.einsum("nij,nj->ni", m[:, :3, :], p)
    out = np.zeros((len(model.verts), 3))
    owner = np.repeat(np.arange(len(model.verts)), model.verts["n"])
    np.add.at(out, owner, pos)
    return out


def main_bone(model):
    """the heaviest bone of each vertex (n,)"""
    w = model.infl["p"][:, 3]
    best = np.full(len(model.verts), -1.0)
    bone = np.zeros(len(model.verts), dtype=np.int64)
    owner = np.repeat(np.arange(len(model.verts)), model.verts["n"])
    for k in range(len(model.infl)):
        v = owner[k]
        if w[k] > best[v]:
            best[v], bone[v] = w[k], model.infl["b"][k]
    return bone
