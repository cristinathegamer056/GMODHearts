"""tools/actor_sync.py: the summon spike's gate (summon plan task 2) scored from made-up ACTOR lines.
  <kit python> -I -m unittest discover -s tools\\tests -p test_actor_sync.py   (from the repo root)"""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import actor_sync as S


def line(side, ent, t, frame, x, slot=161, owner=1):
    return f"kh2sora: ACTOR side={side} ent={ent} owner={owner} slot={slot} frame={frame:.1f} pos={x:.1f},0.0,50.0 t={t:.2f}"


def server(n=20, ents=(70,)):
    return [line("sv", e, 10 + i * 0.5, 20 + (i * 30) % 50, i * 10.0) for e in ents for i in range(n)]


def client(df=0.0, dx=0.0, n=20, slot=161, ents=(70,)):
    return [line("cl", e, 10 + i * 0.5, 20 + (i * 30 + df) % 50, i * 10.0 + dx, slot) for e in ents for i in range(n)]


class Sync(unittest.TestCase):
    def score(self, cl, sv=None, actors=1):
        return S.score(S.parse(sv or server())[0], S.parse(cl)[1], actors)

    def test_in_sync(self):
        r = self.score(client(df=3.9, dx=15.9))
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["n"], 20)
        self.assertAlmostEqual(r["frame"], 3.9, places=1)
        self.assertAlmostEqual(r["place"], 15.9, places=1)

    def test_frames_off(self):
        self.assertFalse(self.score(client(df=4.3))["ok"])
        self.assertAlmostEqual(self.score(client(df=-3))["frame"], 3, places=1)   # over the loop seam too

    def test_place_off(self):
        self.assertFalse(self.score(client(dx=16.5))["ok"])

    def test_other_slot_fails(self):
        r = self.score(client(slot=0))
        self.assertEqual((r["ok"], r["slot"]), (False, 20))

    def test_too_few_or_missing_actor(self):
        self.assertFalse(self.score([])["ok"])
        self.assertFalse(self.score(client(), server(ents=(70, 71)), 2)["ok"])
        self.assertFalse(self.score(client(), server(ents=(70, 71)), 1)["ok"])   # an actor this client never drew
        self.assertTrue(self.score(client(ents=(70, 71)), server(ents=(70, 71)), 2)["ok"])

    def test_listen_host_log_has_both_sides(self):
        sv, cl, _, _, _ = S.parse(server() + client())
        self.assertEqual((len(sv), len(cl)), (20, 20))

    def test_span_on_the_line(self):
        """plan 3 Task 7: a boss line carries its slot's loop span (span=<GFR>); a slot not in SPAN wraps by it"""
        sv = [line("sv", 9, 10 + i * 0.5, (i * 7) % 212, 0.0, slot=0) + " span=212" for i in range(20)]
        cl = [line("cl", 9, 10 + i * 0.5, (i * 7 - 2) % 212, 0.0, slot=0) + " span=212" for i in range(20)]
        r = S.score(S.parse(sv)[0], S.parse(cl)[1], 1)
        self.assertTrue(r["ok"], r)
        self.assertAlmostEqual(r["frame"], 2, places=1)

    def test_fast_actor_gets_one_snapshot_of_travel(self):
        """fix round 1: a server line's v=<u/s> widens the place rule by v x one snapshot interval (SNAP); no v = 16 u"""
        sv = [line("sv", 9, 10 + i * 0.5, 0, i * 10.0, slot=0) + " span=0 v=600" for i in range(20)]
        near = [line("cl", 9, 10 + i * 0.5, 0, i * 10.0 + 30, slot=0) + " span=0" for i in range(20)]
        far = [line("cl", 9, 10 + i * 0.5, 0, i * 10.0 + 40, slot=0) + " span=0" for i in range(20)]
        self.assertAlmostEqual(S.UNITS + 600 * S.SNAP, 36.0, places=3)
        self.assertTrue(S.score(S.parse(sv)[0], S.parse(near)[1], 1)["ok"])
        self.assertFalse(S.score(S.parse(sv)[0], S.parse(far)[1], 1)["ok"])
        slow = [ln.replace(" v=600", "") for ln in sv]
        self.assertFalse(S.score(S.parse(slow)[0], S.parse(near)[1], 1)["ok"], "no v: the plain 16 u")

    def test_a_boss_must_agree_to_the_unit(self):
        """boss clock: a boss line (owner=0) without v=: both sides read the same frames at the mark: 1 u, 1 GFR"""
        def b(side, x=0.0, f=0.0):
            return [line(side, 9, 10 + i * 0.5, 30 + f, i * 100.0 + x, slot=0, owner=0) + " span=0" for i in range(20)]

        def ok(cl, sv=b("sv")):
            return S.score(S.parse(sv)[0], S.parse(cl)[1], 1)["ok"]
        self.assertTrue(ok(b("cl", 0.9, 0.9)))
        self.assertFalse(ok(b("cl", 1.2)))
        self.assertFalse(ok(b("cl", 0, 1.2)))
        self.assertTrue(ok(b("cl", 10), [ln + " v=0" for ln in b("sv")]), "an older log keeps its rule")

    def test_a_mark_on_a_motion_start_is_skipped(self):
        """live 2026-12-21: a motion that starts on the half second itself (+- the net's 32 bit time) is on one side there already"""
        def b(side, slot4):
            return [line(side, 9, 10 + i * 0.5, 30, 0.0, slot=slot4 if i == 4 else 0, owner=0) + " span=0" for i in range(20)]

        def run(t, slot=163):
            sv = b("sv", slot) + [f"kh2sora: BOSS motion slot=163 set=1 f0=1.0 speed=1.00 blend=0 t={t:.3f}"]
            p = S.parse(sv)
            return S.score(p[0], S.parse(b("cl", 0))[1], 1, p[3], p[4])
        r = run(12.002)
        self.assertTrue(r["ok"], r)
        self.assertEqual((r["starts"], r["slot"], r["n"]), (1, 0, 20))
        self.assertTrue(run(11.998)["ok"])
        self.assertFalse(run(12.010)["ok"], "a real difference")
        self.assertEqual(run(12.0, 0)["starts"], 0, "both sides agree: it counts as a pair")

    def test_the_same_motion_started_again_on_the_mark_is_skipped(self):
        """live 2026-12-23 (Axel's walk): the server is at its frame 1, the client still at the last one's 39.7"""
        def run(t):
            sv = [line("sv", 9, 10 + i * 0.5, 1.0 if i == 4 else 30, 0.0, slot=2, owner=0) + " span=40" for i in range(20)]
            sv.append(f"kh2sora: BOSS motion slot=2 set=1 f0=1.0 speed=1.00 blend=8 t={t:.3f}")
            p = S.parse(sv)
            return S.score(p[0], S.parse([line("cl", 9, 10 + i * 0.5, 39.7 if i == 4 else 30, 0.0, slot=2, owner=0) + " span=40" for i in range(20)])[1], 1, p[3], p[4])
        self.assertEqual((run(12.005)["ok"], run(12.005)["starts"]), (True, 1))
        self.assertFalse(run(12.010)["ok"], "a real difference")

    def test_window_only_count(self):
        """task 10 fix round 1 (M1): vt=<the mark's own tick speed>; a pair that passes with v (the 0.1 s window's) but not
        with vt counts as window_only; no vt (an older log) = v"""
        sv = [line("sv", 9, 10 + i * 0.5, 0, i * 10.0, slot=0) + " span=0 v=600 vt=0" for i in range(20)]
        near = [line("cl", 9, 10 + i * 0.5, 0, i * 10.0 + 30, slot=0) + " span=0" for i in range(20)]
        on = [line("cl", 9, 10 + i * 0.5, 0, i * 10.0 + 10, slot=0) + " span=0" for i in range(20)]
        r = S.score(S.parse(sv)[0], S.parse(near)[1], 1)
        self.assertTrue(r["ok"])
        self.assertEqual(r["window_only"], 20)
        self.assertEqual(S.score(S.parse(sv)[0], S.parse(on)[1], 1)["window_only"], 0, "within 16 u: not the window's")
        same = [ln.replace(" vt=0", " vt=600") for ln in sv]
        self.assertEqual(S.score(S.parse(same)[0], S.parse(near)[1], 1)["window_only"], 0)
        old = [ln.replace(" vt=0", "") for ln in sv]
        self.assertEqual(S.score(S.parse(old)[0], S.parse(near)[1], 1)["window_only"], 0)

    def test_mark_next_to_a_warp_is_skipped(self):
        """fix round 1: "ACTOR warp ent= t=" (the server's script warp): marks within WARP_WIN of it are not judged"""
        sv = [line("sv", 9, 10 + i * 0.5, 0, 0.0, slot=0) + " span=0" for i in range(20)]
        cl = [line("cl", 9, 10 + i * 0.5, 0, 300.0 if i == 4 else 0.0, slot=0) + " span=0" for i in range(20)]
        warp = ["kh2sora: ACTOR warp ent=9 t=12.03 d=300"]
        r = S.score(S.parse(sv + warp)[0], S.parse(cl)[1], 1, S.parse(sv + warp)[3])
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["skipped"], 1)
        far = ["kh2sora: ACTOR warp ent=9 t=12.40 d=300"]
        self.assertFalse(S.score(S.parse(sv + far)[0], S.parse(cl)[1], 1, S.parse(sv + far)[3])["ok"])

    def test_cost(self):
        f = lambda a, ms: f"kh2sora: ACTOR cost n=100 ms={ms:.3f} lua={0.02 * a:.3f} actors={a}"   # noqa: E731
        _, _, cost, _, _ = S.parse([f(0, 8.0), f(0, 8.2), f(2, 50.0), f(4, 8.7), f(4, 8.9)])
        self.assertAlmostEqual(S.loss(cost, 4), 0.7, places=3)
        self.assertIsNone(S.loss(cost, 3))


if __name__ == "__main__":
    unittest.main()
