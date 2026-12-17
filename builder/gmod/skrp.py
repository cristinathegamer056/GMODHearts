"""Reader for sora_pose.bin, magic 'SKRP' v1 (format: builder/sorabuild/cs/sorabake/Program.cs, "sora_pose.bin").

Per slot: (GFR frames + 1) poses x bones x 12 f32 = rows r0..r3 of each bone's KH2 model matrix (row vectors,
v' = x r0 + y r1 + z r2 + w r3), root move already taken out. Returned here in column form (M @ [x y z 1]).
"""
import struct

import numpy as np

MAGIC = 0x50524B53


class Pose:
    def __init__(self, path):
        with open(path, "rb") as f:
            self._b = f.read()
        magic, ver, ns, nb = struct.unpack_from("<4I", self._b, 0)
        if magic != MAGIC or ver != 1:
            raise ValueError(f"{path}: not an SKRP v1 file")
        self.n_bones = nb
        self.dir = {}
        for i in range(ns):
            slot, n, off = struct.unpack_from("<HHI", self._b, 16 + 8 * i)
            self.dir[slot] = (n, off)

    def slot(self, slot):
        """(poses, n_bones, 4, 4) float64 column-form model matrices"""
        if slot not in self.dir:
            raise KeyError(f"slot {slot} not in the pose bake")
        n, off = self.dir[slot]
        rows = np.frombuffer(self._b, "<f4", n * self.n_bones * 12, off).reshape(n, self.n_bones, 4, 3)
        return rows_to_col(rows)


def rows_to_col(rows):
    """(..., 4, 3) KH2 rows r0..r3 -> (..., 4, 4) column matrices"""
    m = np.zeros(rows.shape[:-2] + (4, 4))
    m[..., :3, :] = np.swapaxes(rows, -1, -2)
    m[..., 3, 3] = 1.0
    return m
