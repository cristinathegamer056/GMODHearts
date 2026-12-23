"""Effects from every side (D-FX-18): the recording -> fxdata.batch_rows -> fxpack -> core/fxpack.lua -> core/fxplay.lua draw_batch, against what
KH2 draws for the same camera by the recorder's own rule (sorabuild/fxrec/fxsolve.py: corner = c R + o W), worked out here on its own.
What it holds down: beams that slid out from under their crosses when the camera looked down (upright parts), the orbs' tails as a
four-cornered cloth (ribbons), points carried along that KH2 leaves behind (ages), and pieces torn away between two steps (core/fxflow.lua).

Made-up effects always. Every element of a real recording: KH2SORA_PHF2 = one or more fx/kh2_fx.bin, separated by ; (a few minutes each);
the smooth check of all of them too: KH2SORA_FXSMOOTH=1 (long)."""
import os
import subprocess
import sys
import tempfile
import unittest
import unittest.mock

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_gmod_fxdata as made  # noqa: E402  (sets the path to builder/)
from test_gmod_forms import LUAJIT  # noqa: E402
from gmod import fxdata, fxpack  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.normpath(os.path.join(HERE, "..", "..", "addon", "kh2sora", "lua"))
CAMERAS = ((0, 0), (60, 35), (150, 20), (250, -30))     # yaw, pitch (> 0 looks down)
DRAW = os.path.normpath(os.path.join(HERE, "..", "..", "tests", "lib", "fxdraw.lua"))
KHCM = 2.54                                             # KH2 cm in a GMod unit
MOST = 1200                                             # vertices looked at in one batch
NEAR = 0.15                                             # cm; + the recorder's own rounding: 5e-4 of the distance (fxsolve.FAR_TOL is 5e-5 a number)

# Known exceptions. TORN: element -> why it may
TORN = {"bex390.37": "his clouds: 28 of 400,000 triangles, 20 m wide each and nearly alike", "bex390.37~60": "the same",
        # OPEN, a real one, small: flames in a ring, nearly alike, 26 cm apart: for one recorded frame some are matched with the next one along
        "fire_3.2": "a flame slides to its neighbour's place for one frame", "fire_3.5": "the same"}


def kh2_screen(flags, p, o, cam, axis=(0, 1, 0)):
    """(right, up) in cm on the screen of a camera at the owner, KH2's rule. p, o = the recording's (KH2 space, y down)"""
    y, t = np.radians(cam)
    # the recording's space at yaw 0: +x = right, +y = down, +z = ahead (fxdata.place: baked -x, -y, z; baked +z = GMod +x, +x = GMod +y)
    right = np.array([np.cos(y), 0, np.sin(y)])         # GMod (sin, -cos, 0) = ahead x sin - left x cos
    ahead = np.array([-np.sin(y), 0, np.cos(y)])
    down = np.array([-ahead[0] * np.sin(t), np.cos(t), -ahead[2] * np.sin(t)])
    x, d = p @ right, p @ down
    if flags & fxdata.RIBBON:                           # W = R J
        x, d = x - o @ down, d + o @ right
    elif flags & fxdata.UPRIGHT:                        # turned about the owner's up (axis) only: across = right, on = forward, square to it (D-BOSS-85)
        axis = np.array(axis, float)
        across = np.cross(axis, np.cross(right, down))
        across = across / np.linalg.norm(across) if np.linalg.norm(across) > 1e-6 else right     # (it looks along the axis)
        w = o @ np.stack([across, axis, np.cross(across, axis)])
        x, d = x + w @ right, d + w @ down
    else:
        x, d = x + o[:, 0], d + o[:, 1]
    return np.stack([x, -d], 1)


def loose(p, err):
    """how far a ribbon's way can turn by the rounding of its points (the pack's err, the recorder's), per vertex: the ends of the arcs 24 .. 35
    stand still where they came down, 20 m out, in pieces of under 1 cm. The shortest of the piece and the ones after it counts"""
    q = p.reshape(-1, 6, 3)
    n = np.linalg.norm(q[:, 0] - q[:, 1], axis=1)
    n = np.min([np.r_[n[k:], np.full(min(k, len(n)), np.inf)][:len(n)] for k in range(9)], axis=0)
    return np.repeat(np.minimum(2, 4 * (err + 5e-5 * np.linalg.norm(q[:, 0], axis=1)) / np.maximum(n, 1e-9)), 6)


