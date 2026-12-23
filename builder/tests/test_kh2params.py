r"""builder/kh2params: our rewrite of tvllerr's KH2 params bake, checked against its output
(contract and what we saw of the original: docs/formats/kh2params-outputs.md).

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_kh2params.py
Synthetic tests use made-up BAR files / headers in a temp folder (no KH2 data). Reference tests run only with
  GMODSORA_PARAMS_REF = a folder of reference builds: <ref>\<build>\*.json (copies of build\<build>\params made by
                        the old bake), and
  GMODSORA_BAKE_WORK  = the folder that holds <build>.work (e.g. build);
each reference file must come out byte-equal except the _meta.tool value.
"""
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(REPO, "builder"))   # the package as top-level "kh2params" (Build-KH2 runs builder.kh2params)
from kh2params import bar, headers, jsonout, tables  # noqa: E402

OLD_TOOL = '"tool": "tools/sora/kh2bake/params_bake.py"'
NEW_TOOL = '"tool": "builder/kh2params"'


def make_bar(items):
    """items: [(name, payload bytes)] -> BAR bytes (entry type 2)."""
    head = b"BAR\x01" + struct.pack("<i", len(items)) + b"\0" * 8
    off = 16 + 16 * len(items)
    table, body = b"", b""
    for name, payload in items:
        table += struct.pack("<HH4sII", 2, 0, name.encode("ascii"), off + len(body), len(payload))
        body += payload
    return head + table + body


