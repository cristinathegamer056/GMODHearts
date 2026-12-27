"""Sephiroth's room, The Dark Depths: builder/arena/depthsbake.py (its cliffs' edge, its layers, sky and cogs), its place beside the other rooms (glassbake.bake)
and in gen/arena.lua (builder/gmod/arenadata.py). A made-up room file only.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_depthsbake.py
With the player's own files (never in git): GMODSORA_GLASS_KH2 = an extract with kh2_fifth/original/map/hb01.map (+ its remastered pictures);
GMODSORA_GLASS_PS2 = the same from the disc.
"""
import json
import math
import os
import re
import struct
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, HERE)
import glassfix as gf  # noqa: E402
import objfix as ofix  # noqa: E402
import townfix as tf  # noqa: E402
from PIL import Image  # noqa: E402
from arena import depthsbake, dxt, glassbake, roombake  # noqa: E402
from gmod import arenadata  # noqa: E402

MX, MZ = depthsbake.MIDDLE
FLAG = 0x4001                       # no shadow, order 16
SHADE, CLEAR, MOVES = 0x4000, 0x4101, 1 << 1
GREY = (128, 128, 128, 128)
BODY, CAMERA = 0x172, 0x803F1


def wall(x0, z0, x1, z1, top, foot=100.0, flag=BODY, group=0, lean=0.0):
    """an upright face round the middle, from `top` cm over the floor to `foot` under it; its normal looks where it likes: only its height counts"""
    n = np.array([-(z1 - z0), lean, x1 - x0], float)
    return ([(MX + x0, foot, MZ + z0), (MX + x1, foot, MZ + z1), (MX + x1, -top, MZ + z1), (MX + x0, -top, MZ + z0)], tuple(n / np.linalg.norm(n)), flag, group)


def square(r, **k):
    k.setdefault("top", 500.0)
    return [wall(-r, -r, r, -r, **k), wall(r, -r, r, r, **k), wall(r, r, -r, r, **k), wall(-r, r, -r, -r, **k)]


def body():
    """a square of 1,000 cm, one side of it (KH2's x = +600, so on the RIGHT of who looks from Sora to him) nearer; and what is no edge"""
    return square(1000.0) + [
        wall(600, -1000, 600, 1000, 500.0),
        wall(-300, -300, 300, -300, 500.0, foot=-70.0),      # ends over the floor
        wall(-300, 300, 300, 300, 50.0),                     # a low step
        wall(-300, -200, 300, -200, 500.0, group=1 << 8),         # of a group that is not there in his fight
        wall(-300, 200, 300, 200, 500.0, flag=0x82),         # stops blades, not bodies
        ([(MX - 9000, 0, MZ - 9000), (MX + 9000, 0, MZ - 9000), (MX + 9000, 0, MZ + 9000), (MX - 9000, 0, MZ + 9000)], (0, -1, 0), 0x3F1, 0)]


def flat(x0, z0, x1, z1, y, colour=GREY):
    """a level square; x0 .. in the model's axes round the middle (its z is the other way round)"""
    return gf.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)],
                     [(MX + x0, y, -MZ + z0), (MX + x1, y, -MZ + z0), (MX + x0, y, -MZ + z1), (MX + x1, y, -MZ + z1)], [colour] * 4)


def plain(*c):
    return np.full((gf.SIZE, gf.SIZE, len(c)), c, np.uint8)


def pictures():
    """0 the floor, 1 rock with a see-through lower half"""
    rock = plain(40, 60, 90, 255)
    rock[64:, :, 3] = 0
    return [plain(10, 20, 30), rock]


PIECES = [(0, SHADE, flat(-100, 100, 300, 500, 0.0, (100, 90, 80, 128))),                     # 0 the floor
          (1, CLEAR, flat(-100, -100, 100, 100, 40.0, (128, 128, 128, 64))),                   # 1 see-through, before the solid ones in the file
          (1, FLAG, flat(1000, 1000, 2000, 2000, 300.0)),                                      # 2 rock, near
          (0, FLAG | MOVES, flat(-50000, 9000, 50000, 90000, -900.0)),                         # 3 far land that moves
          (0, FLAG, flat(-500, -500, 500, 500, 10.0)),                                         # 4 of another group: the army
          (0, FLAG, flat(200, 200, 600, 9000, 20.0)),                                          # 5 begins near, ends far
          (0, FLAG, flat(0, 0, 1, 1, 7.0))]                                                    # 6 of group 62


