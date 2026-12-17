"""The music of a PS2 build: the disc's notes and instruments, played by our model of the PS2's sound driver and chip
(builder/ps2/bgm.py, bgmrender.py), written as the same intro + loop files as the PC's (vorbisenc.py, oggcut.py).

  tracks(iso, numbers, out, jobs, log) -> {number: the track's row in music.json, or the error text}
Called by musicbake.py --ps2 --iso. One process per song; a song needs about 10 s and up to 1.7 GB (measured),
so how many run at once depends on the memory that is free.
"""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
for _p in (HERE, os.path.dirname(HERE)):
    if _p not in sys.path:
        sys.path.insert(0, _p)

WAIT = 300                          # s without one song done = a worker was killed (memory): what is missing is left out
JOBS = 4                            # at once, at most
NEED = 1.8e9                        # bytes a process may need


def free_memory():
    """bytes Windows can still hand out without the page file (0 = unknown)"""
    import ctypes
    try:
        m = (ctypes.c_uint64 * 8)()             # MEMORYSTATUSEX: u32 size, u32 load, then total and free: physical, page file, ...
        ctypes.cast(m, ctypes.POINTER(ctypes.c_uint32))[0] = 64
        return min(m[2], m[4]) if ctypes.windll.kernel32.GlobalMemoryStatusEx(m) else 0
    except (AttributeError, OSError):
        return 0


def files(rendered, rate=48000, overlap=6):
    """a bgmrender.Rendered -> (intro file, loop file, row): one encode, both cut from it to the sample"""
    import numpy as np

    import oggcut
    import vorbisenc
    a, b = rendered.loop_start, rendered.loop_start + rendered.loop_len
    pcm = np.clip(np.round(rendered.pcm), -32768, 32767)
    t = oggcut.Track(vorbisenc.encode(pcm, rate))
    i = min(b, a + overlap * rate)
    return t.cut(0, i), t.cut(a, b), {"rate": rate, "loop_start": a, "loop_len": b - a, "intro_len": i}


def one(job):
    iso, n, out, overlap = job
    t = time.time()
    try:
        from ps2 import bgm, bgmrender, idximg, vsb, wd
        from ps2.iso import Iso
        img = idximg.Kh2Img(Iso(iso))
        song = bgm.Song(img.read("KH2/bgm/music%s.bgm" % n), "music" + n)
        clips = None
        if any(e[1] == "iop_voice_play" for t in song.tracks for e in t):          # Lazy Afternoons: recorded solo parts
            clips = vsb.Vsb(img.read("KH2/bgm/music%s.vsb" % n))
        r = bgmrender.render(song, wd.Wd(img.read("KH2/bgm/wave%04d.wd" % song.wd_id)), clip_bank=clips)
        intro, loop, row = files(r, overlap=overlap)
        for part, d in (("i", intro), ("l", loop)):
            with open(os.path.join(out, "%s_%s.ogg" % (n, part)), "wb") as f:
                f.write(d)
    except Exception as e:  # optional, per song
        return n, "%s: %s" % (type(e).__name__, e), None
    return n, row, "%s: %.1f s, loop %.3f + %.3f s, %s" % (n, time.time() - t, row["loop_start"] / 48000,
                                                           row["loop_len"] / 48000, r.info)


def tracks(iso, numbers, out, overlap=6, jobs=0, log=lambda s: None):
    import multiprocessing
    todo = [(iso, n, out, overlap) for n in sorted(numbers)]
    jobs = min(jobs or min(JOBS, max(1, int(free_memory() / NEED))), max(1, (os.cpu_count() or 2) - 1), len(todo) or 1)
    got = {}
    with multiprocessing.Pool(jobs, maxtasksperchild=1) as pool:
        songs = pool.imap_unordered(one, todo, chunksize=1)
        for _ in todo:
            try:
                n, row, line = songs.next(timeout=WAIT)
            except multiprocessing.TimeoutError:         # Pool waits forever for a job whose process is gone
                log("no song done for %d s: the rest is left out" % WAIT)
                break
            got[n] = row
            log(line or "%s: %s" % (n, row))
    return got
