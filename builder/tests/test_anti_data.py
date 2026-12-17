"""Anti Form's numbers pinned against KH2's own tables (anti plan task 1, the part that needs no new bake).

Reads, when they are there (else the class skips; nothing is written):
  GMODSORA_BAKE (default: devpaths.BAKE) params/{fmlv,sstm,prty,plrp,cmd,atkp}.json
  <bake>.work/kh2 (00battle.bin ptya pointer 6) and <bake>.work/sounds_recipe.json (actor 15: the mset's hit windows)
The Lua side (core/params.lua, core/forms.lua DEFS[6]) carries the same numbers: tests/test_anti.lua, tests/test_forms.lua.
A difference = KH2 data read wrong: stop and report.
Run: <kit python> -I -m unittest discover -s builder/tests -p test_anti_data.py
"""
import json
import os
import struct
import sys
import unittest

sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
import devpaths  # noqa: E402
from kh2params import bar  # noqa: E402
from kh2params.__main__ import InputError, game_file  # noqa: E402

BAKE = devpaths.BAKE
PARAMS = os.path.join(BAKE, "params")
RECIPE = os.path.join(BAKE + ".work", "sounds_recipe.json")
ANTI = 6


def load(name):
    with open(os.path.join(PARAMS, name + ".json"), encoding="utf-8") as f:
        return json.load(f)


def battle_bin():
    try:
        return game_file(os.path.join(BAKE + ".work", "kh2"), "00battle.bin")
    except InputError:
        return None


@unittest.skipUnless(os.path.isfile(os.path.join(PARAMS, "fmlv.json")), "no KH2 build params (tools/Build-KH2.ps1)")
class AntiParams(unittest.TestCase):
    def rows(self, table):
        t = load(table)
        return [dict(zip(t["cols"], r)) for r in t["rows"]]

    def test_roll_chances(self):
        """fmlv form 6 is the chance table: Exp = Anti points needed, Growth = percent, highest first"""
        self.assertEqual([(r["Exp"], r["Growth"]) for r in self.rows("fmlv") if r["Form"] == ANTI], [(10, 25), (5, 10), (0, 0)])

    def test_sstm(self):
        s = load("sstm")["sstm"]
        want = {"AntiFormDriveCount": 5, "AntiFormSubCount": 6, "AntiFormDamageRate": 1.5, "FinalFormSubCount": 10,
                "ChangeTimeSubRate": 15, "ChangeTimeEnemy": 0.2, "ChangeTimeAddRate": 12, "DriveTime": 600, "DriveTimeRelax": 0.5}
        for k, v in want.items():
            self.assertAlmostEqual(s[k], v, places=5, msg=k)

    def test_costs(self):
        """cmd Execute 4 = Drive into form Argument; Anti has its own row (Id 13), 9 bars"""
        by = {r["Id"]: (r["Argument"], r["Cost"]) for r in self.rows("cmd") if r["Execute"] == 4}
        self.assertEqual((by[13], by[6], by[11]), ((ANTI, 9), (1, 3), (4, 4)))

    def test_prty(self):
        t = load("prty")
        row = dict(zip(t["cols"], t["rows"][dict(t["moveset"])[ANTI]]))
        self.assertEqual((row["WalkSpeed"], row["RunSpeed"], row["JumpHeight"]), (2, 16, 185))
        self.assertAlmostEqual(row["TurnSpeed"], 0.2617994, places=6)

    def test_plrp(self):
        """no Combo Plus (162) / Air Combo Plus (163): limits 3 / 3 / 1; bit 15 = equipped"""
        items = [[i & 0x7FFF for i in r["Items"] if i] for r in self.rows("plrp") if r["Character"] == 0x86 and r["Id"] == 0]
        self.assertEqual(items, [[248, 249, 404]])

    def test_atkp(self):
        by = {}
        for r in self.rows("atkp"):
            by.setdefault(r["Id"], []).append(r)
        pin = {456: (50, 2), 478: (200, 8), 538: (300, 12), 554: (300, 12), 556: (200, 8)}
        for i, want in pin.items():
            self.assertEqual([(r["Power"], r["DriveDrain"]) for r in by[i]], [want], i)
        self.assertEqual([r["Interval"] for r in by[476]], [8, 8])
        self.assertEqual([r["EffectOnHit"] for r in by[476]], [3, 4])   # two rows, two sparks (guesses2-ghidra 9)
        self.assertEqual((by[553][0]["SubId"], by[553][0]["Interval"]), (0, 16))


