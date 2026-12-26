"""Drive forms in the converter (GMODHearts drive task 2): the form list, the KH2 motion variant pick, gen/forms.lua.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_forms.py
Made-up inputs only (the bake-gated Valor numbers are in test_gmod_convert.py ValorBake).
"""
import os
import subprocess
import sys
import tempfile
import unittest

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
from gmod import forms  # noqa: E402

LUAJIT = next((p for p in (os.path.join(BUILDER, "..", "tools", "luajit", "bin", "luajit.exe"),
                           os.path.join(devpaths.ROOT, "tools", "luajit", "bin", "luajit.exe")) if os.path.isfile(p)), None)


class PickSlots(unittest.TestCase):
    NAMES = {"idle": 2, "walk": 7, "run": 11, "bidle": 0, "a300": 604, "roll": 838}

    def test_pick_slots(self):
        present = {0, 4, 8, 14, 18, 22, 604}
        self.assertEqual(forms.pick_slots(self.NAMES, present),
                         {"idle": 0, "walk": 4, "run": 8, "bidle": 0, "a300": 604})

    def test_pick_slots_exact(self):
        """a name whose own slot exists keeps it, even when the row's other variants exist too"""
        self.assertEqual(forms.pick_slots({"idle": 2, "walk": 7}, {0, 1, 2, 3, 4, 5, 6, 7}), {"idle": 2, "walk": 7})

    def test_variant_rows(self):   # EXE (via Dusklight kh2keyblade.hpp:41-45)
        self.assertEqual(forms.VARIANT_ROWS, {0: (0, 1, 3, 2), 1: (1, 0, 2, 3), 2: (2, 3, 1, 0), 3: (3, 2, 0, 1)})
        self.assertEqual(forms.pick_slots({"x": 5}, {6, 4}), {"x": 4})    # v 1: 5, 4, 6, 7
        self.assertEqual(forms.pick_slots({"x": 10}, {8, 9}), {"x": 9})   # v 2: 10, 11, 9, 8

    def test_split_present(self):
        kept, missing = forms.split_present({"idle": 2, "entry": 215, "hjump": 806}, {2, 806})
        self.assertEqual(kept, {"idle": 2, "hjump": 806})
        self.assertEqual(missing, ["entry"])


class FormsLua(unittest.TestCase):
    SKRM = {604: {"frames": 64, "loop": 0, "bits": [], "ft": []}, 0: {"frames": 300, "loop": 0, "bits": [], "ft": []},
            806: {"frames": 64, "loop": 12, "bits": [], "ft": []}}

    def table(self):
        return {"valor": forms.form_row(self.SKRM, {"a300": 604, "idle": 0, "bidle": 0, "hjump": 806})}

    def test_form_row(self):
        r = self.table()["valor"]
        self.assertEqual(r["hjump"], 806)
        self.assertEqual(r["seq"]["a300"], {"frames": 64, "loop": 0})
        self.assertEqual(r["seq"]["hjump"], {"frames": 64, "loop": 12})
        self.assertEqual(sorted(r["seq"]), ["a300", "bidle", "hjump", "idle"])
        self.assertNotIn("hjump", forms.form_row(self.SKRM, {"a300": 604}))

    def test_forms_lua(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "forms.lua")
            forms.write_lua(self.table(), p)
            txt = open(p, encoding="ascii").read()
            self.assertTrue(txt.startswith("-- GENERATED"))
            self.assertNotIn("nil", txt)
            self.assertIn('valor={["hjump"]=806,["seq"]={', txt)
            self.assertIn('["a300"]={["frames"]=64,["loop"]=0}', txt)
            if LUAJIT is None:
                self.skipTest("no luajit (tools/Get-LuaJit.ps1): text checked only")
            code = (f"local t = dofile([[{p}]]); assert(t.valor.seq.a300.frames == 64); assert(t.valor.hjump == 806); "
                    "assert(t.valor.seq.idle.frames == 300); io.write('ok')")
            r = subprocess.run([LUAJIT, "-e", code], capture_output=True, text=True)
            self.assertEqual((r.returncode, r.stdout), (0, "ok"), r.stderr)


