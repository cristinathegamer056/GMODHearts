"""The moving things of an area (builder/arena/bgobj.py reads, builder/town/objects.py turns them into Garry's Mod's axes): made-up ones. No KH2 data."""
import contextlib
import io
import json
import math
import os
import struct
import subprocess
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import objfix as ofix   # noqa: E402
import townfix as fix   # noqa: E402
from arena import bgobj   # noqa: E402
from gmod import huddata   # noqa: E402
from town import areas, bake, objects, picture   # noqa: E402
import devpaths   # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
LUAJIT = next((p for p in (os.path.join(d, "tools", "luajit", "bin", "luajit.exe") for d in (REPO, devpaths.ROOT)) if os.path.isfile(p)), None)
K = 2.54
G = np.array([[0, 0, -1], [-1, 0, 0], [0, 1, 0]]) / K                   # a model's x, y up, z -> Garry's Mod
PIC = np.full((128, 128, 3), 70, np.uint8)
HOLE = np.dstack([PIC, np.full((128, 128), 255, np.uint8)])
HOLE[:20, :20, 3] = 0
CART = ofix.model([(0, [(ofix.flat(-50, -100, 50, 100, 20), [0])])])
CLOTH = ofix.model([(0, [(ofix.cloth(100, 200), [1, 2])])], [ofix.BONE, (0, (1, 1, 1), (0, 0, 0), (0, 0, 0)), (1, (1, 1, 1), (0, 0, 0), (0, -200, 0))])
HERMITE = [(2, 0, 0, 0, 0), (2, 100, 50, 2, 1), (0, 200, 80, 0, 0), (1, 300, 30, 0, 0), (1, 400, 0, 0, 0)]
STILL = ofix.motion([], 400)
SOLID, CLEAR = 1 << 20, 3 | 3 << 20   # the bits of a piece: a solid one, a see-through one


def rot(axis, a):
    c, s = math.cos(a), math.sin(a)
    m = np.eye(3)
    i, j = (axis + 1) % 3, (axis + 2) % 3
    m[i, i], m[i, j], m[j, i], m[j, j] = c, -s, s, c
    return m


def curve(rows, t):
    """as KH2 has it: kind of the key before: 0 holds, 1 a line, 2 Hermite with slopes a GFR"""
    k = max([i for i, r in enumerate(rows) if r[1] <= t] or [0])
    if k + 1 == len(rows):
        return rows[k][2]
    (kind, t0, a, _, out), (_, t1, b, into, _) = rows[k], rows[k + 1]
    s, d = (t - t0) / (t1 - t0), t1 - t0
    if kind < 2:
        return a + (b - a) * s * kind
    return (2 * s ** 3 - 3 * s * s + 1) * a + (s ** 3 - 2 * s * s + s) * d * out + (3 * s * s - 2 * s ** 3) * b + (s ** 3 - s * s) * d * into


def kh2_bone(v):
    """nine numbers (size, turn, place) in KH2's axes -> 4 x 4: size, then turned about x, y, z, then moved"""
    m = np.eye(4)
    m[:3, :3] = rot(2, v[5]) @ rot(1, v[4]) @ rot(0, v[3]) @ np.diag(v[:3])
    m[:3, 3] = v[6:]
    return m


def our_bone(v):
    """the table's: size, then turned about Y, Z, X, then moved"""
    m = np.eye(4)
    m[:3, :3] = rot(0, v[3]) @ rot(2, v[5]) @ rot(1, v[4]) @ np.diag(v[:3])
    m[:3, 3] = v[6:]
    return m


def ours(thing, t, bone):
    b = thing["bones"][bone]
    v = list(b["rest"])
    for ch, flat in b["curves"]:
        v[ch - 1] = curve([flat[i:i + 5] for i in range(0, len(flat), 5)], t)
    m = our_bone(v)
    return (ours(thing, t, b["parent"]) if b["parent"] >= 0 else our_bone(thing["at"])) @ m


def read(things, rows, on=()):
    said = []
    got = objects.read(gf.bar(ofix.parts(things, rows)), on, said.append)
    return got, said


