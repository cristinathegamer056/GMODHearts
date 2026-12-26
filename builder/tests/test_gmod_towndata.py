"""builder/gmod/towndata.py: a bake of Twilight Town -> Lua tables, textures, materials. Made-up pictures; dxt.py's packed ones too."""
import json
import os
import struct
import subprocess
import sys
import tempfile
import types
import unittest
from unittest import mock

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from arena import dxt   # noqa: E402
from gmod import towndata, townpack   # noqa: E402
from town import areas   # noqa: E402
import devpaths   # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LUAJIT = next((p for p in (os.path.join(d, "tools", "luajit", "bin", "luajit.exe") for d in (REPO, devpaths.ROOT)) if os.path.isfile(p)), None)

TRI = [0, 0, 0.5, 0, 0, 255, 128, 64, 255, 10, 0, 0.5, 1.5, 0, 255, 255, 255, 255, 0, 10.03125, 0, 0, -1, 0, 0, 0, 0]
GROUND = {"v": 1, "body": [["g", 0, 0, 0, 9.5, 0, 0, 0, 9, 0]], "attack": [], "camera": [], "light": [], "entries": [[0, 1, 1, 0, 90]], "exits": []}

MOVING = {"objects": {"models": [{"lists": [{"pic": 1, "how": "solid", "bone": 0, "tris": TRI}, {"pic": 0, "how": "cut", "on": [0, 1, 1], "tris": TRI}]}],
                      "things": [{"model": 0, "at": [1, 1, 1, 0, 0, 0.5, 10, 0, -20], "start": 60, "length": 200, "bones": [
                          {"parent": -1, "rest": [1, 1, 1, 0, 0, 0, 0, 0, 0], "curves": []},
                          {"parent": 0, "rest": [1, 1, 1, 0, 0, 0, 0, 0, -5.5], "curves": [[4, [2, 0, 0.1, 0, 0.25, 2, 200, -0.1, 0, 0]]]}]}]}}


def blocks(rng, n):
    """n DXT5 blocks as they come: both orders of the ends, equal ends too"""
    c = rng.integers(0, 65536, (n, 2), dtype=np.uint32)
    c[0] = 500
    out = np.zeros((n, 4), np.uint32)
    out[:, 0] = 0xFF
    out[:, 2] = c[:, 0] | c[:, 1] << 16
    out[:, 3] = rng.integers(0, 1 << 32, n, dtype=np.uint32)
    return out.astype("<u4").tobytes()


def dds(w, h, body, code=b"DXT5", copies=None):
    head = bytearray(128)
    head[:4] = b"DDS "
    struct.pack_into("<2I", head, 12, h, w)
    struct.pack_into("<I", head, 28, copies or max(w, h).bit_length())
    head[84:88] = code
    return bytes(head) + body


def dxt5_colours(b):
    """the colours of DXT5 blocks as the format says, always four on a line -> (n, 16, 3)"""
    v = np.frombuffer(b, "<u4").reshape(-1, 4)[:, 2:]
    a, c = dxt._unpack(v[:, 0] & 0xFFFF), dxt._unpack(v[:, 0] >> 16)
    pal = np.stack([a, c, (2 * a + c) / 3, (a + 2 * c) / 3], 1)
    pick = v[:, 1:] >> np.arange(0, 32, 2, dtype=np.uint32) & 3
    return np.take_along_axis(pal, pick[..., None].astype(int), 1)


