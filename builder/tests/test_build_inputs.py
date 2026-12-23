"""tools/Build-KH2.ps1 checks its inputs before it writes anything (plan Review Focus 5).

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_build_inputs.py
Each case builds into a fresh temp folder; the "KH2" folders here are empty or hold a few made-up bytes (no KH2 data).
Safety (Task 7 fix 1): every call goes through run_args, which refuses a call that does not name its source (-KH2 or
-PS2Iso) and -Out, always passes an explicit temp -Work, a temp -Kit on the PC path (the PS2 cases name the real kit
explicitly: its python runs ident.py, read-only) and points the heavy lock at a temp folder (GMODSORA_LOCKS), so a
regressed guard can never build from the real install or take the real heavy lock. test_no_unguarded_calls checks it.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ps2fix  # noqa: E402

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SCRIPT = os.path.join(REPO, "tools", "Build-KH2.ps1")
KH2_EXE = "KINGDOM HEARTS II FINAL MIX.exe"
KIT = devpaths.KIT   # GMODHearts kit (tools/Update-Kit.ps1); only the PS2 cases use it (its python runs ident.py), always named explicitly


class UnguardedCall(Exception):
    pass


def run_build(kh2, out):
    return run_args(["-KH2", kh2, "-Out", out])


def guarded(args):
    """the full argument list run_args passes (raises UnguardedCall when the call could reach a real path)"""
    flags = [a.lower() for a in args if a.startswith("-")]
    if "-kh2" not in flags and "-ps2iso" not in flags:
        raise UnguardedCall("Build-KH2 test call without -KH2 or -PS2Iso: %r" % (args,))
    if "-out" not in flags:
        raise UnguardedCall("Build-KH2 test call without -Out: %r" % (args,))
    out = args[[a.lower() for a in args].index("-out") + 1]
    args = list(args)
    if "-work" not in flags:
        args += ["-Work", out + ".work"]
    if "-kit" not in flags:
        if "-ps2iso" in flags:
            raise UnguardedCall("PS2 Build-KH2 test call without an explicit -Kit: %r" % (args,))
        args += ["-Kit", os.path.join(os.path.dirname(os.path.dirname(out)), "no_kit")]
    return args


def run_args(args):
    args = guarded(args)
    out = args[[a.lower() for a in args].index("-out") + 1]
    env = dict(os.environ, GMODSORA_LOCKS=os.path.join(os.path.dirname(os.path.dirname(out)), "locks"))
    r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", SCRIPT] + args,
                       capture_output=True, text=True, timeout=300, env=env)
    return r.returncode, r.stdout + r.stderr


def tree(d):
    """every file and folder below d (relative), [] if d does not exist"""
    out = []
    for dp, dn, fn in os.walk(d):
        out += [os.path.relpath(os.path.join(dp, n), d) for n in dn + fn]
    return sorted(out)


class BuildInputs(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="kh2build_test_")
        self.out = os.path.join(self.tmp, "build", "kh2")
        os.makedirs(self.out)
        with open(os.path.join(self.out, "old.txt"), "w") as f:   # an earlier build: must stay untouched
            f.write("old build\n")
        with open(os.path.join(self.out, "build-info.txt"), "w") as f:
            f.write("source: PC Steam 00\n")   # what proves that it is a build of ours
        self.before = tree(os.path.join(self.tmp, "build"))

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def assert_nothing_written(self):
        self.assertEqual(tree(os.path.join(self.tmp, "build")), self.before)   # no Out.tmp, no work folder, Out unchanged
        with open(os.path.join(self.out, "old.txt")) as f:
            self.assertEqual(f.read(), "old build\n")

    def test_kh2_path_missing(self):
        rc, log = run_build(os.path.join(self.tmp, "no_such_kh2"), self.out)
        self.assertNotEqual(rc, 0, log)
        self.assertIn("KH2 not found:", log)
        self.assert_nothing_written()

    def test_folders_that_are_not_ours(self):
        """relkit review I2: kh2, kh2.old, kh2.tmp and the work tree are replaced by a build, so only when ours"""
        for n in ("kh2", "kh2.old", "kh2.tmp", "kh2.work"):
            top = os.path.join(self.tmp, "mods " + n)
            mine = os.path.join(top, n, "my_extract")
            os.makedirs(mine)
            rc, log = run_build(self.empty_kh2(), os.path.join(top, "kh2"))
            self.assertEqual(rc, 2, log)
            self.assertIn(os.path.join(top, n) + " holds files that GMODHearts did not make", log)
            self.assertEqual(tree(top), sorted([n, os.path.join(n, "my_extract")]))

    def test_kh2_path_missing_new_out(self):
        out = os.path.join(self.tmp, "fresh", "kh2")
        rc, log = run_build(os.path.join(self.tmp, "no_such_kh2"), out)
        self.assertNotEqual(rc, 0, log)
        self.assertIn("KH2 not found:", log)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "fresh")), tree(os.path.join(self.tmp, "fresh")))

    def test_folder_without_exe(self):
        kh2 = os.path.join(self.tmp, "kh2_empty")
        os.makedirs(os.path.join(kh2, "Image", "en"))
        rc, log = run_build(kh2, self.out)
        self.assertNotEqual(rc, 0, log)
        self.assertIn("unsupported KH2 exe", log)
        self.assert_nothing_written()

    def test_folder_with_other_exe(self):
        kh2 = os.path.join(self.tmp, "kh2_other")
        os.makedirs(os.path.join(kh2, "Image", "en"))
        with open(os.path.join(kh2, KH2_EXE), "wb") as f:   # made-up bytes: not the Steam / Epic KH2 FM exe
            f.write(b"MZ" + b"\0" * 62 + b"not KH2")
        rc, log = run_build(kh2, self.out)
        self.assertNotEqual(rc, 0, log)
        self.assertIn("unsupported KH2 exe", log)
        self.assert_nothing_written()

    def empty_kh2(self):
        d = os.path.join(self.tmp, "kh2_empty")
        os.makedirs(d, exist_ok=True)
        return d

    # ---------------------------------------------------------------- PS2 source (plan Task 7)
    def write(self, name, data):
        p = os.path.join(self.tmp, name)
        with open(p, "wb") as f:
            f.write(data)
        return p

    def test_both_sources_refused(self):
        iso = self.write("disc.iso", ps2fix.make_iso({"A.TXT": b"x"}))
        rc, log = run_args(["-KH2", os.path.join(self.tmp, "kh2"), "-PS2Iso", iso, "-Kit", KIT, "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("give -KH2 or -PS2Iso, not both", log)
        self.assert_nothing_written()

    def test_ps2_iso_missing(self):
        rc, log = run_args(["-PS2Iso", os.path.join(self.tmp, "no_such.iso"), "-Kit", KIT, "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("PS2 ISO not found:", log)
        self.assert_nothing_written()

    @unittest.skipUnless(os.path.isfile(os.path.join(KIT, "python", "python.exe")), "no kit")
    def test_ps2_iso_garbage(self):
        iso = self.write("garbage.iso", os.urandom(100 * 1024))
        rc, log = run_args(["-PS2Iso", iso, "-Kit", KIT, "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("unsupported PS2 disc:", log)
        self.assert_nothing_written()

    @unittest.skipUnless(os.path.isfile(os.path.join(KIT, "python", "python.exe")), "no kit")
    def test_ps2_wrong_disc(self):
        iso = self.write("other.iso", ps2fix.make_iso({"SYSTEM.CNF": b"BOOT2 = cdrom0:\\SLUS_210.05;1\r\nVER = 1.00\r\n",
                                                       "SLUS_210.05": b"fake elf"}))
        rc, log = run_args(["-PS2Iso", iso, "-Kit", KIT, "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("unsupported PS2 disc:", log)
        self.assertIn("SLUS_210.05", log)
        self.assert_nothing_written()

    def test_facesfrom_without_iso(self):
        rc, log = run_args(["-FacesFrom", "x", "-KH2", self.empty_kh2(), "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("-FacesFrom needs -PS2Iso", log)

    def test_ps2sfx_without_iso(self):
        rc, log = run_args(["-PS2Sfx", "-KH2", self.empty_kh2(), "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("-PS2Sfx needs -PS2Iso", log)
        self.assert_nothing_written()

    def test_nops2sfx_without_iso(self):
        # PS2 plan Task 13 Step 5: PS2 sound effects are the PS2 default; -NoPS2Sfx opts out and needs -PS2Iso
        rc, log = run_args(["-NoPS2Sfx", "-KH2", self.empty_kh2(), "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("-NoPS2Sfx needs -PS2Iso", log)
        self.assert_nothing_written()

    def test_ps2sfx_and_nops2sfx(self):
        rc, log = run_args(["-PS2Iso", self.write("x.iso", b"x"), "-PS2Sfx", "-NoPS2Sfx", "-Kit", KIT, "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("give -PS2Sfx or -NoPS2Sfx, not both", log)
        self.assert_nothing_written()

    def test_verifyiso_without_iso(self):
        rc, log = run_args(["-VerifyIso", "-KH2", self.empty_kh2(), "-Out", self.out])
        self.assertEqual(rc, 2, log)
        self.assertIn("-VerifyIso needs -PS2Iso", log)
        self.assert_nothing_written()

    def test_unknown_switch_refused(self):
        # (Task 7: before [CmdletBinding()] an unknown switch became a stray $args and a full PC build ran)
        rc, log = run_args(["-NoSuchSwitch", "x", "-KH2", self.empty_kh2(), "-Out", self.out])
        self.assertNotEqual(rc, 0, log)
        self.assertIn("cannot be found that matches parameter name 'NoSuchSwitch'", log.replace("\n", " ").replace("  ", " "))
        self.assertNotIn("heavy lock", log)
        self.assert_nothing_written()



class NoUnguardedCalls(unittest.TestCase):
    """(Task 7 fix 1) no test may start Build-KH2 except through run_args, and run_args refuses an unguarded call"""

    def test_run_args_refuses_unguarded(self):
        for args in (["-Out", "x"], ["-PS2Sfx", "-Out", "x"], ["-KH2", "k"], ["-PS2Iso", "i", "-Out", "x"]):
            with self.assertRaises(UnguardedCall):
                guarded(args)

    def test_no_unguarded_calls(self):
        here = os.path.dirname(os.path.abspath(__file__))
        files = [os.path.join(here, f) for f in os.listdir(here) if f.endswith(".py")]
        tt = os.path.join(REPO, "tools", "tests")
        files += [os.path.join(tt, f) for f in os.listdir(tt) if f.endswith(".ps1")]
        for f in files:
            with open(f, encoding="utf-8", errors="replace") as fh:
                src = fh.read()
            if os.path.basename(f) == "test_build_inputs.py":
                # every literal call names its source
                import re
                for m in re.finditer(r"run_args\(\[(.*?)\]\)", src):
                    self.assertTrue('"-KH2"' in m.group(1) or '"-PS2Iso"' in m.group(1), "unguarded call: " + m.group(0))
                continue
            # any other test that runs the script would bypass run_args
            for ln in src.splitlines():
                if "Build-KH2" in ln and any(k in ln for k in ("-File", "subprocess", "powershell", "& ", "Popen")):
                    self.fail("%s starts tools/Build-KH2.ps1 outside test_build_inputs.run_args: %s" % (f, ln.strip()))


if __name__ == "__main__":
    unittest.main()