class Reader(unittest.TestCase):
    def test_corners_hang_on_their_bones(self):
        m = bgobj.model(CLOTH)
        (p,), bones = m.pieces, m.bones
        self.assertEqual(p.tex, 0)
        self.assertEqual(sorted({(tuple(q), b) for q, b in zip(p.pos.reshape(-1, 3).tolist(), p.bone.reshape(-1).tolist())}),
                         [((0, -200, 0), 2), ((0, 0, 0), 1), ((100, -200, 0), 2), ((100, 0, 0), 1)])
        self.assertEqual([b.parent for b in bones], [-1, 0, 1])
        self.assertEqual(bones[2].rest, (1, 1, 1, 0, 0, 0, 0, -200, 0))

    def test_motion(self):
        m = bgobj.motion(ofix.motion([(0, 6, HERMITE), (1, 4, ofix.line((0, 1), (400, 2)))], 400, [(1, 7, 5)], 2), 2)
        self.assertEqual((m.length, m.pose, sorted(m.curves)), (400, {(1, 7): 5}, [(0, 6), (1, 4)]))
        self.assertEqual(m.curves[0, 6], [tuple(map(float, k)) for k in HERMITE])

    def test_a_curve_s_ways_before_and_after_its_keys(self):
        """two bits each beside the channel (DATA: map/tt40.map has some). They say nothing while the keys reach over the whole round"""
        m = bgobj.motion(ofix.motion([(0, 3 | 0x50, ofix.line((0, 0), (9, 1)))], 9), 1)
        self.assertEqual(list(m.curves), [(0, 3)])

    def test_see_through_pieces(self):
        """EXE: bit 0 the see-through pass, 21 only there, 22 to 26 the picture's movement, 27 added light, 28 takes light away"""
        flat = [(ofix.flat(0, 0, 9, 9), [0])]
        m = bgobj.model(ofix.model([(0, flat)] * 4, attr=[SOLID, CLEAR, CLEAR | 1 << 27 | 1 << 16, CLEAR | 8 << 22]))
        self.assertEqual([(p.clear, p.add, p.scroll) for p in m.pieces], [(False, False, 0), (True, False, 0), (True, True, 0), (True, False, 12 - 4)])
        for bad in (SOLID | 1, CLEAR | 1 << 28):                              # in both passes; takes light away: none in the town
            with self.assertRaises(ValueError):
                bgobj.model(ofix.model([(0, flat)], attr=bad))

    def test_places(self):
        (a, b) = bgobj.places(ofix.places(ofix.at(1, 2, 3, .5, (-1, 1, 1), 4, 2, 1, 20), ofix.at()))
        self.assertEqual(a, ((1, 2, 3), (0, .5, 0), (-1, 1, 1), 4, 2, 1, 40, 0))       # its start: frames of 1/30 s, here GFR
        self.assertEqual(b.model, 0)

    def test_what_is_unknown_is_refused(self):
        for bad in (b"x", ofix.model([(0, [(ofix.flat(0, 0, 9, 9), [0])])], kind=2), ofix.model([(0, [(ofix.flat(0, 0, 9, 9), [1])])]),
                    ofix.model([(0, [(ofix.cloth(9, 9, mixed=1), [0, 0])])]), ofix.model([(0, [(ofix.cloth(9, 9), [0])])]),
                    ofix.model([(0, [(ofix.flat(0, 0, 9, 9), [0])])], attr=1), ofix.model([(0, [(ofix.flat(0, 0, 9, 9), [0])])], [(0,) + ofix.BONE[1:]]), CART[:-40]):
            with self.assertRaises((ValueError, IndexError, struct.error)):
                bgobj.model(bad)
        two = ofix.line((0, 0), (9, 1))
        for bad in (b"x", ofix.motion([(0, 9, two)], 9), ofix.motion([(0, 6 | 0x40, two)], 10), ofix.motion([(0, 6 | 0x10, ofix.line((1, 0), (9, 1)))], 9), ofix.motion([(2, 6, two)], 9), ofix.motion([(0, 6, [(3, 0, 0, 0, 0)])], 9),
                    ofix.motion([(0, 6, two)], 0), ofix.motion([(0, 6, two)], 9, kind=1), ofix.motion([(0, 6, two)], 9, constraints=1), ofix.motion([(0, 6, two)], 9, bones=2),
                    ofix.motion([(0, 6, ofix.line((0, 0), (0, 1)))], 9), ofix.motion([(0, 6, ofix.line((0, 0), (9, math.nan)))], 9), ofix.motion([(0, 6, two)], 9)[:-20]):
            with self.assertRaises((ValueError, IndexError, struct.error)):
                bgobj.motion(bad, 1)


