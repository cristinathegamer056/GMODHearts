"""Raw motions (a finished matrix per bone and pose, 30 poses a second; Larxene's dashes and claws): their length (kh2bin.motion_info, bossbake.gfr)
and their poses (sorabake's RawMotion). Every number here is made up, no KH2 data.
The tool: GMODSORA_SORABAKE=<sorabake.exe>, else the kit's when it was built from these sources.
Against real ones, LOCAL: GMODSORA_RAW_MSET=<an .mset with raw motions>, skipped without it"""
import math
import os
import struct
import subprocess
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "boss"), os.path.join(HERE, "..", "sorabuild", "sounds", "mine")]
import bossbake  # noqa: E402
import kh2bin  # noqa: E402
from test_boss_roxas import anb, bar, motion, mset, trig  # noqa: E402
from test_emu_mend import KIT, tool  # noqa: E402

REAL = os.environ.get("GMODSORA_RAW_MSET")


def turn_y(a):
    """KH2 rows of a turn about y"""
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]], float)


def mat(pos=(0, 0, 0), rot=None, scale=(1, 1, 1)):
    m = np.eye(4)
    m[:3, :3] = np.diag(scale) @ (np.eye(3) if rot is None else rot)
    m[3, :3] = pos
    return m


def raw(poses, roots=None, fs=0.0, fe=None, fr=None, fps=30.0, gfr=None, kind=1):
    """a raw motion (BAR type 9): poses = per pose its bones' matrices, roots = a matrix per pose"""
    n, bones = len(poses), len(poses[0])
    fe = fs + n - 1 if fe is None else fe
    fr = fe if fr is None else fr
    gfr = int(round((fe - fs) * 60 / fps)) if gfr is None and fps else gfr or 0
    body = np.asarray(poses, "<f4").tobytes()
    tail = np.asarray(roots, "<f4").tobytes() if roots is not None else b""
    at = 0x60 + len(body)
    h = struct.pack("<4i", kind, 0, at + len(tail), 0)
    h += struct.pack("<8i", bones, 0, 0, 0, gfr, n, 0x60, at if tail else 0) + bytes(32) + struct.pack("<4f", fs, fe, fps, fr)
    return bytes(0x90) + h + body + tail


def entry(mo, ranges=(), frames=()):
    return bar([(9, "raw", mo), (16, "tr", trig(ranges, frames))])


STILL = [[mat()]] * 4


class Length(unittest.TestCase):
    def test_raw(self):
        self.assertEqual(bossbake.gfr(raw(STILL)), (6, 6, 0, 6))                     # 3 of 30 a second = 6 GFR, it holds
        self.assertEqual(bossbake.gfr(raw(STILL, fr=0)), (6, 0, 0, 6))               # it begins anew
        self.assertEqual(bossbake.gfr(raw(STILL, fr=1)), (6, 2, 0, 6))
        self.assertEqual(kh2bin.motion_info(raw(STILL, fr=1)), (6, 0.0, 3.0, 1.0))

    def test_a_late_start_is_the_first_pose(self):
        """KH2 does not add FrameStart to a raw motion's time (EXE), as it does to the other kind's (EXE)"""
        self.assertEqual(bossbake.gfr(raw(STILL, fs=25.0, fr=26.0)), (6, 2, 0, 6))

    def test_the_other_kind_as_before(self):
        self.assertEqual(bossbake.gfr(motion(100, 40, fs=10.0)), (180, 60, 20, 180))

    def test_unknown_kind(self):
        for kind in (2, 7, -1):
            m = raw(STILL, kind=kind)
            for f in (bossbake.gfr, kh2bin.motion_info):
                with self.assertRaisesRegex(ValueError, "motion type %d" % kind):
                    f(m)

    def test_a_broken_one(self):
        for m in (raw(STILL)[:-1], raw(STILL, fps=0.0, gfr=6), raw(STILL, gfr=0), raw(STILL, gfr=1 << 20), bytes(0x94)[:-4] + b"\1\0\0\0", b""):
            with self.assertRaisesRegex(ValueError, "motion"):
                bossbake.gfr(m)

    def test_set_names_the_slot(self):
        rows, _ = bossbake.motion_set(mset({3: entry(raw(STILL), [(10, 1, 4, [77, 2])]), 5: anb(20, 20)}), 2)
        self.assertEqual({s: (r["len"], r["loop_top"]) for s, r in rows.items()}, {3: (6, 6), 5: (40, 40)})
        self.assertEqual(rows[3]["rg"], [[10, 1, 4, [77, 2]]])
        self.assertNotIn("frames", rows[3])
        with self.assertRaisesRegex(bossbake.BossError, "motion 3 .*motion type 9"):
            bossbake.motion_set(mset({3: entry(raw(STILL, kind=9))}), 2)


