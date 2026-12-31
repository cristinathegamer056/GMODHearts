"""The rooms of Saix, Xaldin, Xigbar and Larxene beside the older ones: glassbake.bake makes them, gmod/arenadata.py gives each a file of its own; what they share: arena/landbake.py.
Made-up room files only (those of test_arena_<boss>.py).

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_arena_org4.py
"""
import json
import math
import os
import re
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
sys.path.insert(0, HERE)
import glassfix as gf  # noqa: E402
import test_arena_larxene as larxene  # noqa: E402
import test_arena_saix as saix  # noqa: E402
import test_arena_xaldin as xaldin  # noqa: E402
import test_arena_xigbar as xigbar  # noqa: E402
import test_depthsbake as deep  # noqa: E402
from arena import glassbake, landbake, shine  # noqa: E402
from gmod import arenadata  # noqa: E402

NEW = ("saix", "xaldin", "xigbar", "larxene")
ROOMS = {"saix": saix.room, "xaldin": xaldin.room, "xigbar": xigbar.room, "larxene": larxene.data}


def area(corners):
    p = np.array(corners, float)
    n = np.roll(p, -1, 0)
    return (p[:, 1] * n[:, 0] - p[:, 0] * n[:, 1]).sum() / 2


def tree(root):
    out = {}
    for d, _, files in os.walk(root):
        for n in files:
            with open(os.path.join(d, n), "rb") as f:
                out[os.path.relpath(os.path.join(d, n), root).replace(os.sep, "/")] = f.read()
    return out


