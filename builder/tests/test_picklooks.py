"""builder/hud/picklooks.py: the optional kh2pick run for the command menu looks never stops a build.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_picklooks.py
kh2pick is a stub here; no KH2 file is read.
"""
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from hud import picklooks, pieces  # noqa: E402


class PickLooksTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.work = os.path.join(self.tmp.name, "work")
        self.kit = os.path.join(self.tmp.name, "kit")
        self.img = os.path.join(self.tmp.name, "img")
        self.calls = []

    def tearDown(self):
        self.tmp.cleanup()

    def pick(self, answer):
        """answer(rels) -> exit code, or an exception to raise; every listed file is "written" when it returns 0 / 1"""
        def run(cmd, env, log):
            with open(cmd[2], encoding="utf-8") as f:
                rels = [r[0] for r in json.load(f)["files"]]
            self.calls.append((cmd, rels, env))
            return answer(rels, cmd[3])
        buf = io.StringIO()
        with redirect_stdout(buf):
            r = picklooks.pick(self.kit, self.img, self.work, run=run)
        return r, buf.getvalue().splitlines()

    @staticmethod
    def write(rels, dst):
        with open(picklooks.LIST, encoding="utf-8") as f:
            sizes = {r[0]: r[1] for r in json.load(f)["files"]}
        for rel in rels:
            p = os.path.join(dst, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.truncate(sizes[rel])

    def ok(self, rels, dst):
        self.write(rels, dst)
        return 0

    def test_list_fits_pieces(self):
        with open(picklooks.LIST, encoding="utf-8") as f:
            rows = json.load(f)["files"]
        self.assertEqual(sorted(r[0] for r in rows), sorted(p for v in pieces.LOOKS.values() for p in (v[0], v[2])))
        for rel, size, sha in rows:
            self.assertGreater(size, 0, rel)
            self.assertRegex(sha, r"^[0-9a-f]{64}$", rel)

    def test_good_run_is_done_once(self):
        r, lines = self.pick(self.ok)
        self.assertEqual((r, len(self.calls), len(self.calls[0][1])), ("ok", 1, 54))
        cmd, _, env = self.calls[0]
        self.assertEqual((cmd[1], cmd[3]), (self.img, os.path.join(self.work, "kh2")))
        self.assertEqual(env["DOTNET_ROOT"], os.path.join(self.kit, "dotnet"))
        r, lines = self.pick(self.ok)
        self.assertEqual((r, len(self.calls), lines), ("done", 1, []))

    def test_deleted_extract_runs_again(self):
        self.assertEqual(self.pick(self.ok)[0], "ok")
        p = os.path.join(self.work, "kh2", pieces.LOOKS["wm0"][2])
        os.remove(p)
        self.assertEqual((self.pick(self.ok)[0], len(self.calls)), ("ok", 2))
        with open(p, "ab") as f:
            f.write(b"x")                                             # not the list's size
        self.assertEqual((self.pick(self.ok)[0], len(self.calls)), ("ok", 3))
        self.assertEqual((self.pick(self.ok)[0], len(self.calls)), ("done", 3))

    def faces(self, files, rc=0):
        """pick_faces with a list of made-up files; files = {name: bytes the PC copy has}"""
        rows = [["a/-8.dds", 4, hashlib.sha256(b"good").hexdigest()], ["b/-0.dds", 4, hashlib.sha256(b"fine").hexdigest()]]
        lst = os.path.join(self.tmp.name, "faces.json")
        with open(lst, "w", encoding="utf-8") as f:
            json.dump({"files": rows}, f)

        def run(cmd, env, log):
            self.calls.append(cmd)
            if isinstance(rc, Exception):
                raise rc
            for rel, data in files.items():
                p = os.path.join(cmd[3], rel)
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(data)
            return rc
        buf = io.StringIO()
        with mock.patch.object(picklooks, "FACES", lst), redirect_stdout(buf):
            n = picklooks.pick_faces(self.kit, self.img, self.work, run=run)
        return n, buf.getvalue().splitlines()

    def test_faces_of_the_own_pc_copy(self):
        n, lines = self.faces({"a/-8.dds": b"good", "b/-0.dds": b"fine"})
        self.assertEqual((n, lines), (2, ["portraits: HD, from your own Kingdom Hearts II on this PC"]))
        self.assertEqual(self.calls[0][3], os.path.join(self.work, "pcfaces"))      # apart from the disc's files
        self.assertEqual((self.faces({})[0], len(self.calls)), (2, 1))               # there already

    def test_faces_that_are_not_the_original_ones(self):
        n, lines = self.faces({"a/-8.dds": b"good", "b/-0.dds": b"mods"}, rc=1)
        self.assertEqual(n, 1)
        self.assertFalse(os.path.exists(os.path.join(self.work, "pcfaces", "b", "-0.dds")))
        self.assertEqual(len(lines), 1)
        self.assertIn("1 of 2 in HD", lines[0])
        self.assertIn("the others from the PS2 disc", lines[0])

    def test_faces_never_stop_a_build(self):
        for rc in (1, 134, OSError("gone")):
            n, lines = self.faces({}, rc=rc)
            self.assertEqual((n, len(lines)), (0, 1))
            self.assertIn("portraits: from the PS2 disc", lines[0])

    def test_faces_list_fits_pieces(self):
        with open(picklooks.FACES, encoding="utf-8") as f:
            rows = json.load(f)["files"]
        self.assertEqual([r[0] for r in rows], [v[1] for v in pieces.ACTOR_FACE.values()] + [r[0] for r in rows[8:]])   # (the others: test_costumefaces.py)
        for rel, size, sha in rows:
            self.assertEqual(size, 128 + 1024 * 512 * 4, rel)
            self.assertRegex(sha, r"^[0-9a-f]{64}$", rel)

    @unittest.skipUnless(sys.platform == "win32", "a Windows tool stands in for kh2pick.exe")
    def test_path_outside_the_code_page(self):
        exe = os.path.join(self.kit, "tools", "kh2pick", "kh2pick.exe")
        os.makedirs(os.path.dirname(exe))
        shutil.copyfile(os.path.join(os.environ["SystemRoot"], "System32", "where.exe"), exe)   # exits 2 for options it does not know, whatever folder this is run from
        r = subprocess.run([sys.executable, picklooks.__file__, "--kit", self.kit, "--image", self.img, "--work", self.work + "\u30bd"],
                           capture_output=True, env=dict(os.environ, PYTHONIOENCODING="cp1252:strict"))
        lines = r.stdout.decode("cp1252").splitlines()
        self.assertEqual((r.returncode, r.stderr, len(lines)), (0, b"", 1), lines)
        self.assertTrue(lines[0].startswith("looks: kh2pick broke off (2)") and "work?" in lines[0], lines)

    def test_another_install_runs_again(self):
        self.pick(self.ok)
        self.img += "2"
        self.assertEqual(self.pick(self.ok)[0], "ok")

    def test_differing_files_are_one_line(self):
        def differs(rels, dst):
            self.write(rels[1:], dst)
            return 1
        r, lines = self.pick(differs)
        self.assertEqual((r, len(self.calls), len(lines)), ("partly", 1, 1))
        self.assertTrue(lines[0].startswith("looks: some command menu look files are missing or not the original ones"), lines)
        self.assertEqual(self.pick(self.ok)[0], "ok")                 # tried again: the player may have repaired KH2

    def test_crash_costs_only_the_bad_look(self):
        bad = pieces.LOOKS["hb0"][0]

        def crash(rels, dst):
            if bad in rels:
                return 0xE0434352
            self.write(rels, dst)
            return 0
        r, lines = self.pick(crash)
        self.assertEqual((r, len(self.calls)), ("crash", 1 + 27))
        self.assertEqual(len(lines), 1, lines)
        self.assertIn("hb0", lines[0])
        have = [k for k, v in pieces.LOOKS.items() if os.path.isfile(os.path.join(self.work, "kh2", v[0]))]
        self.assertEqual(len(have), 26)
        self.assertNotIn("hb0", have)
        self.assertEqual(self.pick(crash)[0], "crash")                # tried again by the next build

    def test_no_tool_is_one_line(self):
        def gone(rels, dst):
            raise FileNotFoundError("kh2pick.exe")
        r, lines = self.pick(gone)
        self.assertEqual((r, len(self.calls), len(lines)), ("no tool", 1, 1))


class PickIsoTests(unittest.TestCase):
    def test_list_fits_pieces(self):
        with open(picklooks.ISO_LIST, encoding="utf-8") as f:
            rows = json.load(f)["files"]
        self.assertEqual(sorted(r[0] for r in rows), sorted([v[0] for v in pieces.LOOKS.values()] + [pieces.DISC_FACE, pieces.DISC_FACE_ROXAS]))
        for rel, name, size, sha in rows:
            self.assertTrue(name and size > 0, rel)
            self.assertRegex(sha, r"^[0-9a-f]{64}$", rel)

    def test_pick_iso(self):
        files = {"KH2/a.2dd": b"one", "KH2/b.2dd": b"two"}
        opened = []

        class Disc:
            def __enter__(self):
                return self

            def __exit__(self, *_a):
                opened.append("closed")

        def open_iso(path):
            opened.append(path)
            return Disc(), files.__getitem__
        with tempfile.TemporaryDirectory() as tmp:
            lst = os.path.join(tmp, "list.json")
            with open(lst, "w", encoding="utf-8") as f:
                json.dump({"files": [["x/a", "KH2/a.2dd", 3, hashlib.sha256(b"one").hexdigest()],
                                     ["x/b", "KH2/b.2dd", 3, hashlib.sha256(b"two").hexdigest()]]}, f)

            def pick():
                buf = io.StringIO()
                with mock.patch.object(picklooks, "ISO_LIST", lst), redirect_stdout(buf):
                    return picklooks.pick_iso("disc.iso", tmp, open_iso), buf.getvalue().splitlines()
            files["KH2/b.2dd"] = b"TWO"                                   # another disc's file
            self.assertEqual(pick(), ("partly", ["looks: not on this disc or not the original files: KH2/b.2dd"]))
            self.assertEqual(os.listdir(os.path.join(tmp, "kh2", "x")), ["a"])
            files["KH2/b.2dd"] = b"two"
            self.assertEqual(pick(), ("ok", []))
            with open(os.path.join(tmp, "kh2", "x", "b"), "rb") as f:
                self.assertEqual(f.read(), b"two")
            self.assertEqual((pick(), opened), (("done", []), ["disc.iso", "closed"] * 2))

    def test_unreadable_disc_never_stops_a_build(self):
        with tempfile.TemporaryDirectory() as tmp:
            buf = io.StringIO()
            with redirect_stdout(buf):
                self.assertEqual(picklooks.main(["--iso", os.path.join(tmp, "none.iso"), "--work", tmp]), 0)
            self.assertEqual(len(buf.getvalue().splitlines()), 1)


if __name__ == "__main__":
    unittest.main()
