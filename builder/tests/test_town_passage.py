"""builder/town/passage.py: a passage that stands in two area files. Two made-up square rooms with a corridor between them; no KH2 numbers."""
import contextlib
import errno
import io
import json
import os
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import townfix as fix   # noqa: E402
from town import areas, bake, ground, passage, safe   # noqa: E402

R, LONG, HALF = fix.R, 1016.0, 127.0     # cm: a room, the corridor, half its width
D = 2 * R + LONG                         # from one room's middle to the other's, along the file's x


def files(side, sides=True, gate=True, pieces=30, block=False, lift=0.0):
    """(map, ard) of the room whose corridor goes to its x+ (side 1) or x- (-1)"""
    x = side * R
    far, n = x + side * LONG, (-side, 0, 0)
    body = [r for r in fix.room() if r[1] != n]
    body += [(fix.wall(x, z, x, w), n, fix.WALL, 0) for z, w in ((-R, -HALF), (HALF, R))]
    body += [(fix.flat(min(x, far), -HALF, max(x, far), HALF), fix.UP, fix.GROUND, 0)]
    if gate:
        body += [(fix.wall(x, -HALF, x, HALF), n, fix.WALL, 0), (fix.wall(x, -HALF, x, HALF), n, fix.SHOT, 0)]
    if sides:
        body += [(fix.wall(x, z, far, z), (0, 0, -np.sign(z)), fix.SHOT, 0) for z in (-HALF, HALF)]
    if block:
        body += [(fix.wall(x + side * 300, -HALF, x + side * 300, HALF), n, fix.WALL, 0)]
    # what is drawn: flat pieces of many sizes in the corridor, at the same places in both files
    start = R if side > 0 else R - D
    drawn = [(0, 0, gf.quad(start + 30 * i, -100 + 2 * i, start + 30 * i + 60 + 3 * i, 5 * i, -40.0 - 2 * i - lift)) for i in range(pieces)]
    other = [(0, 0, gf.quad(-300 + 20 * side, -300, 100 * side, 90, -10.0))]
    model = fix.model(drawn + other, [list(range(len(drawn) + 1))])
    to = 2 if side > 0 else 1
    return (fix.bar([(4, "MAP", model), (6, "ID_t", fix.coct(body)), (11, "CH_t", fix.coct(fix.room()))]),
            fix.spawns([(0, 0, 0, 0, 0)], [(to, x, -200, 0, 0, 60, 200, HALF)]))


def side(n, **k):
    m, ard = files(1 if n == 1 else -1, **k)
    return "tt%02d" % n, n, m, ground.table("tt%02d" % n, m, ard, (), (0,))[0]


JOIN, AREA_ = bake.seam.join, bake._area


class Join(unittest.TestCase):
    def test_the_distance_and_the_middle(self):
        a, b = side(1), side(2)
        got = passage.join(a, b)
        u = 1 / ground.K
        self.assertEqual(set(got), {"tt01", "tt02"})
        for k, to, s in (("tt01", "tt02", -1), ("tt02", "tt01", 1)):      # the file's x+ is Garry's Mod's y-
            row = got[k]
            self.assertEqual(row["to"], to)
            np.testing.assert_allclose(row["at"], (0, s * D * u, 0), atol=0.01)
            x, y, z, nx, ny, wide, deep, low, high = row["line"]
            np.testing.assert_allclose((x, y, nx, ny), (0, s * D * u / 2, 0, s), atol=0.01)
            np.testing.assert_allclose((deep, wide), (LONG * u / 2, HALF * u + passage.SPARE), atol=0.01)
            self.assertLess(z + low, 1)
            self.assertGreater(z + high, 72)
        for (_, _, _, t), row in ((a, got["tt01"]), (b, got["tt02"])):
            self.assertEqual([t["body"][i - 1][0] for i in row["gates"]], ["x"])
            self.assertEqual([t["attack"][i - 1][1:] for i in row["attack"]], [t["body"][row["gates"][0] - 1][1:]])      # the closing wall's twin, not the sides
            self.assertEqual(row["camera"], [5 if t["key"] == "tt01" else 4])      # (fix.room: its walls at x+ and x-)
            self.assertEqual(len(row["walls"]), 2)                       # the corridor's sides, not the closing wall's twin

    def test_why_not(self):
        for why, k in (("no passage in both files", {"pieces": 5}), ("no passage in both files", {"lift": 30.0, "pieces": 0}), ("where the ground ends", {"sides": False}),
                       ("no wall that closes", {"gate": False}), ("a wall stands in the passage", {"block": True})):
            with self.subTest(why=why, **k), self.assertRaisesRegex(ValueError, why):
                passage.join(side(1, **k), side(2, **k))
        with self.assertRaisesRegex(ValueError, "0 exits from tt01 to area 3"):
            passage.join(side(1), ("tt03", 3) + side(2)[2:])

    def test_a_slit_a_body_does_not_fit_through(self):
        faces = [ground.Face(np.array(p, float), np.array(n, float), 0, 0) for p, n in (
            ([(-200, -200, 0), (200, -200, 0), (200, 200, 0), (-200, 200, 0)], (0, 0, 1)), ([(0, -200, 0), (0, -14, 0), (0, -14, 90), (0, -200, 90)], (1, 0, 0)),
            ([(0, 14, 0), (0, 200, 0), (0, 200, 90), (0, 14, 90)], (1, 0, 0)))]
        for body, there in ((False, True), (True, False)):
            seen, _ = ground.walk(faces, [(-100, 0, 0)], ground.HULL, body)
            self.assertEqual(any(c[0] > 4 for c in seen), there)


