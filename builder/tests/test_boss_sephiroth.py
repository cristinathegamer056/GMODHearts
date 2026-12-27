"""Sephiroth in the build (Sephiroth plan Task 1): his row, his files' lists, the split of his body.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_boss_sephiroth.py
Made-up numbers only. The real checks run with GMODSORA_BAKE = a Build-KH2 output that has out/boss/sephiroth; GMODSORA_BAKE_PS2 = a second one (the PS2
disc's) adds the comparison. Their numbers are DATA (N_HB630, 00battle.bin; <scratch>/STUDY.md).
"""
import json
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_boss_roxas as made  # noqa: E402   (it sets the paths up)
import test_boss_roster as second  # noqa: E402
from boss import roster  # noqa: E402
from gmod import actor, bossdata  # noqa: E402
from hd import roster as hd  # noqa: E402

KIT = os.path.join(made.BUILDER, "sorabuild", "kit")


def read_json(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return json.load(f)


class Files(unittest.TestCase):
    """every file of his that the later tasks need is in the lists (names, sizes, sha256)"""
    OBJ, MISSION, ROOM = "kh2_sixth/original/obj/N_HB630.", "kh2_fifth/original/msn/us/HB01_MS601.bar", "kh2_fifth/original/map/hb01.map"

    def test_pc(self):
        d = read_json(KIT, "kh2_files.json")
        have = {r[0] for r in read_json(made.BUILDER, "boss", "kh2_bosses.json")["files"]}
        self.assertEqual(({self.OBJ + e for e in ("mdlx", "mset", "a.us")} | {self.MISSION, "kh2_sixth/original/se/se363.win32.scd",
                         "kh2_sixth/original/voice/us/battle/sephiroth.win32.scd"}) - have, set())
        pics = lambda e: {r for r in have if r.startswith("kh2_sixth/remastered/obj/N_HB630.%s/" % e)}   # noqa: E731
        self.assertEqual((len(pics("mdlx")), len(pics("a.us"))), (5, 37))
        self.assertEqual((d["bytes"], sum(d["packages"].values())), (sum(r[1] for r in d["files"]), len(d["files"])))
        self.assertEqual(d["files"], sorted(d["files"]))

    def test_disc(self):
        have = {r[0]: r[1] for r in read_json(KIT, "kh2_files_ps2.json")["files"]}
        self.assertEqual([have.get(self.OBJ + e) for e in ("mdlx", "mset", "a.us")], ["KH2/obj/N_HB630." + e for e in ("mdlx", "mset", "a.fm")])
        self.assertEqual(have.get(self.MISSION), "000hb/msn/jp/HB01_MS601.bar")

    def test_disc_sound_banks(self):
        d, afm = read_json(KIT, "kh2_files_ps2.json")["banks"], {"file": "obj/N_HB630.a.us", "ps2": "KH2/obj/N_HB630.a.fm"}
        se, vo = d.get("se/se363.win32.scd"), d.get("voice/us/battle/sephiroth.win32.scd")
        self.assertTrue(se and vo, "no row")
        self.assertEqual((se["kind"], se["where"], se["proven"], se["count"] == se["pc_count"]), ("se", "a.fm type 31", True, True))
        self.assertEqual((vo["kind"], vo["where"], vo["proven"], vo["proven_to"]), ("voice", "a.fm type 34", True, 33), "the disc has one id more (33): not proven, nobody names it")
        self.assertEqual((se["seb"], vo["vsb"]), (dict(afm, bar_type=31), dict(afm, bar_type=34)))

    def test_his_room(self):
        pc = {r[0] for r in read_json(made.BUILDER, "arena", "kh2_glass.json")["files"]}
        ps2 = {r[0]: r for r in read_json(made.BUILDER, "arena", "ps2_glass.json")["files"]}
        self.assertEqual(sorted(r for r in pc if "/hb01.map" in r), sorted([self.ROOM] + ["kh2_fifth/remastered/map/hb01.map/-%d.dds" % i for i in range(40)]))
        self.assertEqual(ps2.get(self.ROOM, [None, None])[1], "000hb/map/jp/hb01.map")


class Row(unittest.TestCase):
    def test_his_row(self):
        r = roster.BOSSES["sephiroth"]
        self.assertEqual((r.obj, r.pkg, r.set2, r.hook, r.hands, r.ally_ids, r.fx_hands), ("N_HB630", "kh2_sixth", None, None, {}, {}, {}))
        self.assertEqual((r.sheets, r.voice, r.mission, r.start, r.fx), ({"story": 140}, "sephiroth", "msn/us/HB01_MS601.bar", "re_hb01_ms601", "nhb630"))
        self.assertEqual((r.keep, r.tail_late, r.blade, r.capture_roots), (list(range(64)), {}, {}, (253,)))
        self.assertEqual(r.loops, [0, 2] + list(range(23, 34)) + [35, 36, 50])
        self.assertEqual(r.keyhalf, {252: 7, 253: 7}, "the Keyblade's own half of his Block: its trail, its guard, its sounds")

    def test_his_sharper_pictures(self):
        self.assertEqual(hd.files("boss_sephiroth"), ["kh2_sixth/remastered/obj/N_HB630.mdlx/-%d.dds" % i for i in (0, 3, 4, 1, 2)])


class Split(unittest.TestCase):
    """a body of more than 128 bones where no single branch is big enough for the second model: several go there"""

    @staticmethod
    def info(branches, size, tris=()):
        """bone 0, and `branches` chains of `size` weighted bones on it"""
        parents = [-1] + [0 if k % size == 0 else k for k in range(branches * size)]
        return {"name": "made", "parents": parents, "weights": [1] * len(parents), "tri_bones": sorted(tris)}

    def check(self, info, parts):
        names, sets = [p["model"] for p in parts], [set(p["bones"]) for p in parts]
        self.assertEqual(names, ["made", "made_2"])
        self.assertLessEqual(max(map(len, sets)), 128)
        self.assertEqual(sets[0] | sets[1], set(range(len(info["parents"]))))
        for s in sets:
            self.assertTrue(all(info["parents"][b] in s for b in s if b), "every bone's parent is there too")
        for t in info["tri_bones"]:
            self.assertTrue(any(set(t) <= s for s in sets), t)

    def test_several_branches(self):
        i = self.info(10, 22)   # 221 bones; the biggest branch has 22
        self.check(i, actor.plan(i))

    def test_a_seam_between_two_branches(self):
        i = self.info(10, 22, [(5, 30), (40, 60)])
        self.check(i, actor.plan(i))

    def test_one_branch_is_enough(self):
        """as before: the smallest one that does it, alone"""
        i = self.info(2, 100)
        parts = actor.plan(i)
        self.assertEqual([len(p["bones"]) for p in parts], [128, 101], "the end of one chain, with its way to the root")

    def test_too_many(self):
        with self.assertRaisesRegex(ValueError, "no split into two models"):
            actor.plan(self.info(13, 22))


def song(bake):
    """One-Winged Angel's row of a bake's music.json, in seconds: (where its loop begins, how long it is) | None"""
    p = os.path.join(bake or "", "music", "music.json")
    r = read_json(p)["tracks"].get("188") if bake and os.path.isfile(p) else None
    return r and (r["loop_start"] / r["rate"], r["loop_len"] / r["rate"])


class Song(unittest.TestCase):
    """plan Task 13. PC: the loop of KH2's own file. Disc: the notes' own mark is at 22.0 s too and they come back after 96.008 s (KH2/bgm/music188.bgm; FOOTAGE PS2:
    96.01 s, three passes); our file leaves the first pass a little later (ps2/bgmrender.py cut), so its loop begins there"""
    def test_in_the_list(self):
        d = read_json(made.BUILDER, "music", "kh2_music.json")
        self.assertIn("188", d["extra"])
        self.assertTrue([r for r in d["files"] if r[0].endswith("/music188.win32.scd")])

    @unittest.skipUnless(song(made.BAKE), "no music in this bake (GMODSORA_BAKE)")
    def test_pc(self):
        self.assertEqual(song(made.BAKE), (22.0, 96.0))

    @unittest.skipUnless(song(made.BAKE_PS2), "no music in the second bake (GMODSORA_BAKE_PS2)")
    def test_disc(self):
        start, length = song(made.BAKE_PS2)
        self.assertAlmostEqual(length, 96.0, delta=0.02)
        self.assertTrue(22.0 <= start < 34.0, start)


def baked(bake):
    return bool(bake) and os.path.isfile(os.path.join(bake, "out", "boss", "sephiroth", "sephiroth.json"))


@unittest.skipUnless(baked(made.BAKE), "no Sephiroth in this bake (GMODSORA_BAKE with out/boss/sephiroth)")
class Real(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.said = []
        cls.t = bossdata.table(made.BAKE, "sephiroth", log=cls.said.append)

    def test_nothing_is_left_out(self):
        self.assertEqual((self.said, self.t["atkp_missing"], self.t["cmd_missing"]), ([], [], []))
        self.assertEqual(self.t["missing_slots"], [44, 45], "his appear routine's other ways to appear, that no motion set has")

    def test_numbers(self):
        s = self.t["sheets"]
        self.assertEqual((list(s), s["story"]["id"], s["story"]["hp"][0], s["story"]["elem"]), (["story"], 140, 2000, [100, 0, 0, 0, 0, 100, 100]))
        self.assertEqual(self.t["lv"][80][:3], [150, 70, 41])
        self.assertNotIn("groups0", self.t)
        self.assertEqual((self.t["sounds"]["seb"], self.t["sounds"]["voice"]["bank"], self.t["cams"]), (363, "sephiroth", {}))
        self.assertEqual((len(self.t["finish"]), bool(self.t["gameover"]), self.t["start"]["len"]), (2, True, 242))

    def test_motions(self):
        self.assertEqual((len(self.t["motions"]), self.t["motion_sets"]), (33, {}))
        self.assertEqual({k: c["len"] for k, c in self.t["captures"].items()}, {252: 84, 253: 80, 254: 72})
        key = {k: c.get("key") for k, c in self.t["captures"].items()}
        self.assertIsNone(key[254])
        self.assertEqual([key[k]["trail"] for k in (252, 253)], [[], [[0, 44]]])
        for k, n in ((252, 84), (253, 80)):
            w, = key[k]["guard"]
            self.assertEqual((w["start"], w["stop"], w["atkp"], [s["r"] for s in w["shapes"]], len(w["shapes"][0]["track"])), (0, -1, 1719, [130], n + 1))
        trig = read_json(made.BAKE, "out", "boss", "sephiroth", "sephiroth.json")["snd"]["trig"]   # (gen/sounds.lua has them, not his own table)
        self.assertEqual([r for r in trig["sephiroth_cap253"]["rows"] if r[1] == "swing"],
                         [[2, "swing", 40], [8, "swing", 41], [14, "swing", 49], [20, "swing", 48], [27, "swing", 41], [33, "swing", 49]])
        yaw = self.t["captures"][253]["root"]["yaw"]
        self.assertEqual([round(yaw[i], 2) for i in (0, 60, 80)], [0, -3.14, -3.14], "half a turn, GFR 40 to 60")

    def test_attack_and_command_rows(self):
        self.assertEqual(sorted(self.t["atkp"]), [1144, 1145, 1157, 1170, 1182, 1221, 1353, 1354, 1635, 1636, 1637, 1697, 1719, 1720])
        r, = self.t["reactions"]
        self.assertEqual((r["cmd"], r["group"], r["bone"], r["ph"], r["r"], sorted(self.t["cmd"])), (664, 3, bossdata.ENTITY_BONE, 170, 3000, [664]))
        flash = [w for w in self.t["motions"][204]["hits"] if w["atkp"] == 1353]
        self.assertEqual([(w["start"], w["stop"], [s["r"] for s in w["shapes"]]) for w in flash], [(49, 57, [500, 500])])

    @unittest.skipUnless(baked(made.BAKE_PS2), "no second bake (GMODSORA_BAKE_PS2)")
    def test_the_disc_has_the_same(self):
        ps2 = bossdata.table(made.BAKE_PS2, "sephiroth", log=lambda s: None)
        a, b = dict(self.t), dict(ps2)
        self.assertEqual([k for k in a if a[k] != b.get(k) and k != "fx"], [])


if __name__ == "__main__":
    unittest.main()
