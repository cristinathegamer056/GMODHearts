"""HUD plan H1: builder/hud (kh2hud readers + hudbake) turns KH2's HUD files into <out>/hud.json + <out>/sheets/*.png.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_hudbake.py
Only made-up data (builder/tests/hudfix.py writes a tiny fake KH2 extract). No KH2 file is read.
"""
import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, HERE)
import hudfix  # noqa: E402
from hud import disc, disctext, hudbake, kh2hud, pieces  # noqa: E402
from PIL import Image  # noqa: E402


class ReaderTests(unittest.TestCase):
    def test_seqd_round_trip(self):
        s = kh2hud.read_seqd(hudfix.seqd(**hudfix.GAUG))
        self.assertEqual(len(s["sprites"]), 3)
        self.assertEqual(s["sprites"][1][:4], (16, 0, 32, 8))      # unk00 dropped: left top right bottom first
        self.assertEqual(s["sprites"][1][6], 0x80FF0000)
        self.assertEqual(s["parts"][1], (8, -4, 24, 4, 1))
        self.assertEqual(s["sgroups"], [(0, 2)])
        a = dict(zip(kh2hud.ANIM_COLS, s["anims"][1]))
        self.assertEqual((a["sg"], a["f0"], a["f1"], a["tx0"], a["ty1"]), (0, 10, 20, 7, 1))
        self.assertEqual((a["cx0"], a["cy0"], a["cx1"], a["cy1"]), (0.0, 1.0, 1.0, 1.0))
        self.assertEqual((a["col0"], a["col1"]), (0x00808080, 0x80808080))
        g = dict(zip(kh2hud.AGROUP_COLS, s["agroups"][0]))
        self.assertEqual((g["count"], g["noloop"], g["light_x"], g["text_y"], g["ui_pad"], g["text_x"]), (2, 1, 6, -12, 45, 360))
        self.assertEqual(len(kh2hud.ANIM_COLS), 37)

    def test_layd(self):
        lay = kh2hud.read_layd(hudfix.layd([(0, 1, 0, 0, 10, 20)], [(0, 1)], [hudfix.seqd(**hudfix.COMW), hudfix.seqd(**hudfix.GAUG)]))
        self.assertEqual(lay["props"], [(0, 1, 0, 0, 10, 20)])
        self.assertEqual(lay["groups"], [(0, 1)])
        self.assertEqual([len(s["sprites"]) for s in lay["seqs"]], [1, 3])

    def test_bar_and_imgd(self):
        b = hudfix.bar([(0x18, "gaug", hudfix.imgd(64, 32)), (0x19, "gaug", hudfix.seqd(**hudfix.COMW))])
        self.assertEqual([e[1] for e in kh2hud.read_bar(b)], ["gaug", "gaug"])
        self.assertEqual(kh2hud.imgd_size(kh2hud.bar_entry(b, "gaug", b"IMGD")), (64, 32))
        self.assertEqual(kh2hud.bar_entry(b, "gaug", b"SEQD")[:4], b"SEQD")
        with self.assertRaises(KeyError):
            kh2hud.bar_entry(b, "nope")

    def test_msgs_and_text(self):
        t = kh2hud.read_msgs(hudfix.msgs({480: hudfix.kh2("Attack"), 0x4E83: hudfix.kh2("Dodge Roll")}))
        self.assertEqual(kh2hud.kh2_text(t[480]), "Attack")
        self.assertEqual(kh2hud.msg(t, 0xCE83), t[0x4E83])               # 0x8000 bit ignored
        self.assertIsNone(kh2hud.msg(t, 999))
        self.assertEqual(kh2hud.kh2_text(bytes([0x2e, 0x01, 0x90, 0x02, 0xff])), "A 0\n{ff}")

    def test_abilities(self):
        items = b"\1\0\0\0\3\0\0\0" + b"".join(hudfix.item_row(*r) for r in hudfix.ABILITY_ROWS)
        ab = kh2hud.read_abilities(hudfix.bar([(2, "item", items)]))
        self.assertEqual([(a["item"], a["cat"], a["ap"]) for a in ab], [(269, 2, 2), (564, 3, 3)])
        self.assertEqual(ab[0]["name_msg"], 0xB999)


class BakeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.kh2 = hudfix.make_extract(os.path.join(self.tmp.name, "kh2"))
        self.out = os.path.join(self.tmp.name, "hud")
        self.recipe = os.path.join(self.tmp.name, "sounds_recipe.json")
        with open(self.recipe, "w") as f:
            json.dump({"hud": {"font_widths": [9] * 280, "icon_widths": list(range(256))}}, f)

    def tearDown(self):
        self.tmp.cleanup()

    def bake(self, **kw):
        buf = io.StringIO()
        with redirect_stdout(buf):
            r = hudbake.bake(self.kh2, self.out, **kw)
        return r, buf.getvalue().splitlines()

    def test_bake_writes_json_and_sheets(self):
        r, lines = self.bake(recipe=self.recipe)
        self.assertIsNotNone(r)
        with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
            h = json.load(f)
        self.assertEqual(h["v"], 1)
        sh = h["sheets"]
        self.assertEqual(sorted(sh), ["camp", "command", "face", "font", "gauge", "icon"])
        self.assertEqual((sh["gauge"]["w"], sh["gauge"]["h"], sh["gauge"]["ps2w"], sh["gauge"]["ps2h"], sh["gauge"]["scale"]),
                         (128, 64, 64, 32, 2))
        self.assertEqual((sh["camp"]["ps2w"], sh["camp"]["scale"]), (32, 2))
        self.assertEqual((sh["face"]["w"], sh["face"]["h"], sh["face"]["scale"]), (8, 8, 1))
        for name, s in sh.items():
            p = os.path.join(self.out, s["file"])
            self.assertTrue(os.path.isfile(p), p)
            with Image.open(p) as im:
                self.assertEqual(im.size, (s["w"], s["h"]), name)
        with Image.open(os.path.join(self.out, sh["face"]["file"])) as im:   # BGRA DDS -> RGBA
            self.assertEqual(im.convert("RGBA").getpixel((0, 0)), (30, 20, 10, 255))
        # sequences: rows kept in file order, 0-based ids as KH2 counts them
        self.assertEqual(sorted(h["seqs"]), ["camp0", "camp1", "command", "gauge"])
        g = h["seqs"]["gauge"]
        self.assertEqual(g["sheet"], "gauge")
        self.assertEqual(len(g["sprites"]), 3)
        self.assertEqual(g["sprites"][1][:4], [16, 0, 32, 8])
        self.assertEqual(g["parts"][1], [8, -4, 24, 4, 1])
        self.assertEqual(len(g["anims"][0]), len(kh2hud.ANIM_COLS))
        self.assertEqual(h["cols"]["anim"], kh2hud.ANIM_COLS)
        self.assertEqual(h["seqs"]["camp1"]["sheet"], "camp")
        self.assertEqual(h["layouts"]["camp"]["props"][1], [0, 1, 0, 5, 30, 40])
        # font + icons
        self.assertEqual(h["font"]["widths"][:3], [5, 6, 7])          # fontinfo.bar 'sys', not the recipe
        self.assertEqual(len(h["font"]["widths"]), 280)
        self.assertEqual(h["font"]["cols"], 28)
        self.assertEqual(h["icons"]["widths"][:3], [0, 1, 2])        # recipe hud.icon_widths
        self.assertEqual(h["icons"]["buttons"]["ps_triangle"], 67)
        self.assertEqual(h["icons"]["buttons"]["xb_y"], 34)
        # labels: every pieces.LABELS key, raw codes + readable text
        for k, mid in pieces.LABELS.items():
            self.assertEqual(h["labels"][k]["msg"], mid, k)
            self.assertTrue(h["labels"][k]["codes"], k)
        self.assertEqual(h["labels"]["cmd_attack"]["text"][0], "L")
        # abilities in 03system order, with their name / description labels
        ab = h["abilities"]
        self.assertEqual([(a["item"], a["cat"], a["cat_name"], a["ap"]) for a in ab], [(269, 2, "action", 2), (564, 3, "growth", 3)])
        self.assertEqual(h["labels"][ab[0]["name"]]["text"], "Aerial Sweep")
        self.assertEqual(h["labels"][ab[0]["desc"]]["text"], "Sweep\ndown")
        self.assertEqual(h["labels"][ab[1]["name"]]["text"], "Dodge Roll")
        # pieces: tagged KH2 numbers
        for name, p in h["pieces"].items():
            self.assertRegex(p["src"], r"(EXE|DATA|PUBLIC|GUESS|PHH)", name)
        self.assertEqual(h["pieces"]["cmenu"]["ag_back"], 6)
        # the build-time log line
        n_spr = 3 + 1 + 1 + 3
        n_grp = 1 + 1 + 1 + 1
        self.assertIn(f"kh2sora: HUD bake sprites={n_spr} groups={n_grp} labels={len(h['labels'])}", lines)
        self.assertEqual(r["sprites"], n_spr)

    def test_target_marks_are_optional(self):
        """s9: tt0field 'fiel' (the lock-on marks) goes in when the extract has both of its files; else only they are missing"""
        _, lines = self.bake()
        self.assertIn("hud: no target marks in this extract (the plain ones stay)", lines)
        f2d, ent, png = pieces.MARK
        for rel in (f2d, png):
            os.makedirs(os.path.dirname(os.path.join(self.kh2, rel)), exist_ok=True)
        with open(os.path.join(self.kh2, f2d), "wb") as f:
            f.write(hudfix.bar([(0x18, ent, hudfix.imgd(32, 16)), (0x19, ent, hudfix.seqd(**hudfix.GAUG))]))
        self.assertIn("hud: no target marks in this extract (the plain ones stay)", self.bake()[1])
        hudfix.png(os.path.join(self.kh2, png), 128, 64)
        self.assertIsNotNone(self.bake()[0])
        with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
            h = json.load(f)
        self.assertEqual((h["sheets"]["mark"]["ps2w"], h["sheets"]["mark"]["scale"], h["seqs"]["mark"]["sheet"]), (32, 4, "mark"))

    def test_the_gauge_of_saix_is_optional(self):
        """org4 S1: the picture and sequences of his mission's gauge ('gage' IMGD + SEQD): with both files a sheet more, without them or unreadable the HUD is as before"""
        self.assertIsNotNone(self.bake()[0])
        f2d, ent, png = pieces.BERSERK
        self.assertEqual(ent, "gage")
        for rel in (f2d, png):
            os.makedirs(os.path.dirname(os.path.join(self.kh2, rel)), exist_ok=True)
        hudfix.png(os.path.join(self.kh2, png), 128, 128)
        for data, want in ((hudfix.bar([(0x18, ent, hudfix.imgd(32, 32)), (0x19, ent, hudfix.seqd(**hudfix.GAUG))]), True), (b"BAR\1", False),
                           (hudfix.bar([(0x18, ent, hudfix.imgd(32, 32)), (0x19, ent, b"SEQD")]), False)):
            with open(os.path.join(self.kh2, f2d), "wb") as f:
                f.write(data)
            r, lines = self.bake()
            self.assertIsNotNone(r, lines)
            with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
                h = json.load(f)
            self.assertEqual(("berserk" in h["sheets"], "berserk" in h["seqs"], os.path.isfile(os.path.join(self.out, "sheets", "berserk.png"))), (want,) * 3)
            self.assertEqual(sum(ln.startswith("hud: Saix's gauge left out: ") for ln in lines), 0 if want else 1, lines)
            if want:
                self.assertEqual((h["sheets"]["berserk"]["ps2w"], h["sheets"]["berserk"]["scale"], h["seqs"]["berserk"]["sheet"]), (32, 4, "berserk"))

    def test_no_recipe_no_icon_widths(self):
        r, _ = self.bake()
        with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
            self.assertIsNone(json.load(f)["icons"]["widths"])

    def test_actor_face(self):
        """KH2's own HP-gauge face (P_EX100.a.us 'face') takes the face sheet's place, with its sequence"""
        kh2 = hudfix.make_extract(os.path.join(self.tmp.name, "kh2a"), actor=True)
        buf = io.StringIO()
        with redirect_stdout(buf):
            self.assertIsNotNone(hudbake.bake(kh2, self.out))
        lines = buf.getvalue().splitlines()
        with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
            h = json.load(f)
        f = h["sheets"]["face"]
        self.assertEqual([f[k] for k in ("w", "h", "ps2w", "ps2h", "scale")], [128, 64, 32, 16, 4])
        self.assertIn("P_EX100.a.us 'face'", f["src"])
        with Image.open(os.path.join(self.out, f["file"])) as im:
            self.assertEqual(im.convert("RGBA").getpixel((0, 0)), (3, 2, 1, 255))
        q = h["seqs"]["face"]
        self.assertEqual(q["sheet"], "face")
        self.assertEqual(q["parts"], [list(r) for r in hudfix.FACE["parts"]])
        self.assertEqual(q["agroups"][1][:2], [1, 1])
        self.assertFalse(os.path.exists(os.path.join(self.out, "sheets", "face_new.png")))
        self.assertEqual([l for l in lines if "WARNING" in l], [])
        # Roxas: his archive without the HD picture -> its own (PS2) picture at scale 1, as a PS2 build has it; one note
        r = h["sheets"]["face_roxas"]
        self.assertEqual([r[k] for k in ("w", "h", "ps2w", "ps2h", "scale")], [32, 16, 32, 16, 1])
        self.assertIn("P_EX110_BTLF.a.us 'face'", r["src"])
        with Image.open(os.path.join(self.out, r["file"])) as im:
            self.assertEqual(im.convert("RGBA").getpixel((5, 5)), (70, 80, 90, 255))
        self.assertEqual(h["seqs"]["face_roxas"]["sprites"][0][:4], [0.5, 0.5, 15.5, 15.5])   # inset as on the disc
        note = [l for l in lines if "face_roxas" in l]
        self.assertEqual(len(note), 1, lines)
        self.assertIn("its PS2 picture is used", note[0])

    def test_the_forms_faces(self):
        """each Drive form's own face (its actor archive), its own cells; one that is missing is a note, Sora's stays (D-HUD-64)"""
        self.assertEqual({n for n in pieces.ACTOR_FACE if n.startswith("face_")} - {"face_roxas"},
                         {"face_" + f for f in ("valor", "wisdom", "limit", "master", "final", "anti")})
        for ps2 in (False, True):
            with self.subTest(ps2=ps2):
                kh2 = (hudfix.make_disc if ps2 else hudfix.make_extract)(os.path.join(self.tmp.name, "kh2f%d" % ps2), actor=True)
                buf = io.StringIO()
                with redirect_stdout(buf):
                    self.assertIsNotNone(hudbake.bake(kh2, self.out, ps2=ps2))
                with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
                    h = json.load(f)
                for name, c, d in hudfix.FORM_FACES:
                    r = h["sheets"][name]
                    self.assertEqual((r["scale"], r["ps2w"]), (1 if ps2 else 4, 32))
                    with Image.open(os.path.join(self.out, r["file"])) as im:
                        self.assertEqual(im.convert("RGBA").getpixel((5, 5)), (*c, 255))
                    self.assertEqual((h["seqs"][name]["sheet"], h["seqs"][name]["parts"]), (name, [list(p) for p in d["parts"]]))
                self.assertNotIn("face_wisdom", h["sheets"])
                notes = [l for l in buf.getvalue().splitlines() if l.startswith("hud: no HUD face of")]
                self.assertEqual([l.split()[5] for l in notes], ["wisdom", "master", "final", "anti"])
                self.assertTrue(all(l.endswith("Sora's is shown") for l in notes), notes)

    def test_actor_faces_are_in_the_kit_lists(self):
        """every file pieces.ACTOR_FACE reads is one sorabuild's kh2pick extracts (PC) / builder/ps2 unpacks (PS2)"""
        kit = os.path.join(BUILDER, "sorabuild", "kit")
        with open(os.path.join(kit, "kh2_files.json"), encoding="utf-8") as f:
            pc = {r[0] for r in json.load(f)["files"]}
        with open(os.path.join(kit, "kh2_files_ps2.json"), encoding="utf-8") as f:
            ps2 = json.dumps(json.load(f)["files"])
        for name, (rel, hd) in pieces.ACTOR_FACE.items():
            self.assertIn(rel, pc, name); self.assertIn(hd, pc, name); self.assertIn(f'"{rel}"', ps2, name)

    def test_no_actor_face_keeps_the_shop_portrait(self):
        r, lines = self.bake()
        self.assertIsNotNone(r)
        warn = [l for l in lines if l.startswith("hud: WARNING: no HUD face")]
        self.assertEqual(len(warn), 1, lines)                      # Sora: shop portrait
        self.assertTrue(warn[0].endswith("the shop portrait is shown"), warn)
        note = [l for l in lines if l.startswith("hud: no HUD face of Roxas")]
        self.assertEqual(len(note), 1, lines)                      # Roxas' file is optional: a plain note
        with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
            h = json.load(f)
        self.assertEqual([h["sheets"]["face"][k] for k in ("w", "h", "scale")], [8, 8, 1])
        self.assertNotIn("face", h["seqs"])

    def test_bad_actor_face_keeps_the_shop_portrait(self):
        kh2 = hudfix.make_extract(os.path.join(self.tmp.name, "kh2b"), actor=True)
        with open(os.path.join(kh2, pieces.ACTOR_FACE["face"][1]), "wb") as f:   # an HD picture of the wrong shape
            f.write(hudfix.dds32(100, 64, bytes(4 * 100 * 64)))
        buf = io.StringIO()
        with redirect_stdout(buf):
            self.assertIsNotNone(hudbake.bake(kh2, self.out))
        self.assertTrue(any("not a whole multiple" in l for l in buf.getvalue().splitlines()))
        with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
            h = json.load(f)
        self.assertEqual([h["sheets"]["face"][k] for k in ("w", "h")], [8, 8])
        self.assertNotIn("face", h["seqs"])
        with Image.open(os.path.join(self.out, "sheets", "face.png")) as im:
            self.assertEqual(im.convert("RGBA").getpixel((0, 0)), (30, 20, 10, 255))
        self.assertFalse(os.path.exists(os.path.join(self.out, "sheets", "face_new.png")))

    def test_missing_file_is_one_line_skip(self):
        for rel in (pieces.SHEETS["camp"][2], pieces.FACE, pieces.SYSBAR):
            with self.subTest(rel=rel):
                tmp = tempfile.TemporaryDirectory()
                kh2 = hudfix.make_extract(os.path.join(tmp.name, "kh2"), skip=(rel,))
                out = os.path.join(tmp.name, "hud")
                buf = io.StringIO()
                with redirect_stdout(buf):
                    r = hudbake.bake(kh2, out)
                lines = buf.getvalue().splitlines()
                self.assertIsNone(r)
                self.assertEqual(len(lines), 1, lines)
                self.assertTrue(lines[0].startswith("hud: no hud bake:"), lines)
                self.assertIn(rel, lines[0])
                self.assertFalse(os.path.exists(out))
                tmp.cleanup()

    def test_no_install_is_one_line_skip(self):
        buf = io.StringIO()
        with redirect_stdout(buf):
            r = hudbake.bake(os.path.join(self.tmp.name, "nothing"), self.out)
        self.assertIsNone(r)
        self.assertEqual(len(buf.getvalue().splitlines()), 1)
        self.assertFalse(os.path.exists(self.out))

    def test_rebake_replaces_old_output(self):
        os.makedirs(os.path.join(self.out, "sheets"))
        with open(os.path.join(self.out, "sheets", "stale.png"), "wb") as f:
            f.write(b"x")
        self.bake()
        self.assertFalse(os.path.exists(os.path.join(self.out, "sheets", "stale.png")))
        self.assertTrue(os.path.isfile(os.path.join(self.out, "hud.json")))

    def looks(self):
        with open(os.path.join(self.out, "looks.json"), encoding="utf-8") as f:
            return json.load(f)

    def test_looks(self):
        r, lines = self.bake()
        k = self.looks()
        self.assertEqual((k["v"], sorted(k["seqs"]), sorted(k["sheets"])), (1, ["tt6", "wm0", "zz0"], ["tt6", "wm0", "zz0"]))
        self.assertEqual(k["sheets"]["zz0"]["file"], "looks/zz0.png")
        self.assertEqual((k["sheets"]["zz0"]["w"], k["sheets"]["zz0"]["ps2w"], k["sheets"]["zz0"]["scale"]), (64, 32, 2))
        self.assertEqual(k["sheets"]["wm0"]["file"], "looks/tt6.png")           # same pixels: one picture
        self.assertEqual(sorted(os.listdir(os.path.join(self.out, "looks"))), ["tt6.png", "zz0.png"])
        self.assertEqual(k["seqs"]["zz0"]["sheet"], "zz0")
        self.assertEqual(len(k["seqs"]["zz0"]["anims"][0]), len(kh2hud.ANIM_COLS))
        said = [ln for ln in lines if "look" in ln]
        self.assertEqual(len(said), 1, said)
        self.assertTrue(said[0].startswith("hud: looks 3 of 27 (2 pictures), not in this KH2 extract: tt5 "), said)
        with open(os.path.join(self.out, "hud.json"), encoding="utf-8") as f:
            h = json.load(f)
        self.assertEqual(sorted(h["seqs"]), ["camp0", "camp1", "command", "gauge"])   # hud.json does not know the looks
        self.assertEqual(h["counts"]["sheets"], 6)

    def slurp(self, rel):
        with open(os.path.join(self.kh2, rel), "rb") as f:
            return f.read()

    def spoil(self, rel, data):
        with open(os.path.join(self.kh2, rel), "wb") as f:
            f.write(data)

    def test_unreadable_look_costs_only_itself(self):
        good = self.slurp(pieces.LOOKS["zz0"][0])
        png = self.slurp(pieces.LOOKS["zz0"][2])
        empty = hudfix.bar([(0x18, "comw", hudfix.imgd(32, 16)), (0x19, "comw", hudfix.seqd([], [], [], [], []))])
        small = hudfix.bar([(0x18, "comw", hudfix.imgd(512, 256)), (0x19, "comw", hudfix.seqd(**hudfix.COMW))])
        for part, data in ((0, b"junk"), (0, b""), (0, good[:-40]), (0, empty), (0, small), (2, b"junk"), (2, png[:60]), (2, b"")):
            with self.subTest(part=part, size=len(data)):
                self.spoil(pieces.LOOKS["zz0"][0], good)
                self.spoil(pieces.LOOKS["zz0"][2], png)
                self.spoil(pieces.LOOKS["zz0"][part], data)
                r, lines = self.bake()
                self.assertIsNotNone(r)
                self.assertEqual(sorted(self.looks()["seqs"]), ["tt6", "wm0"])
                self.assertEqual(sorted(os.listdir(os.path.join(self.out, "looks"))), ["tt6.png"])
                self.assertEqual(sum(ln.startswith("hud: look zz0 left out: ") for ln in lines), 1, lines)

    def test_bad_first_owner_keeps_the_second(self):
        self.spoil(pieces.LOOKS["tt6"][0], b"junk")
        self.bake()
        self.assertEqual(self.looks()["sheets"]["wm0"]["file"], "looks/wm0.png")

    def test_no_look_files(self):
        for key in hudfix.LOOKS:
            os.remove(os.path.join(self.kh2, pieces.LOOKS[key][0]))
        r, lines = self.bake()
        self.assertIsNotNone(r)
        self.assertEqual(self.looks()["seqs"], {})
        self.assertEqual([ln for ln in lines if "look" in ln], ["hud: looks 0 of 27: none in this KH2 extract"])

    def test_looks_failing_as_a_whole_keep_the_hud(self):
        self.bake()
        with open(os.path.join(self.out, "hud.json"), "rb") as f:
            want = f.read()
        dump, mkdirs = json.dump, os.makedirs

        def full(obj, f, **kw):
            if f.name.endswith("looks.json"):
                f.write("{")
                raise OSError(28, "disk full")
            dump(obj, f, **kw)

        def no_looks_dir(p, *a, **kw):
            if os.path.basename(p) == "looks":
                raise PermissionError(13, "denied")
            mkdirs(p, *a, **kw)
        for what, patch in (("looks.json", mock.patch.object(json, "dump", full)),
                            ("looks folder", mock.patch.object(os, "makedirs", no_looks_dir))):
            with self.subTest(what):
                with patch:
                    r, lines = self.bake()
                self.assertIsNotNone(r)
                self.assertEqual(sorted(os.listdir(self.out)), ["hud.json", "sheets"])
                self.assertEqual(len(os.listdir(os.path.join(self.out, "sheets"))), 6)
                with open(os.path.join(self.out, "hud.json"), "rb") as f:
                    self.assertEqual(f.read(), want)
                self.assertEqual(sum(ln.startswith("hud: looks 0 of 27: ") for ln in lines), 1, lines)

    def test_looks_do_not_touch_the_rest(self):
        self.bake()
        with open(os.path.join(self.out, "hud.json"), "rb") as f:
            want = f.read()
        for key in hudfix.LOOKS:
            os.remove(os.path.join(self.kh2, pieces.LOOKS[key][2]))
        self.bake()
        with open(os.path.join(self.out, "hud.json"), "rb") as f:
            self.assertEqual(f.read(), want)

    def test_main_exit_codes(self):
        buf = io.StringIO()
        with redirect_stdout(buf):
            self.assertEqual(hudbake.main(["--kh2", self.kh2, "--out", self.out, "--recipe", self.recipe]), 0)
            self.assertEqual(hudbake.main(["--kh2", os.path.join(self.tmp.name, "nothing"), "--out", self.out + "2"]), 0)
            self.assertEqual(hudbake.main(["--kh2", self.kh2, "--out", self.out + "3", "--ps2"]), 0)
        self.assertFalse(os.path.exists(self.out + "2"))

    def test_contact_sheet(self):
        self.bake()
        png = os.path.join(self.tmp.name, "contact.png")
        hudbake.contact_sheet(self.out, png)
        with Image.open(png) as im:
            self.assertGreater(im.size[0], 100)
            self.assertGreater(im.size[1], 100)


