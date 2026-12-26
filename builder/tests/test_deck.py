"""KH2's skateboard, the builder's side before the converter (builder/deck, step `board`): the one list against the game's, its files, what its motions say, its
sounds. Made-up files, no KH2 data; the lists hold names, sizes and sha256."""
import json
import os
import re
import struct
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [os.path.join(REPO, "builder"), HERE]
import townfix as fix   # noqa: E402
from deck import motions, pickdecks, roster, sounds   # noqa: E402


def read(*p):
    with open(os.path.join(REPO, *p), encoding="utf-8") as f:
        return f.read()


class TheGamesList(unittest.TestCase):
    lua = read("addon", "kh2sora", "lua", "kh2sora", "core", "board.lua")

    def test_motions(self):
        rows = re.findall(r"^\t(board_\w+) = \{ id = (\d+), frames = (\d+),(?: loop = (\d+),)?", self.lua, re.M)
        self.assertEqual({n: (int(i), int(f), int(b) if b else None) for n, i, f, b in rows}, roster.MODES)
        names = re.search(r"(?m)^Board\.MODES = \{([^}]*)\}", self.lua).group(1)
        self.assertEqual(re.findall(r'"(\w+)"', names), list(roster.MODES))
        self.assertIn('Board.PARKED = "%s"' % roster.PARKED[0], self.lua)

    def test_decks(self):
        block = re.search(r"^Board\.DECKS = \{(.*?)\n\}", self.lua, re.S | re.M).group(1)
        self.assertEqual({k: f for k, f in re.findall(r'\{ "(\w+)", "[^"]*", "(\w+)" \}', block)}, roster.DECKS)
        self.assertEqual(re.findall(r'\{ "(\w+)", "', block), list(roster.DECKS), "the skins' order")


class Lists(unittest.TestCase):
    def rows(self, p):
        return json.loads(read("builder", *p))["files"]

    def test_all_that_is_needed_is_in_one_list(self):
        for own, main, at in (("kh2_decks.json", "kh2_files.json", 2), ("ps2_decks.json", "kh2_files_ps2.json", 3)):
            mine, others = self.rows(("deck", own)), {r[0] for r in self.rows(("sorabuild", "kit", main))}
            if at == 3:
                others |= {r[0] for r in json.loads(read("builder", "sorabuild", "kit", main))["sources"]}
            names = [r[0] for r in mine]
            self.assertFalse(set(names) & others, "a file of the main list stops the whole build")
            self.assertTrue(all(re.fullmatch("[0-9a-f]{64}", r[at]) for r in mine))
            need = {roster.mdlx(k) for k in roster.DECKS} | {roster.mset(roster.MSET), roster.mset(roster.MSET_ROXAS)} | (
                {roster.SOUNDS} if at == 2 else {roster.SOUNDS_DISC, roster.WAVES})
            self.assertEqual(need - set(names) - others, set(), own)

    def test_what_the_build_cannot_do_without_is_in_the_main_lists(self):
        for main in ("kh2_files.json", "kh2_files_ps2.json"):
            others = {r[0] for r in self.rows(("sorabuild", "kit", main))}
            self.assertLessEqual({roster.mdlx("roxas"), roster.mset(roster.MSET)}, others)

    def test_nothing_stops_a_build(self):
        import contextlib
        import io
        said = io.StringIO()
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(said):
            self.assertEqual(pickdecks.main(["--iso", os.path.join(d, "none.iso"), "--work", d]), 0)
            self.assertEqual(pickdecks.main(["--kit", d, "--image", d, "--work", d]), 0)
        self.assertEqual([x.split(":")[0] for x in said.getvalue().splitlines()], ["skateboard"] * 2)


