"""builder/town/ground.py and bake.py: a made-up room in, faces and places out. With GMODSORA_BAKE set to a build that has the town: its own checks."""
import contextlib
import io
import json
import os
import sys
import tempfile
import time
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import townfix as fix   # noqa: E402
from town import areas, bake, ground   # noqa: E402

R = fix.R
AREA = areas.Area("t1", "Test Square", "a/t1.map", "a/t1.ard", "d/t1.map", "d/t1.ard", (0x1E,), (0, 1))


def read(faces, on=(0x1E,)):
    return ground.sets(ground.read(fix.area(faces)), on)


def walk(faces, **k):
    return ground.walk(faces, [(0, 0, 0)], **k)


class Read(unittest.TestCase):
    def test_axes_scale_and_way_round(self):
        f = ground.read(fix.area(fix.room()))["body"][0]
        self.assertTrue(np.allclose(f.n, (0, 0, 1)))
        self.assertAlmostEqual(f.p[:, 0].max(), 200)
        self.assertGreater(np.dot(np.cross(f.p[1] - f.p[0], f.p[2] - f.p[0]), f.n), 0)
        self.assertTrue(np.allclose(ground.gmod((0, -254, 0)), (0, 0, 100)))   # KH2's up
        self.assertTrue(np.allclose(ground.gmod((0, 0, 254)), (100, 0, 0)))
        self.assertTrue(np.allclose(ground.gmod((254, 0, 0)), (0, -100, 0)))

    def test_flags_to_sets(self):
        s = read([(p, n, f, 0) for p, n, f in ((fix.flat(0, 0, 9, 9), fix.UP, fix.GROUND), (fix.wall(0, 0, 9, 0), (0, 0, 1), fix.WALL),
                                              (fix.flat(0, 0, 9, 9, -40), fix.UP, fix.STEP), (fix.wall(0, 9, 9, 9), (0, 0, 1), fix.SHOT))])
        self.assertEqual([ground.kind(f) for f in s["body"]], ["g", "w"])
        self.assertEqual([ground.kind(f) for f in s["attack"]], ["g", "s", "w"])
        self.assertEqual(len(s["camera"]), 5)   # (its own part of the file: the room)

    def test_groups_that_are_off(self):
        extra = [(fix.wall(-9, 0, 9, 0), (0, 0, 1), 0x1172, g) for g in (0x1400, 0x1E00, 0)]
        self.assertEqual(len(read(fix.room() + extra)["body"]), 7)
        self.assertEqual(len(read(fix.room() + extra, (0x14, 0x1E))["body"]), 8)

    def test_bad_files(self):
        whole = fix.area(fix.room())
        huge = [([tuple(1e9 * x for x in q) for q in fix.flat(-1, -1, 1, 1)], fix.UP, fix.GROUND, 0)]
        for bad in (fix.area(huge), fix.area([(fix.flat(0, 0, float("inf"), 9), fix.UP, fix.GROUND, 0)]), fix.area([(fix.flat(0, 0, float("nan"), 9), fix.UP, fix.GROUND, 0)]),
                    b"", whole[:0x70], whole[:len(whole) // 2], fix.bar([(4, "MAP", b"x" * 99)]), fix.bar([(6, "ID_t", b"COCT" + bytes(12))])):
            with self.assertRaises(ValueError):
                ground.read(bad)

    def test_light_may_be_missing_or_broken(self):
        parts = [(6, "ID_t", fix.coct(fix.room())), (11, "CH_t", fix.coct(fix.room()))]
        self.assertEqual(ground.read(fix.bar(parts))["light"], [])
        self.assertEqual(ground.read(fix.bar(parts + [(15, "COL_", b"COCT" + bytes(99))]))["light"], [])

    def test_a_light_face_without_a_surface(self):
        """DATA: three areas of the town have one (two of its corners are the same, no plane). It is over nobody; the others stay"""
        line = ([(0, 0, 0), (254, 0, 0), (0, 0, 0)], (0, 0, 0), fix.GROUND, 0, 5)
        faces = [fix.room()[0] + (7,), line, fix.room()[0] + (3,)]
        faces[2] = faces[2][:3] + (9 << 8,) + faces[2][4:]                                    # (it keeps its own group)
        self.assertEqual([(f.colour, f.group) for f in ground.read(fix.area(fix.room(), light=faces))["light"]], [(7, 0), (3, 9)])
        full = (fix.room()[0][0], (0, 0, 0), fix.GROUND, 0, 5)                            # it has a surface, only its plane is broken
        self.assertEqual(ground.read(fix.area(fix.room(), light=[faces[0], full]))["light"], [])
        with self.assertRaises(ValueError):                                               # the ground is not guessed at
            ground.read(fix.area(fix.room() + [line[:4]]))

    def test_light_faces_name_their_colour(self):
        """the first byte of a face; the second one is another number"""
        light = [fix.room()[0] + (7,), fix.room()[0] + (0x203,)]
        t, _ = ground.table("t1", fix.area(fix.room(), light=light), fix.spawns([(0, 0, 0, 0, 0)]), (), (0,))
        self.assertEqual([f[0] for f in t["light"]], [7, 3])
        self.assertEqual({len(f) for f in t["light"]}, {13})

    def test_a_turned_face_keeps_its_first_corner(self):
        p = [(0, 0, 0), (0, 0, 254), (254, 0, 254), (254, 0, 0)]                          # the other way round
        f = ground.read(fix.area([(p, fix.UP, fix.GROUND, 0)]))["body"][0]
        self.assertTrue(np.allclose(f.p, [(0, 0, 0), (0, -100, 0), (100, -100, 0), (100, 0, 0)]))

    def test_a_corner_that_is_not_there(self):
        b = bytearray(fix.coct(fix.room()))
        at = int.from_bytes(b[0x28:0x2C], "little")
        b[at + 2:at + 4] = (999).to_bytes(2, "little")
        with self.assertRaises(ValueError):
            ground.read(fix.bar([(6, "ID_t", bytes(b)), (11, "CH_t", fix.coct(fix.room())), (15, "COL_", fix.coct(fix.room()))]))

    def test_an_entry_that_lies_nowhere(self):
        inf, nan = float("inf"), float("nan")
        for e in ((0, inf, 0, 0, 0), (0, 0, nan, 0, 0), (0, 0, 0, 1e30, 0), (0, 0, 0, 0, nan)):
            with self.assertRaises(ValueError):
                ground.doors(fix.spawns([e]), (0,))
        with self.assertRaises(ValueError):
            ground.doors(fix.spawns([], [(1, 0, 0, 0, 0, inf, 1, 1)]), (0,))

    def test_entries_and_exits(self):
        a, b = ground.doors(fix.spawns([(1, 254, 0, 508, 0), (7, 0, 0, 0, 0)], [(3, 0, -127, 508, np.pi / 2, 100, 127, 50)]), (0, 1))
        self.assertEqual([e["door"] for e in a], [1])
        self.assertTrue(np.allclose(a[0]["at"], (200, -100, 0)))
        self.assertAlmostEqual(a[0]["yaw"], 180)
        self.assertEqual(b[0]["to"], 3)
        self.assertAlmostEqual(b[0]["yaw"], 90, places=4)
        self.assertTrue(np.allclose(b[0]["half"], np.array((50, 100, 127)) / 2.54))


    def test_an_exit_names_the_entry_one_comes_in_by(self):
        """two doors between the same two areas: only the file says which leads where"""
        ard = fix.spawns([(1, 0, 0, 0, 0)], [((3, 2), 0, 0, 508, 0, 100, 127, 50), ((3, 1), 508, 0, 0, 0, 100, 127, 50), (4, 0, 0, -508, 0, 100, 127, 50)])
        self.assertEqual([(e["to"], e["door"]) for e in ground.doors(ard, (1,))[1]], [(3, 2), (3, 1), (4, 0)])
        t = ground.table("t1", fix.area(fix.room()), ard, (), (1,))[0]
        self.assertEqual([(e[0], e[8], len(e)) for e in t["exits"]], [(3, 2, 9), (3, 1, 9), (4, 0, 9)])


class Checks(unittest.TestCase):
    def test_a_closed_room_and_a_hole(self):
        body = read(fix.room())["body"]
        seen, open_ = walk(body)
        self.assertGreater(len(seen), 2000)
        self.assertEqual(open_, [])
        self.assertGreater(len(walk(body[:-1])[1]), 20)
        self.assertGreater(len(walk(body, radius=16)[0]), 1800)
        self.assertEqual(ground.walk(body, [(900, 0, 0)])[1][0][1], "no ground under the entry")

    def test_a_bench_is_climbed_and_a_block_is_not(self):
        low = read(fix.room() + fix.box(-100, -100, 100, 100, 40, fix.GROUND)[4:] + fix.box(-100, -100, 100, 100, 40, fix.WALL)[:4])["body"]
        self.assertAlmostEqual(max(walk(low)[0].values()), 40 / 2.54, places=3)   # 16 u: Garry's Mod's step takes it
        self.assertEqual(walk(low)[1], [])
        high = read(fix.room() + fix.box(-100, -600, 100, 600, 300, fix.WALL))["body"]
        self.assertLess(len(ground.walk(high, [(0, 150, 0)])[0]), 1100)

    def test_steep_ground_is_no_hole(self):
        """DATA map/tt13.map: the foot of a tree has ground too steep to stand on: he slides there, but he does not fall out of the area"""
        body = ground.sets(ground.read(fix.area([(fix.flat(-508, -508, 0, 508), fix.UP, fix.GROUND, 0), ([(0, 0, -508), (508, -900, -508), (508, -900, 508), (0, 0, 508)], (-.87, -.49, 0), fix.GROUND, 0)]
                                                + fix.room()[1:])), ())["body"]
        seen, ends = ground.walk(body, [(0, 100, 0)])
        self.assertEqual(ends, [])
        self.assertEqual(min(c[1] * 8 for c in seen), 0)

    def test_who_falls(self):
        """a gap is a hole for a player only where his whole body finds no ground: DATA map/tt37.map has some before its walls"""
        for wide, falls in ((5, 0), (60, 0), (100, 1), (400, 1)):          # cm: a slit across the room; he is 32 u = 81 cm wide
            body = ground.sets(ground.read(fix.area([(fix.flat(-508, -508, 100, 508), fix.UP, fix.GROUND, 0), (fix.flat(100 + wide, -508, 508, 508), fix.UP, fix.GROUND, 0)] + fix.room()[1:])), ())["body"]
            seen, ends = ground.walk(body, [(0, 100, 0)], ground.HULL)
            self.assertEqual(bool(ground.falls(body, ends)), bool(falls), wide)

    def test_a_bridge_and_the_way_under_it(self):
        """both are walked, whichever is reached first; from the bridge one falls to the ground, not the other way"""
        deck = 100 * 2.54
        body = ground.sets(ground.read(fix.area(fix.room() + [(fix.flat(-100, -508, 100, 508, -deck), fix.UP, fix.GROUND, 0)])), ())["body"]
        for starts in ([(0, 0, 0), (0, 0, 100)], [(0, 0, 100), (0, 0, 0)]):
            seen, ends = ground.walk(body, starts)
            here = sorted(round(z) for c, z in seen.items() if c[:2] == (0, 0))
            self.assertEqual((here, ends), ([0, 100], []))
        ways = []
        ground.walk(body, starts, ways=ways)
        self.assertEqual(ground.reach(ways, ground.stand(body, (0, 0, 0))) & {ground.stand(body, (0, 0, 100))}, set())
        self.assertIn(ground.stand(body, (0, 0, 0)), ground.reach(ways, ground.stand(body, (0, 0, 100))))
        self.assertIsNone(ground.stand(body, (9000, 0, 0)))

    def test_the_wall_that_closes_an_exit(self):
        body = read(fix.room())["body"]
        _, exits = ground.doors(fix.spawns([], [(3, 0, -254, R, 0, 400, 254, 50)]), ())
        self.assertEqual(ground.gates(body, exits), set())             # the box lies across the wall: 400 along it is KH2's x, the way goes along x
        _, exits = ground.doors(fix.spawns([], [(3, R, -254, 0, 0, 50, 254, 400)]), ())
        self.assertEqual(ground.gates(body, exits), {4})
        above = [([(x, y - 300, z) for x, y, z in fix.wall(R - 20, -R, R - 20, R, 200)], (-1, 0, 0), fix.WALL, 0)]      # over a doorway: nobody goes out there
        self.assertEqual(ground.gates(read(fix.room() + above)["body"], exits), {4})
        under = [([(x, y + 700, z) for x, y, z in fix.wall(R - 20, -R, R - 20, R, 200)], (-1, 0, 0), fix.WALL, 0)]      # wholly under the exit's box: of a floor below
        self.assertEqual(ground.gates(read(fix.room() + under)["body"], exits), {4})

    def test_doubles_go(self):
        s = read(fix.room() + [(fix.flat(0, 0, 100, 100), fix.UP, 0x1F1, 0), (fix.flat(400, 400, 700, 700), fix.UP, fix.GROUND, 0)])
        self.assertEqual(len(ground.single(s["body"])), 6)             # the small one lies wholly on the ground, the other one only in part

    def test_low_objects(self):
        out = 20 * 2.54
        near = fix.box(R - out, -60, R + 100, 60, 100, fix.SHOT)       # stands 20 u out of the wall at x = R
        far = fix.box(R + 100, -60, R + 200, 60, 100, fix.SHOT)        # behind that wall
        s = read(fix.room() + near + far)
        low = ground.low(s["body"], s["attack"], [(0, 0, 0)])
        self.assertTrue(low)
        self.assertLessEqual(max(abs(f.p[:, 1]).min() for f in low), 200)
        self.assertTrue(any(f.n[2] > 0.9 for f in low))                # its top too: one can jump on it
        s = read(fix.room() + fix.box(R - 5 * 2.54, -60, R + 100, 60, 100, fix.SHOT))
        self.assertEqual(ground.low(s["body"], s["attack"], [(0, 0, 0)]), [])   # 5 u: not worth a wall


class Bake(unittest.TestCase):
    def run_it(self, map_, ard, more=(), files=None):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        for rel, b in {AREA.map: map_, AREA.ard: ard, **(files or {})}.items():
            if b is not None:
                p = os.path.join(d.name, "kh2", rel)
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(b)
        said, out = io.StringIO(), os.path.join(d.name, "town")
        with contextlib.redirect_stdout(said):
            got = bake.bake(os.path.join(d.name, "kh2"), out, rows=(AREA,) + tuple(more))
        return got, said.getvalue(), out

    def test_a_whole_area(self):
        ard = fix.spawns([(0, 0, 0, 0, 0)], [(3, R, -254, 0, 0, 50, 254, 400)])
        got, said, out = self.run_it(fix.area(fix.room()), ard)
        self.assertEqual(got, ["t1"], said)
        with open(os.path.join(out, "t1", "ground.json"), encoding="utf-8") as f:
            text = f.read()
        t = json.loads(text)
        self.assertEqual((t["v"], t["key"]), (1, "t1"))
        self.assertEqual([f[0] for f in t["body"]], ["g", "w", "w", "w", "x"])
        self.assertEqual({len(f) for f in t["body"]}, {13})
        self.assertEqual((len(t["camera"]), len(t["light"]), len(t["entries"]), len(t["exits"])), (5, 1, 1, 1))
        self.assertNotIn("-0.0,", text)

    def test_a_wild_file_costs_only_its_area_and_no_time(self):
        """an endless entry, ground beyond all size, ground of 320 m: never both areas, never minutes"""
        room, start = fix.area(fix.room()), fix.spawns([(0, 0, 0, 0, 0)])
        big = [(fix.flat(-16000, -16000, 16000, 16000), fix.UP, fix.GROUND, 0)]
        for name, map_, ard in (("entry", room, fix.spawns([(0, float("inf"), 0, 0, 0)])), ("size", fix.area([(fix.flat(-1e9, -1e9, 1e9, 1e9), fix.UP, fix.GROUND, 0)]), start),
                                ("much", fix.area(big), start), ("memory", None, start)):
            bad = AREA._replace(key="t2", name="Other Square", map="b/t2.map", ard="b/t2.ard")
            real, t0 = ground.table, time.monotonic()

            def table(key, *a):
                if name == "memory" and key == "t2":
                    raise MemoryError
                return real(key, *a)
            with mock.patch.object(ground, "table", table):
                got, said, out = self.run_it(room, start, more=(bad,), files={bad.map: map_ or room, bad.ard: ard})
            self.assertEqual(got, ["t1"], name)
            self.assertEqual([l for l in said.splitlines() if "cannot be made" in l], ["Twilight Town: the Other Square cannot be made from your game's files: not in this build"])
            self.assertLess(time.monotonic() - t0, 40, name)

    def test_one_bad_area_costs_only_itself(self):
        good = AREA
        bad = AREA._replace(key="t2", name="Other Square", map="a/t2.map")
        d = [fix.area(fix.room()), fix.spawns([(0, 0, 0, 0, 0)])]
        got, said, out = self.run_it(*d, more=(bad,))
        self.assertEqual(got, [good.key])
        self.assertIn("town: t2: not there: a/t2.map", said)              # (picktown.py has told the player)
        self.assertNotIn("Other Square", said)
        self.assertEqual(sorted(os.listdir(out)), ["made.json", "t1"])

    def test_nothing_there(self):
        got, said, out = self.run_it(None, None)
        self.assertEqual(got, [])
        self.assertEqual(os.listdir(out), ["made.json"])
        self.assertNotIn("Twilight Town: ", said)

    def test_an_area_nobody_can_stand_in_is_refused(self):
        got, said, _ = self.run_it(fix.area(fix.room()), fix.spawns([(0, 9000, 0, 0, 0)]))
        self.assertEqual(got, [])
        self.assertIn("no ground under the entry", said)


@unittest.skipUnless(os.path.isdir(os.path.join(os.environ.get("GMODSORA_BAKE", ""), "town")), "GMODSORA_BAKE is not set, or a build older than the town")
class Real(unittest.TestCase):
    def test_every_area(self):
        """all areas of a finished build, as the game gets them"""
        for a in areas.AREAS.values():
            with open(os.path.join(os.environ["GMODSORA_BAKE"], "town", a.key, "ground.json"), encoding="utf-8") as f:
                t = json.load(f)
            self.assertEqual(faults(t, a), [], a.key)

    def test_it_would_be_seen(self):
        """a hole, a buried or a hanging way in, one that is not there: each is told"""
        a = areas.AREAS["tt02"]
        with open(os.path.join(os.environ["GMODSORA_BAKE"], "town", a.key, "ground.json"), encoding="utf-8") as f:
            good = json.load(f)
        at = good["entries"][0]
        for what, t in (("buried", dict(good, entries=[at[:3] + [at[3] - 15] + at[4:]])), ("hangs", dict(good, entries=[at[:3] + [at[3] + 15] + at[4:]])), ("doors", dict(good, entries=[[7] + at[1:]])),
                        ("falls", dict(good, body=[f for f in good["body"] if f[0] not in "wxl"])), ("light", dict(good, light=[[16] + good["body"][0][1:]]))):
            self.assertIn(what, " ".join(faults(t, a)))


def faults(t, a):
    """what a player would meet: [words]"""
    out = []
    T, _ = ground.soup([ground.Face(np.array(f[1:]).reshape(-1, 3), None, 0, 0) for f in t["body"]])
    for e in t["entries"]:
        over = 80 * ground.cast(T, np.array(e[1:4]) + (0, 0, 40), (0, 0, -80)).min() - 40
        # u over the ground. DATA: on stairs and slopes KH2's places lie up to 5.2 u over it and 3.9 u in it: the server looks for room 1 to 19 u higher (sv_townload.lua OVER)
        if not -8 < over < 8:
            out.append("the way in at %s %s" % ([round(x) for x in e[1:4]], "is buried" if over < 0 else "hangs"))
    if {e[0] for e in t["entries"]} != set(a.doors):
        out.append("other doors")
    if not all(0 <= f[0] < 16 and len(f) in (10, 13) for f in t["light"]):
        out.append("light")
    body = [ground.Face(np.array(f[1:]).reshape(-1, 3), None, 0, 0) for f in t["body"]]
    body = [f._replace(n=np.cross(f.p[1] - f.p[0], f.p[2] - f.p[0])) for f in body]
    body = [f._replace(n=f.n / np.linalg.norm(f.n)) for f in body]
    # with his whole width and height, from the first way in (without his height he walks under the Library's stairs and out below: nobody can)
    seen, ends = ground.walk(body, [t["entries"][0][1:4]], ground.HULL, head=ground.TALL)
    at = np.array([(c[0] * 8, c[1] * 8) for c in seen])
    out += ["no way to %s" % [round(x) for x in p[1:4]] for p in t["entries"] + t["exits"] if not len(at) or np.linalg.norm(at - p[1:3], axis=1).min() >= 60]
    if ground.falls(body, ends):
        out.append("falls")
    return out


class Quick(unittest.TestCase):
    def test_rays_that_meet_a_wall(self):
        """only what lies near is worked out, and the answer is cast's"""
        rng = np.random.default_rng(5)
        T = rng.uniform(-60, 60, (80, 1, 3)) + rng.uniform(-25, 25, (80, 3, 3))
        T[0] = [(20, -50, -50), (20, 50, -50), (20, 0, 90)]       # one that rays just reach
        at = np.concatenate([rng.uniform(-60, 60, (150, 3)), [(-4, 0, 0), (-4.001, 0, 0)]])
        rays = np.array([[[s * d[1], s * d[0], up] for s in (0, -15, 15) for up in (20.0, 40.0)] for d in ground.WAYS], float)
        way = np.broadcast_to(np.array([[*d, 0] for d in ground.WAYS], float)[:, None] * 24, rays.shape)[None]
        a = at[:, None, None] + rays
        want = np.isfinite(ground.cast(T, a.reshape(-1, 3), np.broadcast_to(way, a.shape).reshape(-1, 3))).any(1).reshape(a.shape[:3])
        self.assertTrue(want.any() and not want.all())
        self.assertEqual(ground._shut(T, T.min(1), T.max(1), a, way).tolist(), want.tolist())


if __name__ == "__main__":
    unittest.main()
