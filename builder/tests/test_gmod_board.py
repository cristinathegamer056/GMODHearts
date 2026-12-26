"""KH2's skateboard for Garry's Mod (builder/gmod/board.py): the rider's sequences, the board's model with its eight pictures, gen/board.lua. Made-up bakes, no KH2
data; with GMODSORA_BOARD_BAKE=<a build's folder> the player's own too."""
import json
import os
import re
import struct
import subprocess
import sys
import tempfile
import types
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [os.path.join(REPO, "builder"), HERE]
import devpaths   # noqa: E402
from deck import roster   # noqa: E402
from gmod import board, qc, skrg, skrp   # noqa: E402
from test_gmod_floating import skrp_bytes   # noqa: E402

LUAJIT = next((p for p in (os.path.join(d, "tools", "luajit", "bin", "luajit.exe") for d in (REPO, devpaths.ROOT)) if os.path.isfile(p)), None)
SIDE = 40.0


def read(*p):
    with open(os.path.join(REPO, *p), encoding="utf-8") as f:
        return f.read()


def skrg_bytes(colour=7, corner=SIDE, bones=20):
    """a box under bone 5, one picture"""
    p = [(x, y, z) for x in (0, corner) for y in (0, 5) for z in (0, 9)]
    q = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    idx = [i for a, b, c, d in q for i in (a, b, c, a, c, d)]
    pic = bytes([colour, 0, 0, 255]) * 16
    off = 32 + 16 + 16 + 16 * len(p) + 20 * len(p) + 4 * len(idx)
    return (struct.pack("<8I", skrg.MAGIC, 1, bones, 1, 1, len(p), len(p), len(idx)) + struct.pack("<4I", 4, 4, off, 0) + struct.pack("<4I", 0, 0, 0, len(idx)) +
            b"".join(struct.pack("<IIff", i, 1, 0.25, 0.5) for i in range(len(p))) + b"".join(struct.pack("<I4f", 5, *v, 1) for v in p) +
            struct.pack("<%dI" % len(idx), *idx) + pic)


SKEL = "# made up: 8 bones\n" + "".join("  %d %d 0 0 0 | 0.00 0.00 0.00\n" % (b, b - 1) for b in range(8))


class Made(unittest.TestCase):
    """a whole made-up bake; `without` = files that are not there"""
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.d = os.path.join(t.name, "out", "board")
        self.bake, self.said = t.name, []
        os.makedirs(self.d)
        n = {s: f + 1 for s, f, _b in roster.MODES.values()}
        self.put("pose.bin", skrp_bytes(n, 6))
        self.put("roxas_pose.bin", skrp_bytes(n, 7))
        self.put("board_pose.bin", skrp_bytes({0: 3, **{s - roster.OWN: f for s, f in n.items()}}, 20))
        self.put("skel.txt", SKEL.encode())
        modes = {m: {"frames": r[1], "at": [], "steps": [], "face": []} for m, r in roster.MODES.items()}
        modes["board_push"].update(at=[[0, 17]], steps=[1, 40], face=[[0, 50, 1]])
        modes["board_jump"]["at"] = [[1, 18]]
        modes["board_land"].update(at=[[4, 19]], roll=8)
        modes["board_roll"]["roll"] = 0
        self.put("triggers.json", json.dumps({"v": 1, "modes": modes}).encode())
        for i, k in enumerate(roster.DECKS):
            self.put(k + "_model.bin", skrg_bytes(i))
        for i in (16, 17, 19):
            self.put("%d.wav" % i, b"RIFF")
        self.put("sounds.json", json.dumps({"v": 1, "files": {str(i): "%d.wav" % i for i in (16, 17, 19)}}).encode())
        self.args = types.SimpleNamespace(bake=self.bake, out=os.path.join(t.name, "addon"), work=os.path.join(t.name, "work"), scale=0.5)
        self.log = self.said.append

    def put(self, name, b):
        with open(os.path.join(self.d, name), "wb") as f:
            f.write(b)

    def drop(self, *names):
        for n in names:
            os.remove(os.path.join(self.d, n))

    def job(self):
        return board.prepare(self.args, self.log)

    def lua(self):
        p = os.path.join(self.args.out, "lua", "kh2sora", "gen", "board.lua")
        if not os.path.isfile(p):
            return None
        with open(p, encoding="ascii") as f:
            return f.read()

    def work(self, *p):
        with open(os.path.join(self.args.work, *p), encoding="ascii") as f:
            return f.read()


