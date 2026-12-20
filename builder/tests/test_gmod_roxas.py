"""The Roxas skin's mesh (builder/gmod/roxas.py): pairing two skeletons and moving a mesh from one to the other"""
import json
import os
import sys
import unittest

import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "builder"))
from gmod import roxas, skrg, smd  # noqa: E402


def at(x, y, z, turn=0.0):
    m = np.eye(4)
    m[:3, :3] = smd.rot_from_euler((0.0, 0.0, turn))
    m[:3, 3] = (x, y, z)
    return m


def skeleton(*rows):
    return [p for p, _ in rows], np.array([m for _, m in rows])


# root, spine, (two bones at one place, one under the other), left hand, Sora's own hair
SORA = skeleton((-1, at(0, 100, 0)), (0, at(0, 120, 0)), (1, at(5, 130, 0)), (2, at(5, 130, 0)), (3, at(30, 130, 0)), (1, at(0, 160, 5)))
# the same joints in another order; his own hair (3) and its tip (4); the spine is turned by 0.1
ROX = skeleton((-1, at(0, 100, 0)), (0, at(0, 120, 0, 0.1)), (1, at(5, 130, 0)), (1, at(0, 155, 9)), (3, at(0, 158, 12)), (2, at(5, 130, 0)), (5, at(30, 130, 0)))


def mesh(bind, bones, weapon=()):
    """one triangle per bone, 1 cm around it"""
    infl, verts, idx, groups = [], [], [], []
    inv = np.linalg.inv(bind)
    for b in bones:
        groups.append(skrg.Group(0, 0x100 if b in weapon else 0, len(idx), 3))
        for d in ((1, 0, 0), (0, 1, 0), (0, 0, 1)):
            p = np.append(bind[b][:3, 3] + d, 1.0)
            idx.append(len(verts))
            verts.append((len(infl), 1, 0.0, 0.0))
            infl.append((b, inv[b] @ p))
    return skrg.Model(len(bind), [], groups, np.array(verts, skrg.VERT), np.array(infl, skrg.INFL), np.array(idx, "<u4"))


class TestPairs(unittest.TestCase):
    def test_another_order_and_one_place(self):
        self.assertEqual(roxas.pairs(SORA, ROX), {0: 0, 1: 1, 2: 2, 5: 3, 6: 4})

    def test_between(self):
        """a second bone in his spine that Sora has not: the bone below still pairs, the one between rides on Sora's"""
        rox = skeleton((-1, at(0, 100, 0)), (0, at(0, 120, 0)), (1, at(0, 120, 0)), (2, at(30, 130, 0)))
        pair = roxas.pairs(SORA, rox)
        self.assertEqual(pair, {0: 0, 1: 1, 3: 4})
        self.assertEqual(roxas.between(pair, rox[0]), {2: 1})
        new, own = roxas.rebase(mesh(rox[1], (2, 3)), pair, SORA, rox)
        self.assertEqual((own, sorted(set(new.infl["b"]))), ({}, [1, 4]))

    def test_other_bodies(self):
        far = skeleton((-1, at(0, 90, 0)))
        with self.assertRaises(ValueError):
            roxas.pairs(SORA, far)


class TestRebase(unittest.TestCase):
    def setUp(self):
        self.pair = roxas.pairs(SORA, ROX)

    def test_nothing_moves(self):
        m = mesh(ROX[1], (1, 2, 4, 5, 6))
        new, own = roxas.rebase(m, self.pair, SORA, ROX)
        self.assertEqual(list(new.infl["b"][::3]), [1, 2, 240, 3, 4], "5 -> 3 and 6 -> 4: each bone is renumbered once")
        before = skrg.positions(m, ROX[1])
        after = skrg.positions(new, roxas.pose(SORA[1], own))
        self.assertLess(np.abs(before - after).max(), 1e-3)

    def test_own_bones(self):
        new, own = roxas.rebase(mesh(ROX[1], (1, 4)), self.pair, SORA, ROX)
        self.assertEqual({n: (o.parent, o.bone) for n, o in own.items()}, {240: (1, 4)}, "the empty pivot above it is left out")
        self.assertEqual(new.n_bones, 241)
        self.assertEqual(sorted(set(new.infl["b"])), [1, 240])
        y = roxas.pose(SORA[1], own)[240][:3, 1]
        self.assertTrue(np.allclose(y, np.ones(3) / 3 ** 0.5), "+y = to the middle of its vertices")
        self.assertAlmostEqual(own[240].reach, 1.0, 4)

    def test_own_follow_the_parent(self):
        _, own = roxas.rebase(mesh(ROX[1], (4,)), self.pair, SORA, ROX)
        moved = np.array([at(0, 10, 0) @ m for m in SORA[1]])
        self.assertTrue(np.allclose(roxas.pose(moved, own)[240][:3, 3], (0, 168, 12)))

    def test_no_weapon(self):
        self.assertEqual(len(roxas.rebase(mesh(ROX[1], (1, 2), weapon=(2,)), self.pair, SORA, ROX)[0].groups), 1)


