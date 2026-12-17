"""gen/magic.lua (builder/gmod/magicdata.py, magic task 4): made-up tables in KH2's shape, then (GMODSORA_BAKE with a
params/magi.json) the user's own data. Run: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_magic.py
"""
import copy
import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
import devpaths  # noqa: E402
from gmod import combatdata, compile as gcompile, forms, magicdata  # noqa: E402

BAKE = os.environ.get("GMODSORA_BAKE")
HAS = bool(BAKE) and os.path.isfile(os.path.join(BAKE, "params", "magi.json"))

MAGC = ["Id", "Level", "World", "FileName", "Item", "Command", "GroundMotion", "GroundBlend", "FinishMotion", "FinishBlend", "AirMotion",
        "AirBlend", "Voice", "VoiceFinisher", "VoiceSelf"]
ATKP = ["SubId", "Id", "Type", "CriticalAdjust", "Power", "Team", "Element", "EnemyReaction", "EffectOnHit", "KnockbackStrength1",
        "KnockbackStrength2", "Flags", "ReflectHitSound", "Switch", "Interval", "DriveDrain"]


def atk(sub, i, power, switch=0, interval=0, typ=1):
    return [sub, i, typ, 1, power, 1, 1, 4, 0, 6, 0, 0, 0, switch, interval, 0]


def fake_bake(d):
    os.makedirs(os.path.join(d, "params"))

    def w(name, obj):
        with open(os.path.join(d, "params", name + ".json"), "w", encoding="utf-8") as f:
            json.dump(obj, f)
    w("magc", {"cols": MAGC, "rows": [
        [0, 1, 0, "magic/FIRE_1.mag", 21, 49, 56, 8, 57, 8, 58, 8, 7, 11, -1],
        [0, 2, 0, "magic/FIRE_2.mag", 21, 119, 56, 8, 57, 8, 58, 8, 7, 11, -1],
        [0, 3, 0, "magic/FIRE_3.mag", 21, 120, 56, 8, 57, 8, 58, 8, 7, 11, -1],
        [0, 1, 10, "magic/FIRE_1.mag", 21, 49, 99, 8, 99, 8, 99, 8, 7, 11, -1],     # another world's row: not read
        [3, 1, 0, "magic/CURE_1.mag", 24, 52, 65, 8, 65535, 0, 67, 8, 22, -1, 23]]})   # no Magnet / Reflect rows at all
    w("cmd", {"cols": ["Id", "Cost"], "rows": [[49, 12], [52, 255], [119, 12], [120, 12]]})
    w("atkp", {"cols": ATKP, "rows": [atk(0, 502, 40, interval=9), atk(2, 502, 90), atk(1024, 502, 41, 1, 4), atk(1024, 502, 41, 2, 5),
                                      atk(0, 708, 400, typ=6), atk(512, 708, 1), atk(1024, 708, 1), atk(0, 5, 1)]
                                     + [atk(i * 256, 502, 7) for i in (1, 2, 3, 5)]})
    w("magi", {"groups": {"0": [[float(i)] * 31 for i in range(6)], "10": [[9.0] * 31] * 6},
               "motions": {"56": {"name": "A362", "len": 80, "cast": 22,
                                  "ranges": [[35, 60, -1, 56], [14, 30, -1], [35, 34, 46, 71]], "frames": [[17, 22, 56], [16, 80, 8]]},
                           "65": {"name": "A364", "len": 68, "cast": 18,
                                  "ranges": [[35, 42, -1, 62], [22, 0, 16, 15]], "frames": [[17, 18, 62], [17, 18, 65], [21, 0, 1]]}}})


def fill(d):
    """the fake bake with everything Fire and Cure need, so both survive the completeness check"""
    p = os.path.join(d, "params", "magi.json")
    with open(p, encoding="utf-8") as f:
        j = json.load(f)
    for i, a in ((57, 28), (58, 28), (67, 30)):
        j["motions"][str(i)] = {"name": "A", "len": 90, "cast": a, "ranges": [], "frames": []}
    with open(p, "w", encoding="utf-8") as f:
        json.dump(j, f)