def cog(*at, motion=0):
    return ofix.at(*at, motion=motion)


def cog_motion(turn, gfr=1800.0, size=1.0):
    return ofix.motion([(0, 5, ofix.line((0, 0), (gfr, turn)))], int(gfr), pose=[(0, k, size) for k in range(3)])


def cogs(motions=None, places=None, attr=0):
    upright = ofix.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], [(-50, -50, 0), (50, -50, 0), (-50, 50, 0), (50, 50, 0)], [ofix.GREY] * 4, [4])
    return ofix.model([(0, [(upright, [0])])], attr=attr), motions or [cog_motion(-2 * math.pi), cog_motion(2 * math.pi, 1200.0, 0.5)], \
        places or ofix.places(cog(MX + 30, -2000, MZ + 54000), cog(MX - 40, -2100, MZ + 54000, motion=1))


def room(faces=None, camera=None, pieces=None, things="cogs", lists=((0, 1, 2, 3, 5), (4,), (6,)), sky=True, light=True):
    own = [(4, "MAP", tf.model(pieces or PIECES, lists)), (7, "MAP", gf.tim(pictures(), [(0.001, 0.0)])),
           (5, "hb_0", tf.doct([0, 1 << 8, 62 << 8])), (6, "ID_h", tf.coct(faces or body())), (11, "CH_h", tf.coct(camera or square(1500.0, flag=CAMERA)))]
    if light:
        own += [(14, "hb_0", tf.light()), (15, "COL_", tf.coct([([(MX, 2700, MZ), (MX + 500, 2700, MZ), (MX, 2700, MZ - 500)], (0, -1, 0), 1, 0, 2)]))]
    if sky:
        own += [(4, "SK0", gf.model([(0, 0x1801 | MOVES | 0x100, flat(-70000, 60000, 70000, 60001, 9000.0, (128, 128, 128, 0))),       # order 6, before the dome in the file
                                     (0, 0x1401, flat(-90000, -90000, 90000, 90000, 50000.0))])), (7, "SK0", gf.tim([plain(200, 100, 50)], [(0.0005, 0.0)]))]
    if things:
        m, motions, places = cogs() if things == "cogs" else things
        own += [(21, "out", places), (4, "BOB", m), (7, "BOB", gf.tim([plain(180, 40, 30, 255)])), (30, "BOB", tf.bar([(9, "hb_2", x) for x in motions]))]
    return tf.bar(own)


def dds(a):
    """a DXT5 .dds with all its smaller copies"""
    h, w = a.shape[:2]
    n = max(h, w).bit_length()
    body = b"".join(dxt.dxt5(np.pad(x, ((0, -x.shape[0] % 4), (0, -x.shape[1] % 4), (0, 0)), "edge")) for x in (a[::2 ** k, ::2 ** k] for k in range(n)))
    return b"DDS " + struct.pack("<7I44x", 124, 0xA1007, h, w, w * h, 0, n) + struct.pack("<2I4s5I", 32, 4, b"DXT5", 0, 0, 0, 0, 0) + struct.pack("<5I", 0x400000 | 0x1000 | 8, 0, 0, 0, 0) + body


