"""boss/pickboss.py: what a PC build fetches of Sephiroth and of the Heartless and Nobodies, by a list of its own: a KH2 mod that changes one of them costs that one,
never the whole Setup (as sb.pick_kh2's list does). Made-up files; no KH2 data.

Run from the repo root: <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_boss_pick.py
"""
import hashlib
import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest import mock

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(REPO, "builder"))
sys.path.insert(0, os.path.join(REPO, "builder", "sorabuild", "sounds", "mine"))
from boss import pickboss, roster  # noqa: E402
import mine_effects  # noqa: E402
import mine_sounds  # noqa: E402

WHO = ("roxas", "axel", "sephiroth", "saix", "xaldin", "xigbar", "larxene", "shadow", "dusk", "soldier", "neoshadow",
       "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer")


def read(*p):
    with open(os.path.join(REPO, *p), encoding="utf-8-sig") as f:
        return f.read()


class Lists(unittest.TestCase):
    own = json.loads(read("builder", "boss", "kh2_bosses.json"))["files"]
    main = json.loads(read("builder", "sorabuild", "kit", "kh2_files.json"))["files"]
    # Sora's halves of the Reversal are in the Dusk's motion file (mine_actors.py REACTIONS): a whole build needs it
    SHARED = {"kh2_first/original/obj/M_EX990.mset", *("kh2_fifth/original/obj/M_EX%s.%s" % (n, e) for n in ("050", "760", "910") for e in ("mset", "a.us")),
              *("kh2_sixth/original/se/se%d.win32.scd" % n for n in (202, 268, 282))}

    def test_none_of_them_can_stop_a_setup(self):
        main = {r[0] for r in self.main}
        self.assertEqual({r for r in main if pickboss.whose(r)}, self.SHARED)
        self.assertFalse(main & {r[0] for r in self.own})

    def test_every_file_is_somebodys(self):
        self.assertEqual({pickboss.whose(r[0]) for r in self.own}, set(WHO))
        self.assertEqual(self.own, sorted(self.own))
        self.assertEqual(len({r[0] for r in self.own}), len(self.own))
        for name, size, sha in self.own:
            self.assertGreater(size, 0, name)
            self.assertRegex(sha, "^[0-9a-f]{64}$")

    def test_each_has_all_of_his(self):
        have = {r[0] for r in self.own} | self.SHARED
        for n in WHO:
            b = roster.BOSSES[n]
            need = {"%s/original/obj/%s.%s" % (b.pkg, o, e) for o in (b.obj, *b.kin.values()) for e in ("mdlx", "a.us")}
            need |= {"%s/original/obj/%s.mset" % (b.pkg, m) for m in (roster.mset(b), *(roster.KIN[o].mset for o in b.kin.values()))} | {"kh2_sixth/original/se/se%d.win32.scd" % mine_sounds.SE_BANK[b.obj]}
            need |= {"%s/original/obj/%s.mset" % (b.pkg, b.set2)} if b.set2 else set()
            need |= {"%s/original/obj/%s.%s" % (roster.HANDS_PKG, h, e) for h in b.hands.values() for e in ("mdlx", "mset", "a.us")}
            need |= {"kh2_fifth/original/" + b.mission} if b.mission else set()
            need |= {"kh2_sixth/original/voice/us/battle/%s.win32.scd" % b.voice} if b.voice != "none" else set()
            self.assertEqual(need - have, set())
            self.assertEqual({pickboss.whose(r) for r in need}, {n})

    def test_no_name_is_taken_for_another(self):
        for r in ("kh2_fifth/original/obj/M_EX010_X.mdlx", "kh2_sixth/original/se/se2010.win32.scd", "kh2_sixth/original/obj/W_EX010.mdlx", "kh2_sixth/original/voice/us/battle/tt0_roxas.win32.scd", "kh2_first/original/00battle.bin"):
            self.assertIsNone(pickboss.whose(r), r)

    def test_setup_finds_whose_sounds_are_there(self):
        """Setup.ps1's last page: his clips are named by his sound file in the line boss= of gen/sounds.lua"""
        from gmod import sounddata
        for n in WHO:
            b = roster.BOSSES[n]
            keys = ["se/se%d.win32.scd#1" % mine_sounds.SE_BANK[b.obj]] + (["voice/us/battle/%s.win32.scd#1" % b.voice] if b.voice != "none" else [])
            with tempfile.TemporaryDirectory() as t:
                p = os.path.join(t, "sounds.lua")
                sec = sounddata.boss_section({"bank": mine_sounds.SE_BANK[b.obj], "voice": b.voice}, dict.fromkeys(keys), lambda k: k)
                sounddata.write_lua({"boss": {n: sec}, "files": {}}, p)
                with open(p, encoding="utf-8") as f:
                    line = [x for x in f if x.startswith("boss=")]
            banks = [m for m in pickboss.MORE[n] if m.endswith(".scd")]
            self.assertEqual([len(line), len(banks)], [1, len(keys)])
            for m in banks:
                self.assertIn("/%s#" % m, line[0])

    def test_the_build_fetches_them_before_the_sounds_are_read(self):
        ps = read("tools", "Build-KH2.ps1")
        call = ps.index("(Join-Path $Repo 'builder\\boss\\pickboss.py'), '--kit', $Kit, '--image', $img, '--work', $Work)")
        self.assertLess(call, ps.index("'--config', $cfgPath) + $Steps)"))
        self.assertIn("if (-not $IsPs2) { $null = Invoke-Logged", ps[ps.rindex("\n", 0, call):call])


