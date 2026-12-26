"""builder/town/areafx.py: the town's own effects as layers, a sun and rounds of drops. No KH2 data."""
import os
import sys
import types
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import test_town_picture as tp   # noqa: E402
import townfix as fix   # noqa: E402
from arena import kh2map   # noqa: E402
from gmod import ppp   # noqa: E402
from town import areafx, picture   # noqa: E402

K = 2.54
ADD, OVER = (None, 0, 0, 1, 1, 5, 2), (None, 0, 0, 1, 1, 5, 6)


def rows(at=(0, 0, 0), size=2.54, uv=(0, 0, .5, .5), rgba=(.5, .25, .125, 1)):
    """a quad that faces the eye, as ppp.Player gives it: six corners"""
    out = np.zeros((6, 14))
    for i, (x, y) in enumerate(((-1, -1), (1, -1), (-1, 1), (-1, 1), (1, -1), (1, 1))):
        out[i, :3], out[i, 3:5] = at, (x * size, y * size)
        out[i, 6:8] = uv[0] if x < 0 else uv[2], uv[1] if y < 0 else uv[3]
        out[i, 10:14] = np.array(rgba) * areafx.ONE
    return out


class Still(unittest.TestCase):
    def frames(self, slide=(0, 0), move=0.0, n=81):
        out = []
        for k in range(n):
            a = rows()
            a[:, 3:5], a[:, 0] = 0, a[:, 0] + move * k
            a[:, 6:8] = a[:, 6:8] + (np.array(slide) * k) % 1
            out.append([(ADD, a)])
        return out

    def test_a_shape_that_stands_still(self):
        (state, got, slide), = areafx.still(self.frames())
        self.assertEqual((state, len(got), slide), (ADD, 6, None))

    def test_its_picture_slides_also_past_the_edge(self):
        (_s, got, slide), = areafx.still(self.frames((0.03, -0.001)))
        np.testing.assert_allclose(slide, (0.03, -0.001), atol=1e-9)
        np.testing.assert_allclose(got, self.frames()[0][0][1])

    def test_what_moves_is_none(self):
        self.assertIsNone(areafx.still(self.frames(move=0.5)))
        gone = self.frames()
        gone[40] = []
        self.assertIsNone(areafx.still(gone))
        turned = [[((None, 0, 1, 1, 1, 5, 2), r) for _s, r in f] for f in self.frames()]
        self.assertIsNone(areafx.still(turned))


