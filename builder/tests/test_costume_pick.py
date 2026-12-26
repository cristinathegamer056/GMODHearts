"""builder/costume: the one list of Sora's world costumes, their optional files, their build steps. Made-up data; no KH2 file is read.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_costume_pick.py
With GMODSORA_BAKE (and GMODSORA_BAKE_PS2) = a Build-KH2 output that has out/outfits, the real bodies are looked at too.
"""
import hashlib
import io
import json
import os
import re
import sys
import tempfile
import unittest
from contextlib import redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.dont_write_bytecode = True
sys.path[:0] = [os.path.join(REPO, "builder"), os.path.join(REPO, "builder", "sorabuild")]
from costume import pickcostumes, roster  # noqa: E402
from steps import bakes  # noqa: E402


def read(*p):
    with open(os.path.join(REPO, *p), encoding="utf-8") as f:
        return f.read()


def names(text, var):
    return tuple(re.findall(r"'([^']+)'", re.search(r"^\$" + var + r"\s*=\s*@\(([^)]*)\)", text, re.M).group(1)))


class Roster(unittest.TestCase):
    def test_one_list_everywhere(self):
        self.assertEqual(roster.KEYS, ("nm", "xm", "tr", "wi"))
        lua = read("addon", "kh2sora", "lua", "kh2sora", "core", "costume.lua")
        rows = re.findall(r'\{ "(\w+)", "([^"]+)" \}', re.search(r"^Costume\.LIST = (.*)", lua, re.M).group(1))
        self.assertEqual(rows, [("none", "Normal")] + [(k, roster.NAMES[k]) for k in roster.KEYS])
        self.assertEqual(re.findall(r'"(\w+)"', re.search(r"^Costume\.BODIES = (.*)", lua, re.M).group(1)), list(roster.BODIES))
        self.assertEqual(dict(re.findall(r'(\w+) = "(\w+)"', re.search(r"^Costume\.KB = (.*)", lua, re.M).group(1))), roster.KB)
        self.assertEqual(re.findall(r"(\w+) = true", re.search(r"^Costume\.GREY = (.*)", lua, re.M).group(1)), list(roster.GREY))
        ps = read("tools", "Build-KH2.ps1")
        self.assertEqual(names(ps, "Costumes"), roster.KEYS)
        self.assertEqual(names(ps, "CostumeKb"), roster.WORLDS)
        self.assertEqual(names(ps, "CostumeVoice"), tuple(roster.VOICE))
        for var, want in (("CostumeName", {k: roster.label(k) for k in roster.KEYS}), ("CostumeKbName", {w: roster.label("kb_" + w) for w in roster.WORLDS})):
            row = re.search(r"^\$" + var + r"\s*=\s*@\{(.*)\}", ps, re.M).group(1)
            self.assertEqual(dict(re.findall(r"'(\w+)' = '([^']+)'", row.replace("''", "\u2019"))), {k: v.replace("'", "\u2019") for k, v in want.items()}, var)
        self.assertEqual(roster.label("kb_nm"), "the Keyblades of Halloween Town and Christmas Town")
        self.assertEqual(roster.label("kb_tr"), "the Keyblades of Space Paranoids")
        steps = {s.name: s for s in bakes.STEPS}
        for k in roster.KEYS:
            self.assertEqual(steps["costume_" + k].outputs, roster.outputs(k))
        for w in roster.WORLDS:
            self.assertEqual(steps["costume_kb_" + w].outputs, roster.kb_outputs(w))
        for k in roster.VOICE:
            self.assertEqual(steps["costume_voice_" + k].outputs, roster.voice_outputs(k))
        self.assertFalse(hasattr(bakes, "_outfits"), "the old, unused one is gone")

    def test_outputs(self):
        self.assertEqual(roster.outputs("tr"), ["outfits/tr_%s_model.bin" % b for b in ("sora", "valor", "wisdom", "limit", "master", "final", "anti")])
        self.assertEqual((roster.WORLDS, roster.kb_outputs("wi")), (("nm", "tr", "wi"), ["outfits/kb_wi_model.bin"]))

    def test_group(self):
        g = roster.group
        self.assertEqual([g(x) for x in ("kh2_sixth/original/obj/P_EX100_NM.a.us", "a/P_EX100_TR_TRIF.a.us", "a/remastered/obj/P_EX100_WI_KH1F.a.us/-9.dds",
                                         "a/W_EX010_NM.mdlx", "a/W_EX010_R0_WI.mdlx", "voice/us/battle/wi0_sora.win32.scd")],
                         ["nm", "tr", "wi", "kb_nm", "kb_wi", "voice"])
        for x in ("a/P_EX100_TRIF.a.us", "a/P_EX100.mdlx", "a/W_EX010_10.mdlx", "a/W_EX010_BTLF_R.mset"):   # Master Form is no costume
            with self.assertRaises(ValueError):
                g(x)