def run_cli(*args):
    boot = ("import sys, runpy; sys.path.insert(0, sys.argv.pop(1)); sys.dont_write_bytecode = True; "
            "runpy.run_module('builder.kh2params', run_name='__main__')")
    p = subprocess.run([sys.executable, "-I", "-c", boot, REPO] + list(args), capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


class Synthetic(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp(prefix="kh2params_")

    def tearDown(self):
        shutil.rmtree(self.d, ignore_errors=True)

    def test_bar_reader(self):
        data = make_bar([("abcd", b"\x01\x02"), ("ef", b"xyz"), ("abcd", b"second")])
        self.assertEqual([(n, p) for _t, n, p in bar.entries(data)], [("abcd", b"\x01\x02"), ("ef", b"xyz"),
                                                                       ("abcd", b"second")])
        self.assertEqual(bar.entry(data, "abcd"), b"\x01\x02")
        self.assertIsNone(bar.entry(data, "none"))
        with self.assertRaises(bar.BarError):
            bar.entries(b"NOPE" + b"\0" * 12)
        bad = bytearray(make_bar([("ab", b"12")]))
        struct.pack_into("<I", bad, 16 + 12, 99)  # size past the end
        with self.assertRaises(bar.BarError):
            bar.entries(bytes(bad))

    def test_f32_format(self):
        f32 = jsonout.f32
        self.assertEqual(jsonout.fmt_f32(f32(0.1)), "0.1")
        self.assertEqual(jsonout.fmt_f32(f32(1e-7)), "1e-07")
        self.assertEqual(jsonout.fmt_f32(-0.0), "-0.0")
        self.assertEqual(jsonout.fmt_f32(60.0), "60.0")
        self.assertEqual(jsonout.fmt_f32(f32(0.8660254)), "0.8660254")
        self.assertEqual(jsonout.fmt_f32(f32(0.261799)), "0.261799")
        self.assertEqual(jsonout.fmt_f32(10000.0), "10000.0")
        self.assertEqual(jsonout.fmt_f32(f32(3.4028234e38)), "3.4028235e+38")   # 4 digits would round past the largest
        self.assertEqual(jsonout.fmt_f32(2.0 ** -149), "1e-45")
        self.assertEqual(jsonout.dumps([1, -1, 0]), "[1, -1, 0]\n")
        with self.assertRaises(ValueError):
            jsonout.fmt_f32(float("nan"))

    def test_json_layout(self):
        obj = {"rows": [[1, 2.0, "a"], [3, 4.5, [5, 6]]], "_meta": {"v": 1, "src": "x"}, "cols": ["A", "B"],
               "d": {"2": [[1]], "10": []}, "e": []}
        want = ('{\n "_meta": {\n  "src": "x",\n  "v": 1\n },\n "cols": ["A", "B"],\n "d": {\n  "10": [],\n'
                '  "2": [\n   [1]\n  ]\n },\n "e": [],\n "rows": [\n  [1, 2.0, "a"],\n  [3, 4.5, [5, 6]]\n ]\n}\n')
        self.assertEqual(jsonout.dumps(obj), want)
        self.assertEqual(jsonout.dumps({"s": "q\"\\\u00e9"}), '{\n "s": "q\\"\\\\\\u00e9"\n}\n')

    def _kh2(self, pkg, files):
        for name, data in files.items():
            p = os.path.join(self.d, "kh2", pkg, "original")
            os.makedirs(p, exist_ok=True)
            with open(os.path.join(p, name), "wb") as f:
                f.write(data)

    def test_fmlv_and_package_override(self):
        old = make_bar([("fmlv", struct.pack("<ii", 2, 1) + bytes([0x01, 0, 0, 0]) + struct.pack("<i", 6))])
        new = make_bar([("fmlv", struct.pack("<ii", 2, 2) + bytes([0x12, 3, 0x34, 0x12]) + struct.pack("<i", 70)
                                 + bytes([0x27, 1, 0, 0]) + struct.pack("<i", -1))])
        self._kh2("kh2_first", {"00battle.bin": old})
        self._kh2("kh2_third", {"00battle.bin": new})
        rc, log = run_cli("--kh2", os.path.join(self.d, "kh2"), "--work", self.d, "--out", self.d, "fmlv")
        self.assertEqual(rc, 0, log)
        self.assertIn("[kh2params] tables written to ", log)
        with open(os.path.join(self.d, "params", "fmlv.json"), encoding="utf-8") as f:
            j = json.load(f)
        self.assertEqual(j["cols"], ["Form", "Level", "Growth", "Ability", "Exp"])
        self.assertEqual(j["rows"], [[1, 2, 3, 0x1234, 70], [2, 7, 1, 0, -1]])
        self.assertEqual(j["_meta"], {"src": "00battle.bin fmlv", "tool": "builder/kh2params", "v": 1,
                                      "what": "KH2's fmlv table from the player's own KH2 FM files"})

    def test_bons_and_btlv(self):
        # boss fix wave A1: made-up records in KH2's layouts (16-byte bons, 32-byte btlv with 19 world levels)
        bons = struct.pack("<ii", 2, 2) + struct.pack("<8BHHi", 69, 1, 5, 0, 0, 0, 0, 0, 539, 0, 0) \
            + struct.pack("<8BHHi", 70, 2, 3, 4, 1, 1, 1, 1, 7, 8, 0)
        btlv = struct.pack("<ii", 1, 1) + struct.pack("<ii", 0, 2071) + bytes(range(1, 20)) + b"\0" * 5
        t = tables.read("bons", make_bar([("bons", bons)]))
        self.assertEqual(t["cols"][:3], ["RewardId", "CharacterId", "HpIncrease"])
        self.assertEqual(t["rows"], [[69, 1, 5, 0, 0, 0, 0, 0, 539, 0], [70, 2, 3, 4, 1, 1, 1, 1, 7, 8]])
        t = tables.read("btlv", make_bar([("btlv", btlv)]))
        self.assertEqual(t["cols"], ["Id", "ProgressFlag", "Levels"])
        self.assertEqual(t["rows"], [[0, 2071, list(range(1, 20))]])

    def test_offset_table_moveset(self):
        rec = lambda v: struct.pack("<13f", *([v] * 13))  # noqa: E731
        offs = [0, 20, 20, 72]
        data = struct.pack("<i4i", 4, *offs) + rec(1.5) + rec(2.25)
        t = tables.read_prty(data)
        self.assertEqual(t["moveset"], [[0, -1], [1, 0], [2, 0], [3, 1]])
        self.assertEqual(t["rows"], [[1.5] * 13, [2.25] * 13])

    def test_short_table_exit2(self):
        self._kh2("kh2_first", {"00battle.bin": make_bar([("sumn", struct.pack("<ii", 2, 5) + b"\0" * 64)])})
        rc, log = run_cli("--kh2", os.path.join(self.d, "kh2"), "--work", self.d, "--out", self.d, "sumn")
        self.assertEqual(rc, 2, log)
        self.assertIn("[kh2params] sumn: ", log)
        self.assertFalse(os.path.exists(os.path.join(self.d, "params", "sumn.json")))

    def test_lvup_offset_past_end_exit2(self):
        # a character offset beyond the entry: a clean exit 2 line, not a traceback
        self._kh2("kh2_first", {"00battle.bin": make_bar([("lvup", struct.pack("<iii", 2, 1, 100))])})
        rc, log = run_cli("--kh2", os.path.join(self.d, "kh2"), "--work", self.d, "--out", self.d, "lvup")
        self.assertEqual(rc, 2, log)
        self.assertIn("[kh2params] lvup: ", log)
        self.assertNotIn("Traceback", log)

    def test_unknown_table_exit2(self):
        rc, log = run_cli("--kh2", self.d, "--work", self.d, "--out", self.d, "nosuch")
        self.assertEqual(rc, 2, log)
        self.assertIn("[kh2params] unknown table: nosuch", log)

    def test_body_absent(self):
        rc, log = run_cli("--kh2", self.d, "--work", self.d, "--out", self.d, "body_wisdom")
        self.assertEqual(rc, 2, log)
        self.assertIn("[kh2params] body wisdom: no header at bakes/form_wisdom/params.h; the form_wisdom bake has to "
                      "finish first", log)
        self.assertFalse(os.path.exists(os.path.join(self.d, "params", "body_wisdom.json")))

    def test_header_parse(self):
        base = ("#define KH_WALK 2.0f     // prty WalkSpeed\n#define KH_COMBO_AIR 3\n#define MSLOT_ROLL -1  // x\n"
                "#define RB_AIR (1u << 1)\n#define PTYA_AIR (1u << 0)\n#define PTYA_LOCK 1\n"
                "typedef struct { uint8_t id, type; int8_t sub; float near_, far_; } KhPtya;\n"
                "static const KhPtya kh_ptya[] = {\n    {33, 1, -1, 0.5f, 260.0f},  // A340\n"
                "    {0, 2, 3, 1.0f, -0.707107f},  // A331\n};\n"
                "typedef struct { uint16_t slot, start, end, deg; } KhTurnLock;\n"
                "static const KhTurnLock kh_turn_lock[] = {\n    {236, 0, 16, 15},  // A360\n};\n")
        form = ("#include \"sora_params.h\"\n#define VALOR_RUN 12.0f\n#define VALOR_PTYA_N 1\n"
                "// combo limits at form level 1: base 3 + Combo Plus (162) in plrp Character 0x81 Id 0 Items: 94 162\n"
                "static const KhPtya valor_ptya[VALOR_PTYA_N] = {\n    {0, 1, -1, 35.0f, 85.0f},  // B331\n};\n"
                "static const KhTurnLock valor_turn_lock[] = {\n    {604, 0, 8, 22},  // B300\n};\n")
        for d, text in (("sora_base", base), ("form_valor", form)):
            os.makedirs(os.path.join(self.d, "bakes", d))
            with open(os.path.join(self.d, "bakes", d, "params.h"), "w", encoding="utf-8") as f:
                f.write(text)
        s = headers.read(self.d, "sora")
        self.assertEqual(s["defines"], {"WALK": 2.0, "COMBO_AIR": 3, "MSLOT_ROLL": -1, "PTYA_LOCK": 1})
        self.assertIsInstance(s["defines"]["WALK"], float)
        self.assertEqual(s["ptya"], {"cols": ["id", "type", "sub", "near_", "far_"],
                                     "rows": [[33, 1, -1, 0.5, 260.0], [0, 2, 3, 1.0, -0.707107]]})
        self.assertEqual(s["turn_lock"], {"cols": ["slot", "start", "end", "deg"], "rows": [[236, 0, 16, 15]]})
        self.assertNotIn("combo_src", s)
        self.assertEqual(s["header"], "bakes/sora_base/params.h")
        v = headers.read(self.d, "valor")
        self.assertEqual(v["defines"], {"RUN": 12.0, "PTYA_N": 1})
        self.assertEqual(v["ptya"]["cols"], ["id", "type", "sub", "near_", "far_"])
        self.assertEqual(v["combo_src"], "plrp Character 0x81 Id 0")
        self.assertEqual(v["turn_lock"], {"cols": ["slot", "start", "end", "deg"], "rows": [[604, 0, 8, 22]]})
        self.assertEqual(headers.meta("valor")["src"], "work/bakes/form_valor/params.h")

    GOOD = ("#define KH_WALK 2.0f  // x\n#define RB_AIR (1u << 1)\n"
            "typedef struct { uint8_t id, type; float jump; } KhPtya;\n"
            "static const KhPtya kh_ptya[] = {\n    {33, 1, 0.5f},  // A340\n};\n"
            "typedef struct { uint16_t slot, start, end, deg; } KhTurnLock;\n"
            "static const KhTurnLock kh_turn_lock[] = {\n    {236, 0, 16, 15},  // A360\n};\n")

    def _body(self, text, body="sora"):
        p = os.path.join(self.d, "bakes", headers.bake_dir(body))
        os.makedirs(p, exist_ok=True)
        with open(os.path.join(p, "params.h"), "w", encoding="utf-8") as f:
            f.write(text)
        return run_cli("--kh2", self.d, "--work", self.d, "--out", self.d, "body_" + body)

    def _refused(self, text, want, body="sora"):
        rc, log = self._body(text, body)
        self.assertEqual(rc, 2, log)
        self.assertEqual(len(log.strip().splitlines()), 1, log)   # one clean line, no traceback
        self.assertTrue(log.startswith("[kh2params] body %s: " % body), log)
        self.assertIn(want, log)
        self.assertFalse(os.path.exists(os.path.join(self.d, "params")), "a file was written")

    def test_header_good_sample(self):
        rc, log = self._body(self.GOOD)
        self.assertEqual(rc, 0, log)

    def test_header_comments_and_other_code(self):
        # comments, other arrays and functions around the two tables do not change what is read
        text = self.GOOD.replace("float jump;", "float jump; /* m, s */ // a, b;\n").replace(
            "static const KhPtya", "static inline int f(int x) { return x; }\nstatic const float k[2] = {1, 2};\n"
            "// static const KhPtya old[] = { {1, 2, 3} };\nstatic const KhPtya")
        rc, log = self._body(text)
        self.assertEqual(rc, 0, log)
        self.assertEqual(headers.read(self.d, "sora")["ptya"],
                         {"cols": ["id", "type", "jump"], "rows": [[33, 1, 0.5]]})

    def test_header_cut_short(self):
        self._refused(self.GOOD[:self.GOOD.index("    {236")], "no KhTurnLock table")

    def test_header_text_between_rows(self):
        self._refused(self.GOOD.replace("    {33,", "#if 1\n    {33,"), "KhPtya table")

    def test_header_without_ptya(self):
        self._refused(self.GOOD.replace("static const KhPtya", "static const Other"), "no KhPtya table")

    def test_header_without_turn_lock(self):
        self._refused(self.GOOD.replace("static const KhTurnLock", "static const Other"), "no KhTurnLock table")

    def test_header_empty_table(self):
        self._refused(self.GOOD.replace("    {33, 1, 0.5f},  // A340\n", ""), "KhPtya table has no rows")

    def test_header_without_typedef(self):
        self._refused(self.GOOD.replace("} KhPtya;", "} Gone;"), "no KhPtya field names")

    def test_header_bad_row_value(self):
        self._refused(self.GOOD.replace("0.5f", "NaNf"), "NaNf")
        self._refused(self.GOOD.replace("0.5f", "1e999f"), "1e999f")
        self._refused(self.GOOD.replace("0.5f", ""), "KhPtya row 0")
        self._refused(self.GOOD.replace("{33, 1, 0.5f}", "{33, 1, {0.5f}}"), "KhPtya")

    def test_header_row_width(self):
        self._refused(self.GOOD.replace("{33, 1, 0.5f}", "{33, 1}"), "KhPtya row 0 has 2 values, not 3")

    def test_header_bad_define(self):
        self._refused(self.GOOD.replace("2.0f", "NaNf"), "KH_WALK")
        self._refused(self.GOOD.replace("2.0f", "1e999f"), "KH_WALK")

    def test_form_without_plrp_row(self):
        # sorabake's own fallback when it cannot read plrp: guessed limits, which must not reach a build
        form = self.GOOD.replace("KH_WALK", "WISDOM_WALK") + (
            "// combo limits at form level 1: base 3 / 3 / 1 + Combo Plus (162) in GUESS (plrp not read: x): y\n")
        self._refused(form, "no plrp row", "wisdom")

    def test_table_list_matches_build(self):
        # every table Build-KH2.ps1 asks for is one kh2params knows (body_<name> any form)
        with open(os.path.join(REPO, "tools", "Build-KH2.ps1"), encoding="utf-8") as f:
            text = f.read()
        line = [l for l in text.splitlines() if l.startswith("$Params")][0]
        names = [p.strip(" '") for p in line.split("@(", 1)[1].rstrip(")").split(",")]
        for n in names:
            self.assertTrue(n in tables.TABLES or n.startswith("body_"), n)
        self.assertTrue("builder.kh2params" in text, "Build-KH2 does not run builder.kh2params")
        self.assertFalse("params_bake" in text, "Build-KH2 still names params_bake")


REF = os.environ.get("GMODSORA_PARAMS_REF")
WORK = os.environ.get("GMODSORA_BAKE_WORK")


@unittest.skipUnless(REF and WORK, "set GMODSORA_PARAMS_REF and GMODSORA_BAKE_WORK for the reference test")
class Reference(unittest.TestCase):
    def test_kh2params_equal(self):
        builds = sorted(b for b in os.listdir(REF) if os.path.isdir(os.path.join(REF, b)))
        self.assertTrue(builds, "no reference builds in " + REF)
        for b in builds:
            refdir = os.path.join(REF, b)
            work = os.path.join(WORK, b + ".work")
            names = sorted(f[:-5] for f in os.listdir(refdir) if f.endswith(".json"))
            out = tempfile.mkdtemp(prefix="kh2params_ref_")
            try:
                rc, log = run_cli("--kh2", os.path.join(work, "kh2"), "--work", work, "--out", out, *names)
                self.assertEqual(rc, 0, "%s: %s" % (b, log))
                for n in names:
                    with open(os.path.join(refdir, n + ".json"), "rb") as f:
                        ref = f.read()
                    with open(os.path.join(out, "params", n + ".json"), "rb") as f:
                        got = f.read()
                    self.assertEqual(got.count(NEW_TOOL.encode()), 1, "%s %s" % (b, n))
                    self.assertEqual(got.replace(NEW_TOOL.encode(), OLD_TOOL.encode()), ref, "%s %s differs" % (b, n))
            finally:
                shutil.rmtree(out, ignore_errors=True)


if __name__ == "__main__":
    unittest.main()
