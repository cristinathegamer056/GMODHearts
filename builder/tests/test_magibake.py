"""builder/magibake.py (magic task 2): the magi records and the cast motions' triggers -> params/magi.json, on a made-up BAR /
mset and, with GMODSORA_BAKE=<a Build-KH2 output>, pins of the user's own data (magi, magc, atkp, the cast frames).

Run: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_magibake.py
A pin that fails = KH2's data wins: stop and tell, do not change the number.
"""
import json
import os
import struct
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.path.insert(0, BUILDER)
import magibake  # noqa: E402
from kh2params import jsonout  # noqa: E402

BAKE = os.environ.get("GMODSORA_BAKE")
MAGI = os.path.join(BAKE, "params", "magi.json") if BAKE else ""


def bar(items):
    """a BAR of [(type, name, bytes)]"""
    head, body, at = b"", b"", 16 + 16 * len(items)
    for t, n, p in items:
        head += struct.pack("<HH4sII", t, 0, n.encode().ljust(4, b"\0"), at + len(body), len(p))
        body += p
    return b"BAR\x01" + struct.pack("<I", len(items)) + b"\0" * 8 + head + body


def magi_table(recs):
    """36 offsets, records at the indexes of recs {index: [31 floats]}"""
    offs, body, base = [0] * 36, b"", 4 + 36 * 4
    for i in sorted(recs):
        offs[i] = base + len(body)
        body += struct.pack("<31f", *recs[i])
    return struct.pack("<37I", 36, *offs) + body


def motion(total, loop):
    m = bytearray(0xa0 + 0x90)
    struct.pack_into("<hhi", m, 0xa0, 1, 1, total)
    struct.pack_into("<4f", m, 0xa0 + 0x80, 0.0, total / 2.0, 30.0, loop / 2.0)
    return bytes(m)


def trig(ranges, frames):
    r = b"".join(struct.pack("<hhBB%dh" % len(p), s, e, t, len(p), *p) for t, s, e, p in ranges)
    f = b"".join(struct.pack("<hBB%dh" % len(p), at, t, len(p), *p) for t, at, p in frames)
    return struct.pack("<BBH", len(ranges), len(frames), 4 + len(r)) + r + f


class Synthetic(unittest.TestCase):
    def test_records(self):
        a = [0.1 * i for i in range(31)]
        b = [float(i) for i in range(31)]
        data = bar([(2, "cmd", b"\0" * 8), (1, "pref", bar([(2, "plyr", b"\0" * 4), (2, "magi", magi_table({0: a, 3: b, 35: b}))]))])
        g = magibake.magi(data)
        self.assertEqual(sorted(g), ["0", "10", "20", "30"])
        self.assertEqual([len(g[k]) for k in sorted(g)], [6, 6, 6, 6])
        self.assertEqual(g["0"][1], [], "an empty slot")
        self.assertEqual(g["0"][3], b)
        self.assertEqual(g["30"][5], b)
        back = json.loads(jsonout.dumps({"groups": g}))["groups"]["0"][0]
        self.assertEqual(struct.pack("<31f", *back), struct.pack("<31f", *a), "shortest repr reads back as the same f32")
        self.assertEqual(back[1], 0.1)

    def test_bad_input(self):
        with self.assertRaises(magibake.MagiError):
            magibake.magi(bar([(2, "cmd", b"\0" * 8)]))
        with self.assertRaises(magibake.MagiError):
            magibake.magi(bar([(1, "pref", bar([(2, "magi", magi_table({0: [0.0] * 31})[:-4])]))]))

    def test_motions(self):
        items = [(0, "DUMM", b"")] * 224
        items = items + [(17, "A362", bar([(9, "A362", motion(80, 0)),
                                            (16, "A362", trig([(35, 60, -1, [56])], [(17, 22, [56]), (17, 0, [71]), (16, 80, [8])]))]))]
        m = magibake.motions(bar(items), (56, 57))
        self.assertEqual(list(m), ["56"], "a motion the mset does not have is left out")
        self.assertEqual(m["56"], {"name": "A362", "len": 80, "cast": 22,
                                   "ranges": [[35, 60, -1, 56]], "frames": [[17, 22, 56], [17, 0, 71], [16, 80, 8]]})

    def test_casts(self):
        """Final's E361 sends Blizzard five times (formmagic)"""
        items = [(0, "DUMM", b"")] * 240
        items = items + [(17, "E361", bar([(9, "E361", motion(104, 0)), (16, "E361", trig([], [(17, 27, [60]), (17, 17, [60]), (17, 67, [60])]))]))]
        m = magibake.motions(bar(items), (60,))["60"]
        self.assertEqual((m["cast"], m["casts"]), (27, [17, 27, 67]))

    def test_cli(self):
        with tempfile.TemporaryDirectory() as d:
            o = os.path.join(d, "kh2", "kh2_first", "original")
            os.makedirs(os.path.join(o, "obj"))
            with open(os.path.join(o, "03system.bin"), "wb") as f:
                f.write(bar([(1, "pref", bar([(2, "magi", magi_table({0: [1.5] * 31}))]))]))
            with open(os.path.join(o, "obj", "P_EX100.mset"), "wb") as f:
                f.write(bar([(0, "DUMM", b"")]))
            self.assertEqual(magibake.main(["--kh2", os.path.join(d, "kh2"), "--out", os.path.join(d, "out")]), 0)
            with open(os.path.join(d, "out", "params", "magi.json"), encoding="utf-8") as f:
                j = json.load(f)
            self.assertEqual(j["groups"]["0"][0], [1.5] * 31)
            self.assertIn("03system", j["_meta"]["src"])
            self.assertEqual(j["forms"], {}, "no form mset in this extract")
            with open(os.path.join(o, "obj", "P_EX100_TRIF.mset"), "wb") as f:
                f.write(bar([(0, "DUMM", b"")] * 224 + [(17, "D371", bar([(9, "D371", motion(76, 0)), (16, "D371", trig([], [(17, 14, [56])]))]))]))
            self.assertEqual(magibake.main(["--kh2", os.path.join(d, "kh2"), "--out", os.path.join(d, "out")]), 0)
            with open(os.path.join(d, "out", "params", "magi.json"), encoding="utf-8") as f:
                self.assertEqual(json.load(f)["forms"]["4"]["56"]["cast"], 14)
            self.assertEqual(magibake.main(["--kh2", os.path.join(d, "none"), "--out", os.path.join(d, "out2")]), 2)
            self.assertFalse(os.path.exists(os.path.join(d, "out2")))