class Steps(unittest.TestCase):
    def run_step(self, name):
        runs = []

        class Ctx:
            kh2 = "K"

            @staticmethod
            def outp(p):
                return "O/" + p
        old = bakes.run_tool
        bakes.run_tool = lambda ctx, tool, verb, outs, env=None, extra=(): runs.append((tool, verb, outs, env))
        try:
            next(s for s in bakes.STEPS if s.name == name).run(Ctx)
        finally:
            bakes.run_tool = old
        return runs

    def test_a_costume_is_the_normal_step_with_another_body(self):
        runs = self.run_step("costume_xm")
        self.assertEqual([r[2] for r in runs], [["O/" + p] for p in roster.outputs("xm")])
        got = {r[2][0]: r[3] for r in runs}
        self.assertEqual({(r[0], r[1]) for r in runs}, {("sorabake", "model")})
        for body, sfx in (("sora", ""), ("valor", "_BTLF"), ("wisdom", "_MAGF"), ("limit", "_KH1F"), ("master", "_TRIF"), ("final", "_ULTF"), ("anti", "_HTLF")):
            e = got["O/outfits/xm_%s_model.bin" % body]
            self.assertEqual((e["SORABAKE_MODEL"], e["SORABAKE_MSET"], e["SORABAKE_KB_NOMESH"]), ("P_EX100_XM" + sfx, "P_EX100" + sfx, "1"), body)
            self.assertNotIn("SORABAKE_KB_ALT", e, "no Keyblade in it")

    def test_a_worlds_keyblades(self):
        (run,) = self.run_step("costume_kb_tr")
        e = run[3]
        self.assertEqual(e["SORABAKE_KB_MDLX"], "W_EX010_TR")
        normal = [x.split("=") for x in bakes.alts(None)["A1"].split(",")]
        alts = [x.split("=") for x in e["SORABAKE_KB_ALT"].split(",")]
        self.assertEqual(len(alts), 23)
        self.assertEqual(alts, [[i, n + "_TR"] for i, n in normal], "the same numbers: the pictures' names are found by them")
        self.assertNotIn("SORABAKE_MODEL", e)

    def test_own_blades_keep_their_file(self):
        self.assertEqual(roster.kb_env("nm", "2=W_EX010_30,40=ours:x.skkb")["SORABAKE_KB_ALT"], "2=W_EX010_30_NM,40=ours:x.skkb")