class TestOwnMotions(unittest.TestCase):
    """his hair and clothes from his own motions, on Sora's body"""
    def setUp(self):
        self.pair = roxas.pairs(SORA, ROX)
        self.mesh = mesh(ROX[1], (1, 4))
        self.new, self.own = roxas.rebase(self.mesh, self.pair, SORA, ROX)

    def locals(self, *frames):
        return roxas.own_locals(np.array(frames), self.own, self.pair, SORA, ROX)[240]

    def test_bind(self):
        self.assertTrue(np.allclose(self.locals(ROX[1])[0], self.own[240].local))

    def test_his_body_is_taken_out(self):
        moved = at(3, 10, 0, 0.7) @ ROX[1]
        self.assertTrue(np.allclose(self.locals(ROX[1], moved)[1], self.own[240].local))

    def test_on_soras_body(self):
        """the hair bone turned in his motion: its vertices keep their place against the spine, wherever Sora's spine is"""
        his = ROX[1].copy()
        his[4] = his[4] @ at(0, 1, 0, 0.5)
        sora = at(0, 10, 0, 0.3) @ SORA[1]
        own = {240: roxas.replace(self.own[240], local=self.locals(his)[0])}
        got = skrg.positions(self.new, roxas.pose(sora, own))[3:]
        want = (at(0, 10, 0, 0.3) @ np.c_[skrg.positions(self.mesh, his)[3:], np.ones(3)].T).T[:, :3]
        self.assertLess(np.abs(got - want).max(), 1e-3)

    def test_at_rest(self):
        his = ROX[1].copy()
        his[4] = his[4] @ at(0, 18, 0)
        loc = roxas.own_locals(his[None], self.own, self.pair, SORA, ROX)
        self.assertTrue(np.allclose(roxas.at_rest(self.own, loc)[240].local, loc[240][0]))

    def test_motions_start_at_rest(self):
        """the model's idle = its reference pose (decided, 2026-12-19: his hips stood out; the rest was put on twice)"""
        idle = ROX[1].copy()
        idle[4] = idle[4] @ at(0, 18, 0, 0.4)
        moves, rest = roxas.motions({"idle": idle[None], "run": ROX[1][None]}, self.own, self.pair, SORA, ROX)
        self.assertTrue(np.allclose(moves["idle"][240][0], rest[240].local))
        self.assertTrue(np.allclose(moves["run"][240][0], self.own[240].local), "the bind pose is the bind pose")
        self.assertFalse(np.allclose(rest[240].local, self.own[240].local))

    def test_the_seat_keeps_its_place(self):
        own = {240: roxas.replace(self.own[240], kind="seat")}
        moves, rest = roxas.motions({"idle": ROX[1][None], "run": np.array([ROX[1] @ at(0, 1, 0, 0.2)] * 3)}, own, self.pair, SORA, ROX)
        self.assertTrue(np.allclose(moves["run"][240], rest[240].local))

    def test_without_soras_coat(self):
        self.assertEqual(roxas.without({0: 0, 5: 3, 6: 4}, {4}), ({0: 0, 5: 3}, {6}))
        self.assertEqual(roxas.swing(240, {240: roxas.Own(68, np.eye(4), 1, 1.0, "cloth")}), "cloth")

    def test_held(self):
        got = roxas.held({240: np.arange(3.0)}, 5)[240]
        self.assertEqual(list(got), [0, 1, 2, 2, 2])
        self.assertEqual(list(roxas.held({240: np.arange(3.0)}, 2)[240]), [0, 1])

    def test_the_bakes_slots(self):
        sys.path.insert(0, os.path.join(REPO, "builder", "sorabuild"))
        from steps import bakes
        with open(os.path.join(REPO, "builder", "gmod", "slots.json"), encoding="utf-8") as f:
            slots = json.load(f)
        self.assertEqual(bakes.ROXAS_MOVES, [str(s) for s in sorted({slots[n] for n in roxas.MOVES})])