@unittest.skipIf(LUAJIT is None, "no luajit (tools/Get-LuaJit.ps1)")
class Steady(unittest.TestCase):
    def draw(self, payload, speed=0, smooth=0, cams=CAMERAS):
        with tempfile.TemporaryDirectory() as d:
            src, out = os.path.join(d, "e"), os.path.join(d, "o")
            with open(src, "wb") as f:
                f.write(payload)
            r = subprocess.run([LUAJIT, DRAW, ADDON, src, out, str(speed), str(smooth)]
                               + ["%g:%g" % c for c in cams], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr[-600:])
            return r.stdout if smooth else np.fromfile(out, "<f4").reshape(-1, 3).astype(float) * KHCM

    def faults(self, frames):
        """[text] for one element's frames ([[(batch head, vertices)]]), unbound"""
        white, kept = (255,) * 4, []
        for fr in frames:
            kept.append([(b, vs if b[2] & fxdata.RIBBON or len(vs) <= MOST else vs[:MOST]) for b, vs in fr if vs])     # (a ribbon stays whole)
        packed = [[("t", 0, b[2], [r[:7] + white + r[11:] for r in fxdata.batch_rows(b, vs, False)]) for b, vs in fr] for fr in kept]
        if not any(packed):
            return []
        payload, st = fxpack.encode_element(packed, False, 0, False, 0, None, up=fxdata.own_up(kept, False))
        got, q, out = self.draw(payload), 0, []
        near = NEAR + 2 * (st["err_pos"] + st["err_off"])
        for cam in CAMERAS:
            y, t = np.radians(cam)
            R = np.array([np.sin(y), -np.cos(y), 0])
            U = np.array([np.sin(t) * np.cos(y), np.sin(t) * np.sin(y), np.cos(t)])
            for i, fr in enumerate(kept):
                for j, (b, vs) in enumerate(fr):
                    v = got[q:q + len(vs)]
                    q += len(vs)
                    a = np.array([w[:6] for w in vs], float)
                    e = np.abs(np.stack([v @ R, v @ U], 1) - kh2_screen(b[2], a[:, :3], a[:, 3:], cam, fxdata.own_axis(b) or (0, 1, 0))).max(1)
                    far = near + 5e-4 * np.linalg.norm(a[:, :3], axis=1)
                    if b[2] & fxdata.RIBBON:            # its way comes from two rounded points: the shorter that piece, the less it says
                        far = far + np.linalg.norm(a[:, 3:], axis=1) * loose(a[:, :3], st["err_pos"])
                    if (e > far).any():
                        k = int((e - far).argmax())
                        out.append("camera %s frame %d batch %d (flags %d): a corner %.2f cm off" % (cam, i, j, b[2], e[k]))
        self.assertEqual(q, len(got))
        aged = [(j, i) for i, fr in enumerate(kept) for j, (b, vs) in enumerate(fr) if not b[2] & fxdata.RIBBON and any(w[8] for w in vs)]
        if aged:                                        # the owner flies: what has an age stays where he was
            speed, cam = 3, CAMERAS[:1]
            still, fly = self.draw(payload, 0, 0, cam), self.draw(payload, speed, 0, cam)
            q = 0
            for i, fr in enumerate(kept):
                for j, (b, vs) in enumerate(fr):
                    if (j, i) in aged:
                        want = np.array([-w[8] * speed * KHCM for w in vs])
                        e = np.abs((fly - still)[q:q + len(vs), 0] - want).max()
                        if e > 0.05:
                            out.append("frame %d batch %d: a point %.2f cm from where its owner was" % (i, j, e))
                    q += len(vs)
        return out

    # ---- made-up ----
    def head(self, flags):
        return fxdata.BATCH.unpack(made.batch(0, flags, 2, [])[:fxdata.BATCH.size])

    def test_a_beam_under_its_cross(self):
        beam = lambda h: (self.head(5), [made.vert(x, -h - y, 250, x, h, 0, .5, .5) for x, y in  # noqa: E731
                                         ((-9, 0), (9, 0), (-9, 100), (-9, 100), (9, 0), (9, 100))])
        frames = [[beam(319)], [beam(-207)], [beam(218)]]
        self.assertEqual(self.faults(frames), [])
        with unittest.mock.patch.object(fxdata, "place", lambda q, bound, flags=0: (-q[0], -q[1], q[2], q[3], -q[4], q[6], q[7])):
            self.assertTrue(self.faults(frames), "the check does not see the fault it is for")

    def test_a_disc_and_an_owner_on_his_side(self):
        """D-BOSS-85: the light at a pillar's foot; the same on an owner that lies"""
        for axis in ((0, 1, 0), (0, 0, 1), (-1, 0, 0), (.6, 0, -.8)):
            head = list(self.head(5))
            head[33:42] = [0, 0, 1.4] + [1.4 * c for c in axis] + [0, 0, 0]
            disc = lambda h: [(tuple(head), [made.vert(*[-h * c for c in axis], x, h - 1, z, .5, .5)  # noqa: E731
                                             for x, z in ((-178, -178), (178, -178), (178, 178))])]
            self.assertEqual(self.faults([disc(40), disc(-170)]), [], axis)
            with unittest.mock.patch.object(fxdata, "own_up", lambda frames, bound: None):
                self.assertTrue(self.faults([disc(40)]), "the check does not see the fault it is for")

    def test_a_ribbon_from_every_side(self):
        line = [(0, 0, 0), (30, 0, 10), (60, 20, 0), (70, 50, -30), (60, 80, -30)]
        frames = [[(self.head(9), made.rib_strip(line, 12, [0] * 5))]]
        self.assertEqual(self.faults(frames), [])
        with unittest.mock.patch.object(fxdata, "RIBBON", 0):
            rows = fxdata.batch_rows(self.head(1), frames[0][0][1], False)
        with unittest.mock.patch.object(fxdata, "batch_rows", lambda b, vs, bound: rows):
            self.assertTrue(self.faults(frames), "the check does not see the fault it is for")

    def test_what_is_left_behind(self):
        old = [made.vert(x, y, 0, 3, 4, 0, .5, .5)[:8] + (a,) + made.vert(0, 0, 0, 0, 0, 0, 0, 0)[9:]
               for a in (0, 7, 31) for x, y in ((0, 0), (5, 0), (0, 5))]
        frames = [[(self.head(1), old)]]
        self.assertEqual(self.faults(frames), [])
        real = fxdata.batch_rows
        with unittest.mock.patch.object(fxdata, "batch_rows", lambda b, vs, bound: [r[:11] for r in real(b, vs, bound)]):
            self.assertTrue(self.faults(frames), "the check does not see the fault it is for")

    def test_nothing_is_torn_between_two_steps(self):
        """two standing quads change places in the list; each must stay where it is"""
        two = lambda *at: [("t", 0, 1, [(x, 0, 0, a, b, a / 64, b / 64, 255, 255, 255, 255) for x in at  # noqa: E731
                                        for a, b in ((0, 0), (9, 0), (0, 9), (0, 9), (9, 0), (9, 9))])]
        steps = [two(0, 120), two(120, 0), two(120, 0), two(0, 120), two(0, 120)]
        payload, _ = fxpack.encode_element(steps, False, 0, False, 0, None)
        self.assertEqual(self.draw(payload, 0, 1), "")

    # ---- a real recording ----
    def recordings(self):
        for path in os.environ.get("KH2SORA_PHF2", "").split(";"):
            if path:
                yield path, fxdata.Phf2(path)

    @unittest.skipUnless(os.environ.get("KH2SORA_PHF2"), "KH2SORA_PHF2 = a build's fx/kh2_fx.bin")
    def test_every_element_from_every_side(self):
        for path, src in self.recordings():
            bad = []
            for name, (_off, nf, _bone, _pf) in src.effects.items():
                if name.split("~")[0] in ("bex390.19", "bex390.20", "rxkbl.10", "rxkbd.10") or name.startswith("w_ex010") and name.split("~")[0].endswith(".10"):
                    continue                            # the blades' trails: drawn from the live blade (D-BOSS-29)
                frames = src.frames(name, min(nf, 100))
                seen = [i for i, fr in enumerate(frames) if any(vs for _b, vs in fr)]
                pick = sorted({seen[len(seen) // 4], seen[len(seen) * 2 // 3]}) if seen else []
                bad += ["%s: %s" % (name, m) for m in self.faults([frames[i] for i in pick])[:1]]
            self.assertEqual(bad, [], "%s\n%s" % (path, "\n".join(bad)))

    @unittest.skipUnless(os.environ.get("KH2SORA_PHF2") and os.environ.get("KH2SORA_FXSMOOTH"), "KH2SORA_FXSMOOTH=1 (long)")
    def test_every_element_smooth(self):
        for path, src in self.recordings():
            bad = []
            for name in src.effects:
                frames = src.frames(name, 60)
                payload, _ = fxpack.encode_element(fxdata.pack_frames(frames, False, lambda i, s, t: "t%d" % i), False, 0, False, 0, None)
                torn = self.draw(payload, 0, 1)
                if torn and name not in TORN:
                    bad.append(name + ": " + torn.splitlines()[0])
            self.assertEqual(bad, [], path)


if __name__ == "__main__":
    unittest.main()
