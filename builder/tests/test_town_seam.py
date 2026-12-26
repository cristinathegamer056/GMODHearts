"""builder/town/seam.py: two areas drawn together, each up to a seam. Made-up lists: a corridor along y, 100 wide and high, from 0 to 200; the first area lies before it, the
second one behind it, its middle at (10.4, 300.3, 0). No KH2 numbers."""
import copy
import os
import sys
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
from gmod import towndata   # noqa: E402
from town import ground, picture, seam   # noqa: E402

AT = np.array((10.4, 300.3, 0.0))
ROW = {"to": "bb", "at": AT.tolist(), "line": [50, 100, 50, 0, 1, 90, 100, -50, 50]}
BACK = {"to": "aa", "at": (-AT).tolist(), "line": [39.6, -200.3, 50, 0, -1, 90, 100, -50, 50]}


def tri(*corners, light=128):
    """corners (x, y, z); light = one, or one a corner"""
    light = light if isinstance(light, (list, tuple)) else [light] * 3
    return [v for (x, y, z), c in zip(corners, light) for v in (x, y, z, x / 64, y / 64, c, c, c, 255)]


def floor(y0, y1, light=128, z=0):
    return tri((0, y0, z), (100, y0, z), (100, y1, z), light=light) + tri((0, y0, z), (100, y1, z), (0, y1, z), light=light)


def lst(tris, how="solid", order=1, cell="q1"):
    return {"pic": 0, "cell": cell, "how": how, "order": order, "tris": tris}


def there(tris):
    t = np.array(tris).reshape(-1, 9)
    t[:, :3] -= AT
    return np.round(t, 4).reshape(-1).tolist()


GROUND = {"body": [["g", 0, -300, 0, 100, -300, 0, 100, 0, 0, 0, 0, 0]]}
ROOM = {"body": [["g", *(v - o for p in ((0, 200, 0), (400, 200, 0), (400, 420, 0), (0, 420, 0)) for v, o in zip(p, (10.4, 300.3, 0)))], ["w", 0, 0, 0, 1, 0, 0, 1, 0, 1]]}
STEPS = [0, 40, 80, 120, 160, 200]


def pair(best=80):
    """the corridor's floor in pieces; both files are as bright round `best`, farther off the second one gets darker"""
    a = [v for p, q in zip(STEPS, STEPS[1:]) for v in floor(p, q)]
    b = [v for p, q in zip(STEPS, STEPS[1:]) for v in floor(p, q, 128 if p < best + 1 and q > best - 1 else 60)]
    street, roof = floor(-300, 0), floor(260, 330, z=700)
    curtain = tri((0, 190, 0), (100, 190, 0), (50, 190, 90)) + tri((0, 120, 0), (0, 160, 0), (0, 160, 90)) \
        + tri((20, 95, 40), (60, 95, 40), (60, 95, 80))      # .. and a piece of wall, and a crate's front, that the other file lacks
    near = tri((0, 400, 0), (100, 400, 0), (50, 400, 90))        # the first file's stand-in for the wall at the second one's end
    own, wall, piece = floor(200, 420), tri((2, 401, 0), (99, 401, 0), (50, 401, 95)) + tri((2, 260, 0), (99, 260, 0), (50, 260, 95)), floor(-40, 0)
    tower = tri((350, 350, 100), (390, 350, 100), (370, 380, 190))                  # a house of the first file that stands in the second one's room
    A = {"v": 1, "key": "aa", "layers": [lst(street), lst(a + curtain), lst(roof), lst(tower), lst(near, "alpha", 5)], "shade": {"after": 4, "faces": []}}
    B = {"v": 1, "key": "bb", "layers": [lst(there(b)), lst(there(own + wall)), lst(there(piece), order=3)]}
    return A, B


def lists(p, key):
    return [np.array(l["tris"]).reshape(-1, 3, 9) for l in p["layers"] if key in l]


