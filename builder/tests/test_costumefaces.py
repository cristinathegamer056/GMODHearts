"""builder/hud/costumefaces.py + gmod/huddata.py build_costumes: the world costumes' portraits. Made-up files; with GMODSORA_BAKE = a bake with costumes and
its .work, the real 28 are read too.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_costumefaces.py
"""
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
sys.path.insert(0, HERE)
import hudfix  # noqa: E402
from costume import roster  # noqa: E402
from gmod import huddata  # noqa: E402
from hud import costumefaces, hudbake, picklooks, pieces  # noqa: E402
from PIL import Image  # noqa: E402

FACES = ["face"] + ["face_" + b for b in list(roster.BODIES)[1:]]


class Made(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.d = t.name

    def put(self, root, rel, data):
        p = os.path.join(root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(data)

    def costumes(self, kh2, keys, skip=(), hd=True):
        """each body's archive as Sora's; HD 4 x as big, all forms but Valor alike; Christmas is tall"""
        for key in keys:
            for i, (name, (rel, pic)) in enumerate(costumefaces.files(key).items()):
                if (key, name) in skip:
                    continue
                w, h = (16, 32) if key == "xm" else (32, 16)
                self.put(kh2, rel, hudfix.actor_face(hudfix.disc_page(w, h, b"\x01" * (w * h), {1: (70 + i, 80, 90, 0x80)})))
                if hd:
                    v = 200 if name == "face_valor" else 100
                    self.put(kh2, pic, hudfix.dds32(w * 4, h * 4, bytes([v, 2, 3, 255]) * (w * h * 16)))

    def bake(self, name="kh2", keys=("wi", "xm"), ps2=False, faces=None, **k):
        kh2 = (hudfix.make_disc if ps2 else hudfix.make_extract)(os.path.join(self.d, name), actor=True)
        self.costumes(kh2, keys, hd=not ps2, **k)
        out, buf = os.path.join(self.d, name + "_bake", "hud"), io.StringIO()
        with redirect_stdout(buf):
            self.assertIsNotNone(hudbake.bake(kh2, out, ps2=ps2, faces=faces))
        return out, buf.getvalue().splitlines()

    def table(self, out, key):
        with open(os.path.join(out, "costume", key + ".json"), encoding="utf-8") as f:
            return json.load(f)

    def tree(self, root):
        o = {}
        for d, _, fs in os.walk(root):
            for f in fs:
                with open(os.path.join(d, f), "rb") as fh:
                    o[os.path.relpath(os.path.join(d, f), root).replace("\\", "/")] = fh.read()
        return o

    def test_pc(self):
        out, lines = self.bake(skip=(("wi", "face_limit"),))
        t = self.table(out, "wi")
        self.assertEqual(sorted(t["sheets"]), sorted(set(FACES) - {"face_limit"}))
        self.assertEqual({t["seqs"][n]["sheet"] for n in t["seqs"]}, set(t["sheets"]))
        s = t["sheets"]
        self.assertEqual((s["face"]["w"], s["face"]["scale"], s["face"]["file"], s["face_final"]["file"], s["face_valor"]["file"]), (128, 4, "costume/wi_0.png", "costume/wi_0.png", "costume/wi_1.png"))
        with Image.open(os.path.join(out, "costume/wi_1.png")) as im:
            self.assertEqual(im.convert("RGBA").getpixel((5, 5)), (3, 2, 200, 255))
        x = self.table(out, "xm")["sheets"]["face"]
        self.assertEqual((x["w"], x["h"], x["ps2w"], x["ps2h"]), (64, 128, 16, 32), "Christmas is tall")
        self.assertEqual(sorted(os.listdir(os.path.join(out, "costume"))), ["wi.json", "wi_0.png", "wi_1.png", "xm.json", "xm_0.png", "xm_1.png"])
        self.assertEqual([ln for ln in lines if "costume" in ln], ["hud: costume portraits xm 7, wi 6"])

    def test_disc_and_the_own_pc_copy(self):
        out, _ = self.bake(ps2=True, keys=("wi",))
        s = self.table(out, "wi")["sheets"]["face"]
        self.assertEqual((s["w"], s["scale"]), (32, 1))
        faces = os.path.join(self.d, "pcfaces")
        self.put(faces, costumefaces.files("wi")["face"][1], hudfix.dds32(128, 64, bytes([9, 8, 7, 255]) * (128 * 64)))
        self.put(faces, costumefaces.files("wi")["face_valor"][1], b"broken" * 40)
        out, _ = self.bake("kh2b", ps2=True, keys=("wi",), faces=faces)
        t = self.table(out, "wi")["sheets"]
        self.assertEqual((t["face"]["scale"], t["face_valor"]["scale"], t["face_final"]["scale"]), (4, 1, 1), "HD where it fits, the disc's else")

    def test_run_as_the_build_does(self):
        """Build-KH2.ps1 starts hudbake.py as a program, not as a part of the package"""
        import subprocess
        kh2 = hudfix.make_extract(os.path.join(self.d, "k"), actor=True)
        self.costumes(kh2, ("wi",))
        out = os.path.join(self.d, "b")
        r = subprocess.run([sys.executable, "-I", "-B", os.path.join(HERE, "..", "hud", "hudbake.py"), "--kh2", kh2, "--out", out], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("costume portraits wi 7", r.stdout)
        self.assertEqual(len(self.table(out, "wi")["sheets"]), 7)

    def test_a_broken_one_costs_only_itself(self):
        kh2 = hudfix.make_extract(os.path.join(self.d, "k"), actor=True)
        self.costumes(kh2, ("nm",))
        self.put(kh2, costumefaces.files("nm")["face_master"][0], b"nothing")
        buf = io.StringIO()
        with redirect_stdout(buf):
            hudbake.bake(kh2, os.path.join(self.d, "b"))
        self.assertEqual(sorted(self.table(os.path.join(self.d, "b"), "nm")["sheets"]), sorted(set(FACES) - {"face_master"}))
        self.assertEqual(len([ln for ln in buf.getvalue().splitlines() if "face_master" in ln and "nm" in ln]), 1)

    def test_the_hud_is_todays_without_and_with_them(self):
        a, _ = self.bake("a", keys=())
        self.assertFalse(os.path.exists(os.path.join(a, "costume")))
        b, _ = self.bake("b")
        ta, tb = self.tree(a), self.tree(b)
        self.assertEqual({k: v for k, v in tb.items() if not k.startswith("costume/")}, ta)

    def test_a_failure_as_a_whole_keeps_the_hud(self):
        with mock.patch.object(costumefaces, "bake", side_effect=RuntimeError("x")):
            out, lines = self.bake()
        self.assertTrue(os.path.isfile(os.path.join(out, "hud.json")))
        self.assertFalse(os.path.exists(os.path.join(out, "costume")))
        self.assertEqual(len([ln for ln in lines if "costume" in ln]), 1)

    # ---- the converter
    def convert(self, hud, name):
        out, log = os.path.join(self.d, name), []
        huddata.build(os.path.dirname(hud), out, log=log.append)
        return self.tree(out), log

    def test_converted(self):
        a, _ = self.bake("a", keys=())
        b, _ = self.bake("b")
        ta, _ = self.convert(a, "oa")
        tb, log = self.convert(b, "ob")
        self.assertEqual({k: tb[k] for k in ta}, ta, "gen/hud.lua and today's pictures are the same")
        self.assertEqual(sorted(set(tb) - set(ta)), ["lua/kh2sora/gen/costume/wi.lua", "lua/kh2sora/gen/costume/xm.lua"]
                         + [f"materials/kh2sora/hud/cos_{k}_{n}.{x}" for k in ("wi", "xm") for n in (0, 1) for x in ("png",)], "PNG: the same pixels in a ninth of the size")
        t = tb["lua/kh2sora/gen/costume/wi.lua"].decode("ascii")
        self.assertIn('key="wi"', t)
        self.assertIn('mat="kh2sora/hud/cos_wi_1.png"', t)
        with open(os.path.join(b, "costume", "wi_1.png"), "rb") as f:
            self.assertEqual(tb["materials/kh2sora/hud/cos_wi_1.png"], f.read(), "the bake's own file")
        old = os.path.join(self.d, "ob", "materials", "kh2sora", "hud", "cos_wi_1.vtf")
        open(old, "w").close()   # an earlier build's
        self.convert(b, "ob")
        self.assertFalse(os.path.exists(old))
        self.assertIn("face_final=", t)
        self.assertTrue(any("costume portraits 2" in x for x in log), log)
        shutil.rmtree(os.path.join(b, "costume"))
        self.assertEqual(self.convert(b, "ob")[0], ta, "an earlier convert's are gone")

    def test_a_table_that_does_not_read(self):
        b, _ = self.bake("b")
        with open(os.path.join(b, "costume", "wi.json"), "w") as f:
            f.write("{")
        t, log = self.convert(b, "o")
        self.assertNotIn("lua/kh2sora/gen/costume/wi.lua", t)
        self.assertIn("lua/kh2sora/gen/costume/xm.lua", t)
        self.assertFalse([k for k in t if "cos_wi" in k])

    def test_the_own_pc_copys_list(self):
        """picklooks --faces fetches them for a disc build, after the eight there were"""
        with open(picklooks.FACES, encoding="utf-8") as f:
            rows = [r[0] for r in json.load(f)["files"]]
        self.assertEqual(rows, [v[1] for v in pieces.ACTOR_FACE.values()] + [v[1] for k in roster.KEYS for v in costumefaces.files(k).values()])


@unittest.skipUnless(os.path.isfile(os.path.join(os.environ.get("GMODSORA_BAKE", ""), "out", "outfits", "wi_sora_model.bin")), "no bake with costumes (GMODSORA_BAKE)")
class RealBake(unittest.TestCase):
    def test_all_28(self):
        bake = os.path.normpath(os.environ["GMODSORA_BAKE"])
        with open(os.path.join(bake, "build-info.txt"), encoding="utf-8", errors="replace") as f:
            ps2 = "source: PS2" in f.read()
        with tempfile.TemporaryDirectory() as d, redirect_stdout(io.StringIO()):
            self.assertEqual(costumefaces.bake(bake + ".work/kh2", d, ps2), {k: 7 for k in roster.KEYS})
            for k in roster.KEYS:
                with open(os.path.join(d, "costume", k + ".json"), encoding="utf-8") as f:
                    t = json.load(f)
                self.assertEqual({(s["ps2w"], s["ps2h"]) for s in t["sheets"].values()}, {(128, 256) if k == "xm" else (256, 128)})
                self.assertEqual({len(q["agroups"]) for q in t["seqs"].values()}, {4}, "normal, low, hurt, beaten")


if __name__ == "__main__":
    unittest.main()
