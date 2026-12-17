"""gen/keyblades.lua + gen/kbtrail.lua (keyblades task 3). Made-up item table and effect bytes; the real rows only with GMODSORA_BAKE."""
import os
import re
import struct
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from gmod import forms, kbtrail, keyblades  # noqa: E402

REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
BAKE = os.environ.get("GMODSORA_BAKE")
KH2 = BAKE and BAKE + ".work/kh2"
SETS = [s for s, _, _ in forms.KEYBLADES]


def item_json():   # made-up numbers in the shape of params/item.json; columns in another order on purpose
    return {"item_cols": ["Type", "Id", "StatEntry"],
            "items": [[0, 1, 0], [2, 0x29, 7], [2, 0x1e0, 8], [2, 0x2a, 99]],   # 0x2a: its stat row is missing
            "stat_cols": ["Id", "Magic", "Attack", "Ability"],
            "stats": [[0, 0, 0, 0], [7, 11, 12, 13], [8, 21, 22, 23]]}


def el10_pax(k0, k1, samples, els=(1, 10)):
    """made-up effect file: PAX with elements `els`, element 10 carrying k0 / k1, and a command table as fxdata.kiseki_pax reads it"""
    head = bytearray(b"PAX_" + bytes(4) + struct.pack("<II", len(els), 0x10 + 0x50 * len(els)))
    for e in els:
        row = bytearray(0x50)
        struct.pack_into("<H", row, 2, e)
        struct.pack_into("<2f", row, 0x44, k0, k1)
        head += row
    cmds = [(0xC8, 0x14, bytes(0xE) + bytes([samples]) + bytes(5))]
    for cid in (0x1F, 0x27, 0x2B):
        cmds.append((cid, 4, struct.pack("<II", 0, 0xFFFFF000)))
    at, ents, body = 64, b"", b""
    for cid, sz, pay in cmds:
        ents += struct.pack("<IHHII", cid, sz, 0, at, at + len(pay))
        body += pay
        at += len(pay)
    return bytes(head) + struct.pack("<I", 50) + struct.pack("<IHH", 1, 0, len(cmds)) + ents + body


def mdlx(length):
    """made-up model file: a BAR with one type 4 entry, 3 joints, joint 2 of the given length"""
    m = bytearray(0x90 + 0x20 + 3 * 0x40)
    struct.pack_into("<H", m, 0xA0, 3)
    struct.pack_into("<I", m, 0xA4, 0x20)
    struct.pack_into("<f", m, 0x90 + 0x20 + 2 * 0x40 + 0x1C, length)
    return b"BAR\x01" + struct.pack("<I", 1) + bytes(8) + struct.pack("<HH4sII", 4, 0, b"w_ex", 0x20, len(m)) + bytes(m)


class Rows(unittest.TestCase):
    def test_rows_order_and_fields(self):
        rows = keyblades.rows(item_json(), ["30", "00", "zz"], {"00": 500, "30": 507}, log=lambda m: None)
        self.assertEqual(rows, [   # KEYBLADES order
            {"set": "00", "item": 0x29, "name": "Kingdom Key", "str": 12, "mag": 11, "abil_item": 13, "bank": 500},
            {"set": "30", "item": 0x1e0, "name": "Star Seeker", "str": 22, "mag": 21, "abil_item": 23, "bank": 507}])

    def test_rows_missing_item(self):
        said = []
        rows = keyblades.rows(item_json(), SETS, {"00": 500}, log=said.append)
        self.assertEqual([r["set"] for r in rows], ["00", "30"])
        self.assertEqual(rows[1]["bank"], 500)   # no bank known: the Kingdom Key's sounds
        self.assertEqual(len([m for m in said if "no usable item / stat row" in m]), 1)

    def test_damaged_files_left_out(self):
        """review I1: one damaged file costs one Keyblade, with a WARNING, never the convert"""
        from gmod import kbreach
        with tempfile.TemporaryDirectory() as d:
            obj = os.path.join(d, "kh2_first", "original", "obj")
            os.makedirs(obj)
            for n, b in (("W_EX010.mdlx", b""), ("W_EX010.a.us", b""), ("W_EX010_30.mdlx", b"BAR\x01\xff\xff\0\0"),
                         ("W_EX010_30.a.us", b"BAR\x01\x05\0\0\0")):
                with open(os.path.join(obj, n), "wb") as f:
                    f.write(b)
            said = []
            self.assertEqual(kbreach.build(d, ["00", "30", "m0"], said.append), {})
            self.assertEqual(len([m for m in said if m.startswith("WARNING")]), 3)
            with self.assertRaises(SystemExit):
                kbreach.build(d, ["m0"])
            said.clear()
            self.assertEqual(kbtrail.build(d, ["00", "30", "m0"], said.append), {})
            self.assertEqual(len([m for m in said if m.startswith("WARNING")]), 3)
            said.clear()
            self.assertEqual(keyblades.set_banks(d, ["00", "30", "m0"], said.append), {"00": 500, "30": 500, "m0": 500})
            self.assertEqual(len(said), 2)
            os.makedirs(os.path.join(d, "params"))
            with open(os.path.join(d, "params", "item.json"), "w") as f:
                f.write("{")
            self.assertIsNone(keyblades.load(d, os.path.join(d, "none"), ["00"], said.append))

    def test_write_lua(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "k.lua")
            keyblades.write_lua(keyblades.rows(item_json(), ["00"], {}, log=lambda m: None), p)
            t = open(p, encoding="ascii").read()
            self.assertTrue(t.startswith("--") and "never commit" in t)
            self.assertIn("return {", t)
            self.assertIn('["str"]=12', t)
            kbtrail.write_lua({"00": {"inner": 1.25, "outer": -3.04, "samples": 8}}, p)
            self.assertIn('["00"]={inner=1.2,outer=-3,samples=8}', open(p, encoding="ascii").read().replace(" ", ""))


