"""KH2's sharper pictures of the PC version (builder/hd): the one list of who gets them, the files Setup fetches for them. Made-up files, no KH2 data; the list
holds names, sizes and sha256."""
import contextlib
import hashlib
import io
import json
import os
import re
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [os.path.join(REPO, "builder"), HERE]
from boss import roster as bosses   # noqa: E402
from costume import roster as wardrobe   # noqa: E402
from deck import roster as decks   # noqa: E402
from gmod import forms   # noqa: E402
from hd import pickhd, roster   # noqa: E402


def read(*p):
    with open(os.path.join(REPO, *p), encoding="utf-8") as f:
        return f.read()


class Who(unittest.TestCase):
    def test_the_users_choice(self):
        """user, 2026-12-26: "the best ones"; not Halloween Town, Timeless River and the world Keyblades"""
        want = set(wardrobe.BODIES) | {"roxas"} | {f"{k}_{b}" for k in ("xm", "tr") for b in wardrobe.BODIES} | {"boss_" + n for n in bosses.names() + bosses.MOBS} \
            | {f"boss_{n}_{h}" for n in bosses.names() for h in (*bosses.BOSSES[n].hands, *bosses.BOSSES[n].kin)} | {"deck_" + d for d in decks.DECKS} | {"kb_" + s for s, _, _ in forms.KEYBLADES}
        self.assertEqual(set(roster.WHO), want)

    def test_the_objects_are_those_the_build_takes(self):
        self.assertEqual(roster.WHO["valor"].obj, "P_EX100_BTLF")
        self.assertEqual(roster.WHO["xm_final"].obj, "P_EX100_XM_ULTF")
        self.assertEqual(roster.WHO["kb_00"].obj, "W_EX010")
        self.assertEqual(roster.WHO["kb_n0"].obj, "W_EX010_N0")
        for n in bosses.names() + bosses.MOBS:
            self.assertEqual((roster.WHO["boss_" + n].pkg, roster.WHO["boss_" + n].obj), (bosses.BOSSES[n].pkg, bosses.BOSSES[n].obj))
        for d in decks.DECKS:
            self.assertEqual(roster.WHO["deck_" + d].obj, os.path.basename(decks.mdlx(d))[:-5])
        self.assertEqual({roster.WHO["kb_" + s].obj for s in ("10", "20")}, {"W_EX010_10", "W_EX010_20"})

    def test_space_paranoids_files_have_half_the_see_through(self):
        self.assertEqual({w for w, r in roster.WHO.items() for p in r.pics.values() if p.half}, {w for w in roster.WHO if w.startswith("tr_")} | {"deck_tr"})

    def test_a_face_is_on_a_picture_that_is_swapped(self):
        for who, row in roster.WHO.items():
            if row.face:
                self.assertIn(row.face.tex, row.pics, who)
        self.assertEqual({w for w, r in roster.WHO.items() if r.face}, {w for w in roster.WHO if re.match(r"(xm_|tr_)?(sora|valor|wisdom|limit|master|final)$", w)} | {"roxas", "boss_axel", "boss_sephiroth", "boss_saix", "boss_xaldin", "boss_xigbar", "boss_larxene"})


class List(unittest.TestCase):
    rows = json.loads(read("builder", "hd", "kh2_hd.json"))["files"]

    def test_all_that_the_roster_wants_and_no_more(self):
        self.assertEqual({r[0] for r in self.rows}, {p for who in roster.WHO for p in roster.files(who)})
        self.assertEqual(len({r[0] for r in self.rows}), len(self.rows))
        for name, size, sha in self.rows:
            self.assertRegex(name, r"^kh2_\w+/remastered/obj/\w+\.mdlx/-\d+\.dds$")
            self.assertGreater(size, 128)
            self.assertRegex(sha, "^[0-9a-f]{64}$")

    def test_a_file_that_a_whole_build_needs_is_the_same_there(self):
        main = {r[0]: r for p in (("sorabuild", "kit", "kh2_files.json"), ("boss", "kh2_bosses.json")) for r in json.loads(read("builder", *p))["files"]}
        for r in self.rows:
            self.assertEqual(main.get(r[0], r), r)


class Pick(unittest.TestCase):
    GOOD = b"good" * 40

    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.d = t.name
        self.names = ["kh2_a/remastered/obj/X.mdlx/-%d.dds" % i for i in range(3)]
        self.lst = os.path.join(self.d, "list.json")
        with open(self.lst, "w", encoding="utf-8") as f:
            json.dump({"files": [[n, len(self.GOOD), hashlib.sha256(self.GOOD).hexdigest()] for n in self.names]}, f)
        self.said = io.StringIO()

    def pick(self, has, rc):
        def run(cmd, env, log):
            for n, b in has.items():
                p = os.path.join(cmd[3], n)
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(b)
            return rc
        with contextlib.redirect_stdout(self.said):
            return pickhd.pick("kit", "image", self.d, run, self.lst)

    def there(self):
        return [os.path.isfile(os.path.join(self.d, "kh2", n)) for n in self.names]

    def test_all(self):
        self.assertEqual(self.pick(dict.fromkeys(self.names, self.GOOD), 0), "ok")
        self.assertEqual((self.there(), self.said.getvalue()), ([True] * 3, ""))

    def test_an_odd_or_missing_one_costs_only_itself(self):
        self.assertEqual(self.pick({self.names[0]: self.GOOD, self.names[1]: b"somebody's own" * 20}, 1), "partly")
        self.assertEqual(self.there(), [True, False, False])
        self.assertEqual(self.said.getvalue().count("\n"), 1)
        self.assertTrue(self.said.getvalue().startswith("sharp pictures: "))

    def test_nothing_stops_a_build(self):
        with contextlib.redirect_stdout(self.said):
            self.assertEqual(pickhd.main(["--kit", self.d, "--image", self.d, "--work", self.d]), 0)
        self.assertTrue(self.said.getvalue().startswith("sharp pictures: "))


class Build(unittest.TestCase):
    ps = read("tools", "Build-KH2.ps1")

    def test_only_a_build_from_the_pc_version_fetches_them(self):
        line = next(x for x in self.ps.splitlines() if "builder\\hd\\pickhd.py" in x and "Invoke-Logged" in x)
        self.assertRegex(line, r"^\s*if \(-not \$IsPs2\) \{")


if __name__ == "__main__":
    unittest.main()