class Beside(unittest.TestCase):
    def make(self, bad=(), old=True, **rooms):
        """-> glassbake's word, its folder, the addon's folder, the lines of both"""
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        kh2, bake, addon, lines = (os.path.join(t.name, n) for n in ("kh2", "bake", "addon", "x"))
        lines = []
        if old:
            gf.extract(kh2)
            deep.extract(kh2)
        for name, data in rooms.items():
            p = os.path.join(kh2, *glassbake.LANDS[name].MAP.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(b"BAR\x01" if name in bad else data)
        with mock.patch.multiple(glassbake, PIECES=4, RADIUS=141.4, SIDE={"pc": 512, "ps2": 256}, changed=lambda *_: []):
            r = glassbake.bake(kh2, os.path.join(bake, "arena"), ps2=True, log=lines.append)
        made = arenadata.build(bake, addon, log=lines.append)
        return r, made, bake, addon, lines

    def gen(self, addon, name):
        with open(os.path.join(addon, "lua", "kh2sora", "gen", "arena_%s.lua" % name), encoding="ascii") as f:
            return f.read()

    def test_each_has_a_file_of_its_own_and_the_old_rooms_stay_byte_for_byte(self):
        r, made, bake, addon, lines = self.make(**{n: ROOMS[n]() for n in NEW})
        self.assertEqual((r, made), ("ps2", "ok"))
        with open(os.path.join(bake, "arena", "arena.json"), encoding="utf-8") as f:
            self.assertEqual(sorted(json.load(f)), sorted(("v", "roxas", "sephiroth") + NEW))
        _, _, _, before, _ = self.make()
        was, now = tree(before), tree(addon)
        self.assertEqual({k: now.get(k) for k in was}, was)
        self.assertEqual({k for k in now if k not in was and not any(n in k for n in NEW)}, set())
        for n in NEW:
            text = self.gen(addon, n)
            self.assertTrue(re.search(r"^return \{v=1,%s=\{" % n, text, re.M))
            for m in set(re.findall(r'mat="([^"]+)"', text)):
                self.assertIn("materials/%s.vmt" % m, now)
                self.assertTrue(m.startswith("kh2sora/arena/kh2_%s_" % n))
            self.assertEqual(sum("%s's room from the PS2 disc" % n.capitalize() in x for x in lines), 1)
            self.assertEqual(sum(x.startswith("arena: %s ps2" % n) for x in lines), 1)

    def test_a_room_that_fails_costs_only_that_boss_his_room(self):
        for bad in NEW:
            with self.subTest(bad):
                _, made, bake, addon, lines = self.make((bad,), **{n: ROOMS[n]() for n in NEW})
                gen = os.listdir(os.path.join(addon, "lua", "kh2sora", "gen"))
                self.assertEqual((made, sorted(gen)), ("ok", sorted(["arena.lua", "arena_sephiroth.lua"] + ["arena_%s.lua" % n for n in NEW if n != bad])))
                self.assertEqual([x for x in lines if x.startswith(glassbake.TELL) and "Axel" not in x], [x for x in lines if bad.capitalize() + "'s room are missing or cannot be read" in x])
                self.assertFalse([n for n in tree(bake) if bad in n])

    def test_a_file_the_game_has_not_is_one_line_and_costs_only_that_room(self):
        """the fetch runs before every bake: what is not there then, the player's game has not"""
        for gone in NEW:
            with self.subTest(gone):
                r, made, _, addon, lines = self.make(**{n: ROOMS[n]() for n in NEW if n != gone})
                self.assertEqual((r, made, sorted(os.listdir(os.path.join(addon, "lua", "kh2sora", "gen")))),
                                 ("ps2", "ok", sorted(["arena.lua", "arena_sephiroth.lua"] + ["arena_%s.lua" % n for n in NEW if n != gone])))
                self.assertEqual([x for x in lines if gone.capitalize() in x], [glassbake.TELL + "the file of %s's room was not found in your game, so the fight against %s takes place on the "
                                                                                "normal map" % ((gone.capitalize(),) * 2)])

    def test_a_changed_file_that_reads_well_is_used_with_one_line(self):
        with tempfile.TemporaryDirectory() as t:
            for n in NEW:
                p = os.path.join(t, *glassbake.LANDS[n].MAP.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(ROOMS[n]())                                   # (not the lists' bytes)
            lines = []
            self.assertEqual(glassbake.bake(t, os.path.join(t, "o"), True, lines.append), "ps2")
            with open(os.path.join(t, "o", "arena.json"), encoding="utf-8") as f:
                self.assertEqual(sorted(json.load(f)), sorted(("v",) + NEW))
        for n in NEW:
            self.assertEqual([x for x in lines if x.startswith(glassbake.TELL) and n.capitalize() in x],
                             [glassbake.TELL + "your game's files for %s's room are not the ones this was made with (another edition, or a mod); they read well and are used" % n.capitalize()])

    def test_a_pc_picture_that_is_missing_or_broken(self):
        """a room is whole or it is not there; the build goes on with the others"""
        for bad in (None, b"no picture"):
            with self.subTest(bad), tempfile.TemporaryDirectory() as t:
                saix.extract(t, hd=True)
                xaldin.extract(t, xaldin.room(), True)
                p = os.path.join(t, *(glassbake.LANDS["saix"].HD % 1).split("/"))
                os.remove(p)
                if bad:
                    with open(p, "wb") as f:
                        f.write(bad)
                lines = []
                self.assertEqual(glassbake.bake(t, os.path.join(t, "o"), False, lines.append), "pc")
                with open(os.path.join(t, "o", "arena.json"), encoding="utf-8") as f:
                    self.assertEqual(sorted(json.load(f)), ["v", "xaldin"])
                self.assertFalse([n for n in os.listdir(os.path.join(t, "o")) if "saix" in n])
                self.assertEqual([len([x for x in lines if "Saix" in x]), sum("game's files for Saix's room are missing or cannot be read" in x for x in lines)], [1, 1])

    def test_only_one_of_the_new_ones(self):
        r, made, _, addon, _ = self.make(old=False, larxene=ROOMS["larxene"]())
        self.assertEqual((r, made, os.listdir(os.path.join(addon, "lua", "kh2sora", "gen"))), ("ps2", "ok", ["arena_larxene.lua"]))

    def test_an_older_build_leaves_nothing_behind(self):
        _, _, bake, addon, _ = self.make(**{n: ROOMS[n]() for n in NEW})
        p = os.path.join(bake, "arena", "arena.json")
        with open(p, encoding="utf-8") as f:
            j = json.load(f)
        with open(p, "w", encoding="utf-8") as f:
            json.dump({"v": 1, "sephiroth": j["sephiroth"]}, f)
        arenadata.build(bake, addon, log=lambda x: None)
        self.assertEqual({k for k in tree(addon) if "sephiroth" not in k}, set())

    def test_what_is_new_in_them_comes_along(self):
        _, _, _, addon, _ = self.make(**{n: ROOMS[n]() for n in NEW})
        for name, words in (("saix", ("edge={1000,", "cam={", "rock={{", "light={", "moon={35000,0,49600}", "places={boss={0,0,0}", "add=true")),
                            ("xaldin", ("walls={{150,2500},", "camera={from=160,high={{", "dragon={", "places={boss={0,0,400},sora={0,0,50}}")),
                            ("larxene", ("edge={", "places={boss={")),
                            ("xigbar", ("haze={", "scope={", "rock={{"))):
            text = self.gen(addon, name)
            for w in words:
                self.assertIn(w, text, name)

    def test_what_glows_comes_along(self):
        """D-BOSS-478: a word of its own at the layers of the pieces shine.py names; without one all is as before (above)"""
        with mock.patch.object(shine, "room", lambda *a, **k: set(range(99))):
            _, _, _, addon, _ = self.make(saix=ROOMS["saix"](), xigbar=ROOMS["xigbar"]())
        for name in ("saix", "xigbar"):
            self.assertIn("shine=true", self.gen(addon, name), name)
        self.assertNotIn("shine", self.gen(self.make(saix=ROOMS["saix"]())[3], "saix"))

    def test_xigbars_shapes_are_a_list_and_0_is_the_plain_floor(self):
        text = self.gen(self.make(xigbar=ROOMS["xigbar"]())[3], "xigbar")
        rows = re.findall(r'n=(\d),name="(\w+)"', text)
        self.assertEqual(rows, [("0", "plain"), ("1", "holes"), ("2", "beam"), ("3", "strip"), ("4", "square")])
        self.assertIn("shapes={{", text)
        self.assertEqual(len(re.findall(r'part="floor"', text)), 5)         # each has its own floor, with a material
        self.assertNotIn("pic=", text)
        broken = [f for f in xigbar.body() if f[3] != 3 << 8]                # without the strip the others keep their numbers
        rows = re.findall(r'n=(\d),name="(\w+)"', self.gen(self.make(xigbar=xigbar.room(broken))[3], "xigbar"))
        self.assertEqual(rows, [("0", "plain"), ("1", "holes"), ("2", "beam"), ("4", "square")])


class Lists(unittest.TestCase):
    """every file the four rooms read is in the lists, and no other of theirs. Left out: pictures nothing draws (the fetch and the player's disk have no use for them)"""
    WANT = {"saix": ("eh15", 61, (45, 48, 49, 51, 52, 53), "000eh"), "xaldin": ("bb15", 49, (), "000bb"),
            "xigbar": ("eh10", 109, (4, 5, 89, 91, 92, 93, 95, 96, 97), "000eh"), "larxene": ("hb33", 14, (), "000hb")}

    def test_their_files(self):
        def rows(n):
            with open(os.path.join(os.path.dirname(HERE), "arena", n), encoding="utf-8") as f:
                return json.load(f)["files"]
        pc, ps2 = rows("kh2_glass.json"), rows("ps2_glass.json")
        self.assertEqual(tuple(self.WANT), NEW)
        for name, (area, count, out, where) in self.WANT.items():
            with self.subTest(name):
                m = glassbake.LANDS[name]
                self.assertEqual(m.MAP, "kh2_fifth/original/map/%s.map" % area)
                self.assertEqual([r[0] for r in pc if glassbake.AREA[name] in r[0]], [m.MAP] + [m.HD % k for k in range(count) if k not in out])
                self.assertEqual([r[:2] for r in ps2 if glassbake.AREA[name] in r[0]], [[m.MAP, "%s/map/jp/%s.map" % (where, area)]])


class Shared(unittest.TestCase):
    def test_only_the_pictures_that_are_drawn_are_read(self):
        """the PC's lists leave the others out: one that is asked for all the same would cost the whole room"""
        for name in NEW:
            with self.subTest(name), tempfile.TemporaryDirectory() as t:
                m, asked, real = glassbake.LANDS[name], set(), landbake.Pictures.image
                p = os.path.join(t, *m.MAP.split("/"))
                os.makedirs(os.path.dirname(p))
                data = ROOMS[name]()
                if name == "xigbar":                                      # piece 6 is of a group that is not shown: a picture of its own
                    four = [*xigbar.pictures(), xigbar.plain(1, 2, 3)]
                    with mock.patch.object(xigbar, "pictures", lambda: four):
                        data = xigbar.room(pieces=[(3, *q[1:]) if k == 6 else q for k, q in enumerate(xigbar.PIECES)])
                with open(p, "wb") as f:
                    f.write(data)
                with mock.patch.object(landbake.Pictures, "image", lambda s, key: asked.add(key) or real(s, key)), \
                        mock.patch.object(landbake.Pictures, "use", autospec=True, side_effect=landbake.Pictures.use) as use:
                    m.bake(t, t, True, self.fail)
                self.assertEqual(asked, {l["pic"] for c in use.call_args_list for l in c.args[1]})

    def test_hits(self):
        ends = landbake.line([(100, 300), (100, -300), (-50, -300), (-50, 300)])
        np.testing.assert_allclose(landbake.hits(ends, [0, math.pi / 2, math.pi, 1.5 * math.pi]), [300, 100, 300, 50])
        with self.assertRaisesRegex(ValueError, "gap"):
            landbake.hits(ends[1:2], [0])
        self.assertEqual(landbake.hits(ends[1:2], [0, math.pi], math.inf).tolist(), [math.inf, 300])
        self.assertEqual(len(landbake.around(ends)), 72)

    def test_outline(self):
        """what one can reach from the middle: also round a corner that hides it; walls cross, go on behind one another, come twice, end in the open"""
        box = [((-100, 100), (100, 100)), ((100, 120), (100, -100)), ((130, -100), (-100, -100)), ((-100, -100), (-100, 100))]
        niche = [((60, 100), (60, 200)), ((60, 200), (-60, 200)), ((-60, 200), (-60, 100))]
        door = [((-100, 100), (-60, 100)), ((100, 100), (60, 100))]
        got = landbake.outline(box + box[:2])
        self.assertEqual({tuple(p) for p in landbake.straight(got).tolist()}, {(100, 100), (-100, 100), (-100, -100), (100, -100)})
        got = landbake.straight(landbake.outline(box[1:] + door + niche)).tolist()
        self.assertEqual(len(got), 8)
        self.assertIn([60, 200], got)                                     # (nobody sees it from the middle: 60 / 100 is flatter than 60 / 200)
        self.assertAlmostEqual(area(got), 200 * 200 + 120 * 100)          # and + = counterclockwise from above
        for free in (((0, 50), (20, 50)), ((-100, 0), (-50, 0))):         # the line cannot say it: better none than one that a fighter walks through
            with self.assertRaisesRegex(ValueError, "stands free"):
                landbake.outline(box + [free])
        for gap in (box[1:], box[1:] + door, []):
            with self.assertRaisesRegex(ValueError, "gap"):
                landbake.outline(gap)

    def test_swept(self):
        """a face from above, as far as it lies between two heights; a level one is none"""
        lean = np.array([(0, 0, 10), (50, 0, 10), (50, 100, 60), (0, 100, 60)], float)
        s = landbake.swept([lean, lean * (1, 0, 1)], 20, 40)
        self.assertEqual((s[..., 0].min(), s[..., 0].max(), s[..., 1].min(), s[..., 1].max(), len(s)), (0, 50, 20, 30, 4))
        self.assertEqual(landbake.swept([lean], 200, 300).shape, (0, 2, 2))
        up = landbake.swept([np.array([(0, 0, 10), (50, 0, 10), (50, 100, 10), (0, 100, 10)], float)], 20, 40)
        self.assertEqual(up.tolist(), [[[0, 10], [50, 10]]])

    def test_fewer_corners_only_ever_cut_into_the_room(self):
        w = np.arange(24) * math.pi / 12
        star = np.stack([np.sin(w), np.cos(w)], -1) * np.where(np.arange(24) % 3 == 0, 260, 300)[:, None]
        for n in (20, 14, 9):
            got, most = landbake.fewer(star, n)
            self.assertLessEqual(len(got), n)
            self.assertTrue(0 < most < 80, most)
            self.assertLess(area(got), area(star))
            sides = landbake.line(got)
            for t in np.linspace(0, 1, 9):
                for p in sides[:, 0] + (sides[:, 1] - sides[:, 0]) * t:
                    self.assertGreaterEqual(landbake.hits(landbake.line(star), [math.atan2(*p)])[0] + 1e-6, math.hypot(*p))
        got, most = landbake.fewer(star, 24)
        self.assertEqual((got.tolist(), most), (star.tolist(), 0))

    def test_optional(self):
        row, lines = {}, []
        landbake.optional(row, "Saix", (("one", lambda: {"a": 1}), ("two", lambda: {}["x"]), ("three", lambda: {"b": 2})), lines.append)
        self.assertEqual((row, lines), ({"a": 1, "b": 2}, ["arena: Saix's room without two (KeyError: 'x')"]))

    def test_pictures_that_fail_leave_nothing(self):
        with tempfile.TemporaryDirectory() as out:
            p = landbake.Pictures(saix.room(), "", out, True, "x", "none/%d")
            rows = p.use([{"pic": ("MAP", 1), "solid": False}, {"pic": ("MAP", 0), "solid": True}])
            self.assertEqual(([l["pic"] for l in rows], [r["cut"] for r in p.rows], len(os.listdir(out))), ([0, 1], [False, False], 2))
            with self.assertRaises(IndexError):
                p.use([{"pic": ("MAP", 2), "solid": True}, {"pic": ("MAP", 9), "solid": True}])
            self.assertEqual((len(p.rows), sorted(os.listdir(out))), (2, ["x_0.png", "x_1.png"]))
            self.assertEqual(p.use([{"pic": ("MAP", 1), "solid": True}])[0]["pic"], 0)
            self.assertTrue(p.rows[0]["cut"])                             # now something solid has its holes


if __name__ == "__main__":
    unittest.main()