class Trail(unittest.TestCase):
    def test_kbtrail_fixture(self):
        r = kbtrail.read(el10_pax(-0.5, -4.0, 7), 20.0)
        self.assertEqual(r, {"inner": 10.0, "outer": 80.0, "samples": 7})
        r = kbtrail.read(el10_pax(0.25, -4.0, 6), 20.0)
        self.assertEqual(r["inner"], -5.0)   # behind the grip: kept as it is
        self.assertIsNone(kbtrail.read(el10_pax(-1, -4, 6, els=(1, 2)), 20.0))   # no element 10
        self.assertIsNone(kbtrail.read(b"none", 20.0))

    def test_bone2_len(self):
        self.assertAlmostEqual(kbtrail.bone2_len(mdlx(12.5)), 12.5)

    def test_build_leaves_out_missing(self):
        with tempfile.TemporaryDirectory() as d:
            o = os.path.join(d, "kh2_first", "original", "obj")
            os.makedirs(o)
            for n, b in (("W_EX010.mdlx", mdlx(20.0)), ("W_EX010.a.us", el10_pax(-0.5, -4.0, 8)), ("W_EX010_30.mdlx", mdlx(20.0))):
                with open(os.path.join(o, n), "wb") as f:
                    f.write(b)
            said = []
            t = kbtrail.build(d, ["00", "30"], log=said.append)
            self.assertEqual(list(t), ["00"])
            self.assertEqual(len(said), 1)


@unittest.skipUnless(BAKE and os.path.isdir(KH2), "GMODSORA_BAKE with its .work/kh2 extract")
class Real(unittest.TestCase):
    def test_kbtrail_real(self):   # research R5 (DATA)
        t = kbtrail.build(KH2, SETS)
        self.assertEqual(len(t), 24)
        for st, i, o, n in (("00", 13.7, 78.1, 8), ("30", 19.0, 102.6, 8), ("m0", 27.4, 133.2, 6), ("e0", -5.9, 99.6, 6)):
            self.assertAlmostEqual(t[st]["inner"], i, delta=0.1)
            self.assertAlmostEqual(t[st]["outer"], o, delta=0.1)
            self.assertEqual(t[st]["samples"], n)

    def test_rows_real(self):   # research R1 / R6 (DATA)
        rows = keyblades.load(BAKE, KH2, SETS)
        self.assertEqual([r["set"] for r in rows], SETS)
        by = {r["set"]: (r["str"], r["mag"], r["abil_item"], r["bank"]) for r in rows}
        self.assertEqual(by["00"], (3, 1, 542, 500))
        self.assertEqual(by["m0"][:3], (7, 1, 394))
        self.assertEqual(by["g0"][:3], (0, 4, 540))
        self.assertEqual(by["r0"], (5, 7, 404, 527))
        self.assertEqual([by[s][3] for s in ("10", "20", "30", "40")], [501, 502, 507, 508])
        self.assertEqual(len({r["bank"] for r in rows}), 24)
        # the addon's one source for Attack (core/forms.lua KEYBLADES str) says the same for all 24
        with open(os.path.join(REPO, "addon", "kh2sora", "lua", "kh2sora", "core", "forms.lua"), encoding="utf-8") as f:
            lua = dict(re.findall(r'{ set = "(\w+)", item = \w+, name = "[^"]+", str = (\d+) }', f.read()))
        self.assertEqual({k: int(v) for k, v in lua.items()}, {r["set"]: r["str"] for r in rows})


if __name__ == "__main__":
    unittest.main()
