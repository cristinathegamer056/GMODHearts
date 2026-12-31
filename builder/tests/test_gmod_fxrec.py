"""Setup records KH2's Keyblade effect elements with fxrec (fx plan Task 1). Run from the repo root:
<kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_fxrec.py
No KH2 data: made-up paths, the recorder is replaced by a fake runner."""
import contextlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(BUILDER, "sorabuild", "steps"))
import fxrec  # noqa: E402
sys.path.insert(0, BUILDER)
sys.path.insert(0, os.path.join(BUILDER, "sorabuild", "fxrec"))
import recordall  # noqa: E402
from boss import roxas  # noqa: E402
from gmod import forms, kbreach  # noqa: E402

KB_FILES = [kbreach.mdlx_of(st).replace(".mdlx", ".a.us") for st, _i, _n in forms.KEYBLADES]


KIT = os.path.join(tempfile.gettempdir(), "gmodsora_fxrec_test_kit")   # made by setUpModule: a kit with an (empty) fxrec_boot.exe
SHA_OK = lambda p: fxrec.EXE_SHA1[1]  # noqa: E731


def setUpModule():
    d = os.path.join(KIT, "tools", "fxrec_boot")
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "fxrec_boot.exe"), "wb") as f:
        f.write(b"x")


def tearDownModule():
    shutil.rmtree(KIT, ignore_errors=True)


class Fake:
    def __init__(self, rc=0):
        self.calls = []
        self.rc = rc

    def __call__(self, cmd):
        self.calls.append(cmd)
        out = os.path.join(cmd[cmd.index("--out") + 1], "out")
        os.makedirs(out, exist_ok=True)
        for n in ("kh2_fx.bin", "kh2_fx.json"):
            open(os.path.join(out, n), "wb").write(b"x")
        return type("R", (), {"returncode": self.rc})()


