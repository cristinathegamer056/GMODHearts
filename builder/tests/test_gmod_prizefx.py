"""KH2's Drive, HP and MP orbs, and the rows of what an enemy drops (gmod/prizefx.py): made-up effect files only, no KH2 bytes."""
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_gmod_fxdata as rec  # noqa: E402
import test_gmod_ppp as made  # noqa: E402
from gmod import fxdata, ppp, prizefx  # noqa: E402

BRIGHT, DIM = (200, 128, 64, 128), (100, 64, 32, 128)


def key(drive=(3, 3), sizes=(0.5, 2.0), rows=11):
    """the key of command 203: nine kinds, then what is no prize"""
    k = struct.pack("<I", 0)
    for i in range(rows):
        shape, size = (drive[i - 7], sizes[i - 7]) if i in (7, 8) else (0, 1.0)
        k += struct.pack("<i4Bf", shape, 128, 128, 128, 128, size)
    return k


def prize(k=None, cid=prizefx.COMMAND, length=0x200):
    shapes = [made.shape(i, [(length, 0, BRIGHT, 0x44), (length, -1, DIM, 0x48)]) for i in range(4)]
    d = made.dpd([made.effect(10 * made.STEP, [made.program([(cid, [k or key()], (0, 0))])], loops=1)], textures=[made.texture()], shapes=shapes)
    return made.pax(d, elements=((7, 0),))


def system():
    """element 6 = a loop of ten steps that shows a square, tied to bone word 0x4001; 1 = the same picture, in the recording"""
    d = made.dpd([made.effect(10 * made.STEP, [made.sprite(loop=0, end=3 * made.STEP)], loops=1)], textures=[made.texture()],
                 shapes=[made.shape(0, [(0x200, -1, (128, 128, 128, 128), 0x48)])])
    raw = bytearray(made.pax(d, elements=((7, 6),), flags=1))
    raw[0x20 + 0x10 + 6:0x20 + 0x10 + 8] = struct.pack("<H", 0x4001)
    return bytes(raw)


class Drive(unittest.TestCase):
    def build(self, files, hd=None):
        """the whole step: a recording without the orbs + the files -> gen/fx.lua, the log, the pictures written"""
        with tempfile.TemporaryDirectory() as t:
            bake, out = rec.make_bake(t), os.path.join(t, "out")
            kh2 = os.path.join(t, "kh2")
            for rel, raw in files.items():
                p = os.path.join(kh2, "kh2_first", "original", *rel.split("/"))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(raw)
            if hd:
                p = os.path.join(kh2, "kh2_first", "remastered", "obj", "PRIZE.mdlx")
                os.makedirs(p)
                with open(os.path.join(p, "-0.dds"), "wb") as f:
                    f.write(hd)
            lines = []
            self.assertEqual(fxdata.build(bake, out, os.path.join(t, "work"), kh2=kh2, log=lines.append), "ok")
            tga = os.path.join(t, "work", "materialsrc", "kh2sora", "fx")
            pics = {}
            for n in os.listdir(tga):
                if n.endswith(".tga"):
                    with open(os.path.join(tga, n), "rb") as f:
                        pics[n[:-4]] = f.read()
            return rec.lua_dump(os.path.join(out, "lua", "kh2sora", "gen", "fx.lua"))["elements"], lines, pics

    def test_the_orb(self):
        els, _lines, pics = self.build({prizefx.PRIZE: prize()})
        e = els["orb"]
        self.assertEqual((e["small"], e["big"], len(e["frames"])), (0.5, 2, 4))     # two frames of the shape, each for two calls of 60 a second
        (b,), (b1,), (b2,) = (e["frames"][i]["batches"] for i in (0, 1, 2))
        self.assertEqual((b["blend"], b["flags"], b1["verts"]), (1, 1, b["verts"]))
        self.assertEqual(b2["blend"], 0)
        self.assertEqual(b["verts"][:5], [0, 0, 0, -1, 1])          # around its middle, up = up
        self.assertEqual(b["verts"][7:11], [200, 128, 64, 255])     # KH2's own numbers: 128 = full, up to twice as bright
        self.assertNotIn("bound", e)
        self.assertIn(b["tex"], pics)

    def test_the_hd_picture_wins(self):
        _e, _l, mine = self.build({prizefx.PRIZE: prize()})
        els, _l, pics = self.build({prizefx.PRIZE: prize()}, hd=self.hd())
        tex = els["orb"]["frames"][0]["batches"][0]["tex"]
        self.assertNotEqual(pics[tex], mine[tex])

    @staticmethod
    def hd(k=2):
        """a picture of the page's shape, k times its size"""
        w, h = ppp.tex_key(made.TEX0)[2:]
        return rec.dds32(w * k, h * k, bytes((1, 2, 3, 255)) * (w * h * k * k))

    def test_a_damaged_hd_picture_costs_only_itself(self):
        """it was opened only later, where it took all of Sora's effects with it"""
        good, no = self.hd(), self.build({prizefx.PRIZE: prize()})[2]
        for name, bad in (("no DDS", b"rubbish" * 40), ("cut short", good[:200]), ("only its head", good[:90]), ("empty", b" "), ("0 x 0", rec.dds32(0, 0, b"")),
                          ("another shape", rec.dds32(4, 4, bytes(64)))):
            with self.subTest(name):
                els, lines, pics = self.build({prizefx.PRIZE: prize()}, hd=bad)
                tex = els["orb"]["frames"][0]["batches"][0]["tex"]
                self.assertEqual(pics[tex], no[tex], "the file's own picture")
                self.assertIn("hit", els)
                self.assertEqual(sum("WARNING" in ln and "HD picture" in ln for ln in lines), 1, lines)

    def test_the_glow_on_him(self):
        els, _l, _p = self.build({prizefx.PRIZE: prize(), prizefx.SYSTEM: system()})
        small, big = els["orbglow"], els["orbglow_big"]
        self.assertTrue(small["bound"] and big["bound"])
        self.assertEqual(len(big["frames"]) - len(small["frames"]), 30)         # it goes on 30 frames longer, then ends the same way
        self.assertGreater(len(small["frames"]), 30)
        self.assertLess(len(small["frames"]), 60)

    def test_what_is_missing_is_left_out(self):
        with mock.patch.object(prizefx, "orb", side_effect=TypeError("anything")):
            els, lines, _p = self.build({prizefx.PRIZE: prize()})
            self.assertIn("hit", els)
            self.assertEqual(sum("WARNING" in ln and "Drive orbs" in ln for ln in lines), 1, lines)
        for files, there, says in (({}, set(), "Drive orbs"), ({prizefx.PRIZE: prize(cid=142)}, set(), "Drive orbs"), ({prizefx.PRIZE: prize(key(drive=(3, 2)))}, set(), "Drive orbs"),
                                   ({prizefx.PRIZE: prize()}, {"orb"}, "takes a Drive orb")):
            els, lines, _p = self.build(files)
            self.assertEqual({k for k in els if k.startswith("orb")}, there)
            self.assertEqual(sum("WARNING" in ln and says in ln for ln in lines), 1, lines)
            self.assertIn("hit", els)       # the rest is there

    def test_kinds(self):
        ks = prizefx.kinds(ppp.Pax(prize()))
        self.assertEqual((len(ks), ks[7], ks[8]), (9, (3, bytes((128,) * 4), 0.5), (3, bytes((128,) * 4), 2.0)))


