"""builder/gmod/face.py: Sora's eye and mouth pictures. Made-up data, plus pins on the user's own extract when there is one."""
import json
import os
import re
import shutil
import struct
import sys
import tempfile
import types
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
import devpaths  # noqa: E402
from boss import roster  # noqa: E402
from costume import roster as wardrobe  # noqa: E402
from gmod import face, msetraw  # noqa: E402

BAKE = devpaths.BAKE


def texa(first, slots, scripts, n, w, h, px, u=0, v=0, dfl=0, tex=1):
    """one made-up TEXA block"""
    st = struct.pack(f"<{len(slots)}H", *slots)
    st += b"\0" * (-len(st) % 4)
    o2 = 40 + len(st)
    body, offs = b"", []
    for s in scripts:
        offs.append(4 * len(scripts) + len(body))
        for op, a, z, x in s:
            body += struct.pack("<hHHH", op | (x << 4 if op == 2 else 0), a, z, 0 if op == 2 else x)
    # script offsets count from the block
    tab = struct.pack(f"<{len(offs)}I", *[o2 + o for o in offs])
    opx = o2 + len(tab) + len(body)
    head = struct.pack("<12H4I", 3, tex, 0, 8, first, first + len(slots) - 1, len(scripts), n, u, v, w, h, 40, o2, opx, dfl)
    blk = head + st + tab + body + bytes(px)
    return b"_DMY\0\0\0\0TEXA" + struct.pack("<I", len(blk)) + blk