def load(name):
    with open(os.path.join(BAKE, "params", name + ".json"), encoding="utf-8") as f:
        return json.load(f)


def rows(name):
    """a kh2params table -> [{column: value}]"""
    j = load(name)
    return [dict(zip(j["cols"], r)) for r in j["rows"]] if "cols" in j else j["rows"]


@unittest.skipUnless(BAKE and os.path.isfile(MAGI), "GMODSORA_BAKE has no params/magi.json (made before magic task 2): Build-KH2")
class MagiBake(unittest.TestCase):
    """03system pref/magi, group 0 (no form): index = level x 2 - 2, + 1 for the finisher"""
    @classmethod
    def setUpClass(cls):
        cls.j = load("magi")
        cls.g = cls.j["groups"]["0"]

    def col(self, off, idx=(0, 2, 4)):
        return [round(self.g[i][off // 4], 4) for i in idx]

    def test_fire(self):
        self.assertEqual(self.col(0), [200, 220, 240])
        self.assertEqual(self.col(4), [80, 130, 180])
        self.assertEqual(self.col(8), [44, 44, 44])

    def test_blizzard(self):
        self.assertEqual(self.col(12), [0, 0, 0])
        self.assertEqual(self.col(12, (1, 3, 5)), [0, 0, 0])
        self.assertEqual(self.col(16), [30, 28, 26])
        self.assertEqual(self.col(20), [40, 70, 100])
        self.assertEqual(self.col(24), [80, 100, 120])
        self.assertEqual(self.col(28), [50, 50, 50])
        self.assertEqual(self.col(28, (1, 3, 5)), [100, 125, 150])

    def test_thunder(self):
        self.assertEqual(self.col(32), [150, 150, 180])
        self.assertEqual(self.col(36), [170, 240, 340])
        for off, v in ((40, 340), (44, 30), (48, 6), (52, 10)):
            self.assertEqual(self.col(off), [v] * 3, off)

    def test_cure(self):
        self.assertEqual(self.col(56), [280, 600, 1200])

    def test_cast_frames(self):
        want = {56: 22, 57: 28, 58: 28, 59: 16, 60: 40, 61: 36, 62: 18, 63: 34, 64: 30, 65: 18, 67: 30}
        self.assertEqual({int(k): v["cast"] for k, v in self.j["motions"].items() if int(k) in want}, want)


@unittest.skipUnless(BAKE, "set GMODSORA_BAKE")
class MagcPin(unittest.TestCase):
    def test_magc(self):
        r = {(x["Id"], x["Level"]): x for x in rows("magc") if x["World"] == 0}
        got = {}
        for x in r.values():
            got.setdefault(x["GroundMotion"], (x["FinishMotion"], x["AirMotion"], x["Voice"], x["VoiceFinisher"], x["VoiceSelf"]))
        none = (65535, -1)
        self.assertEqual(got[56][:4], (57, 58, 7, 11))
        self.assertEqual(got[59][:4], (60, 61, 7, 12))
        self.assertEqual(got[62][:4], (63, 64, 7, 13))
        self.assertIn(got[65][0], none)
        self.assertEqual((got[65][1], got[65][2], got[65][4]), (67, 22, 23))
        for x in r.values():
            if x["GroundMotion"] in (56, 59, 62):
                self.assertEqual((x["GroundBlend"], x["FinishBlend"], x["AirBlend"]), (8, 8, 8))


@unittest.skipUnless(BAKE, "set GMODSORA_BAKE")
class AtkpPin(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.r = {}
        for x in rows("atkp"):
            cls.r.setdefault((x["Id"], x["SubId"]), []).append(x)

    def p(self, i, s, c="Power"):
        return self.r[(i, s)][0][c]

    def test_fire(self):
        self.assertEqual((self.p(502, 0), self.p(502, 0, "Interval")), (50, 18))
        self.assertEqual((self.p(502, 2), self.p(502, 2, "EnemyReaction")), (150, 3))
        self.assertEqual((self.p(502, 258), self.p(502, 258, "EnemyReaction")), (275, 6))
        self.assertEqual(sorted((x["Switch"], x["Interval"]) for x in self.r[(502, 1024)]), [(1, 8), (2, 10)])

    def test_others(self):
        self.assertEqual([self.p(248, s) for s in (0, 512, 1024)], [250, 300, 375])
        self.assertEqual([self.p(248, s) for s in (256, 768, 1280)], [375, 450, 550])
        self.assertEqual([self.p(i, 0) for i in (249, 250, 251)], [250] * 3)
        self.assertEqual([self.p(708, s) for s in (0, 512, 1024)], [400, 500, 600])

    def test_magic_stat(self):
        for (i, _s), xs in self.r.items():
            if i in (248, 249, 250, 251, 502, 708):
                self.assertEqual({x["CriticalAdjust"] for x in xs}, {1}, i)


if __name__ == "__main__":
    unittest.main()