class Drops(unittest.TestCase):
    def life(self, n=20, jump=None):
        """rises evenly, gets fainter; from the step `jump` on another part of the picture"""
        return np.array([rows((0, -K * k, 0), uv=(0, 0, .5, .5) if jump is None or k < jump else (.5, 0, 1, .5), rgba=(1, 1, 1, 1 - k / n)) for k in range(n)])

    def test_even_ways_need_two_keys(self):
        a, b = areafx.keys(self.life())
        self.assertEqual(len(a), areafx.KEY)
        np.testing.assert_allclose(a, [0, 0, 0, 0, -1, 1, 1, 1, -1, -1, 0, 0, .5, .5, 255, 255, 255, 255], atol=1e-6)
        self.assertEqual((b[0], round(b[3], 6)), (19, 19))              # up in KH2 is up here

    def test_another_part_of_the_picture_is_a_key_at_its_step(self):
        got = areafx.keys(self.life(jump=7))
        self.assertEqual([k[0] for k in got], [0, 7, 19])
        self.assertEqual([k[10] for k in got], [0, .5, .5])

    def test_a_bent_way_stays_within_what_may_be_left_out(self):
        life = np.array([rows((0, -K * 30 * np.sin(k / 9), 0)) for k in range(40)])
        got = np.array(areafx.keys(life))
        self.assertLess(len(got), 20)
        z = np.interp(range(40), got[:, 0], got[:, 3])
        self.assertLessEqual(np.abs(z - 30 * np.sin(np.arange(40) / 9)).max(), areafx.NEAR[0] + 1e-6)

    def test_a_round_takes_each_drop_once_and_wraps(self):
        drops = [(k, self.life(12)) for k in range(0, 60, 5)]
        head, tris = areafx.rounds(drops, 20, 20)
        self.assertEqual(head, [0, 2, 5, 2, 10, 2, 15, 2])
        self.assertEqual(tris.shape, (8, areafx.KEY))
        with self.assertRaises(ValueError):
            areafx.rounds(drops, 100, 20)

    def test_drops_of_several_quads(self):
        """the Tower's stairs: each picture of a drop is two quads side by side; each goes its way as one of its own"""
        class Fountain:
            """a drop is born every 4 steps and lives 6; two calls a step"""
            def __init__(self, quads):
                self.quads, self.calls, self.pool = quads, 0, {7: {"drops": []}}
                command = types.SimpleNamespace(id=areafx.DROPS, work=[0, 0, 7])
                self.slots = [types.SimpleNamespace(prog=types.SimpleNamespace(commands=[command]), run=[self])]

            def frame(self):
                self.calls += 1
                k = (self.calls - 1) // 2
                if self.calls % 2 and k % 4 == 0:
                    self.pool[7]["drops"].append(types.SimpleNamespace(life=1, born=k))
                self.pool[7]["drops"] = [d for d in self.pool[7]["drops"] if k < d.born + 6]
                got = [rows((0, -K * (k - d.born), 0), uv=(q / 4, 0, (q + 1) / 4, 1)) for d in self.pool[7]["drops"] for q in range(self.quads(k))]
                return [("state", np.concatenate(got))]
        state, drops = areafx._drops(Fountain(lambda k: 2), 20)
        self.assertEqual((state, [k for k, _l in drops]), ("state", [k for k in range(0, 20, 4) for _ in (0, 1)]))
        self.assertEqual([len(life) for _k, life in drops], [6] * 8 + [4, 4])
        for q in (0, 1):
            self.assertEqual(drops[q][1][:, 0, 6].tolist(), [q / 4] * 6)
            np.testing.assert_allclose(drops[q][1][:, 0, 1], -K * np.arange(6))
        with self.assertRaises(ValueError):                             # now one, now two: which is which?
            areafx._drops(Fountain(lambda k: 1 + k // 10), 20)

    def test_what_is_no_flat_picture_is_refused(self):
        for c in (0, 10):
            life = self.life()
            life[3, 2, c] += 500
            with self.assertRaises(ValueError):
                areafx.keys(life)
        with self.assertRaises(ValueError):
            areafx.keys(self.life() * ([1] * 10 + [1.5] * 4))


class Mixed(unittest.TestCase):
    """an effect that is several things at once: the door to the stairs in the Tower's entryway has two shapes that stand still, two fountains and a ribbon"""
    MODEL = 137

    def effect(self, *draws):
        draws = draws or (self.MODEL, areafx.DROPS, areafx.RIBBON, areafx.DROPS)
        programs = []
        for i, d in enumerate(draws):
            p = ppp.Program()
            p.start, p.end, p.pre, p.loop, p.size, p.order = 0, 1, 0, 0, 0, i
            p.commands = [ppp.Command(c, 4, [], (0,) * 8) for c in (40, d)]
            programs.append(p)
        return types.SimpleNamespace(programs=programs, uses=[40, *draws])

    def test_each_kind_goes_its_own_way(self):
        seen, out, said = [], {}, []

        def drawn(e):
            return [(i, c.id) for i, p in enumerate(e.programs) for c in p.commands if c.id != 40]

        def loop(e, *_):
            seen.append(drawn(e))
            return {"n": len(seen)}

        class Player:
            def __init__(self, e, element):
                seen.append(drawn(e))

            def frame(self):
                return [((None, 23, 0, 1, 1, 5, 2), rows(rgba=(1.5, .5, .25, .5)))]
        e = self.effect()
        with mock.patch.object(areafx, "_loop", loop), mock.patch.object(ppp, "Player", Player):
            areafx._one(out, e, b"", types.SimpleNamespace(textures=lambda: []), [], lambda img, turn: 5, said.append)
        self.assertEqual(sorted(seen), [[(0, self.MODEL)], [(1, areafx.DROPS)], [(3, areafx.DROPS)]])
        self.assertEqual((len(out["loops"]), len(out["layers"]), len(said)), (2, 1, 1))
        self.assertIn("ribbon is not made", said[0])
        self.assertEqual(drawn(e), [(0, self.MODEL), (1, areafx.DROPS), (2, areafx.RIBBON), (3, areafx.DROPS)])     # the effect itself stays as it is
        l = out["layers"][0]                                            # over 1: as KH2 counts, the game stops each product at 1
        self.assertTrue(l["bright"])
        self.assertEqual(l["tris"][0, 5:].tolist(), [192, 64, 32, 127.5])

    def test_a_fountain_brighter_than_its_picture(self):
        """its colour goes into the picture, where each product stops at 1 as KH2's do"""
        img, got = np.full((8, 8, 4), 200, np.uint8), []
        img[0] = 40
        life = np.array([rows((0, -K * k, 0), rgba=(1.5, .5, .25, 1 - k / 9)) for k in range(9)])
        with mock.patch.object(areafx, "_drops", lambda *_: ((None, 43, 33, 1, 1, 5, 2), [(areafx.WARM + 1, life)])), mock.patch.object(areafx, "_picture", lambda *_: img), \
                mock.patch.object(ppp, "Player", lambda *_, **_k: None):
            l = areafx._loop(None, b"", [], [], lambda a, turn: got.append(a) or 3)
        self.assertEqual((l["pic"], l["how"]), (3, "add"))
        self.assertEqual((got[0][4, 4].tolist(), got[0][0, 0].tolist()), ([255, 100, 50, 200], [60, 20, 10, 40]))
        self.assertEqual(l["tris"][0, 14:].tolist(), [255] * 4)
        life[4:, :, 10] = 1.2 * areafx.ONE                               # a colour that changes cannot
        with mock.patch.object(areafx, "_drops", lambda *_: ((None, 43, 33, 1, 1, 5, 2), [(areafx.WARM + 1, life)])), mock.patch.object(areafx, "_picture", lambda *_: img), \
                mock.patch.object(ppp, "Player", lambda *_, **_k: None), self.assertRaises(ValueError):
            areafx._loop(None, b"", [], [], lambda a, turn: 3)


class Faces(unittest.TestCase):
    """shapes that turn to the eye while their picture slides, or that turn round in the view (the light in the Basement Hall)"""
    EYE = (7, 23, 1, 1, 1, 5, 2)

    def frames(self, slide=((0, 0),), turn=0.0, state=EYE, n=241, rgba=(.5, .25, .125, 1)):
        """a quad for each of `slide`, at 60 Hz, all things kept for two frames as KH2 does"""
        out = []
        for f in range(n):
            k, all_ = f // 2 * 2, []
            for i, s in enumerate(slide):
                a = rows((0, 0, 0), size=2.54 * (i + 1), rgba=rgba)
                z = (a[:, 3] + 1j * a[:, 4]) * np.exp(1j * turn * k)
                a[:, 3], a[:, 4], a[:, 5] = z.real, z.imag, -5.08
                a[:, 6:8] += (np.array(s) * k) % 1
                all_.append(a)
            out.append([(state, np.concatenate(all_))])
        return out

    def test_a_sliding_picture(self):
        """each part by its own speed; right, up, away from the eye, in u"""
        a, b = areafx.faces(self.frames(((.01, 0), (0, -.002))))
        self.assertEqual((a["face"], a["how"], a["at"].tolist(), "turn" in a, "bright" in a), ("eye", "add", [0, 0, 0], False, False))
        np.testing.assert_allclose((a["move"], b["move"]), ((.01, 0), (0, -.002)), atol=1e-7)
        self.assertEqual(a["tris"].shape, (6, 9))
        np.testing.assert_allclose(a["tris"][0], [-1, 1, -2, 0, 0, 127.5, 63.75, 31.875, 255], atol=1e-6)
        self.assertEqual(np.abs(b["tris"][:, :2]).max(), 2)

    def test_it_turns_round(self):
        """KH2's second axis points down: what turns one way there turns the other way in ours"""
        for w in (.02, -.02):
            a, = areafx.faces(self.frames(turn=w))
            self.assertAlmostEqual(a["turn"], -w, 7)
            self.assertNotIn("move", a)

    def test_upright(self):
        a, = areafx.faces(self.frames(state=(7, 23, 5, 1, 1, 5, 6, (.3, 0, 0, 0, .3, 0, 0, 0, .3)), slide=((.01, 0),)))
        self.assertEqual((a["face"], a["how"]), ("up", "alpha"))
        with self.assertRaises(ValueError):                             # on its side
            areafx.faces(self.frames(state=(7, 23, 5, 1, 1, 5, 6, (.3, 0, 0, 0, 0, .3, 0, -.3, 0)), slide=((.01, 0),)))

    def test_what_takes_light_away_and_what_is_brighter_than_its_picture(self):
        a, = areafx.faces(self.frames(state=(7, 23, 1, 1, 3, 5, 2), slide=((.01, 0),), rgba=(1.5, .5, .25, 1.4)))
        self.assertEqual((a["how"], a["bright"]), ("sub", True))
        np.testing.assert_allclose(a["tris"][0, 5:], [192, 64, 32, 255], atol=1e-6)

    def test_what_moves_in_another_way_is_none_of_these(self):
        f = self.frames(((.01, 0),))
        for r in (f[100][0][1], f[150][0][1]):
            r[:, 3] *= 1.1
        with self.assertRaises(ValueError):
            areafx.faces(f)
        g = self.frames(((.01, 0),))
        g[50][0][1][:, 10] *= .5
        with self.assertRaises(ValueError):
            areafx.faces(g)

    def test_quads_that_only_flicker_are_a_round(self):
        """all there all the time: one life as long as the round"""
        f = self.frames()
        for k, x in enumerate(f):
            x[0][1][:, 13] *= 1 if k // 2 % 4 < 2 else .5
        head, tris = areafx.flicker([r for (_s, r), in f], 16)
        self.assertEqual(head[0], 0)
        self.assertEqual((tris[0][0], tris[-1][0]), (0, 15))
        self.assertEqual({round(t[17]) for t in tris}, {255, 128})
        with self.assertRaises(ValueError):                             # its rhythm does not go into the round
            areafx.flicker([r for (_s, r), in f], 15)

    def test_sparks_that_come_and_go(self):
        one = np.concatenate([rows(), rows(size=1)])
        f = [[(self.EYE, one)] if 10 <= k // 2 < 14 or 40 <= k // 2 < 43 else [] for k in range(130)]
        got = areafx.bursts(f)
        self.assertEqual([(born, len(life)) for born, life in got], [(10, 4), (10, 4), (40, 3), (40, 3)])
        other = rows((50, 0, 0))
        for k in range(24, 34):                                         # another one that begins while the first still lasts
            f[k] = [(self.EYE, np.concatenate([x for _s, x in f[k]] + [other]))]
        self.assertEqual([(born, len(life)) for born, life in areafx.bursts(f)], [(10, 4), (10, 4), (12, 5), (40, 3), (40, 3)])


class Pictures(unittest.TestCase):
    def test_each_product_stops_at_one(self):
        img = np.full((16, 16, 4), 255, np.uint8)
        img[..., 3] = 128
        got = areafx._baked(img, (0, 0, 16, 16), np.array([2, .5, .1, 1]))
        self.assertEqual(got.shape, (areafx.SIDE, areafx.SIDE, 4))
        self.assertEqual(got[60, 60].tolist(), [128, 64, 13, 255])
        self.assertEqual(int(got[0, :, :3].max()) + int(got[:, -1, :3].max()), 0)

    def test_finer_covers_the_same(self):
        a = np.array([[0, 0], [4, 0], [0, 4]], float)
        got = areafx._finer(a).reshape(-1, 3, 2)
        area = [abs(np.cross(np.append(t[1] - t[0], 0), np.append(t[2] - t[0], 0))[2]) / 2 for t in got]
        self.assertEqual(area, [2, 2, 2, 2])


SMOKE = {"how": "add", "len": 99, "drops": [3, 2], "tris": np.arange(36.0)}


class Table(unittest.TestCase):
    """what picture.py makes of it"""
    def make(self, got=None, error=None):
        def table(parts, on, common, pic, log):
            self.assertEqual((common, 0x1E in on), (b"dpd", True))
            if error:
                raise error
            for x in got.get("layers", []) + got.get("loops", []):
                x["pic"] = pic(np.full((4, 8, 4), 200, np.uint8), (True, True))
            return got
        said, kept = [], []
        with mock.patch.object(areafx, "table", table):
            t = picture.table("t1", tp.area(), (0x1E,), keep=lambda b, e: kept.append(b) or "k%d%s" % (len(kept), e), log=said.append, common=b"dpd")
        return t, said

    def test_still_shapes_are_the_last_layers(self):
        bare, tri = picture.table("t1", tp.area(), (0x1E,)), np.arange(27.0)
        t, _ = self.make({"layers": [{"how": "add", "tris": tri.reshape(3, 9)}, {"how": "alpha", "tris": tri.reshape(3, 9), "move": [.1, 0]}], "loops": [dict(SMOKE)]})
        self.assertEqual(len(t["layers"]), len(bare["layers"]) + 2)
        a, b = t["layers"][-2:]
        self.assertEqual((a["cell"], a["how"], a["tris"], "move" in a, b["move"]), ("fx", "add", tri.tolist(), False, [.1, 0]))
        self.assertGreater(a["order"], bare["layers"][-1]["order"])
        self.assertEqual(t["shade"], bare["shade"])
        self.assertEqual(t["pics"][a["pic"]], dict(t["pics"][a["pic"]], w=8, h=4, clear=True, turn=[True, True]))
        self.assertEqual((t["fx"]["loops"][0]["tris"], "sun" in t["fx"]), (list(range(36)), False))

    def test_faces_keep_their_numbers(self):
        tri = np.arange(27.0).reshape(3, 9)
        with mock.patch.object(areafx, "table", lambda parts, on, common, pic, log: {"faces": [{"how": "add", "pic": 0, "face": "eye", "at": np.array([1, 2.5, 3]), "tris": tri}]}):
            t = picture.table("t1", tp.area(), (0x1E,), common=b"dpd")
        self.assertEqual((t["fx"]["faces"][0]["at"], t["fx"]["faces"][0]["tris"]), ([1, 2.5, 3], tri.reshape(-1).tolist()))

    def test_none_and_whatever_goes_wrong_cost_nothing_else(self):
        bare = picture.table("t1", tp.area(), (0x1E,), keep=lambda b, e: "x" + e)
        for got, error in (({}, None), (None, ValueError("odd")), (None, MemoryError())):
            t, said = self.make(got, error)
            self.assertNotIn("fx", t)
            self.assertEqual(len(t["layers"]), len(bare["layers"]))
            self.assertEqual(len(said), 1 if error else 0)

    def test_an_area_without_the_part(self):
        self.assertEqual(areafx.table(kh2map.parts(tp.area()), (0x1E,), None, None), {})


if __name__ == "__main__":
    unittest.main()