class Synthetic(unittest.TestCase):
    def test_blocks(self):
        blink = [(0, 2, 2, 1), (1, 30, 240, 0), (2, 0, 0, -2)]
        t = b"x" * 64 + texa(30, [1, 0, 2], [blink, [(0, 2, 2, 0), (3, 0, 0, 0)]], 2, 4, 2, range(16), 5, 6, 1) + b"_DMY\0\0\0\0_KN5"
        b, = face.blocks(t)
        self.assertEqual((b["tex"], b["u"], b["v"], b["w"], b["h"], b["n"], b["dfl"]), (1, 5, 6, 4, 2, 2, 1))
        self.assertEqual(b["slot"], {30: 0, 32: 1})
        self.assertEqual(b["script"], [blink, [(0, 2, 2, 0), (3, 0, 0, 0)]])
        self.assertEqual(b["px"][1].tolist(), [[8, 9, 10, 11], [12, 13, 14, 15]])

    def test_clut(self):
        rng = np.random.default_rng(1)
        cl = rng.integers(0, 256, (64 * 16, 4), np.uint8)
        px = rng.integers(0, 256, (2, 8, 8), np.uint8)
        pal = cl[(face.CSM1 // 16) * 64 + 16 + face.CSM1 % 16][:, :3]
        skin = np.zeros((16, 16, 3), int)
        skin[4:12, 2:10] = pal[px[1]]
        t = struct.pack("<9I", 0, 1024, 0, 0, 0, 0, 0, 0, 36) + cl.tobytes()
        got, err = face.clut(t, [{"px": px, "u": 2, "v": 4, "w": 8, "h": 8}], skin)
        self.assertEqual(err, 0.0)
        self.assertTrue((got == pal).all())

    def test_clut_short_table(self):
        """Roxas' table: 992 colours, 15.5 rows; his palette is the second of the first row"""
        rng = np.random.default_rng(2)
        cl = rng.integers(0, 256, (992, 4), np.uint8)
        px = rng.integers(0, 256, (1, 8, 8), np.uint8)
        pal = cl[(face.CSM1 // 16) * 64 + 16 + face.CSM1 % 16][:, :3]
        t = struct.pack("<9I", 0, 992, 0, 0, 0, 0, 0, 0, 36) + cl.tobytes()
        got, err = face.clut(t, [{"px": px, "u": 0, "v": 0, "w": 8, "h": 8}], pal[px[0]].astype(int))
        self.assertEqual(err, 0.0)
        self.assertTrue((got == pal).all())

    def test_roxas_slots(self):
        """Sora's shout (78) is Roxas' 158; his own 73 is another thing (a talking loop) and must not answer for Sora's"""
        got = face.roxas_slots("mouth", {30: 0, 36: 6, 73: 8, 76: 10, 158: 19, 160: 20})
        self.assertEqual(got, {30: 0, 36: 6, 42: 10, 73: 10, 76: 10, 78: 19})
        self.assertEqual(face.roxas_slots("eyes", {0: 0, 75: 19}), {0: 0, 66: 19, 68: 19})

    def test_capture_rows(self):
        """the motions a boss puts him into are in the boss's file: their faces (range trigger 23, one value) under the sequence's name"""
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(face.captures(d), {})
            b = os.path.join(d, "out", "boss", "roxas")
            os.makedirs(b)
            rg = [[13, 0, -1, []], [23, 0, 73, [42]], [23, 0, 73, [41]], [23, 100, 197, [1]], [23, 5, 9, [1, 2]], [26, 0, -1, [672]]]
            with open(os.path.join(b, "roxas.json"), "w", encoding="utf-8") as f:
                json.dump({"captures": {"254": {"rg": rg}, "256": {"rg": [[23, 0, 122, [3]]]}, "255": {"rg": []}}}, f)
            self.assertEqual(face.captures(d), {"roxas_cap254": [(0, 73, 42), (0, 73, 41), (100, 197, 1)], "roxas_cap256": [(0, 122, 3)]})

    def test_no_extract(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(face.build(os.path.join(d, "none"), d, {}, log=lambda *_: None), "none")


def mdlx(blocks):
    """a made-up BAR file with one TIM: 1024 colours, the skin's CLUT the first, colour i = (i, i, i)"""
    cl = np.zeros((64 * 16, 4), np.uint8)
    cl[(face.CSM1 // 16) * 64 + face.CSM1 % 16, :3] = np.arange(256)[:, None]
    t = struct.pack("<9I", 0, 1024, 0, 0, 0, 0, 0, 0, 36) + cl.tobytes() + b"".join(blocks) + b"_DMY\0\0\0\0_KN5"
    return b"BAR\x01" + struct.pack("<3I", 1, 0, 0) + struct.pack("<HH4sII", 7, 0, b"face", 32, len(t)) + t


STILL = [(0, 2, 2, 0), (2, 0, 0, -1)]
SHOWN = [(0, 4, 4, 1), (2, 0, 0, -1)]
EYES = dict(first=0, slots=[1, 2], scripts=[STILL, SHOWN], n=2, w=8, h=4)
MOUTH = dict(first=30, slots=[1, 0, 0, 2], scripts=[STILL, SHOWN], n=2, w=4, h=4)


class Bosses(unittest.TestCase):
    """the whole build on made-up files: a boss with picture blocks gets his own key, one without changes nothing"""
    def make(self, d, bosses, broken=()):
        """bosses {name: with a face?} -> gen/face.lua's text, the material files, the log"""
        files = {"obj/P_EX100.mdlx": mdlx([texa(px=[9] * 32 + [40] * 32, v=8, **EYES), texa(px=[7] * 16 + [50] * 16, v=20, **MOUTH)]), "obj/P_EX100.mset": b""}
        skins = {"sora": 9}
        for n, has in bosses.items():
            obj = roster.BOSSES[n].obj
            # his mouth lies above his eyes on the skin (DATA B_EX110_LV99: v 18 and 68), the other way round than Sora's
            t = 0 if n == "sephiroth" else 1   # (DATA N_HB630: his face is on the first picture)
            files[f"obj/{obj}.mdlx"] = mdlx([texa(px=[20] * 32 + [60] * 32, v=20, tex=t, **EYES), texa(px=[21] * 16 + [70] * 16, v=4, tex=t, **MOUTH)] if has else [])
            p = os.path.join(d, "bake", "out", "boss", n)
            os.makedirs(p, exist_ok=True)
            for f in roster.outputs(n):
                open(os.path.join(p, f), "wb").close()
            rg = [[23, 1, 22, [1]], [23, 1, 22, [33]], [13, 0, -1, []], [23, 5, 9, [1, 2]]]
            with open(os.path.join(p, n + ".json"), "w", encoding="utf-8") as f:
                json.dump({"motions": {"10": {"rg": rg}, "0": {"rg": []}}, "captures": {}}, f)
        os.makedirs(os.path.join(d, "bake.work", "kh2"), exist_ok=True)
        kh2 = types.SimpleNamespace(find=lambda n: n if n in files else None, read=files.__getitem__)
        kb = types.SimpleNamespace(Kh2=lambda root: kh2, mset=lambda data: [])

        def model(path):
            path = path.replace("\\", "/")
            if any(f"/boss/{n}/" in path for n in broken):
                raise ValueError("a broken model")
            seph = "/boss/sephiroth/" in path
            skin = np.full((64, 128 if seph else 64, 4), 200, np.uint8)
            if "/boss/" in path:
                skin[20:24, :8], skin[4:8, :4] = 20, 21
            else:
                skin[8:12, :8], skin[20:24, :4] = skins["sora"], 7
            tx = types.SimpleNamespace(w=skin.shape[1], h=64, bgra=skin.tobytes())
            return types.SimpleNamespace(textures=[tx, None] if seph else [None, tx])
        out, log = os.path.join(d, "addon"), []
        with mock.patch.object(face.msetraw, "_kh2bin", lambda: kb), mock.patch.object(face.skrg, "read", model), \
                mock.patch.object(face.forms, "available", lambda bake: []), mock.patch.object(face.floating, "faces", lambda bake: {}):
            face.build(os.path.join(d, "bake"), out, {}, log=log.append)
        def content(*rel):
            with open(os.path.join(out, *rel), "rb") as f:
                return f.read()
        return content(*face.GEN).decode("ascii"), {n: content(*face.MAT, n) for n in sorted(os.listdir(os.path.join(out, *face.MAT)))}, log

    def both(self, bosses, **k):
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            return self.make(a, {}), self.make(b, bosses, **k)

    def test_a_boss_without_blocks(self):
        (text, mats, _), (text2, mats2, _) = self.both({"roxas": False})
        self.assertIn("sora = {", text)
        self.assertEqual((text, mats), (text2, mats2))

    def test_a_boss_with_blocks(self):
        (text, mats, _), (text2, mats2, log) = self.both({"roxas": False, "axel": True})
        self.assertEqual(sorted(set(mats2) - set(mats)), ["boss_axel.vmt", "boss_axel.vtf"])
        self.assertIn(b"kh2sora/face/boss_axel", mats2["boss_axel.vmt"])
        self.assertEqual({k: mats2[k] for k in mats}, mats)
        self.assertTrue(text2.startswith(text[:-len("}\n")]), "Sora's part is as before, his comes after it")
        his = text2[len(text) - 2:]
        eyes, mouth = his.split("mouth = {")
        self.assertIn("boss_axel = {", eyes)
        self.assertIn("eyes = { u = 0, v = 20, w = 8, h = 4,", eyes)
        self.assertIn("slot = { [0] = 0, [1] = 1 }", eyes)
        self.assertIn(" u = 0, v = 4, w = 4, h = 4,", mouth)
        self.assertIn("slot = { [30] = 0, [33] = 1 }", mouth)
        self.assertIn("motion = {\n[10] = { { 1, 22, 1 }, { 1, 22, 33 } },\n}", mouth, "his motions by their slot, only the ranges of a picture script")
        self.assertTrue(any("boss_axel" in x for x in log), log)

    def test_a_boss_whose_face_is_on_another_picture(self):
        """DATA N_HB630.mdlx: both blocks name texture 0, 512 x 256; the game has to know which material it is and how big. Axel's row says nothing of it, as ever"""
        (text, _, _), (text2, mats2, log) = self.both({"axel": True, "sephiroth": True})
        his = text2[text2.index("boss_sephiroth = {"):]
        self.assertTrue(his.startswith("boss_sephiroth = { tex = 0, sw = 128, sh = 64,"), his[:80])
        self.assertIn("eyes = { u = 0, v = 20, w = 8, h = 4,", his)
        self.assertIn("boss_sephiroth.vtf", mats2)
        self.assertIn("boss_axel = {\neyes = {", text2)
        self.assertFalse([x for x in log if "no moving face" in x or "WARNING" in x], log)

    def test_a_broken_boss_costs_only_his_own_face(self):
        (text, mats, _), (text2, mats2, log) = self.both({"axel": True}, broken=("axel",))
        self.assertEqual((text, mats), (text2, mats2))
        self.assertTrue(any("boss_axel" in x and "a broken model" in x for x in log), log)


class Costumes(unittest.TestCase):
    """the world costumes' faces: each at its own texture, equal ones once; without costumes nothing changes"""
    def make(self, d, skins=None, one_block=()):
        """skins = {key: {body: material}} as gmod/costumes.py gives them"""
        files = {"obj/P_EX100.mdlx": mdlx([texa(px=[9] * 32 + [40] * 32, v=8, **EYES), texa(px=[7] * 16 + [50] * 16, v=20, **MOUTH)]), "obj/P_EX100.mset": b""}
        seen = []
        for key in skins or {}:
            t = wardrobe.FACE[key]
            for body, s in wardrobe.BODIES.items():
                mouth = 60 if body == "valor" else 50     # (Valor's pictures are others)
                blk = [texa(px=[20] * 32 + [44] * 32, v=4, tex=t, **EYES), texa(px=[21] * 16 + [mouth] * 16, v=40, tex=t, **MOUTH)]
                files[f"obj/P_EX100_{key.upper()}{s}.mdlx"] = mdlx([] if body == "anti" else blk[:1] if body in one_block else blk)
        kh2 = types.SimpleNamespace(find=lambda n: n if n in files else None, read=files.__getitem__)
        kb = types.SimpleNamespace(Kh2=lambda root: kh2, mset=lambda data: [])
        os.makedirs(os.path.join(d, "bake.work", "kh2"), exist_ok=True)

        def model(path):
            seen.append(os.path.basename(path))
            skin = np.full((64, 128, 4), 200, np.uint8)
            skin[8:12, :8], skin[20:24, :4] = 9, 7
            if "outfits" in path:
                skin[4:8, :8], skin[40:44, :4] = 20, 21
            tx = types.SimpleNamespace(w=128, h=64, bgra=skin.tobytes())
            return types.SimpleNamespace(textures=[tx] * 4)
        out, log = os.path.join(d, "addon"), []
        with mock.patch.object(face.msetraw, "_kh2bin", lambda: kb), mock.patch.object(face.skrg, "read", model), \
                mock.patch.object(face.forms, "available", lambda bake: []), mock.patch.object(face.floating, "faces", lambda bake: {}):
            face.build(os.path.join(d, "bake"), out, {}, log=log.append, skins=skins)
        with open(os.path.join(out, *face.GEN), encoding="ascii") as f:
            return f.read(), sorted(os.listdir(os.path.join(out, *face.MAT))), log

    def skins(self, *keys):
        return {k: {b: f"cos_{k}_t{i // 2}" for i, b in enumerate(wardrobe.BODIES)} for k in keys}

    def both(self, *a, **k):
        with tempfile.TemporaryDirectory() as c, tempfile.TemporaryDirectory() as d:
            return self.make(c), self.make(d, *a, **k)

    def test_without_costumes(self):
        a, b = self.both({})
        self.assertEqual(a, b)
        self.assertNotIn("skin", a[0])

    def test_each_at_its_own_texture(self):
        (text, mats, _), (text2, mats2, log) = self.both(self.skins("wi", "xm"))
        self.assertTrue(text2.startswith(text[:-len("}\n")]), "Sora's part is as before")
        new = text2[len(text) - 2:]
        self.assertEqual(re.findall(r"^(cos_\w+) = \{", new, re.M), [f"cos_{k}_{b}" for k in ("xm", "wi") for b in wardrobe.BODIES if b != "anti"])
        self.assertIn('cos_wi_sora = { skin = "cos_wi_t0", pic = "cos_wi_sora", sw = 128, sh = 64,', new)
        self.assertIn("eyes = { u = 0, v = 4, w = 8, h = 4,", new)
        self.assertIn('cos_wi_valor = { as = "cos_wi_sora", skin = "cos_wi_t0", pic = "cos_wi_valor", sw = 128, sh = 64 },', new, "the same scripts, other pictures")
        self.assertIn('cos_wi_final = { as = "cos_wi_sora", skin = "cos_wi_t2", pic = "cos_wi_sora", sw = 128, sh = 64 },', new, "the same of both")
        self.assertEqual(sorted(set(mats2) - set(mats)), [f"cos_{k}_{b}.{x}" for k in ("wi", "xm") for b in ("sora", "valor") for x in ("vmt", "vtf")])
        self.assertFalse([x for x in log if "WARNING" in x], log)

    def test_one_block_is_no_face_and_no_stop(self):
        text, _, log = self.make(tempfile.mkdtemp(dir=self.tmp()), self.skins("nm"), one_block=("limit",))
        self.assertNotIn("cos_nm_limit", text)
        self.assertIn("cos_nm_final", text)
        self.assertTrue(any("cos_nm_limit" in x for x in log), log)

    def tmp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        return t.name

    def test_real(self):
        """GMODSORA_BAKE = a bake with costumes, .work beside it: 24 faces, their colours found"""
        bake = os.environ.get("GMODSORA_BAKE", "")
        if not os.path.isfile(os.path.join(bake, "out", "outfits", "wi_sora_model.bin")):
            self.skipTest("no bake with costumes")
        k = msetraw._kh2bin().Kh2(os.path.normpath(bake) + ".work/kh2")
        log, mats = [], self.tmp()
        out = face.costumes(bake, k, mats, self.skins(*wardrobe.KEYS), log.append)
        self.assertEqual(len(out), 24, log)
        self.assertEqual({key: (out[f"cos_{key}_sora"]["sw"], out[f"cos_{key}_sora"]["sh"]) for key in wardrobe.KEYS}, {"nm": (128, 128), "xm": (256, 128), "tr": (256, 256), "wi": (512, 256)})
        w = out["cos_wi_sora"]
        self.assertEqual([w["eyes"][x] for x in ("u", "v", "w", "h")] + [w["mouth"][x] for x in ("u", "v", "w", "h")], [6, 20, 96, 64, 22, 90, 64, 32])
        self.assertNotIn(73, {**w["eyes"]["slot"], **w["mouth"]["slot"]}, "an expression he lacks: the block's default script")
        self.assertEqual(len([f for f in os.listdir(mats) if f.endswith(".vtf")]), 12, "equal pictures once")


class Real(unittest.TestCase):
    def test_sora(self):
        root = os.path.join(os.path.normpath(BAKE) + ".work", "kh2")
        k = msetraw._kh2bin().Kh2(root) if os.path.isdir(root) else None
        if k is None or k.find("obj/P_EX100.mdlx") is None:
            self.skipTest("no extract")
        e, m = sorted((b for b in face.blocks(face.tim(k.read("obj/P_EX100.mdlx"))) if b["tex"] == 1), key=lambda b: b["v"])
        self.assertEqual((e["n"], e["w"], e["h"], m["n"], m["w"], m["h"]), (19, 96, 48, 25, 48, 32))
        self.assertEqual(e["script"][e["dfl"]], [(0, 2, 2, 4), (0, 6, 6, 5), (1, 30, 240, 0), (2, 0, 0, -3)])
        self.assertFalse(set(e["slot"]) & set(m["slot"]), "one number never means both")
        mo = face.motions(k.read("obj/P_EX100.mset"), {"guard": 692, "idle": 2}, False)
        self.assertEqual(mo, {"guard": [(0, 37, 28), (37, 50, 24), (50, 60, 21), (0, 8, 76), (8, 35, 78), (35, 60, 76)]})

    def test_axel(self):
        """KH2SORA_AXEL_FACE = a bake with him (out/boss/axel, .work beside it)"""
        bake = os.environ.get("KH2SORA_AXEL_FACE")
        if not bake:
            self.skipTest("KH2SORA_AXEL_FACE not set")
        k = msetraw._kh2bin().Kh2(os.path.normpath(bake) + ".work/kh2")
        e, m = face.pair(face.tim(k.read("obj/B_EX110_LV99.mdlx")))
        self.assertEqual([e[x] for x in ("u", "v", "w", "h", "n", "dfl")], [0, 68, 96, 32, 12, 8])
        self.assertEqual([m[x] for x in ("u", "v", "w", "h", "n", "dfl")], [20, 18, 48, 32, 9, 0])
        rows = face.boss_motions(bake, "axel")
        self.assertEqual(len(rows), 27)
        self.assertEqual({r[2] for rs in rows.values() for r in rs}, {10, 11, 32, 33, 35, 65, 66, 86, 95, 96})
        self.assertTrue(all(s in {**e["slot"], **m["slot"]} for rs in rows.values() for _, _, s in rs))

    def test_sephiroth(self):
        """KH2SORA_SEPH_FACE = a folder with his baked files (sephiroth.json, model.bin), KH2SORA_KH2 = a KH2 extract with his obj/N_HB630.mdlx"""
        his, kh2 = os.environ.get("KH2SORA_SEPH_FACE"), os.environ.get("KH2SORA_KH2")
        if not (his and kh2):
            self.skipTest("KH2SORA_SEPH_FACE, KH2SORA_KH2 not set")
        tex = face.boss_tex("sephiroth")
        with open(os.path.join(kh2, "obj", "N_HB630.mdlx"), "rb") as f:
            k = types.SimpleNamespace(read=lambda n, b=f.read(): b)
        tab, atlas, err = face.body(k, "N_HB630", face.skin_of(os.path.join(his, "model.bin"), tex), tex)
        e, m = tab["eyes"], tab["mouth"]
        self.assertEqual([e[x] for x in ("u", "v", "w", "h", "n", "dfl")], [48, 16, 96, 48, 10, 8])
        self.assertEqual([m[x] for x in ("u", "v", "w", "h", "n", "dfl")], [44, 96, 32, 32, 10, 0])
        self.assertLess(err, 3)
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "out", "boss"))
            shutil.copytree(his, os.path.join(d, "out", "boss", "sephiroth"))
            rows, caps = face.boss_motions(d, "sephiroth"), face.captures(d)
        self.assertEqual({r[2] for rs in rows.values() for r in rs}, {1, 7, 11, 35, 65, 67, 75, 77, 85, 86})
        self.assertTrue(all(s in {**e["slot"], **m["slot"]} for rs in rows.values() for _, _, s in rs))
        self.assertEqual({r[2] for r in caps["sephiroth_cap252"]}, {41, 88}, "Sora's own faces: Block")
        self.assertIn((0, 74, 90), caps["sephiroth_cap253"])
        self.assertEqual({r[2] for r in caps["sephiroth_cap254"]}, {87, 88}, "held")


if __name__ == "__main__":
    unittest.main()