def motion(frames, back, ranges=(), plays=()):
    m = bytearray(0xA0 + 0x90)
    struct.pack_into("<4f", m, 0xA0 + 0x80, 0.0, frames / 2, 60.0, (frames if back is None else back) / 2)
    r = b"".join(struct.pack("<hhBB%dh" % len(p), a, b, t, len(p), *p) for t, a, b, p in ranges)
    f = b"".join(struct.pack("<hBB%dh" % len(p), a, t, len(p), *p) for t, a, p in plays)
    return fix.bar([(9, "x", bytes(m)), (16, "x", struct.pack("<BBH", len(ranges), len(plays), 4 + len(r)) + r + f)])


def mset(**change):
    ents = [(17, "DUMM", b"")] * 271
    for n, (s, frames, back) in roster.MODES.items():
        c = change.get(n, {})
        ents[s] = (20, "AS", fix.bar([(17, "0140", b""), (17, "0010", motion(c.get("frames", frames), back, c.get("face", ()), c.get("steps", ())))]))
        ents[s - roster.OWN] = (17, "00", motion(frames, back, c.get("holds", ()), c.get("plays", ())))
    return fix.bar(ents)


class Motions(unittest.TestCase):
    def test_what_they_say(self):
        t = motions.table(mset(board_push={"holds": [(51, 0, -1, (1, 17, 0))], "steps": [(2, 40, (0, 0)), (2, 1, (0, 0))], "face": [(23, 0, 50, (1,))]},
                               board_land={"holds": [(10, 0, 10, (781, 2)), (51, 8, -1, (0, 16, 0))], "plays": [(8, 4, (334, 19, 0, 0)), (8, 5, (333, 1, 0, 0))]}))["modes"]
        self.assertEqual(list(t), list(roster.MODES))
        self.assertEqual(t["board_push"], {"frames": 50, "at": [[0, 17]], "steps": [1, 40], "face": [[0, 50, 1]]})
        self.assertEqual(t["board_land"], {"frames": 48, "at": [[4, 19]], "steps": [], "face": [], "roll": 8})
        self.assertEqual(sounds.wanted({"modes": t}), [16, 17, 19])

    def test_another_length_ends_it(self):
        """the rules of the game would not fit the poses"""
        with self.assertRaisesRegex(ValueError, "board_jump"):
            motions.table(mset(board_jump={"frames": 34}))


class Sounds(unittest.TestCase):
    def test_one_that_fails_costs_only_itself(self):
        def sound(read, names, ps2, n):
            if n == 17:
                raise ValueError("no")
            return None if n == 18 else b"RIFF%d" % n
        t = {"modes": {"a": {"at": [[0, 17], [1, 18], [2, 19]], "roll": 0}}}
        with tempfile.TemporaryDirectory() as d:
            said = []
            self.assertEqual(sounds.make(d, d, t, sound=sound, log=said.append), {"16": "16.wav", "19": "19.wav"})
            self.assertEqual(sorted(os.listdir(d)), ["16.wav", "19.wav", "sounds.json"])
            self.assertEqual(len(said), 3)


class Step(unittest.TestCase):
    src = read("builder", "sorabuild", "steps", "bakes.py")

    def test_step(self):
        step = self.src[self.src.index("def _board(ctx):"):self.src.index("def _allies(")]
        for x in ("motions.py", "sounds.py", "_constraints(", "roxas_pose.bin", "skel", "deck.OWN", 'ctx.cfg.get("ps2_sfx") is not False'):
            self.assertIn(x, step)
        self.assertIn('Step("board", _board, outputs=deck.outputs()', self.src)

    def test_the_build(self):
        """the files first, then the step; a failure = one WARNING, the rest stands; all that is made goes over"""
        ps = read("tools", "Build-KH2.ps1")
        a, b = ps.index("builder\\deck\\pickdecks.py"), ps.index("$cfgPath, 'board')")
        self.assertLess(a, b)
        self.assertRegex(ps, r"WARNING board: ")
        self.assertRegex(ps, r"\$Tmp 'out\\board'")


if __name__ == "__main__":
    unittest.main()
