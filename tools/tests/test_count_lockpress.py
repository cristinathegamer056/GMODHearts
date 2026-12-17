# python -I -m unittest discover -s tools/tests -p test_count_lockpress.py
import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import count_lockpress as c  # noqa: E402

CLIENT = "kh2sora: LOCKCMD sent n=100 lock=1 sw=0\nkh2sora: LOCKCMD sent n=140 lock=0 sw=1\n"
PRESS = "kh2sora: LOCK press ply=2 n=100 lock=1 sw=0\nkh2sora: LOCK press ply=2 n=143 lock=0 sw=1\n"
ON, SW = "kh2sora: LOCK on ent=NPC [168][npc_citizen]\n", "kh2sora: LOCK switch ent=NPC [169][npc_kleiner]\n"


class Count(unittest.TestCase):
    def run_main(self, client, host, *extra):
        with tempfile.TemporaryDirectory() as d:
            a, b = os.path.join(d, "c.log"), os.path.join(d, "h.log")
            for p, t in ((a, client), (b, host)):
                with open(p, "w", encoding="utf-8") as f:
                    f.write(t)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = c.main([a, b, "2", *extra])
            return code, out.getvalue()

    def test_a_run_with_locks_and_switches_passes(self):
        code, out = self.run_main(CLIENT, PRESS + ON + SW)
        self.assertEqual(code, 0)
        self.assertIn("first command 1, a later one 1, lost 0", out)
        self.assertIn("LOCK on 1, LOCK switch 1", out)

    def test_presses_without_a_real_lock_fail(self):   # live run 2026-12-15: 342 presses counted, the NPCs neutral, nobody locked
        for host in (PRESS, PRESS + ON, PRESS + SW):
            code, out = self.run_main(CLIENT, host)
            self.assertEqual(code, 1)
            self.assertIn("FAIL: nothing locked or switched", out)

    def test_part_counts_only_between_its_echoes(self):
        host = ON + SW + "kh2sora: ECHO LL3 switch\n" + ON + SW + SW + "kh2sora: ECHO LL3 end\n" + SW
        self.assertEqual(c.real_locks(host.splitlines(), "LL3"), (1, 2))
        self.assertEqual(c.real_locks(host.splitlines()), (2, 4))


if __name__ == "__main__":
    unittest.main()
