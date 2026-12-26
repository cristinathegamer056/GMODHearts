"""builder/town/picktown.py: the town's files out of the player's game, PC and disc. Made-up files and a made-up kh2pick."""
import contextlib
import hashlib
import io
import json
import os
import re
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import glassfix as gf   # noqa: E402
import townfix as fix   # noqa: E402
from gmod import towndata   # noqa: E402
from town import areas, bake, picktown   # noqa: E402

FILES = {a.key: {a.map: b"map " + a.key.encode(), a.ard: b"ard " + a.key.encode()} for a in areas.AREAS.values()}
KEYS = list(areas.AREAS)


def sha(b):
    return hashlib.sha256(b).hexdigest()


class Pick(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.work = os.path.join(d.name, "work")
        self.list, self.iso = os.path.join(d.name, "pc.json"), os.path.join(d.name, "ps2.json")
        rows = [(rel, b) for k in KEYS for rel, b in FILES[k].items()]
        with open(self.list, "w", encoding="utf-8") as f:
            json.dump({"files": [[rel, len(b), sha(b)] for rel, b in rows]}, f)
        with open(self.iso, "w", encoding="utf-8") as f:
            json.dump({"files": [[rel, "disc/" + rel, len(b), sha(b)] for rel, b in rows]}, f)
        self.game = {rel: b for rel, b in rows}
        self.calls = 0

    def tool(self, breaks=()):
        """kh2pick: 0 = all right, 1 = a file missing or changed (a changed one is written), 3 = broke off at a file it cannot read"""
        def run(cmd, env, log):
            self.calls += 1
            with open(cmd[2], encoding="utf-8") as f:
                rows = json.load(f)["files"]
            rc = 0
            for rel, size, want in rows:
                if rel in breaks:
                    return 3
                b = self.game.get(rel)
                if b is None:
                    rc = 1
                    continue
                p = os.path.join(cmd[3], rel)
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "wb") as f:
                    f.write(b)
                rc = rc if sha(b) == want else 1
            return rc
        return run

    def go(self, **k):
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            r = picktown.pick("kit", "image", self.work, lst=self.list, **k)
        self.told = [l for l in said.getvalue().splitlines() if l.startswith("Twilight Town: ")]
        return r, said.getvalue()

    def there(self, key):
        return all(os.path.isfile(os.path.join(self.work, "kh2", rel)) for rel in FILES[key])

    def test_all_right_and_not_twice(self):
        self.assertEqual(self.go(run=self.tool()), ("ok", ""))
        self.assertTrue(all(map(self.there, KEYS)))
        self.assertEqual(self.go(run=self.tool()), ("done", ""))
        self.assertEqual(self.calls, 1)
        os.remove(os.path.join(self.work, "kh2", areas.AREAS[KEYS[0]].map))
        self.assertEqual(self.go(run=self.tool())[0], "ok")

    def test_a_missing_file(self):
        del self.game[areas.AREAS[KEYS[0]].map]
        r, said = self.go(run=self.tool())
        self.assertEqual(r, "partly")
        self.assertEqual(self.told, ["Twilight Town: %s: a file is missing in your game or cannot be read, so it is not in this build" % areas.AREAS[KEYS[0]].name])
        self.assertTrue(self.there(KEYS[1]))
        self.assertEqual(self.go(run=self.tool())[0], "partly")        # looked at again the next time

    def test_a_changed_file_is_the_players_own_and_stays(self):
        rel = areas.AREAS[KEYS[0]].map
        self.game[rel] = b"another town"
        self.assertEqual(self.go(run=self.tool())[0], "partly")
        with open(os.path.join(self.work, "kh2", rel), "rb") as f:
            self.assertEqual(f.read(), b"another town")
        self.assertEqual(len(self.told), 1)
        self.assertIn("not the original ones", self.told[0])
        self.assertIn("coloured very differently", self.told[0])        # (a texture mod: picture.py UNLIKE)

    def test_kh2pick_breaks_off_in_one_area(self):
        r, said = self.go(run=self.tool(breaks=(areas.AREAS[KEYS[0]].map,)))
        self.assertEqual(r, "crash")
        self.assertEqual(len(self.told), 1)
        self.assertIn(": %s: a file is missing" % areas.AREAS[KEYS[0]].name, self.told[0])
        self.assertTrue(self.there(KEYS[1]))
        self.game[areas.AREAS[KEYS[1]].map] = b"another town"             # and a changed one beside it
        self.go(run=self.tool(breaks=(areas.AREAS[KEYS[0]].map,)))
        self.assertEqual([("a file is missing" in l, "not the original ones" in l) for l in self.told], [(True, False), (False, True)])

    def test_no_tool(self):
        def run(*a):
            raise OSError("not there")
        self.assertEqual(self.go(run=run)[0], "no tool")

    def disc(self, data):
        def read(name):
            b = data[name]                                             # KeyError: not on the disc
            if isinstance(b, Exception):
                raise b
            return b
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            r = picktown.pick_iso("x.iso", self.work, lambda p: (contextlib.nullcontext(), read), lst=self.iso)
        self.told = [l for l in said.getvalue().splitlines() if l.startswith("Twilight Town: ")]
        return r

    def test_the_disc(self):
        data = {"disc/" + rel: b for rel, b in self.game.items()}
        self.assertEqual(self.disc(data), "ok")
        self.assertTrue(all(map(self.there, KEYS)))                    # in the PC's places
        self.assertEqual(self.disc({}), "done")

    def test_the_disc_lacks_one(self):
        data = {"disc/" + rel: b for rel, b in self.game.items()}
        del data["disc/" + areas.AREAS[KEYS[1]].ard]
        self.assertEqual(self.disc(data), "partly")
        self.assertTrue(self.there(KEYS[0]))

    def test_the_disc_has_one_that_cannot_be_read(self):
        for x in (ValueError("bad block"), OSError("read error")):
            data = {"disc/" + rel: b for rel, b in self.game.items()}
            data["disc/" + areas.AREAS[KEYS[0]].map] = x               # the first of the list
            self.assertEqual(self.disc(data), "partly")
            self.assertFalse(self.there(KEYS[0]))
            self.assertTrue(self.there(KEYS[1]))
            self.assertEqual(len(self.told), 1)

    def test_a_file_of_the_same_size_that_is_not_the_disc_s(self):
        data, rel = {"disc/" + rel: b for rel, b in self.game.items()}, areas.AREAS[KEYS[0]].map
        self.disc(data)
        with open(os.path.join(self.work, "kh2", rel), "wb") as f:
            f.write(b"x" * len(self.game[rel]))
        self.assertEqual(self.disc(data), "ok")
        with open(os.path.join(self.work, "kh2", rel), "rb") as f:
            self.assertEqual(f.read(), self.game[rel])
        data["disc/" + rel] = b"another town"
        with open(os.path.join(self.work, "kh2", rel), "wb") as f:
            f.write(b"x")
        self.disc(data)
        self.assertIn("not the original ones", self.told[0])
        self.assertNotIn("coloured", self.told[0])                     # (the disc has no bigger pictures)

    def test_never_a_failure_for_the_build(self):
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            rc = picktown.main(["--work", self.work, "--iso", os.path.join(self.work, "no.iso")])
        self.assertEqual(rc, 0)
        self.assertEqual(said.getvalue().count("Twilight Town: "), 1)   # (and what it was, for setup.log)


