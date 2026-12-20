import contextlib, hashlib, io, os, subprocess, sys, tempfile, unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "builder"))
sys.path.insert(0, HERE)
import ps2fix
from ps2 import iso, ident


class Tmp(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.addCleanup(self.d.cleanup)

    def write(self, data, name="t.iso"):
        p = os.path.join(self.d.name, name)
        with open(p, "wb") as f:
            f.write(data)
        return p


class IsoTests(Tmp):
    def test_list_and_read(self):
        p = self.write(ps2fix.make_iso({"SYSTEM.CNF": b"abc", "DIR/A.BIN": bytes(range(256)) * 20}))
        with iso.Iso(p) as i:
            self.assertEqual(sorted(x.upper() for x in i.listdir("")), ["DIR", "SYSTEM.CNF"])
            self.assertEqual(i.listdir("dir"), ["A.BIN"])
            data = bytes(range(256)) * 20
            self.assertEqual(i.read("dir/a.bin"), data)
            self.assertEqual(len(i.read("dir/a.bin")), 5120)
            f = i.open("DIR/A.BIN")
            f.seek(4096)
            self.assertEqual(f.read(10), data[4096:4106])
            self.assertEqual(i.read("dir/a.bin", 100, 5), data[100:105])
            with self.assertRaises(iso.IsoError):
                i.entry("nope")

    def test_the_discs_files_in_a_folder(self):
        big = bytes(range(256)) * 20
        for n, d in (("System.cnf", b"abc"), ("KH2.IMG", big)):
            self.write(d, n)
        with iso.Iso(os.path.join(self.d.name, "SYSTEM.CNF")) as i:
            self.assertEqual(i.read("SYSTEM.CNF"), b"abc")
            self.assertEqual(i.read("kh2.img", 100, 5), big[100:105])
            with i.open("KH2.IMG") as f:
                f.seek(4096)
                self.assertEqual(f.read(10), big[4096:4106])
            self.assertEqual(sorted(x.upper() for x in i.listdir("")), ["KH2.IMG", "SYSTEM.CNF"])
            for bad in ("nope", "..", "../x"):
                with self.assertRaises(iso.IsoError):
                    i.open(bad)

    def test_dir_spans_sectors(self):
        files = {"F%02d_LONGER_NAME_HERE.DAT" % n: b"x" for n in range(60)}
        p = self.write(ps2fix.make_iso(files))
        with iso.Iso(p) as i:
            self.assertEqual(len(i.listdir("")), 60)

    def _ident(self, files):
        return self.write(ps2fix.make_iso(files))

    def test_ident_ok_shape(self):
        p = self._ident({"SYSTEM.CNF": b"BOOT2 = cdrom0:\\SLPM_666.75;1\r\nVER = 1.01\r\n",
                         "SLPM_666.75": b"fake", "KH2.IDX": b"fake"})
        with self.assertRaises(ident.Unsupported) as c:
            ident.check(p)
        self.assertIn("SLPM_666.75 sha1", str(c.exception))

    def test_ident_success_and_full(self):
        cnf = b"BOOT2 = cdrom0:\\SLPM_666.75;1\r\nVER = 1.01\r\n"
        p = self._ident({"SYSTEM.CNF": cnf, "SLPM_666.75": b"fake elf", "KH2.IDX": b"fake idx"})
        sha = lambda b: hashlib.sha1(b).hexdigest()
        with open(p, "rb") as f:
            iso_sha = sha(f.read())
        pins = {"slpm_sha1": sha(b"fake elf"), "idx_sha1": sha(b"fake idx"), "iso_sha1": iso_sha}
        with mock.patch.dict(ident.PINS, pins):
            want = "PS2 SLPM-66675 VER 1.01 KH2.IDX " + sha(b"fake idx")
            self.assertEqual(ident.check(p), want)
            self.assertEqual(ident.check(p, full=True), want)
            with contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(ident.main([p, "--full"]), 0)
            self.assertEqual(out.getvalue().strip(), want)
        pins["iso_sha1"] = "0" * 40
        with mock.patch.dict(ident.PINS, pins):
            self.assertEqual(ident.check(p), want)
            with self.assertRaises(ident.Unsupported) as c:
                ident.check(p, full=True)
            self.assertIn("ISO sha1", str(c.exception))

    def test_ident_wrong_boot(self):
        p = self._ident({"SYSTEM.CNF": b"BOOT2 = cdrom0:\\SLUS_210.05;1\r\nVER = 1.00\r\n"})
        with self.assertRaises(ident.Unsupported) as c:
            ident.check(p)
        self.assertIn("SLUS_210.05", str(c.exception))

    def test_ident_garbage(self):
        cases = [os.urandom(100 * 1024), os.urandom(10), ps2fix.make_iso({"A.TXT": b"x"})]
        script = os.path.join(ROOT, "builder", "ps2", "ident.py")
        for n, data in enumerate(cases):
            p = self.write(data, "g%d.iso" % n)
            r = subprocess.run([sys.executable, "-I", script, p], capture_output=True, text=True)
            self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
            self.assertTrue(r.stdout.startswith("unsupported PS2 disc:"), r.stdout)
            self.assertNotIn("Traceback", r.stdout + r.stderr)

    def test_missing(self):
        script = os.path.join(ROOT, "builder", "ps2", "ident.py")
        r = subprocess.run([sys.executable, "-I", script, os.path.join(self.d.name, "no.iso")],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)
        self.assertTrue(r.stdout.startswith("PS2 ISO not found:"))


if __name__ == "__main__":
    unittest.main()