def two_pages():
    """HP = shape 1 (0.5 / 1.5) on the first page as Drive, MP = shape 2 (0.25 / 0.75) on a page of its own"""
    ks = [(1, 0.5), (1, 1.5), (0, 1.0), (0, 1.0), (0, 1.0), (2, 0.25), (2, 0.75), (3, 0.5), (3, 2.0)]
    k = struct.pack("<I", 0) + b"".join(struct.pack("<i4Bf", s, 128, 128, 128, 128, z) for s, z in ks)
    shapes = [made.shape(i, [(0x200, 0, BRIGHT, 0x44)] * (i + 1)) for i in range(4)]
    old, new = struct.pack("<Q", made.TEX0), struct.pack("<Q", made.TEX0 + 32)
    assert shapes[2].count(old) == 3
    shapes[2] = shapes[2].replace(old, new)
    page = bytearray(made.texture(red=9))
    struct.pack_into("<h", page, 0, made.TBP + 32)
    d = made.dpd([made.effect(10 * made.STEP, [made.program([(prizefx.COMMAND, [k], (0, 0))])], loops=1)], textures=[made.texture(), bytes(page)], shapes=shapes)
    return made.pax(d, elements=((7, 0),))


class Others(Drive):
    """HP and MP orbs beside the Drive orb (whose own tests run here once more)"""

    def test_each_kind_its_own_element(self):
        els, lines, pics = self.build({prizefx.PRIZE: two_pages()})
        got = {k: (els[k]["small"], els[k]["big"], len(els[k]["frames"])) for k in ("hporb", "mporb", "orb")}
        self.assertEqual(got, {"hporb": (0.5, 1.5, 4), "mporb": (0.25, 0.75, 6), "orb": (0.5, 2, 8)})
        tex = {k: els[k]["frames"][0]["batches"][0]["tex"] for k in got}
        self.assertEqual(tex["hporb"], tex["orb"], "one page, one picture")
        self.assertNotEqual(pics[tex["mporb"]], pics[tex["orb"]])
        self.assertEqual([ln for ln in lines if "WARNING" in ln and "look for" in ln], [])

    def test_the_hd_picture_of_its_own_page(self):
        """-0.dds is the file's first page, -1.dds its second (checked on the PC's files): never the first one for all"""
        plain = self.build({prizefx.PRIZE: two_pages()})[2]
        els, _l, pics = self.build({prizefx.PRIZE: two_pages()}, hd=self.hd())
        tex = {k: els[k]["frames"][0]["batches"][0]["tex"] for k in ("hporb", "mporb")}
        self.assertNotIn(pics[tex["hporb"]], plain.values())
        self.assertIn(pics[tex["mporb"]], plain.values(), "there is no -1.dds here: the file's own")

    def test_one_kinds_failure_costs_only_that_kind(self):
        real = prizefx.orb

        def orb(src, pax, kh2, sort, *a):
            if sort == "mporb":
                raise ValueError("anything")
            return real(src, pax, kh2, sort, *a)
        with mock.patch.object(prizefx, "orb", side_effect=orb):
            els, lines, _p = self.build({prizefx.PRIZE: two_pages()})
        self.assertEqual({"orb", "hporb", "mporb"} & set(els), {"orb", "hporb"})
        self.assertEqual(sum("WARNING" in ln and "MP orbs" in ln for ln in lines), 1, lines)

    def test_no_file_is_one_line(self):
        _e, lines, _p = self.build({})
        self.assertEqual(sum("WARNING" in ln and "orbs" in ln for ln in lines), 1, lines)