class Pick(unittest.TestCase):
    NAMES = ["kh2_fifth/original/obj/M_EX010.mdlx", "kh2_fifth/original/obj/M_EX020.mdlx", "kh2_fifth/remastered/obj/M_EX020.a.us/-0.dds",
             "kh2_sixth/original/obj/N_HB630.mdlx", "kh2_sixth/original/se/se201.win32.scd"]

    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.work, self.lst = os.path.join(t.name, "work"), os.path.join(t.name, "list.json")
        self.data = {n: n.encode() for n in self.NAMES}
        with open(self.lst, "w", encoding="utf-8") as f:
            json.dump({"files": [[n, len(b), hashlib.sha256(b).hexdigest()] for n, b in self.data.items()]}, f)

    def pick(self, have, code=None):
        """have: the player's KH2; code(names) -> an exit code of kh2pick's own, else as it does: 1 = one is missing or another, all others are written"""
        def run(cmd, env, log):
            with open(cmd[2], encoding="utf-8") as f:
                names = [r[0] for r in json.load(f)["files"]]
            rc = code(names) if code else None
            if isinstance(rc, Exception):
                raise rc
            if rc:
                return rc
            for n in names:
                if n in have:
                    p = os.path.join(cmd[3], n)
                    os.makedirs(os.path.dirname(p), exist_ok=True)
                    with open(p, "wb") as f:
                        f.write(have[n])
            return 0 if all(have.get(n) == self.data[n] for n in names) else 1
        out = io.StringIO()
        with redirect_stdout(out):
            r = pickboss.pick("kit", "img", self.work, run=run, lst=self.lst)
        return r, out.getvalue().splitlines()

    def there(self):
        return [n for n in self.NAMES if os.path.isfile(os.path.join(self.work, "kh2", n))]

    def mined(self):
        p = os.path.join(self.work, "sounds_mine_mode.txt")
        os.makedirs(self.work, exist_ok=True)
        with open(p, "w") as f:
            f.write("x")
        return lambda: os.path.isfile(p)

    def test_all_there(self):
        self.assertEqual((self.pick(self.data), self.there()), (("ok", []), self.NAMES))
        self.assertEqual(self.pick(self.data), ("done", []))

    def test_a_modded_one_is_named_and_not_used(self):
        r, said = self.pick(dict(self.data, **{self.NAMES[1]: b"another"}))
        self.assertEqual((r, self.there()), ("partly", [n for n in self.NAMES if n != self.NAMES[1]]))
        self.assertEqual(len(said), 1, said)
        self.assertRegex(said[0], r"^bosses and enemies: the files of Shadow .*modded KH2\?.*, see ")
        self.assertNotRegex(said[0], "Sephiroth|Soldier|Dusk")
        self.assertEqual((self.pick(self.data), self.there()), (("ok", []), self.NAMES), "KH2 repaired: they come")

    def test_kh2pick_breaks_off(self):
        r, said = self.pick(self.data, lambda names: 134 if self.NAMES[3] in names else None)
        self.assertEqual((r, self.there()), ("crash", [n for n in self.NAMES if n != self.NAMES[3]]))
        self.assertEqual(len(said), 1, said)
        self.assertRegex(said[0], "^bosses and enemies: the files of Sephiroth ")

    def test_no_tool(self):
        r, said = self.pick(self.data, lambda names: OSError("gone"))
        self.assertEqual((r, len(said)), ("no tool", 1))

    def test_sounds_are_read_again_when_one_comes_or_goes(self):
        """the sounds' step is done once: a bank that was not there then would stay silent"""
        there = self.mined()
        self.pick(dict(self.data, **{self.NAMES[4]: b"another"}))
        self.assertTrue(there(), "it was not there before either")
        self.pick(self.data)
        self.assertFalse(there(), "it has come")
        there = self.mined()
        self.pick(self.data)
        self.assertTrue(there(), "nothing is new")

    def test_the_command_never_stops_a_build(self):
        out = io.StringIO()
        with redirect_stdout(out):
            self.assertEqual(pickboss.main(["--kit", "none", "--image", "none", "--work", self.work]), 0)
        self.assertEqual(len(out.getvalue().splitlines()), 1, out.getvalue())



class WithoutTheDusk(unittest.TestCase):
    """his effect file stands in the list the sound miner reads (fxrec/files82.txt), but no sound of Sora's hangs on it"""
    def mine(self, *lines):
        with tempfile.TemporaryDirectory() as t, mock.patch.object(mine_effects, "file_list", lambda: list(lines)):
            os.makedirs(os.path.join(t, "kh2_first"))
            return mine_effects.mine(t, cache=object())

    def test_his_effects_may_be_missing(self):
        self.assertEqual(self.mine(("obj/M_EX990.a.us", "m_ex990"))[0], {})

    def test_any_other_may_not(self):
        with self.assertRaisesRegex(SystemExit, "P_EX100"):
            self.mine(("obj/M_EX990.a.us", "m_ex990"), ("obj/P_EX100.a.us", "sora"))


if __name__ == "__main__":
    unittest.main()