class Rider(Made):
    def test_sequences(self):
        got = board.sequences(self.bake, 6, self.log)
        self.assertEqual({n: a.shape for n, a in got.items()}, {n: (r[1] + 1, 6, 4, 4) for n, r in roster.MODES.items()})
        self.assertEqual(got["board_grab"][3, 2, :3, 3].tolist(), [265, 3, 2])
        self.assertEqual(sorted(board.roxas_poses(self.bake, 7, self.log)), sorted(roster.MODES))
        self.assertEqual(board.faces(self.bake), {"board_push": [(0, 50, 1)]})

    def test_no_board_in_the_bake(self):
        self.drop("pose.bin")
        self.assertEqual((board.sequences(self.bake, 6, self.log), self.said), ({}, []), "an older bake: nothing is said here")
        self.drop("roxas_pose.bin", "triggers.json")
        self.assertEqual((board.roxas_poses(self.bake, 7, self.log), board.faces(self.bake), self.said), ({}, {}, []))

    def test_what_does_not_fit(self):
        for b, n in ((skrp_bytes({252: 181}, 6), 6), (skrp_bytes({s: f + 2 for s, f, _b in roster.MODES.values()}, 6), 6), (b"SKRP", 6), (skrp_bytes({s: f + 1 for s, f, _b in roster.MODES.values()}, 6), 9)):
            self.put("pose.bin", b)
            del self.said[:]
            self.assertEqual(board.sequences(self.bake, n, self.log), {})
            self.assertEqual(len(self.said), 1)
            self.assertRegex(self.said[0], "^WARNING board: ")

    def test_the_quick_fade(self):
        t = qc.text("a.mdl", "a.smd", [("idle", "i.smd"), ("board_roll", "r.smd"), ("board_land", "l.smd")], quick=("board_roll", "board_land"))
        self.assertIn('$sequence "board_roll_b4" "a_board_roll" fadein 0.066667 fadeout 0.266667', t)
        self.assertNotIn("idle_b4", t)
        self.assertIn('"r.smd" fps 60 loop', t)
        self.assertNotIn('"l.smd" fps 60 loop', t)
        self.assertEqual(qc.text("a.mdl", "a.smd", [("idle", "i.smd")]).count("$sequence"), 3)


class Model(Made):
    def test_one_model_with_eight_skins(self):
        job = self.job()
        self.assertEqual((job["form"], [m for m, _b in job["models"]]), ("board", ["board"]))
        self.assertEqual(sorted(job["tex"]), sorted("board_" + k for k in roster.DECKS))
        q = self.work("board.qc")
        self.assertIn('$modelname "kh2sora/board.mdl"', q)
        self.assertEqual(re.findall(r'\{ "(\w+)" \}', q), ["board_" + k for k in roster.DECKS])
        for n in roster.MODES:
            for v in ("", "_b4", "_b8", "_b16"):
                self.assertIn('$sequence "%s%s" ' % (n, v), q)
        self.assertIn('$sequence "board_parked" ', q)
        for n, r in roster.MODES.items():
            self.assertEqual(self.work("anims", "board_%s.smd" % n).count("time "), r[1] + 1)
        for k in roster.DECKS:
            self.assertTrue(os.path.isfile(os.path.join(self.args.out, "materials", "models", "kh2sora", "board_%s.vmt" % k)))
            self.assertTrue(os.path.isfile(os.path.join(self.args.work, "materialsrc", "models", "kh2sora", "board_%s.tga" % k)))

    def test_its_own_bones_only(self):
        """sorabake adds an unused Keyblade; a bone without corners stays, for the ones below it"""
        self.assertEqual(self.job()["models"][0][1], ["b%03d" % b for b in range(6)])

    def test_a_deck_that_is_not_there(self):
        """the others keep their numbers; its skin shows another deck"""
        self.drop("sora_model.bin", "nm_model.bin")
        job = self.job()
        self.assertEqual(re.findall(r'\{ "(\w+)" \}', self.work("board.qc")), ["board_" + k for k in ("roxas", "roxas", "he", "al", "ca", "roxas", "wi", "tr")])
        self.assertNotIn("board_nm", job["tex"])
        self.assertIn("decks={al=true,ca=true,he=true,roxas=true,tr=true,wi=true}", self.lua())

    def test_another_mesh_is_no_deck(self):
        """the eight files have one mesh (DATA); a changed one is left out"""
        self.put("he_model.bin", skrg_bytes(3, SIDE + 1))
        self.job()
        self.assertNotIn("he=true", self.lua())
        self.assertEqual(len([x for x in self.said if x.startswith("WARNING board: ")]), 1)

    def test_nothing(self):
        self.job()
        self.drop("board_pose.bin")
        self.assertIsNone(board.try_prepare(self.args, self.log))
        self.assertIsNone(self.lua(), "none of an earlier convert's")

    def test_what_is_broken_costs_only_the_board(self):
        self.put("board_pose.bin", b"SKRP")
        self.assertIsNone(board.try_prepare(self.args, self.log))
        self.assertRegex(self.said[-1], "^WARNING board: ")
        self.assertIsNone(self.lua())