def battle(rows, name=b"przt", count=None):
    body = struct.pack("<ii", 2, len(rows) if count is None else count)
    for r in rows:
        body += struct.pack("<H9Bx6H", *r)
    return b"BAR\x01" + struct.pack("<i8x", 1) + struct.pack("<HH4sII", 2, 0, name, 32, len(body)) + body


class Rows(unittest.TestCase):
    ROWS = [(3, 1, 2, 9, 9, 9, 3, 4, 5, 6, 77, 50, 0, 0, 0, 0), (72, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)]

    def write(self, raw, old=False):
        with tempfile.TemporaryDirectory() as t:
            kh2, out, lines = os.path.join(t, "kh2"), os.path.join(t, "out"), []
            path = os.path.join(out, *prizefx.GEN)
            if raw is not None:
                os.makedirs(os.path.join(kh2, "kh2_first", "original"))
                with open(os.path.join(kh2, "kh2_first", "original", "00battle.bin"), "wb") as f:
                    f.write(raw)
            if old:
                os.makedirs(os.path.dirname(path))
                with open(path, "w") as f:
                    f.write("return {}")
            r = prizefx.write_rows(kh2, out, lines.append)
            return r, (rec.lua_dump(path) if os.path.isfile(path) else None), lines

    def test_what_a_row_drops(self):
        r, t, _l = self.write(battle(self.ROWS))
        self.assertEqual(r, "ok")
        rows = {int(k): v for k, v in t["rows"].items()}
        self.assertEqual(rows, {3: [1, 2, 3, 4, 5, 6], 72: [0] * 6})     # no munny, no items; a row with nothing is a row

    def test_a_failure_is_one_line_and_no_old_file(self):
        for name, raw in (("no file", None), ("no table", battle(self.ROWS, name=b"xxxx")), ("too short", battle(self.ROWS, count=9)), ("no BAR", b"rubbish")):
            with self.subTest(name):
                r, t, lines = self.write(raw, old=True)
                self.assertEqual((r, t), ("failed", None))
                self.assertEqual(sum("WARNING" in ln for ln in lines), 1, lines)

    def test_the_players_own_files(self):
        kh2 = os.environ.get("KH2SORA_KH2")
        if not kh2:
            self.skipTest("KH2SORA_KH2 names no KH2 extract")
        rows = prizefx.rows(kh2)
        self.assertGreater(len(rows), 100)
        self.assertIn(72, rows)


class Sounds(unittest.TestCase):
    def test_their_sounds_are_mined(self):
        import importlib.util
        path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "sorabuild", "sounds", "mine", "mine_misc.py")
        spec = importlib.util.spec_from_file_location("mine_misc_orbs", path)
        mm = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mm)
        want = {("hporb_land", 12), ("hporb_get", 16), ("mporb_land", 13), ("mporb_get", 17)}
        self.assertLessEqual(want, set(mm.SYSTEM))
        self.assertLessEqual({n for n, _i in want}, mm.OPTIONAL)



class InTheConvert(unittest.TestCase):
    def test_the_convert_writes_the_rows(self):
        """builder/gmod/compile.py makes gen/prize.lua: after write_fx, from the KH2 files of this bake or the folder it is told"""
        import inspect
        from argparse import Namespace
        from unittest import mock
        from gmod import compile as conv
        with mock.patch.object(conv.prizefx, "write_rows") as w:
            conv.write_prizes(Namespace(kh2=None, bake="b", out="o"))
            conv.write_prizes(Namespace(kh2="k", bake="b", out="o"))
        self.assertEqual([c.args[:2] for c in w.call_args_list], [(os.path.join("b.work", "kh2"), "o"), ("k", "o")])
        src = inspect.getsource(conv.build)
        self.assertLess(src.index("    write_fx(args)\n"), src.index("    write_prizes(args)\n"))

if __name__ == "__main__":
    unittest.main()