class FxRecTests(unittest.TestCase):
    # Heartless and Nobodies (test_mobs.py): every element of their files (DATA PAX)
    MOBS = {"M_EX020.a.us": [2, 3, 4], "M_EX990.a.us": list(range(18)), "M_EX010.a.us": list(range(11)), "M_EX420.a.us": list(range(2, 14)),
            "M_EX050.a.us": list(range(17)), "M_EX520.a.us": list(range(12)), "M_EX780.a.us": list(range(13)), "M_EX660.a.us": list(range(8)),
            "M_EX760.a.us": list(range(19)), "M_EX880.a.us": list(range(9)), "M_EX910.a.us": list(range(18)), "M_EX930.a.us": list(range(18))}
    # Saix, Xaldin, Xigbar, Larxene (test_boss_org4.py): every element of theirs too
    ORG4 = {"B_EX160_LV99.a.us": list(range(26)), "B_EX220_LV99.a.us": [1, *range(5, 13)], "B_EX130_LV99.a.us": list(range(143)),
            "B_EX140_LV99.a.us": [0, *range(17, 26), *range(34, 64), *range(66, 75), *range(79, 89), *range(90, 108)], "B_EX400.a.us": list(range(56))}
    ORG4_PRE = ["bex160", "bex220", "bex130", "bex140", "bex400"]
    EIGHT = ["mex050", "mex520", "mex780", "mex660", "mex760", "mex880", "mex910", "mex930"]

    def test_keep_list(self):
        base = {"W_EX010.a.us": [0, 1, 2, 3, 10], "00effect.bar:system": [0, 1, 2, 3, 4, 11, 12, 13]}
        sora = list(range(0, 28)) + list(range(30, 57)) + [110, 111]   # the whole PAX table (57, DATA; formfx3)
        master = list(range(0, 13)) + list(range(20, 33)) + [100, 101, 102]
        limit = list(range(0, 13)) + list(range(20, 59)) + [100, 101, 102]
        anti = list(range(0, 28)) + [100, 101, 102]
        valor = list(range(0, 27)) + [100, 101, 102]
        wisdom = list(range(0, 13)) + list(range(20, 44)) + [100, 101, 102, 110, 111, 112]
        final = list(range(0, 13)) + list(range(20, 65)) + [100, 101, 102]
        want = dict(base, **{"P_EX100.a.us": sora, "P_EX100_BTLF.a.us": valor, "P_EX100_MAGF.a.us": wisdom,
                             "P_EX100_ULTF.a.us": final, "P_EX100_TRIF.a.us": master, "P_EX100_KH1F.a.us": limit,
                             "P_EX100_HTLF.a.us": anti, "B_EX390.a.us": self.ROXAS, "W_EX010_ROXAS_LIGHT.a.us": self.KB_LIGHT,
                             "W_EX010_ROXAS_DARK.a.us": self.KB_DARK, "B_EX110_LV99.a.us": self.AXEL, "N_HB630.a.us": list(range(64)), **self.MOBS, **self.ORG4}, **{f: [0, 1, 2, 3, 10] for f in KB_FILES})
        self.assertEqual({k: v for k, v in fxrec.keep_list().items() if not k.endswith(".mag")}, want)
        k = fxrec.keep_list()
        k["W_EX010.a.us"].append(99)   # a copy: callers cannot change the list
        self.assertEqual(fxrec.keep_list()["W_EX010.a.us"], [0, 1, 2, 3, 10])
        kj = fxrec.keep_json()
        self.assertEqual({p: v for p, v in kj["elements"].items() if "_" not in p or p == "w_ex010"},
                         {"w_ex010": [0, 1, 2, 3, 10], "system": [0, 1, 2, 3, 4, 11, 12, 13], "sora": sora, "valor": valor, "wisdom": wisdom, "final": final,
                          "master": master, "limit": limit, "anti": anti, "bex390": self.ROXAS, "rxkbl": self.KB_LIGHT,
                          "rxkbd": self.KB_DARK, "bex110": self.AXEL, "nhb630": list(range(64)), "mex020": [2, 3, 4], "mex990": list(range(18)), "mex010": list(range(11)), "mex420": list(range(2, 14)),
                          **{"mex" + f[4:7]: v for f, v in self.MOBS.items() if "mex" + f[4:7] in self.EIGHT},
                          **dict(zip(self.ORG4_PRE, self.ORG4.values()))})

    # plan 5 Task 3: Roxas the boss and his two Keyblades. The ids his motions and script name (DATA roxas.json fx.ids), the
    # death burst 0, the script's L1761 ranges and his capture motions' effects
    ROXAS_GEN = [1, 3, 4, 14, 15, 16, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 39, 43, 53, 54, 55, 56, 57,
                 58, 59, 60, 61, 62, 63, 67, 68, 70, 71, 77, 78, 79, 80, 81, 82, 84]
    ROXAS_HIT = [18, 40, 41, 42, 64, 65, 83]   # what a hit of his shows: DATA PAX key words (EXE)
    ROXAS = sorted(set(ROXAS_GEN) | set(ROXAS_HIT) | {0} | set(range(1, 14)) | {17, 19, 20, 37, 38} | set(range(44, 53)) | {66, 69, 72, 73, 74, 75, 76})
    KB_LIGHT = [3, 4, 5, 6, 7] + list(range(10, 18))
    KB_DARK = [3, 4, 5, 6, 7] + list(range(10, 15))
    ROXAS_LOOPS = list(range(0, 18)) + [19, 20, 21, 37, 38, 39] + list(range(44, 53)) + [62, 63, 77, 78]   # DATA the PAX's DPD flags bit 0

    def test_keep_roxas(self):
        el = fxrec.keep_json()["elements"]["bex390"]
        self.assertLessEqual(set(self.ROXAS_GEN) | {0, 71, 66, 72}, set(el))
        self.assertEqual(fxrec.FILES["B_EX390.a.us"], ("kh2_fifth/original/obj/B_EX390.a.us", "bex390"))
        self.assertEqual(fxrec.FILES["W_EX010_ROXAS_LIGHT.a.us"], ("kh2_sixth/original/obj/W_EX010_ROXAS_LIGHT.a.us", "rxkbl"))
        self.assertEqual(fxrec.FILES["W_EX010_ROXAS_DARK.a.us"], ("kh2_sixth/original/obj/W_EX010_ROXAS_DARK.a.us", "rxkbd"))
        self.assertEqual(fxrec.FILES["P_EX100.a.us"], ("obj/P_EX100.a.us", "sora"), "the old rows keep their paths")
        for n in ("B_EX390", "W_EX010_ROXAS_LIGHT", "W_EX010_ROXAS_DARK"):
            self.assertRegex("obj/%s.a.us" % n, fxrec.ONLY)
        self.assertNotRegex("obj/B_EX390_2.a.us", fxrec.ONLY)

    def test_keep_roxas_tails(self):
        tails = {k: v for k, v in fxrec.keep_json()["tails"].items() if k.startswith(("bex390.", "rxkb"))}
        self.assertEqual(tails, dict({"bex390.%d" % i: [60] for i in self.ROXAS_LOOPS}, **{"bex390.21": [400]},
                                     **{"rxkb%s.%d" % (h, i): [at] for h in "ld" for i, at in ((5, 40), (11, 20), (12, 20), (13, 40), (14, 40))}),
                         "21 is let go at GFR 678 of its life: from 400 on its end looks the same, before 278 it plays its first round out")
        self.assertEqual(roxas.FX_TAIL_AT, {21: 400}, "the same frame as the played tails")

    # Data Axel plan Task 14: his whole PAX table (68 elements, DATA B_EX110_LV99.a.us) but the two for Roxas' body
    AXEL = [i for i in range(68) if i not in (55, 56)]
    AXEL_LOOPS = [0, 11, 12, 14, 39, 40, 41, 42, 43, 44, 48, 49, 50, 54]   # DATA the PAX's DPD flags bit 0

    def test_keep_axel(self):
        kj = fxrec.keep_json()
        self.assertEqual(kj["elements"].get("bex110"), self.AXEL)
        self.assertEqual({k: v for k, v in kj["tails"].items() if k.startswith("bex110.")}, {"bex110.%d" % i: [60] for i in self.AXEL_LOOPS})
        self.assertEqual(fxrec.FILES["B_EX110_LV99.a.us"], ("kh2_fifth/original/obj/B_EX110_LV99.a.us", "bex110"))
        self.assertRegex("obj/B_EX110_LV99.a.us", fxrec.ONLY)
        self.assertNotRegex("obj/B_EX110.a.us", fxrec.ONLY, "the Story fight's file")

    def test_loop_end_of_his_keyblades(self):
        """the recorder asks a file's own script whether it ends a loop; his Keyblades have none, his does it for them"""
        self.assertEqual(recordall.script_of("obj/W_EX010_ROXAS_LIGHT.a.us"), "obj/B_EX390.a.us")
        self.assertEqual(recordall.script_of("obj/W_EX010_ROXAS_DARK.a.us"), "obj/B_EX390.a.us")
        self.assertEqual(recordall.script_of("obj/P_EX100.a.us"), "obj/P_EX100.a.us")
        self.assertNotIn("recordall.py", recordall.CODE, "no other file is recorded again for it")

    def test_keep_every_keyblade(self):
        """kbhit: each Keyblade's own appearing, hit, finisher, wall and trail; the prefix names the set (gmod/fxdata.py KB)"""
        self.assertEqual(len(KB_FILES), 24)
        el = fxrec.keep_json()["elements"]
        for (st, _i, _n), f in zip(forms.KEYBLADES, KB_FILES):
            pre = "w_ex010" if st == "00" else "w_ex010_" + st
            self.assertEqual((fxrec.FILES[f], el[pre]), (("obj/" + f, pre), [0, 1, 2, 3, 10]))
            self.assertRegex("obj/" + f, fxrec.ONLY)
        for f in ("W_EX010_U0", "W_EX010_Y0", "W_EX010_BTLF_R"):      # no Keyblade of the mod
            self.assertNotRegex("obj/%s.a.us" % f, fxrec.ONLY)

    def test_a_keyblade_that_cannot_be_recorded_costs_only_itself(self):
        """its file is left out of the recording with a warning (the addon shows the Kingdom Key's then); any other file's failure stops it"""
        optional = fxrec.keep_json()["optional"]
        self.assertEqual(optional, ["w_ex010_" + st for st, _i, _n in forms.KEYBLADES if st != "00"] + ["bex390", "rxkbl", "rxkbd", "bex110", "nhb630", "mex020", "mex990", "mex010", "mex420"] + self.EIGHT + self.ORG4_PRE)   # and the bosses'
        rows = [("obj/a", "sora", "ok", 1), ("obj/n", "w_ex010_n0", "RUN FAILED (see x)", 1), ("obj/b", "w_ex010_10", "skipped (done)", 0)]
        self.assertEqual(recordall.sort_out(rows, optional), (0, {"w_ex010_n0"}))
        self.assertEqual(recordall.sort_out(rows, []), (1, set()))

    def test_tails_reach(self):
        """the recorder takes tails below --tails only: as before (120) for the files whose tails are"""
        self.assertEqual([recordall.tails_arg(t) for t in (["0:16", "0:40"], ["0:60", "21:400"])], ["120", "401"])

    def test_extract_names(self):
        """the readers of an extract look below <any package>/original: every file's name there, by its prefix"""
        f = fxrec.extract_files()
        self.assertEqual((f["bex390"], f["rxkbd"], f["sora"], f["system"]),
                         ("obj/B_EX390.a.us", "obj/W_EX010_ROXAS_DARK.a.us", "obj/P_EX100.a.us", "00effect.bar"))
        self.assertEqual(len(f), len(fxrec.FILES))

    def test_record_list(self):
        """the recorder's list = files82.txt as it is (texture numbers follow its order; the sound miner reads it too) + the boss
        files behind it"""
        with open(os.path.join(fxrec.FXREC, "files82.txt"), encoding="utf-8") as f:
            old = f.read()
        new = fxrec.record_list()
        self.assertTrue(new.startswith(old))
        self.assertEqual(new[len(old):].split("\n"), ["obj/B_EX390.a.us bex390", "obj/W_EX010_ROXAS_LIGHT.a.us rxkbl",
                                                      "obj/W_EX010_ROXAS_DARK.a.us rxkbd", "obj/B_EX110_LV99.a.us bex110", "obj/N_HB630.a.us nhb630",
                                                      "obj/M_EX020.a.us mex020", "obj/M_EX990.a.us mex990", "obj/M_EX010.a.us mex010", "obj/M_EX420.a.us mex420",
                                                      *("obj/M_EX%s.a.us %s" % (m[3:], m) for m in self.EIGHT),
                                                      *("obj/%s %s" % x for x in zip(self.ORG4, self.ORG4_PRE)), ""],
                         "behind Roxas' and Axel's, whose pictures keep their numbers")

    # magic task 3: the 18 spell effect files, every element of each file's PAX table (DATA PAX), cast-glow tails
    MAG_IDS = {"FIRE": list(range(0, 13)), "BLIZZARD": list(range(0, 8)), "THUNDER": list(range(0, 5)), "CURE": list(range(0, 5)),
               "MAGNET": list(range(0, 7)), "REFLECT": list(range(0, 17))}
    MAG_TAILS = {"fire": [22, 28], "blizzard": [16, 36, 40], "thunder": [18, 30, 34], "cure": [18, 30], "magnet": [30, 34]}

    def test_keep_magic(self):
        k = fxrec.keep_list()
        mags = sorted(n for n in k if n.endswith(".mag"))
        self.assertEqual(len(mags), 18)
        for sp, ids in self.MAG_IDS.items():
            for lv in (1, 2, 3):
                key = "%s_%d.mag" % (sp, lv)
                self.assertEqual(k[key], ids, key)
                self.assertEqual(fxrec.FILES[key], ("magic/" + key, "%s_%d" % (sp.lower(), lv)))
        names = [ln.split()[0] for ln in open(os.path.join(fxrec.FXREC, "files82.txt"), encoding="utf-8").read().splitlines()
                 if ln.strip() and not ln.startswith("#")]
        self.assertEqual(sorted(n for n in names if n.startswith("magic/") and re.search(fxrec.ONLY, n)),
                         sorted("magic/" + m for m in mags))
        # every magic id carries a source tag in fxrec.py (DATA PAX / DATA BDX / GUESS)
        src = open(os.path.join(BUILDER, "sorabuild", "steps", "fxrec.py"), encoding="utf-8").read()
        for sp in self.MAG_IDS:
            m = re.search(r"^MAG_%s\b.*$" % sp, src, re.M)
            self.assertIsNotNone(m, sp)
            self.assertRegex(m.group(0), r"DATA (PAX|BDX)", sp)

    def test_keep_magic_tails(self):
        kj = fxrec.keep_json()
        want = {"%s_%d.0" % (sp, lv): ats for sp, ats in self.MAG_TAILS.items() for lv in (1, 2, 3)}
        self.assertEqual({k: v for k, v in kj["tails"].items() if not k.startswith(("bex390.", "rxkb", "bex110.", "nhb630.", "mex", "bex160.", "bex220.", "bex130.", "bex140.", "bex400."))}, want)
        for k in [k for k in kj["tails"] if not k.startswith("rxkb")]:   # (Roxas' own: test_keep_roxas_tails)
            self.assertIn(int(k.split(".")[1]) if k.startswith("bex220.") else 0, kj["elements"][k.split(".")[0]], k)   # (DATA the claymore's file has no element 0)
        self.assertEqual({k: v for k, v in kj["tails"].items() if k.startswith("bex220.")}, {"bex220.9": [60], "bex220.11": [60]})

    def test_keep_list_has_no_duplicates_and_is_sorted(self):
        for k, v in fxrec.keep_list().items():
            self.assertEqual(v, sorted(set(v)), k)

    def test_hd_textures_are_in_the_kit_list(self):
        """phf2write stops with "HD asset missing" when a recorded file's HD page is not extracted: every page of Sora's and the
        forms' effect files (page counts: DATA, the package's remastered table, kh2pick probe) is in kit/kh2_files.json"""
        with open(os.path.join(BUILDER, "sorabuild", "kit", "kh2_files.json"), encoding="utf-8") as f:
            names = {e[0] for e in json.load(f)["files"]}
        with open(os.path.join(BUILDER, "boss", "kh2_bosses.json"), encoding="utf-8") as f:
            bosses = {e[0] for e in json.load(f)["files"]}
        pages = {"P_EX100": 9, "P_EX100_BTLF": 5, "P_EX100_MAGF": 3, "P_EX100_ULTF": 11, "P_EX100_TRIF": 6, "P_EX100_KH1F": 10,
                 "P_EX100_HTLF": 4}
        for n, c in pages.items():
            for i in range(c):
                self.assertIn("kh2_sixth/remastered/obj/%s.a.us/-%d.dds" % (n, i), names)
        # kbhit: every page of every Keyblade's own file (DATA the packages' remastered tables, 2026-12-22)
        kb = {"10": 2, "20": 2, "30": 2, "40": 2, "50": 2, "60": 4, "70": 2, "80": 4, "90": 6, "A0": 4, "B0": 3, "C0": 3, "D0": 4, "E0": 2, "F0": 3,
              "G0": 5, "H0": 3, "J0": 3, "K0": 4, "M0": 5, "N0": 5, "P0": 7, "R0": 4}
        self.assertEqual({"W_EX010_%s.a.us" % k for k in kb} | {"W_EX010.a.us"}, set(KB_FILES))
        for k, c in kb.items():
            d = "kh2_sixth/remastered/obj/W_EX010_%s.a.us/" % k
            self.assertEqual({n for n in names if n.startswith(d) and n.endswith(".dds")}, {"%s-%d.dds" % (d, i) for i in range(c)})
        # plan 5 Task 3: Roxas and his Keyblades, exactly the pages the packages have (DATA kh2pick probe: -46 / -6 / -8 are not there)
        for d, c in (("kh2_fifth/remastered/obj/B_EX390.a.us", 46), ("kh2_sixth/remastered/obj/W_EX010_ROXAS_LIGHT.a.us", 6),
                     ("kh2_sixth/remastered/obj/W_EX010_ROXAS_DARK.a.us", 8), ("kh2_fifth/remastered/obj/B_EX110_LV99.a.us", 21),
                     ("kh2_fifth/remastered/obj/B_EX160_LV99.a.us", 17), ("kh2_fifth/remastered/obj/B_EX220_LV99.a.us", 9), ("kh2_fifth/remastered/obj/B_EX130_LV99.a.us", 17),
                     ("kh2_fifth/remastered/obj/B_EX140_LV99.a.us", 21), ("kh2_fifth/remastered/obj/B_EX400.a.us", 20)):
            self.assertEqual({n for n in bosses if n.startswith(d + "/")}, {"%s/-%d.dds" % (d, i) for i in range(c)})

    def test_kit_list_header_matches_its_files(self):
        with open(os.path.join(BUILDER, "sorabuild", "kit", "kh2_files.json"), encoding="utf-8") as f:
            j = json.load(f)
        names = [e[0] for e in j["files"]]
        self.assertEqual(len(names), len(set(names)))
        n = {}
        for x in names:
            n[x.split("/")[0]] = n.get(x.split("/")[0], 0) + 1
        self.assertEqual(j["packages"], n)
        self.assertEqual(j["bytes"], sum(e[1] for e in j["files"]))

    def test_keep_prefixes_match_files82(self):
        # each keep file's recording prefix is the one the recorder's list gives that file (recordall --keep refuses others)
        rows = dict(ln.split()[:2] for ln in fxrec.record_list().splitlines() if ln.strip() and not ln.startswith("#"))
        for pre, name in fxrec.extract_files().items():
            self.assertEqual(rows[name], pre)

    def test_skip_without_pc_exe(self):
        with tempfile.TemporaryDirectory() as t:
            out = os.path.join(t, "fx")
            f = Fake()
            self.assertEqual(fxrec.run("K", "X", "", out, runner=f, log=lambda s: None), "skipped: no KH2 PC exe")
            self.assertEqual(fxrec.run("K", "X", os.path.join(t, "none.exe"), out, runner=f, log=lambda s: None),
                             "skipped: no KH2 PC exe")
            self.assertEqual(f.calls, [])
            self.assertFalse(os.path.exists(out))

    def test_skip_logs_once(self):
        lines = []
        fxrec.run("K", "X", "", "O", log=lines.append)
        self.assertEqual(lines, ["kh2sora build: fx skipped (needs the KH2 PC exe)"])

    def test_cmdline(self):
        kit = devpaths.KIT
        c = fxrec.cmdline("py", kit, "KH2", "EXE", "OUT", "keep.json")
        self.assertEqual(c[c.index("--build") + 1], os.path.join(kit, "tools", "fxrec_boot", "fxrec_boot.exe"))
        self.assertTrue(c[c.index("--build") + 1].endswith(r"tools\fxrec_boot\fxrec_boot.exe") or os.sep == "/")
        self.assertEqual(c[c.index("--keep") + 1], "keep.json")
        self.assertEqual(c[c.index("--list") + 1], os.path.join("OUT", "files.txt"))
        # only the kept files of the list match the --only filter
        names = [ln.split()[0] for ln in fxrec.record_list().splitlines() if ln.strip() and not ln.startswith("#")]
        self.assertEqual(sorted(n for n in names if re.search(c[c.index("--only") + 1], n) and not n.startswith("magic/")),
                         sorted(["obj/" + f for f in KB_FILES] + ["00effect.bar", "obj/B_EX110_LV99.a.us", "obj/B_EX390.a.us", *["obj/" + f for f in (*self.MOBS, *self.ORG4)], *("obj/M_EX%s.a.us" % n for n in ("050", "760", "910", "990")), "obj/N_HB630.a.us", "obj/P_EX100.a.us", "obj/P_EX100_BTLF.a.us", "obj/P_EX100_HTLF.a.us", "obj/P_EX100_KH1F.a.us",
                          "obj/P_EX100_MAGF.a.us", "obj/P_EX100_TRIF.a.us", "obj/P_EX100_ULTF.a.us",
                          "obj/W_EX010_ROXAS_DARK.a.us", "obj/W_EX010_ROXAS_LIGHT.a.us"]))
        self.assertEqual(len([n for n in names if re.search(c[c.index("--only") + 1], n)]), 32 + 23 + 5 + 8 + 3 + 5)   # (M_EX990, 050, 760 and 910 are in files82.txt too, under names nobody keeps)

    def test_a_linux_kit_starts_it_with_wine(self):
        with tempfile.TemporaryDirectory() as t:
            self.assertNotIn("--wine", fxrec.cmdline("py", t, "KH2", "EXE", "OUT", "keep.json"))   # a Windows kit: as it was
            os.makedirs(os.path.join(t, "wine"))
            w = os.path.join(t, "wine", "wine.sh")
            open(w, "w").close()
            c = fxrec.cmdline("py", t, "KH2", "EXE", "OUT", "keep.json")
            self.assertEqual(c[c.index("--wine") + 1], w)
            k = os.path.join(t, "my folder")   # fxrec/runfile.sh splits the word at spaces: found on the PATH then (tools/deck/player/build.py)
            shutil.copytree(os.path.join(t, "wine"), os.path.join(k, "wine"))
            c = fxrec.cmdline("py", k, "KH2", "EXE", "OUT", "keep.json")
            self.assertEqual(c[c.index("--wine") + 1], "wine.sh")

    def test_run_writes_bin_and_json(self):
        with tempfile.TemporaryDirectory() as t:
            exe = os.path.join(t, "kh2.exe")
            open(exe, "wb").write(b"x")
            out = os.path.join(t, "fx")
            f = Fake()
            self.assertEqual(fxrec.run(KIT, "X", exe, out, runner=f, sha1=SHA_OK), "ok")
            self.assertTrue(os.path.isfile(os.path.join(out, "kh2_fx.bin")) and os.path.isfile(os.path.join(out, "kh2_fx.json")))
            self.assertEqual(len(f.calls), 1)
            with open(f.calls[0][f.calls[0].index("--list") + 1], encoding="utf-8") as lst:
                self.assertEqual(lst.read(), fxrec.record_list())

    def test_unsupported_exe_is_a_skip(self):
        with tempfile.TemporaryDirectory() as t:
            exe = os.path.join(t, "kh2.exe")
            with open(exe, "wb") as f:
                f.write(b"x")
            out, lines, f = os.path.join(t, "fx"), [], Fake()
            self.assertEqual(fxrec.run(KIT, "X", exe, out, runner=f, log=lines.append, sha1=lambda p: "00" * 20),
                             "skipped: unsupported KH2 exe")
            self.assertEqual(len(lines), 1)
            self.assertTrue(lines[0].startswith("kh2sora build: fx skipped"))
            self.assertEqual(f.calls, [])
            self.assertFalse(os.path.exists(out))

    def test_missing_fxrec_boot_is_a_skip(self):
        with tempfile.TemporaryDirectory() as t:
            exe = os.path.join(t, "kh2.exe")
            with open(exe, "wb") as f:
                f.write(b"x")
            out, lines, f = os.path.join(t, "fx"), [], Fake()
            self.assertEqual(fxrec.run(os.path.join(t, "nokit"), "X", exe, out, runner=f, log=lines.append, sha1=SHA_OK),
                             "skipped: no fxrec_boot.exe in the kit")
            self.assertEqual(len(lines), 1)
            self.assertTrue(lines[0].startswith("kh2sora build: fx skipped"))
            self.assertEqual(f.calls, [])
            self.assertFalse(os.path.exists(out))

    def failed(self, runner, old=True):
        """run() over an earlier recording with a recorder that fails -> (result, log lines, {file: bytes} of <out>/kh2_fx.*)"""
        with tempfile.TemporaryDirectory() as t:
            exe = os.path.join(t, "kh2.exe")
            with open(exe, "wb") as f:
                f.write(b"x")
            out, lines = os.path.join(t, "fx"), []
            os.makedirs(out)
            for n in ("kh2_fx.bin", "kh2_fx.json") if old else ():
                with open(os.path.join(out, n), "wb") as f:
                    f.write(b"old " + n.encode())
            r = fxrec.run(KIT, "X", exe, out, runner=runner, log=lines.append, sha1=SHA_OK)
            left = {}
            for n in os.listdir(out):
                if n.startswith("kh2_fx"):
                    with open(os.path.join(out, n), "rb") as f:
                        left[n] = f.read()
            return r, lines, left

    OLD = {"kh2_fx.bin": b"old kh2_fx.bin", "kh2_fx.json": b"old kh2_fx.json"}

    def test_failed_recording_keeps_the_old_one(self):
        r, lines, left = self.failed(Fake(3))
        self.assertEqual(r, "failed")
        self.assertEqual(len(lines), 1)
        self.assertTrue(lines[0].startswith("WARNING kh2sora build: fx recording failed: exit 3"))
        self.assertIn("The earlier recording is kept", lines[0])
        self.assertEqual(left, self.OLD)

    def test_ps2(self):
        """a PS2-disc build: our own player gets the same keep list, its two files are swapped in as a recording is"""
        with tempfile.TemporaryDirectory() as t:
            lines, seen = [], []

            def record(kh2, binp, jsonp, files, keep, log):
                seen.append((kh2, files["sora"], files["fire_1"], files["bex390"], keep == fxrec.keep_json()))
                for p in (binp, jsonp):
                    with open(p, "wb") as f:
                        f.write(b"new")
            self.assertEqual(fxrec.run_ps2("K", t, log=lines.append, record=record), "ok")
            self.assertEqual((seen, lines), ([("K", "obj/P_EX100.a.us", "magic/FIRE_1.mag", "obj/B_EX390.a.us", True)], []))
            self.assertEqual(sorted(os.listdir(t)), ["kh2_fx.bin", "kh2_fx.json"])

            def broken(kh2, binp, jsonp, files, keep, log):
                raise ValueError("x NOT IN KH2 EXTRACT")
            self.assertEqual(fxrec.run_ps2("K", t, log=lines.append, record=broken), "failed")
            self.assertEqual(len(lines), 1)
            self.assertIn("The earlier recording is kept", lines[0])
            with open(os.path.join(t, "kh2_fx.bin"), "rb") as f:
                self.assertEqual(f.read(), b"new")

    def test_failed_first_recording(self):
        r, lines, left = self.failed(Fake(3), old=False)
        self.assertEqual((r, len(lines), left), ("failed", 1, {}))
        self.assertIn("effects are left out", lines[0])

    def test_recorder_without_output_keeps_the_old_one(self):
        """exit 0 but a file is missing: nothing half-new is swapped in"""
        def half(cmd):
            out = os.path.join(cmd[cmd.index("--out") + 1], "out")
            os.makedirs(out)
            with open(os.path.join(out, "kh2_fx.bin"), "wb") as f:
                f.write(b"new")
            return fxrec.Ran(0)
        r, lines, left = self.failed(half)
        self.assertEqual((r, len(lines), left), ("failed", 1, self.OLD))

    def test_missing_page_is_named(self):
        """phf2write.py stops on a page the KH2 extract lacks: the line names it and says to run Build-KH2 (real child process)"""
        msg = "phf2write: HD asset missing: obj/P_EX100.a.us/-8.dds"
        code = "import sys; print('FILE a ok'); print(%r, file=sys.stderr); print('recordall: phf2write.py failed'); sys.exit(1)" % msg
        shown = io.StringIO()
        with contextlib.redirect_stdout(shown):
            r, lines, left = self.failed(lambda cmd: fxrec.run_tail([sys.executable, "-I", "-u", "-c", code]))
        self.assertEqual((r, len(lines), left), ("failed", 1, self.OLD))
        self.assertIn("HD asset missing: obj/P_EX100.a.us/-8.dds", lines[0])
        self.assertIn("run Build-KH2", lines[0])
        self.assertIn("FILE a ok", shown.getvalue())   # the recorder's progress is still shown

    def test_an_optional_file_gets_no_blame(self):
        """Sora's own file failed; a boss's that is lacking too was only left out: the line must not name his"""
        def stopped(*last):
            return fxrec.failed_because(fxrec.Ran(1, ["FILE obj/B_EX390.a.us   bex390   NOT IN KH2 EXTRACT (0 s)", "phf2write: HD asset missing: obj/W_EX010_ROXAS_DARK.a.us/-2.dds",
                                                      "recordall: WARNING obj/B_EX390.a.us (bex390) could not be recorded: left out",
                                                      "recordall: WARNING obj/W_EX010_ROXAS_DARK.a.us (rxkbd) could not be recorded: left out", *last]))
        self.assertEqual(stopped("recordall: 1 file(s) failed, kh2_fx.bin not written"), "recordall: 1 file(s) failed, kh2_fx.bin not written (exit 1)")
        got = stopped("phf2write: HD asset missing: obj/P_EX100.a.us/-8.dds", "recordall: phf2write.py failed")
        self.assertIn("obj/P_EX100.a.us/-8.dds", got)
        self.assertNotIn("ROXAS", got)
        self.assertNotIn("B_EX390", got)
        with open(os.path.join(fxrec.FXREC, "recordall.py"), encoding="utf-8") as f:
            says = re.search(r'left = "(.*)"', f.read()).group(1)
        self.assertRegex(says % ("obj/X.a.us", "x"), fxrec.LEFT_OUT, "recordall.py's own words")

    def test_new_recording_replaces_the_old_one(self):
        r, lines, left = self.failed(Fake())
        self.assertEqual((r, lines, left), ("ok", [], {"kh2_fx.bin": b"x", "kh2_fx.json": b"x"}))

    def test_output_a_redirected_stdout_cannot_show(self):
        """a bake in D:\\Jos\u00e9 (or a letter outside the code page): the recorder's line is shown, no UnicodeEncodeError"""
        step = os.path.join(BUILDER, "sorabuild", "steps")
        child = "import sys; sys.stdout.buffer.write('-> bake/Jos\\u00e9/a '.encode('cp1252') + bytes([0x81]) + b' end\\n')"
        code = ("import sys, locale; sys.path.insert(0, %r); import fxrec; locale.getencoding = lambda: 'cp1252'; "
                "r = fxrec.run_tail([sys.executable, '-I', '-c', %r]); fxrec.say('bake/\\u0141'); sys.exit(r.returncode)" % (step, child))
        r = subprocess.run([sys.executable, "-c", code], capture_output=True, env=dict(os.environ, PYTHONIOENCODING="cp1252:strict"))
        self.assertEqual(r.returncode, 0, r.stderr.decode("ascii", "replace"))
        self.assertEqual(r.stdout.decode("cp1252").split("\r\n" if os.linesep == "\r\n" else "\n")[:2], ["-> bake/Jos\u00e9/a ? end", "bake/?"])

    def test_entry_scripts_survive_such_a_path(self):
        """every script a player's build starts sets the same rule for its own prints"""
        for p in ("sorabuild/fxrec/recordall.py", "sorabuild/fxrec/phf2write.py", "sorabuild/sorabuild.py", "hud/hudbake.py",
                  "hud/picklooks.py", "gmod/huddata.py",
                  "gmod/compile.py", "gmod/kh2mot.py", "kh2params/__main__.py", "ps2/ident.py", "ps2/worksrc.py", "ps2/unpack.py",
                  "kitmark.py"):
            with open(os.path.join(BUILDER, *p.split("/")), encoding="utf-8") as f:
                self.assertIn('sys.stdout.reconfigure(errors="replace")', f.read().split('if __name__ == "__main__":')[1], p)

    def locked(self, bad):
        """a good recording whose swap fails where bad(src, dst) says (a locked file)"""
        real = os.replace

        def rep(a, b):
            if bad(os.path.basename(a), os.path.basename(b)):
                raise PermissionError("locked " + os.path.basename(b))
            real(a, b)
        with mock.patch.object(fxrec.os, "replace", rep):
            return self.failed(Fake())

    def test_locked_file_keeps_the_old_pair(self):
        for bad in (lambda a, b: a == "kh2_fx.json.new", lambda a, b: a == "kh2_fx.json", lambda a, b: a == "kh2_fx.bin"):
            r, lines, left = self.locked(bad)
            self.assertEqual((r, len(lines), left), ("failed", 1, self.OLD))
            self.assertIn("The earlier recording is kept", lines[0])

    def test_failed_roll_back_says_so(self):
        r, lines, left = self.locked(lambda a, b: a in ("kh2_fx.json.new", "kh2_fx.json.old"))
        self.assertEqual((r, len(lines)), ("failed", 1))
        self.assertIn("could not be put back", lines[0])
        self.assertNotIn("is kept", lines[0])
        self.assertEqual(left["kh2_fx.json.old"], self.OLD["kh2_fx.json"])

    def test_cli_exit_0_when_failed(self):
        with tempfile.TemporaryDirectory() as t:
            self.assertEqual(fxrec.main(["--kit", os.path.join(t, "nokit"), "--kh2", "X", "--out", os.path.join(t, "fx")]), 0)


if __name__ == "__main__":
    unittest.main()