class Open(unittest.TestCase):
    def test_the_whole_town(self):
        """what a player's Setup fetches and makes: every place (the town comes out whole: user, 2026-12-25)"""
        self.assertEqual([k for k, a in areas.ALL.items() if a.later], [])
        self.assertEqual(areas.wanted({}), areas.ALL)


SHUT = {"tt02", "tt07", "tt27"}      # made up: no area waits now, but the mark `later` stays for the next one
OPEN = set(areas.ALL) - SHUT


class Later(unittest.TestCase):
    """areas a player cannot enter yet: nobody's Setup fetches, makes or carries them; a developer's does with one environment variable"""
    def setUp(self):
        p = mock.patch.dict(areas.ALL, {k: areas.ALL[k]._replace(later=True) for k in SHUT})
        p.start()
        self.addCleanup(p.stop)

    def test_what_is_open(self):
        self.assertEqual({k for k, a in areas.ALL.items() if not a.later}, OPEN)
        self.assertEqual(set(areas.wanted({})), OPEN)
        self.assertEqual(set(areas.wanted({areas.DEV: "0"})), OPEN)
        self.assertEqual(set(areas.wanted({areas.DEV: "1"})), set(areas.ALL))

    def test_the_picker_asks_only_for_them(self):
        """with the lists that go out: they name every area"""
        for dev in (False, True):
            want = areas.ALL if dev else {k: areas.ALL[k] for k in OPEN}
            asked, read = [], []

            def run(cmd, env, log):
                with open(cmd[2], encoding="utf-8") as f:
                    asked.extend(r[0] for r in json.load(f)["files"])
                return 0

            def disc(name):
                read.append(name)
                raise ValueError("not there")
            with tempfile.TemporaryDirectory() as work, mock.patch.object(areas, "AREAS", want), contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(picktown.pick("kit", "image", work, run=run), "ok")
                picktown.pick_iso("x.iso", work, lambda p: (contextlib.nullcontext(), disc))
            keys = {next(a.key for a in areas.ALL.values() if a.owns(n)) for n in asked}
            self.assertEqual(keys, set(want))
            self.assertEqual(sorted(read), sorted(n for a in want.values() for n in (a.ps2_map, a.ps2_ard, *(d for _, d in a.more() if d))))

    def test_the_bake_makes_only_them(self):
        """also when the files of the others lie in the work folder"""
        with tempfile.TemporaryDirectory() as d, mock.patch.object(bake, "_area") as made, mock.patch.object(bake, "_passages"), contextlib.redirect_stdout(io.StringIO()):
            for a in areas.ALL.values():
                for rel in (a.map, a.ard):
                    os.makedirs(os.path.dirname(os.path.join(d, "kh2", rel)), exist_ok=True)
                    open(os.path.join(d, "kh2", rel), "wb").close()
            with mock.patch.object(areas, "AREAS", areas.wanted({})):
                self.assertEqual(set(bake.bake(os.path.join(d, "kh2"), os.path.join(d, "out"))), OPEN)
            self.assertEqual({c.args[0].key for c in made.call_args_list}, OPEN)

    def test_a_player_s_addon_carries_only_them(self):
        """the whole way, bake and converter: every area's files lie in the work folder, each with a picture of its own, and only the open ones' tables and pictures come out"""
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(io.StringIO()) as said, mock.patch.object(areas, "AREAS", areas.wanted({})):
            work = os.path.join(d, "kh2")
            for n, a in enumerate(areas.ALL.values()):
                own = np.full((128, 128, 3), 6 * n + 9, np.uint8)
                data = {a.map: fix.with_picture([(0, 0x4001, gf.quad(0, 0, 254, 254))], [[0]], [0], [own]), a.ard: fix.spawns([(0, 0, 0, 0, 0)])}
                for rel, b in data.items():
                    os.makedirs(os.path.dirname(os.path.join(work, rel)), exist_ok=True)
                    with open(os.path.join(work, rel), "wb") as f:
                        f.write(b)
            for ps2 in (False, True):
                b, out = os.path.join(d, "bake%d" % ps2), os.path.join(d, "addon%d" % ps2)
                self.assertEqual(set(bake.bake(work, os.path.join(b, "town"), ps2)), OPEN, said.getvalue())
                self.assertEqual(set(towndata.build(b, out)), OPEN)
                self.assertEqual(set(os.listdir(os.path.join(out, *towndata.GEN))), {"town_%s%s.lua" % (k, e) for k in OPEN for e in ("", "_pic")}, said.getvalue())
                self.assertEqual(sum(n.endswith(".vtf") for n in os.listdir(os.path.join(out, *towndata.MATS))), len(OPEN) + 1)     # a picture for each and the one sky they share

    def test_setup_does_not_know_the_switch(self):
        tools = os.path.join(os.path.dirname(os.path.dirname(HERE)), "tools")
        for d, _, names in os.walk(tools):
            for n in names:
                if n.endswith((".ps1", ".cmd", ".bat", ".sh")):
                    with open(os.path.join(d, n), encoding="utf-8", errors="replace") as f:
                        self.assertNotIn(areas.DEV, f.read(), n)


