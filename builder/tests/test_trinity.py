"""Trinity Limit alone, task T3 (our notes): Sora's motion of limit/fm/trinity_zz.bar in the build: the file lists,
the bake steps, its hits, trail windows and sounds in base Sora's tables. Made-up files and numbers; the checks on real data compare the tables with
the player's own file and SKIP without a bake that has the motion. Run from the repo root:
  <kit>/python/python.exe -I -B -m unittest discover -s builder/tests -p test_trinity.py
"""
import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.dirname(HERE)
SB = os.path.join(BUILDER, "sorabuild")
sys.dont_write_bytecode = True
for _p in (os.path.join(SB, "sounds", "mine"), SB, BUILDER):
    sys.path.insert(0, _p)
import devpaths  # noqa: E402
import mine_actors  # noqa: E402
import mine_sounds  # noqa: E402
from gmod import combatdata, msetraw, sounddata  # noqa: E402
from gmod import compile as gcompile  # noqa: E402

NAME, FILE = "a870", "limit/fm/trinity_zz.bar"
SLOT = gcompile.load_slots().get(NAME)
BAKE = devpaths.BAKE
KH2 = os.path.normpath(BAKE).rstrip("\\/") + ".work/kh2"
REAL = (os.path.isfile(os.path.join(BAKE, "out", "sora_motion.bin")) and SLOT in combatdata.skrm_slots(os.path.join(BAKE, "out", "sora_motion.bin"))
        and os.path.isfile(os.path.join(KH2, "kh2_fifth", "original", *FILE.split("/"))))


def bar(entries):
    """[(type, name, bytes)] -> a BAR"""
    head, data = b"BAR\x01" + struct.pack("<I", len(entries)) + bytes(8), b""
    for t, n, b in entries:
        head += struct.pack("<HH4sII", t, 0, n.encode(), 16 + 16 * len(entries) + len(data), len(b))
        data += b
    return head + data


def trig(ranges, frames=()):
    """[(type, start, end, params)], [(type, frame, params)] -> a motion trigger list"""
    r = b"".join(struct.pack("<hhBB%dh" % len(p), a, b, ty, len(p), *p) for ty, a, b, p in ranges)
    f = b"".join(struct.pack("<hBB%dh" % len(p), at, ty, len(p), *p) for ty, at, p in frames)
    return struct.pack("<BBH", len(ranges), len(frames), 4 + len(r)) + r + f


def motion(gfr):
    m = bytearray(0xa0 + 0x90)
    struct.pack_into("<i", m, 0xa4, gfr)
    struct.pack_into("<4f", m, 0xa0 + 0x80, 0.0, gfr / 2, 30.0, gfr / 2)
    return bytes(m)


def anb(gfr, ranges, frames=()):
    return bar([(9, "M", motion(gfr)), (16, "M", trig(ranges, frames))])


BODY = anb(90, [(3, 0, 50, [])], [(14, 5, [4]), (8, 2, [999, 77]), (1, 60, [7])])
BLADE = anb(90, [(12, 0, 40, []), (33, 20, 30, [12, 7, 1]), (33, 60, -1, [13, 7, 2]), (10, 0, 9, [12, 7]), (12, 60, 70, [])], [(8, 3, [500, 44])])


def limit_bar():
    pair = bar([(17, "0010", BODY), (17, "0011", BLADE)])
    limi = bar([(20, "A000", b"")] * 252 + [(20, "A870", pair)])
    return bar([(3, "limi", b"xx"), (20, "LIMI", limi)])


def put(path, b):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b)


