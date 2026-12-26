"""Twilight Town in a Setup that goes wrong: a drive that is full, a file an antivirus holds, a run that broke off. It costs the town alone, says so in plain
words, and nothing half made goes on. Made-up files."""
import contextlib
import errno
import hashlib
import io
import json
import os
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import townfix as fix   # noqa: E402
from gmod import towndata   # noqa: E402
from test_town_picture import AREA, area   # noqa: E402
from town import areas, bake, picktown, safe   # noqa: E402

TWO = AREA._replace(key="t2", name="Other Square", map="p/original/map/t2.map", ard="p/t2.ard")
FULL, HELD = OSError(errno.ENOSPC, "voll"), PermissionError(errno.EACCES, "belegt")


def told(text):
    return [l for l in text.splitlines() if l.startswith(picktown.TELL)]


class Base(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.d = d.name
        p = mock.patch.object(safe.time, "sleep")
        self.slept = p.start()
        self.addCleanup(p.stop)

    def put(self, rel, b):
        p = os.path.join(self.d, *rel.split("/"))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(b)
        return p

    def say(self, fn, *a, **k):
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            r = fn(*a, **k)
        self.said = said.getvalue()
        self.told = told(self.said)
        return r


class Words(unittest.TestCase):
    def test_by_number_not_by_text(self):
        self.assertEqual(safe.why(FULL), "the drive is full")
        self.assertEqual(safe.why(HELD), "another program holds one of its files, often an antivirus")
        for x in (ValueError("bad"), MemoryError(), FileNotFoundError(errno.ENOENT, "x")):
            self.assertEqual(safe.why(x), "")
        for n, want in ((112, "drive is full"), (32, "antivirus"), (225, "antivirus")):   # Windows' own numbers
            x = OSError(0, "x")
            x.winerror = n
            self.assertIn(want, safe.why(x))


class Bake(Base):
    def setUp(self):
        super().setUp()
        for a in (AREA, TWO):
            self.put("kh2/" + a.map, area())
            self.put("kh2/" + a.ard, fix.spawns([(0, 0, 0, 0, 0)]))
        self.out = os.path.join(self.d, "town")

    def go(self):
        return self.say(bake.bake, os.path.join(self.d, "kh2"), self.out, rows=(AREA, TWO))

    def made(self):
        with open(os.path.join(self.out, "made.json"), encoding="utf-8") as f:
            return json.load(f)["made"]

    def broken(self, name, error, key="t1", once=False):
        """that file breaks off half way"""
        real, seen = open, []

        def broken(p, mode="r", **k):
            f = real(p, mode, **k)
            if "w" in mode and "%s/%s" % (key, name) in str(p).replace("\\", "/") and not (once and seen):
                seen.append(1)
                f.write(b"{half")
                f.close()
                raise error
            return f
        return mock.patch.object(bake, "open", broken, create=True)

    def test_the_drive_is_full_at_a_ground(self):
        with self.broken("ground.json", FULL):
            self.assertEqual(self.go(), ["t2"])
        self.assertEqual(self.made(), ["t2"])
        self.assertFalse(os.path.exists(os.path.join(self.out, "t1")))
        self.assertEqual(self.told, ["Twilight Town: the Test Square is not in this build: the drive is full"])

    def test_the_drive_is_full_at_a_picture(self):
        with self.broken("picture.json", FULL):
            self.assertEqual(self.go(), ["t1", "t2"])
        self.assertEqual(os.listdir(os.path.join(self.out, "t1")), ["ground.json"])   # nothing half written
        self.assertEqual(self.told, ["Twilight Town: the Test Square has no pictures in this build (the drive is full): it is shown in plain colours"])
        self.assertEqual(len(os.listdir(os.path.join(self.out, "pics"))), 4)           # the other one's

    def test_a_picture_file_that_broke_off_is_not_used_by_the_next_area(self):
        real, seen = open, []

        def broken(p, mode="r", **k):
            f = real(p, mode, **k)
            if mode == "wb" and "pics" in str(p) and not seen:
                seen.append(1)
                f.write(b"half")
                f.close()
                raise FULL
            return f
        with mock.patch.object(bake, "open", broken, create=True):
            self.assertEqual(self.go(), ["t1", "t2"])
        d = os.path.join(self.out, "pics")
        self.assertEqual(len(os.listdir(d)), 4)
        for n in os.listdir(d):
            with open(os.path.join(d, n), "rb") as f:
                self.assertEqual(hashlib.sha1(f.read()).hexdigest(), n.split(".")[0])

    def test_held_for_a_moment(self):
        with self.broken("ground.json", HELD, once=True):
            self.assertEqual(self.go(), ["t1", "t2"])
        self.assertEqual(self.told, [])
        self.assertTrue(self.slept.called)

    def test_held_for_good(self):
        with self.broken("ground.json", HELD):
            self.assertEqual(self.go(), ["t2"])
        self.assertEqual(self.told, ["Twilight Town: the Test Square is not in this build: another program holds one of its files, often an antivirus"])

    @unittest.skipUnless(os.name == "nt", "only Windows holds a file that is open")
    def test_a_leftover_nobody_can_remove(self):
        """a run that broke off left a file, and it is held: what is made is made, the leftover is not in the list"""
        p = self.put("town/old/ground.json", b"{half")
        q = self.put("town/pics/left.png", b"half")
        with open(p, "rb"), open(q, "rb"):
            self.assertEqual(self.go(), ["t1", "t2"])
            self.assertEqual(self.told, [])
            self.assertEqual(self.made(), ["t1", "t2"])
            out = os.path.join(self.d, "addon")
            self.assertEqual(self.say(towndata.build, self.d, out), ["t1", "t2"])
            self.assertEqual(self.told, [])
            self.assertFalse([n for n in os.listdir(os.path.join(out, "lua", "kh2sora", "gen")) if "old" in n])

    def test_whatever_happens_the_build_goes_on(self):
        for error, words in ((FULL, "the drive is full"), (RuntimeError("x"), "")):
            with mock.patch.object(bake, "bake", side_effect=error):
                self.assertEqual(self.say(bake.main, ["--kh2", "x", "--out", self.out]), 0)
            self.assertEqual(self.told, ["Twilight Town: not in this build" + (words and ": " + words)])
            self.assertFalse(os.path.exists(self.out))


class Disc(Base):
    def setUp(self):
        super().setUp()
        rows = [(rel, a.key.encode() + rel.encode()) for a in areas.AREAS.values() for rel in (a.map, a.ard)]
        self.data = {"disc/" + rel: b for rel, b in rows}
        self.list = self.put("ps2.json", json.dumps({"files": [[rel, "disc/" + rel, len(b), hashlib.sha256(b).hexdigest()] for rel, b in rows]}).encode())
        self.rels = [r[0] for r in rows]
        self.work = os.path.join(self.d, "work")
        self.names = [a.name for a in areas.AREAS.values()]

    def go(self, data=None):
        data = self.data if data is None else data
        return self.say(picktown.pick_iso, "x.iso", self.work, lambda p: (contextlib.nullcontext(), data.__getitem__), lst=self.list)

    def there(self):
        return [os.path.isfile(os.path.join(self.work, "kh2", r)) for r in self.rels]

    def held(self, times):
        real, n = os.replace, []

        def replace(a, b):
            if b.replace("\\", "/").endswith(self.rels[0]) and len(n) < times:
                n.append(1)
                raise HELD
            return real(a, b)
        return mock.patch.object(picktown.os, "replace", replace)

    def test_held_for_a_moment(self):
        with self.held(2):
            self.assertEqual(self.go(), "ok")
        self.assertEqual((self.told, all(self.there())), ([], True))

    def test_held_for_good_costs_only_that_area(self):
        with self.held(99):
            self.assertEqual(self.go(), "partly")
        self.assertEqual(self.there(), [False] + [True] * (len(self.rels) - 1))
        self.assertEqual(self.told, ["Twilight Town: %s: not in this build: another program holds one of its files, often an antivirus" % self.names[0]])
        self.assertFalse([n for _, _, f in os.walk(self.work) for n in f if n.endswith(".tmp")])
        self.assertEqual(self.go(), "ok")                              # the next Setup

    def test_the_drive_is_full(self):
        """nobody is sent to look at his disc"""
        with mock.patch.object(picktown, "open", side_effect=lambda p, *a, **k: self.full(p, *a, **k), create=True):
            self.assertEqual(self.go(), "partly")
        self.assertEqual(self.told, ["Twilight Town: %s: not in this build: the drive is full" % " and ".join(self.names)])

    def full(self, p, *a, **k):
        if str(p).endswith(".tmp"):
            raise FULL
        return open(p, *a, **k)

    def test_a_disc_that_cannot_be_opened(self):
        with mock.patch.object(picktown, "pick_iso", side_effect=HELD):
            self.assertEqual(self.say(picktown.main, ["--work", self.work, "--iso", "x.iso"]), 0)
        self.assertEqual(self.told, ["Twilight Town: its files could not be fetched, so it is not in this build: another program holds one of its files, often an antivirus"])
        self.assertIn("PermissionError", self.said)                    # for setup.log


class Pc(Base):
    def setUp(self):
        super().setUp()
        self.a = next(iter(areas.AREAS.values()))
        self.list = self.put("pc.json", json.dumps({"files": [[r, 4, hashlib.sha256(b"good").hexdigest()] for r in (self.a.map, self.a.ard)]}).encode())
        self.work = os.path.join(self.d, "work")

    def go(self, run):
        return self.say(picktown.pick, "kit", "image", self.work, run=run, lst=self.list)

    def test_what_a_run_that_broke_off_left_is_never_used(self):
        """a file half written, and the game cannot give it any more"""
        p = self.put("work/kh2/" + self.a.map, b"go")

        def run(cmd, env, log):
            self.put("work/kh2/" + self.a.ard, b"good")
            return 1
        self.assertEqual(self.go(run), "partly")
        self.assertFalse(os.path.exists(p))
        self.assertEqual(self.told, ["Twilight Town: %s: a file is missing in your game or cannot be read, so it is not in this build" % self.a.name])

    def test_the_drive_is_full(self):
        """the fetching program's words are in the player's language: the room that is left tells"""
        for free, full in ((7, True), (8, False)):   # two files of 4 bytes
            with mock.patch.object(picktown.shutil, "disk_usage", return_value=mock.Mock(free=free)):
                self.assertEqual(self.go(lambda *a: 1), "partly")
            self.assertEqual(self.told, ["Twilight Town: %s: %s" % (self.a.name, "not in this build: the drive is full" if full else
                                                                    "a file is missing in your game or cannot be read, so it is not in this build")])

    def test_the_drive_is_full_at_the_bigger_pictures(self):
        """all grounds are there: nobody is told that his game is not the original"""
        rows = [[r, 4, hashlib.sha256(b"good").hexdigest()] for a in areas.AREAS.values() for r in (a.map, a.ard, a.hd(0))]
        self.put("pc.json", json.dumps({"files": rows}).encode())
        first, last = rows[0][0], rows[-1][0]
        small = "Twilight Town: some of its bigger pictures are not in this build: the drive is full"
        other = "Twilight Town: some of its files are not the original ones"
        for free, there, want in ((3, b"good", [small]), (3, b"mods", [small, other]), (4, b"good", [other])):
            def run(cmd, env, log):
                for r, _, _ in rows:
                    if r != last:
                        self.put("work/kh2/" + r, there if r == first else b"good")
                return 1
            with mock.patch.object(picktown.shutil, "disk_usage", return_value=mock.Mock(free=free)):
                self.assertEqual(self.go(run), "partly")
            self.assertEqual([w for w in want if any(l.startswith(w) for l in self.told)], want)
            self.assertEqual(len(self.told), len(want), self.told)

    def test_the_antivirus_took_the_program(self):
        self.assertEqual(self.go(mock.Mock(side_effect=HELD)), "no tool")
        self.assertEqual(self.told, ["Twilight Town: the program that fetches its files did not run, often because of an antivirus, so it is not in this build"])


class Addon(Base):
    GROUND = {"v": 1, "body": [["g", 0, 0, 0, 9, 0, 0, 0, 9, 0]], "attack": [], "camera": [], "light": [], "entries": [[0, 1, 1, 0, 90]], "exits": []}

    def setUp(self):
        super().setUp()
        for k in ("t1", "t2"):
            self.put("town/%s/ground.json" % k, json.dumps(dict(self.GROUND, key=k)).encode())
        self.out = os.path.join(self.d, "addon")

    def go(self):
        return self.say(towndata.build, self.d, self.out)

    def gen(self):
        return sorted(os.listdir(os.path.join(self.out, "lua", "kh2sora", "gen")))

    def test_only_what_the_bake_calls_made(self):
        self.put("town/made.json", b'{"v":1,"made":["t2"]}')
        self.assertEqual(self.go(), ["t2"])
        self.assertEqual(self.gen(), ["town_t2.lua"])

    def test_one_that_was_made_and_is_not_there_is_said(self):
        self.put("town/made.json", b'{"v":1,"made":["t1","t2","t9",7,"tt02"]}')
        with mock.patch.object(areas, "AREAS", {k: a for k, a in areas.AREAS.items() if k != "tt02"}):      # (an area that is not open yet is nobody's loss)
            self.assertEqual(self.go(), ["t1", "t2"])
        self.assertEqual(self.told, ["Twilight Town: t9 is not in this build"])
        self.put("town/made.json", b'{"v":1,"made":["t9"]}')
        self.assertEqual(self.go(), [])
        self.assertEqual(self.told, ["Twilight Town: t9 is not in this build"])

    def test_a_broken_list_of_what_is_made_says_nothing(self):
        for b in (b"{half", b"", b"[]", b"{}", b'{"made":3}'):
            self.put("town/made.json", b)
            self.assertEqual(self.go(), ["t1", "t2"], b)

    def test_a_broken_ground_costs_only_its_area(self):
        self.put("town/t1/ground.json", b"{half")
        self.assertEqual(self.go(), ["t2"])
        self.assertEqual(self.told, ["Twilight Town: t1 is not in this build"])
        for b in (b"[]", b"3", b'{"v":1}', b'{"v":1,"body":7}'):              # it can be read and is no table of a ground
            self.put("town/t1/ground.json", b)
            self.assertEqual(self.go(), ["t2"], b)
            self.assertEqual(self.gen(), ["town_t2.lua"])
            self.assertEqual(self.told, ["Twilight Town: t1 is not in this build"])
        self.put("town/t1/ground.json", json.dumps(dict(self.GROUND, key="t1")).encode())
        real = towndata._put

        def put(out, name, t):
            real(out, name, t)
            if "t2" in name:
                raise FULL
        with mock.patch.object(towndata, "_put", put):
            self.assertEqual(self.go(), ["t1"])
        self.assertEqual(self.gen(), ["town_t1.lua"])
        self.assertEqual(self.told[0], "Twilight Town: t2 is not in this build: the drive is full")

    def test_the_drive_is_full_at_a_picture(self):
        self.put("town/t1/picture.json", b"{}")
        with mock.patch.object(towndata, "_picture", side_effect=FULL):
            self.assertEqual(self.go(), ["t1", "t2"])
        self.assertEqual(self.told, ["Twilight Town: t1 has no pictures in this build (the drive is full): it is shown in plain colours"])

    def test_the_drive_is_full_before_the_first_area(self):
        from gmod import compile as gc
        with mock.patch.object(gc.towndata, "build", side_effect=FULL), mock.patch.object(gc, "log", print):
            self.assertEqual(self.say(gc.write_town, mock.Mock(bake=self.d, out=self.out)), [])
        self.assertEqual(self.told, ["Twilight Town: not in this build: the drive is full"])

    @unittest.skipUnless(os.name == "nt", "only Windows holds a file that is open")
    def test_a_held_file_does_not_keep_the_others(self):
        self.go()
        p = os.path.join(self.out, "lua", "kh2sora", "gen")
        with open(os.path.join(p, "town_t1.lua"), "rb"):
            towndata.clear_output(self.out)
        self.assertEqual(self.gen(), ["town_t1.lua"])


if __name__ == "__main__":
    unittest.main()
