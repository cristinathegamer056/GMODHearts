"""Saix's room, Addled Impasse: builder/arena/saixroom.py (its walls' edge with the pit in it, the rail that stops attacks, its layers). A made-up room file only.

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_arena_saix.py
With the player's own files (never in git): GMODSORA_SAIX_KH2 = an extract with kh2_fifth/original/map/eh15.map (+ its remastered pictures);
GMODSORA_SAIX_PS2 = the same from the disc.
"""
import math
import os
import struct
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
sys.path.insert(0, HERE)
import glassfix as gf  # noqa: E402
import test_depthsbake as other  # noqa: E402
import townfix as tf  # noqa: E402
from PIL import Image  # noqa: E402
from arena import depthsbake, landbake, saixroom  # noqa: E402

MX, MZ = saixroom.MIDDLE
SHADE, SOLID, CLEAR, ADD, MOVES = 0x4000, 0x4001, 0x4101, 0x4141, 1 << 1
BODY, RAIL, HIGH = 0x172, 0x82, 0x1F2
CAMERA = 0x3F0
GREY = (128, 128, 128, 128)


def wall(x0, z0, x1, z1, top=500.0, foot=20.0, flag=HIGH, group=0, look=1):
    """an upright face; x, z in KH2's axes from the middle (x to the right, z ahead)"""
    n = np.array([-(z1 - z0), 0, x1 - x0], float) * look
    return ([(MX + x0, foot, MZ + z0), (MX + x1, foot, MZ + z1), (MX + x1, -top, MZ + z1), (MX + x0, -top, MZ + z0)], tuple(n / np.linalg.norm(n)), flag, group << 8)


def body(pit=True, gate=62):
    """a square of 1,000 cm with a hole behind on the right that only the wall of group 62 shuts; behind it a way 2,000 long. The pit's front is 700 behind the middle"""
    out = [wall(-1000, 1000, 1000, 1000, look=-1), wall(-1000, -1000, -1000, 1000, look=-1), wall(1000, -1000, 1000, 1000),
           wall(-1000, -1000, 500, -1000), wall(500, -1000, 500, -2000), wall(1000, -1000, 1000, -2000, look=-1), wall(500, -2000, 1000, -2000),
           wall(500, -1000, 1000, -1000, flag=0x972, group=gate), wall(-300, 0, 300, 0, group=12)]
    if pit:
        out += [wall(-400, -700, 400, -700, top=2690, foot=90, flag=BODY), wall(-400, -720, 400, -720, top=170, flag=RAIL),
                wall(-400, -1000, -400, -700, foot=90, flag=BODY), wall(400, -1000, 400, -700, foot=90, flag=BODY, look=-1)]
    return out


def flat(x0, z0, x1, z1, y, colour=GREY):
    """a level square; x0 .. in the model's axes round the middle (its z is the other way round)"""
    return gf.packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)],
                     [(MX + x0, y, -MZ + z0), (MX + x1, y, -MZ + z0), (MX + x0, y, -MZ + z1), (MX + x1, y, -MZ + z1)], [colour] * 4)


def plain(*c):
    return np.full((gf.SIZE, gf.SIZE, len(c)), c, np.uint8)


def pictures():
    """0 the floor, 1 with a see-through half, 2 thin glass"""
    holes = plain(40, 60, 90, 255)
    holes[64:, :, 3] = 0
    return [plain(10, 20, 30), holes, plain(90, 90, 90, 100)]


PIECES = [(2, CLEAR & ~1, flat(-500, -500, 500, 500, 0.0, (128, 128, 128, 64))),        # 0 the sheet on the floor: takes shadows
          (0, SOLID, flat(-500, -500, 500, 500, -5.0)),                                  # 1 the solid floor under it: takes none
          (0, SHADE, flat(500, -500, 900, 500, 0.0, (100, 90, 80, 128))),                # 2 floor without a sheet
          (1, SOLID, flat(-100, -100, 100, 100, -300.0)),                                # 3 pipes under the sheet
          (2, CLEAR, flat(-900, -900, 900, -800, 300.0)),                                # 4 a window
          (0, SOLID, flat(-20000, 9000, 20000, 60000, -9000.0)),                         # 5 the city
          (1, ADD | 2 << 1, flat(-90, -9000, 90, -90000, 900.0)),                        # 6 the moon's beam
          (0, SOLID, flat(-50, -9000, 50, -9100, 900.0))]                                # 7 what is there after the fight only


