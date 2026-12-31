"""Gestures, the builder's side before the converter (builder/gesture, step `gestures`): the one list, its files, what a motion's head says. Made-up motions, no KH2
data; the lists hold names, sizes and sha256."""
import contextlib
import io
import json
import os
import re
import struct
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [os.path.join(REPO, "builder"), HERE]
import townfix as fix   # noqa: E402
from gesture import join, pickgestures, roster   # noqa: E402

IDS = "wave hi cheer victory relax arms think shrug look breath crouch sit".split()   # the plan's frozen names


def read(*p):
    with open(os.path.join(REPO, *p), encoding="utf-8") as f:
        return f.read()


def motion(start=0.0, end=10.0, back=None, fps=30.0, bones=228, kind=0):
    m = bytearray(0xA0 + 0x90)
    struct.pack_into("<i", m, 0x90, kind)
    struct.pack_into("<h", m, 0xA0, bones)
    struct.pack_into("<4f", m, 0xA0 + 0x80, start, end, fps, end if back is None else back)
    return fix.bar([(9, "x", bytes(m)), (16, "x", b"")])


class TheList(unittest.TestCase):
    def test_the_twelve(self):
        self.assertEqual(list(roster.GESTURES), IDS)
        used = [f for g in roster.GESTURES.values() for _part, f in g["files"]] + list(roster.SCENE.values())   # (the last two are no gestures: D-BOSS-604)
        self.assertEqual(sorted(used), sorted(roster.FILES), "every file is used once")
        self.assertEqual(len(roster.FILES), 19)
        self.assertEqual(sorted(roster.SLOT.values()), list(range(19)))
        for g in roster.GESTURES.values():
            self.assertLessEqual({g["blend_in"], g["blend_out"]}, {8, 16}, "the cross-fades a sequence is compiled with")
            self.assertIn([p for p, _f in g["files"]], ([None], ["in", "loop"], ["in", "loop", "out"]))

    def test_both_lists(self):
        for own, main, at in (("kh2_gestures.json", "kh2_files.json", 2), ("ps2_gestures.json", "kh2_files_ps2.json", 3)):
            mine = json.loads(read("builder", "gesture", own))["files"]
            self.assertEqual([r[0] for r in mine], [roster.path(f) for f in roster.FILES])
            self.assertTrue(all(re.fullmatch("[0-9a-f]{64}", r[at]) for r in mine))
            self.assertFalse({r[0] for r in mine} & {r[0] for r in json.loads(read("builder", "sorabuild", "kit", main))["files"]}, "a file of the main list stops the whole build")
        self.assertEqual([r[1] for r in mine], [roster.disc_path(f) for f in roster.FILES])

    def test_pc_and_disc_have_the_same_bytes(self):
        pc, disc = (json.loads(read("builder", "gesture", n))["files"] for n in ("kh2_gestures.json", "ps2_gestures.json"))
        self.assertEqual([r[1:] for r in pc], [r[2:] for r in disc])

    def test_nothing_stops_a_build(self):
        said = io.StringIO()
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(said):
            self.assertEqual(pickgestures.main(["--iso", os.path.join(d, "none.iso"), "--work", d]), 0)
            self.assertEqual(pickgestures.main(["--kit", d, "--image", d, "--work", d]), 0)
        self.assertEqual([x.split(":")[0] for x in said.getvalue().splitlines()], ["gestures"] * 2)


class Join(unittest.TestCase):
    """the motions of a folder -> one mset + motions.json"""
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.d, self.said = t.name, []

    def put(self, name, b):
        p = os.path.join(self.d, roster.path(name))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(b)

    def join(self):
        return join.join(self.d, self.said.append)

    def test_all(self):
        want = {}
        for i, f in enumerate(roster.FILES):
            want[f] = {"slot": i, "frames": 20 + 2 * i, "back": 6}
            self.put(f, motion(end=10.0 + i, back=3.0))
        mset, table = self.join()
        self.assertEqual((table, self.said), ({"v": 1, "motions": want}, []))
        ents = join.kh2bin.bar(mset)
        self.assertEqual([t for t, _n, _b in ents], [17] * len(roster.FILES))
        for f, r in want.items():
            self.assertEqual(ents[r["slot"]][2], motion(end=10.0 + r["slot"], back=3.0))

    def test_one_that_starts_later(self):
        self.put("EWI11104E", motion(start=5.0, end=25.0, back=15.0))
        _m, t = self.join()
        self.assertEqual(t["motions"], {"EWI11104E": {"slot": roster.SLOT["EWI11104E"], "frames": 40, "back": 20}})
        self.assertEqual(len(self.said), 1, "the missing ones in one line")

    def test_what_does_not_fit_costs_only_itself(self):
        self.put("EWI11104E", motion())
        for name, b in (("EMU10103E", motion(bones=229)), ("EEX00018E", motion(kind=1)), ("EHB20803E", b"BAR"), ("EDC10407E", motion(end=10.25)), ("EHE21707E", motion(end=0.0)),
                        ("EWI10401E", motion(back=12.0)), ("EES99701E", motion(fps=60.0))):
            self.put(name, b)
        _m, t = self.join()
        self.assertEqual(list(t["motions"]), ["EWI11104E"])
        self.assertEqual(sum("another motion than KH2's" in s for s in self.said), 7)

    def test_none_is_an_error(self):
        with self.assertRaisesRegex(SystemExit, "no motion"):
            self.join()


class Step(unittest.TestCase):
    src = read("builder", "sorabuild", "steps", "bakes.py")

    def test_step(self):
        step = self.src[self.src.index("def _gestures(ctx):"):self.src.index("def _allies(")]
        for x in ("join.py", "_constraints(", "gestures/pose.bin", "gestures/motions.json"):
            self.assertIn(x, step)
        self.assertIn('Step("gestures", _gestures, outputs=gesture.OUTPUTS', self.src)

    def test_the_build(self):
        """the files first, then the step; a failure = one WARNING, the rest stands; the player's Setup and the Deck's alike"""
        for src, a, b in ((read("tools", "Build-KH2.ps1"), "builder\\gesture\\pickgestures.py", "$cfgPath, 'gestures')"),
                          (read("tools", "deck", "player", "build.py"), '"gesture", "pickgestures.py"', 'self.sb("gestures"')):
            self.assertLess(src.index(a), src.index(b))
            self.assertRegex(src, r"(WARNING |warn\(\")gestures: ")


if __name__ == "__main__":
    unittest.main()