class Table(Made):
    def test_the_contract(self):
        """the fields as the game reads them"""
        self.job()
        out = self.args.out
        self.assertEqual(sorted(os.listdir(os.path.join(out, "sound", "kh2sora_board"))), ["16.wav", "17.wav", "19.wav"])
        code = ("local t = dofile(arg[1]); local function s(v) if type(v) ~= 'table' then return tostring(v) end local k, o = {}, {}; for a in pairs(v) do k[#k + 1] = a end "
                "table.sort(k, function(a, b) return tostring(a) < tostring(b) end); for _, a in ipairs(k) do o[#o + 1] = tostring(a) .. '=' .. s(v[a]) end return '{' .. table.concat(o, ' ') .. '}' end; print(s(t))")
        if not LUAJIT:
            self.skipTest("no LuaJIT")
        got = subprocess.run([LUAJIT, "-e", "arg={[1]=%r} %s" % (os.path.join(out, "lua", "kh2sora", "gen", "board.lua").replace("\\", "/"), code)], capture_output=True, text=True)
        self.assertEqual(got.stderr, "")
        self.assertEqual(got.stdout.strip(), "{at={board_jump={1={1=1 2=18}} board_land={1={1=4 2=19}} board_push={1={1=0 2=17}}} decks={al=true ca=true he=true nm=true roxas=true sora=true tr=true wi=true} "
                         "loop={board_land=8 board_roll=0} sounds={17=kh2sora_board/17.wav 19=kh2sora_board/19.wav roll=kh2sora_board/16.wav} steps={board_push={1=1 2=40}} v=1}")

    def test_silent(self):
        self.drop("sounds.json")
        self.job()
        self.assertRegex(self.lua(), r"sounds=\{\}")
        self.assertFalse(os.path.isdir(os.path.join(self.args.out, "sound", "kh2sora_board")) and os.listdir(os.path.join(self.args.out, "sound", "kh2sora_board")))


class Wired(unittest.TestCase):
    conv = read("builder", "gmod", "compile.py")

    def test_who_gets_them(self):
        """base Sora's body parts and Roxas' own hair and clothes; no Keyblade, no Drive Form"""
        self.assertLess(self.conv.index("args.board = board.sequences("), self.conv.index('jobs = [prepare_models(args, "sora"'))
        self.assertIn('extra=args.board', self.conv)
        self.assertIn("board.roxas_poses(args.bake", self.conv)
        form = self.conv[self.conv.index("def build_form("):self.conv.index("def compile_blades(")]
        self.assertNotIn("board", form)

    def test_a_failure_costs_only_the_board(self):
        each = self.conv[self.conv.index("def each(todo"):self.conv.index("def vtex1(")]
        self.assertIn('"board"', each)
        self.assertIn('if "board" in failed:', self.conv)

    def test_his_face(self):
        self.assertIn("board.faces(bake)", read("builder", "gmod", "face.py"))


BAKE = os.environ.get("GMODSORA_BOARD_BAKE", "")


@unittest.skipUnless(os.path.isfile(os.path.join(BAKE, "out", "board", "pose.bin")), "no bake with the board (GMODSORA_BOARD_BAKE)")
class Real(unittest.TestCase):
    def test_round_and_together(self):
        """what goes round ends as it began; the eight decks are one mesh; in Method Grab a hand holds the board"""
        d = os.path.join(BAKE, "out", "board")
        r, b = skrp.Pose(os.path.join(d, "pose.bin")), skrp.Pose(os.path.join(d, "board_pose.bin"))
        for n in roster.WHOLE:
            for p in (r.slot(roster.SLOT[n])[:, :228], b.slot(roster.SLOT[n] - roster.OWN)[:, :8]):
                self.assertLess(np.abs(p[0] - p[-1])[:, :3, 3].max(), 0.05, n)   # cm (the turn of one tip of hair is off in the fall)
        ms = [skrg.read(os.path.join(d, k + "_model.bin")) for k in roster.DECKS]
        self.assertTrue(all(np.array_equal(m.verts, ms[0].verts) and np.array_equal(m.infl, ms[0].infl) and np.array_equal(m.idx, ms[0].idx) for m in ms))
        self.assertEqual(len({bytes(m.textures[0].bgra) for m in ms}), 8)
        # the wrist of his left hand to the board's nearest corner, cm: held (the plain bake's arm, without the constraint, hangs elsewhere)
        for slot, most in ((265, 17), (268, 14)):
            far = [np.linalg.norm(skrg.positions(ms[0], b.slot(slot - roster.OWN)[f]) - r.slot(slot)[f][80, :3, 3], axis=1).min() for f in range(16, 32)]
            self.assertLess(max(far), most)
            self.assertLess(max(far) - min(far), 0.1, "it goes with the board")


if __name__ == "__main__":
    unittest.main()