class Axes(unittest.TestCase):
    def test_one_bone_with_a_curve_of_each_kind(self):
        ways = [(0, ch, [(2, 0, a, 0, .001), (2, 200, b, .002, .002), (1, 300, a, 0, 0), (0, 400, a, 0, 0)]) for ch, (a, b) in enumerate(
            ((1, 2), (1, .5), (1, 3), (.1, 1), (.2, 2), (-.3, .4), (5, 900), (100200, 100900), (-70, 30)))]
        place = ofix.at(10, 100000, 30, .7, (-1, 1, 1))
        ((model,), (thing,)), said = read([(CART, gf.tim([PIC]), [ofix.motion(ways, 400)])], [place])
        self.assertEqual((said, thing["length"], thing["start"], thing["model"]), ([], 400, 0, 0))
        (x, y, z), (_, yaw, _), size, *_ = place
        world = kh2_bone([*size, 0, -yaw, 0, x, -y, -z])                 # the file's places count y and z the other way round than a model
        local = np.array([[7, 9, 11, 1], [0, 0, 0, 1], [-50, 20, 100, 1]], float).T
        for t in (0, 77, 200, 250, 399):
            v = [curve(ways[k][2], t) for k in range(9)]
            want = G @ (world @ kh2_bone(v) @ local)[:3]
            got = (ours(thing, t, 0) @ np.vstack([G @ local[:3], np.ones(3)]))[:3]
            np.testing.assert_allclose(got, want, atol=.02)

    def test_two_bones(self):
        turn = [(2, 0, .1, 0, 0), (2, 100, -.1, 0, 0), (2, 200, .1, 0, 0)]
        ((model,), (thing,)), said = read([(CLOTH, gf.tim([PIC]), [ofix.motion([(1, 3, turn), (2, 5, turn)], 200, [(2, 7, -200)], 3)])], [ofix.at(0, -900, 40, start=30)])
        self.assertEqual((said, thing["start"], [b["parent"] for b in thing["bones"]]), ([], 60, [-1, 0, 1]))
        (l,) = model["lists"]
        self.assertEqual(sorted(set(l["on"])), [1, 2])
        t = 40
        a = curve(turn, t)
        want = G @ (kh2_bone([1, 1, 1, 0, 0, 0, 0, 900, -40]) @ kh2_bone([1, 1, 1, a, 0, 0, 0, 0, 0]) @ kh2_bone([1, 1, 1, 0, 0, a, 0, -200, 0]) @ np.array([100, -200, 0, 1]))[:3]
        k = next(i for i, b in enumerate(l["on"]) if b == 2 and l["tris"][9 * i + 1] < -1)
        np.testing.assert_allclose((ours(thing, t, 2) @ np.array([*l["tris"][9 * k:9 * k + 3], 1]))[:3], want, atol=.001)

    def test_corners(self):
        ((model,), _), _ = read([(CART, gf.tim([PIC]), [STILL])], [ofix.at()])
        (l,) = model["lists"]
        self.assertEqual((l["bone"], l["tex"], "on" in l), (0, 0, False))
        t = np.array(l["tris"]).reshape(-1, 9)
        np.testing.assert_allclose([t[:, :3].min(0), t[:, :3].max(0)], [[-100 / K, -50 / K, 20 / K], [100 / K, 50 / K, 20 / K]], atol=1e-3)
        self.assertEqual(set(map(tuple, t[:, 5:].tolist())), {(64, 64, 64, 128)})      # as KH2 has them: picture.py turns them


