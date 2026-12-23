"""builder/gmod/soralevel.py: the "Sora level" table (plan 2 Task 7, spec decision 14) from a bake's params/lvup.json +
params/plrp.json -> the addon's lua/kh2sora/gen/soralevel.lua. The unit tests use made-up rows (no KH2 data); the real
check runs only with GMODSORA_BAKE set (opt-in) and compares against the bake's own JSON, it never names a KH2 number.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_soralevel.py
"""
import json
import os
import re
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from gmod import soralevel  # noqa: E402

LVUP_COLS = ["Exp", "Strength", "Magic", "Defense", "Ap", "SwordAbility", "ShieldAbility", "StaffAbility"]
PLRP_COLS = ["Id", "Character", "Hp", "Mp", "Ap", "Strength", "Magic", "Defense", "ArmorSlotMax", "AccessorySlotMax",
             "ItemSlotMax", "Items"]


def fake_lvup():
    rows = [[10 * l, 100 + l, 200 + l, 300 + l, 0, 0, 0, 0] for l in range(1, 100)]
    other = [[0, 1, 1, 1, 0, 0, 0, 0] for _ in range(99)]
    return {"_meta": {}, "cols": LVUP_COLS, "chars": {"1": rows, "2": other}}


def fake_plrp():
    return {"_meta": {}, "cols": PLRP_COLS, "rows": [
        [0, 2, 55, 100, 0, 0, 0, 0, 1, 1, 3, []],
        [0, 1, 77, 100, 2, 0, 0, 0, 1, 1, 3, []],   # Sora: Character 1, Id 0
        [1, 1, 99, 100, 2, 0, 0, 0, 1, 1, 3, []],
    ]}


BONS_COLS = ["RewardId", "CharacterId", "HpIncrease", "MpIncrease", "DriveGaugeUpgrade", "ItemSlotUpgrade",
             "AccessorySlotUpgrade", "ArmorSlotUpgrade", "BonusItem1", "BonusItem2"]


def fake_bons():
    """made-up rows: RewardId 3 (a first-visit BB fight in PLACES) +4, 4 (BB second visit) +6 in two rows, 69 (EH) +8,
    999 (not in PLACES) +50, another character's HP and a Sora row with no HP"""
    return {"_meta": {}, "cols": BONS_COLS, "rows": [
        [3, 1, 4, 0, 0, 0, 0, 0, 0, 0], [3, 2, 9, 0, 0, 0, 0, 0, 0, 0],
        [4, 1, 2, 0, 0, 0, 0, 0, 0, 0], [4, 1, 4, 0, 0, 0, 0, 0, 0, 0],
        [69, 1, 8, 0, 0, 0, 0, 0, 0, 0], [999, 1, 50, 0, 0, 0, 0, 0, 0, 0], [56, 1, 0, 3, 0, 0, 0, 0, 0, 0],
    ]}


def fake_btlv():
    """made-up levels: BB first 10, second +20 (= 30); EH first 40; TT 0 (raised to 1)"""
    first = [0] * 19
    second = [0] * 19
    first[soralevel.WORLDS.index("BB")], second[soralevel.WORLDS.index("BB")] = 10, 20
    first[soralevel.WORLDS.index("EH")] = 40
    return {"_meta": {}, "cols": ["Id", "ProgressFlag", "Levels"],
            "rows": [[0, 1, first], [1, 2, [1] * 19], [4, 3, second]]}


def read_lua(out):
    with open(os.path.join(out, "lua", "kh2sora", "gen", "soralevel.lua"), encoding="ascii") as f:
        return f.read()


def lv_rows(text):
    """{level: (str, def)} from the written Lua"""
    m = re.search(r"lv=\{(.*)\}", text, re.S)
    rows = re.findall(r"\{def=(\d+),mag=(\d+),str=(\d+)\}", m.group(1))
    return {i + 1: (int(s), int(d)) for i, (d, _, s) in enumerate(rows)}