@unittest.skipUnless(battle_bin(), "no unpacked 00battle.bin (<bake>.work)")
class AntiPtya(unittest.TestCase):
    def test_rows(self):
        """ptya pointer 6 in table order: (Id, Type, Sub, Flag, motion, Ability); slot = motion x 4"""
        with open(battle_bin(), "rb") as f:
            t = bar.entry(f.read(), "ptya")
        off = struct.unpack_from("<i", t, 8 + 4 * ANTI)[0]
        n = struct.unpack_from("<i", t, off)[0]
        rec = struct.Struct("<bbbbIHH13fhh")
        rows = [rec.unpack_from(t, off + 4 + rec.size * i) for i in range(n)]
        self.assertEqual([(r[0], r[1], r[2], r[4], r[5], r[20]) for r in rows], [
            (0, 1, -1, 10, 182, 0), (1, 0, -1, 0, 181, 0), (2, 2, -1, 4, 154, 0), (3, 3, 2, 4, 155, 0), (6, 1, 5, 0, 153, 0),
            (4, 2, 5, 0, 152, 0), (5, 3, 6, 0, 151, 0), (7, 2, -1, 5, 184, 0), (8, 3, 7, 5, 183, 0), (10, 1, 9, 9, 182, 0),
            (9, 3, 10, 1, 181, 0), (11, 0, -1, 0, 173, 0), (12, 0, -1, 0, 161, 0)])


