"""The arrival and the farewell of the members of the Organization (boss/scenes.py, gmod/scenefx.py; D-BOSS-604).

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_boss_scenes.py
Made-up events and effects, no KH2 bytes. Real files: GMODSORA_SCENES_KH2 = a folder in the PC layout (kh2_<pkg>/original/..) with scenes.files() of the four, their
motion sets and effect/texcommon.dpd (a build's work folder kh2, PC or disc); without it that part skips. Its numbers are DATA (the rooms' .ard).
"""
import contextlib
import glob
import io
import json
import math
import os
import re
import struct
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_boss_roxas as fix  # noqa: E402   (it sets the paths up)
import test_gmod_ppp as made  # noqa: E402
from boss import pickboss, roster, scenes  # noqa: E402
from gmod import fxdata, ppp, ppprec, scenefx  # noqa: E402
import kh2bin  # noqa: E402

REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
REAL = os.environ.get("GMODSORA_SCENES_KH2")


def rec(kind, body):
    return struct.pack("<HH", 4 + len(body), kind) + body


def place(whom, x, z, yaw):
    return rec(2, bytes(4) + struct.pack("<8f", x, 0, z, 0, yaw, 0, 0, 0)[:28] + struct.pack("<hh", 0, 0) + struct.pack("<hh", whom, 0))


def moves(first, last, off, a, b, whom, blend, name):
    return rec(0x2C, struct.pack("<7h", first, last, off, a, b, whom, blend) + b"anm_ex/" + name.encode() + b"\0")


def camera():
    keys = [struct.pack("<I3f", 1 << 29, v, 0, 0) for v in (0, 100, 5, 0, 100, 9, 0, 41)]
    return rec(0x13, struct.pack("<H", 0) + b"".join(struct.pack("<2H", i, 1) for i in range(8)) + bytes(2) + b"".join(keys))


def event(name, end=250, extra=()):
    return b"".join([rec(0, struct.pack("<3h", end, 0, 0) + name.encode() + b"\0"), rec(8, struct.pack("<2h", end, 0)), camera(), rec(6, struct.pack("<4h", 0, 0, end, 0)),
                     moves(0, 90, 0, -1, -1, 1, 0, "EEX00001C"), moves(0, 70, 3, -1, -1, 0, 0, "EEX00010C"), moves(0, 90, 0, -1, -1, 2, 0, "EEX00001C"),
                     rec(0x2A, struct.pack("<3h", 1, 7315, 7301)), rec(0x2B, struct.pack("<6h", 0, 0, 41, 0, 0, 18)), place(1, 100, -300, 0), place(0, 100, 400, 180), rec(0x0D, struct.pack("<7h", 0, 0, 0, 6, 7, 8, 9)), rec(9, struct.pack("<7h", 20, 0, 3, 0, 0, 4, 0)),
                     rec(9, struct.pack("<7h", 21, 0, 3, 0, 0, 0, 0)), rec(0x0D, struct.pack("<8h", 62, 62, 0, 0, 1, 3, 4, 6)), rec(0x0D, struct.pack("<5h", 70, 70, 1, 5, 6)),
                     moves(105, 405, 0, 135, 255, 0, 5, "EEX00020A"), moves(115, 195, 0, 12, 52, 1, 5, "EEX00016A"), rec(0x17, struct.pack("<8h", 181, 0, 0, 0, 0, 0, 0, 0)),
                     rec(0x17, struct.pack("<8h", 201, 0, 0, 0, 0, 0, 0, 0)), rec(0x12, struct.pack("<3h", 231, 20, 1)), *extra, struct.pack("<2H", 0, 0)])


def cube_file(place=(-20, 0, 450), scale=(2, 2, 2), **kw):
    return made.pax(made.dpd([made.effect(4 * made.STEP, [made.sprite()])], shapes=[made.shape(0, [(10, -1, (128, 128, 128, 128), 0x48)])], textures=[made.texture()]),
                    rows=((7, 0),), elements=((7, 0),), place=place, scale=scale, **kw)