class Lists(unittest.TestCase):
    """the lists that go out, a file for each area: names, sizes, sums, nothing else"""
    def test_a_file_for_each_area(self):
        """so that two branches with a new area each do not touch the same file. None is near the 200 KB that a release may have"""
        d = picktown.LISTS
        self.assertEqual(sorted(os.listdir(d)), sorted(k + ".json" for k in areas.ALL))
        for n in os.listdir(d):
            self.assertLess(os.path.getsize(os.path.join(d, n)), 100000)
            with open(os.path.join(d, n), encoding="utf-8") as f:
                self.assertEqual(sorted(json.load(f)), ["disc", "pc", "what"])

    def test_the_order_of_the_areas(self):
        """the picker's mark (done/_kh2town) hangs on it: a player's work folder of an older build stays good"""
        self.assertEqual([r[0] for r in picktown.rows("pc", [areas.ALL["tt04"], areas.ALL["tt05"]]) if r[0].endswith((".map", ".ard"))],
                         [n for k in ("tt04", "tt05") for n in (areas.ALL[k].map, areas.ALL[k].ard)])

    def test_every_area_is_in_both(self):
        pc, ps2 = (picktown.rows(k, areas.ALL.values()) for k in ("pc", "disc"))
        self.assertEqual({len(r) for r in pc}, {3})
        self.assertEqual({len(r) for r in ps2}, {4})
        for r in pc + ps2:
            self.assertGreater(r[-2], 0)
            self.assertRegex(r[-1], "^[0-9a-f]{64}$")
        for a in areas.ALL.values():
            self.assertIn(a.map, [r[0] for r in pc])
            self.assertIn(a.ard, [r[0] for r in pc])
            self.assertIn([a.map, a.ps2_map], [r[:2] for r in ps2])
            self.assertIn([a.ard, a.ps2_ard], [r[:2] for r in ps2])
            for rel, d in a.more():                                   # (its tram)
                self.assertIn(rel, [r[0] for r in pc])
                self.assertEqual([r[1] for r in ps2 if r[0] == rel], [d] if d else [])
            self.assertTrue(all(any(b.owns(r[0]) for b in areas.ALL.values()) for r in pc + ps2))
            hd = sorted(int(re.search(r"-(\d+)\.dds$", r[0])[1]) for r in pc if r[0].startswith(a.hd(0)[:-5]))
            self.assertEqual(hd, list(range(len(hd))))
            self.assertGreater(len(hd), 20)
        self.assertFalse([r for r in ps2 if "remastered" in r[0]])     # the disc's own pictures lie in the .map


if __name__ == "__main__":
    unittest.main()