class TestModels(unittest.TestCase):
    OWN = {240: roxas.Own(141, np.eye(4), 1, 10.0), 241: roxas.Own(240, np.eye(4), 2, 5.0), 242: roxas.Own(68, np.eye(4), 3, 5.0),
           243: roxas.Own(3, np.eye(4), 4, 5.0)}

    def test_swing(self):
        self.assertEqual([roxas.swing(b, self.OWN) for b in (240, 241, 242, 243)], ["hair", "hair", "collar", "seat"])

    def test_parts(self):
        self.assertEqual([roxas.part_of(b, self.OWN, {90}) for b in ((3, 5, 5), (5, 90, 5), (90, 240, 5))], ["body", "fingers", "own"])

    def test_qc(self):
        t = roxas.qc_text("valor", "own", "r.smd", [3, 141, 240], self.OWN, 0.5)
        self.assertIn('$modelname "kh2sora/roxas/valor_own.mdl"', t)
        self.assertIn('$includemodel "kh2sora/valor_body.mdl"', t)
        self.assertEqual(t.count("$jigglebone"), 1)
        self.assertIn('$jigglebone "rx00" {\n\tis_flexible {\n\t\tlength 5.00\n', t)
        self.assertIn('$includemodel "kh2sora/sora_fingers.mdl"', roxas.qc_text("sora", "fingers", "r.smd", [86], self.OWN, 0.5))

    def test_the_seat_does_not_swing(self):
        self.assertNotIn("$jigglebone", roxas.qc_text("sora", "own", "r.smd", [3, 243], self.OWN, 0.5))

    def test_lua(self):
        self.assertIn('\tsora = { "body", "own" },', roxas.lua_text({"sora": ["body", "own"]}))

    def test_weights(self):
        v = ((0, 0, 0), (0, 0, 1), (0, 0))
        t = smd.write_text(["a"], [-1], [[((0, 0, 0), (0, 0, 0))]], [("m", [([(0, 0.25), (1, 0.75)], *v), (1, *v), (0, *v)])])
        self.assertIn(" 2 0 0.250000 1 0.750000\n", t)
        self.assertIn(" 1 1 1.000000\n", t)


def real(p):
    return [os.path.join(r, "build", p + ".work", "kh2") for r in (REPO, os.path.dirname(os.path.dirname(REPO)))]


class TestReal(unittest.TestCase):
    """the player's own files, PC and PS2 (skipped without)"""
    def skeletons(self, p):
        for root in real(p):
            s, r = (os.path.join(root, d, "original", "obj", n) for d, n in (("kh2_sixth", "P_EX100.mdlx"), ("kh2_first", "P_EX110.mdlx")))
            if os.path.isfile(s) and os.path.isfile(r):
                out = []
                for f in (s, r):
                    with open(f, "rb") as fh:
                        out.append(roxas.read_bones(fh.read()))
                return out
        self.skipTest(f"no {p} extract")

    def test_pairs(self):
        seen = []
        for p in ("kh2", "kh2-ps2"):
            with self.subTest(p):
                s, r = self.skeletons(p)
                pair = roxas.pairs(s, r)
                self.assertEqual((len(s[0]), len(r[0]), len(pair)), (228, 229, 139))
                seen.append(pair)
        self.assertTrue(all(x == seen[0] for x in seen))

    def test_mesh(self):
        for p in ("kh2", "kh2-ps2"):
            with self.subTest(p):
                s, r = self.skeletons(p)
                f = next((x for x in (os.path.join(d, "out", "forms", "roxas_model.bin") for root in real(p) for d in (os.path.dirname(root)[:-5], os.path.dirname(root))) if os.path.isfile(x)), None)
                if f is None:
                    self.skipTest("no roxas_model.bin in the bake")
                m = skrg.read(f)
                new, own = roxas.rebase(m, roxas.pairs(s, r), s, r)
                live = np.unique(np.concatenate([m.idx[g.first:g.first + g.n] for g in new.groups]))
                full = np.concatenate([r[1], np.tile(np.eye(4), (m.n_bones - len(r[0]), 1, 1))])
                d = skrg.positions(m, full)[live] - skrg.positions(new, roxas.pose(s[1], own))[live]
                self.assertLess(np.abs(d).max(), 0.01)


if __name__ == "__main__":
    unittest.main()