@unittest.skipIf(LUAJIT is None, "no luajit (tools/Get-LuaJit.ps1)")
class Game(unittest.TestCase):
    def test_the_game_reckons_the_same(self):
        """core/townobj.lua against KH2's own order in KH2's own axes: all channels at once, a bone on a bone, a turned and mirrored place"""
        rng = np.random.default_rng(4)
        ways = [(b, ch, [(k, t, float(rng.uniform(.5, 2)), *map(float, rng.uniform(-.01, .01, 2))) for k, t in ((2, 0), (1, 90), (2, 200), (0, 300), (2, 400))]) for b in (0, 1) for ch in range(9)]
        model = ofix.model([(0, [(ofix.cloth(100, 200), [0, 1])])], [ofix.BONE, (0,) + ofix.BONE[1:]])
        place = ofix.at(10, 1000, 30, .7, (-1, 1, 1))
        (_, (thing,)), said = read([(model, gf.tim([PIC]), [ofix.motion(ways, 400, bones=2)])], [place])
        self.assertEqual(said, [])
        thing = dict(thing, bones=[dict(b, parent=b["parent"] + 1) for b in thing["bones"]])
        code = """package.path = '%s/addon/kh2sora/lua/?.lua;' .. package.path
            local T, o = require('kh2sora.core.townobj'), %s
            for _, t in ipairs({0, 50, 120, 250, 333}) do io.write(table.concat({T.point(T.bones(o, t)[2], 1, 2, 3)}, ' '), '\\n') end""" % (REPO.replace("\\", "/"), huddata.lua(thing))
        r = subprocess.run([LUAJIT, "-e", code], capture_output=True, text=True)
        self.assertEqual(r.stderr, "")
        got = [[float(x) for x in l.split()] for l in r.stdout.splitlines()]
        local = np.append(np.linalg.inv(G) @ [1, 2, 3], 1)
        for row, t in zip(got, (0, 50, 120, 250, 333), strict=True):
            a, b = ([curve(w[2], t) for w in ways[9 * k:9 * k + 9]] for k in (0, 1))
            want = G @ (kh2_bone([-1, 1, 1, 0, -.7, 0, 10, -1000, -30]) @ kh2_bone(a) @ kh2_bone(b) @ local)[:3]
            np.testing.assert_allclose(row, want, atol=.001)