def skrh(slots):
    """{slot: (window bytes, segment bytes)} -> a hits file"""
    head, d, body = 16 + 16 * len(slots), b"", b""
    for s, (w, g) in sorted(slots.items()):
        d += struct.pack("<4HII", s, len(w) // 16, len(g) // 24, 0, head + len(body), head + len(body) + len(w))
        body += w + g
    return b"SKRH" + struct.pack("<3I", 1, len(slots), 0) + d + body


def rows_of(path):
    with open(path, "rb") as f:
        b = f.read()
    out = {}
    for i in range(struct.unpack_from("<I", b, 8)[0]):
        s, nw, ns, _, ow, os_ = struct.unpack_from("<4HII", b, 16 + 16 * i)
        out[s] = (b[ow:ow + 16 * nw], b[os_:os_ + 24 * ns])
    return out


class Lists(unittest.TestCase):
    def test_the_file_is_fetched_from_both_versions(self):
        for name, col in (("kh2_files.json", 1), ("kh2_files_ps2.json", 2)):
            with open(os.path.join(SB, "kit", name), encoding="utf-8") as f:
                rows = [r for r in json.load(f)["files"] if r[0] == "kh2_fifth/original/" + FILE]
            self.assertEqual(len(rows), 1, name)
            self.assertGreater(rows[0][col], 0)
            self.assertRegex(rows[0][col + 1], "^[0-9a-f]{64}$")

    def test_the_sound_numbers_of_the_older_limits_stay(self):
        self.assertEqual(mine_actors.LIMIT_BARS, ["donald", "donald2", "goofy", "goofy2", "trinity", "trinity_zz"])


class Steps(unittest.TestCase):
    def test_the_step_feeds_motion_pose_and_hits(self):
        import sorabuild
        steps = sorabuild.load_steps({})
        self.assertIn("trinity", steps)
        self.assertEqual(sorted(steps["trinity"].work_outputs), ["bakes/trinity/sora_%s.bin" % k for k in ("hits", "motion", "pose")])
        for n in ("sora_mp", "sora_hits"):
            self.assertIn("trinity", steps[n].deps)

    def test_what_the_steps_run(self):
        """not only the order of the steps: what they are told, and that the carved set's files reach the merges"""
        import sorabuild
        from steps import bakes
        from unittest import mock
        sorabuild.load_steps({})
        with tempfile.TemporaryDirectory() as d:
            ctx = mock.Mock(kh2=os.path.join(d, "kh2"), work=d, step="t", pose_mode="emu")
            ctx.outp.side_effect = lambda n: os.path.join(d, "out", n)
            ctx.workp.side_effect = lambda n: os.path.join(d, n)
            own = lambda k: os.path.join(d, "bakes", "trinity", "sora_%s.bin" % k)   # noqa: E731
            with mock.patch.object(bakes, "run_tool") as tool:
                bakes._trinity(ctx)
                carve = ctx.py.call_args_list[0][0]
                self.assertEqual((os.path.basename(carve[0]),) + carve[1:5], ("mkmset.py", "trinity_zz", str(SLOT), "0010", combatdata.TRINITY_BLADE))
                self.assertEqual({c[0][2]: c[0][3][0] for c in tool.call_args_list}, {"bake": own("motion"), "pose": own("pose"), "hitbake": own("hits")})
                ctx.py.reset_mock()
                bakes._sora_hits(ctx)
                self.assertEqual(ctx.py.call_args[0][-1], own("hits"))
            with mock.patch.object(bakes, "merge_chain") as chain:
                bakes._sora_mp(ctx)
                self.assertEqual([c[0][3][-1] for c in chain.call_args_list], [own("motion"), own("pose")])

    def test_the_two_names_of_its_row_agree(self):
        self.assertEqual(mine_sounds.RUNTIME_TRINITY, (combatdata.TRINITY_ACTOR, combatdata.TRINITY_ROW))
        self.assertEqual(combatdata.TRINITY_ROW, "%s.%d" % (mine_actors.LIMIT_BARS[-1], combatdata.TRINITY_ENTRY))

    def test_its_slot_is_free(self):
        """the carved sets take 1200.., 1300.., 1400.., 1500.. and 1600.. (steps/bakes.py), and a set is 20 motions of 4 variants"""
        self.assertEqual(SLOT, 1700)
        self.assertEqual([n for n, s in gcompile.load_slots().items() if s >= 1000], [NAME])

    def test_merge_hits_adds_a_carved_set(self):
        w = lambda i: struct.pack("<8H", i, i + 9, 12, 7, 25, 0, 0, 0)   # noqa: E731
        g = lambda i: struct.pack("<6f", *[i] * 6) * 2   # noqa: E731
        base = {4: (w(1), g(1))}
        fbody = {s: (w(s), g(s)) for s in (664, 668, 684, 788, 800)}
        tool = os.path.join(SB, "bakes", "merge_hits.py")
        with tempfile.TemporaryDirectory() as d:
            p = [os.path.join(d, x) for x in ("a", "b", "c", "old", "new")]
            for x, t in zip(p, (base, fbody, {SLOT: (w(3), g(3))})):
                put(x, skrh(t))
            subprocess.run([sys.executable, "-I", "-B", tool, p[0], p[1], p[3]], check=True, capture_output=True)
            subprocess.run([sys.executable, "-I", "-B", tool, p[0], p[1], p[4], p[2]], check=True, capture_output=True)
            old, new = rows_of(p[3]), rows_of(p[4])
            self.assertEqual(sorted(old), [4, 664, 668, 684, 788])
            self.assertEqual(new, old | {SLOT: (w(3), g(3))})
            r = subprocess.run([sys.executable, "-I", "-B", tool, p[0], p[1], p[4], p[0]], capture_output=True)
            self.assertNotEqual(r.returncode, 0, "a slot that is there already is never replaced")


class Tables(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.bake = os.path.join(t.name, "bake")
        put(os.path.join(self.bake, "params", "atkp.json"), json.dumps(
            {"cols": ["SubId", "Id", "Power"], "rows": [[0, 12, 25], [1, 12, 5], [0, 13, 300]]}).encode())
        self.obj = os.path.join(self.bake + ".work", "kh2", "kh2_sixth", "original", "obj", "W_EX010.mset")
        put(self.obj, bar([(17, "A000", anb(40, [(33, 5, 8, [12, 2, 1])]))]))
        self.lim = os.path.join(self.bake + ".work", "kh2", "kh2_fifth", "original", *FILE.split("/"))

    def test_the_nine_more_hits(self):
        slots = {"a300": 0, NAME: SLOT}
        own = {"a300": [(5, 8, 12, 2, 25, 1)]}
        self.assertEqual(combatdata.more_windows(self.bake, "W_EX010", slots), own, "an extract from before the file")
        put(self.lim, limit_bar())
        self.assertEqual(combatdata.more_windows(self.bake, "W_EX010", slots), dict(own, **{NAME: [(20, 30, 12, 7, 25, 1), (60, 90, 13, 7, 300, 2)]}))
        self.assertEqual(combatdata.more_windows(self.bake, "W_EX010", {"a300": 0}), own, "a bake without the motion")
        self.assertEqual(combatdata.more_windows(self.bake, "W_EX010_KH1F", slots), {}, "a form has it not")

    ROW = {"name": "trinity_zz.252", "motion": "x", "frames": 90, "trails": [[0, 40], [60, 70]], "trail_hands": [[0, 40, 0], [60, 70, 0]], "triggers": [
        {"frame": 2, "kind": "sfx", "type": "play_sound", "se": 999077, "sounds": ["se/se999.win32.scd#77"]},
        {"frame": 3, "kind": "sfx", "type": "play_sound", "se": 500044, "sounds": ["se/se500.win32.scd#44"]},
        {"frame": 5, "kind": "voice", "type": "vsb_voice2", "vtbl": 4, "priority": 1, "choices": [{"vsb": 0, "weight": 9, "sound": "voice/us/battle/hb0_sora.win32.scd#0"}]},
        {"frame": 60, "kind": "fx", "type": "effect_caster", "fx": "lim_trinity_zz.7"}]}
    OLD = {"name": "trinity.253", "frames": 11, "triggers": [], "trails": [[1, 2]]}

    def recipe(self, *rows):
        own = {"4": {"name": "A000", "motion": "", "frames": 40, "triggers": [], "trails": [[3, 9]]}}
        # sora.7: a glow of the Drive Forms with a sound: the motion's own trigger 7 must not start it
        return {"actors": {"0": {"slots": own, "vtbl": {}, "hits": {}, "loops": {}}, "40": {"slots": {str(i): r for i, r in enumerate(rows)}}},
                "effects": {"sora.7": {"sounds": ["se/se000.win32.scd#1"], "wait": 0}}, "system": {}}

    def test_its_trail_windows(self):
        p = os.path.join(self.bake, "sounds", "kh2_sounds.kh.json")
        slots = {"a300": 4, NAME: SLOT}
        for rows, want in (((self.OLD,), {"a300": [[3, 9]]}), ((self.OLD, self.ROW), {"a300": [[3, 9]], NAME: [[0, 40], [60, 70]]})):
            put(p, json.dumps(self.recipe(*rows)).encode())
            self.assertEqual(combatdata.trails(p, slots), want)
        self.assertEqual(combatdata.trails(p, {"a300": 4}), {"a300": [[3, 9]]}, "a bake without the motion")
        self.assertEqual(combatdata.trails(p, slots, actor="40"), {}, "only Sora's own table")

    def test_its_sounds(self):
        table = {k: {"file": k.replace("#", "/") + ".wav", "volume": 1.0} for k in ("se/se999.win32.scd#77", "se/se500.win32.scd#44", "voice/us/battle/hb0_sora.win32.scd#0")}
        slots = {"a300": 4, NAME: SLOT}
        old = sounddata.build_sounds(self.recipe(self.OLD), table, slots, True)
        self.assertEqual(sorted(old["motions"]), ["a300"])
        r = self.recipe(self.OLD, self.ROW)
        before = json.dumps(r)
        new = sounddata.build_sounds(r, table, slots, True)
        self.assertEqual(json.dumps(r), before, "the recipe is only read")
        self.assertEqual(new["motions"].pop(NAME), {"len": 90, "trig": [
            {"f": 2, "kind": "se", "key": "se/se999.win32.scd#77"}, {"f": 3, "kind": "se", "key": "se/se500.win32.scd#44"}, {"f": 5, "kind": "voice", "row": 4}]})
        self.assertEqual(new["motions"], old["motions"])
        self.assertEqual(sorted(new["files"]), sorted(table))
        self.assertEqual(new["vtbl"][4]["pri"], 1)
        r["actors"]["10"] = r["actors"]["0"]
        self.assertNotIn(NAME, sounddata.build_sounds(r, table, slots, True, actor="10")["motions"], "a form has it not")

    def test_its_clips_come_last(self):
        full = {k: {"file": k + ".wav"} for k in ("se/se999.win32.scd#77", "se/se500.win32.scd#44", "voice/us/battle/hb0_sora.win32.scd#0")}
        self.assertEqual(mine_sounds.trinity_wavs(self.recipe(self.OLD, self.ROW)["actors"], full), [k + ".wav" for k in full])
        del full["se/se500.win32.scd#44"]
        self.assertEqual(len(mine_sounds.trinity_wavs(self.recipe(self.ROW)["actors"], full)), 2, "a clip this KH2 source has not got gives nothing")
        self.assertEqual(mine_sounds.trinity_wavs({}, full), [])

    def test_the_log_does_not_call_it_a_change(self):
        self.assertEqual(combatdata.TRINITY_MOTIONS, (NAME,))
        self.assertEqual(combatdata.generic_report({"motion": {NAME: {"nograv": (0, 9)}}, "atkp": {}}, {}, new=combatdata.TRINITY_MOTIONS), [])


@unittest.skipUnless(REAL, "no bake with Trinity's motion (GMODSORA_BAKE)")
class Real(unittest.TestCase):
    """the tables against the player's own file"""
    def setUp(self):
        self.k = kb = msetraw._kh2bin()
        with open(os.path.join(KH2, "kh2_fifth", "original", *FILE.split("/")), "rb") as f:
            limi = next(e for t, _n, e in kb.bar(f.read()) if t == 20)
        subs = {}
        for _t, n, e in kb.bar(kb.bar(limi)[252][2]):
            if e:
                subs[n] = {t: b for t, _n, b in kb.bar(e)}
        self.len = kb.motion_info(subs["0010"][9])[0]
        self.body, self.blade = kb.triggers(subs["0010"][16]), kb.triggers(subs["0011"][16])
        self.slots = {n: s for n, s in gcompile.load_slots().items() if s in combatdata.skrm_slots(os.path.join(BAKE, "out", "sora_motion.bin"))}

    def test_ten_hits_and_the_trail(self):
        b = combatdata.build_blade(BAKE, self.slots, mset="W_EX010")[NAME]
        want = sorted((a, e, p[0], p[1]) for ty, a, e, p in self.blade[0] if ty in (10, 33))
        self.assertEqual([tuple(w[:4]) for w in b["win"]], want)
        self.assertEqual(len(want), 10)
        self.assertEqual([len(w) for w in b["win"]], [5] + [6] * 9)
        self.assertTrue(all(w[4] > 0 for w in b["win"]))
        self.assertEqual(b["trail"], [[a, e] for ty, a, e, _p in self.blade[0] if ty == 12])
        self.assertEqual(len(b["seg"]), self.len + 1)

    def test_the_motion(self):
        m = combatdata.build_combat(BAKE, self.slots)["motion"][NAME]
        free = next(a for ty, a, _b, _p in self.body[0] if ty == 2)
        self.assertEqual((m["frames"], m["free_from"], m["nograv"][0]), (self.len, free, 0))

    def test_the_sounds(self):
        rp, tp = (os.path.join(BAKE, "sounds", n) for n in ("sounds_recipe.json", "kh2_sounds.kh.json"))
        with open(rp, encoding="utf-8") as f, open(tp, encoding="utf-8") as g:
            recipe, table = json.load(f), json.load(g)["sounds"]
        s = sounddata.build_sounds(recipe, table, self.slots, True)
        got = s["motions"][NAME]["trig"]
        self.assertEqual(sorted((t["f"], t["row"]) for t in got if t["kind"] == "voice"), sorted((f, p[0]) for ty, f, p in self.body[1] if ty == 14))
        want = sorted((f, "se/se%03d.win32.scd#%d" % tuple(p[:2])) for r in (self.body, self.blade) for ty, f, p in r[1] if ty == 8)
        self.assertEqual(sorted((t["f"], t["key"]) for t in got if t["kind"] == "se"), want)
        self.assertEqual([k for _f, k in want if k not in s["files"]], [])
        atkp = combatdata.build_combat(BAKE, self.slots)["atkp"]   # what each hit sounds like
        for w in combatdata.build_blade(BAKE, self.slots, mset="W_EX010")[NAME]["win"]:
            self.assertIn(atkp[w[2]]["sound"] - 500000, s["hit"])


if __name__ == "__main__":
    unittest.main()