class Damaged(unittest.TestCase):
    """review I1: a bad or partial magic file never stops the converter; a spell that is not whole is dropped with one WARNING"""

    def run_with(self, change):
        with tempfile.TemporaryDirectory() as d:
            fake_bake(d)
            fill(d)
            p = os.path.join(d, "params")
            change(p)
            gen = os.path.join(d, "gen")
            os.makedirs(gen)
            with open(os.path.join(gen, "magic.lua"), "w") as f:
                f.write("old")
            log = []
            t = magicdata.write(d, gen, log=log.append)
            self.assertEqual(os.path.isfile(os.path.join(gen, "magic.lua")), t is not None, "never a stale file")
            return t, [x for x in log if "WARNING" in x]

    @staticmethod
    def edit(name, fn):
        def go(p):
            q = os.path.join(p, name + ".json")
            with open(q, encoding="utf-8") as f:
                j = json.load(f)
            fn(j)
            with open(q, "w", encoding="utf-8") as f:
                json.dump(j, f)
        return go

    def test_whole(self):
        t, w = self.run_with(lambda p: None)
        self.assertEqual(sorted(t["spells"]), ["cure", "fire"])
        self.assertEqual([x for x in w if "fire" in x or "cure" in x], [])

    def test_file_broken(self):
        for name in magicdata.FILES:
            def cut(p, n=name):
                with open(os.path.join(p, n + ".json"), "w") as f:
                    f.write('{"gro')
            t, w = self.run_with(cut)
            self.assertIsNone(t, name)
            self.assertEqual(len(w), 1, name)
        for bad in ([], {"groups": None, "motions": None}, {"groups": {"0": "x"}, "motions": {}}):
            t, w = self.run_with(self.edit("magi", lambda j: None) if bad is None else
                                 (lambda p, b=copy.deepcopy(bad): json.dump(b, open(os.path.join(p, "magi.json"), "w"))))
            self.assertIsNone(t, str(bad))
            self.assertGreaterEqual(len(w), 1)

    def drops(self, spell, change):
        t, w = self.run_with(change)
        self.assertNotIn(spell, t["spells"])
        self.assertEqual(len([x for x in w if spell in x]), 1, w)
        return t

    def test_spell_dropped(self):
        e = self.edit
        t = self.drops("fire", e("magi", lambda j: j["motions"].pop("58")))
        self.assertEqual(sorted(t["spells"]), ["cure"])
        self.assertEqual(sorted(t["motions"]), ["m065", "m067"], "no motion of a dropped spell")
        self.drops("fire", e("magi", lambda j: j["motions"]["57"].pop("cast")))
        self.drops("fire", e("magi", lambda j: j["motions"]["56"].__setitem__("len", 0)))
        self.drops("fire", e("cmd", lambda j: j["rows"].pop(0)))
        self.drops("fire", e("magc", lambda j: j["rows"][0].__setitem__(10, 65535)))                    # no air motion
        self.drops("fire", e("atkp", lambda j: j.__setitem__("rows", [r for r in j["rows"] if r[1] != 502])))
        self.drops("cure", e("atkp", lambda j: j.__setitem__("rows", [r for r in j["rows"] if r[1] != 708])))
        for i in (1, 3):     # a finisher's record: Cure has no finisher and stays (a level's own record is every spell's)
            self.drops("fire", e("magi", lambda j, k=i: j["groups"]["0"].__setitem__(k, [])))
        self.drops("fire", e("magi", lambda j: j["groups"]["0"].__setitem__(1, [1.0] * 9)))

    def test_all_dropped(self):
        t, w = self.run_with(self.edit("magi", lambda j: j.__setitem__("motions", {})))
        self.assertIsNone(t)