class Which(unittest.TestCase):
    """an object stands in the area when its group is on (0 always): the same numbers as the story scripts' mask"""
    def test_groups(self):
        rows = [ofix.at(group=0), ofix.at(group=2, x=100), ofix.at(group=5, x=200)]
        for on, n in (((), 1), ((1, 2), 2), ((5,), 2)):
            (_, things), said = read([(CART, gf.tim([PIC]), [STILL])], rows, on)
            self.assertEqual((len(things), said), (n, []))

    def test_each_place_names_its_motion(self):
        slow, fast = (ofix.motion([(0, 6, ofix.line((0, 0), (n, 254)))], n) for n in (400, 100))
        (models, things), _ = read([(CART, gf.tim([PIC]), [slow, fast])], [ofix.at(motion=0), ofix.at(motion=1, size=(-1, 1, 1)), ofix.at(motion=-1)])
        self.assertEqual((len(models), [t["length"] for t in things], [len(t["bones"][0]["curves"]) for t in things]), (1, [400, 100, 0], [1, 1, 0]))

    def test_without_a_motion_it_stands(self):
        """as KH2: no motion file, or none of that number (EXE)"""
        (_, things), said = read([(CART, gf.tim([PIC]), []), (CART, gf.tim([PIC]), [STILL])], [ofix.at(), ofix.at(model=1, motion=4)])
        self.assertEqual(([t["length"] for t in things], said), ([0, 0], []))

    def test_an_empty_motion_part(self):
        """DATA map/tt18.map, tt22, tt27, tt28: a part without a byte, and places that name no motion"""
        rows = ofix.parts([(CART, gf.tim([PIC]), [])], [ofix.at(motion=-1)]) + [(30, b"BOB", b"")]
        said = []
        _, things = objects.read(gf.bar(rows), (), said.append)
        self.assertEqual(([t["length"] for t in things], said), ([0], []))

    def test_lists_in_kh2_s_order(self):
        """solid ones by their picture, the see-through ones after them, one after the other as the file has them: only neighbours are one list"""
        def flat(y):
            return [(ofix.flat(0, 0, 9, 9, y), [0])]
        m = ofix.model([(1, flat(1)), (0, flat(2)), (0, flat(3)), (1, flat(4)), (0, flat(5)), (0, flat(6))], attr=[CLEAR, SOLID, CLEAR, CLEAR, SOLID, CLEAR])
        (models, _), said = read([(m, gf.tim([PIC, PIC]), [])], [ofix.at(motion=-1)])
        self.assertEqual([(l["tex"], l["clear"], len(l["tris"]) // 27) for l in models[0]["lists"]],
                         [(0, False, 4), (1, True, 2), (0, True, 2), (1, True, 2), (0, True, 2)], said)

    def test_the_colour_of_its_place(self):
        """a place with bit 1 has the area's colour that a figure there would have (EXE): one more model where the colours differ"""
        asked = []

        def colour(at):
            asked.append(at)
            return {0: (64, 128, 255), 9: (128, 128, 128), 18: (64, 128, 255)}[int(at[0])]
        rows = [ofix.at(x=x, look=2, motion=-1) for x in (0, 9, 18)] + [ofix.at(x=5, motion=-1), ofix.at(x=5, look=1, motion=-1)]
        said = []
        models, things = objects.read(gf.bar(ofix.parts([(CART, gf.tim([PIC]), [])], rows)), (), said.append, colour=colour)
        self.assertEqual((asked, said), ([(0, 0, 0), (9, 0, 0), (18, 0, 0)], []))
        self.assertEqual([t["model"] for t in things], [0, 1, 0, 1, 1])
        self.assertEqual([m["lists"][0]["tris"][5:9] for m in models], [[32, 64, 127.5, 128], [64, 64, 64, 128]])      # KH2's own numbers here: picture.py turns them

    def test_a_broken_one_costs_only_itself(self):
        tim, good = gf.tim([PIC]), (CART, gf.tim([PIC]), [STILL])
        for bad in ((b"x", tim, [STILL]), (CLOTH[:-30], tim, [STILL]), (CART, tim, [ofix.motion([(0, 9, ofix.line((0, 0), (9, 1)))], 9)])):
            (models, things), said = read([good, bad, good], [ofix.at(model=0), ofix.at(model=1), ofix.at(model=2, x=9), ofix.at(model=7)])
            self.assertEqual((len(things), [t["model"] for t in things], len(models), len(said)), (2, [0, 1], 2, 2), said)
            self.assertIn("object 1", said[0])

    def test_a_place_that_cannot_be_read_costs_only_that_place(self):
        """the other places of the same model stay, whichever comes first; the model is in the table once"""
        good, broken = STILL, ofix.motion([(0, 9, ofix.line((0, 0), (9, 1)))], 9)
        for rows in ([1, 0, 0], [0, 1, 0]):
            (models, things), said = read([(CART, gf.tim([PIC]), [good, broken])], [ofix.at(x=100 * i, motion=m) for i, m in enumerate(rows)])
            self.assertEqual((len(models), [t["model"] for t in things], len(said)), (1, [0, 0], 1), said)
        (models, things), said = read([(CART, gf.tim([PIC]), [broken])], [ofix.at(), ofix.at(x=9)])
        self.assertEqual((models, things, len(said)), ([], [], 2))                       # no model that nobody uses

    def test_its_pictures_files_come_after_those_of_frames(self):
        """on the PC the frames of a picture have a file of their own"""
        for frames, first in (((), 2), ((0,), 3), ((0, 1), 4)):
            data = gf.bar([(7, b"MAP", gf.tim([PIC, PIC + 1], frames=frames))] + ofix.parts([(CART, gf.tim([PIC], frames=(0,)), [STILL])] * 2, [ofix.at()]))
            self.assertEqual([o.first for o in bgobj.objects(data)], [first, first + 2])

    def test_none(self):
        self.assertEqual(objects.read(gf.bar([(5, b"x", b"y")]), (), None), ([], []))


ROWS, LISTS, FLAGS = [(0, 0x4001, gf.quad(0, 0, 254, 254))], [[0]], [0]
AREA = areas.Area("t1", "Test Square", "p/original/map/t1.map", "p/original/ard/us/t1.ard", "d/t1.map", "d/t1.ard", (), (0,), (1,))


def area(things, rows):
    """the made-up area with moving things in it"""
    b = fix.with_picture(ROWS, LISTS, FLAGS, [PIC + 1])
    from arena import kh2map
    return gf.bar([(t, n.encode(), p) for t, n, p in kh2map.parts(b)] + ofix.parts(things, rows))


class Picture(unittest.TestCase):
    def test_in_the_picture_s_table(self):
        asked = []
        t = picture.table("t1", area([(CART, gf.tim([PIC, HOLE]), [STILL]), (ofix.model([(1, [(ofix.flat(0, 0, 9, 9), [0])])]), gf.tim([PIC, HOLE]), [STILL])],
                                     [ofix.at(), ofix.at(model=1), ofix.at(model=1, group=1)]), (), lambda n: asked.append(n), moving=(1,))
        o = t["objects"]
        self.assertEqual(([m["lists"][0]["how"] for m in o["models"]], [x["model"] for x in o["things"]]), (["solid", "cut"], [0, 1, 1]))
        self.assertTrue(t["pics"][o["models"][1]["lists"][0]["pic"]]["clear"])
        self.assertEqual(sorted(asked), [0, 1, 2, 5])   # the PC's own are counted on: the area's, the sky's, then object by object

    def test_see_through_ones(self):
        flat = [(ofix.flat(0, 0, 9, 9, colour=(200, 64, 0, 32)), [0])]
        m = ofix.model([(0, flat), (0, flat), (1, flat)], attr=[CLEAR, CLEAR | 1 << 27, CLEAR | 1 << 22])
        t = picture.table("t1", area([(m, gf.tim([PIC, HOLE], [(0, .002)], {1: 0xF}), [])], [ofix.at(motion=-1)]), ())
        a, b, c = t["objects"]["models"][0]["lists"]
        self.assertEqual([(l["how"], l["tris"][5:9], l["bright"]) for l in (a, b, c)], [("alpha", [200, 64, 0, 64], True), ("add", [200, 64, 0, 64], True), ("alpha", [200, 64, 0, 64], True)])
        self.assertEqual((a.get("move"), [round(v, 6) for v in c["move"]]), (None, [0, .002]))
        self.assertEqual(set(a), {"bone", "tris", "pic", "how", "bright"})

    def test_the_area_s_colour_under_it(self):
        """the light face under its place names it: here number 5 (townfix.light: 5, 10, 15)"""
        parts = [(6, "ID_t", fix.coct(fix.room())), (11, "CH_t", fix.coct(fix.room())), (15, "COL_", fix.coct([f + ((5 | 1 << 8),) for f in fix.room()[:1]])), (14, "tt_0", fix.light())]
        number = picture.lights(fix.bar(parts), ())
        self.assertEqual((number((0, -20, 0)), number((9000, 0, 0))), ((5, 10, 15), (0, 0, 0)))                         # no face: the first

    def test_an_area_without_any(self):
        t = picture.table("t1", fix.with_picture(ROWS, LISTS, FLAGS, [PIC]), ())
        self.assertNotIn("objects", t)

    def test_a_picture_that_is_not_there_costs_only_that_object(self):
        said = []
        t = picture.table("t1", area([(ofix.model([(3, [(ofix.flat(0, 0, 9, 9), [0])])]), gf.tim([PIC]), [STILL]), (CART, gf.tim([PIC]), [STILL])], [ofix.at(), ofix.at(model=1)]), (), log=said.append)
        self.assertEqual((len(t["objects"]["models"]), len(t["objects"]["things"]), t["objects"]["things"][0]["model"], len(said)), (1, 1, 0, 1), said)

    def test_a_broken_picture_part_costs_only_that_object(self):
        said, odd = [], struct.pack("<9I", 0, 0, 1, 1, 0, 0, 0, 0, 0).ljust(400, b"\0")        # (it counts one picture and has none)
        t = picture.table("t1", area([(CART, odd, [STILL]), (CART, gf.tim([PIC]), [STILL])], [ofix.at(), ofix.at(model=1)]), (), log=said.append)
        self.assertEqual((len(t.get("objects", {"things": ()})["things"]), len(said)), (1, 1), said)

    def test_the_bake(self):
        with tempfile.TemporaryDirectory() as d:
            for rel, b in ((AREA.map, area([(CART, gf.tim([PIC]), [STILL])], [ofix.at(group=1), ofix.at(model=4)])), (AREA.ard, fix.spawns([(0, 0, 0, 0, 0)]))):
                p = os.path.join(d, "kh2", rel)
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(b)
            said = io.StringIO()
            with contextlib.redirect_stdout(said):
                bake.bake(os.path.join(d, "kh2"), os.path.join(d, "town"), False, (AREA,))
            with open(os.path.join(d, "town", "t1", "picture.json"), encoding="utf-8") as f:
                t = json.load(f)
            self.assertEqual(len(t["objects"]["things"]), 1)
            self.assertIn("1 moving things", said.getvalue())
            self.assertIn("town: t1: a moving thing is left out: ", said.getvalue())
            self.assertTrue(all(os.path.isfile(os.path.join(d, "town", "pics", p["file"])) for p in t["pics"]))


@unittest.skipUnless(os.path.isdir(os.path.join(os.environ.get("GMODSORA_BAKE", ""), "town")), "GMODSORA_BAKE is not set, or a build older than the town")
class Real(unittest.TestCase):
    def test_none_is_left_out(self):
        for key, n in (("tt04", 4), ("tt05", 12)):
            with open(os.path.join(os.environ["GMODSORA_BAKE"], "town", key, "picture.json"), encoding="utf-8") as f:
                self.assertEqual(len(json.load(f)["objects"]["things"]), n)


if __name__ == "__main__":
    unittest.main()