class SoraLevelUnit(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.bake, self.out = (os.path.join(self.tmp.name, n) for n in ("bake", "addon"))
        os.makedirs(os.path.join(self.bake, "params"))

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, lvup=None, plrp=None):
        for name, j in (("lvup", lvup), ("plrp", plrp)):
            if j is not None:
                with open(os.path.join(self.bake, "params", name + ".json"), "w", encoding="utf-8") as f:
                    json.dump(j, f)

    def test_writes_sora_rows_and_hp(self):
        self.write(fake_lvup(), fake_plrp())
        lines = []
        self.assertEqual(soralevel.build(self.bake, self.out, log=lines.append), "ok")
        t = read_lua(self.out)
        self.assertIn("hp=77,", t)
        rows = lv_rows(t)
        self.assertEqual(len(rows), 99)
        self.assertEqual(rows[1], (101, 301))
        self.assertEqual(rows[50], (150, 350))
        self.assertEqual(rows[99], (199, 399))
        self.assertTrue(any("SORALEVEL" in ln and "levels=99" in ln for ln in lines), lines)

    def test_hp_per_level_from_the_bonus_levels(self):
        # boss fix wave A1 (user 2026-12-21 "Bonus HP up to that point"): plrp HP + every Sora bons HP whose fight's
        # battle level is under his level; a RewardId outside PLACES is named, not counted
        self.write(fake_lvup(), fake_plrp())
        for name, j in (("bons", fake_bons()), ("btlv", fake_btlv())):
            with open(os.path.join(self.bake, "params", name + ".json"), "w", encoding="utf-8") as f:
                json.dump(j, f)
        lines = []
        self.assertEqual(soralevel.build(self.bake, self.out, log=lines.append), "ok")
        t = read_lua(self.out)
        hpl = [int(x) for x in re.search(r"hpl=\{([\d,]*)\}", t).group(1).split(",")]
        self.assertEqual(len(hpl), 99)
        self.assertEqual(hpl[0], 77, "level 1: plrp's")
        self.assertEqual(hpl[10 - 1], 77, "level 10: the BB first-visit fight (10) not yet beaten")
        self.assertEqual(hpl[11 - 1], 81, "level 11: + its 4")
        self.assertEqual(hpl[31 - 1], 87, "level 31: + the second visit's 2 + 4 (level 30)")
        self.assertEqual(hpl[40 - 1], 87, "level 40: EH's own (40) not yet")
        self.assertEqual(hpl[99 - 1], 95, "99: + EH's 8; 999's 50 never")
        self.assertTrue(any("unplaced=999(+50)" in ln and "bonus=3" in ln for ln in lines), lines)

    def test_no_bons_keeps_plrp_hp_at_every_level(self):
        self.write(fake_lvup(), fake_plrp())
        lines = []
        self.assertEqual(soralevel.build(self.bake, self.out, log=lines.append), "ok")
        hpl = re.search(r"hpl=\{([\d,]*)\}", read_lua(self.out)).group(1).split(",")
        self.assertEqual(set(hpl), {"77"})
        self.assertEqual(len(hpl), 99)
        self.assertTrue(any("no params/bons.json" in ln for ln in lines), lines)

    def test_a_btlv_without_the_rows_raises(self):
        self.write(fake_lvup(), fake_plrp())
        bad = fake_btlv()
        bad["rows"] = bad["rows"][:2]
        for name, j in (("bons", fake_bons()), ("btlv", bad)):
            with open(os.path.join(self.bake, "params", name + ".json"), "w", encoding="utf-8") as f:
                json.dump(j, f)
        with self.assertRaises(ValueError):
            soralevel.build(self.bake, self.out, log=lambda _: None)

    def test_places_name_known_worlds(self):
        for rid, (msn, visit) in soralevel.PLACES.items():
            self.assertIn(msn[:2], soralevel.WORLDS, msn)
            self.assertIn(visit, (1, 2), msn)

    def test_no_params_removes_an_old_table(self):
        self.write(fake_lvup(), fake_plrp())
        soralevel.build(self.bake, self.out, log=lambda _: None)
        os.remove(os.path.join(self.bake, "params", "plrp.json"))
        lines = []
        self.assertEqual(soralevel.build(self.bake, self.out, log=lines.append), "no params")
        self.assertFalse(os.path.exists(os.path.join(self.out, "lua", "kh2sora", "gen", "soralevel.lua")))
        self.assertEqual(len(lines), 1)

    def test_a_broken_table_raises(self):
        bad = fake_lvup()
        bad["chars"]["1"] = bad["chars"]["1"][:10]
        self.write(bad, fake_plrp())
        with self.assertRaises(ValueError):
            soralevel.build(self.bake, self.out, log=lambda _: None)
        bad = fake_plrp()
        bad["rows"] = [r for r in bad["rows"] if r[1] != 1]
        self.write(fake_lvup(), bad)
        with self.assertRaises(ValueError):
            soralevel.build(self.bake, self.out, log=lambda _: None)


BAKE = os.environ.get("GMODSORA_BAKE")


@unittest.skipUnless(BAKE and os.path.isfile(os.path.join(BAKE or "", "params", "lvup.json")),
                     "opt-in: set GMODSORA_BAKE to a build with params/lvup.json")
class SoraLevelBake(unittest.TestCase):
    def test_soralevel_reads_lv_1_and_99_rows(self):
        with open(os.path.join(BAKE, "params", "lvup.json"), encoding="utf-8") as f:
            lvup = json.load(f)
        with tempfile.TemporaryDirectory() as out:
            self.assertEqual(soralevel.build(BAKE, out, log=lambda _: None), "ok")
            rows = lv_rows(read_lua(out))
        cols = lvup["cols"]
        sora = lvup["chars"]["1"]
        for level in (1, 99):
            r = sora[level - 1]
            self.assertEqual(rows[level], (r[cols.index("Strength")], r[cols.index("Defense")]), level)
        self.assertEqual(len(rows), 99)
        self.assertGreaterEqual(rows[99][0], rows[1][0])

    @unittest.skipUnless(BAKE and os.path.isfile(os.path.join(BAKE or "", "params", "bons.json")), "a bake with bons.json")
    def test_soralevel_hp_never_drops(self):
        with tempfile.TemporaryDirectory() as out:
            soralevel.build(BAKE, out, log=lambda _: None)
            hpl = [int(x) for x in re.search(r"hpl=\{([\d,]*)\}", read_lua(out)).group(1).split(",")]
        self.assertEqual(len(hpl), 99)
        self.assertEqual(hpl, sorted(hpl))


if __name__ == "__main__":
    unittest.main()
