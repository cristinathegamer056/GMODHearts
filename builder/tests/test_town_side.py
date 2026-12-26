"""builder/town/side.py: work done side by side in processes of its own, with the result and the log of one after the other"""
import contextlib
import ctypes
import io
import multiprocessing
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
from town import side   # noqa: E402


def work(n, how=""):
    child = multiprocessing.parent_process() is not None
    if how == "dies" and child:
        os._exit(3)                                  # as Windows does it to one that takes too much
    if how == "no memory" and child:
        raise MemoryError
    if how == "too late" and child:                  # (its own words, not a process that hangs)
        raise TimeoutError
    if how == "hangs" and child:
        time.sleep(120)
    if how == "slow" and child:
        time.sleep(4)
    if how in ("dies", "hangs"):                     # (done again here)
        print("beside: %d" % len(multiprocessing.active_children()))
    time.sleep(0.2 if n == 0 else 0)
    print("this is %d" % n)
    return n * 10, child


def mark(folder, n):
    """a piece for a program that is ended: says who does it, takes a while, says that it is through"""
    with open(os.path.join(folder, "pid%d" % os.getpid()), "w"):
        pass
    time.sleep(1.5)
    with open(os.path.join(folder, "through%d" % n), "w"):
        pass


def runs(pid):
    """is that process there"""
    k = ctypes.windll.kernel32
    k.OpenProcess.restype, code = ctypes.c_void_p, ctypes.c_uint32()
    h = ctypes.c_void_p(k.OpenProcess(0x1000, False, pid))           # PROCESS_QUERY_LIMITED_INFORMATION
    if not h:
        return False
    k.GetExitCodeProcess(h, ctypes.byref(code))
    k.CloseHandle(h)
    return code.value == 259                                         # STILL_ACTIVE


class Side(unittest.TestCase):
    def go(self, tasks, jobs):
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            got = list(side.each(work, tasks, jobs))
        return got, said.getvalue().splitlines()

    def test_in_order(self):
        got, said = self.go([(0,), (1,), (2,)], 2)
        self.assertEqual(got, [(0, True), (10, True), (20, True)])
        self.assertEqual(said, ["this is 0", "this is 1", "this is 2"])

    def test_leaves_no_more_files_than_the_program_itself(self):
        for no in (True, False):
            with mock.patch.object(sys, "dont_write_bytecode", no):
                self.assertEqual(list(side.each(eval, [("__import__('sys').dont_write_bytecode",)] * 2, 2)), [no, no])

    def test_finds_the_same_modules_whatever_stands_before_them(self):
        """somebody has put a folder with a module of the same name in front since the program began"""
        with tempfile.TemporaryDirectory() as d, mock.patch.object(sys, "path", [d, *sys.path]):
            with open(os.path.join(d, "town.py"), "w") as f:
                f.write("raise ImportError('another one')")
            said = io.StringIO()
            with contextlib.redirect_stdout(said):
                self.assertEqual([n for n in side.each(side.free, [(), ()], 2) if n is None], [])
            self.assertEqual(said.getvalue(), "")

    def test_one_after_the_other(self):
        for tasks, jobs in (([(0,), (1,)], 1), ([(1,)], 4)):
            self.assertEqual([child for _n, child in self.go(tasks, jobs)[0]], [False] * len(tasks))

    def test_a_process_that_dies_costs_nothing(self):
        for how in ("dies", "no memory", "too late"):
            got, said = self.go([(0,), (1, how), (2,), (3,)], 2)
            self.assertEqual([n for n, _c in got], [0, 10, 20, 30])
            self.assertFalse(got[1][1], "done again here")
            self.assertEqual([s for s in said if s.startswith("this")], ["this is %d" % n for n in range(4)])
            self.assertTrue([s for s in said if "one after the other" in s or "again" in s], said)

    def test_the_others_have_ended_before_a_piece_is_done_again(self):
        """else one of them could still write into the folder"""
        got, said = self.go([(0, "dies"), (1, "slow"), (2,)], 2)
        self.assertEqual(got, [(0, False), (10, False), (20, False)])
        self.assertIn("beside: 0", said)

    def test_a_process_that_hangs(self):
        t = time.monotonic()
        with mock.patch.object(side, "LIMIT", 3):
            got, said = self.go([(0,), (1, "hangs"), (2,)], 2)
        self.assertLess(time.monotonic() - t, 60)
        self.assertEqual([n for n, _c in got], [0, 10, 20])
        self.assertIn("beside: 0", said)
        self.assertTrue([s for s in said if "takes longer than" in s], said)
        self.assertEqual(multiprocessing.active_children(), [])

    def test_whoever_stops_asking_leaves_nobody_behind(self):
        t = time.monotonic()
        pieces = side.each(work, [(0,), (1, "hangs"), (2, "hangs")], 2)
        with contextlib.redirect_stdout(io.StringIO()):
            next(pieces)
        pieces.close()
        self.assertLess(time.monotonic() - t, 60)
        self.assertEqual(multiprocessing.active_children(), [])

    @unittest.skipUnless(os.name == "nt", "Windows")
    def test_the_program_itself_is_ended(self):
        """by the Task Manager, an antivirus: the processes beside end too, and begin nothing more"""
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "program.py")
            with open(p, "w") as f:
                f.write("import sys\nsys.path[:0] = %r\nfrom town import side\nimport test_town_side as t\nif __name__ == '__main__':\n    list(side.each(t.mark, [(%r, n) for n in range(12)], 2))\n" % (
                    [os.path.dirname(HERE), HERE], d))
            run = subprocess.Popen([sys.executable, p])
            try:
                self.wait(lambda: sum(n.startswith("pid") for n in os.listdir(d)) == 2)
                pids = [int(n[3:]) for n in os.listdir(d) if n.startswith("pid")]
                self.assertTrue(all(map(runs, pids)))
            finally:
                run.kill()
                run.wait()
            try:
                self.wait(lambda: not any(map(runs, pids)), 10)
            finally:
                for n in filter(runs, pids):
                    os.kill(n, signal.SIGTERM)
            done = sorted(os.listdir(d))
            time.sleep(2)
            self.assertEqual(sorted(os.listdir(d)), done)
            self.assertLess(sum(n.startswith("through") for n in done), 12)

    def wait(self, what, most=60):
        end = time.monotonic() + most
        while not what():
            self.assertLess(time.monotonic(), end, "it does not come")
            time.sleep(0.1)

    def test_no_processes_at_all(self):
        with mock.patch.object(side.futures, "ProcessPoolExecutor", side_effect=OSError("not allowed")):
            self.assertEqual([c for _n, c in self.go([(0,), (1,)], 3)[0]], [False, False])

    def test_how_many(self):
        for cores, free, env, want in ((12, 20, None, 4), (4, 20, None, 2), (12, 2.5, None, 2), (12, 0.5, None, 1), (1, 20, None, 1), (None, 20, None, 1), (12, 20, "1", 1), (2, 1, "3", 3), (12, 20, "x", 4),
                                      (12, None, None, 1)):
            with mock.patch.object(side.os, "cpu_count", return_value=cores), mock.patch.object(side, "free", return_value=free and free * 1e9), \
                    mock.patch.dict(side.os.environ, {side.JOBS: env} if env else {}):
                if not env:
                    side.os.environ.pop(side.JOBS, None)
                self.assertEqual(side.jobs(), want, (cores, free, env))
        self.assertGreater(side.free() or 1e9, 1e7)


if __name__ == "__main__":
    unittest.main()