class Seam(unittest.TestCase):
    def join(self, *a, **k):
        A, B = pair(*a, **k)
        return seam.join(("aa", A, ROW, GROUND), ("bb", B, BACK, ROOM)), A, B

    def test_where_the_light_is_most_alike(self):
        for best in (40, 80, 160):
            u, _, _ = self.join(best)
            self.assertLess(abs(100 + u - best), 41, best)                  # (in the two bright pieces beside it)
            self.assertGreater(100 + u, best - 41)

    def test_each_side_is_drawn_once(self):
        """what both draw together is the whole corridor, no spot twice"""
        u, A, B = self.join()
        at = 100 + u
        shown = [q for p, o in ((A, np.zeros(3)), (B, AT)) for l in p["layers"] if not {"alone", "far", "edge"} & set(l) for q in np.array(l["tris"]).reshape(-1, 3, 9)[..., :3] + o]
        flat = [q for q in shown if np.ptp(q[:, 2]) < 0.01 and q[:, 1].min() > -0.1 and q[:, 1].max() < 200.1]
        area = sum(abs(np.cross(q[1] - q[0], q[2] - q[0])[2]) / 2 for q in flat)
        self.assertAlmostEqual(area, 100 * 200, delta=2)
        for p, o, sign in ((A, 0, 1), (B, AT, -1)):
            for t in [np.array(l["tris"]).reshape(-1, 3, 9)[..., :3] + o for l in p["layers"] if "alone" in l]:
                self.assertTrue(((t[..., 1] - at) * sign > -0.05).all())

    def test_what_goes_and_what_stays(self):
        _, A, B = self.join()
        self.assertEqual((A["with"], B["with"]), (["bb"], ["aa"]))
        gone = np.concatenate(lists(A, "alone"))
        self.assertTrue((np.abs(gone[..., 1] - 190) < 0.01).all(1).any(), "the painted curtain")
        self.assertTrue((np.abs(gone[..., 1] - 400) < 0.01).all(1).any(), "the stand-in for the other's wall")
        kept = np.concatenate([np.array(l["tris"]).reshape(-1, 3, 9) for l in A["layers"] if not {"alone", "far", "edge"} & set(l)])
        self.assertTrue(((kept[..., 0] == 0) & (kept[..., 1] >= 120) & (kept[..., 2] <= 90)).all(1).any(), "what the other file has not stays: else there is a hole")
        self.assertTrue((np.abs(kept[..., 1] - 95) < 0.01).all(1).any(), "a crate in the passage keeps its front")
        self.assertEqual([len(t) for t in lists(A, "edge")], [2])           # the roof high over it
        self.assertTrue((np.concatenate(lists(A, "edge"))[..., 2] == 700).all())
        self.assertAlmostEqual(max(t[..., 2].max() for t in lists(A, "far")), 190, msg="the house in the other's room")

    def test_a_wall_beside_the_passage_over_the_other_s_floor(self):
        """the second file's floor goes on under the passage and to both sides: no room of its is there, and it has no wall in that place"""
        A, B = pair()
        A["layers"].append(lst(tri((-140, 150, 0), (-140, 190, 0), (-140, 190, 90))))
        plate = ["g", *(v - o for p in ((-300, 90, 0), (400, 90, 0), (400, 420, 0), (-300, 420, 0)) for v, o in zip(p, AT))]
        seam.join(("aa", A, ROW, GROUND), ("bb", B, BACK, {"body": [plate]}))
        self.assertTrue(any((t[..., 0] == -140).all(1).any() for t in lists(A, "edge")))
        self.assertAlmostEqual(max(t[..., 2].max() for t in lists(A, "far")), 190)

    def test_a_wall_that_lies_in_the_other_s_only_in_part(self):
        """from x = -400 to 0 it is its own, from there to 100 the other file has it too"""
        A, B = pair()
        A["layers"].append(lst(tri((-400, 230, 0), (100, 230, 0), (100, 230, 100)) + tri((-400, 230, 0), (100, 230, 100), (-400, 230, 100))))
        B["layers"].append(lst(there(tri((0, 230, 0), (100, 230, 0), (100, 230, 100)) + tri((0, 230, 0), (100, 230, 100), (0, 230, 100)))))
        ROW2 = dict(ROW, line=ROW["line"][:6] + [20] + ROW["line"][7:])
        seam.join(("aa", A, ROW2, GROUND), ("bb", B, BACK, {"body": []}))
        def wall(*keys):
            t = np.concatenate([x for key in keys for x in lists(A, key)] or [np.zeros((0, 3, 9))])
            t = t[(np.abs(t[..., 1] - 230) < 0.01).all(1)]
            return t, sum(np.linalg.norm(np.cross(q[1, :3] - q[0, :3], q[2, :3] - q[0, :3])) / 2 for q in t)
        (far, m), (edge, k) = wall("far", "alone"), wall("edge")         # (behind the opening: alone)
        self.assertAlmostEqual(m + k, 50000, delta=1)
        self.assertGreater(far[..., 0].min(), -1)
        self.assertLess(edge[..., 0].max(), 1)
        self.assertLess(len(far) + len(edge), 12)                           # cut along the other one's side, and nowhere else
        self.assertEqual({l["alone"] for l in A["layers"] if "alone" in l}, {"bb"})
        self.assertTrue(any((t[..., 1] + AT[1] < 0.1).all() for t in lists(B, "alone")))        # its piece of the street
        self.assertFalse(lists(B, "far") + lists(B, "edge"))

    def test_the_lists_stay_in_their_order_and_whole_ones_as_they_were(self):
        A0, B0 = pair()
        _, A, B = self.join()
        self.assertEqual(A["layers"][0], A0["layers"][0])
        self.assertIn(B0["layers"][1], B["layers"])                         # to the last number, though it was looked at in the first one's axes
        self.assertEqual([l["how"] for l in A["layers"]], sorted((l["how"] for l in A["layers"]), reverse=True))
        self.assertEqual(sum(l["how"] == "solid" for l in A["layers"]), A["shade"]["after"], "the shadows come after the same list as before")
        for p, q in ((A, A0), (B, B0)):
            def size(x):
                t = np.concatenate([np.array(l["tris"]).reshape(-1, 3, 9)[..., :3] for l in x["layers"]])
                return np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1).sum()
            self.assertAlmostEqual(size(p) / size(q), 1, places=4)          # nothing is lost
            self.assertTrue(all(len(l["tris"]) and set(l) - {"alone", "far", "edge"} == {"pic", "cell", "how", "order", "tris"} for l in p["layers"]))

    def test_a_house_that_reaches_over_the_seam_stays(self):
        A, B = pair()
        house = tri((-500, -100, 300), (-500, 400, 300), (-500, 100, 900))
        A["layers"].append(lst(house))
        seam.join(("aa", A, ROW, GROUND), ("bb", B, BACK, ROOM))
        self.assertEqual(A["layers"][-1], lst(house))

    def test_a_third_area_beside_the_first(self):
        """marks and with of an earlier passage stay"""
        A, B = pair()
        A["with"], A["layers"][0]["alone"] = ["cc"], "cc"
        seam.join(("aa", A, ROW, GROUND), ("bb", B, BACK, ROOM))
        self.assertEqual((A["with"], A["layers"][0]["alone"]), (["cc", "bb"], "cc"))

    def test_light_that_is_nowhere_alike(self):
        """then the door keeps KH2's fade, unless the light is to be mixed there ; what is beyond that keeps it all the same"""
        def two():
            A, B = pair()
            t = np.array(B["layers"][0]["tris"]).reshape(-1, 9)
            t[:, 5:8] = 60
            B["layers"][0]["tris"] = t.reshape(-1).tolist()
            return ("aa", A, ROW, GROUND), ("bb", B, BACK, ROOM)
        with self.assertRaisesRegex(ValueError, "nowhere alike .68 of 255"):
            seam.join(*two())
        was = copy.deepcopy(two())
        a, b = two()
        with self.assertRaisesRegex(ValueError, "nowhere alike .68 of 255"):
            seam.join(a, b, mixed=True)
        self.assertEqual((a, b), was)
        with mock.patch.object(seam, "REACH", 70):
            u = seam.join(a, b, mixed=True)
        at = 100 + u
        for (_, p, *_), o, own in ((a, np.zeros(3), 128), (b, AT, 60)):
            t = np.concatenate([np.array(l["tris"]).reshape(-1, 9) for l in p["layers"] if not {"alone", "far", "edge"} & set(l)])
            y, light = t[:, 1] + o[1], t[:, 5]
            in_floor = (t[:, 2] == 0) & (y > 0.1) & (y < 199.9) & (np.abs(t[:, 0] + o[0] - 50) < 50.1)
            self.assertTrue((np.abs(light - 94)[in_floor & (np.abs(y - at) < 0.05)] <= 1).all())      # the same in the seam: the mean of both
            self.assertTrue((np.abs(light - own)[in_floor & (np.abs(y - at) > 100)] <= 1).all())
            self.assertGreater((in_floor & (np.abs(y - at) < 0.05)).sum(), 0)

    def test_nothing_twice_in_one_plane_with_another_light(self):
        """the first file has a floor of its own cut, half of it in the second one's room: only what lies on the second one's own floor goes, exactly there"""
        for light, gone in ((40, 40 * 60), (126, 0)):
            A, B = pair()
            A["layers"].append(lst(tri((60, 230, 0), (140, 230, 0), (140, 290, 0), light=light) + tri((60, 230, 0), (140, 290, 0), (60, 290, 0), light=light)))
            seam.join(("aa", A, ROW, GROUND), ("bb", B, BACK, {"body": []}))
            t = [q for q in np.concatenate(lists(A, "alone")) if 229 < q[:, 1].min() and q[:, 0].min() > 59 and q[:, 2].max() == 0]
            if gone:
                self.assertAlmostEqual(seam._area(np.array(t).reshape(-1, 3, 9)), gone, delta=1)
            self.assertEqual(sum(x[0] for x in seam.twice(("aa", A, np.zeros(3)), ("bb", B, AT))) < 1, True)

    def test_a_wide_wall_far_behind_the_opening(self):
        """it stands in the second one's room, across the way: nobody sees it any more through the passage, nor its foot over the floor ; beside the room it stays"""
        A, B = pair()
        z0, z1 = -50, 260
        A["layers"].append(lst(tri((-300, 350, z0), (500, 350, z0), (500, 350, z1)) + tri((-300, 350, z0), (500, 350, z1), (-300, 350, z1))))
        seam.join(("aa", A, ROW, GROUND), ("bb", B, BACK, ROOM))

        def at(*marks):                                      # of a net of places on it: which are drawn with those marks
            T = np.concatenate([np.array(l["tris"]).reshape(-1, 3, 9)[..., :3] for l in A["layers"] if [k for k in ("alone", "far", "edge") if k in l] in marks] or [np.zeros((0, 3, 3))])
            T = T[(np.abs(T[..., 1] - 350) < 0.01).all(1)]
            return {(x, z) for x in range(-290, 500, 20) for z in range(-45, 255, 10) if np.isfinite(gcast(T, x, z)).any()}

        def gcast(T, x, z):
            return ground.cast(T, np.array([[x, 0.0, z]]), (0, 1000.0, 0)) if len(T) else np.array([np.inf])
        gone, far, edge = at(["alone"]), at(["far"]), at(["edge"], [])
        self.assertTrue({(x, z) for x, z in gone | far | edge} >= {(x, z) for x in range(-290, 500, 20) for z in range(-45, 255, 10)})
        self.assertFalse([p for p in edge if 30 < p[0] < 370 and 0 < p[1] < 200], "over the room's floor")
        self.assertFalse([p for p in far if 0 < p[0] < 100 and 0 < p[1] < 100], "behind the opening")
        self.assertTrue([p for p in edge if p[0] < -40])

    def tube(self, down=0.0, step=0.0, best=160, light=128):
        """a corridor of floor and two walls. Under its floor lies one that both files have, as bright at 40; what one sees is as bright in the piece that ends at `best`, else 50 apart. The second
        file's floor is `down` lower, its right wall `step` farther in"""
        def wall(x, y0, y1, light):
            return tri((x, y0, -9), (x, y1, -9), (x, y1, 90), light=light) + tri((x, y0, -9), (x, y1, 90), (x, y0, 90), light=light)

        def piece(p, q, light, z=0.0, x=100.0):
            return floor(p, q, light, z) + wall(0, p, q, light) + wall(x, p, q, light)
        hid = [floor(p, q, 100, -30) for p, q in zip(STEPS, STEPS[1:])], [floor(p, q, 100 if q == 40 else 190, -30) for p, q in zip(STEPS, STEPS[1:])]
        a = [v for p, q in ((-60, 70), (70, 200)) for v in piece(p, q, 128)] + sum(hid[0], [])     # (cut otherwise than the second one's: none of it is a twin)
        b = [v for p, q in zip(STEPS, STEPS[1:]) for v in piece(p, q, light if q == best else 178, -down, 100 - step)] + sum(hid[1], [])
        A, B = {"v": 1, "key": "aa", "layers": [lst(a)], "shade": {"after": 1, "faces": []}}, {"v": 1, "key": "bb", "layers": [lst(there(b))]}
        return ("aa", A, ROW, GROUND), ("bb", B, BACK, ROOM)

    def test_the_seam_goes_by_what_one_sees(self):
        """not by a floor under the floor that both files happen to have"""
        self.assertLess(100 + seam.join(*self.tube()), 45)
        for best in (80, 160):
            u = 100 + seam.join(*self.tube(best=best), seen=True)
            self.assertTrue(best - 41 < u < best + 1, (best, u))

    def test_the_seam_goes_round_a_bush(self):
        """KH2's two files do not hang their leaves alike: half a bush would be left. Beside it, though the light is a little farther apart ; one far beside the passage does not count"""
        for x, light, want in ((50, 128, True), (50, 100, False), (900, 128, False)):
            a, b = self.tube(best=80)
            t = np.array(b[1]["layers"][0]["tris"]).reshape(-1, 3, 9)
            next_ = t[..., 1].mean(1) + AT[1] > 160
            t[next_, :, 5:8] = np.where(t[next_, :, 5:8] == 178, light + 4, t[next_, :, 5:8])       # (4 apart, or 24)
            b[1]["layers"][0]["tris"] = t.reshape(-1).tolist()
            a[1]["layers"].append(lst(tri((x, 38, 0), (x, 82, 0), (x, 60, 40)), "cut"))
            u = 100 + seam.join(a, b, seen=True)
            self.assertEqual(u > 159, want, (x, light, u))

    def test_leaves_that_only_one_file_has(self):
        """KH2 left out of each file those one cannot see from its side: a bush behind the seam has the leaves of both, each once"""
        both, mine, its = (tri((50, y, 10), (52, y + 9, 10), (50, y, 30)) for y in (180, 200, 186))
        patch = tri((40, 180, 0.2), (60, 180, 0.2), (50, 190, 0.2))          # (a patch on the ground is no leaf: that goes as before)
        lamp = tri((90, 230, 10), (92, 239, 10), (90, 230, 30))              # (nor is a lamp that the other file has a little farther on: two would stand there)
        a, b = self.tube()
        b[1]["layers"].append(lst(there(tri((90, 233, 10), (92, 242, 10), (90, 233, 30))), "cut"))
        a[1]["layers"].append(lst(both + mine + patch + lamp, "cut"))
        a[1]["layers"].append(lst(tri((50, 220, 10), (52, 229, 10), (50, 220, 30)), "cut"))         # (the bush goes on in another list)
        b[1]["layers"].append(lst(there(both + its), "cut"))
        seam.join(a, b, seen=True)
        got = [q for (_, p, _, _), o in ((a, np.zeros(3)), (b, AT)) for l in p["layers"] if l["how"] == "cut" and not {"alone", "far", "edge"} & set(l)
               for q in (np.array(l["tris"]).reshape(-1, 3, 9)[..., :3] + o)]
        self.assertEqual(sorted(round(float(q[0, 1])) for q in got), [180, 186, 200, 220, 233])

    def test_a_lamp_that_stands_twice(self):
        """both files have the lamp, 25 u apart: the one of the area behind the seam stays whole, of the other one nothing, not even what sticks out of it"""
        def lamp(y, x=90):
            return [q for z in range(25, 65, 10) for q in tri((x, y, z), (x, y + 30, z), (x, y, z + 10)) + tri((x, y + 30, z), (x, y + 30, z + 10), (x, y, z + 10))] + tri((x, y, 65), (x, y + 30, 65), (x - 40, y, 85))
        for far in (0, 50):              # (50: one of its own on the other side of the way: it stays)
            a, b = self.tube()
            a[1]["layers"].append(lst(lamp(165, 90 - far), "cut"))
            b[1]["layers"].append(lst(there(lamp(160)[:-27]), "cut"))
            seam.join(a, b, seen=True)
            left = [sum(len(l["tris"]) for l in p["layers"] if l["how"] == "cut" and not {"alone", "far", "edge", "both"} & set(l)) // 27 for p in (a[1], b[1])]
            self.assertEqual(left, [9 if far else 0, 8], far)

    def test_the_lamp_that_stays_is_whole(self):
        """KH2 left out of each file the sides of the lamp that one cannot see there. The one that stays gets the other's, moved onto it, while both are drawn; each side once"""
        def box(y, z, sides):
            c = [(80, y), (100, y), (100, y + 20), (80, y + 20)]
            return [v for k in sides for (p, q) in [(c[k], c[(k + 1) % 4])]
                    for v in tri((*p, z), (*q, z), (*q, z + 60), light=90) + tri((*p, z), (*q, z + 60), (*p, z + 60), light=90)]
        a, b = self.tube()
        a[1]["layers"].append(lst(box(175, 15, (3, 0, 1)), "cut"))
        b[1]["layers"].append(lst(there(box(165, 12, (1, 2))), "cut"))
        seam.join(a, b, seen=True)
        new = np.concatenate(lists(a[1], "both"))
        self.assertEqual([len(x) for x in lists(b[1], "both")], [])
        self.assertAlmostEqual(seam._area(new), 2 * 20 * 60, delta=5)            # (sides 3 and 0: at x = 80, y = 165)
        self.assertTrue(((np.abs(new[..., 0] - 80).max(1) < 0.1) | (np.abs(new[..., 1] - 165).max(1) < 0.1)).all())
        self.assertEqual((new[..., 1].min(), new[..., 1].max(), new[..., 2].min(), new[..., 2].max()), (165, 185, 12, 72))
        self.assertEqual({l["how"] for l in a[1]["layers"] if "both" in l}, {"cut"})
        self.assertEqual(a[1]["shade"]["after"], 2)                             # (the corridor's list, cut in two)
        # .. the two may also be turned a little against each other (9 degrees)
        a, b = self.tube()
        t = np.array(box(175, 15, (3, 0, 1))).reshape(-1, 9)
        c, s = np.cos(np.radians(9)), np.sin(np.radians(9))
        t[:, :2] = (t[:, :2] - (90, 185)) @ np.array(((c, s), (-s, c))) + (90, 185)
        a[1]["layers"].append(lst(t.reshape(-1).tolist(), "cut"))
        b[1]["layers"].append(lst(there(box(165, 12, (1, 2))), "cut"))
        seam.join(a, b, seen=True)
        turned = np.concatenate(lists(a[1], "both"))
        self.assertAlmostEqual(seam._area(turned), 2 * 20 * 60, delta=5)
        np.testing.assert_allclose((turned[..., :3].min((0, 1)), turned[..., :3].max((0, 1))), (new[..., :3].min((0, 1)), new[..., :3].max((0, 1))), atol=0.05)
        # .. what is of another shape gives nothing
        a, b = self.tube()
        a[1]["layers"].append(lst(box(175, 15, (3, 0, 1)), "cut"))
        b[1]["layers"].append(lst(there(tri((83, 165, 9), (97, 172, 13), (90, 185, 71)) + tri((83, 165, 9), (97, 172, 13), (88, 161, 60))), "cut"))
        seam.join(a, b, seen=True)
        self.assertEqual(lists(a[1], "both"), [])

    def test_a_corner_at_45_degrees_is_no_stand_in(self):
        """a wall across the way that the other file lacks: a stand-in goes, a house's slanting corner stays"""
        for slant, stays in ((0.0, False), (0.98, True)):
            a, b = self.tube()
            a[1]["layers"].append(lst(tri((40, 170, 20), (60, 170 + 20 * slant, 20), (50, 170 + 10 * slant, 60))))
            seam.join(a, b, seen=True)
            got = [l for l in a[1]["layers"] if not {"alone", "far", "edge", "both"} & set(l) for q in np.array(l["tris"]).reshape(-1, 3, 9) if q[:, 0].min() > 39 and q[:, 0].max() < 61]
            self.assertEqual(bool(got), stays, slant)

    def test_a_list_cut_into_as_many_pieces_as_it_had(self):
        """one triangle across the seam: a piece on each side. The whole one does not come back beside them"""
        a, b = self.tube()
        a[1]["layers"].append(lst(tri((40, 60, 1), (60, 190, 1), (40, 190, 1))))
        y = 100 + seam.join(a, b, seen=True)
        own = [np.array(l["tris"]).reshape(-1, 3, 9) for l in a[1]["layers"] if not {"alone", "far", "edge", "both"} & set(l)]
        self.assertLess(max(q[..., 1].max() for q in own), y + 0.1)

    def test_no_strip_beside_the_passage(self):
        """the seam's plane goes on for ever, the gap in a house far to the side is none of ours"""
        for x, want in ((60, True), (4000, False)):
            a, b = self.tube()
            for p, z in ((a, 40), (b, 38)):
                t = [v for q in zip(STEPS, STEPS[1:]) for v in tri((x, q[0], z), (x + 20, q[0], z), (x + 20, q[1], z)) + tri((x, q[0], z), (x + 20, q[1], z), (x, q[1], z))]
                p[1]["layers"].append(lst(t if p is a else there(t)))
            seam.join(a, b, seen=True)
            self.assertEqual(bool(lists(a[1], "both") + lists(b[1], "both")), want, x)

    def test_a_step_in_the_seam_is_closed(self):
        """a floor that lies lower in the other file, a wall that stands farther in: no gap between the two, from neither side; nothing where they meet, nothing across the way"""
        a, b = self.tube(0.6, 5.0, light=137)
        y = 100 + seam.join(a, b, seen=True)
        T = np.concatenate([x[..., :3] + o for (_, p, _, _), k, o in ((a, "bb", 0), (b, "aa", AT)) for x in lists(p, "both")])
        self.assertLess(np.abs(T[..., 1] - y).max(), 0.05)
        self.assertEqual({l["both"] for l in a[1]["layers"] if "both" in l}, {"bb"})

        def closed(x, z):
            p = np.array((x, y, z))
            return any(abs(sum(np.sign(np.cross(q[(i + 1) % 3] - q[i], p - q[i])[1]) for i in range(3))) == 3 for q in T)
        for x, z in ((20, -0.3), (50, -0.3), (90, -0.3), (97.5, 10), (97.5, 50), (99, 80)):
            self.assertTrue(closed(x, z), (x, z))
        for x, z in ((50, 1), (90, 50), (1, 50), (104, 50), (50, -3)):
            self.assertFalse(closed(x, z), (x, z))
        self.assertEqual(a[1]["shade"]["after"], len(a[1]["layers"]))
        self.assertEqual(seam.twice(("aa", a[1], (0, 0, 0)), ("bb", b[1], AT)), [], "closed from one side only")
        self.assertEqual(lists(b[1], "both"), [], "closed by one area only")
        self.assertEqual(len(T) % 2, 0)
        for q in T:                      # (each strip has its back)
            self.assertTrue(any(np.allclose(q, r[::-1]) for r in T))
        a, b = self.tube()
        seam.join(a, b, seen=True)
        self.assertEqual(lists(a[1], "both") + lists(b[1], "both"), [])

    def test_a_slot_in_the_other_s_wall(self):
        """6 u wide: this file's own wall stays there, also while the way is shut, and only there"""
        a, b = self.tube()
        t = np.array(b[1]["layers"][0]["tris"]).reshape(-1, 3, 9)
        wall = (np.abs(t[..., 0] + AT[0] - 100).max(1) < 0.1) & (t[..., 1].min(1) + AT[1] > 119)       # its right wall behind the seam ends at y = 130 and goes on at 136
        new = [v for p, q in ((120, 130), (136, 200)) for v in tri((100, p, -9), (100, q, -9), (100, q, 90)) + tri((100, p, -9), (100, q, 90), (100, p, 90))]
        b[1]["layers"][0]["tris"] = t[~wall].reshape(-1).tolist() + there(new)
        y = 100 + seam.join(a, b, seen=True)
        self.assertLess(y, 129)
        T = np.concatenate([np.array(l["tris"]).reshape(-1, 3, 9)[..., :3] for l in a[1]["layers"] if not {"alone", "far", "edge", "both"} & set(l)])
        T = T[(np.abs(T[..., 0] - 100).max(1) < 0.01) & (T[..., 1].max(1) > y + 1)]
        self.assertGreater(seam._area(T), 0.8 * 6 * 99)
        self.assertTrue(T[..., 1].min() > 130 - 2 * seam.SLOT and T[..., 1].max() < 136 + 2 * seam.SLOT, (T[..., 1].min(), T[..., 1].max()))

    def test_nothing_in_common(self):
        A, B = pair()
        B["layers"] = B["layers"][1:]
        was = copy.deepcopy((A, B))
        with self.assertRaisesRegex(ValueError, "nothing of the passage is in both"):
            seam.join(("aa", A, ROW, GROUND), ("bb", B, BACK, ROOM))
        self.assertEqual((A, B), was)

    def test_no_list_gets_too_long(self):
        with mock.patch.object(picture, "MOST", 4):
            _, A, _ = self.join()
        self.assertTrue(all(len(l["tris"]) <= 4 * 27 for l in A["layers"]))

    def test_the_converter_hands_the_marks_on(self):
        self.assertEqual(towndata._more({"alone": "bb", "tris": []}), {"alone": "bb"})
        self.assertEqual(towndata._more({"far": "bb", "bright": True}), {"far": "bb", "bright": True})



class Own(unittest.TestCase):
    """a face is cut along the outline of what the other area has in its plane, not along each of its triangles"""
    def net(self, x1, y1, step, light=20.0, hole=()):
        out = []
        for x in range(0, x1, step):
            for y in range(0, y1, step):
                if (x, y) not in hole:
                    c = [(x, y, 0), (x + step, y, 0), (x + step, y + step, 0), (x, y + step, 0)]
                    out += [np.array([[*p, 0, 0, light, light, light, 255] for p in q], float) for q in (c[:3], [c[0], c[2], c[3]])]
        return np.array(out)

    def face(self):
        return np.array([[x, y, 0, x / 64, y / 64, 100 + x / 10, 100, 100, 255] for x, y in ((-50, -50), (450, -50), (-50, 450))], float)

    def test_a_large_face_over_many_small_ones(self):
        q = self.face()
        for hole in ((), ((40, 40), (60, 40))):
            gone, rest = seam._Own(self.net(200, 100, 10, hole=())if not hole else self.net(200, 100, 20, hole=hole)).cut(q)
            want = 200 * 100 - 400 * len(hole)
            self.assertAlmostEqual(seam._area(gone), want, delta=1)
            self.assertAlmostEqual(seam._area(gone) + seam._area(rest), seam._area(q[None]), delta=1)
            self.assertLess(len(gone) + len(rest), 30)
            t = np.concatenate([gone, rest])
            np.testing.assert_allclose(t[..., 5], 100 + t[..., 0] / 10, atol=0.01)       # the light goes on as it was
            np.testing.assert_allclose(t[..., 3], t[..., 0] / 64, atol=0.001)
            m = gone[..., :3].mean(1)
            self.assertTrue(((m[:, 0] > 0) & (m[:, 0] < 200) & (m[:, 1] > 0) & (m[:, 1] < 100)).all())

    def test_light_that_is_alike_stays(self):
        q = self.face()
        q[:, 5] = 100
        gone, rest = seam._Own(self.net(200, 100, 10, light=97.0)).cut(q)
        self.assertEqual((len(gone), len(rest)), (0, 1))


class Quick(unittest.TestCase):
    """the quick ways give what the plain ones would"""
    def setUp(self):
        self.rng = np.random.default_rng(3)

    def cubes(self, q, most):
        k = min(int(np.ceil(max(np.linalg.norm(q[1] - q[0]), np.linalg.norm(q[2] - q[0]), np.linalg.norm(q[2] - q[1])) / (seam.CELL / 2))) + 1, most)
        return {tuple(np.floor((q[0] + u * (q[1] - q[0]) + v * (q[2] - q[0])) / seam.CELL).astype(int).tolist())
                for u in np.linspace(0, 1, k) for v in np.linspace(0, 1, k) if u + v <= 1 + 1e-9}

    def test_the_cubes_of_triangles(self):
        T = self.rng.uniform(-90, 90, (12, 3, 3))
        T[3] = T[3, 0]                                        # (no size at all)
        for most in (40, 6):
            names, own = seam._spots(T, most)
            for i, q in enumerate(T):
                self.assertEqual(sorted(names[own == i].tolist()), sorted(seam._name(np.array(sorted(self.cubes(q, most)))).tolist()))

    def test_near_what_is_covered(self):
        T = np.zeros((3, 3, 9))
        T[..., :3] = self.rng.uniform(-60, 60, (3, 3, 3))
        full = set().union(*(self.cubes(q[:, :3], 400) for q in T))
        full = {(x + i, y + j, z + k) for x, y, z in full for i in (-1, 0, 1) for j in (-1, 0, 1) for k in (-1, 0, 1)}
        ask = np.array([(x, y, z) for x in range(-8, 8) for y in range(-8, 8) for z in range(-8, 8)])
        self.assertEqual(seam._Filled(T).has(seam._name(ask)).tolist(), [tuple(c) in full for c in ask.tolist()])
        self.assertFalse(seam._Filled(T[:0]).has(seam._name(ask)).any())


if __name__ == "__main__":
    unittest.main()