class DiscTests(unittest.TestCase):
    """a build from the PS2 disc: the same hud.json, pictures from the files themselves (builder/hud/disc.py), English words"""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.kh2 = hudfix.make_disc(os.path.join(self.tmp.name, "kh2"))
        self.out = os.path.join(self.tmp.name, "hud")

    def tearDown(self):
        self.tmp.cleanup()

    def bake(self, **kw):
        buf = io.StringIO()
        with redirect_stdout(buf):
            r = hudbake.bake(self.kh2, self.out, ps2=True, **kw)
        return r, buf.getvalue().splitlines()

    def load(self, name="hud.json"):
        with open(os.path.join(self.out, name), encoding="utf-8") as f:
            return json.load(f)

    def test_bake(self):
        r, lines = self.bake()
        self.assertIsNotNone(r, lines)
        h = self.load()
        sh = h["sheets"]
        self.assertEqual(sorted(sh), ["camp", "command", "face", "font", "gauge", "icon"])
        self.assertEqual([sh["gauge"][k] for k in ("w", "h", "ps2w", "ps2h", "scale")], [64, 32, 64, 32, 1])
        self.assertEqual([sh[k]["scale"] for k in ("font", "icon", "face")], [2, 2, 1])
        for name, s in sh.items():
            self.assertIn("PS2 disc", s["src"])
            with Image.open(os.path.join(self.out, s["file"])) as im:
                self.assertEqual(im.size, (s["w"], s["h"]), name)
        with Image.open(os.path.join(self.out, sh["gauge"]["file"])) as im:
            self.assertEqual(im.getpixel((5, 5)), (200, 100, 50, 255))            # 0x80 = full
        with Image.open(os.path.join(self.out, sh["face"]["file"])) as im:
            self.assertEqual(im.getpixel((0, 0)), (30, 20, 10, 255))
        g = h["seqs"]["gauge"]
        self.assertEqual(g["sprites"][1][:4], [16, 0, 32, 8])                      # (nothing else beside it in this made-up sheet)
        self.assertEqual(g["parts"][1], [8, -4, 24, 4, 1])                       # the layout is the file's own
        self.assertIn("hud: the disc's Abilities page keeps its 4:3 sides (not the page that was measured)", lines)
        self.assertEqual(sorted(h["labels"]), sorted(list(pieces.LABELS) + ["item269_name", "item269_desc", "item564_name",
                                                                              "item564_desc"]))
        self.assertEqual(h["labels"]["cmd_attack"], {"msg": pieces.LABELS["cmd_attack"], "codes": list(hudfix.kh2("Attack")),
                                                     "text": "Attack"})
        self.assertEqual([(a["item"], a["ap"], a["cat_name"]) for a in h["abilities"]], [(269, 2, "action"), (564, 3, "growth")])

    def test_actor_face(self):
        kh2 = hudfix.make_disc(os.path.join(self.tmp.name, "kh2a"), actor=True)
        buf = io.StringIO()
        with redirect_stdout(buf):
            self.assertIsNotNone(hudbake.bake(kh2, self.out, ps2=True))
        h = self.load()
        f = h["sheets"]["face"]
        self.assertEqual([f[k] for k in ("w", "h", "ps2w", "ps2h", "scale")], [32, 16, 32, 16, 1])
        self.assertIn("PS2 disc", f["src"])
        with Image.open(os.path.join(self.out, f["file"])) as im:
            self.assertEqual(im.getpixel((5, 5)), (40, 50, 60, 255))
        self.assertEqual(h["seqs"]["face"]["sprites"][0][:4], [0.5, 0.5, 15.5, 15.5])   # inset as the disc's other sheets
        self.assertEqual([h["sheets"]["face_roxas"][k] for k in ("w", "scale")], [32, 1])
        self.assertIn("face_roxas", h["seqs"])

    def test_looks(self):
        _r, lines = self.bake()
        k = self.load("looks.json")
        self.assertEqual((sorted(k["seqs"]), k["sheets"]["wm0"]["file"], k["sheets"]["zz0"]["scale"]),
                         (["tt6", "wm0", "zz0"], "looks/tt6.png", 1))
        self.assertEqual(k["seqs"]["zz0"]["sprites"][0][:4], [0.5, 0.5, 31.5, 15.5])
        self.assertTrue(any(ln.startswith("hud: looks 3 of 27 (2 pictures)") for ln in lines), lines)

    def test_marks_come_from_a_4_bit_page(self):
        """tt0field 'fiel' on the disc: 256 x 128, 16 colours, KH2's swizzle; a page that cannot be read costs the marks only"""
        from hud import disc
        order = disc._swizzle4(256, 128)
        self.assertEqual(sorted(order), list(range(256 * 128)))                  # every pixel once
        self.assertEqual([order[i] for i in (0, 1, 2, 8)], [0, 8, 16, 2])       # PUBLIC GS: nibbles 0, 8, 32 (= word 4, the third one sent), 2
        px = bytearray(256 * 128 // 2)
        for x, y in ((3, 5), (200, 100)):                                        # two pixels of colour 5
            n = order[y * 256 + x]
            px[n // 2] |= 5 << (n % 2 * 4)
        page = hudfix._disc_imgd(256, 128, 0x14, 7, bytes(px), bytes(20) + bytes((9, 8, 7, 0x80)) + bytes(40))
        p = os.path.join(self.kh2, pieces.MARK[0])
        for data, want in ((page, True), (page[:-900], False)):
            with open(p, "wb") as f:
                f.write(hudfix.bar([(0x18, "fiel", data), (0x19, "fiel", hudfix.seqd(**hudfix.COMW))]))
            r, lines = self.bake()
            self.assertIsNotNone(r, lines)
            self.assertEqual("mark" in self.load()["sheets"], want)
            self.assertEqual(any(ln.startswith("hud: target marks left out: ") for ln in lines), not want)
            if want:
                with Image.open(os.path.join(self.out, "sheets", "mark.png")) as im:
                    self.assertEqual([im.getpixel(q) for q in ((3, 5), (200, 100))], [(9, 8, 7, 255)] * 2)
                    self.assertEqual(sum(a > 0 for a in im.getchannel("A").tobytes()), 2)

    def test_the_gauge_of_saix_from_the_disc(self):
        """org4 S1: the disc's mission calls the two entries 'gg_e' (DATA EH15_MS104.bar, both versions), the same sequences"""
        p = os.path.join(self.kh2, pieces.BERSERK[0])
        os.makedirs(os.path.dirname(p), exist_ok=True)
        page = hudfix._disc_imgd(256, 128, 0x14, 7, bytes(256 * 128 // 2), bytes(64))
        with open(p, "wb") as f:
            f.write(hudfix.bar([(0x18, "gg_e", page), (0x19, "gg_e", hudfix.seqd(**hudfix.COMW))]))
        r, lines = self.bake()
        self.assertIsNotNone(r, lines)
        self.assertNotIn("hud: Saix's gauge left out", " ".join(lines))
        h = self.load()
        self.assertEqual((h["sheets"]["berserk"]["w"], h["sheets"]["berserk"]["scale"], h["seqs"]["berserk"]["sheet"]), (256, 1, "berserk"), lines)

    def test_missing_file_is_one_line_skip(self):
        for rel in (pieces.DISC_FACE, pieces.DISC_FONT, pieces.SHEETS["camp"][0]):
            with self.subTest(rel), tempfile.TemporaryDirectory() as tmp:
                buf = io.StringIO()
                with redirect_stdout(buf):
                    r = hudbake.bake(hudfix.make_disc(tmp + "/kh2", skip=(rel,)), tmp + "/hud", ps2=True)
                self.assertIsNone(r)
                self.assertEqual(buf.getvalue().splitlines(), [f"hud: no hud bake: {rel} missing in {tmp}/kh2 (GMod HUD stays)"])

    def test_picture(self):
        index = bytes(x * 7 % 251 for x in range(32 * 16))
        pal = {i: (i, 255 - i, i // 2, 0x80 if i % 2 else 0x40) for i in range(256)}
        for swizzled in (False, True):
            im = disc.picture(hudfix.disc_page(32, 16, index, pal, swizzled))
            for x, y in ((0, 0), (1, 0), (9, 1), (17, 3), (31, 15)):
                i = index[y * 32 + x]
                self.assertEqual(im.getpixel((x, y)), (i, 255 - i, i // 2, 255 if i % 2 else 128), (swizzled, x, y))
        order = disc._swizzle8(32, 16)
        self.assertEqual(sorted(order), list(range(512)))
        self.assertEqual(order[:5] + [order[8], order[32]], [0, 4, 8, 12, 16, 2, 64])
        good = hudfix.disc_page(32, 16, index, pal)
        for bad in (good[:-1], good[:0x26] + b"\x1b" + good[0x27:], good[:100]):
            with self.assertRaises(ValueError):
                disc.picture(bad)

    def test_invisible_pixels_take_their_neighbours_colour(self):
        index = bytearray(16 * 16)
        index[5 * 16 + 5] = 1
        im = disc.picture(hudfix.disc_page(16, 16, index, {0: (128, 128, 128, 0), 1: (10, 20, 30, 0x80)}))
        self.assertEqual([im.getpixel(p) for p in ((5, 5), (4, 4), (6, 5), (7, 5))],
                         [(10, 20, 30, 255), (10, 20, 30, 0), (10, 20, 30, 0), (128, 128, 128, 0)])

    def test_font_sheet(self):
        bar = hudfix.disc_fontimage({c: hudfix.BOX for c in (disc.CELLS[0x2e], disc.CELLS[0x86], disc.CELLS[0x90])})
        sheet, widths = disc.font_sheet(bar, bytes([15]) * 1568)
        at = lambda code: (widths[code - 32], sheet.getchannel("A").crop(
            ((code - 32) % 28 * 36, (code - 32) // 28 * 48, (code - 32) % 28 * 36 + 36, (code - 32) // 28 * 48 + 48)).getbbox())
        w, box = at(0x2e)                                  # "A": its own 10 x 14 at x 2, rows 2 .. 15 of 18, 4 rows lower, x 2
        self.assertEqual(w, 15)
        self.assertTrue(all(abs(a - b) <= 2 for a, b in zip(box, (4, 12, 24, 40))), box)
        w, box = at(0x9a)                                  # "a": the capital at 10 / 14, on the same line
        self.assertEqual(w, 9)
        self.assertTrue(all(abs(a - b) <= 2 for a, b in zip(box, (2, 22, 16, 42))), box)
        self.assertEqual(at(0x86)[0], 15)                  # from the second plane
        self.assertIsNotNone(at(0x86)[1])
        self.assertIsNone(widths[0x67 - 32])               # nothing on the disc: the game side draws it its other way
        with self.assertRaises(ValueError):
            disc.font_sheet(hudfix.bar([(0x18, "sys", b"\0" * 100)]), bytes(1568))

    def test_icon_sheet(self):
        bar = hudfix.disc_fontimage({c: hudfix.BOX for c in disc.CELLS.values()})
        font, _ = disc.font_sheet(bar, bytes([15]) * 1568)
        im = disc.icon_sheet(bar, font)
        (cw, ch), cols = pieces.ICON["cell"], pieces.ICON["cols"]
        for cell, src in disc.DISC_ICONS.items():
            self.assertEqual(im.getpixel((cell % cols * cw * 2 + 24, cell // cols * ch * 2 + 24)), (src, 2 * src, 3 * src, 255), cell)
        for name, cell in pieces.BUTTONS.items():          # every button the game side can ask for has a picture
            x, y = cell % cols * cw * 2, cell // cols * ch * 2
            self.assertIsNotNone(im.crop((x, y, x + cw * 2, y + ch * 2)).getchannel("A").getbbox(), name)

    def test_words(self):
        self.assertEqual(sorted(disctext.LABELS), sorted(pieces.LABELS))
        with open(os.path.join(HERE, "..", "..", "addon", "kh2sora", "lua", "kh2sora", "core", "glyph.lua"), encoding="utf-8") as f:
            lua = f.read()                                             # the menu draws what the text names
        for token, name in (("square", "Square"), ("stick", "left stick"), ("l1", "L1"), ("r1", "R1")):
            self.assertRegex(lua, r"\[0x%02x\] = \{.*-- %s " % (disctext.TOKENS[token][1], name))
        widths = disc.font_sheet(hudfix.disc_fontimage({c: hudfix.BOX for c in set(disc.CELLS.values()) | set(disc.SMALL.values())}),
                                 bytes([15]) * 1568)[1]
        for text in list(disctext.LABELS.values()) + [t for row in disctext.ABILITIES.values() for t in row]:
            codes, i = disctext.encode(text), 0
            while i < len(codes):
                c = codes[i]
                if c == 0x09:                              # a button: its number follows
                    i += 2
                    continue
                self.assertTrue(c in (1, 2) or widths[c - 32], (text, hex(c)))
                i += 1
            self.assertNotIn("{", disctext.plain(text))

    @staticmethod
    def wide_seq():
        """a made-up sequence with the edges disc.WIDE_X names"""
        seq = {"sprites": [[0, 0, 4, 4] for _ in range(60)], "parts": [], "sgroups": [], "anims": [[0, g, 0, 0, 1, 2] for g in (14, 20, 3)]}
        for g in range(60):
            xs = list(disc.WIDE_X.get(g, {1: 1}))
            seq["sgroups"].append([len(seq["parts"]), len(xs)])
            seq["parts"] += [[x, 0, 100, 9, g] for x in xs]
        return seq

    def test_widen(self):
        s = self.wide_seq()
        self.assertTrue(disc.widen(s))

        def xs(g):
            a, n = s["sgroups"][g][:2]
            return [p[0] for p in s["parts"][a:a + n]]
        self.assertEqual((xs(5)[:2], xs(7), xs(3)), ([-101, 612], [610], [1]))
        self.assertEqual((xs(36), xs(53)), ([0, 0], [0, -2, 0, -2]))             # the PC's own extra parts first
        self.assertEqual([a[4:6] for a in s["anims"]], [[-84, -83], [86, 87], [1, 2]])
        self.assertEqual(s["sprites"][53], [5, 0, 6, 4])
        other = self.wide_seq()
        other["parts"][other["sgroups"][7][0]][0] = 524                          # not the page that was measured: left alone
        want = json.dumps(other)
        self.assertFalse(disc.widen(other))
        self.assertEqual(json.dumps(other), want)

    def test_hd_faces_of_the_own_pc_copy(self):
        """a PS2-disc build with the HD portraits of the player's own PC copy: that picture, the disc's cells untouched; without one, or with one that
        cannot be used, the disc's own"""
        kh2 = hudfix.make_disc(os.path.join(self.tmp.name, "kh2h"), actor=True)
        faces = os.path.join(self.tmp.name, "pcfaces")

        def put(name, data):
            p = os.path.join(faces, pieces.ACTOR_FACE[name][1])
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(data)
        put("face", hudfix.dds32(128, 64, (3, 2, 1, 255) * (128 * 64)))
        put("face_valor", b"no picture")
        put("face_limit", hudfix.dds32(100, 64, (3, 2, 1, 255) * (100 * 64)))      # not a multiple
        buf = io.StringIO()
        with redirect_stdout(buf):
            self.assertIsNotNone(hudbake.bake(kh2, self.out, ps2=True, faces=faces))
        h = self.load()
        f = h["sheets"]["face"]
        self.assertEqual([f[k] for k in ("w", "h", "ps2w", "ps2h", "scale")], [128, 64, 32, 16, 4])
        self.assertIn("own PC copy", f["src"])
        self.assertEqual(h["seqs"]["face"]["sprites"][0][:4], [0, 0, 16, 16])       # as in a PC build: no inset
        with Image.open(os.path.join(self.out, f["file"])) as im:
            self.assertEqual((im.size, im.getpixel((5, 5))), ((128, 64), (1, 2, 3, 255)))
        for name in ("face_roxas", "face_valor", "face_limit"):
            self.assertEqual([h["sheets"][name][k] for k in ("w", "scale")], [32, 1], name)
            self.assertIn("PS2 disc", h["sheets"][name]["src"])
        self.assertIn("hud: face_valor: the HD picture cannot be used", buf.getvalue())
        self.assertIn("PS2 disc", h["sheets"]["gauge"]["src"])

    def test_inset_only_where_the_neighbour_shows(self):
        """with the picture: a side whose pixels go on the same (or are invisible) on the other side is read to its edge, so that a piece
        keeps its size in pixels and the HP gauge's bar and ring meet; a side with something else behind it half a pixel inside"""
        im = Image.new("RGBA", (16, 16), (90, 90, 90, 0))
        for y in range(4, 9):
            for x in range(16):
                im.putpixel((x, y), (0, 200, 0, 255))
        im.putpixel((10, 5), (255, 0, 0, 255))
        s = {"sprites": [[2, 3, 6, 10], [2, 3, 10, 10], [2, 4, 6, 9], [0, 3, 16, 10], [5, 3, 5, 10], [6, 10, 2, 3]]}
        disc.inset(s, im)
        self.assertEqual(s["sprites"], [[2, 3, 6, 10],              # the bar goes on left and right, nothing above and below
                                        [2, 3, 9.5, 10],            # the red pixel is not let in
                                        [2, 4.5, 6, 8.5],           # its own edge row against nothing: a joint would show through
                                        [0, 3, 16, 10],             # the picture's edge
                                        [5, 3, 5, 10], [6, 10, 2, 3]])

    def test_the_green_bar_sits_in_its_black_one(self):
        """the disc's green bar of the HP gauge (part -100 41 0 28) is drawn upside down: the PS2 shows it a line further down than its numbers"""
        seq = {"parts": [[-100, 27, 0, 44, 111], [-100, 41, 0, 28, 110]], "sgroups": [[0, 1], [1, 1]]}
        self.assertTrue(disc.seat_bar(seq, 1))
        self.assertEqual(seq["parts"], [[-100, 27, 0, 44, 111], [-100, 42, 0, 29, 110]])
        self.assertFalse(disc.seat_bar(seq, 1))                     # not as measured (or done): left alone
        self.assertFalse(disc.seat_bar(seq, 7))

    def test_inset(self):
        s = {"sprites": [[4, 8, 12, 9], [12, 3, 4, 3]]}
        disc.inset(s)
        self.assertEqual(s["sprites"], [[4.5, 8.5, 11.5, 8.5], [11.5, 3, 4.5, 3]])


if __name__ == "__main__":
    unittest.main()