def add_magic2(d):
    """Magnet and Reflect in KH2's shape: Reflect casts on frame 0, and none of their attacks has a finisher row"""
    p = os.path.join(d, "params")

    def ch(name, fn):
        q = os.path.join(p, name + ".json")
        with open(q, encoding="utf-8") as f:
            j = json.load(f)
        fn(j)
        with open(q, "w", encoding="utf-8") as f:
            json.dump(j, f)
    ch("magc", lambda j: j["rows"].extend(
        [[4, lv, 0, "m", 87, 173 + lv, 68, 8, 65535, 0, 70, 8, 24, -1, -1] for lv in (1, 2, 3)]
        + [[5, lv, 0, "r", 88, 176 + lv, 71, 8, 72, 8, 73, 8, 7, 25, -1] for lv in (1, 2, 3)]))
    ch("cmd", lambda j: j["rows"].extend([[174, 30], [177, 10]]))
    ch("atkp", lambda j: j["rows"].extend([atk(lv * 512, i, 50) for i in (658, 573, 574, 576, 578, 667, 668, 669) for lv in (0, 1, 2)]))
    ch("magi", lambda j: j["motions"].update({str(i): {"name": "A", "len": 90, "cast": c, "ranges": [], "frames": []}
                                              for i, c in ((68, 34), (70, 30), (71, 0), (72, 0), (73, 0))}))


class Magic2(unittest.TestCase):
    def test_magic2_shape(self):
        with tempfile.TemporaryDirectory() as d:
            fake_bake(d)
            fill(d)
            add_magic2(d)
            log = []
            t = magicdata.build_magic(d, log.append)
        self.assertEqual([x for x in log if "magnet" in x or "reflect" in x], [])
        self.assertEqual(sorted(t["spells"]), ["cure", "fire", "magnet", "reflect"])
        self.assertEqual(t["spells"]["magnet"], {"kind": 4, "cost": 30, "cmd": [174, 175, 176], "ground": 68, "air": 70, "voice": 24})
        self.assertEqual(t["spells"]["reflect"], {"kind": 5, "cost": 10, "cmd": [177, 178, 179], "ground": 71, "finish": 72, "air": 73,
                                                  "voice": 7, "voice_fin": 25})
        self.assertEqual({k: v["cast"] for k, v in t["motions"].items() if k >= "m068"},
                         {"m068": 34, "m070": 30, "m071": 0, "m072": 0, "m073": 0})
        self.assertEqual(sorted(t["atkp"]), [502, 573, 574, 576, 578, 658, 667, 668, 669, 708])

    def test_magic2_incomplete(self):
        """a missing level row, motion or record costs only that spell"""
        def cut(d, name, fn):
            q = os.path.join(d, "params", name + ".json")
            with open(q, encoding="utf-8") as f:
                j = json.load(f)
            fn(j)
            with open(q, "w", encoding="utf-8") as f:
                json.dump(j, f)
        for name, fn, gone in (("atkp", lambda j: j.__setitem__("rows", [r for r in j["rows"] if r[:2] != [1024, 669]]), "reflect"),
                               ("atkp", lambda j: j.__setitem__("rows", [r for r in j["rows"] if r[1] != 658]), "magnet"),
                               ("magi", lambda j: j["motions"]["73"].pop("cast"), "reflect")):
            with tempfile.TemporaryDirectory() as d:
                fake_bake(d)
                fill(d)
                add_magic2(d)
                cut(d, name, fn)
                t = magicdata.build_magic(d)
            self.assertEqual(sorted(t["spells"]), sorted({"cure", "fire", "magnet", "reflect"} - {gone}))

    def test_cast_frame_0_only_reflect(self):
        """0 is a cast frame where KH2 has one; a spell of stage 1 with 0 is still damaged data"""
        with tempfile.TemporaryDirectory() as d:
            fake_bake(d)
            fill(d)
            p = os.path.join(d, "params", "magi.json")
            with open(p, encoding="utf-8") as f:
                j = json.load(f)
            j["motions"]["56"]["cast"] = 0
            with open(p, "w", encoding="utf-8") as f:
                json.dump(j, f)
            self.assertEqual(sorted(magicdata.build_magic(d)["spells"]), ["cure"])