def his(room="eh15"):
    r = scenes.ROWS["saix"]
    f = scenes.files("saix")
    return dict(zip(f, [fix.bar([(0x16, "608", event(r[2], 220)), (0x16, "607", event(r[1]))]), fix.anb(70, 0), fix.anb(300, 300), cube_file(), cube_file()]))


def quiet(f, *a):
    said = io.StringIO()
    with contextlib.redirect_stdout(said):
        got = f(*a)
    return got, said.getvalue().splitlines()


class Events(unittest.TestCase):
    base = fix.mset({0: fix.anb(10, 0), 2: fix.anb(20, 20)}, n=4)

    def test_what_an_event_says(self):
        (got, mset), said = quiet(scenes.bake, "saix", his().get, self.base)
        t = got["arrive"]
        self.assertEqual((said, t["len"], got["leave"]["len"], t["fades"], t["mark"], t["apart"]), ([], 500, 440, [[462, 40, 1]], [100, 300, 180], 700))
        self.assertEqual(t["him"], [[0, 4, 6, -1, -1, 0], [210, 5, 0, 270, 510, 10]], "the two motions behind the four of his own set")
        self.assertEqual(t["sora"], [[0, "EEX00001C", 0, -1, -1, 0], [230, "EEX00016A", 0, 24, 104, 10]], "Sora's alone, not the Keyblade's")
        self.assertEqual(t["seen"], [[0, 1], [124, 2 ** 3 + 2 ** 6]], "part 0 not among the shown: all of him; else what is missing: parts 2 and 5")
        self.assertEqual(t["fx"], [40, 120, -50, 2, round(-3.14159265, 6)], "from him, who looks to -z: +x of the room is his right")
        self.assertEqual(t["smear"], [362, 402])
        self.assertEqual(t["se"], [0, 7315041], "record 0x2A: the bank, 0x2B: its sound and the frame")
        self.assertEqual((got["row"]["off"], got["row"]["scale"], got["row"]["loop"], got["row"]["bound"]), ([0, 0, 0], [1, 1, 1], False, False))
        json.dumps(got)

    def test_its_sound_is_no_condition(self):
        """an event without one, or with another number of them: silent, the scene stays"""
        e = event(scenes.ROWS["saix"][1])
        one = rec(0x2B, struct.pack("<6h", 0, 0, 41, 0, 0, 18))
        for other in (b"", one + one):
            self.assertNotIn("se", scenes.scene(e.replace(one, other), {"EEX00010C": 4, "EEX00020A": 5})[0])
        self.assertEqual(scenes.scene(e.replace(one, rec(0x2B, struct.pack("<6h", 0, 0, 41, 30, 0, 18))), {"EEX00010C": 4, "EEX00020A": 5})[0]["se"], [60, 7315041])

    def test_xaldins_way_to_be_unseen(self):
        e = event(scenes.ROWS["saix"][1], extra=[rec(0x0E, struct.pack("<2h2B3h", 80, 80, 0, 0, 0, 0, 0)), rec(0x0E, struct.pack("<2h2B3h", 90, 90, 0, 128, 0, 0, 0)), rec(0x0E, struct.pack("<2h2B3h", 95, 95, 1, 0, 0, 0, 0))])
        self.assertEqual(scenes.scene(e, {"EEX00010C": 4, "EEX00020A": 5})[0]["seen"][2:], [[160, 1], [180, 0]])

    def test_the_longer_motion_set(self):
        (_got, mset), _said = quiet(scenes.bake, "saix", his().get, self.base)
        a, b = kh2bin.bar(self.base), kh2bin.bar(mset)
        self.assertEqual((len(a), len(b), b[:4]), (4, 6, a))
        self.assertEqual([x[2] for x in b[4:]], [fix.anb(70, 0), fix.anb(300, 300)])
        self.assertTrue(all(struct.unpack_from("<I", mset, 24 + 16 * i)[0] % 16 == 0 for i in (4, 5)))

    def test_nothing_of_it_costs_the_boss(self):
        self.assertEqual(quiet(scenes.bake, "axel", his().get, self.base), ((None, None), []))
        for gone in scenes.files("saix"):
            f = his()
            del f[gone]
            got, said = quiet(scenes.bake, "saix", f.get, self.base)
            self.assertEqual((got, len(said)), ((None, None), 1))
            self.assertIn(gone, said[0])
        for rel, b in ((scenes.files("saix")[0], b"BAR\x01"), (scenes.files("saix")[0], fix.bar([(0x16, "607", event("another"))])), (scenes.files("saix")[3], cube_file(scale=(1, 2, 1))), (scenes.files("saix")[4], b"no effect")):
            got, said = quiet(scenes.bake, "saix", dict(his(), **{rel: b}).get, self.base)
            self.assertEqual((got, len(said)), ((None, None), 1), rel)
            self.assertIn("WARNING boss saix", said[0])


