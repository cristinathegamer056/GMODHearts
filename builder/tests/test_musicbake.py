"""builder/music/musicbake.py: KH2 tracks cut into an intro and a loop file. Optional: never stops a build.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_musicbake.py
The tracks are made up here, except in RealTrackTests (GMODSORA_BAKE = a Build-KH2 output with <bake>.work/kh2/.../bgm).
"""
import io
import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest
import wave
from contextlib import redirect_stdout
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
sys.path.insert(0, HERE)
import devpaths  # noqa: E402
from music import musicbake as mb  # noqa: E402
oggcut = mb.oggcut


class ListTests(unittest.TestCase):
    def test_list(self):
        d = mb.load_list()
        have = {mb.number(r[0]) for r in d["files"]}
        for s in d["sets"]:
            self.assertRegex(s["id"], r"^[a-z]{2,4}$")
            self.assertNotEqual(s["field"], s["battle"])
            self.assertLessEqual({s["field"], s["battle"]}, have)
        self.assertEqual(len(have), len(d["files"]))
        mine = {n for s in d["sets"] for n in (s["field"], s["battle"])}
        self.assertEqual(have, mine | set(d["extra"]))
        self.assertFalse(mine & set(d["extra"]))
        for rel, size, sha in d["files"]:
            self.assertRegex(rel, r"^kh2_[a-z]+/original/bgm/music\d{3}\.win32\.scd$")
            self.assertGreater(size, 100000)
            self.assertRegex(sha, r"^[0-9a-f]{64}$")

    def test_choose(self):
        ids = lambda w: [s["id"] for s in mb.choose(w)]
        self.assertEqual(ids("tt"), ["tt"])
        self.assertEqual(ids(" HB, tt ,tt"), ["tt", "hb"])            # list order, once each
        self.assertEqual([(s["name"], s["field"], s["battle"]) for s in mb.choose("mt")], [("Mysterious Tower", "133", "053")])   # KH2: 133 / 134, and 134 is 053 once more
        self.assertEqual(len(ids("all")), len(mb.load_list()["sets"]))
        self.assertEqual(ids("none"), [])
        with self.assertRaisesRegex(ValueError, "zz.*tt, mt, hb"):
            mb.choose("tt,zz")


