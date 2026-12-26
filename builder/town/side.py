"""Work done side by side, each piece in a process of its own, with the results and the log of one after the other. Used by bake.py and gmod/towndata.py.

  jobs() -> how many at a time    half of the PC's cores, MOST at the most, and only as many as there is memory for; the environment variable JOBS says it itself (1 = none beside)
  each(fn, tasks, jobs) -> fn(*task) for each task, in their order. What fn prints comes in that order too. fn has to be a module's own, and has to begin anew when it is called twice:
                                  a process that cannot be started, that ends in the middle (no memory, an antivirus) or hangs (LIMIT) costs nothing: the others are ended, and what is
                                  left is done here, one after the other. If this program itself is ended, they end too
Only a program with `if __name__ == "__main__"` may ask for more than one job: Windows starts each process by reading that program once more.
"""
import contextlib
import ctypes
import io
import multiprocessing
import os
import sys
import threading
import time
from concurrent import futures

JOBS = "GMODSORA_TOWN_JOBS"
BUILDER = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))   # (whatever stands in front of it by now)
MOST, EACH = 4, 1.2e9    # processes ; bytes of memory that have to be free for each (ours. DATA: an area takes 0.2 GB, the Terrace's two passages 0.7)


def free():
    """bytes of memory nobody uses | None"""
    try:
        s = (ctypes.c_uint64 * 8)()                       # MEMORYSTATUSEX: its size and the load, all, what is free, ..
        ctypes.cast(s, ctypes.POINTER(ctypes.c_uint32))[0] = 64
        return s[2] if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(s)) else None
    except (AttributeError, OSError):
        return None


def jobs():
    n = os.environ.get(JOBS, "")
    if n.isdigit() and int(n) > 0:
        return int(n)
    return max(1, min(MOST, (os.cpu_count() or 1) // 2, int((free() or 0) // EACH)))


LIMIT = 1800             # s for one piece: then its process hangs (ours. DATA: the longest, the Terrace's two passages, takes 20 s; a PC would have to be 90 times slower)
LEAVE = 10               # s for a process that has nothing more to do, to end by itself


def watch():
    """in a process beside: ends it when the program that has started it is gone. By itself it would do what is waiting and then stay for good, with the kit's files open"""
    def wait():
        multiprocessing.parent_process().join()
        os._exit(1)
    threading.Thread(target=wait, daemon=True).start()


# what a process beside does first. As text: before it loads anything of ours it has to know where that is, and that it leaves as few files behind as this program
_BEGIN = "import sys; sys.dont_write_bytecode = %r; sys.path.insert(0, %r); from town import side; side.watch()"


def _end(processes, wait=0):
    """they have ended when this comes back; wait = s in which they may do it by themselves"""
    end = time.monotonic() + wait
    for p in processes:
        p.join(max(0, end - time.monotonic()))
    for p in processes:
        if p.is_alive():
            p.kill()
    for p in processes:
        p.join(LEAVE)


def _said(fn, task):
    text = io.StringIO()
    with contextlib.redirect_stdout(text):
        got = fn(*task)
    return got, text.getvalue()


def each(fn, tasks, jobs):
    tasks, pool, ahead, beside = list(tasks), None, [], []
    if jobs > 1 and len(tasks) > 1:
        try:
            before = set(multiprocessing.active_children())
            pool = futures.ProcessPoolExecutor(min(jobs, len(tasks)), multiprocessing.get_context("spawn"), initializer=exec, initargs=(_BEGIN % (sys.dont_write_bytecode, BUILDER),))
            try:
                ahead = [pool.submit(_said, fn, t) for t in tasks]
            finally:
                beside = [p for p in multiprocessing.active_children() if p not in before]
        except Exception as e:
            print("one after the other: no processes beside: %s: %s" % (type(e).__name__, e))
            _end(beside)
            ahead = []
    through = False
    try:
        for i, t in enumerate(tasks):
            if ahead:
                try:
                    got, text = ahead[i].result(LIMIT)       # (they are begun in this order: whoever is waited for is at work)
                    print(text, end="")
                    yield got
                    continue
                except Exception as e:
                    broken = isinstance(e, futures.process.BrokenProcessPool)
                    if broken or not ahead[i].done():
                        print("one after the other from here on: a process beside %s" % ("has ended: %s" % e if broken else "takes longer than %d s" % LIMIT))
                        _end(beside)                             # (before anything is done again: none of them writes any more)
                        ahead = []
                    else:
                        print("once again, by itself: %s: %s" % (type(e).__name__, e))
            yield fn(*t)
        through = True
    finally:
        if pool:
            pool.shutdown(wait=False, cancel_futures=True)
            _end(beside, LEAVE if through else 0)