class Pick(unittest.TestCase):
    ROWS = [["p/P_EX100_NM.a.us", 3, b"one"], ["p/P_EX100_NM.a.us/-8.dds", 4, b"pict"], ["p/P_EX100_WI.a.us", 5, b"three"], ["p/W_EX010_NM.mdlx", 2, b"kb"]]

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.work = os.path.join(self.tmp.name, "work")
        self.list = os.path.join(self.tmp.name, "list.json")
        self.runs = []
        # (a folder and a file cannot have one name on disk: the pictures' place is another one, as in KH2's "remastered")
        self.rows = [[r[0].replace("p/", "r/", 1) if r[0].endswith("dds") else r[0], r[1], hashlib.sha256(r[2]).hexdigest()] for r in self.ROWS]
        self.data = {r[0]: b[2] for r, b in zip(self.rows, self.ROWS)}
        with open(self.list, "w", encoding="utf-8") as f:
            json.dump({"files": self.rows}, f)

    def pick(self, have, code=None):
        """have = {rel: bytes} of the player's KH2; code(rels) -> exit code (None: as kh2pick: 1 when one is missing or another)"""
        def run(cmd, env, log):
            with open(cmd[2], encoding="utf-8") as f:
                rels = [r[0] for r in json.load(f)["files"]]
            self.runs.append(rels)
            rc = code(rels) if code else None
            if isinstance(rc, Exception):
                raise rc
            if rc not in (None, 0, 1):
                return rc
            for rel in rels:
                if rel in have:
                    p = os.path.join(cmd[3], rel)
                    os.makedirs(os.path.dirname(p), exist_ok=True)
                    with open(p, "wb") as f:
                        f.write(have[rel])
            return rc if rc is not None else 0 if all(have.get(r) == self.data[r] for r in rels) else 1
        out = io.StringIO()
        with redirect_stdout(out):
            r = pickcostumes.pick("kit", "img", self.work, run=run, lst=self.list)
        return r, out.getvalue().splitlines()

    def there(self):
        return sorted(r[0] for r in self.rows if os.path.isfile(os.path.join(self.work, "kh2", r[0])))

    def test_all_there(self):
        self.assertEqual(self.pick(self.data), ("ok", []))
        self.assertEqual(self.there(), sorted(self.data))
        self.assertEqual((self.pick(self.data), len(self.runs)), (("done", []), 1), "asked once")

    def test_deleted_or_cut_files_are_fetched_again(self):
        self.pick(self.data)
        os.remove(os.path.join(self.work, "kh2", "p", "P_EX100_WI.a.us"))
        self.assertEqual((self.pick(self.data)[0], len(self.runs)), ("ok", 2))

    def test_one_missing_or_changed_the_others_come(self):
        have = dict(self.data)
        del have["p/P_EX100_WI.a.us"]
        have["p/W_EX010_NM.mdlx"] = b"KB"
        r, lines = self.pick(have)
        self.assertEqual((r, len(lines)), ("partly", 1))
        self.assertTrue(lines[0].startswith("costumes: "), lines)
        self.assertEqual(self.there(), sorted(set(have) - {"p/W_EX010_NM.mdlx"}), "kh2pick writes a changed one too: it is not used, its costume's step fails")
        self.assertEqual(self.pick(self.data)[0], "ok", "it is asked again until all are there")

    def test_kh2pick_breaks_off_only_that_part_is_lost(self):
        r, lines = self.pick(self.data, code=lambda rels: 134 if "p/P_EX100_WI.a.us" in rels else None)
        self.assertEqual((r, len(lines)), ("crash", 1))
        self.assertIn("Timeless River", lines[0])
        self.assertNotIn("Halloween", lines[0])
        self.assertEqual(self.there(), sorted(set(self.data) - {"p/P_EX100_WI.a.us"}))

    def test_no_tool(self):
        r, lines = self.pick(self.data, code=lambda rels: OSError("gone"))
        self.assertEqual((r, len(lines)), ("no tool", 1))

    def test_the_command_never_stops_a_build(self):
        for a in (["--kit", "none", "--image", "none"], ["--iso", os.path.join(self.tmp.name, "none.iso")]):
            out = io.StringIO()
            with redirect_stdout(out):
                self.assertEqual(pickcostumes.main(a + ["--work", self.work]), 0)
            self.assertLessEqual(len(out.getvalue().splitlines()), 1)

    def test_disc(self):
        files = {"KH2/a": b"one", "KH2/b": b"three"}

        class Disc:
            def __enter__(self):
                return self

            def __exit__(self, *_a):
                pass
        with open(self.list, "w", encoding="utf-8") as f:
            json.dump({"files": [["p/P_EX100_NM.a.us", "KH2/a", 3, hashlib.sha256(b"one").hexdigest()],
                                 ["p/P_EX100_WI.a.us", "KH2/b", 5, hashlib.sha256(b"three").hexdigest()]]}, f)

        def go():
            out = io.StringIO()
            with redirect_stdout(out):
                return pickcostumes.pick_iso("x.iso", self.work, open_iso=lambda p: (Disc(), files.__getitem__), lst=self.list), out.getvalue().splitlines()
        del files["KH2/b"]
        r, lines = go()
        self.assertEqual((r, len(lines), lines[0].startswith("costumes: ")), ("partly", 1, True))
        files["KH2/b"] = b"three"
        self.assertEqual((go(), go()), (("ok", []), ("done", [])))


