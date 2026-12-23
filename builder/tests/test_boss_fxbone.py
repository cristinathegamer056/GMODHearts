"""Which way round a recorded effect hangs on a real bone (plan 5 Task 5 fix round 2; core/fxbind.lua turned): Roxas' element 57, on the
dark Keyblade's bone 107, against that Keyblade's own mesh. Opt-in, KH2-derived files: GMODSORA_BOSSFX_PACK = a build's
data_static/kh2sora/fx/bex390.dat, GMODSORA_BOSSFX_SMD = its boss model's reference mesh (<bake>/actor/ex390/gmod/ex390.smd)."""
import math
import os
import sys
import unittest

sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
from gmod import fxpack  # noqa: E402

PACK, SMD = os.environ.get("GMODSORA_BOSSFX_PACK"), os.environ.get("GMODSORA_BOSSFX_SMD")
ELEMENT, BONE, NEAR = "bex390.57", "b107", 6.0   # cm


def mesh(path, bone, np):
    """the vertices weighted to `bone` in its own KH2 axes, cm (Source (x, y, z) = KH2 (z, x, y): builder/gmod/skel.py KH2_TO_SOURCE)"""
    with open(path, encoding="utf-8") as f:
        lines = [ln.split() for ln in f]
    at = lines.index(["nodes"]) + 1
    nodes, parent = {}, {}
    while lines[at] != ["end"]:
        i, n, p = lines[at]
        nodes[n.strip('"')], parent[int(i)] = int(i), int(p)
        at += 1
    at, local = lines.index(["skeleton"]) + 2, {}
    while lines[at] != ["end"]:
        i, x, y, z, a, b, c = lines[at][:7]
        (sa, ca), (sb, cb), (sc, cc) = [(math.sin(float(v)), math.cos(float(v))) for v in (a, b, c)]
        m = np.eye(4)
        m[:3, :3] = (np.array([[cc, -sc, 0], [sc, cc, 0], [0, 0, 1]]) @ np.array([[cb, 0, sb], [0, 1, 0], [-sb, 0, cb]])
                     @ np.array([[1, 0, 0], [0, ca, -sa], [0, sa, ca]]))
        m[:3, 3] = float(x), float(y), float(z)
        local[int(i)] = m
        at += 1
    at, world, b = lines.index(["triangles"]) + 1, np.eye(4), nodes[bone]
    want = b
    while b >= 0:
        world, b = local[b] @ world, parent[b]
    out = []
    for q in lines[at:]:
        if len(q) >= 12 and want in [int(v) for v in q[10:10 + 2 * int(q[9]):2]]:
            out.append([float(v) for v in q[1:4]] + [1])
    p = (np.linalg.inv(world) @ np.array(out).T).T[:, :3] * 2.54
    return np.unique(p[:, [1, 2, 0]].round(3), axis=0)


@unittest.skipUnless(PACK and SMD, "GMODSORA_BOSSFX_PACK / GMODSORA_BOSSFX_SMD not set")
class OnABone(unittest.TestCase):
    def test_57_lies_on_the_dark_keyblade(self):
        import numpy as np
        e = fxpack.decode_element(fxpack.read_pack(PACK)[ELEMENT])
        v = np.array([x[:3] for fr in e["frames"] for b in fr for x in b[3]], float)
        v = np.unique(v.round(1), axis=0)
        m = mesh(SMD, BONE, np)

        def on(p):   # share of the points within NEAR of the mesh's outline, seen from its flat side
            t = (((p[:, None, :2] - m[None, :, :2]) ** 2).sum(2)).min(1)
            return float((t < NEAR ** 2).mean())
        drawn, was = on(v * [1, -1, -1]), on(v)
        print("element 57 on the mesh: %.0f %% as KH2 has it, %.0f %% as the pack's numbers stand" % (100 * drawn, 100 * was))
        self.assertGreater(drawn, was + 0.1)


if __name__ == "__main__":
    unittest.main()