def made(key):
    """a picture (the made-up files have none)"""
    return {"v": 1, "key": key, "pics": [], "layers": [{"pic": 0, "cell": "q1", "how": "solid", "order": 1, "tris": list(map(float, range(27)))}], "sky": []}


def drawn(a, b, mixed=False, seen=False):
    drawn.mixed, drawn.seen = mixed, seen
    a[1]["with"], b[1]["with"] = [b[0]], [a[0]]
    return 7.0


class Bake(unittest.TestCase):
    def setUp(self):
        real = bake._area

        def area(a, kh2, out, ps2):
            real(a, kh2, out, ps2)
            if a.key != self.bare:
                bake._save(os.path.join(out, a.key, "picture.json"), json.dumps(made(a.key)).encode())
        self.bare = None
        for p in (mock.patch.object(bake, "_area", area), mock.patch.object(bake.seam, "join", drawn)):
            p.start()
            self.addCleanup(p.stop)

    def shut(self, why, rows=None):
        """KH2's fade: both areas as if nobody had asked"""
        t, said = self.go(rows or self.rows((2,)))
        self.assertIn("the way to tt02 keeps KH2's fade: " + why, said)
        self.assertNotIn("one can walk", said)
        self.assertEqual(([k for k in t if "next" in t[k]], [k for k in self.pics if "with" in self.pics[k]], set(t)), ([], [], {"tt01", "tt02"}))
        return said

    def go(self, rows, **k):
        with tempfile.TemporaryDirectory() as d:
            for a, s in zip(rows, (1, -1)):
                for rel, b in zip((a.map, a.ard), files(s, **k)):
                    p = os.path.join(d, "kh2", rel)
                    os.makedirs(os.path.dirname(p), exist_ok=True)
                    with open(p, "wb") as f:
                        f.write(b)
            said = io.StringIO()
            with contextlib.redirect_stdout(said):
                done = bake.bake(os.path.join(d, "kh2"), os.path.join(d, "out"), rows=rows)
            self.gone = {a.key: sorted(n for n in os.listdir(os.path.join(d, "out", a.key)) if not n.startswith("plate")) for a in rows if a.key not in done}
            t, self.pics, self.left = {}, {}, [sorted(n for n in os.listdir(os.path.join(d, "out", k)) if not n.startswith("plate")) for k in done]
            for key in done:
                with open(os.path.join(d, "out", key, "ground.json"), encoding="utf-8") as f:
                    t[key] = json.load(f)
                p = os.path.join(d, "out", key, "picture.json")
                if os.path.isfile(p):
                    with open(p, encoding="utf-8") as f:
                        self.pics[key] = json.load(f)
            return t, said.getvalue()

    def rows(self, shared):
        return tuple(areas._tt(n, "Room %d" % n, "p", (), (0,), (), shared=s) for n, s in ((1, shared), (2, ())))

    def test_in_both_tables_and_only_when_asked_for(self):
        t, said = self.go(self.rows((2,)))
        self.assertEqual([[r["to"] for r in t[k]["next"]] for k in ("tt01", "tt02")], [["tt02"], ["tt01"]])
        self.assertIn("one can walk to tt02", said)
        plain, _ = self.go(self.rows(()))
        for k in plain:
            self.assertNotIn("next", plain[k])
            del t[k]["next"]
        self.assertEqual(plain, t)

    def test_all_of_it_or_kh2_s_fade(self):
        """ground, seam and gap are written together: a way one can walk but not see through would be a hole"""
        t, said = self.go(self.rows((2,)))
        self.assertIn("one can walk to tt02, both drawn together, seam 7 u", said)
        self.assertEqual([p["with"] for p in self.pics.values()], [["tt02"], ["tt01"]])
        self.assertFalse(drawn.mixed)
        with mock.patch.object(bake.seam, "twice", lambda a, b: [(700.0, 40.0, 1.0, 2.0, 3.0)]):
            self.assertNotIn("twice", self.go(self.rows((2,)))[1])              # (it takes long and decides nothing: a developer's)
            with mock.patch.dict(os.environ, {areas.CHECK: "1"}):
                self.assertIn("1 places are drawn twice in one plane with another light beside the way to tt02, 700 u2", self.go(self.rows((2,)))[1])
        self.go((self.rows((2,))[0]._replace(mixed=(2,)), self.rows(())[1]))
        self.assertTrue(drawn.mixed)
        self.assertFalse(drawn.seen)
        self.go((self.rows((2,))[0]._replace(seen=(2,)), self.rows(())[1]))
        self.assertTrue(drawn.seen and not drawn.mixed)
        self.assertEqual({a.key: a.seen for a in areas.ALL.values() if a.seen}, {"tt06": (8,), "tt10": (12,)})
        self.assertEqual({a.key: a.mixed for a in areas.ALL.values() if a.mixed}, {"tt07": (13,)})
        self.bare = "tt02"
        self.shut("ValueError: no picture of the Room 2")
        self.bare = None
        with mock.patch.object(bake.seam, "join", JOIN):
            self.shut("ValueError: nothing of the passage is in both")

        def no(*a, **k):
            raise ValueError("no gap to be seen")
        slit = (self.rows((2,))[0]._replace(gaps=(1,)), self.rows(())[1])
        with mock.patch.object(bake.gaps, "close", no):
            self.shut("ValueError: no gap to be seen", slit)
        with mock.patch.object(bake.gaps, "close", lambda *a: ([["w", 1, 0, 0, 2, 0, 0, 2, 0, 9, 1, 0, 9]], 3)):
            t, said = self.go(slit)
            self.assertIn("1 gap closed beside the way to tt02, 3 looks still end in nothing", said)
            plain = self.go(self.rows(()))[0]
            self.assertEqual([len(t["tt01"][k]) - len(plain["tt01"][k]) for k in ("attack", "camera", "body")], [2, 2, 0])

    def test_a_picture_that_is_lost_over_it(self):
        both = bake._both

        def lost(files):
            os.remove(next(p for p in files if "tt02" in p and p.endswith("picture.json")))
            raise PermissionError(errno.EACCES, "belegt")
        with mock.patch.object(bake, "_both", lost):
            t, said = self.go(self.rows((2,)))
        self.assertIn("Twilight Town: the Room 2 has no pictures in this build: another program holds", said)
        self.assertEqual((set(t), set(self.pics)), ({"tt01", "tt02"}, {"tt01"}))
        self.assertIs(bake._both, both)

    def test_side_by_side_the_same(self):
        """three areas in a row with a passage each, one beside them, one whose file is broken: the same files and words with one job and with three. (In processes of their own nothing here is
        replaced: the made-up areas have no pictures, so each way keeps its fade, and says so)"""
        rows = tuple(areas._tt(n, "Room %d" % n, "p", (), (0,), (), shared=s) for n, s in ((1, (2,)), (2, ()), (3, ()), (4, ())))
        self.assertEqual([[a.key for a in g] for g in bake._groups(tuple(a._replace(shared=s) for a, s in zip(rows, (("tt02",), ("tt03",), (), ()))), ["tt01", "tt02", "tt03", "tt04"])],
                         [["tt01", "tt02", "tt03"]])
        self.assertEqual([[a.key for a in g] for g in bake._groups(tuple(a._replace(shared=s) for a, s in zip(rows, (("tt02",), (), ("tt04",), ()))), ["tt01", "tt02", "tt03", "tt04"])],
                         [["tt01", "tt02"], ["tt03", "tt04"]])
        got = []
        for jobs in (1, 3):
            with tempfile.TemporaryDirectory() as d:
                for a, b in zip(rows, (files(1), files(-1), (b"no map", b"nor this"), files(1))):
                    for rel, x in zip((a.map, a.ard), b):
                        p = os.path.join(d, "kh2", rel)
                        os.makedirs(os.path.dirname(p), exist_ok=True)
                        with open(p, "wb") as f:
                            f.write(x)
                said, out = io.StringIO(), os.path.join(d, "out")
                with contextlib.redirect_stdout(said), mock.patch.object(bake, "_area", AREA_):
                    done = bake.bake(os.path.join(d, "kh2"), out, rows=rows, jobs=jobs)
                there = {}
                for at, _d, names in os.walk(out):
                    for n in names:
                        with open(os.path.join(at, n), "rb") as f:
                            there[os.path.relpath(os.path.join(at, n), out)] = f.read()
                got.append((done, there, said.getvalue()))
        self.assertEqual(got[0], got[1])
        self.assertEqual(got[0][0], ["tt01", "tt02", "tt04"])
        self.assertIn("the way to tt02 keeps KH2's fade: ValueError: no picture of the Room 1", got[0][2])

    def test_begun_twice(self):
        """a process that ended while it wrote a way: whoever does it again begins with new areas, so nothing is in a table twice"""
        with tempfile.TemporaryDirectory() as d:
            kh2, out, rows = os.path.join(d, "kh2"), os.path.join(d, "out"), self.rows((2,))
            for a, s in zip(rows, (1, -1)):
                for rel, b in zip((a.map, a.ard), files(s)):
                    os.makedirs(os.path.dirname(os.path.join(kh2, rel)), exist_ok=True)
                    with open(os.path.join(kh2, rel), "wb") as f:
                        f.write(b)

            def all_():
                return {(k, n): open(os.path.join(out, k, n), "rb").read() for k in ("tt01", "tt02") for n in sorted(os.listdir(os.path.join(out, k)))}
            with contextlib.redirect_stdout(io.StringIO()):
                bake.bake(kh2, out, rows=rows)
                once = all_()
                self.assertEqual(bake._ways(rows, kh2, out, False), [])
                self.assertEqual(all_(), once)
                os.replace(os.path.join(out, "tt02", "ground.json"), os.path.join(out, "tt02", "ground.json.old"))
                self.assertEqual(bake._ways(rows, kh2, out, False), [])
                self.assertEqual(all_(), once)

    def test_a_way_that_fails_costs_only_itself(self):
        t, said = self.go(self.rows((2,)), block=True)
        self.assertEqual(set(t), {"tt01", "tt02"})
        self.assertFalse(any("next" in x for x in t.values()))
        self.assertIn("the way to tt02 keeps KH2's fade: ValueError: a wall stands", said)
        self.assertEqual(len(self.go(self.rows((2,))[:1])[0]), 1)       # the other one is not in this build

    def test_a_full_drive_costs_only_the_door(self):
        """half a ground table would cost the area; one side alone would be a door into a wall"""
        plain, _ = self.go(self.rows(()))
        for nth in (1, 2):                                      # which of the two tables finds no room
            for half in (True, False):                          # while it is written | when it is swapped in: from then on nothing can be written any more
                real, move, seen, gone = open, os.replace, [], []

                def broken(p, mode="r", **k):
                    if "w" in mode and "ground.json" in str(p):
                        seen.append(p)
                        if gone or half and len(seen) == nth:
                            real(p, mode, **k).close()          # (an empty file: the drive has room for its name only)
                            raise OSError(errno.ENOSPC, "voll")
                    return real(p, mode, **k)

                def swap(a, b):
                    if not half and not gone and str(a).endswith("ground.json.tmp"):
                        seen.append(b)
                        if len(seen) == 2 + nth:
                            gone.append(1)
                            raise OSError(errno.ENOSPC, "voll")
                    move(a, b)
                with self.subTest(nth=nth, half=half), mock.patch.object(safe.time, "sleep"), mock.patch.object(bake, "open", broken, create=True), \
                        mock.patch.object(bake.os, "replace", swap), mock.patch.object(bake, "_write", self.plainly):
                    t, said = self.go(self.rows((2,)))
                    self.assertGreaterEqual(len(seen), nth)
                    self.assertIn("the way to tt02 keeps KH2's fade: OSError", said)
                    self.assertEqual(t, plain)
                    self.assertEqual(self.left, [["ground.json", "picture.json"]] * 2)

    def test_the_way_back_fails_too(self):
        """a scanner holds one of the tables for good while they change: the other one is put back all the same, nothing is deleted that is all there is, and an area
        without its table is not called made"""
        plain, _ = self.go(self.rows(()))
        for held in ("tt01", "tt02"):
            move = os.replace

            def swap(a, b):
                if held in str(b) and str(b).endswith("ground.json"):       # (nothing comes to that name any more)
                    raise PermissionError(errno.EACCES, "belegt")
                move(a, b)
            with self.subTest(held=held), mock.patch.object(safe.time, "sleep"), mock.patch.object(bake.os, "replace", swap), mock.patch.object(bake, "_write", self.plainly):
                t, said = self.go(self.rows((2,)))
                other = {"tt01": "tt02", "tt02": "tt01"}[held]
                self.assertEqual(t, {other: plain[other]}, said)
                self.assertEqual(self.left, [["ground.json", "picture.json"]])
                self.assertIn("Twilight Town: the Room %s is not in this build: another program holds" % held[-1], said)
                self.assertEqual(self.gone[held], ["ground.json.old", "picture.json"])

    @staticmethod
    def plainly(path, t):
        with open(path, "w", encoding="utf-8") as f:
            json.dump(t, f)


if __name__ == "__main__":
    unittest.main()