class Lists(unittest.TestCase):
    def rows(self, *p):
        with open(os.path.join(REPO, "builder", *p), encoding="utf-8") as f:
            return json.load(f)["files"]

    def test_both_lists_have_every_file(self):
        pc, disc = {r[0]: r[1:] for r in self.rows("boss", "kh2_bosses.json")}, {r[0]: r[1:] for r in self.rows("sorabuild", "kit", "kh2_files_ps2.json")}
        for n in scenes.ROWS:
            for f in scenes.files(n):
                for have in (pc, disc):
                    self.assertEqual(sum(r.split("/original/")[-1] == f for r in have), 1, f)
                rel = next(r for r in pc if r.endswith("/original/" + f))
                self.assertEqual(pickboss.whose(rel), n)
                self.assertRegex(disc[rel][0], "^(KH2|000%s)/" % scenes.ROWS[n][1][:2])
                self.assertEqual(disc[rel][1:] == pc[rel], not f.endswith(".ard"), "the same bytes, but for the room's file")
        bank = "kh2_sixth/original/se/se%d" % scenes.BANK
        self.assertIn(bank + ".win32.scd", pc)
        self.assertIsNotNone(pickboss.whose(bank + ".win32.scd"))
        with open(os.path.join(REPO, "builder", "sorabuild", "kit", "kh2_files_ps2.json"), encoding="utf-8") as f:
            kit = json.load(f)
        b, there = kit["banks"]["se/se%d.win32.scd" % scenes.BANK], {r[0].split("/original/")[1] for r in kit["sources"] + kit["files"]}
        self.assertTrue(b["proven"])
        self.assertFalse(set(b["excluded_ids"]) & {c for two in scenes.CUES.values() for c in two})
        self.assertLessEqual({b["seb"]["file"], b["wd"]["file"], *(w["file"] for w in b["slot_wd"] + b["wd_more"])}, there)
        self.assertEqual(sum(bool(re.search("/remastered/%s/-[0-5].dds$" % scenes.CUBES, r)) for r in pc), 6)


class Sounds(unittest.TestCase):
    """the scenes' sounds from the bank to gen/sounds.lua"""
    def test_they_are_mined_and_played_by_their_tracks(self):
        import mine_sounds
        keys = ["se/se%d.win32.scd#%d" % (scenes.BANK, c) for two in scenes.CUES.values() for c in two]
        self.assertEqual(sorted(k for k in mine_sounds.RUNTIME_KEYS if "se%d" % scenes.BANK in k), sorted(keys))
        self.assertIn("se/se%d.win32.scd" % scenes.BANK, mine_sounds.TRACK_BANKS)
        self.assertNotIn("se/se%d.win32.scd" % scenes.BANK, mine_sounds.RUNTIME_BANKS, "eight of its 509, not all")

    def test_they_get_to_his_section(self):
        from gmod import sounddata
        ids = [1000 * scenes.BANK + c for c in scenes.CUES["saix"]]
        table = {"se/se%d.win32.scd#%d" % (scenes.BANK, scenes.CUES["saix"][0]): {}, "se/se322.win32.scd#3": {}}
        got = sounddata.boss_section({"bank": 322, "voice": "x", "se": ids, "trig": {}}, table, lambda k: k)["se"]
        self.assertEqual(got, {322003: "se/se322.win32.scd#3", ids[0]: "se/se%d.win32.scd#%d" % (scenes.BANK, scenes.CUES["saix"][0])}, "one without a clip: silent")