class Lists(unittest.TestCase):
    """the two real lists: names, sizes, sha256; every file the plan names, none that a main list has"""
    def rows(self, name):
        p = os.path.join(REPO, "builder", "costume", name)
        if not os.path.isfile(p):
            self.skipTest(f"{name} is not made yet (it needs a look into the player's KH2)")
        with open(p, encoding="utf-8") as f:
            return json.load(f)["files"]

    def check(self, rows, main, sha_at, voice):
        for r in rows:
            self.assertRegex(r[sha_at], r"^[0-9a-f]{64}$", r[0])
            self.assertGreater(r[sha_at - 1], 0, r[0])
        rel = [r[0] for r in rows]
        self.assertEqual(len(rel), len(set(rel)))
        with open(os.path.join(REPO, "builder", "sorabuild", "kit", main), encoding="utf-8") as f:
            self.assertFalse(set(rel) & {r[0] for r in json.load(f)["files"]})
        kinds = {}
        for x in rel:
            k = "dds" if x.endswith(".dds") else ("body" if "/P_EX100_" in x else "mdlx") if x.endswith(".mdlx") else "voice" if "/voice/" in x else "face"
            kinds.setdefault(k, []).append(x)
        self.assertEqual(sorted(os.path.basename(x) for x in kinds["face"]), sorted("P_EX100_%s%s.a.us" % (k.upper(), s) for k in roster.KEYS for s in roster.BODIES.values()))
        self.assertEqual(sorted(os.path.basename(x) for x in kinds["mdlx"]),
                         sorted("%s_%s.mdlx" % (n, w.upper()) for w in roster.WORLDS for n in ["W_EX010"] + [a.split("=")[1] for a in bakes.alts(None)["A1"].split(",")]))
        self.assertTrue(all(x.startswith(("kh2_sixth/original/obj/", "kh2_first/original/obj/")) for x in kinds["mdlx"]), "where sorabake looks")
        self.assertEqual([os.path.basename(x) for x in kinds["voice"]], [voice])
        return kinds

    def test_pc(self):
        kinds = self.check(self.rows("kh2_costumes.json"), "kh2_files.json", 2, "wi0_sora.win32.scd")
        self.assertEqual(sorted(os.path.basename(x) for x in kinds["body"]), self.bodies())
        self.assertTrue(all(x.startswith("kh2_sixth/original/obj/") for x in kinds["body"]), "where sorabake looks")
        self.assertEqual(len(kinds["dds"]), 28)
        self.assertEqual({x.split("/remastered/obj/")[1].rsplit("/", 1)[0] for x in kinds["dds"]}, {os.path.basename(x) for x in kinds["face"]})

    def test_ps2(self):
        kinds = self.check(self.rows("ps2_costumes.json"), "kh2_files_ps2.json", 3, "wi0_sora.vsb")
        self.assertNotIn("dds", kinds)
        self.assertNotIn("body", kinds)
        main = json.loads(read("builder", "sorabuild", "kit", "kh2_files_ps2.json"))["files"]
        self.assertEqual(sorted(os.path.basename(r[0]) for r in main if self.costume(r[0])), self.bodies(), "a disc is checked as a whole: they stay in its main list")

    @staticmethod
    def bodies():
        return sorted("P_EX100_%s%s.mdlx" % (k.upper(), s) for k in roster.KEYS for s in roster.BODIES.values())

    @staticmethod
    def costume(rel):
        try:
            return roster.group(rel) != "voice" or "/wi0_" in rel
        except ValueError:
            return False

    def test_no_costume_file_can_stop_a_pc_setup(self):
        """sorabuild stops the whole build at one missing or changed file of the main list (sb.pick_kh2)"""
        self.assertTrue(self.costume("kh2_sixth/original/obj/P_EX100_NM.mdlx") and not self.costume("kh2_sixth/original/obj/P_EX100_TRIF.mdlx"))
        rows = json.loads(read("builder", "sorabuild", "kit", "kh2_files.json"))["files"]
        self.assertEqual([r[0] for r in rows if self.costume(r[0])], [])


class RealBake(unittest.TestCase):
    def test_bodies(self):
        import numpy as np
        from gmod import skrg
        got = []
        for v in ("GMODSORA_BAKE", "GMODSORA_BAKE_PS2"):
            d = os.path.join(os.environ.get(v, ""), "out")
            if not os.environ.get(v) or not os.path.isfile(os.path.join(d, "outfits", "nm_sora_model.bin")):
                continue
            m = {(k, b): skrg.read(os.path.join(d, p)) for k in roster.KEYS for b, p in zip(roster.BODIES, roster.outputs(k))}
            self.assertEqual({x.n_bones for x in m.values()}, {240})
            self.assertTrue(all(not g.attr & skrg.ATTR_WEAPON for x in m.values() for g in x.groups))
            for w in roster.WORLDS:
                kb = skrg.read(os.path.join(d, roster.kb_outputs(w)[0]))
                self.assertEqual({g.alt for g in kb.groups if g.attr & skrg.ATTR_WEAPON}, set(range(1, 25)), w)
            got.append(m)
        if not got:
            self.skipTest("no bake with costumes (GMODSORA_BAKE)")
        for k in got[0] if len(got) == 2 else ():
            a, b = got[0][k], got[1][k]
            self.assertTrue(np.array_equal(a.idx, b.idx) and np.array_equal(a.verts, b.verts) and np.array_equal(a.infl, b.infl), k)


if __name__ == "__main__":
    unittest.main()