class Packed(unittest.TestCase):
    def test_the_same_colours_in_half_the_bytes(self):
        b = blocks(np.random.default_rng(1), 4096)
        got = dxt.as_dxt1(b)
        self.assertEqual(len(got), len(b) // 2)
        px = dxt.undxt1(got, 4, 4 * 4096).reshape(4096, 16, 3)
        self.assertLessEqual(np.abs(px - dxt5_colours(b)).max(), 0.51)
        v = np.frombuffer(got, "<u4").reshape(-1, 2)
        self.assertFalse(((v[:, 0] & 0xFFFF < v[:, 0] >> 16)).any())   # never the mode with a hole in it

    def test_reading(self):
        rng = np.random.default_rng(2)
        body = blocks(rng, 8 + 2 + 1 + 1 + 1)                          # 16 x 8, 8 x 4, 4 x 2, 2 x 1, 1 x 1
        w, h, levels = dxt.dds(dds(16, 8, body))
        self.assertEqual((w, h, [len(x) // 16 for x in levels]), (16, 8, [8, 2, 1, 1, 1]))
        for bad in (b"", dds(16, 8, body, b"DXT1"), dds(16, 8, body, bytes(4)), dds(16, 8, body, copies=3), dds(16, 8, body[:-16]), dds(12, 8, body)):
            self.assertIsNone(dxt.dds(bad))


class Convert(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.bake, self.out = os.path.join(d.name, "bake"), os.path.join(d.name, "addon")
        self.pics = os.path.join(self.bake, "town", "pics")
        os.makedirs(self.pics)
        a = np.zeros((64, 32, 4), np.uint8)
        a[..., 3] = 255
        a[:9, :9, 3] = 0
        Image.fromarray(a).save(os.path.join(self.pics, "a" * 40 + ".png"))
        Image.fromarray(a[..., :3]).save(os.path.join(self.pics, "b" * 40 + ".png"))
        with open(os.path.join(self.pics, "c" * 40 + ".dds"), "wb") as f:
            f.write(dds(16, 8, blocks(np.random.default_rng(3), 13)))
        self.said = []

    def area(self, key, picture=True, **ground):
        p = os.path.join(self.bake, "town", key)
        os.makedirs(p, exist_ok=True)
        with open(os.path.join(p, "ground.json"), "w", encoding="utf-8") as f:
            json.dump(dict(GROUND, key=key, **ground), f)
        if picture:
            def pic(c, w, h, clear, turn, end=".png"):
                return {"file": c * 40 + end, "w": w, "h": h, "clear": clear, "turn": turn}
            t = {"v": 1, "key": key, "pics": [pic("a", 32, 64, True, [True, True]), pic("b", 32, 64, False, [False, True]), pic("c", 16, 8, False, [True, True], ".dds")],
                 "layers": [{"cell": "q1", "pic": 1, "how": "solid", "order": 16, "tris": TRI}, {"cell": "30", "pic": 0, "how": "cut", "order": 16, "tris": TRI},
                            {"cell": "30", "pic": 0, "how": "alpha", "order": 17, "tris": TRI}],
                 "sky": [{"pic": 2, "how": "solid", "move": [0, 0.001], "times": 1.9922, "tris": TRI}],
                 "fog": {"r": 1, "g": 2, "b": 3, "near": 0, "far": 100.5, "ends": [100, 200]}, "light": [[1, 2, 3, 128]] * 16}
            t.update(picture if isinstance(picture, dict) else {})
            with open(os.path.join(p, "picture.json"), "w", encoding="utf-8") as f:
                json.dump(t, f)

    def go(self):
        return towndata.build(self.bake, self.out, self.said.append)

    def gen(self, name):
        with open(os.path.join(self.out, "lua", "kh2sora", "gen", name), encoding="ascii") as f:
            return f.read()

    def mats(self):
        return sorted(os.listdir(os.path.join(self.out, "materials", "kh2sora", "town")))

    def test_tables(self):
        self.area("t1")
        self.assertEqual(self.go(), ["t1"])
        text = self.gen("town_t1.lua")
        self.assertIn('body={{"g",0,0,0,9.5,0,0,0,9,0}}', text)
        self.assertIn('key="t1"', text)
        self.assertNotRegex(text.split("return", 1)[1], "pc|ps2|disc")
        pic = self.gen("town_t1_pic.lua")
        self.assertIn("tris={0,0,16,0,0,255,128,64,255,320,0,16,6144,0,255,255,255,255,0,321,0,0,-4096,0,0,0,0}", pic)
        self.assertIn("haze={b=3,ends={100,200},far=100.5,g=2,near=0,r=1}", pic)
        self.assertIn('mat="kh2sora/town/aaaaaaaaaaaaaaaa_rr_cut"', pic)

    def test_shadows_ground(self):
        self.area("t1", {"shade": {"after": 2, "levels": [0, 3], "faces": [[3, 0, 0, 0.2, 1, 0, 0.2, 1, -1.5, 0.2]]}})
        self.go()
        self.assertIn("shade={after=2,faces={{3,0,0,6,32,0,6,32,-48,6}},levels={0,3}}", self.gen("town_t1_pic.lua"))   # in 1/32 u, as the corners of the picture
        self.area("t1")
        self.go()
        self.assertNotIn("shade=", self.gen("town_t1_pic.lua"))   # an older bake

    def test_textures(self):
        self.area("t1")
        self.go()
        self.assertEqual(self.mats(), ["aaaaaaaaaaaaaaaa_rr.vtf", "aaaaaaaaaaaaaaaa_rr_alpha.vmt", "aaaaaaaaaaaaaaaa_rr_cut.vmt", "bbbbbbbbbbbbbbbb_sr.vtf",
                                       "bbbbbbbbbbbbbbbb_sr_solid.vmt", "cccccccccccccccc_rr.vtf", "cccccccccccccccc_rr_solid_sky.vmt"])
        d = os.path.join(self.out, "materials", "kh2sora", "town")

        def head(n):
            with open(os.path.join(d, n), "rb") as f:
                b = f.read()
            return struct.unpack_from("<2H", b, 16) + (struct.unpack_from("<I", b, 20)[0] & 0xC, struct.unpack_from("<I", b, 52)[0], b[56], len(b))
        self.assertEqual(head("aaaaaaaaaaaaaaaa_rr.vtf")[:5], (32, 64, 0, dxt.FORMATS["bgra"], 7))
        self.assertEqual(head("bbbbbbbbbbbbbbbb_sr.vtf")[:5], (32, 64, 4, dxt.FORMATS["bgr"], 7))
        self.assertEqual(head("cccccccccccccccc_rr.vtf"), (16, 8, 0, dxt.FORMATS["dxt1"], 5, 80 + 13 * 8))
        with open(os.path.join(d, "aaaaaaaaaaaaaaaa_rr_cut.vmt"), encoding="ascii") as f:
            text = f.read()
        self.assertIn("$alphatest", text)
        self.assertNotIn("$nofog", text)

    def test_large_ones_one_looks_through_are_packed(self):
        rng = np.random.default_rng(3)
        for side, kind in ((512, "dxt5"), (256, "bgra")):
            src, dst = (os.path.join(self.out, n) for n in ("a.png", "a.vtf"))
            os.makedirs(self.out, exist_ok=True)
            Image.fromarray(rng.integers(0, 256, (side, side, 4), np.uint8)).save(src)
            size = towndata._texture(src, {"clear": True, "turn": [True, True]}, dst)
            with open(dst, "rb") as f:
                b = f.read()
            self.assertEqual((struct.unpack_from("<I", b, 52)[0], len(b)), (dxt.FORMATS[kind], size))

    def test_packed_side_by_side(self):
        """large pictures are packed ahead, two at a time: the same files as one after the other, nothing left over ; one that cannot be read costs its area, as ever"""
        rng, tables = np.random.default_rng(3), []
        for key, letters in (("t1", "de"), ("t2", "ef")):
            pics = [{"file": c * 40 + ".png", "w": 512, "h": 512, "clear": c == "e", "turn": [True, True]} for c in letters]
            self.area(key, {"pics": pics, "sky": [], "layers": [{"cell": "q1", "pic": i, "how": "solid", "order": 16, "tris": TRI} for i in range(2)]})
        for c in "def":
            Image.fromarray(rng.integers(0, 256, (512, 512, 4), np.uint8)).save(os.path.join(self.bake, "town", "pics", c * 40 + ".png"))
        for broken in (False, True):
            if broken:
                with open(os.path.join(self.bake, "town", "pics", "f" * 40 + ".png"), "wb") as f:
                    f.write(b"no picture")
            got = []
            for jobs in (1, 2):
                self.said.clear()
                done, there = towndata.build(self.bake, self.out, self.said.append, jobs), {}
                for at, _d, names in os.walk(self.out):
                    for n in names:
                        with open(os.path.join(at, n), "rb") as f:
                            there[os.path.relpath(os.path.join(at, n), self.out)] = f.read()
                got.append((done, there, [x.split(" object at 0x")[0] for x in self.said]))
            self.assertEqual(got[0], got[1])
            self.assertEqual((got[0][0], sum(n.endswith(".vtf") for n in got[0][1])), (["t1", "t2"], 2 if broken else 3))

    def test_bright_lists_and_pictures_that_move(self):
        """the material carries both in Garry's Mod, so each has one of its own; the texture stays one"""
        def l(**k):
            return dict({"cell": "q1", "pic": 1, "how": "solid", "order": 16, "tris": TRI}, **k)
        self.area("t1", picture={"layers": [l(), l(bright=True), l(move=[0, -0.01]), l(move=[0, -0.01], cell="q2"), l(move=[0.5, 0], bright=True)]})
        self.go()
        pic = self.gen("town_t1_pic.lua")
        got = [m for m in self.mats() if m.startswith("b") and m.endswith(".vmt")]
        self.assertEqual(len(got), 4)
        self.assertEqual([m for m in self.mats() if m.endswith(".vtf")], ["bbbbbbbbbbbbbbbb_sr.vtf", "cccccccccccccccc_rr.vtf"])
        self.assertIn('{bright=true,cell="q1",how="solid",mat="kh2sora/town/bbbbbbbbbbbbbbbb_sr_solid_b",order=16,tris={', pic)
        moving = [m[:-4] for m in got if "_m" in m]
        self.assertEqual(len(moving), 2)
        slow = next(m for m in moving if "_b_" not in m)
        self.assertEqual(pic.count('mat="kh2sora/town/%s"' % slow), 2)
        self.assertEqual((pic.count("u=0,v=-0.01}"), pic.count("u=0.5,v=0}")), (2, 1))

    def test_what_lies_on_another_piece_is_marked(self):
        """town/over.py: a list of its own for it, right behind, and the shadows' place moves along"""
        def flat(*q):
            return [v for x0, y0, w in q for x, y in ((0, 0), (1, 0), (0, 1)) for v in (x0 + x * w, y0 + y * w, 5, x, y, 128, 128, 128, 255)]
        shade = {"after": 1, "levels": 1, "faces": []}
        self.area("t1", picture={"shade": shade, "layers": [{"cell": "q1", "pic": 1, "how": "solid", "order": 16, "tris": flat((0, 0, 100), (10, 10, 20))},
                                                            {"cell": "q1", "pic": 1, "how": "solid", "order": 17, "tris": flat((900, 0, 50))}]})
        self.go()
        pic = self.gen("town_t1_pic.lua")
        self.assertEqual((pic.count("over=1"), pic.count("over="), pic.count("order=")), (1, 1, 3))
        self.assertIn("after=2", pic)

    def test_a_thing_that_is_bright_and_moves(self):
        t = json.loads(json.dumps(MOVING))
        t["objects"]["models"][0]["lists"][1].update(how="add", bright=True, move=[0, 0.25])
        self.area("t1", picture=t)
        self.go()
        self.assertRegex(self.gen("town_t1_pic.lua"), r'\{bright=true,how="add",mat="kh2sora/town/a{16}_rr_add_b_m[0-9a-f]{8}",on=\{1,2,2\},tris=\{[^}]*\},u=0,v=0.25\}')

    def test_two_areas_one_texture(self):
        self.area("t1")
        self.area("t2")
        self.assertEqual(self.go(), ["t1", "t2"])
        self.assertEqual(len(self.mats()), 7)

    def test_ground_alone_and_a_missing_picture(self):
        self.area("t1", picture=False)
        self.area("t2", picture={"pics": [{"file": "d" * 40 + ".png", "w": 1, "h": 1, "clear": False, "turn": [True, True]}] * 3})
        self.assertEqual(self.go(), ["t1", "t2"])
        self.assertEqual(sorted(os.listdir(os.path.join(self.out, "lua", "kh2sora", "gen"))), ["town_t1.lua", "town_t2.lua"])
        self.assertEqual([l for l in self.said if l.startswith("Twilight")], ["Twilight Town: t2 has no pictures in this build: it is shown in plain colours"])
        self.assertEqual(self.mats(), [])                              # nothing of the picture that broke off

    def test_what_breaks_in_one_area_costs_only_its_picture(self):
        """whatever it is (no memory left too): the grounds of both and the other one's picture stay"""
        real = towndata._whole
        self.area("t1")
        self.area("t2")
        for error in (MemoryError, RuntimeError, OverflowError):
            calls = []

            def whole(tris, *a):
                calls.append(1)
                if len(calls) == 5:                                    # (t1 has four lists)
                    raise error
                return real(tris, *a)
            with mock.patch.object(towndata, "_whole", whole):
                self.assertEqual(self.go(), ["t1", "t2"])
            self.assertEqual(sorted(os.listdir(os.path.join(self.out, "lua", "kh2sora", "gen"))), ["town_t1.lua", "town_t1_pic.lua", "town_t2.lua"])
            self.assertEqual(len(self.mats()), 7)

    def test_moving_things(self):
        self.area("t1", picture=MOVING)
        self.go()
        pic = self.gen("town_t1_pic.lua")
        self.assertIn('objects={models={{lists={{bone=1,how="solid",mat="kh2sora/town/bbbbbbbbbbbbbbbb_sr_solid",tris={0,0,16,', pic)
        self.assertIn('{how="cut",mat="kh2sora/town/aaaaaaaaaaaaaaaa_rr_cut",on={1,2,2},tris={', pic)
        self.assertIn("things={{at={1,1,1,0,0,0.5,10,0,-20},bones={{curves={},parent=0,rest={1,1,1,0,0,0,0,0,0}},"
                      "{curves={{4,{2,0,0.1,0,0.25,2,200,-0.1,0,0}}},parent=1,rest={1,1,1,0,0,0,0,0,-5.5}}},length=200,model=1,start=60}}", pic)

    def test_broken_moving_things_cost_only_themselves(self):
        real = towndata._whole
        self.area("t1", picture=MOVING)

        def whole(tris):
            if tris is not TRI and len(tris) == 27 and tris[0] == 77:
                raise MemoryError
            return real(tris)
        with mock.patch.object(towndata, "_whole", whole):
            for bad in ({"models": [{"lists": [{"pic": 9, "how": "cut", "bone": 0, "tris": TRI}]}], "things": []}, {"models": 5}, {},
                        {"models": [{"lists": [{"pic": 2, "how": "cut", "bone": 0, "tris": [77] + TRI[1:]}]}], "things": []}):
                self.said.clear()
                self.area("t1", picture={"objects": bad, "sky": []})
                self.go()
                self.assertNotIn("objects", self.gen("town_t1_pic.lua"))
                self.assertEqual((len(self.mats()), sum("without its moving things" in l for l in self.said)), (5, 1))   # (none of theirs left)

    def test_the_players_names(self):
        key = next(iter(areas.AREAS))
        self.area(key, picture={"pics": []})
        self.go()
        self.assertIn("Twilight Town: the %s has no pictures in this build: it is shown in plain colours" % areas.AREAS[key].name, self.said)

    def test_an_area_that_is_not_open_yet_stays_out(self):
        """a developer's bake has it (areas.py `later`): nothing of it comes into the addon, and what an older convert left goes"""
        shut = "tt02"        # (made up: none waits now)
        with mock.patch.dict(areas.ALL, {shut: areas.ALL[shut]._replace(later=True)}):
            self.stays_out(shut)

    def stays_out(self, shut):
        for key in ("t1", shut):
            self.area(key)
        with mock.patch.object(areas, "AREAS", areas.wanted({areas.DEV: "1"})):
            self.go()
        self.gen("town_%s.lua" % shut)
        with mock.patch.object(areas, "AREAS", areas.wanted({})):
            self.go()
        self.gen("town_t1.lua")
        for name in ("town_%s.lua", "town_%s_pic.lua"):
            with self.assertRaises(OSError):
                self.gen(name % shut)
        self.assertTrue(any(shut in l and "not open yet" in l for l in self.said))

    def test_the_same_twice(self):
        self.area("t1")
        got = []
        for _ in range(2):
            self.go()
            got.append((self.gen("town_t1.lua"), self.gen("town_t1_pic.lua"), self.mats()))
        self.assertEqual(got[0], got[1])

    def test_write_town(self):
        """as compile.py calls it; what towndata does not catch takes only the town away"""
        from gmod import compile as gc
        args = types.SimpleNamespace(bake=self.bake, out=self.out)
        self.area("t1")
        with mock.patch.object(gc, "log", self.said.append):
            self.assertEqual(gc.write_town(args), ["t1"])
            with mock.patch.object(towndata, "_made", side_effect=ValueError("broken")):
                self.assertEqual(gc.write_town(args), [])
        self.assertEqual(self.mats(), [])
        self.assertIn("Twilight Town: not in this build", self.said)

    @unittest.skipIf(LUAJIT is None, "no luajit (tools/Get-LuaJit.ps1)")
    def test_the_game_reads_it(self):
        """LuaJIT loads both tables; a PC's and a disc's ground are the same for core/genload.lua, whatever their heads say"""
        self.area("t1")
        self.go()
        g = os.path.join(self.out, "lua", "kh2sora", "gen").replace("\\", "/")
        with open(g + "/other.lua", "w", encoding="ascii") as f:
            f.write("-- another head\n" + self.gen("town_t1.lua").split("\n", 2)[2])
        code = """package.path = '%s/addon/kh2sora/lua/?.lua;' .. package.path
            local G = require('kh2sora.core.genload')
            local function text(n) local f = assert(io.open('%s/' .. n)) local s = f:read('*a') f:close() return s end
            local t, p = dofile('%s/town_t1.lua'), dofile('%s/town_t1_pic.lua')
            assert(t.key == 't1' and #t.body == 1 and #t.body[1] == 10 and t.body[1][5] == 9.5)
            assert(#p.layers == 3 and #p.layers[1].tris == 27 and #p.light == 16 and p.haze.far == 100.5 and p.sky[1].v == 0.001 and p.sky[1].times == 1.9922)
            assert(G.content(text('town_t1.lua')) == G.content(text('other.lua')))
            assert(G.content(text('town_t1.lua')) ~= G.content(text('town_t1_pic.lua')))
            io.write('fine')""" % (REPO.replace("\\", "/"), g, g, g)
        r = subprocess.run([LUAJIT, "-e", code], capture_output=True, text=True)
        self.assertEqual((r.stdout, r.stderr), ("fine", ""))

    def test_pictures_with_half_the_alpha(self):
        """picture.py `alpha`: whole = packed without it and drawn as a solid one, half = its holes begin at a quarter. The same file with its full alpha is a texture of its own"""
        def pic(**k):
            return dict({"file": "a" * 40 + ".png", "w": 32, "h": 64, "clear": True, "turn": [True, True]}, **k)
        self.area("t1", {"pics": [pic(), pic(alpha="whole"), pic(alpha="half")], "sky": [], "layers": [{"cell": "q1", "pic": k, "how": "cut", "order": 1, "tris": TRI} for k in range(3)]})
        self.go()
        a = "a" * 16 + "_rr"
        self.assertEqual(self.mats(), [a + ".vtf", a + "_cut.vmt", a + "_cut_half.vmt", a + "_whole.vtf", a + "_whole_cut.vmt"])

        def text(n):
            with open(os.path.join(self.out, "materials", "kh2sora", "town", n), encoding="ascii") as f:
                return f.read()
        self.assertIn('"$alphatestreference" "0.5"', text(a + "_cut.vmt"))
        self.assertIn('"$alphatestreference" "0.25"', text(a + "_cut_half.vmt"))
        self.assertIn('"kh2sora/town/%s"' % a, text(a + "_cut_half.vmt"))
        self.assertNotIn("alphatest", text(a + "_whole_cut.vmt"))
        self.assertIn('"kh2sora/town/%s_whole"' % a, text(a + "_whole_cut.vmt"))

    def test_the_sun_and_the_smoke(self):
        """their materials are never the walls'; what is broken in them costs only them"""
        def fx(**loop):
            return {"fx": {"sun": {"at": [1, 2, 3], "core": {"pic": 1, "tris": TRI}, "halo": {"pic": 1, "x": 2, "y": 3}}, "loops": [dict({"how": "add", "pic": 0, "len": 9, "drops": [0, 1], "tris": [1.5] * 18}, **loop)]}}
        self.area("t1", fx())
        self.go()
        t, bare = self.gen("town_t1_pic.lua"), None
        self.assertIn('drops={0,1},len=9,mat="kh2sora/town/aaaaaaaaaaaaaaaa_rr_add_sky",tris={%s}' % ",".join(["2"] + ["48"] * 9 + ["6144"] * 4 + ["2"] * 4), t)
        self.assertIn("bbbbbbbbbbbbbbbb_sr_add_sky.vmt", self.mats())
        self.area("t1")
        self.go()
        bare = self.mats()
        for bad in ({"tris": [1, 2]}, {"pic": 77}, {"tris": None}):
            self.said.clear()
            self.area("t1", fx(**bad))
            self.go()
            self.assertNotIn("fx=", self.gen("town_t1_pic.lua"))
            self.assertEqual((self.mats(), sum("without its sun, smoke and water" in l for l in self.said)), (bare, 1))

    def test_the_sky_s_materials_are_its_own(self):
        """one picture in the sky and on a house: cl_townsky.lua and cl_town.lua each set their own brightness and movement on a material"""
        self.area("t1", {"sky": [{"pic": p, "how": how, "move": [0, 0], "times": 1, "tris": TRI} for p, how in ((1, "solid"), (0, "alpha"))],
                         "glow": {"on": True, "lists": [{"pic": 1, "how": "solid", "tris": TRI}]}})      # (a lamp: only its place counts, so the house's own)
        os.makedirs(os.path.join(self.out, "materials", "kh2sora", "town"))
        open(os.path.join(self.out, "materials", "kh2sora", "town", "c" * 16 + "_rr_solid.vmt"), "w").close()       # the name a build of before gave
        self.go()
        a, b = "a" * 16 + "_rr", "b" * 16 + "_sr"
        self.assertEqual(self.mats(), [a + ".vtf", a + "_alpha.vmt", a + "_alpha_sky.vmt", a + "_cut.vmt", b + ".vtf", b + "_solid.vmt", b + "_solid_sky.vmt"])
        pic = self.gen("town_t1_pic.lua")
        layers, sky = pic.split("sky={")
        self.assertIn('glow={lists={{mat="kh2sora/town/%s_solid",' % b, layers)
        self.assertNotIn("_sky", layers)
        self.assertEqual(sky.count("_sky"), 2)

    def test_faces(self):
        """materials of their own (_fx): the houses' brightness and movement are set in the houses'"""
        self.area("t1", {"fx": {"faces": [
            {"how": "sub", "pic": 0, "face": "eye", "at": [1, 2.5, 3], "turn": -0.01, "move": [0.5, 0], "tris": TRI}, {"how": "add", "pic": 0, "face": "still", "bright": True, "tris": TRI}]}})
        self.go()
        pic = self.gen("town_t1_pic.lua")
        self.assertRegex(pic, r'faces=\{\{at=\{1,2\.5,3\},face="eye",how="sub",mat="kh2sora/town/a{16}_rr_sub_m[0-9a-f]{8}_fx",tris=\{0,0,16.*?turn=-0\.01,u=0\.5,v=0\},\{bright=true,face="still",how="add",mat="kh2sora/town/a{16}_rr_add_b_fx"')
        with open(os.path.join(self.out, "materials", "kh2sora", "town", next(n for n in self.mats() if "_sub_" in n)), encoding="ascii") as f:
            self.assertIn('"$translucent" "1"', f.read())

    @unittest.skipIf(LUAJIT is None, "no luajit (tools/Get-LuaJit.ps1)")
    def test_a_large_picture_comes_in_parts(self):
        """above PART the lists of numbers lie in files of their own, each about PART: for core/town.lua Town.whole the same table as in one piece"""
        rng = np.random.default_rng(3)
        many = [{"cell": "q1", "pic": 1, "how": "solid", "order": i, "tris": np.round(rng.uniform(0, 255, 27 * n), 3).tolist()} for i, n in enumerate((3, 400, 1, 7, 90, 2))]
        obj = {"models": [{"lists": [{"pic": 1, "how": "solid", "bone": 0, "tris": TRI}]}],
               "things": [{"model": 0, "at": [1] * 9, "start": 0, "length": 0, "bones": [{"parent": -1, "rest": [1] * 9, "curves": []}]}]}
        self.area("t1", {"layers": many, "objects": obj, "glow": {"on": True, "lists": [{"pic": 1, "how": "solid", "tris": TRI}]},
                         "fx": {"sun": {"at": [1.5, 2, 3], "core": {"pic": 1, "tris": TRI}, "halo": {"pic": 1, "x": 2, "y": 3}, "flash": {"pic": 1, "x": 2, "y": 3, "far": 9, "wide": 8}},
                                "loops": [{"how": "add", "pic": 1, "len": 64, "drops": [3, 2], "tris": list(range(36))}],
                                "faces": [{"how": "sub", "pic": 1, "face": "eye", "at": [1, 2.5, 3], "turn": -0.01, "tris": [x + 1 for x in TRI]}]}})
        g = os.path.join(self.out, "lua", "kh2sora", "gen")
        env = mock.patch.dict(os.environ, {towndata.PLAIN: "1"})    # (as text ; packed: below)
        env.start()
        self.addCleanup(env.stop)
        self.go()
        self.assertEqual(sorted(os.listdir(g)), ["town_t1.lua", "town_t1_pic.lua"])
        os.replace(os.path.join(g, "town_t1_pic.lua"), os.path.join(self.out, "whole.lua"))
        with mock.patch.object(towndata, "PART", 9000):
            self.go()
        parts = [n for n in os.listdir(g) if n.startswith("town_t1_pic_")]
        size = {n: os.path.getsize(os.path.join(g, n)) for n in os.listdir(g)}
        self.assertGreater(len(parts), 5)
        self.assertLess(max(size[n] for n in parts), 12000)
        self.assertLess(size["town_t1_pic.lua"], 9000)
        self.assertTrue(all(k in self.gen("town_t1_pic.lua") for k in ("parts=%d" % len(parts), "sum=", "haze=", "on=true", "fine=1024", "drops={3,2}")))
        code = """package.path = '%s/addon/kh2sora/lua/?.lua;' .. package.path
            local Town = require('kh2sora.core.town')
            local function same(a, b, at)
                if type(a) ~= 'table' then return assert(a == b, at) end
                for k, v in pairs(a) do same(v, b[k], at .. '.' .. tostring(k)) end
                for k in pairs(b) do assert(a[k] ~= nil or k == 'parts' or k == 'sum', at .. '.' .. tostring(k)) end
            end
            local rests = 0
            local t = assert(Town.whole(dofile('%s/town_t1_pic.lua'), function(i) return dofile('%s/town_t1_pic_' .. i .. '.lua') end, function() rests = rests + 1 end))
            same(dofile('%s/whole.lua'), t, 't') assert(rests == %d) io.write('fine')""" % (REPO.replace("\\", "/"), *[p.replace("\\", "/") for p in (g, g, self.out)], len(parts))
        r = subprocess.run([LUAJIT, "-e", code], capture_output=True, text=True)
        self.assertEqual((r.stdout, r.stderr), ("fine", ""))
        # the next build is a small one, or none: no part stays
        self.area("t1")
        self.go()
        self.assertEqual(sorted(os.listdir(g)), ["town_t1.lua", "town_t1_pic.lua"])

    def test_the_parts_are_packed(self):
        """the numbers in one file of data_static, the head says so; the same numbers as text would have. Text it is when they cannot be packed, or when a developer asks for it"""
        self.area("t1", {"layers": [{"cell": "q1", "pic": 1, "how": "solid", "order": i, "tris": TRI * 300} for i in range(3)],
                         "fx": {"loops": [{"how": "add", "pic": 1, "len": 64, "drops": [3, 2], "tris": list(range(36))}]}})
        self.area("t2")
        g, dat = os.path.join(self.out, "lua", "kh2sora", "gen"), os.path.join(self.out, "data_static", "kh2sora", "town")
        with mock.patch.object(towndata, "PART", 9000):
            with mock.patch.dict(os.environ, {towndata.PLAIN: "1"}):
                self.go()
            self.assertEqual(os.listdir(dat) if os.path.isdir(dat) else [], [])
            plain = {n: self.gen(n) for n in os.listdir(g)}
            self.go()
            self.assertEqual((sorted(os.listdir(g)), os.listdir(dat)), (["town_t1.lua", "town_t1_pic.lua", "town_t2.lua", "town_t2_pic.lua"], ["t1.dat"]))
            self.assertEqual(self.gen("town_t1_pic.lua").replace(",pack=1", "", 1), plain["town_t1_pic.lua"])
            with open(os.path.join(dat, "t1.dat"), "rb") as f:
                key, mark, parts = townpack.unpack(f.read())
            self.assertIn('sum="%s"' % mark, plain["town_t1_pic.lua"])
            texts = {"town_t1_pic_%d.lua" % i: towndata._HEAD % towndata.huddata.lua({"v": 1, "key": key, "sum": mark, "part": i, "tris": p}) for i, p in enumerate(parts, 1)}
            self.assertEqual(texts, {n: s for n, s in plain.items() if n.startswith("town_t1_pic_")})
            self.said.clear()
            with mock.patch.object(townpack, "pack", side_effect=ValueError("no")):
                self.assertEqual(self.go(), ["t1", "t2"])
            self.assertEqual({n: self.gen(n) for n in os.listdir(g)}, plain)
            self.assertEqual((os.listdir(dat), sum("not packed" in x for x in self.said)), ([], 1))
            self.go()
        self.area("t1")                                     # a small one now, then none at all: no old file stays
        self.go()
        self.assertEqual(os.listdir(dat), [])

    def test_a_part_that_finds_no_room_takes_the_others_away(self):
        self.area("t1", {"layers": [{"cell": "q1", "pic": 1, "how": "solid", "order": 1, "tris": TRI * 900}]})
        self.area("t2")
        real = towndata._put

        def put(out, name, t):
            if name == "town_t1_pic_3.lua":
                raise OSError(28, "voll")
            real(out, name, t)
        with mock.patch.object(towndata, "PART", 9000), mock.patch.object(towndata, "_put", put), mock.patch.dict(os.environ, {towndata.PLAIN: "1"}):
            self.assertEqual(self.go(), ["t1", "t2"])
        self.assertEqual(sorted(os.listdir(os.path.join(self.out, "lua", "kh2sora", "gen"))), ["town_t1.lua", "town_t2.lua", "town_t2_pic.lua"])
        self.assertTrue(any("the drive is full" in x for x in self.said), self.said)

        def full(path, b):                                  # the packed one, half written
            with open(path, "wb") as f:
                f.write(b[:9])
            raise OSError(28, "voll")
        self.said.clear()
        with mock.patch.object(towndata, "PART", 9000), mock.patch.object(towndata, "_dump", full):
            self.assertEqual(self.go(), ["t1", "t2"])
        self.assertEqual(sorted(os.listdir(os.path.join(self.out, "lua", "kh2sora", "gen"))), ["town_t1.lua", "town_t2.lua", "town_t2_pic.lua"])
        self.assertEqual(os.listdir(os.path.join(self.out, "data_static", "kh2sora", "town")), [])
        self.assertTrue(any("the drive is full" in x for x in self.said), self.said)

    def test_no_town_takes_the_old_one_away_and_nothing_else(self):
        self.area("t1")
        self.go()
        other = os.path.join(self.out, "lua", "kh2sora", "gen", "arena.lua")
        with open(other, "w") as f:
            f.write("return 1")
        for k in ("ground.json", "picture.json"):
            os.remove(os.path.join(self.bake, "town", "t1", k))
        self.said.clear()
        self.assertEqual(self.go(), [])
        self.assertEqual(self.mats(), [])
        self.assertEqual(os.listdir(os.path.dirname(other)), ["arena.lua"])
        self.assertEqual(len(self.said), 1)


if __name__ == "__main__":
    unittest.main()