class FormList(unittest.TestCase):
    def test_forms_valor(self):
        v = forms.FORMS["valor"]
        self.assertEqual(v["model"], "forms/valor_model.bin")
        self.assertEqual(v["pose"], "forms/valor_pose.bin")
        self.assertEqual(v["motion"], "forms/valor_motion.bin")
        self.assertEqual(v["hits"], ("forms/valor_hits_r.bin", "forms/valor_hits_l.bin"))
        self.assertEqual(v["body"], "valor")

    def test_master_row(self):   # master task 3: Master = recipe actor "13" (DATA recipe), body windows in the right hit file
        m = forms.FORMS["master"]
        self.assertEqual((m["model"], m["pose"], m["motion"]),
                         ("forms/master_model.bin", "forms/master_pose.bin", "forms/master_motion.bin"))
        self.assertEqual(m["hits"], ("forms/master_hits_r.bin", "forms/master_hits_l.bin"))
        self.assertEqual((m["body"], m["actor"]), ("master", "13"))
        self.assertTrue(m["body_win"])
        self.assertFalse(forms.FORMS["valor"].get("body_win"))
        from gmod import kbshared
        self.assertEqual(kbshared.BODIES["master"], ("r", "l"))   # keyblades task 10: shared kb/<set>_master_<hand>

    def test_wisdom_row(self):   # wisdom task 3: one Keyblade, no hit file, recipe actor "11"; its failure never stops a convert
        w = forms.FORMS["wisdom"]
        self.assertEqual((w["model"], w["pose"], w["motion"]),
                         ("forms/wisdom_model.bin", "forms/wisdom_pose.bin", "forms/wisdom_motion.bin"))
        self.assertEqual((w["hits"], w["body"], w["actor"], w["chains"]), ((), "wisdom", "11", ("r",)))
        self.assertTrue(w["shoots"] and w["optional"])
        self.assertFalse([n for n in ("valor", "master") if forms.FORMS[n].get("optional") or forms.FORMS[n].get("shoots")])
        from gmod import kbshared
        self.assertEqual(kbshared.BODIES["wisdom"], ("r",))   # keyblades task 10: kb/<set>_wisdom_r only
        self.assertEqual(forms.form_files("wisdom"), [os.path.join("out", w["model"]), os.path.join("out", w["pose"]),
                                                      os.path.join("out", w["motion"]), os.path.join("params", "body_wisdom.json")])
        self.assertEqual((forms.n_chains("wisdom"), forms.n_chains("valor"), forms.n_chains("master")), (1, 2, 2))

    def test_final_row(self):   # final task 2: two Keyblades, body windows, ranges 41 / 42; its failure never stops a convert
        from gmod import compile as gcompile
        w = forms.FORMS["final"]
        self.assertEqual((w["hits"], w["body"], w["actor"]), (("forms/final_hits_r.bin", "forms/final_hits_l.bin"), "final", "14"))
        self.assertTrue(w["body_win"] and w["optional"])
        from gmod import kbshared
        self.assertEqual((kbshared.BODIES["final"], forms.n_chains("final")), (("r", "l"), 2))   # kb/<set>_final_<hand>
        slots = gcompile.load_slots()
        self.assertEqual([slots[n] for n in ("glide", "glide_l", "glide_r", "hover")], [822, 826, 830, 834])
        p = forms.pick_slots(slots, {0, 4, 8, 12, 16, 20, 160, 215, 604, 820, 824, 828, 832})
        self.assertEqual({n: p.get(n) for n in ("jump", "airrecover", "glide", "glide_l", "glide_r", "hover")},
                         {"jump": 12, "airrecover": 160, "glide": 820, "glide_l": 824, "glide_r": 828, "hover": 832})

    def test_anti_row(self):   # anti task 2: no Keyblade in either hand, an unused chain in the model, two names of his own
        from gmod import compile as gcompile
        from gmod import combatdata, kbshared
        w = forms.FORMS["anti"]
        self.assertEqual((w["hits"], w["body"], w["actor"], w["chains"], w["spare_chains"]), ((), "anti", "15", (), 1))
        self.assertTrue(w["optional"])
        self.assertEqual((kbshared.BODIES["anti"], forms.n_chains("anti")), ((), 0))
        self.assertIn(os.path.join("out", "forms/anti_bodyvol.json"), forms.form_files("anti"))
        self.assertEqual({n: combatdata.motion_name(s // 4) for n, s in w["slots"].items()}, {"a310": "a310", "a322": "a322"})
        base = gcompile.load_slots()
        self.assertEqual({n for n in w["slots"] if n in base}, {"a310"}, "a322 is only his; a310 is base Sora's Upper Slash too (abilities_c)")
        self.assertEqual(base["a310"], w["slots"]["a310"], "the same slot")
        # DATA P_EX100_HTLF.mset's slots (test_anti_data): variant 0 for jump / fall / land / Recovery, no roll, High Jump, wall, large damage
        have = {0, 4, 8, 12, 16, 20, 24, 28, 32, 40, 44, 48, 52, 56, 60, 66, 68, 74, 76, 160, 215, 556, 604, 608, 612, 616, 620, 644, 692, 724, 728, 732, 736}
        p = forms.pick_slots({**base, **w["slots"]}, have)
        self.assertEqual({n: p.get(n) for n in ("idle", "jump", "fall", "land", "airrecover", "a304", "a333", "a310", "a322", "entry", "blow_f_land")},
                         {"idle": 0, "jump": 12, "fall": 16, "land": 20, "airrecover": 160, "a304": 620, "a333": 736, "a310": 644, "a322": 692, "entry": 215, "blow_f_land": 68})
        for n in ("roll", "hjump", "drivein", "reflect", "wall", "qrun", "glide", "a334", "a340", "a160"):
            self.assertNotIn(n, p)

    def test_pick_slots_master(self):
        """slot 740 (KH2 motion 185, D332) = a334: every swing name follows the motion number (core/attack.lua motion_id);
        810 = a160. R4 slots; Master has no 838 (roll) / 806 (hjump)"""
        from gmod import compile as gcompile
        from gmod import combatdata
        p = forms.pick_slots(gcompile.load_slots(), {0, 4, 8, 14, 18, 22, 215, 724, 728, 732, 736, 740, 810})
        self.assertEqual({n: p.get(n) for n in ("a330", "a331", "a332", "a333", "a334", "a160", "entry")},
                         {"a330": 724, "a331": 728, "a332": 732, "a333": 736, "a334": 740, "a160": 810, "entry": 215})
        self.assertNotIn("hjump", p)
        self.assertNotIn("roll", p)
        self.assertEqual(combatdata.motion_name(740 // 4), "a334")

    def test_available(self):
        with tempfile.TemporaryDirectory() as bake:
            self.assertEqual(forms.available(bake), [])
            os.makedirs(os.path.join(bake, "out", "forms"))
            os.makedirs(os.path.join(bake, "params"))
            v = forms.FORMS["valor"]
            files = [v["model"], v["pose"], v["motion"], *v["hits"]]
            for rel in files:
                open(os.path.join(bake, "out", rel), "wb").close()
            self.assertEqual(forms.available(bake), [])   # params/body_valor.json missing
            open(os.path.join(bake, "params", "body_valor.json"), "w").close()
            self.assertEqual(forms.available(bake), ["valor"])
            os.remove(os.path.join(bake, "out", v["pose"]))
            self.assertEqual(forms.available(bake), [])


class Keyblades(unittest.TestCase):   # drive task 3: Valor's two Keyblades (spec decision 7, research R6)
    def test_table(self):
        """24 KH2 Keyblades, KB table order (Kairi KB_TAB = alt id order), set codes lower case (R9)"""
        self.assertEqual(len(forms.KEYBLADES), 24)
        self.assertEqual(forms.KEYBLADES[0], ("00", 0x29, "Kingdom Key"))
        self.assertEqual(forms.KEYBLADES[1], ("30", 0x1e0, "Star Seeker"))
        self.assertEqual(forms.KEYBLADES[-1], ("r0", 0x220, "Winner's Proof"))
        self.assertEqual(len({k[0] for k in forms.KEYBLADES}), 24)
        for st, _, _ in forms.KEYBLADES:
            self.assertEqual(st, st.lower())

    def test_parse_alts(self):
        self.assertEqual(forms.parse_alts("3=W_EX010_10,11=W_EX010_A0", {2: "W_EX010_30"}),
                         {2: "30", 3: "10", 11: "a0"})
        with self.assertRaises(SystemExit):
            forms.parse_alts("x=W_EX010_10", {})
        with self.assertRaises(SystemExit):   # our own Keyblade files (ours:) have no KH2 set
            forms.parse_alts("25=ours:sealing_blade.skkb", {})

    def test_chain_alts(self):
        """chain 2: alt_valor_left.txt + the bake's default (bakes.py form_env SORABAKE_KB2_ID / KB2_MDLX); chain 1 of
        Valor = alt 1 Kingdom Key only"""
        a = forms.chain_alts("l")
        self.assertEqual(a[1], "00")
        self.assertEqual(a[2], "30")
        self.assertEqual(len(a), 24)
        self.assertEqual(sorted(a.values()), sorted(k[0] for k in forms.KEYBLADES))

    def test_keyblade_rows(self):
        rows = forms.keyblade_rows(["a0", "30", "zz"])   # table order; an unknown set is left out
        self.assertEqual(rows, [{"set": "30", "item": 0x1e0, "name": "Star Seeker"},
                                {"set": "a0", "item": 0x1e9, "name": "Gull Wing"}])

    def test_trails_weapon(self):
        """combatdata.trails per hand: trail_hands rows of that weapon (0 = right / main chain, 1 = left)"""
        import json
        from gmod import combatdata
        d = tempfile.mkdtemp()
        p = os.path.join(d, "t.json")
        with open(p, "w") as f:
            json.dump({"actors": {"0": {"slots": {"604": {"trails": [[13, 23]], "trail_hands": [[13, 23, 0]]}}},
                                  "10": {"slots": {"604": {"trails": [[30, 40], [7, 20]],
                                                           "trail_hands": [[30, 40, 0], [7, 20, 1]]},
                                                   "732": {"trails": [[19, 29]], "trail_hands": [[19, 29, 1]]}}}}}, f)
        self.assertEqual(combatdata.trails(p, {"a300": 604}), {"a300": [[13, 23]]})
        self.assertEqual(combatdata.trails(p, {"a300": 604, "a332": 732}, actor="10", weapon=0), {"a300": [[30, 40]]})
        self.assertEqual(combatdata.trails(p, {"a300": 604, "a332": 732}, actor="10", weapon=1),
                         {"a300": [[7, 20]], "a332": [[19, 29]]})
        self.assertEqual(combatdata.trails(p, {"a300": 604}, actor="99"), {})


@unittest.skipUnless(os.path.isfile(os.path.join(devpaths.BAKE, "out", "forms", "valor_model.bin")), "no bake with forms")
class SameMesh(unittest.TestCase):
    def test_a_form_is_sora_in_other_pictures(self):
        """core/costume.lua OUTFITS puts a form's pictures on normal Sora's models"""
        import numpy as np
        from gmod import skrg

        def shape(path):
            m = skrg.read(os.path.join(devpaths.BAKE, "out", *path.split("/")))
            gs = [g for g in m.groups if not g.attr & skrg.ATTR_WEAPON]
            i = np.concatenate([m.idx[g.first:g.first + g.n] for g in gs])
            at = (np.cumsum(m.verts["n"]) - m.verts["n"])[i]
            return [(g.tex, g.attr, g.n) for g in gs], (m.verts["n"][i], m.verts["u"][i], m.verts["v"][i], m.infl["b"][at], m.infl["p"][at])
        groups, sora = shape("sora_model.bin")
        for name in forms.available(devpaths.BAKE):
            g, form = shape(forms.FORMS[name]["model"])
            self.assertEqual(g, groups, name)
            for a, b in zip(form, sora):
                np.testing.assert_array_equal(a, b, name)


class FormRoot(unittest.TestCase):   # anti task 6: the form's own root tracks, beside its combat rows
    def test_only_his_motions_and_every_axis(self):
        from gmod import compile as conv
        rm = {"a333": {"z": [0, 1.0], "x": [0, 0], "y": [0, 2.5], "yaw": [0, 0]}, "hjump": {"z": [0]}}
        self.assertEqual(conv.form_root(rm, {"a333": {}, "a300": {}}),
                         {"a333": {"z": {0: 0, 1: 1.0}, "x": {0: 0, 1: 0}, "y": {0: 0, 1: 2.5}, "yaw": {0: 0, 1: 0}}})


if __name__ == "__main__":
    unittest.main()
