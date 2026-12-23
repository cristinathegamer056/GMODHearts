"""builder/gmod/conposes.py: the poses of motions that switch a constraint, from the disc's own motion code (made-up files)"""
import io
import os
import struct
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from gmod import conposes, kh2mot  # noqa: E402


def bar(entries):
    out, off, body = [b"BAR\x01" + struct.pack("<I", len(entries)) + bytes(8)], 16 + 16 * len(entries), []
    for typ, data in entries:
        out.append(struct.pack("<HH4sII", typ, 0, b"TEST", off, len(data)))
        body.append(data)
        off += len(data)
    return b"".join(out + body)


def motion(cons, start=0, end=5, fps=60):
    """cons = [(type, flag, [(time, on)])]"""
    d = bytearray(0xC0)
    recs, sws = b"", b""
    for typ, flag, sw in cons:
        recs += struct.pack("<BBhhhHH", typ, flag, 1, 2, -1, len(sw), len(sws) // 8)
        sws += b"".join(struct.pack("<fi", t, on) for t, on in sw)
    struct.pack_into("<3I", d, 0x50, len(d), len(cons), len(d) + len(recs))
    struct.pack_into("<3f", d, 0x90, start, end, fps)
    return bytes(0x90) + bytes(d) + recs + sws


SW = [(-60000000.0, 1), (2.0, 0), (4.0, 1)]


class Conposes(unittest.TestCase):
    def test_rule(self):
        sw = [(1.0, True), (2.0, False), (4.0, True)]
        self.assertEqual([conposes.active(sw, 1, t) for t in (0, 1, 2, 3, 4, 9)], [False, True, False, False, True, True])
        self.assertEqual([conposes.active([], f, 3) for f in (0, 1)], [False, True])

    def test_each_frame_comes_from_the_run_with_its_constraints(self):
        mset = bar([(0, b""), (0x11, bar([(9, motion([(0, 1, []), (3, 1, SW), (2, 1, [])]))])),
                    (0x11, bar([(9, motion([(0, 1, [(-9.0, 1)])]))]))])
        plan = conposes.plan(mset)
        self.assertEqual(list(plan), [1])                       # slot 2 has a switch that never turns it off
        seen = []

        class Got:
            def __init__(self, types):
                self.types = types

            def slot(self, s):
                return np.full((6, 2, 4, 4), float(len(self.types)))

        def pose(b, slots):
            self.assertEqual(slots, [1])
            at = [m for t, m, _z in conposes._bar(b, *conposes._bar(b, 0, len(b))[1][1:]) if t == 9][0]
            cons = conposes.motion(b, at)[2]
            seen.append([b[p - 1] for p, _f, _s in cons])
            return Got(seen[-1])

        got = conposes.poses(mset, pose)
        self.assertEqual(seen, [[0, 3, 2], [0, 2]])             # on: all three; off: the one that is off is not there
        self.assertEqual(got[1][:, 0, 0, 0].tolist(), [3, 3, 2, 2, 3, 3])

    def test_the_file_is_kh2mots(self):
        m = np.zeros((3, 4, 4, 4))
        m[..., 3, 3] = 1
        m[:, :, :3, :] = np.arange(3 * 4 * 12).reshape(3, 4, 3, 4)
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "a.skkm")
            conposes.write(p, {692: m, 30: m[:2]}, 3)
            f = kh2mot.parse(p)
            self.assertEqual((f[0], {s: n for s, (n, _o) in f[1].items()}), (3, {30: 2, 692: 3}))
            np.testing.assert_array_equal(kh2mot.frames(f, 692), m[:, :3])
            np.testing.assert_array_equal(kh2mot.frames(f, 30), m[:2, :3])

    def test_into_a_pose_bake(self):
        """into(): only the motions of that file that switch a constraint are posed again, whole (every bone, the Keyblade's too), the rest
        and the file's form stay; what moved is told"""
        mset = bar([(0x11, bar([(9, motion([(0, 1, [])]))])), (0x11, bar([(9, motion([(0, 1, []), (3, 1, SW)]))])),
                    (0x11, bar([(9, motion([(3, 1, SW)]))]))])
        old = {0: np.zeros((6, 3, 4, 3), "<f4"), 1: np.ones((6, 3, 4, 3), "<f4")}      # slot 2 is not in this bake
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "pose.bin")
            head, body, off = struct.pack("<4I", 0x50524B53, 1, 2, 3), b"", 16 + 16
            for s, a in old.items():
                head += struct.pack("<HHI", s, 6, off + len(body))
                body += a.tobytes()
            with open(p, "wb") as f:
                f.write(head + body)

            def pose(b, slots):
                self.assertEqual(slots, [1])
                at = [m for t, m, _z in conposes._bar(b, *conposes._bar(b, 0, len(b))[1][1:]) if t == 9][0]
                n = len(conposes.motion(b, at)[2])
                m = np.zeros((6, 3, 4, 4))
                m[..., 3, 3], m[:, :, :3, :3], m[:, 2, 0, 3] = 1, 1, 1 + 10 * (2 - n)
                m[:, :, :3, 3] += 1
                return type("P", (), {"slot": lambda self, s: m})()

            told = conposes.into(p, mset, pose)
            self.assertEqual(list(told), [1])
            self.assertEqual((told[1]["gfr"], told[1]["bones"]), ((0, 5), 1))
            q = conposes.skrp.Pose(p)
            self.assertEqual((q.n_bones, {s: n for s, (n, _o) in q.dir.items()}), (3, {0: 6, 1: 6}))
            np.testing.assert_array_equal(q.slot(0)[:, :, :3], 0)
            self.assertEqual(q.slot(1)[:, 2, 0, 3].tolist(), [2, 2, 12, 12, 2, 2])
            self.assertEqual(os.listdir(d), ["pose.bin"])
            with open(p, "rb") as f:
                was = f.read()
            self.assertEqual(conposes.into(p, bar([(0x11, bar([(9, motion([(0, 1, [])]))]))]), None), {}, "nothing switches: nothing is run")

            def short(b, slots):
                return type("P", (), {"slot": lambda self, s: np.zeros((6, 2, 4, 4))})()
            with self.assertRaisesRegex(ValueError, "slot 1"):
                conposes.into(p, mset, short)
            with open(p, "rb") as f:
                self.assertEqual(f.read(), was, "the file stays as it was")

    def test_the_forms_files_stand_next_to_soras(self):
        """kh2mot.py main: after Sora's file one per form, each asked for exactly the slots its own mset switches; a failure = plain arms"""
        asked = []

        def make(tool, exe, mdlx, mset, out, runner=None, slots=kh2mot.SWITCH_SLOTS):
            asked.append((os.path.basename(mset), list(slots)))
            if "KH1F" in mset:
                raise RuntimeError("no")
            return "wrote"

        with tempfile.TemporaryDirectory() as d:
            for m in ("P_EX100", "P_EX100_BTLF", "P_EX100_KH1F"):
                for x in (".mdlx", ".mset"):
                    with open(os.path.join(d, m + x), "wb") as f:
                        f.write(bar([(0, b""), (0x11, bar([(9, motion([(0, 1, SW)]))]))]))
            out = os.path.join(d, "o", "sora_kh2mot.skkm")
            log = io.StringIO()
            with mock.patch.object(kh2mot, "make", make), redirect_stdout(log):
                self.assertEqual(kh2mot.main(["--tool", "t", "--kh2exe", "e", "--mdlx", os.path.join(d, "P_EX100.mdlx"),
                                              "--mset", os.path.join(d, "P_EX100.mset"), "--out", out]), 0)
            self.assertEqual(asked, [("P_EX100.mset", list(kh2mot.SWITCH_SLOTS)), ("P_EX100_BTLF.mset", [1]), ("P_EX100_KH1F.mset", [1])])
            self.assertEqual(kh2mot.form_file(out, "valor"), os.path.join(os.path.abspath(d), "o", "forms", "valor_kh2mot.skkm"))
            self.assertIn("WARNING limit", log.getvalue())


if __name__ == "__main__":
    unittest.main()