def ask(data, slot):
    """`sorabake raw` -> (rc, text, {frames, loop, loops, root, yaw}, roots (gfr, 4), matrices (gfr, bones, 4, 3) without the root's way)"""
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "m.mset")
        with open(p, "wb") as f:
            f.write(data)
        env = {k: v for k, v in os.environ.items() if not k.startswith("SORABAKE_")}
        env.setdefault("DOTNET_ROOT", os.path.join(KIT, "dotnet"))
        r = subprocess.run([tool(), "raw", p, str(slot)], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if r.returncode:
        return r.returncode, r.stdout, None, None, None
    rows = [ln.split() for ln in r.stdout.splitlines()]
    head = dict(x.split("=") for x in rows[0])
    at = np.array([x[1:] for x in rows if x[0] == "root"], float)
    m = np.array([x[1:] for x in rows if x[0] == "bone"], float)
    return 0, r.stdout, {k: int(v) for k, v in head.items()}, at, m.reshape(len(at), -1, 4, 3)


@unittest.skipUnless(tool(), "no sorabake of these sources (Update-Kit, or GMODSORA_SORABAKE)")
class Poses(unittest.TestCase):
    def one(self, mo):
        rc, text, head, root, m = ask(mset({2: entry(mo)}), 2)
        self.assertEqual(rc, 0, text)
        return head, root, m

    def near(self, a, b, tol=1e-5):
        np.testing.assert_allclose(a, b, atol=tol)

    def test_length_and_each_pose(self):
        """pose k at GFR 2k as it stands in the file, each bone its own; half way between two of them in between"""
        P = [[mat((k, 10 * k, b), turn_y(0.1 * b)) for b in range(3)] for k in range(4)]
        head, root, m = self.one(raw(P, fr=1))
        self.assertEqual(head, {"frames": 6, "loop": 2, "loops": 1, "bones": 3, "root": 0, "yaw": 0})
        self.assertEqual(m.shape, (7, 3, 4, 3))
        for k in range(4):
            self.near(m[2 * k], np.array(P[k])[:, :, :3])
        for k in range(3):
            self.near(m[2 * k + 1][:, 3], [[k + .5, 10 * k + 5, b] for b in range(3)])
            self.near(m[2 * k + 1][:, :3], np.array(P[k])[:, :3, :3])

    def test_turn_between_two_poses(self):
        """EXE: the two axes that turn most are mixed, the third is made from them: half of a quarter turn is an eighth
        and the bone does not shrink; sizes are mixed on their own"""
        head, _root, m = self.one(raw([[mat()], [mat(rot=turn_y(math.pi / 2), scale=(2, 1, 3))]]))
        self.assertEqual(head["frames"], 2)
        self.near(m[1][0][:3], np.diag([1.5, 1, 2]) @ turn_y(math.pi / 4))
        self.near(m[2][0][:3], np.diag([2, 1, 3]) @ turn_y(math.pi / 2))

    def test_the_most_turned_axis_leads(self):
        """X and Z of the second pose's bone are not at right angles: X, the more turned one, stays the mixed one, Z is set by it"""
        b = mat()
        b[0, :3] = [0, 0, -1]                                   # x: a quarter turn
        b[2, :3] = [math.sin(1), 0, math.cos(1)]                # z: 57 degrees
        _h, _r, m = self.one(raw([[mat()], [b]]))
        self.near(m[1][0][0], [math.sqrt(.5), 0, -math.sqrt(.5)])
        self.near(m[1][0][2], [math.sqrt(.5), 0, math.sqrt(.5)])

    def test_the_way_of_the_root_is_taken_out(self):
        """as the other kind's: the bones hold the way, the file has it beside them; the runtime moves the body by it"""
        way = [(0, 0, -300), (0, 0, -100), (0, 50, 0)]
        P = [[mat((1, 2, 3)) @ mat(w)] for w in way]
        head, root, m = self.one(raw(P, [mat(w) for w in way]))
        self.assertEqual((head["root"], head["yaw"]), (1, 0))
        self.near(root, [[0, 0, 0, 0], [0, 0, 100, 0], [0, 0, 200, 0], [0, 25, 250, 0], [0, 50, 300, 0]], 1e-3)
        self.near(m[:, 0, 3], [[1, 2, -297]] * 5, 1e-3)

    def test_a_root_that_turns(self):
        """past half a turn the angle goes on (the runtime mixes between frames)"""
        a = [0, 1.5, 3.0, 4.5]
        P = [[mat((0, 0, 5)) @ mat((k, 0, 0), turn_y(x))] for k, x in enumerate(a)]
        head, root, m = self.one(raw(P, [mat((k, 0, 0), turn_y(x)) for k, x in enumerate(a)]))
        self.assertEqual((head["root"], head["yaw"]), (1, 1))
        self.near(root[::2, 3], a)
        self.near(m[::2, 0], [mat((0, 0, 5))[:, :3]] * 4)

    def test_the_end(self):
        """a loop's last frame is its last pose; fewer poses than frames: the last one stays (EXE)"""
        P = [[mat((k, 0, 0))] for k in range(3)]
        self.near(self.one(raw(P, fr=0))[2][:, 0, 3, 0], [0, .5, 1, 1.5, 2])
        self.near(self.one(raw(P, fe=4.0))[2][:, 0, 3, 0], [0, .5, 1, 1.5, 2, 2, 2, 2, 2])

    def test_length_as_the_table_has_it(self):
        for mo in (raw(STILL), raw(STILL, fr=0), raw(STILL, fr=2), raw(STILL, fs=25.0, fr=26.0), raw([[mat()]] * 9, fps=60.0)):
            length, top, _s, _t = bossbake.gfr(mo)
            head = self.one(mo)[0]
            self.assertEqual((head["frames"], head["loop"]), (length, top))

    def test_unknown_kind_and_broken(self):
        for mo, want in ((raw(STILL, kind=2), "motion type 2"), (raw(STILL)[:-1], "raw motion"), (raw(STILL, gfr=1 << 20), "raw motion")):
            rc, text, *_ = ask(mset({2: entry(mo)}), 2)
            self.assertNotEqual(rc, 0)
            self.assertIn("slot 2 ", text)
            self.assertIn(want, text)


@unittest.skipUnless(REAL and tool(), "GMODSORA_RAW_MSET and a sorabake of these sources")
class Real(unittest.TestCase):
    def test_every_raw_motion(self):
        with open(REAL, "rb") as f:
            data = f.read()
        rows, _ = bossbake.motion_set(data, 1)
        n = 0
        for slot, _nm, mo, _tr in kh2bin.mset(data):
            if not mo or struct.unpack_from("<i", mo, 0x90)[0] != 1:
                continue
            n += 1
            rc, text, head, root, m = ask(data, slot)
            self.assertEqual(rc, 0, text)
            self.assertEqual((head["frames"], head["loop"]), (rows[slot]["len"], rows[slot]["loop_top"]), slot)
            bones, poses, at, way = (struct.unpack_from("<i", mo, 0xa0 + o)[0] for o in (0, 0x14, 0x18, 0x1c))
            f = np.frombuffer(mo, "<f4", bones * poses * 16, 0x90 + at).reshape(poses, bones, 4, 4).astype(float)
            if way:
                w = np.frombuffer(mo, "<f4", poses * 16, 0x90 + way).reshape(poses, 4, 4).astype(float)
                f = f @ (np.linalg.inv(w) @ w[0])[:, None]
            k = min(poses, head["frames"] // 2 + 1)
            np.testing.assert_allclose(m[:2 * k:2], f[:k, :, :, :3], atol=2e-3, err_msg=str(slot))
        self.assertGreater(n, 0)


if __name__ == "__main__":
    unittest.main()