def fake(n=400, short=(), loop=(3000, 99999), rate=48000, length=None):
    """a made-up Ogg Vorbis file: right block sizes, page positions and mode list, no real sound. Every packet is unique"""
    ident = b"\x01vorbis" + struct.pack("<IBIiii", 0, 2, rate, 0, 0, 0) + bytes([0xB8, 1])
    tags = [b"LoopStart=%d" % loop[0], b"LoopEnd=%d" % loop[1]] if loop else []
    comment = b"\x03vorbis" + struct.pack("<II", 0, len(tags)) + b"".join(struct.pack("<I", len(t)) + t for t in tags) + b"\x01"
    modes = 1 | (0 << 6) | (1 << (6 + 41)) | (1 << (6 + 41 + 33)) | (1 << (6 + 82))     # 2 modes: short, long (mapping 1); framing
    setup = b"\x05vorbis" + b"codebooks" * 4000 + (modes << 4).to_bytes(12, "little")
    size = [256 if i in short else 2048 for i in range(n)]
    audio = [bytes([0 if s == 256 else 2]) + struct.pack("<I", i) * (20 + i % 90) for i, s in enumerate(size)]
    end = [0]
    for a, b in zip(size, size[1:]):
        end.append(end[-1] + (a + b) // 4)
    if length:
        end[-1] = length
    return oggcut._mux([ident, comment, setup], audio, end), audio, end


def pages(ogg):
    p, out = 0, []
    while p < len(ogg):
        assert ogg[p:p + 4] == b"OggS"
        n = ogg[p + 26]
        size = 27 + n + sum(ogg[p + 27:p + 27 + n])
        raw = bytearray(ogg[p:p + size])
        raw[22:26] = bytes(4)
        assert struct.unpack_from("<I", ogg, p + 22)[0] == oggcut.crc(raw), "page checksum"
        out.append({"flags": ogg[p + 5], "gran": struct.unpack_from("<q", ogg, p + 6)[0], "seq": struct.unpack_from("<I", ogg, p + 18)[0],
                    "packets": sum(x < 255 for x in ogg[p + 27:p + 27 + n])})
        p += size
    return out


class CutTests(unittest.TestCase):
    def test_crc(self):
        self.assertEqual(oggcut.crc(b"123456789"), 0x89A1897F)          # CRC-32 of Ogg (poly 04C11DB7, start 0, no xor)

    def test_track(self):
        ogg, audio, end = fake(short={7, 8, 9, 50}, length=398000)
        t = oggcut.Track(ogg)
        self.assertEqual((t.rate, t.length, t.loop, t.audio), (48000, 398000, (3000, 99999), audio))
        self.assertEqual(t.end[:-1], end[:-1])
        self.assertIsNone(oggcut.Track(fake(loop=None)[0]).loop)

    def test_cut_positions(self):
        ogg, audio, end = fake(short={7, 8, 9, 50})
        t = oggcut.Track(ogg)
        for a, b in ((0, 5000), (5000, 90000), (end[8], end[20]), (end[8] + 1, end[20] + 1), (end[8] - 1, end[20] - 1), (3000, end[-1])):
            got = oggcut._packets(t.cut(a, b))[0][3:]
            k = audio.index(got[0])
            self.assertTrue(end[k] <= a < end[k + 1])                  # starts with the packet before the first sound
            self.assertEqual(got, audio[k:k + len(got)])       # KH2's own packets, unchanged
            self.assertTrue(end[k + len(got) - 2] < b <= end[k + len(got) - 1])
            p = pages(t.cut(a, b))
            self.assertEqual([x["seq"] for x in p], list(range(len(p))))
            self.assertEqual((p[0]["flags"], p[-1]["flags"]), (2, 4))
            self.assertEqual(p[-1]["gran"], b - a)                     # the end trim
            snd = next(x for x in p if x["gran"] > 0)
            self.assertEqual((snd["packets"], snd["gran"]), (2, end[k + 1] - a))   # the front trim, two packets on that page

    def Track_error(self, ogg, why):
        with self.assertRaisesRegex(ValueError, why):
            oggcut.Track(ogg)

    def test_refuses(self):
        self.Track_error(b"OggS", "not an Ogg Vorbis")
        self.Track_error(b"", "not an Ogg Vorbis")
        ogg = fake()[0]
        for n in (1, 100, 3000):                                       # inside the last page: never a silent end
            self.Track_error(ogg[:-n], "cut short")
        t = oggcut.Track(fake()[0])
        for a, b in ((-1, 5), (5, 5), (0, t.length + 1)):
            with self.assertRaises(ValueError):
                t.cut(a, b)
        with self.assertRaisesRegex(ValueError, "no loop"):
            mb.cut(fake(loop=None)[0])
        row = mb.cut(fake(loop=None)[0], once=True)[2]                  # a song KH2 plays once: over again from its start
        self.assertEqual((row["loop_start"], row["loop_len"]), (1, t.length - 1))
        with self.assertRaisesRegex(ValueError, "does not fit"):
            mb.cut(fake(loop=(10, 10 ** 8))[0])
        with self.assertRaisesRegex(ValueError, "no Ogg"):
            oggcut.unwrap(bytes(9000))

    def test_bake_cut(self):
        ogg = fake(n=1000, loop=(100001, 899999))[0]
        i, p, row = mb.cut(ogg)
        self.assertEqual(row, {"rate": 48000, "loop_start": 100001, "loop_len": 799999, "intro_len": 100001 + 6 * 48000})
        self.assertEqual((pages(i)[-1]["gran"], pages(p)[-1]["gran"]), (row["intro_len"], row["loop_len"]))
        self.assertEqual(mb.cut(fake(loop=(100000, 199999))[0])[2]["intro_len"], 200000)      # a short loop: to its end

    def test_unwrap(self):
        ogg = fake()[0]
        self.assertEqual(oggcut.unwrap(b"SEDB" + bytes(60) + ogg), ogg)
        head = struct.pack("<BBBB", 2, 0x20, 0x5A, 0) + bytes(12) + struct.pack("<II", 8, 300) + bytes(8)
        self.assertEqual(oggcut.unwrap(b"SEDB" + b"\1" * 60 + head + b"\1" * 8 + bytes(x ^ 0x5A for x in ogg[:300]) + ogg[300:]), ogg)


class BakeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.kit, self.work, self.out = (os.path.join(t, n) for n in ("kit", "work", "music"))
        p = os.path.join(self.kit, *mb.PICK)
        os.makedirs(os.path.dirname(p))
        open(p, "w").close()
        self.ogg = fake(loop=(3000, 9999), n=12, length=10000)[0]
        self.broken, self.bad, self.die = False, None, False
        self.cmds, self.wrote = [], []

    def tearDown(self):
        self.tmp.cleanup()

    def run_(self, cmd, env=None, stdin=None):
        """kh2pick writes the files"""
        exe = os.path.basename(cmd[0])
        self.cmds.append(exe)
        if self.broken:
            return 1, b"broken"
        with open(cmd[2], encoding="utf-8") as f:
            for r in json.load(f)["files"]:
                p = os.path.join(cmd[3], r[0])
                os.makedirs(os.path.dirname(p), exist_ok=True)
                self.wrote.append(os.path.relpath(p, self.work))
                if self.die:                                           # the PC goes off in the middle of a file
                    with open(p, "wb") as g:
                        g.write(b"SEDB" + self.ogg[:len(self.ogg) // 2])
                    raise KeyboardInterrupt
                with open(p, "wb") as g:
                    g.write(b"SEDB" + (b"no music" if self.bad and self.bad in r[0] else self.ogg))
        return 0, b""

    def bake(self, want="tt", **kw):
        b = io.StringIO()
        with redirect_stdout(b):
            r = mb.bake(self.kit, "img", self.work, self.out, want, run=self.run_, **kw)
        return r, b.getvalue().splitlines()

    def test_ok(self):
        r, lines = self.bake()
        self.assertEqual(r, "ok")
        self.assertEqual(sorted(os.listdir(self.out)), ["052_i.ogg", "052_l.ogg", "053_i.ogg", "053_l.ogg", "music.json"])
        with open(os.path.join(self.out, "music.json"), encoding="utf-8") as f:
            j = json.load(f)
        self.assertEqual([s["id"] for s in j["sets"]], ["tt"])
        self.assertEqual(j["tracks"]["052"], {"rate": 48000, "loop_start": 3000, "loop_len": 7000, "intro_len": 10000})
        self.assertEqual(len(lines), 1)
        self.assertRegex(lines[0], r"^music: 1 set \(tt\), 2 tracks, ")
        self.cmds.clear()
        self.bake()
        self.assertNotIn("kh2pick.exe", self.cmds)                     # already extracted

    def none(self, why, want="tt", **kw):
        r, lines = self.bake(want, **kw)
        self.assertEqual(r, "none")
        self.assertFalse(os.path.exists(self.out))
        self.assertEqual(len(lines), 1)
        self.assertRegex(lines[0], r"^music: no music \(.*" + why)

    def test_none_cases(self):
        self.none("-Music none", "none")
        self.none("PS2", ps2=True)
        self.assertEqual(self.cmds, [])
        os.remove(os.path.join(self.kit, *mb.PICK))
        self.none("kh2pick")
        self.assertEqual(self.cmds, [])

    def test_ps2_songs(self):
        """--ps2 --iso: made-up songs and banks on a made-up disc, rendered, encoded and cut; KH2's PC files are not asked for"""
        import ps2fix as fx
        ev = [(0, "program", 0), (9, "bgm_loop_mark")]
        for k in range(16):
            ev += [(6, "key_on", 50 + k * 7 % 12, 100), (30, "key_off_prev")]
        tracks = [fx.seq((0, "tempo", 125), (0, "end")), fx.seq(*ev, (0, "bgm_loop_jump"), (0, "end"))]
        body = b"".join(struct.pack("<I", len(t)) + t for t in tracks)
        song = struct.pack("<4sHHBBHHHI12x", b"BGM ", 52, 52, 2, 5, 0x28, 0x7F, 48, 0x20 + len(body)) + body
        bank = fx.make_wd(bank=52, n_instruments=1, regions=[fx.make_region(0, 0, 0x00FF, 0x5FCB, -(5 << 24), last=True, key_ranges=True)],
                          samples=fx.adpcm_block(2, 0, 7, [0, 2, 4, 6, 7, 6, 4, 2, 0, 14, 12, 10, 9, 10] * 2))
        data = {"KH2/bgm/music052.bgm": song, "KH2/bgm/wave0052.wd": bank}

        class Img:
            def __init__(self, iso):
                pass

            def read(self, name):
                return data[name]
        from music import ps2music
        rows = {}
        with mock.patch("ps2.idximg.Kh2Img", Img), mock.patch("ps2.iso.Iso", lambda p: p):
            os.makedirs(self.out)
            for n in ("052", "053"):
                n, rows[n], line = ps2music.one(("disc.iso", n, self.out, 6))
        self.assertIsInstance(rows["052"], dict, rows)
        self.assertIn("KeyError", rows["053"])                         # a missing song costs that set only
        row = rows["052"]
        with open(os.path.join(self.out, "052_l.ogg"), "rb") as f:
            self.assertEqual(pages(f.read())[-1]["gran"], row["loop_len"])
        with open(os.path.join(self.out, "052_i.ogg"), "rb") as f:
            self.assertEqual(pages(f.read())[-1]["gran"], row["intro_len"])
        with mock.patch.object(mb, "_ps2", lambda iso, need, out, log: rows):
            self.none("", ps2=True, iso="disc.iso")
            rows["053"] = row
            r, lines = self.bake(ps2=True, iso="disc.iso")
        self.assertEqual((r, self.cmds), ("ok", []))
        self.assertRegex(lines[0], r"^music: 1 set \(tt\), 2 tracks, ")

    def test_default_is_every_world(self):
        with redirect_stdout(io.StringIO()):
            mb.bake(self.kit, "img", self.work, self.out, run=self.run_)
        with open(os.path.join(self.out, "music.json"), encoding="utf-8") as f:
            j = json.load(f)
        self.assertEqual(len(j["sets"]), 14)
        self.assertEqual(len(j["tracks"]), 27 + len(mb.load_list()["extra"]))   # (the town and the tower share a battle song)
        self.assertIn("188", j["tracks"])                              # One-Winged Angel: a boss song, in no set
        self.bad = "music188"                                          # one bad song costs that song only
        os.remove(os.path.join(self.work, "kh2", "kh2_fifth", "original", "bgm", "music188.win32.scd"))
        with redirect_stdout(io.StringIO()):
            mb.bake(self.kit, "img", self.work, self.out, run=self.run_)
        with open(os.path.join(self.out, "music.json"), encoding="utf-8") as f:
            self.assertEqual(set(j["tracks"]) - set(json.load(f)["tracks"]), {"188"})

    def test_kh2pick_fails(self):
        self.broken = True
        self.none("left out: tt")

    def scd(self, n):
        rel = next(r[0] for r in mb.load_list()["files"] if mb.number(r[0]) == n)
        return os.path.join(self.work, "kh2", rel)

    def test_half_written_file_is_read_again(self):
        self.bake()
        with open(self.scd("052"), "wb") as f:
            f.write(b"SEDB" + self.ogg[:len(self.ogg) // 2])
        self.cmds.clear(), self.wrote.clear()
        r, lines = self.bake()
        self.assertEqual((r, self.cmds, len(self.wrote)), ("ok", ["kh2pick.exe"], 1))     # that file only, once
        self.assertNotIn("left out", lines[0])
        with open(self.scd("052"), "rb") as f:
            self.assertEqual(f.read(), b"SEDB" + self.ogg)

    def test_stopped_while_extracting_leaves_no_half_file(self):
        self.die = True
        with self.assertRaises(KeyboardInterrupt):
            self.bake()
        self.assertFalse(os.path.exists(self.scd("052")))
        self.die = False
        self.assertEqual(self.bake()[0], "ok")
        self.assertEqual([d for d in os.listdir(self.work) if "music" in d], [])          # the temporary folder is gone

    def test_bad_in_the_game_itself(self):
        self.bad = "music052"
        self.none("left out: tt")
        self.assertEqual(self.cmds, ["kh2pick.exe"] * 2)               # once more, not for ever
        self.assertFalse(os.path.exists(self.scd("052")))              # and the next build asks the game again
        self.assertTrue(os.path.exists(self.scd("053")))
        self.bad = None
        self.assertEqual(self.bake()[0], "ok")

    def test_a_full_disk_deletes_no_extracted_file(self):
        self.bake()
        self.cmds.clear()
        real, mb.open = open, None
        def full(p, mode="r", **kw):
            if str(p).endswith("_i.ogg"):
                raise OSError("disk full")
            return real(p, mode, **kw)
        mb.open = full
        try:
            self.none("left out: tt")
        finally:
            del mb.open
        self.assertEqual(self.cmds, [])
        self.assertTrue(os.path.exists(self.scd("052")))

    def test_one_bad_set_keeps_the_other(self):
        self.bad = "music153"
        r, lines = self.bake("tt,hb")
        self.assertEqual(r, "ok")
        self.assertIn("left out: hb", lines[0])
        self.assertEqual(sorted(os.listdir(self.out)), ["052_i.ogg", "052_l.ogg", "053_i.ogg", "053_l.ogg", "music.json"])   # nothing of hb

    def test_main_never_fails_a_build(self):
        r = subprocess.run([sys.executable, "-I", "-B", mb.__file__, "--kit", self.kit, "--image", "x", "--work", self.work,
                            "--out", self.out, "--music", "zz"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)                              # a wrong name is the caller's mistake: say so
        self.assertIn("zz", r.stdout)
        r = subprocess.run([sys.executable, "-I", "-B", mb.__file__, "--kit", self.kit, "--image", "x", "--work", self.work,
                            "--out", self.out, "--music", "tt"], capture_output=True, text=True)   # empty "exe" files: cannot start
        self.assertEqual((r.returncode, len(r.stdout.splitlines())), (0, 1), r.stdout + r.stderr)


BAKE = os.environ.get("GMODSORA_BAKE") or os.path.join(devpaths.ROOT, "build", "kh2")
KIT = os.environ.get("GMODSORA_KIT") or os.path.join(devpaths.ROOT, "build", "kit")
BASS = os.environ.get("GMODSORA_BASS") or os.path.join(devpaths.ROOT, "games", "g3", "bin", "win64", "bass.dll")     # GMod's own sound library (read only)
VGM = os.path.join(KIT, "vgmstream", "vgmstream-cli.exe")
SCD = {n: p for r in mb.load_list()["files"] for n in [mb.number(r[0])] for p in [os.path.join(BAKE + ".work", "kh2", r[0])]
       if os.path.isfile(p)}


def decode(path, tmp):
    """16-bit samples by vgmstream (libvorbis), the loop ignored"""
    import numpy as np
    w = os.path.join(tmp, "d.wav")
    subprocess.run([VGM, "-i", "-o", w, path], check=True, stdout=subprocess.DEVNULL)
    with wave.open(w, "rb") as f:
        return np.frombuffer(f.readframes(f.getnframes()), "<i2").reshape(-1, f.getnchannels()).astype(int)


@unittest.skipUnless(SCD and os.path.isfile(VGM), "needs a bake's KH2 music extract (Build-KH2) and the kit")
class RealTrackTests(unittest.TestCase):
    def test_cut_files_hold_the_original_samples(self):
        with tempfile.TemporaryDirectory() as t:
            for n, p in sorted(SCD.items()):
                row = mb._track(p, n, t, once=n in mb.load_list()["extra"])       # as bake() does: KH2 plays some of the extra songs once, they start over at their end
                a, b = row["loop_start"], row["loop_start"] + row["loop_len"]
                x = decode(p, t)
                for part, want in (("i", x[:row["intro_len"]]), ("l", x[a:b])):
                    y = decode(os.path.join(t, f"{n}_{part}.ogg"), t)
                    self.assertEqual(len(y), len(want), n + part)
                    self.assertLessEqual(abs(y - want).max(), 1, n + part)

    def test_a_fields_music_has_kh2s_own_loop(self):
        """only the players' extra songs may be ones that KH2 plays once"""
        need = {n for s in mb.load_list()["sets"] for n in (s["field"], s["battle"])} & set(SCD)
        self.assertTrue(need)
        for n in sorted(need):
            with open(SCD[n], "rb") as f:
                self.assertTrue(mb.oggcut.Track(mb.oggcut.unwrap(f.read())).loop, n)

    @unittest.skipUnless(os.path.isfile(BASS), "needs a GMod copy's bass.dll")
    def test_gmods_own_player_repeats_the_loop_without_a_gap(self):
        import ctypes as C
        import numpy as np
        with tempfile.TemporaryDirectory() as t:
            bass = C.WinDLL(BASS)
            bass.BASS_Init(0, 48000, 0, None, None)                    # device 0 = no sound
            bass.BASS_StreamCreateFile.restype = C.c_uint32
            bass.BASS_StreamCreateFile.argtypes = [C.c_int, C.c_wchar_p, C.c_uint64, C.c_uint64, C.c_uint32]
            bass.BASS_ChannelGetData.argtypes = [C.c_uint32, C.c_void_p, C.c_uint32]
            bass.BASS_ChannelSetPosition.argtypes = [C.c_uint32, C.c_uint64, C.c_uint32]

            def read(h, n):
                b, got = np.zeros((n, 2), "<i2"), 0
                while got < n:
                    r = bass.BASS_ChannelGetData(h, b[got:].ctypes.data, (n - got) * 4)
                    self.assertGreater(r, 0)
                    got += r // 4
                return b.astype(int)
            try:
                for n in [n for n in ("052", "053", "190") if n in SCD]:   # 190: the longest front trim
                    row = mb._track(SCD[n], n, t)
                    length = row["loop_len"]
                    x = decode(SCD[n], t)[row["loop_start"]:row["loop_start"] + length]
                    h = bass.BASS_StreamCreateFile(0, os.path.join(t, f"{n}_l.ogg"), 0, 0, 0x80000000 | 0x200000 | 4)   # decode, loop
                    self.assertTrue(h)
                    self.assertLessEqual(abs(read(h, 2 * length + 5000) - np.vstack([x, x, x[:5000]])).max(), 2, n)
                    at = length - 12345
                    self.assertTrue(bass.BASS_ChannelSetPosition(h, at * 4, 0))
                    self.assertLessEqual(abs(read(h, 20000) - np.vstack([x[at:], x[:20000 - 12345]])).max(), 2, n + " after a seek")
                    bass.BASS_StreamFree(h)
            finally:
                bass.BASS_Free()


if __name__ == "__main__":
    unittest.main()