def extract(root, data=None, hd=False):
    p = os.path.join(root, *depthsbake.MAP.split("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(room() if data is None else data)
    if hd:                                                             # the PC's files: twice as large, a little lighter
        d = os.path.join(root, *(depthsbake.HD % 0).split("/")[:-1])
        os.makedirs(d, exist_ok=True)
        for k, a in enumerate(pictures() + [plain(200, 100, 50), plain(180, 40, 30, 255)]):
            a = np.dstack([a, np.full(a.shape[:2], 255, np.uint8)]) if a.shape[2] == 3 else a.copy()
            a[..., :3] += 5
            with open(os.path.join(d, "-%d.dds" % k), "wb") as f:
                f.write(dds(np.repeat(np.repeat(a, 2, 0), 2, 1)))
    return root


class Temp(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.root = t.name

    def bake(self, data=None, ps2=True):
        out, lines = os.path.join(self.root, "o"), []
        os.makedirs(out, exist_ok=True)
        return depthsbake.bake(extract(self.root, data, not ps2), out, ps2, lines.append), out, lines


def corner(r, k):
    """a square's distance in direction k of 72"""
    a = math.radians(5 * k)
    return r / max(abs(math.sin(a)), abs(math.cos(a)))


class Edge(Temp):
    def test_a_square_room_gives_exact_distances(self):
        got = depthsbake.reach(depthsbake.faces(tf.coct(square(1000.0))), depthsbake.BODY)
        self.assertEqual(len(got), 72)
        np.testing.assert_allclose(got, [corner(1000, k) for k in range(72)], atol=0.06)

    def test_it_begins_ahead_and_turns_to_the_left_and_only_walls_down_to_the_floor_count(self):
        got = depthsbake.reach(depthsbake.faces(tf.coct(body())), depthsbake.BODY)
        self.assertEqual([got[0], got[18], got[36], got[54]], [1000, 1000, 1000, 600])   # ahead, left, behind, right

    def test_a_room_with_a_gap_has_no_edge(self):
        with self.assertRaisesRegex(ValueError, "gap"):
            depthsbake.reach(depthsbake.faces(tf.coct(square(1000.0)[:3])), depthsbake.BODY)

    def test_a_face_without_a_plane_is_passed_over(self):
        line = ([(0, 0, 0)] * 3, (0, 0, 0), BODY, 0)                    # DATA hb01.map has some
        self.assertEqual(len(depthsbake.faces(tf.coct(square(1000.0) + [line]))), 4)

    def test_in_the_entry(self):
        e, _, _ = self.bake()
        self.assertEqual((e["edge"][0], e["edge"][54], e["cam"][0], e["middle"], len(e["cam"])), (1000, 600, 1500, [MX, MZ], 72))
        self.assertEqual(e["r"], round(max(e["edge"])))

    def test_the_rock_that_stops_attacks(self):
        """upright faces with bit 0x80 that rise over the ground, within 30 m: corners as left, up, ahead; counterclockwise from their open side"""
        behind = lambda **k: wall(-1000, -1200, 1000, -1200, 900.0, **dict({"flag": 0x1F2}, **k))   # noqa: E731
        low = ([(MX, 50, MZ), (MX + 100, 50, MZ), (MX, 10, MZ)], (0, 0, 1), 0x1F2, 0)
        flat_ = ([(MX, -50, MZ), (MX + 100, -50, MZ), (MX, -50, MZ + 100)], (0, -1, 0), 0x1F2, 0)
        far = [wall(-100, 3100, 100, 3100, 900.0, flag=0x1F2)]
        e, _, lines = self.bake(room(faces=body() + [behind(), behind(group=1 << 8), low, flat_] + far))
        self.assertEqual((len(e["rock"]), lines), (2, []))               # (body()'s wall for blades and the rock behind)
        r = np.array(e["rock"][1]).reshape(-1, 3)
        self.assertEqual((set(r[:, 2]), r[:, 1].min(), r[:, 1].max(), r[:, 0].min(), r[:, 0].max()), ({-1200}, -100, 900, -1000, 1000))
        n = np.cross(r[1][[2, 0, 1]] - r[0][[2, 0, 1]], r[2][[2, 0, 1]] - r[0][[2, 0, 1]])   # ahead, left, up
        self.assertGreater(n[0], 0)                                      # wall()'s normal there: ahead, to the arena
        e, _, lines = self.bake(room(faces=square(1000.0)))
        self.assertEqual((e["rock"], lines), ([], []))
        e, _, lines = self.bake(room(camera=square(1500.0, flag=CAMERA)[:2]))         # the camera's wall costs only itself
        self.assertEqual(("cam" in e, len(e["edge"]), len(lines)), (False, 72, 1))


class Layers(Temp):
    def setUp(self):
        super().setUp()
        self.e, self.out, self.lines = self.bake()

    def rows(self, l):
        return np.array(l["tris"], float).reshape(-1, 9)

    def test_parts_order_and_groups(self):
        got = [(l["part"], l["solid"], l["shade"], len(l["tris"]) // 27, l["u"]) for l in self.e["layers"]]
        self.assertEqual(got, [("sky", True, False, 2, 0), ("sky", False, False, 2, 0.0005), ("far", True, False, 2, 0.001), ("floor", True, True, 2, 0),
                               ("near", True, False, 2, 0), ("near", True, False, 4, 0), ("near", False, False, 2, 0)])   # (4 = the piece that begins near + group 62; the army is not there)
        self.assertEqual(self.lines, [])

    def test_axes_and_colours(self):
        """the model's x is KH2's right, its y up, its z KH2's backwards; the room's: left, up, ahead, from the middle on"""
        f = self.rows(next(l for l in self.e["layers"] if l["part"] == "floor"))
        self.assertEqual((f[:, 0].min(), f[:, 0].max(), set(f[:, 1]), f[:, 2].min(), f[:, 2].max()), (-300, 100, {0}, -500, -100))
        self.assertEqual(set(map(tuple, f[:, 5:])), {(100, 90, 80, 255)})
        clear = self.rows(self.e["layers"][-1])
        self.assertEqual(set(clear[:, 8]), {128})                        # 64 of 128

    def test_pictures(self):
        im = lambda k: np.asarray(Image.open(os.path.join(self.out, self.e["pics"][k]["pic"])))   # noqa: E731
        self.assertEqual([(p["turn"], p["cut"]) for p in self.e["pics"]], [([True, True], False), ([True, True], True), ([True, True], False), ([True, True], False)])
        self.assertEqual((im(0)[0, 0].tolist(), im(1).shape[2], im(2)[0, 0].tolist()), ([10, 20, 30], 4, [200, 100, 50]))

    def test_the_cogs_on_the_castle(self):
        g = self.e["cogs"]
        self.assertEqual([c["at"] for c in g["at"]], [[-30, 2000, 54000], [40, 2100, 54000]])
        self.assertEqual([c["size"] for c in g["at"]], [1, 0.5])
        np.testing.assert_allclose([c["turn"] for c in g["at"]], [-2 * math.pi / 1800, 2 * math.pi / 1200], atol=1e-6)
        self.assertEqual((len(g["tris"]) // 27, set(self.rows(g)[:, 2])), (2, {0}))
        for bad in (cogs(motions=[cog_motion(1.0)]), cogs(motions=[fan_y()] * 2), cogs(attr=1), None):
            with self.subTest(bad=bad is None):
                e, _, lines = self.bake(room(things=bad))
                self.assertEqual(("cogs" in e, len(e["layers"]), len(lines)), (False, 7, 1))

    def test_the_colours_of_who_stands_in_it(self):
        l = self.e["light"]
        self.assertEqual((l["colours"], len(l["faces"])), ([[0, 0, 0, 128], [1, 2, 3, 128], [2, 4, 6, 128]], 1))
        n, *p = l["faces"][0]
        p = np.array(p).reshape(3, 3)                                    # left, up, ahead
        self.assertEqual((n, sorted(map(tuple, p.tolist()))), (2, [(-500, -2700, 0), (0, -2700, -500), (0, -2700, 0)]))
        a, b = p[1] - p[0], p[2] - p[0]
        self.assertGreater(a[2] * b[0] - a[0] * b[2], 0)                 # counterclockwise from above, in the game's axes: ahead, left
        e, _, lines = self.bake(room(light=False))
        self.assertEqual(("light" in e, len(e["layers"]), len(lines)), (False, 7, 1))

    def test_what_is_not_his_room(self):
        for bad in (b"BAR\x01", room()[:3000], room(sky=False), room(faces=square(1000.0)[:2]), room(lists=((1, 2, 3, 5), (0, 4), (6,)))):   # (the last: no floor)
            with self.assertRaises((ValueError, struct.error, IndexError, KeyError)):
                depthsbake.bake(extract(self.root, bad), self.out, True)


def fan_y():
    return ofix.motion([(0, 4, ofix.line((0, 0), (120.0, 3.0)))], 120)


class Pc(Temp):
    def test_kh2s_own_blocks_are_kept(self):
        e, out, _ = self.bake(ps2=False)
        self.assertEqual((e["source"], [p["pic"] for p in e["pics"]]), ("pc", ["sephiroth_%d.dds" % k for k in range(4)]))
        with open(os.path.join(out, "sephiroth_1.dds"), "rb") as f, open(os.path.join(self.root, *(depthsbake.HD % 1).split("/")), "rb") as g:
            self.assertEqual(f.read(), g.read())
        self.assertEqual([p["cut"] for p in e["pics"]], [False, True, False, False])

    def test_a_picture_of_another_kind_is_read_as_a_picture(self):
        extract(self.root, hd=True)
        Image.fromarray(plain(1, 2, 3)).save(os.path.join(self.root, *(depthsbake.HD % 0).split("/")))
        out = os.path.join(self.root, "o")
        os.makedirs(out)
        self.assertEqual(depthsbake.bake(self.root, out)["pics"][0]["pic"], "sephiroth_0.png")


class Beside(Temp):
    def both(self, data=None, ps2=True, there=True):
        kh2, out, lines = os.path.join(self.root, "kh2"), os.path.join(self.root, "bake", "arena"), []
        gf.extract(kh2, hd=None if ps2 else gf.hd_images())
        if there:
            extract(kh2, data, not ps2)
        with mock.patch.multiple(glassbake, PIECES=4, RADIUS=141.4, SIDE={"pc": 512, "ps2": 256}, changed=lambda *_: []):
            r = glassbake.bake(kh2, out, ps2=ps2, log=lines.append)
        with open(os.path.join(out, "arena.json"), encoding="utf-8") as f:
            return r, out, lines, json.load(f)

    def test_his_room_beside_roxas_glass(self):
        r, out, lines, j = self.both()
        self.assertEqual((r, sorted(j)), ("ps2", ["roxas", "sephiroth", "v"]))
        self.assertFalse(any("Sephiroth" in x and x.startswith(glassbake.TELL) for x in lines))
        self.assertTrue(any("Sephiroth's room from the PS2 disc" in x for x in lines))

    def test_it_costs_only_itself(self):
        r, out, lines, j = self.both(b"BAR\x01")
        self.assertEqual((r, sorted(j), [n for n in os.listdir(out) if n.startswith("seph")]), ("ps2", ["roxas", "v"], []))
        self.assertEqual(sum(x.startswith(glassbake.TELL) and "Sephiroth" in x for x in lines), 1)

    def test_each_room_has_its_own_changed_files(self):
        rooms = (glassbake.MAP, roombake.MAP, depthsbake.MAP)
        for m in rooms:
            p = os.path.join(self.root, *m.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(b"changed")
        self.assertEqual([glassbake.changed(self.root, True, n) for n in ("roxas", "axel", "sephiroth")], [[m] for m in rooms])

    def convert(self, ps2):
        self.both(ps2=ps2)
        out, lines = os.path.join(self.root, "addon"), []
        self.assertEqual(arenadata.build(os.path.join(self.root, "bake"), out, log=lines.append), "ok")
        with open(os.path.join(out, "lua", "kh2sora", "gen", "arena_sephiroth.lua"), encoding="ascii") as f, open(os.path.join(out, *arenadata.GEN), encoding="ascii") as g:
            self.assertNotIn("sephiroth", g.read())                      # a fight against the others does not load his
            return os.path.join(out, *arenadata.MATS), f.read(), lines

    def test_a_file_of_his_own_and_it_goes_with_the_old_build(self):
        d, text, _ = self.convert(True)
        self.assertTrue(re.search(r"^return \{v=1,sephiroth=\{", text, re.M))
        out, gen = os.path.join(self.root, "addon"), os.path.join(self.root, "addon", "lua", "kh2sora", "gen")
        with open(os.path.join(self.root, "bake", "arena", "arena.json"), encoding="utf-8") as f:
            j = json.load(f)

        def build(**rows):
            with open(os.path.join(self.root, "bake", "arena", "arena.json"), "w", encoding="utf-8") as f:
                json.dump(dict({"v": 1}, **rows), f)
            return arenadata.build(os.path.join(self.root, "bake"), out, log=lambda x: None), sorted(os.listdir(gen))
        self.assertEqual(build(sephiroth=j["sephiroth"]), ("ok", ["arena_sephiroth.lua"]))
        self.assertEqual(build(roxas=j["roxas"]), ("ok", ["arena.lua"]))
        self.assertFalse([n for n in os.listdir(d) if "sephiroth" in n])

    def test_the_games_table_and_materials(self):
        d, text, lines = self.convert(True)
        his = text[text.index("sephiroth={"):]
        for word in ("edge={1000,", "rock={{", "cam={1500,", "middle={%d,%d}" % (MX, MZ), 'part="sky"', 'part="floor"', "shade=true", "cogs={at={{at={-30,2000,54000},size=1", "light={colours={{0,0,0,128}"):
            self.assertIn(word, his)
        mats = re.findall(r'mat="kh2sora/arena/(\w+)"', his)
        self.assertEqual(sorted(set(mats)), ["kh2_sephiroth_%s" % n for n in ("0_solid", "1_alpha", "1_cut", "2_alpha", "2_solid", "3_solid")])
        for m in set(mats):
            with open(os.path.join(d, m + ".vmt"), encoding="ascii") as f:
                b = f.read()
            self.assertEqual(('"$translucent"' in b, '"$vertexalpha"' in b, '"$alphatest"' in b), (m.endswith("alpha"), m.endswith("alpha"), m.endswith("cut")))
        self.assertTrue(any("arena: sephiroth ps2" in x for x in lines))

    def test_the_pcs_pictures_go_over_as_they_are(self):
        d, _, _ = self.convert(False)
        for n, kind in ((0, "dxt1"), (1, "dxt5"), (3, "dxt1")):
            with open(os.path.join(d, "kh2_sephiroth_%d.vtf" % n), "rb") as f:
                b = f.read()
            self.assertEqual(struct.unpack_from("<I", b, 52)[0], dxt.FORMATS[kind])
        with open(os.path.join(self.root, "bake", "arena", "sephiroth_1.dds"), "rb") as f:
            self.assertTrue(b"" != (blocks := dxt.dds(f.read())[2][0]))
        with open(os.path.join(d, "kh2_sephiroth_1.vtf"), "rb") as f:
            self.assertTrue(f.read().endswith(blocks))


class Real(unittest.TestCase):
    def test_the_room(self):
        got = {}
        for ps2, env in ((False, "GMODSORA_GLASS_KH2"), (True, "GMODSORA_GLASS_PS2")):
            root = os.environ.get(env, "")
            with self.subTest(env):
                if not os.path.isfile(os.path.join(root, *depthsbake.MAP.split("/"))):
                    self.skipTest(env + " not set")
                with tempfile.TemporaryDirectory() as out:
                    lines = []
                    e = got[ps2] = depthsbake.bake(root, out, ps2, lines.append)
                self.assertEqual(lines, [])
                self.assertEqual((len(e["rock"]), sum(len(r) for r in e["rock"])), (89, 79 * 9 + 10 * 12))
                self.assertEqual((round(min(e["edge"])), round(np.mean(e["edge"]))), (1165, 1339))
                self.assertTrue(1520 < max(e["edge"]) <= 1525)
                self.assertEqual((len(e["cogs"]["at"]), sum(len(l["tris"]) // 27 for l in e["layers"] if l["part"] != "sky"), e["cogs"]["at"][0]["at"][2] > 5e4), (3, 8682, True))
        if len(got) == 2:                                                # the same room, but for the pictures
            for e in got.values():
                e.pop("source")
                e["pics"] = [(p["turn"], p["cut"]) for p in e["pics"]]
                e.pop("back")
            self.assertEqual(got[False], got[True])


if __name__ == "__main__":
    unittest.main()
