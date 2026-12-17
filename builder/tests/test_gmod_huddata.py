"""HUD plan H1: builder/gmod/huddata.py turns the HUD bake (<bake>/hud) into gen/hud.lua + materials/kh2sora/hud/*.vtf/.vmt.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_huddata.py
Only made-up data (builder/tests/hudfix.py's fake extract, baked by builder/hud/hudbake.py). No KH2 file is read.
tests/fixtures/look_ref.lua is its gen/looks/wm0.lua. tests/fixtures/hud_ref.lua is the gen/hud.lua of that fake extract (the Lua test tests/test_hudgen.lua reads it); after a
deliberate format change regenerate it with: <kit python> -I builder/tests/test_gmod_huddata.py --regen
"""
import io
import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
REPO = os.path.normpath(os.path.join(BUILDER, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, HERE)
import hudfix  # noqa: E402
from gmod import huddata  # noqa: E402
from hud import hudbake  # noqa: E402

FIXTURE = os.path.join(REPO, "tests", "fixtures", "hud_ref.lua")
LOOK_FIXTURE = os.path.join(REPO, "tests", "fixtures", "look_ref.lua")   # gen/looks/wm0.lua of the fake extract


def fake_bake(root):
    """<root>/kh2 (fake extract) -> <root>/bake/hud; returns the bake dir"""
    kh2 = hudfix.make_extract(os.path.join(root, "kh2"))
    bake = os.path.join(root, "bake")
    recipe = os.path.join(root, "sounds_recipe.json")
    with open(recipe, "w", encoding="utf-8") as f:
        json.dump({"hud": {"icon_widths": list(range(256))}}, f)   # made up
    with redirect_stdout(io.StringIO()):
        hudbake.bake(kh2, os.path.join(bake, "hud"), recipe=recipe)
    return bake


def convert(bake, out):
    lines = []
    r = huddata.build(bake, out, log=lines.append)
    return r, lines


class HudDataTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.bake = fake_bake(self.tmp.name)
        self.out = os.path.join(self.tmp.name, "addon")

    def tearDown(self):
        self.tmp.cleanup()

    def test_writes_lua_vtf_vmt(self):
        r, lines = convert(self.bake, self.out)
        self.assertEqual(r, "ok")
        lua = os.path.join(self.out, "lua", "kh2sora", "gen", "hud.lua")
        self.assertTrue(os.path.isfile(lua))
        with open(lua, encoding="ascii") as f:
            text = f.read()
        self.assertTrue(text.startswith("-- GENERATED"))
        self.assertIn("return {", text)
        self.assertIn('mat="kh2sora/hud/gauge"', text)
        self.assertIn("sprites={[0]={0,0,16,8,", text)        # 0-based rows, cols order (left top right bottom ...)
        self.assertIn('text="Sweep\\ndown"', text)             # a newline is escaped, never raw inside a string
        mats = os.path.join(self.out, "materials", "kh2sora", "hud")
        for n in ("gauge", "command", "camp", "face", "font", "icon"):
            self.assertTrue(os.path.isfile(os.path.join(mats, n + ".vtf")), n)
            with open(os.path.join(mats, n + ".vmt"), encoding="ascii") as f:
                vmt = f.read()
            self.assertIn('"UnlitGeneric"', vmt)
            self.assertIn(f'"$basetexture" "kh2sora/hud/{n}"', vmt)
            self.assertIn('"$vertexalpha" "1"', vmt)
            self.assertIn('"$vertexcolor" "1"', vmt)
        self.assertTrue(any(ln.startswith("kh2sora: HUD gen sheets=6 ") for ln in lines), lines)

    def test_vtf_header_and_pixels(self):
        convert(self.bake, self.out)
        with open(os.path.join(self.out, "materials", "kh2sora", "hud", "face.vtf"), "rb") as f:
            b = f.read()
        self.assertEqual(b[:4], b"VTF\0")
        ver = struct.unpack_from("<2I", b, 4)
        self.assertEqual(ver, (7, 2))
        hsize, w, h, flags = struct.unpack_from("<IHHI", b, 12)
        self.assertEqual((hsize, w, h), (80, 8, 8))           # 8 x 8 is already a power of two
        self.assertTrue(flags & huddata.VTF_NOMIP and flags & huddata.VTF_NOLOD and flags & huddata.VTF_CLAMPS)
        fmt = struct.unpack_from("<I", b, 52)[0]
        self.assertEqual(fmt, huddata.VTF_BGRA8888)
        self.assertEqual(b[56], 1)                            # one mip level
        self.assertEqual(struct.unpack_from("<I", b, 57)[0], 0xFFFFFFFF)   # no low-res thumbnail
        self.assertEqual(len(b), 80 + 8 * 8 * 4)
        self.assertEqual(b[80:84], bytes([10, 20, 30, 255]))  # B G R A of the fake face's first pixel

    def test_npot_sheet_is_padded(self):
        w, h, data = huddata.vtf_rgba_pad(3, 5, bytes([1, 2, 3, 4]) * 15)
        self.assertEqual((w, h), (4, 8))
        self.assertEqual(len(data), 4 * 8 * 4)
        self.assertEqual(data[:4], bytes([3, 2, 1, 4]))        # BGRA
        self.assertEqual(data[12:16], bytes(4))                # padding column: transparent

    def test_no_bake_is_one_line_and_clears_old(self):
        convert(self.bake, self.out)
        empty = os.path.join(self.tmp.name, "nobake")
        os.makedirs(empty)
        r, lines = convert(empty, self.out)
        self.assertEqual(r, "no hud")
        self.assertEqual(len(lines), 1)
        self.assertIn("HUD fallback: no hud bake", lines[0])
        self.assertFalse(os.path.exists(os.path.join(self.out, "lua", "kh2sora", "gen", "hud.lua")))
        self.assertFalse(os.path.exists(os.path.join(self.out, "materials", "kh2sora", "hud")))

    def test_lua_serializer(self):
        self.assertEqual(huddata.lua({"a": [1, 2.5, "x\"\n"], "b": True}), '{a={1,2.5,"x\\"\\n"},b=true}')
        self.assertEqual(huddata.lua(huddata.Zero([7, 8])), "{[0]=7,8}")
        self.assertEqual(huddata.lua(huddata.Zero([])), "{}")
        self.assertEqual(huddata.lua({"not ok": 1, 3: 2}), '{[3]=2,["not ok"]=1}')
        self.assertEqual(huddata.lua(None), "nil")

    def tree(self):
        """{rel path: bytes} of the converted output"""
        out = {}
        for d, _, names in os.walk(self.out):
            for n in names:
                with open(os.path.join(d, n), "rb") as f:
                    out[os.path.relpath(os.path.join(d, n), self.out).replace(os.sep, "/")] = f.read()
        return out

    def looks_json(self, edit):
        p = os.path.join(self.bake, "hud", "looks.json")
        with open(p, encoding="utf-8") as f:
            k = json.load(f)
        edit(k)
        with open(p, "w", encoding="utf-8") as f:
            json.dump(k, f)

    GEN, MAT = "lua/kh2sora/gen/", "materials/kh2sora/hud/"

    def test_looks_written(self):
        r, lines = convert(self.bake, self.out)
        t = self.tree()
        self.assertEqual(sorted(p for p in t if "look" in p), sorted(
            [self.GEN + f"looks/{k}.lua" for k in ("tt6", "wm0", "zz0")]
            + [self.MAT + f"look_{k}.{e}" for k in ("tt6", "zz0") for e in ("vmt", "vtf")]))
        wm0 = t[self.GEN + "looks/wm0.lua"].decode("ascii")
        self.assertTrue(wm0.startswith("-- GENERATED"))
        self.assertIn('mat="kh2sora/hud/look_tt6"', wm0)            # the shared picture
        self.assertIn('key="wm0"', wm0)
        self.assertIn(b'"$basetexture" "kh2sora/hud/look_zz0"', t[self.MAT + "look_zz0.vmt"])
        self.assertEqual(t[self.MAT + "look_zz0.vtf"][80:84], bytes([200, 20, 10, 255]))   # B G R A of hudfix.LOOKS
        self.assertIn("kh2sora: HUD looks 3 (2 textures)", lines)

    def test_looks_do_not_touch_the_rest(self):
        convert(self.bake, self.out)
        want = {p: b for p, b in self.tree().items() if "look" not in p}
        os.remove(os.path.join(self.bake, "hud", "looks.json"))      # a bake from before the looks
        r, lines = convert(self.bake, self.out)
        self.assertEqual((r, self.tree()), ("ok", want))             # the same files, no old look left
        self.assertFalse(os.path.exists(os.path.join(self.out, "lua", "kh2sora", "gen", "looks")))
        self.assertIn("kh2sora: HUD looks 0 (no looks in this bake)", lines)

    def test_bad_look_costs_only_itself(self):
        pic = os.path.join(self.bake, "hud", "looks", "zz0.png")
        with open(pic, "rb") as f:
            png = f.read()
        cases = {"no picture": lambda: os.remove(pic), "bad picture": lambda: open(pic, "wb").close(),
                 "bad rows": lambda: self.looks_json(lambda k: k["seqs"]["zz0"].pop("anims")),
                 "no sequence": lambda: self.looks_json(lambda k: k["seqs"].pop("zz0"))}
        with open(os.path.join(self.bake, "hud", "looks.json"), "rb") as f:
            js = f.read()
        for name, spoil in cases.items():
            with self.subTest(name):
                with open(pic, "wb") as f:
                    f.write(png)
                with open(os.path.join(self.bake, "hud", "looks.json"), "wb") as f:
                    f.write(js)
                spoil()
                r, lines = convert(self.bake, self.out)
                t = self.tree()
                self.assertEqual(r, "ok")
                self.assertEqual([p for p in t if "zz0" in p], [])
                self.assertIn(self.GEN + "looks/wm0.lua", t)
                self.assertIn(self.MAT + "command.vtf", t)
                self.assertEqual(sum(ln.startswith("kh2sora: HUD look zz0 left out: ") for ln in lines), 1, lines)

    def test_unreadable_looks_json(self):
        with open(os.path.join(self.bake, "hud", "looks.json"), "w") as f:
            f.write("{")
        r, lines = convert(self.bake, self.out)
        self.assertEqual(r, "ok")
        self.assertEqual(sum("HUD looks 0 (" in ln for ln in lines), 1, lines)

    def test_looks_failing_as_a_whole_keep_the_hud(self):
        convert(self.bake, self.out)
        want = {p: b for p, b in self.tree().items() if "look" not in p}
        real = huddata.build_looks
        for e in (OSError(28, "disk full"), MemoryError()):
            def half(src, out, log=print):
                real(src, out, lambda s: None)
                raise e
            with self.subTest(e=repr(e)), mock.patch.object(huddata, "build_looks", half):
                r, lines = convert(self.bake, self.out)
                self.assertEqual((r, self.tree()), ("ok", want))     # nothing half written stays
                self.assertEqual(sum(ln.startswith("kh2sora: HUD looks 0 (") for ln in lines), 1, lines)

    def test_path_outside_the_code_page(self):
        r = subprocess.run([sys.executable, huddata.__file__, "--bake", os.path.join(self.tmp.name, "\u30bd"), "--out", self.out],
                           capture_output=True, env=dict(os.environ, PYTHONIOENCODING="cp1252:strict"))
        self.assertEqual((r.returncode, r.stderr), (0, b""))
        self.assertIn(b"?", r.stdout)

    def test_look_fixture_is_current(self):
        convert(self.bake, self.out)
        with open(LOOK_FIXTURE, encoding="ascii") as f:
            want = body(f.read())
        self.assertEqual(body(self.tree()[self.GEN + "looks/wm0.lua"].decode("ascii")), want,
                         "tests/fixtures/look_ref.lua is stale: regenerate (see this file's docstring)")

    def test_fixture_is_current(self):
        convert(self.bake, self.out)
        with open(os.path.join(self.out, "lua", "kh2sora", "gen", "hud.lua"), encoding="ascii") as f:
            got = body(f.read())
        with open(FIXTURE, encoding="ascii") as f:
            want = body(f.read())
        self.assertEqual(got, want, "tests/fixtures/hud_ref.lua is stale: regenerate (see this file's docstring)")


FIXTURE_HEAD = ("-- FIXTURE for tests/test_hudgen.lua: gen/hud.lua as builder/gmod/huddata.py writes it for the MADE-UP KH2 extract of\n"
                "-- builder/tests/hudfix.py (no KH2 bytes, names or numbers from game files: invented rects, ids and text). The real\n"
                "-- gen/hud.lua is git-ignored. Regenerate: <kit python> -I builder/tests/test_gmod_huddata.py --regen\n")


def body(text):
    """the file without its leading comment lines"""
    return "\n".join(ln for ln in text.splitlines() if not ln.startswith("--"))


def regen():
    with tempfile.TemporaryDirectory() as t:
        bake = fake_bake(t)
        out = os.path.join(t, "addon")
        huddata.build(bake, out, log=lambda s: None)
        data = []
        for rel in ("hud.lua", "looks/wm0.lua"):
            with open(os.path.join(out, "lua", "kh2sora", "gen", rel), "rb") as f:
                data.append(f.read().decode("ascii"))
    for path, head, text in ((FIXTURE, FIXTURE_HEAD, data[0]),
                             (LOOK_FIXTURE, FIXTURE_HEAD.replace("gen/hud.lua", "gen/looks/wm0.lua"), data[1])):
        with open(path, "w", encoding="ascii", newline="\n") as f:
            f.write(head + body(text) + "\n")
        print(f"wrote {path}")


if __name__ == "__main__":
    if "--regen" in sys.argv:
        regen()
    else:
        unittest.main()