class Cubes(unittest.TestCase):
    def folder(self, **files):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        for rel, raw in files.items():
            p = os.path.join(t.name, "kh2_first", *rel.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(raw)
        return t.name

    class Src:
        def __init__(self):
            self.own, self.effects, self.blobs = {}, {}, []

        def add(self, b):
            self.blobs.append(b)
            return len(self.blobs) - 1

    def add(self, kh2):
        src, said = self.Src(), []
        return src, scenefx.add(src, kh2, said.append), said

    def test_at_the_middle_and_at_size_one(self):
        kh2 = self.folder(**{"original/" + scenes.CUBES: cube_file(), "original/" + ppprec.COMMON: made.dpd([])})
        src, push, said = self.add(kh2)
        plain = ppp.Pax(cube_file((0, 0, 0), (1, 1, 1)))
        want = ppp.Player(plain.effect(0), element=plain.element(0)).frame()
        got = scenefx.play(cube_file())[1][0]
        self.assertEqual([r.tolist() for _s, r in got], [r.tolist() for _s, r in want])
        self.assertEqual((list(src.own), src.effects[scenes.FX_NAME][1], len(push)), ([scenes.FX_NAME], len(push), len(push)))
        self.assertEqual((len(src.blobs), len(said)), (1, 1))

    def test_another_ones_file_will_do_and_none_is_one_line(self):
        other = scenes.files("larxene")[3]
        self.assertIsNotNone(self.add(self.folder(**{"original/" + other: cube_file(), "original/" + ppprec.COMMON: made.dpd([])}))[1])
        for files in ({}, {"original/" + scenes.CUBES: b"PAX_"}, {"original/" + scenes.CUBES: cube_file()}):
            src, push, said = self.add(self.folder(**files))
            self.assertEqual((push, src.own, len(said)), (None, {}, 1))
            self.assertIn("WARNING fx: no cubes", said[0])

    def test_the_hd_picture_is_found_by_what_is_on_it(self):
        """the files' numbers are not the order in which the pages lie in the effect file (DATA: the first two are the other way round)"""
        bank = [made_page(100, 7), made_page(200, 8)]
        pics = [ppprec.dds32(*ppp.picture((t.tbp, t.cbp, 32, 32), bank)) for t in bank]
        kh2 = self.folder(**{"remastered/x.pax/-0.dds": pics[1], "remastered/x.pax/-1.dds": pics[0], "remastered/x.pax/-2.dds": b"DDS no picture"})
        self.assertEqual([scenefx.same_picture(kh2, "x.pax", (t.tbp, t.cbp, 32, 32), bank) for t in bank], pics)
        self.assertIsNone(scenefx.same_picture(kh2, "y.pax", (100, 7, 32, 32), bank))
        self.assertIsNone(scenefx.same_picture(kh2, "x.pax", (100, 7, 64, 32), bank + [made_page(100, 7)]), "another shape of page")


class made_page:
    """a page of 32 x 32 with its left (even number) or upper half white"""
    x = y = 0
    w = h = 32

    def __init__(self, tbp, cbp):
        self.tbp, self.cbp = tbp, cbp
        self.pixels = bytes(int((i % 32 if cbp % 2 else i // 32) < 16) for i in range(32 * 32))

    def colours(self):
        import numpy as np
        return np.array([[0, 0, 0, 255], [255, 255, 255, 255]], np.uint8)


class Pack(unittest.TestCase):
    def test_one_pack_for_all_of_them(self):
        """gen/fxdrive.lua: element 250 of each boss whose table has it, in a pack of its own; without the files the bosses' packs are as they were"""
        import test_gmod_fxdata as t
        for there in (True, False):
            with tempfile.TemporaryDirectory() as d:
                fr = t.form_effects()
                one = [f for n, f in fr.items() if n.startswith("final.")][0]
                fr.update({"bex160.3": one, "bex400.1": one})
                bake = t.make_bake(os.path.join(d, "bake"), fr)
                for b, el in (("saix", {"3": {"total": 8}, "250": {"total": 8}}), ("larxene", {"1": {"total": 8}})):
                    p = os.path.join(bake, "out", "boss", b)
                    os.makedirs(p)
                    with open(os.path.join(p, b + ".json"), "w") as f:
                        json.dump({"fx": {"el": el}}, f)
                files = {"original/" + ppprec.COMMON: made.dpd([])}
                if there:
                    files["original/" + scenes.CUBES] = cube_file()
                _r, gen, msgs = t.run_build(bake, d, kh2=Cubes.folder(self, **files))
                ix = t.read_index(gen)
                self.assertEqual(ix["boss"]["saix"]["el"].get("250"), scenes.FX_NAME if there else None, msgs)
                self.assertNotIn("250", ix["boss"]["larxene"]["el"])
                self.assertEqual(ix["pack_of"].get(scenes.FX_NAME), scenes.FX_PACK if there else None)
                self.assertEqual(scenes.FX_PACK in ix["packs"], there)
                self.assertEqual(sum("no cubes" in m for m in msgs), int(not there))


@unittest.skipUnless(REAL, "GMODSORA_SCENES_KH2 is not set")
class Real(unittest.TestCase):
    def find(self, rel):
        got = glob.glob(os.path.join(REAL, "*", "original", *rel.split("/")))
        if not got:
            return None
        with open(got[0], "rb") as f:
            return f.read()

    def test_the_four(self):
        apart = {"saix": 700, "xaldin": 600, "xigbar": 600, "larxene": 389.88}
        turn = {"saix": (210, 230, 2.314), "xaldin": (270, 370, 1.864), "xigbar": (210, 366, 1.162), "larxene": (270, 360, 1.0)}
        for n in scenes.ROWS:
            base = self.find("obj/%s.mset" % roster.mset(roster.BOSSES[n]))
            (got, mset), said = quiet(scenes.bake, n, self.find, base)
            self.assertEqual(said, [], n)
            a, b = got["arrive"], got["leave"]
            self.assertAlmostEqual(a["apart"], apart[n], 1)
            self.assertEqual((a["len"], b["len"]), (500, 438 if n == "larxene" else 440))
            self.assertEqual((a["him"][1][0], a["sora"][1][0], round(a["fx"][3], 3)), turn[n])
            self.assertEqual(([s[0] for s in a["seen"]], [s for s in b["seen"]][-1]), ([0, 124], [304, 1]))
            self.assertEqual((a["seen"][0][1], a["fx"][0], b["fx"][0], a["mark"], a["apart"]), (1, 40, 220, b["mark"], b["apart"]))
            self.assertEqual(kh2bin.bar(mset)[:-2], kh2bin.bar(base))
            self.assertEqual([t["se"] for t in (a, b)], [[0, 1000 * scenes.BANK + c] for c in scenes.CUES[n]])
            for t, key in ((a, -1), (b, 0)):   # the arrival's last picture, the farewell's first: Sora near, the boss far, both before the camera (FOOTAGE sx_ap 152, 583)
                c = [ch[key][2] for ch in t["shots"][0][2]]
                x, z, deg = t["mark"]
                look = (c[3] - c[0], c[5] - c[2])
                ahead = [(px - c[0]) * look[0] + (pz - c[2]) * look[1] for px, pz in ((x, z), (x + t["apart"] * math.sin(math.radians(deg)), z + t["apart"] * math.cos(math.radians(deg))))]
                self.assertTrue(0 < ahead[0] < ahead[1], (n, key, ahead))

    def test_the_cubes(self):
        said = []
        src = Cubes.Src()
        self.assertEqual(len(scenefx.add(src, REAL, said.append)), 180)
        self.assertEqual((src.effects[scenes.FX_NAME][1], len(src.blobs), len(said)), (180, 8, 1))


if __name__ == "__main__":
    unittest.main()