@unittest.skipUnless(os.path.isfile(RECIPE), "no sounds_recipe.json (<bake>.work)")
class AntiMset(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(RECIPE, encoding="utf-8") as f:
            cls.actor = json.load(f)["actors"]["15"]

    def test_frames(self):
        self.assertEqual(self.actor["name"], "anti")
        got = {int(k): v["frames"] for k, v in self.actor["slots"].items() if v["frames"]}   # 0 = the miner did not read it
        self.assertEqual(got, {0: 354, 4: 72, 8: 32, 12: 28, 20: 14, 24: 354, 28: 190, 556: 72, 604: 122, 608: 152, 612: 122,
                               616: 58, 620: 92, 692: 108, 724: 90, 728: 144, 732: 164})

    def test_hit_windows(self):
        """body windows (first GFR, last GFR, atkp); -1 = to the motion's end. No window on F311 (692): a dash, no hit"""
        got = {int(k): [tuple(w[:3]) for w in v["body_hits"]] for k, v in self.actor["slots"].items() if "body_hits" in v}
        self.assertEqual(got, {
            604: [(15, 26, 456), (29, 40, 475), (48, 80, 476), (90, 98, 530)],
            608: [(6, 13, 457), (12, 42, 531), (17, 37, 531), (64, 69, 459), (85, 96, 532), (115, 125, 533)],
            612: [(18, 27, 458), (40, 49, 534), (63, 73, 460)],
            616: [(12, 40, 477), (40, 44, 478)],
            620: [(12, 66, 474), (84, -1, 538)],
            644: [(9, 19, 542), (26, 94, 543), (94, 120, 544)],
            724: [(10, 24, 549), (26, 36, 550), (36, 45, 551), (54, 66, 552)],
            728: [(8, 16, 545), (19, 30, 479), (30, 64, 480), (64, 74, 546), (83, 93, 547), (98, 110, 548)],
            732: [(6, 138, 553), (158, -1, 554)],
            736: [(34, 70, 555), (70, -1, 556)]})

    def test_no_hit(self):
        got = {int(k): v["ranges"] for k, v in self.actor["hurtbox_off"].items()}
        self.assertEqual(got, {160: [[0, 20]], 215: [[0, -1]], 616: [[12, 44]], 620: [[12, -1]], 692: [[0, 8]]})

    def test_no_voice(self):
        self.assertFalse(self.actor.get("barks"))


@unittest.skipUnless(os.path.isdir(os.path.join(BAKE + ".work", "kh2")), "no KH2 extract (<bake>.work)")
class AntiShapes(unittest.TestCase):
    """anti task 1b: bodyvol.py --raw on his own files, and the NO_HIT windows the convert adds (msetraw)"""
    @classmethod
    def setUpClass(cls):
        from gmod import bodyvol
        cls.j = bodyvol.raw_json(os.path.join(BAKE + ".work", "kh2"), "P_EX100_HTLF")

    def test_shapes(self):
        """attack rows (type 6): group -> (shape 3 sphere / 0 ellipsoid, bone, x, y, z, ph, r, h); 16384 = his feet"""
        got = {}
        for r in self.j["rows"]:
            if r["type"] == 6:
                got.setdefault(r["group"], []).append(tuple(r[k] for k in ("shape", "bone", "x", "y", "z", "ph", "r", "h")))
        self.assertEqual(len(self.j["rows"]), 34)
        self.assertEqual(got, {
            1: [(3, 67, 0, 0, 0, 0, 150, 150)], 2: [(3, 67, 0, 0, 0, 0, 400, 400)], 3: [(3, 2, 0, 0, 0, 0, 80, 80)],
            4: [(3, 85, 5, 0, 0, 0, 55, 55), (3, 110, 11, 0, 0, 0, 35, 35)], 6: [(3, 177, 5, 0, 0, 0, 55, 55), (3, 202, 11, 0, 0, 0, 35, 35)],
            7: [(3, 18, 4, 0, 0, 0, 60, 60), (3, 11, 30, 0, 0, 0, 40, 40)], 8: [(3, 47, 4, 0, 0, 0, 60, 60), (3, 40, 30, 0, 0, 0, 40, 40)],
            10: [(3, 2, 0, 0, 0, 0, 120, 120)], 11: [(0, 16384, 0, 0, -50, 90, 100, 110)],
            12: [(3, 41, 42, 0, 0, 0, 80, 80), (3, 67, 10, 0, 0, 0, 50, 50)], 13: [(0, 2, 0, 0, 0, 100, 260, 150)]})

    def test_windows(self):
        """his attack windows = the recipe's body hits plus the ones with Power 0; F301's second 531 is range 33"""
        w = self.j["wins"]
        self.assertEqual(sorted(map(int, w)), [160, 215, 604, 608, 612, 616, 620, 644, 724, 728, 732, 736])
        self.assertEqual(w["608"], [[6, 13, 457, 7], [12, 42, 531, 8], [17, 37, 531, 7], [64, 69, 459, 4], [85, 96, 532, 8], [115, 125, 533, 8]])
        self.assertEqual(w["732"], [[6, 138, 553, 11], [6, 138, 455, 3], [158, -1, 554, 13], [158, -1, 454, 3]])
        self.assertEqual(w["736"], [[34, 70, 555, 2], [70, -1, 556, 2], [34, -1, 455, 3]])
        self.assertEqual((w["160"], w["215"]), ([[0, 20, 454, 3]], [[0, -1, 124, 6]]))
        self.assertNotIn("692", w, "F311, the dash, hits nothing")
        have = {r["group"] for r in self.j["rows"] if r["type"] == 6}
        self.assertFalse({x[3] for v in w.values() for x in v} - have, "every window has a shape")

    def test_no_hit_raw(self):
        from gmod import msetraw
        m = msetraw.read(BAKE, "P_EX100_HTLF")
        self.assertEqual({s: v["nohit"] for s, v in m.items() if "nohit" in v},
                         {160: [(0, 20)], 215: [(0, 5)], 616: [(12, 44)], 620: [(12, 91)], 692: [(0, 8)]})


if __name__ == "__main__":
    unittest.main()