def room(faces=None, pieces=None, lists=((0, 1, 2, 3, 4), (5,), (6,), (7,)), camera=None, tim=None):
    own = [(4, "MAP", tf.model(pieces or PIECES, lists)), (7, "MAP", tim or gf.tim(pictures(), [(0.001, 0.0), (0.0, 0.004)])),
           (5, "eh_1", tf.doct([0, 6 << 8, 11 << 8, 12 << 8])), (6, "ID_e", tf.coct(faces or body())),
           (11, "CH_e", tf.coct(camera or [f for f in body() if f[2] != 0x972 and f[3] == 0 and f[2] != RAIL])),
           (15, "COL_", tf.coct([([(MX, 0, MZ), (MX + 500, 0, MZ), (MX, 0, MZ - 500)], (0, -1, 0), 1, 0, 1), ([(MX, 0, MZ), (MX + 500, 0, MZ), (MX, 0, MZ - 500)], (0, -1, 0), 1, 12 << 8, 2)])),
           (4, "SK0", gf.model([(0, 0x1401, flat(-90000, -90000, 90000, 90000, 50000.0))])), (7, "SK0", gf.tim([plain(200, 100, 50)])), (14, "eh_1", tf.light())]
    return tf.bar(own)


def extract(root, data=None, hd=False):
    p = os.path.join(root, *saixroom.MAP.split("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(room() if data is None else data)
    if hd:                                                             # the PC's files: twice as large
        d = os.path.join(root, *(saixroom.HD % 0).split("/")[:-1])
        os.makedirs(d, exist_ok=True)
        for k, a in enumerate(pictures() + [plain(200, 100, 50)]):
            a = np.dstack([a, np.full(a.shape[:2], 255, np.uint8)]) if a.shape[2] == 3 else a
            with open(os.path.join(d, "-%d.dds" % k), "wb") as f:
                f.write(other.dds(np.repeat(np.repeat(a, 2, 0), 2, 1)))
    return root


class Temp(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.root = t.name

    def bake(self, data=None, ps2=True):
        out, lines = os.path.join(self.root, "o"), []
        os.makedirs(out, exist_ok=True)
        return saixroom.bake(extract(self.root, data, not ps2), out, ps2, lines.append), out, lines


class Edge(Temp):
    def test_the_pits_front_is_a_part_of_the_edge(self):
        """from his place: ahead, left, behind, right; the invisible wall on the rim counts, though it hangs over the floor's own height"""
        e, _, lines = self.bake()
        self.assertEqual(([e["edge"][k] for k in (0, 18, 36, 54)], lines), ([1000, 1000, 700, 1000], []))
        self.assertAlmostEqual(e["edge"][34], 700 / math.cos(math.radians(10)), delta=0.06)
        self.assertEqual((e["middle"], e["r"], len(e["edge"])), ([MX, MZ], round(max(e["edge"])), 72))
        self.assertEqual(self.bake(room(body(pit=False)))[0]["edge"][36], 1000)

    def test_the_way_back_is_shut_for_bodies_and_open_for_the_eye(self):
        e, _, _ = self.bake()
        k = 43                                                         # 215 degrees to the left = behind on the right
        self.assertAlmostEqual(e["edge"][k], 1000 / math.cos(math.radians(35)), delta=0.06)
        self.assertAlmostEqual(e["cam"][k], 1000 / math.sin(math.radians(35)), delta=0.06)
        with_gate_off, _, _ = self.bake(room(body(gate=12)))           # a group that is not there in this fight
        self.assertAlmostEqual(with_gate_off["edge"][k], e["cam"][k], delta=0.06)

    def test_the_rail_stops_attacks_and_the_wall_on_the_rim_does_not(self):
        rock = [np.array(f).reshape(-1, 3) for f in self.bake()[0]["rock"]]
        behind = [p for p in rock if set(p[:, 2]) <= {-700, -720}]
        self.assertEqual([(p[:, 2].min(), p[:, 1].max()) for p in behind], [(-720, 170)])
        self.assertEqual([p for p in rock if p[:, 2].max() == 0], [])  # (group 12)
        a, b = behind[0][1] - behind[0][0], behind[0][2] - behind[0][0]
        self.assertGreater(a[0] * b[1] - a[1] * b[0], 0)               # its open side looks ahead, to the fighters (left, up, ahead)

    def test_no_rock_from_the_way_back(self):
        rock = [np.array(f).reshape(-1, 3) for f in self.bake()[0]["rock"]]
        self.assertFalse([p for p in rock if p[:, 2].max() <= -2000])
        self.assertEqual(len([p for p in rock if p[:, 2].min() == -2000]), 2)   # the way's side walls begin at the edge

    def test_past_the_edge(self):
        square = [other.corner(100, k) for k in range(72)]
        got = saixroom._past(square, np.array([(0, 0), (99, 0), (150, 0), (0, -130), (-140, -130), (99, 99)], float))
        np.testing.assert_allclose(got, [0, 0, 50, 30, 50, 0], atol=0.01)

    def test_the_exact_walls(self):
        """corners, not directions: the pit's rim to its ends, and who is close to a wall is close to this line"""
        e, _, _ = self.bake()
        got = [tuple(p) for p in e["walls"]]
        self.assertEqual(sorted(got), sorted([(1000, 1000), (1000, -1000), (-1000, -1000), (-1000, 1000), (400, -700), (400, -1000), (-400, -700), (-400, -1000)]))
        rim = body(pit=False) + [wall(-1000, -400, -400, -700, flag=BODY), wall(-400, -700, 400, -700, top=2690, foot=90, flag=BODY), wall(400, -700, 1000, -400, flag=BODY)]
        e, _, lines = self.bake(room(rim))
        self.assertEqual(sorted(map(tuple, e["walls"])), sorted([(1000, 1000), (1000, -400), (400, -700), (-400, -700), (-1000, -400), (-1000, 1000)]))
        self.assertEqual((e["r"], lines), (round(math.hypot(1000, 1000)), []))     # the ring reaches round the farthest corner

    def test_the_cameras_two_lines(self):
        """the rail leans toward the room up to RAIL; over it the eye may go on to the pit's rim. A pipe that leans in higher up counts at every height; the way back is open as far as WAY"""
        lean = ([(MX - 1000, 10, MZ - 640), (MX + 1000, 10, MZ - 640), (MX + 1000, -130, MZ - 780), (MX - 1000, -130, MZ - 780)], (0, -0.7071, 0.7071), CAMERA, 0)
        rim = wall(-1000, -780, 1000, -780, top=2690, foot=-130, flag=CAMERA)
        pipe = ([(MX - 1000, -300, MZ + 200), (MX - 1000, -300, MZ + 400), (MX - 900, -500, MZ + 400), (MX - 900, -500, MZ + 200)], (0.8944, 0.4472, 0), CAMERA, 0)
        cover = [([(MX - 1000, -300, MZ + z), (MX - 900, -500, MZ + z), (MX - 1000, -500, MZ + z)], (0, 0, 1 if z == 200 else -1), CAMERA, 0) for z in (200, 400)]
        e, _, lines = self.bake(room(camera=body(pit=False)[:4] + [f for f in body(pit=False)[4:7]] + [lean, rim, pipe, *cover]))
        c = e["camera"]
        self.assertEqual((c["from"], lines), (saixroom.RAIL, []))
        low, high = (np.array(c[k], float) for k in ("low", "high"))
        self.assertEqual((low[:, 1].min(), high[:, 1].min()), (-710, -780))         # (the lean one 60 cm over the floor)
        for q in (low, high):
            self.assertEqual(sorted(q[(q[:, 1] > 100) & (q[:, 1] < 500)].tolist()), [[900, 200], [900, 400], [1000, 200], [1000, 400]])
            self.assertLessEqual(len(q), saixroom.CORNERS + 8)

    def test_a_gap_in_the_exact_lines_costs_only_them(self):
        """a changed room: a ray in 72 may miss a gap; then it is as before, with the 72 distances"""
        rows = [wall(-1000, 1000, 960, 1000, look=-1)] + body()[1:]
        e, _, lines = self.bake(room(rows))
        self.assertEqual(("walls" in e, len(e["edge"]), e["r"], len(lines)), (False, 72, round(max(e["edge"])), 1))
        self.assertIn("without its exact walls", lines[0])

    def test_a_gap_is_no_room(self):
        with self.assertRaisesRegex(ValueError, "gap"):
            self.bake(room(body()[1:]))


class Layers(Temp):
    def test_parts_and_their_order(self):
        e, _, lines = self.bake()
        got = [(l["part"], l["solid"], l["add"], l["shade"], len(l["tris"]) // 27) for l in e["layers"]]
        self.assertEqual(sorted(got), sorted([("sky", True, False, False, 2), ("far", True, False, False, 2), ("far", False, True, False, 2), ("floor", True, False, False, 2),
                                              ("floor", True, False, True, 2), ("floor", False, False, True, 2), ("near", True, False, False, 2), ("near", False, False, False, 2)]))
        order = [(saixroom.PARTS.index(p), not s) for p, s, _, _, _ in got]
        self.assertEqual((order, lines), (sorted(order), []))          # solid before see-through in each part; what the fight does not have is not there
        self.assertTrue(all(set(l) == {"pic", "part", "solid", "add", "shade", "u", "v", "tris"} for l in e["layers"]))

    def test_axes_colours_and_movement(self):
        e, _, _ = self.bake()
        f = next(np.array(l["tris"], float).reshape(-1, 9) for l in e["layers"] if l["part"] == "floor" and l["solid"] and l["shade"])
        self.assertEqual((f[:, 0].min(), f[:, 0].max(), set(f[:, 1]), f[:, 2].min(), f[:, 2].max()), (-900, -500, {0}, -500, 500))   # the model's x is to the right
        self.assertEqual(set(map(tuple, f[:, 5:])), {(100, 90, 80, 255)})
        beam = next(l for l in e["layers"] if l["add"])
        self.assertEqual((beam["u"], beam["v"]), (0, 0.004))
        self.assertGreater(np.array(beam["tris"], float).reshape(-1, 9)[:, 2].min(), 0)   # the moon is ahead: the model's z backwards
        sheet = next(l for l in e["layers"] if l["part"] == "floor" and not l["solid"])
        self.assertEqual(set(np.array(sheet["tris"]).reshape(-1, 9)[:, 8]), {128})

    def test_pictures(self):
        e, out, _ = self.bake()
        self.assertEqual([(p["pic"], p["cut"], p["clear"]) for p in e["pics"]], [("saix_0.png", False, False), ("saix_1.png", True, True), ("saix_2.png", False, True), ("saix_3.png", False, False)])
        self.assertEqual(np.asarray(Image.open(os.path.join(out, "saix_0.png")))[0, 0].tolist(), [10, 20, 30])
        e, out, _ = self.bake(ps2=False)
        self.assertEqual((e["source"], [p["pic"] for p in e["pics"]]), ("pc", ["saix_%d.dds" % k for k in range(4)]))
        with open(os.path.join(out, "saix_1.dds"), "rb") as f, open(os.path.join(self.root, *(saixroom.HD % 1).split("/")), "rb") as g:
            self.assertEqual(f.read(), g.read())                       # KH2's own blocks

    def test_a_picture_with_more_than_a_whole_alpha(self):
        """D-BOSS-525: 128 = once in the file, and the swirls in his windows have up to 247. The PC's own file of such a picture has the same numbers, any other one twice as many.
        So the picture keeps them (255 = twice) and the corners have what is missing: picture x corner is KH2's again. Only where nothing is lost at the corners, and nothing solid has it"""
        loud = plain(90, 90, 90, 200)
        loud[64:, :, 3] = 60
        def bake(ps2, corner=38, pieces=PIECES, big=1):
            data = room(pieces=[(t, f, flat(-900, -900, 900, -800, 300.0, (128, 128, 128, corner)) if (t, f) == (2, CLEAR) else p) for t, f, p in pieces], tim=gf.tim(pictures()[:2] + [loud], [(0.001, 0.0), (0.0, 0.004)], loud={2}))
            out = os.path.join(self.root, "loud")
            os.makedirs(out, exist_ok=True)
            root = extract(self.root, data, True)
            with open(os.path.join(root, *(saixroom.HD % 2).split("/")), "wb") as f:
                a = loud.copy()
                a[..., 3] = np.minimum(a[..., 3].astype(int) * big, 255)
                f.write(other.dds(np.repeat(np.repeat(a, 2, 0), 2, 1)))
            e = saixroom.bake(root, out, ps2, lambda *_: None)
            l = next(l for l in e["layers"] if l["part"] == "near" and not l["solid"])
            name = e["pics"][l["pic"]]["pic"]
            with Image.open(os.path.join(out, name)) as p:
                a = np.asarray(p.convert("RGBA"))[..., 3]
            return set(np.array(l["tris"]).reshape(-1, 9)[:, 8]), int(a[2, 2]), int(a[-3, 2])
        self.assertEqual(bake(True), ({151}, 200, 60))                  # 38 of 128, twice more or less: 38 x 255 / 128 x 255 / 128
        self.assertEqual(bake(False), ({151}, 200, 60))
        self.assertEqual(bake(True, 100), ({199}, 255, 119))            # it would not go into the corner: as before
        self.assertEqual(bake(False, big=2), ({76}, 255, 120))          # a PC file that is doubled all the same: as it is
        solid = PIECES[:3] + [(2, SOLID, PIECES[3][2])] + PIECES[4:]
        self.assertEqual(bake(True, pieces=solid), ({76}, 255, 119))

    def test_a_thin_solid_picture_has_no_holes(self):
        """the lamp: solid, and its picture's alpha nowhere under HOLES"""
        e, _, _ = self.bake(room(pieces=PIECES[:3] + [(2, SOLID, PIECES[3][2])] + PIECES[4:]))
        self.assertEqual([p["cut"] for p in e["pics"]], [False, False, False, False])

    def test_places_and_colours(self):
        e, _, _ = self.bake()
        self.assertEqual(e["places"], {"boss": [0, 0, 0], "sora": [0, 0, 50 - MZ], "friends": [[100, 0, -50 - MZ], [-100, 0, -50 - MZ]]})
        self.assertEqual(e["moon"], [35000, 0, 50000 - MZ])
        self.assertEqual((e["light"]["colours"], len(e["light"]["faces"]), e["light"]["faces"][0][0]), ([[0, 0, 0, 128], [1, 2, 3, 128]], 1, 1))
        p = np.array(e["light"]["faces"][0][1:]).reshape(3, 3)
        self.assertEqual(sorted(map(tuple, p.tolist())), [(-500, 0, 0), (0, 0, -500), (0, 0, 0)])

    def test_what_is_not_his_room(self):
        for bad in (b"BAR\x01", room()[:3000], room(lists=((3, 4), (5,), (6,), (0, 1, 2, 7)))):
            with self.assertRaises((ValueError, struct.error, IndexError, KeyError)):
                saixroom.bake(extract(self.root, bad), self.root, True)

    def test_the_cameras_own_faces(self):
        """D-BOSS-600: face by face, as the file has them, open side round to the left; not those of a group that is not there, nor what no eye gets to, nor one without a size"""
        eye = [f for f in body() if f[2] != 0x972 and f[3] == 0 and f[2] != RAIL]
        far = wall(-1000, 9000, 1000, 9000, flag=CAMERA)
        line = ([(MX, 0, MZ), (MX + 100, 0, MZ), (MX + 200, 0, MZ)], (0, 0, -1), CAMERA, 0)
        gone = (*wall(-500, 500, 500, 500, flag=CAMERA)[:3], 12 << 8)
        e, _, lines = self.bake(room(camera=eye + [far, line, gone]))
        self.assertEqual((len(e["mesh"]), lines), (len(eye), []))
        for q in e["mesh"]:
            self.assertIn(len(q), (9, 12))
            p = np.reshape(q, (-1, 3))
            self.assertLessEqual(p[:, (0, 2)].max(), 1000)

    def test_the_cameras_walls_cost_only_themselves(self):
        e, _, lines = self.bake(room(camera=body()[:2]))
        self.assertEqual(("cam" in e, len(lines), len(e["edge"])), (False, 1, 72))


class Real(unittest.TestCase):
    """his own files: only what the plan and the study say of them"""
    def look(self, name, ps2):
        root = os.environ.get(name)
        if not root or not os.path.isfile(os.path.join(root, *saixroom.MAP.split("/"))):
            self.skipTest("%s: no room file" % name)
        with tempfile.TemporaryDirectory() as out:
            lines = []
            e = saixroom.bake(root, out, ps2, lines.append)
        self.assertEqual((lines, len(e["edge"]), "cam" in e, "light" in e), ([], 72, True, True))
        self.assertTrue(1050 <= min(e["edge"]) <= 1110)                # DATA: the free circle is 1,085; the 72 rays meet no corner of it
        self.assertAlmostEqual(e["edge"][36], 1100, delta=5)           # the pit, 700 cm from (0, 0)
        self.lines(root, e)
        self.assertEqual({l["part"] for l in e["layers"]}, set(saixroom.PARTS))
        self.assertTrue(any(l["add"] for l in e["layers"]))            # the moon's beam (FOOTAGE: the green line)
        return e

    def lines(self, root, e):
        """the exact lines against every collision face of the file: none stands inside them, and they lie on one everywhere (but where the camera's were made simpler: SLACK)"""
        def inside(q, p):
            a, b = q, np.roll(q, -1, 0)
            with np.errstate(divide="ignore", invalid="ignore"):
                x = a[:, 0] + (p[:, None, 1] - a[:, 1]) * (b[:, 0] - a[:, 0]) / (b[:, 1] - a[:, 1])
            return (((a[:, 1] > p[:, None, 1]) != (b[:, 1] > p[:, None, 1])) & (p[:, None, 0] < x)).sum(1) % 2 == 1

        def far(p, s):
            d = s[:, 1] - s[:, 0]
            t = np.clip(((p[:, None] - s[:, 0]) * d).sum(-1) / (d * d).sum(-1), 0, 1)
            return np.hypot(*np.moveaxis(p[:, None] - s[:, 0] - d * t[..., None], -1, 0)).min(1)

        def along(s):
            return np.concatenate([a + (b - a) * np.linspace(0, 1, max(2, int(np.hypot(*(b - a)) / 5)))[:, None] for a, b in s])
        with open(os.path.join(root, *saixroom.MAP.split("/")), "rb") as f:
            data = f.read()
        self.assertEqual((len(e["walls"]), e["r"]), (36, 1870))
        for line, part, bit, heights, slack in ((e["walls"], 6, depthsbake.BODY, (5, 30, 60, 90, 120), 0.6), (e["camera"]["low"], 11, 0, (60, 90, 131, 200, 260, 340, 420, 519), saixroom.SLACK),
                                                (e["camera"]["high"], 11, 0, (131, 160, 200, 260, 300, 340, 380, 420, 480, 519), saixroom.SLACK)):
            q, sides = np.array(line, float), landbake.line(line)
            cut = [landbake.level(saixroom._polys(data, part, bit), h) for h in heights]
            for h, s in zip(heights, cut):
                p = along(s)
                p = p[inside(q, p)]
                self.assertLess(far(p, sides).max() if len(p) else 0, 0.6, (part, h))
            on = along(sides)
            on = on[on[:, 1] > saixroom.SHUT[0][1] + 1]
            # each place of the line has a face at one of the heights (the lean ones between two of them: swept over all)
            faces = np.concatenate([landbake.swept(saixroom._polys(data, part, bit), heights[0], heights[-1])] + cut)
            self.assertLess(far(on, faces).max(), slack + 0.6, part)

    def test_pc(self):
        self.look("GMODSORA_SAIX_KH2", False)

    def test_disc(self):
        self.look("GMODSORA_SAIX_PS2", True)


if __name__ == "__main__":
    unittest.main()