class Shape(unittest.TestCase):
    def test_shape(self):
        with tempfile.TemporaryDirectory() as d:
            fake_bake(d)
            fill(d)
            t = magicdata.build_magic(d)
        self.assertEqual(t["v"], 1)
        self.assertEqual(sorted(t["spells"]), ["cure", "fire"], "a spell without magc rows is left out")
        self.assertEqual(t["spells"]["fire"], {"kind": 0, "cost": 12, "cmd": [49, 119, 120], "ground": 56, "finish": 57, "air": 58,
                                               "voice": 7, "voice_fin": 11})
        self.assertEqual(t["spells"]["cure"], {"kind": 3, "cost": 255, "cmd": [52], "ground": 65, "air": 67, "voice": 22, "voice_self": 23})
        self.assertEqual(sorted(t["magi"]), [0, 1, 2, 3, 4, 5])
        self.assertEqual(t["magi"][3], [3.0] * 31)
        self.assertEqual(sorted(t["atkp"]), [502, 708], "only the spells' attacks")
        rows = [r for r in t["atkp"][502] if r["sub"] // 256 in (0, 4)]
        self.assertEqual([(r["sub"], r["sw"], r["power"], r["interval"]) for r in rows], [(0, 0, 40, 9), (2, 0, 90, 0), (1024, 1, 41, 4), (1024, 2, 41, 5)],
                         "every row of a SubId, KH2 order (the Switch pairs)")
        self.assertEqual({(r["stat"], r["element"], r["react"], r["ks1"]) for r in rows}, {(1, 1, 4, 6)})
        self.assertEqual(t["motions"]["m056"], {"len": 80, "cast": 22, "recast": [60, 80, 56]}, "range 35 only with the motion's own id")
        self.assertEqual(t["motions"]["m065"], {"len": 68, "cast": 18, "turn_target": [0, 16, 15]}, "Cure has no combo window")

    def test_lua(self):
        with tempfile.TemporaryDirectory() as d:
            fake_bake(d)
            fill(d)
            gen = os.path.join(d, "gen")
            os.makedirs(gen)
            t = magicdata.write(d, gen, log=lambda s: None)
            with open(os.path.join(gen, "magic.lua"), encoding="ascii") as f:
                text = f.read()
            self.assertIn("never commit", text)
            self.assertIn('["fire"]={', text)
            self.assertIsNotNone(t)
            os.remove(os.path.join(d, "params", "magi.json"))
            lines = []
            self.assertIsNone(magicdata.write(d, gen, log=lines.append))
            self.assertFalse(os.path.exists(os.path.join(gen, "magic.lua")), "an older bake: no stale gen file")
            self.assertIn("no params", lines[0])

    def test_names(self):
        self.assertEqual(combatdata.motion_name(56), "m056")
        self.assertEqual(combatdata.motion_name(151), "a300")
        slots = gcompile.load_slots()
        for i in (56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 67, 68, 70, 71, 72, 73):
            self.assertEqual(slots["m%03d" % i], i * 4)
        self.assertTrue(set(n for n in slots if n.startswith("m0")) <= set(combatdata.MAGIC_MOTIONS))

    def test_in_forms(self):
        """formmagic: a form has the cast sequences its mset has (Wisdom, Master, Final), Valor and Anti none"""
        self.assertEqual(forms.pick_slots({"idle": 2, "m056": 224}, {2, 224}), {"idle": 2, "m056": 224})
        self.assertEqual(forms.pick_slots({"idle": 2, "m056": 224}, {2}), {"idle": 2})

    def form_bake(self, d, change=None):
        fake_bake(d)
        fill(d)
        p = os.path.join(d, "params")
        with open(os.path.join(p, "magi.json"), encoding="utf-8") as f:
            j = json.load(f)
        for g in (10, 20):
            j["groups"][str(g)] = [[float(g + i)] * 31 for i in range(6)]
        mots = {str(i): {"name": "C", "len": 60, "cast": 0, "ranges": [[35, 28, -1, i]], "frames": []} for i in (56, 57, 58, 65, 67)}
        mots["57"]["casts"] = [0, 10]
        j["forms"] = {"2": mots, "4": {k: dict(v, cast=14) for k, v in mots.items()}}
        with open(os.path.join(p, "atkp.json"), encoding="utf-8") as f:
            a = json.load(f)
        for g, n in ((10, 1), (20, 2)):
            a["rows"] += [atk((g + i) * 256, 502, 100 + g + i) for i in range(0, 6, n)] + [atk((g + i) * 256, 708, 800) for i in (0, 2, 4)]
        if change:
            change(j, a)
        for n, o in (("magi", j), ("atkp", a)):
            with open(os.path.join(p, n + ".json"), "w", encoding="utf-8") as f:
                json.dump(o, f)
        log = []
        return magicdata.build_magic(d, log.append), [x for x in log if "casts nothing" in x]

    def test_forms(self):
        with tempfile.TemporaryDirectory() as d:
            t, w = self.form_bake(d)
            self.assertEqual((sorted(t["forms"]), w), ([2, 4], []), "Final has no motions here: left out without a word")
            self.assertEqual(sorted(t["forms"][2]["magi"]), [10, 11, 12, 13, 14, 15])
            self.assertEqual(t["forms"][4]["motions"]["m057"], {"len": 60, "cast": 14, "casts": [0, 10], "recast": [28, 60, 57]})
            self.assertEqual(sorted(t["magi"]), [0, 1, 2, 3, 4, 5], "base Sora's table has his own rows only")
        with tempfile.TemporaryDirectory() as d:   # Master needs no row for a finisher, Wisdom does
            t, w = self.form_bake(d, lambda j, a: a.__setitem__("rows", [r for r in a["rows"] if r[0] != 11 * 256]))
            self.assertEqual((sorted(t["forms"]), len(w)), ([4], 1))
        with tempfile.TemporaryDirectory() as d:   # an older magi.json: no forms, the rest as before
            t, w = self.form_bake(d, lambda j, a: j.pop("forms"))
            self.assertNotIn("forms", t)
            self.assertIn("fire", t["spells"])

    def test_report_ignores_cast_motions(self):
        cb = {"motion": {"m058": {"frames": 84, "nograv": (16, 74)}, "a300": {"frames": 48}}}
        self.assertEqual(combatdata.generic_report(cb, {}), [])


@unittest.skipUnless(HAS, "GMODSORA_BAKE has no params/magi.json")
class Bake(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.t = magicdata.build_magic(BAKE)
        slots = {n: s for n, s in gcompile.load_slots().items() if n.startswith("m0")}
        cls.c = combatdata.build_combat(BAKE, slots)["motion"]

    def test_cast_frames(self):
        want = {"m056": 22, "m057": 28, "m058": 28, "m059": 16, "m060": 40, "m061": 36, "m062": 18, "m063": 34, "m064": 30, "m065": 18, "m067": 30,
                "m068": 34, "m070": 30, "m071": 0, "m072": 0, "m073": 0}
        self.assertEqual({k: v["cast"] for k, v in self.t["motions"].items()}, want)

    def test_lock_and_ranges(self):
        m, c = self.t["motions"], self.c
        self.assertEqual({k: v["len"] for k, v in m.items()}, {k: v["frames"] for k, v in c.items()})
        self.assertEqual({k: v["recast"] for k, v in m.items() if "recast" in v}, {"m056": [60, 80, 56], "m062": [42, 68, 62], "m071": [34, 46, 71]})
        self.assertEqual({k: v["turn_target"] for k, v in m.items() if "turn_target" in v}, {"m062": [0, 16, 15], "m065": [0, 16, 15]})
        self.assertEqual({k: v["cmdlock"] for k, v in c.items() if "cmdlock" in v},
                         {"m056": 8, "m058": 20, "m059": 8, "m061": 16, "m062": 8, "m064": 26, "m065": 8, "m067": 26, "m070": 26, "m071": 8, "m073": 20})
        self.assertEqual({k: v["nograv"] for k, v in c.items() if "nograv" in v},
                         {"m058": (16, 74), "m061": (16, 66), "m064": (16, 58), "m067": (16, 58), "m070": (16, 58), "m073": (16, 74)})
        self.assertEqual({k: v["fin"] for k, v in c.items() if "fin" in v}, {"m057": (54, 84), "m060": (46, 76), "m063": (42, 78), "m068": (42, 78), "m072": (54, 84)})
        self.assertEqual({k: v["combo_from"] for k, v in c.items() if "combo_from" in v}, {"m059": 36})
        self.assertEqual(c["m059"]["turn"], [(0, 16, 15)])
        self.assertEqual(c["m060"]["turn"], [(0, 40, 15)])
        self.assertFalse([k for k, v in c.items() if "free_from" in v], "no cast motion frees the command before its end")

    def test_gen(self):
        t = self.t
        self.assertEqual(sorted(t["spells"]), ["blizzard", "cure", "fire", "magnet", "reflect", "thunder"])
        self.assertEqual({k: v["cost"] for k, v in t["spells"].items()}, {"fire": 12, "blizzard": 15, "thunder": 18, "cure": 255,
                                                                              "magnet": 30, "reflect": 10})
        self.assertEqual(t["spells"]["thunder"]["cmd"], [50, 123, 124])
        self.assertEqual(sorted(t["atkp"]), [248, 249, 250, 251, 502, 573, 574, 576, 578, 658, 667, 668, 669, 708, 976])
        self.assertEqual({r["stat"] for i, rows in t["atkp"].items() if i != 573 for r in rows}, {1})
        self.assertEqual([(r["sub"], r["sw"], r["interval"]) for r in t["atkp"][502] if 1024 <= r["sub"] < 1280],
                         [(1024, 1, 8), (1024, 2, 10), (1028, 0, 0)])

    def test_magic2_magi(self):
        """the tier rows of the plan's table (M4 field order)"""
        g = self.t["magi"]
        self.assertEqual([g[i][15:20] for i in (0, 2, 4)], [[180, 16, 135, 16, 250], [270, 24, 150, 16, 500], [360, 32, 165, 16, 800]])
        self.assertEqual([g[i][20:23] for i in (0, 2, 4)], [[110, 28, 6], [160, 28, 6], [210, 28, 6]])
        self.assertEqual([(g[i][23:25], g[i][26:28], g[i][29:31]) for i in (0, 2, 4)],
                         [([240, 150], [300, 180], [380, 220]), ([320, 150], [360, 180], [400, 220]), ([380, 150], [410, 180], [440, 220])])

    def test_combat_element(self):
        """Boosts (magic 2 task 7): a swing row carries its element only when a Boost can touch it"""
        self.assertEqual({r.get("element") for r in combatdata.read_atkp(os.path.join(BAKE, "params", "atkp.json"))[502]["subs"]}, {1})


SKKM = os.environ.get("GMODSORA_KH2MOT") or os.path.join(devpaths.ROOT, "build", "kh2mot", "sora_kh2mot.skkm")   # as test_gmod_convert.py


@unittest.skipUnless(HAS and os.path.isfile(os.path.join(BAKE or "", "out", "sora_pose.bin")) and os.path.isfile(SKKM), "no bake / skkm")
class BlizzardFrom(unittest.TestCase):
    def test_tip_at_the_cast_frame(self):
        """core/params.lua blizzardFrom = the Keyblade's tip (W_EX010.mdlx collision row type 15: bone 2, x -78) at each cast frame"""
        import re
        import numpy as np
        from gmod import kh2mot, skel, skrp
        pose = skrp.Pose(os.path.join(BAKE, "out", "sora_pose.bin"))
        motions = {"m059": (236, 16), "m060": (240, 40), "m061": (244, 36)}
        if any(s not in pose.dir for s, _ in motions.values()):
            self.skipTest("the bake has no cast motions")
        lua = open(os.path.join(HERE, "..", "..", "addon", "kh2sora", "lua", "kh2sora", "core", "params.lua"), encoding="utf-8").read()
        rows = re.findall(r"\{ (-?[\d.]+), (-?[\d.]+), (-?[\d.]+) \}", re.search(r"blizzardFrom = \{ value = (.*)", lua).group(1))
        parents = list(skel.read(os.path.join(BAKE, "skel.txt")).parents)
        parents += [178] * (pose.n_bones - len(parents))   # the Keyblade hangs on the right hand
        bones = kh2mot.parse(SKKM)
        for (name, (slot, gfr)), row in zip(motions.items(), rows):
            frames = pose.slot(slot)
            if slot in bones[1]:
                frames, _ = kh2mot.apply(frames, bones, slot, parents)
            tip = (frames[gfr][kh2mot.N_BODY + 2] @ np.array([-78, 0, 0, 1.0]))[:3]
            np.testing.assert_allclose([float(x) for x in row], tip, atol=0.06, err_msg=name)


if __name__ == "__main__":
    unittest.main()
