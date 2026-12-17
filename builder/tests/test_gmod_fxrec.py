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
                             "P_EX100_HTLF.a.us": anti})
        self.assertEqual({k: v for k, v in fxrec.keep_list().items() if not k.endswith(".mag")}, want)
        k = fxrec.keep_list()
        k["W_EX010.a.us"].append(99)   # a copy: callers cannot change the list
        self.assertEqual(fxrec.keep_list()["W_EX010.a.us"], [0, 1, 2, 3, 10])
        kj = fxrec.keep_json()
        self.assertEqual({p: v for p, v in kj["elements"].items() if "_" not in p or p == "w_ex010"},
                         {"w_ex010": [0, 1, 2, 3, 10], "system": [0, 1, 2, 3, 4, 11, 12, 13], "sora": sora, "valor": valor, "wisdom": wisdom, "final": final,
                          "master": master, "limit": limit, "anti": anti})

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
        self.assertEqual(kj["tails"], want)
        for k in kj["tails"]:
            self.assertIn(0, kj["elements"][k.split(".")[0]])

    def test_keep_list_has_no_duplicates_and_is_sorted(self):
        for k, v in fxrec.keep_list().items():
            self.assertEqual(v, sorted(set(v)), k)

    def test_hd_textures_are_in_the_kit_list(self):
        """phf2write stops with "HD asset missing" when a recorded file's HD page is not extracted: every page of Sora's and the
        forms' effect files (page counts: DATA, the package's remastered table, kh2pick probe) is in kit/kh2_files.json"""
        with open(os.path.join(BUILDER, "sorabuild", "kit", "kh2_files.json"), encoding="utf-8") as f:
            names = {e[0] for e in json.load(f)["files"]}
        pages = {"P_EX100": 9, "P_EX100_BTLF": 5, "P_EX100_MAGF": 3, "P_EX100_ULTF": 11, "P_EX100_TRIF": 6, "P_EX100_KH1F": 10,
                 "P_EX100_HTLF": 4}
        for n, c in pages.items():
            for i in range(c):
                self.assertIn("kh2_sixth/remastered/obj/%s.a.us/-%d.dds" % (n, i), names)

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
        # each keep file's recording prefix is the one files82.txt gives that file (recordall --keep refuses others)
        rows = dict(ln.split()[:2] for ln in open(os.path.join(fxrec.FXREC, "files82.txt"), encoding="utf-8").read().splitlines()
                    if ln.strip() and not ln.startswith("#"))
        for k, (name, pre) in fxrec.FILES.items():
            self.assertEqual(rows[name], pre, k)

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
        # only the two files of the list match the --only filter
        names = [ln.split()[0] for ln in open(os.path.join(fxrec.FXREC, "files82.txt"), encoding="utf-8").read().splitlines()
                 if ln.strip() and not ln.startswith("#")]
        self.assertEqual(sorted(n for n in names if re.search(c[c.index("--only") + 1], n) and not n.startswith("magic/")),
                         ["00effect.bar", "obj/P_EX100.a.us", "obj/P_EX100_BTLF.a.us", "obj/P_EX100_HTLF.a.us", "obj/P_EX100_KH1F.a.us",
                          "obj/P_EX100_MAGF.a.us", "obj/P_EX100_TRIF.a.us", "obj/P_EX100_ULTF.a.us", "obj/W_EX010.a.us"])
        self.assertEqual(len([n for n in names if re.search(c[c.index("--only") + 1], n)]), 27)

    def test_run_writes_bin_and_json(self):
        with tempfile.TemporaryDirectory() as t:
            exe = os.path.join(t, "kh2.exe")
            open(exe, "wb").write(b"x")
            out = os.path.join(t, "fx")
            f = Fake()
            self.assertEqual(fxrec.run(KIT, "X", exe, out, runner=f, sha1=SHA_OK), "ok")
            self.assertTrue(os.path.isfile(os.path.join(out, "kh2_fx.bin")) and os.path.isfile(os.path.join(out, "kh2_fx.json")))
            self.assertEqual(len(f.calls), 1)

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
                seen.append((kh2, files["sora"], files["fire_1"], keep == fxrec.keep_json()))
                for p in (binp, jsonp):
                    with open(p, "wb") as f:
                        f.write(b"new")
            self.assertEqual(fxrec.run_ps2("K", t, log=lines.append, record=record), "ok")
            self.assertEqual((seen, lines), ([("K", "obj/P_EX100.a.us", "magic/FIRE_1.mag", True)], []))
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
