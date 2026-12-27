"""Trails whose ages a PC recording lost (gmod/fxtrail.py): made-up effect files only, no KH2 bytes."""
import os
import struct
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_gmod_ppp as made  # noqa: E402
import test_gmod_ppprec as disc  # noqa: E402
from gmod import fxdata, fxtrail, ppp, ppprec  # noqa: E402

PLAY = ppp.Player.frame
NAMES = ["made.21", "made.22~6"]


def changed(col, by, first=0, play=PLAY):
    """a Player.frame (over `play`) whose rows have `by` in / added to one column from frame `first` on; 8 = the age (set), 0 = x (added)"""
    count = {}

    def frame(player):
        f, n = play(player), count.get(id(player), 0)
        count[id(player)] = n + 1
        keep.append(player)      # (its id stays its own)
        for _s, rows in f or [] if n >= first else []:
            rows[:, col] = by if col == 8 else rows[:, col] + by
        return f
    keep = []
    return frame


class Repair(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.kh2 = t.name
        for rel, raw in (("obj/made", disc.effects(textures=[made.texture()])), (ppprec.COMMON, made.dpd([]))):
            p = os.path.join(t.name, "kh2_first", "original", *rel.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(raw)
        binp = os.path.join(t.name, "a.bin")      # the "PC recording": every age is 0
        ppprec.record(t.name, binp, binp + ".json", {"made": "obj/made"}, {"elements": {"made": [21, 22]}, "tails": {"made.22": [6]}}, jobs=1, log=lambda s: None)
        self.src = fxdata.Phf2(binp)
        self.rows = {n: {"file": "obj/made"} for n in self.src.effects}

    def run_it(self, frame=PLAY, trails=frozenset(range(256)), names=NAMES, rows=None, kh2=None):
        lines = []
        with mock.patch.object(ppp.Player, "frame", frame), mock.patch.object(fxtrail, "TRAILS", trails):
            fxtrail.repair(self.src, kh2 or self.kh2, self.rows if rows is None else rows, names, jobs=1, log=lines.append)
        return lines

    def ages(self, name):
        return {v[8] for f in self.src.frames(name) for _b, vs in f for v in vs}

    def test_lost_ages_come_back(self):
        """equal in everything but ages the recording has as 0: our player's ages, all else as it was; no list names them"""
        before = {n: self.src.frames(n) for n in NAMES}
        clamps = {n: self.src.clamps(n) for n in NAMES}
        lines = self.run_it(changed(8, 3))
        self.assertEqual(set(self.src.own), set(NAMES))
        for n in NAMES:
            self.assertEqual(self.ages(n), {3})
            self.assertEqual([[(b, [v[:8] + (0,) + v[9:] for v in vs]) for b, vs in f] for f in self.src.frames(n)], before[n])
            self.assertEqual(self.src.clamps(n), clamps[n])
        self.assertEqual(len(lines), 1, lines)
        self.assertNotIn("WARNING", lines[0])
        self.assertIn("made.21, made.22~6", lines[0])

    def test_one_that_has_its_ages_is_not_touched(self):
        self.assertEqual((self.run_it(), self.src.own), ([], {}))

    def test_one_without_a_trail_is_not_even_played(self):
        def never(player):
            raise AssertionError("played")
        self.assertEqual((self.run_it(never, trails=frozenset()), self.src.own), ([], {}))

    def test_one_that_does_not_fit_stays(self):
        """another place in one late frame is enough: a line, the recording's own frames"""
        lines = self.run_it(changed(8, 3, play=changed(0, 0.5, first=3)), names=["made.21"])
        self.assertEqual((self.src.own, self.ages("made.21")), ({}, {0}))
        self.assertEqual(len(lines), 1, lines)
        self.assertRegex(lines[0], "WARNING fx: made.21 stays as in the recording.*frame 3: place")

    def test_one_that_does_not_fit_and_lost_nothing_says_nothing(self):
        self.assertEqual((self.run_it(changed(0, 0.5)), self.src.own), ([], {}))

    def test_a_shorter_play_stays(self):
        count = []

        def short(player):
            count.append(1)
            return None if len(count) > 4 else changed(8, 3)(player)
        lines = self.run_it(short, names=["made.21"])
        self.assertEqual((self.src.own, len(lines)), ({}, 1), lines)
        self.assertRegex(lines[0], "WARNING .*made.21.*ends")

    def test_the_file_that_is_not_there_or_broken(self):
        with tempfile.TemporaryDirectory() as t:
            lines = self.run_it(changed(8, 3), kh2=t)
            self.assertEqual((self.src.own, len(lines)), ({}, 1), lines)
            self.assertIn("obj/made", lines[0])

        def broken(player):
            raise TypeError("not a kind our player knows")
        lines = self.run_it(broken)
        self.assertEqual((self.src.own, len(lines)), ({}, 2), lines)
        self.assertEqual((self.run_it(changed(8, 3), rows={}), self.src.own), ([], {}), "a recording without its .json: nothing to go by")

    def test_a_bad_one_costs_only_itself(self):
        """the good one beside it is repaired: the file is read once, each element of it stands alone"""
        effect = ppp.Pax.effect

        def bad(pax, ident):
            if ident == 22:
                raise struct.error("a program our player cannot read")
            return effect(pax, ident)
        with mock.patch.object(ppp.Pax, "effect", bad):
            lines = self.run_it(changed(8, 3))
        self.assertEqual((set(self.src.own), len(lines)), ({"made.21"}, 2), lines)
        self.assertRegex(lines[0], "WARNING fx: made.22~6 stays as in the recording.*cannot read")

    def test_other_ages_or_no_width_get_a_line(self):
        """not repaired by the rule (roster `played` is for them), but said: ages that are there and wrong; a ribbon that is nowhere wide"""
        self.src.own.update({"made.21": self.body("made.21", 5)})
        want = {n: fxtrail.frames_of(self.src.own[n], self.src.effects[n][1], {}) for n in ("made.21",)}
        pax = ppp.Pax(disc.effects(textures=[made.texture()]))
        with mock.patch.object(ppp.Player, "frame", changed(8, 3)), self.assertRaisesRegex(ValueError, "ages are others.*frame 1: age"):
            fxtrail.ours("made.21", want["made.21"], pax, 21)
        pax = ppp.Pax(disc.still_ribbon())
        want = fxtrail.frames_of(ppprec.one(pax, {}, 21)[0], ppprec.one(pax, {}, 21)[1], {})
        with self.assertRaisesRegex(ValueError, "no width"):
            fxtrail.ours("made.21", want, pax, 21)
        wide = ppprec.one(pax, {}, 21, widths=True)
        self.assertIsNone(fxtrail.ours("made.21", fxtrail.frames_of(wide[0], wide[1], {}), pax, 21), "one that has all")

    def body(self, name, age):
        """an element's frames with every age = age"""
        real = disc.ppprec.one
        pax = ppp.Pax(disc.effects(textures=[made.texture()]))
        with mock.patch.object(ppp.Player, "frame", changed(8, age)):
            return real(pax, {ppp.tex_key(s[0]): 0 for f in ppp.play(disc.effects(textures=[made.texture()]), 21) for s, _r in f or []}, 21)[0]

    def test_one_already_ours_is_left_alone(self):
        self.src.own["made.21"] = "ours"      # a boss's row names it (roster `played`)
        self.run_it(changed(8, 3))
        self.assertEqual(self.src.own["made.21"], "ours")

    def test_a_draw_over_everything_or_another_clamp_does_not_fit(self):
        for bit in (ppp.OVER, ppp.CLAMP):
            def frame(player, bit=bit):
                return [((s[0], s[1], s[2] ^ bit) + tuple(s[3:]), rows) for s, rows in changed(8, 3)(player) or []] if not player.over else PLAY(player)
            lines = self.run_it(frame, names=["made.21"])
            self.assertEqual((self.src.own, len(lines)), ({}, 1), (bit, lines))


class LeftBehind(unittest.TestCase):
    """D-BOSS-271: a fountain of models whose pieces stay where they were born (PPP 208, key byte 0x106; Sephiroth's smoke). Its command is no
    trail's: the key says it"""

    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.kh2, self.raw = t.name, {}
        files = {ppprec.COMMON: made.dpd([])}
        with mock.patch.object(ppp, "play", lambda raw, *_a: raw):
            for n, kept in (("kept", 1), ("plain", 0)):
                files["obj/" + n] = self.raw[n] = made.Play().fountain_of_models(_106=kept)
        for rel, raw in files.items():
            p = os.path.join(t.name, "kh2_first", "original", *rel.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(raw)
        binp = os.path.join(t.name, "a.bin")
        with mock.patch.object(ppp.Player, "frame", changed(8, 0)):
            ppprec.record(t.name, binp, binp + ".json", {n: "obj/" + n for n in self.raw}, {"elements": {n: [21] for n in self.raw}, "tails": {}}, jobs=1, log=lambda s: None)
        self.src = fxdata.Phf2(binp)
        self.rows = {n: {"file": "obj/" + n.split(".")[0]} for n in self.src.effects}

    def mend(self, frame=PLAY):
        lines = []
        with mock.patch.object(ppp.Player, "frame", frame):
            fxtrail.repair(self.src, self.kh2, self.rows, ["kept.21", "plain.21"], jobs=1, log=lines.append)
        return lines

    def test_it_is_known_by_its_key(self):
        self.assertEqual([fxtrail.stays_behind(ppp.Pax(self.raw[n]).effect(21)) for n in ("kept", "plain")], [True, False])

    def test_its_ages_come_back(self):
        lines = self.mend()
        self.assertEqual((set(self.src.own), len(lines)), ({"kept.21"}, 1), lines)
        self.assertEqual({v[8] for f in self.src.frames("kept.21") for _b, vs in f for v in vs}, {0, 1, 2, 3, 4, 5})

    def test_one_that_does_not_fit_is_said(self):
        """also when no frame has as many corners as ours, which says nothing about a trail"""
        def more(player):
            f = PLAY(player)
            return f and [(s, ppp.np.concatenate([rows, rows[:3]])) for s, rows in f]
        for frame, why in ((changed(0, 0.5, first=3), "place"), (more, "count")):
            lines = self.mend(frame)
            self.assertEqual((self.src.own, len(lines)), ({}, 1), lines)
            self.assertRegex(lines[0], "WARNING fx: kept.21 stays as in the recording.*" + why)


class Processes(unittest.TestCase):
    """a real pool: a still ribbon as the PC's recorder writes it, ages 0 and no width"""

    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.kh2, raw = t.name, disc.still_ribbon()
        for rel, b in (("obj/made", raw), (ppprec.COMMON, made.dpd([]))):
            p = os.path.join(t.name, "kh2_first", "original", *rel.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(b)
        one, binp = ppprec.one, os.path.join(t.name, "a.bin")
        with mock.patch.object(ppprec, "one", lambda *a, widths=False, whole=False: one(*a)), mock.patch.object(ppp.Player, "frame", changed(8, 0)):
            ppprec.record(t.name, binp, binp + ".json", {"made": "obj/made"}, {"elements": {"made": [21]}, "tails": {"made.21": list(range(1, 9))}}, jobs=1, log=lambda s: None)
        self.src = fxdata.Phf2(binp)
        self.path = mock.patch.object(sys, "path", [os.path.dirname(os.path.dirname(os.path.abspath(fxtrail.__file__)))] + sys.path)

    def repair(self, jobs):
        lines, self.src.own = [], {}
        with self.path:
            fxtrail.repair(self.src, self.kh2, {n: {"file": "obj/made"} for n in self.src.effects}, list(self.src.effects), jobs=jobs, log=lines.append)
        return self.src.own, lines

    def test_several_give_the_same_as_one(self):
        self.assertGreater(len(self.src.effects), 8)
        one, two = self.repair(1), self.repair(2)
        self.assertEqual(one, two)
        self.assertIn("made.21", one[0])
        self.assertEqual([s for s in one[1] if "WARNING" in s], [])

    def test_a_pool_that_cannot_start_costs_the_trails_only(self):
        with mock.patch("multiprocessing.Pool", side_effect=OSError("no more processes")):
            own, lines = self.repair(2)
        self.assertEqual((own, len(lines)), ({}, len(self.src.effects)), lines)
        self.assertTrue(all("WARNING" in s and "no more processes" in s for s in lines), lines)


class InTheConvert(unittest.TestCase):
    """fxdata.build asks for every element of the packs; a disc build, whose frames are our player's already, does not"""

    def test_who_is_asked(self):
        import json
        import test_gmod_fxdata as t
        for source, asks in (("phf2write", 1), ("builder/gmod/ppprec.py", 0)):
            asked = []
            with tempfile.TemporaryDirectory() as d:
                bake = os.path.join(d, "bake")
                os.makedirs(os.path.join(bake, "fx"))
                t.write_phf2(os.path.join(bake, "fx", "kh2_fx.bin"), [t.tex4(), t.tex4((200, 100, 50, 255))], t.boss_effects(t.form_effects()))
                with open(os.path.join(bake, "fx", "kh2_fx.json"), "w") as f:
                    json.dump({"_meta": {"source": source}, "effects": {}}, f)
                with mock.patch.object(fxtrail, "repair", lambda src, kh2, rows, names, log: asked.append(set(names))):
                    fxdata.build(bake, os.path.join(d, "out"), os.path.join(d, "work"), kh2=d, log=lambda s: None)
            self.assertEqual(len(asked), asks, source)
            for names in asked:
                self.assertLessEqual({"valor.13", "bex390.72"}, names)


if __name__ == "__main__":
    unittest.main()
