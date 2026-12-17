"""Shared Keyblade animation model + mesh-only blades (keyblades task 2). Plans and QC text only: no bake, no studiomdl."""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))
from gmod import forms, kbshared, qc  # noqa: E402


class Plans(unittest.TestCase):
    def test_anim_plan_chain(self):
        p = kbshared.anim_plan("sora", "r")
        self.assertEqual((p["model"], p["root"], p["first"], p["prefix"], p["set"]), ("kb/anim_sora_r", 178, 228, "kb", "00"))
        self.assertEqual(kbshared.bone_names(p), ["b178"] + [f"kb{i:02d}" for i in range(12)])
        p = kbshared.anim_plan("valor", "l", "merge")
        self.assertEqual((p["model"], p["root"], p["first"]), ("kb/anim_valor_l", 86, 240))
        # the merge form: every hand's chain has the same names, so one mesh fits it (bonemerge goes by name)
        self.assertEqual(kbshared.bone_names(p), ["b086"] + [f"kb{i:02d}" for i in range(12)])
        self.assertEqual(kbshared.FORM, "include")   # the form kept (research section 11): the left chain stays kc00..
        self.assertEqual(kbshared.bone_names(kbshared.anim_plan("valor", "l")), ["b086"] + [f"kc{i:02d}" for i in range(12)])
        with self.assertRaises(KeyError):
            kbshared.anim_plan("nobody", "r")
        with self.assertRaises(KeyError):
            kbshared.anim_plan("sora", "l")   # base Sora has one Keyblade

    def test_kb_plan_shared(self):   # keyblades task 10: no <form>_kb_* model any more
        for hand, root, prefix in (("r", 178, "kb"), ("l", 86, "kc")):
            a, ms = kbshared.form_plans("valor", hand, ["00", "m0"])
            self.assertEqual((a["model"], a["root"]), (f"kb/anim_valor_{hand}", root))
            self.assertEqual([m["model"] for m in ms], [f"kb/00_valor_{hand}", f"kb/m0_valor_{hand}"])
            self.assertEqual(kbshared.bone_names(ms[1]), kbshared.bone_names(a))
            self.assertEqual(kbshared.bone_names(a)[1], prefix + "00")
            self.assertEqual({m["include"] for m in ms}, {f"kh2sora/kb/anim_valor_{hand}.mdl"})
            self.assertEqual([m["first"] for m in ms], [228, 228])   # the geometry comes from the base bake
        self.assertFalse(hasattr(forms, "kb_plan"))

    def test_chain_view(self):
        import numpy as np
        ref = np.arange(252)[:, None, None] * np.ones((252, 4, 4))
        r, s = kbshared.chain_view(ref, {"idle": ref[None]}, 240)
        self.assertEqual((r.shape[0], r[227, 0, 0], r[228, 0, 0], r[239, 0, 0]), (240, 227, 240, 251))
        self.assertEqual(s["idle"].shape[:2], (1, 240))

    def test_anim_plan_chain_include(self):
        p = kbshared.anim_plan("valor", "l", form="include")
        self.assertEqual(kbshared.bone_names(p), ["b086"] + [f"kc{i:02d}" for i in range(12)])

    def test_mesh_plan_paths(self):
        m = kbshared.mesh_plan("m0", "merge")
        self.assertEqual((m["model"], m["alt"], m["set"]), ("kb/m0", 21, "m0"))
        self.assertEqual(kbshared.bone_names(m), [f"kb{i:02d}" for i in range(12)])   # no hand bone: it serves every hand
        i = kbshared.mesh_plan("m0", "include")
        self.assertEqual(i["model"], "kb/m0_sora_r")
        self.assertEqual(kbshared.bone_names(i), ["b178"] + [f"kb{k:02d}" for k in range(12)])
        with self.assertRaises(KeyError):
            kbshared.mesh_plan("zz", "merge")
        with self.assertRaises(ValueError):
            kbshared.mesh_plan("m0", "glue")

    def test_mesh_plans_all(self):
        ps = kbshared.mesh_plans("merge")
        self.assertEqual([p["set"] for p in ps], [s for s, _, _ in forms.KEYBLADES])
        self.assertEqual([p["alt"] for p in ps], list(range(1, 25)))   # DATA alt_main.txt + the bake's default (id 1)
        self.assertEqual(len({p["model"] for p in ps}), 24)

    def test_mesh_plan_no_sequences(self):
        for form in ("merge", "include"):
            t = kbshared.mesh_qc(kbshared.mesh_plan("m0", form), "m0.smd")
            self.assertEqual(len(re.findall(r"^\$sequence ", t, re.M)), 1)
            self.assertNotIn("$animation", t)
            self.assertIn('$sequence "reference" "m0.smd"', t)
            self.assertEqual(t.count("$bonemerge "), 12 if form == "merge" else 13)

    def test_include_line(self):
        t = kbshared.mesh_qc(kbshared.mesh_plan("m0", "include"), "m0.smd")
        self.assertIn('$includemodel "kh2sora/kb/anim_sora_r.mdl"', t)
        self.assertNotIn("$includemodel", kbshared.mesh_qc(kbshared.mesh_plan("m0", "merge"), "m0.smd"))

    def test_anim_qc_is_the_parts_qc(self):
        """the animation model has every sequence exactly as the other parts (names, cuts and _b8 / _b16 fades)"""
        p = kbshared.anim_plan("sora", "r")
        seqs = [("idle", "anims/i.smd"), ("a300", "anims/a.smd")]
        t = kbshared.anim_qc(p, "x.smd", seqs)
        self.assertEqual(t, qc.text("kh2sora/kb/anim_sora_r.mdl", "x.smd", seqs, keep=kbshared.bone_names(p)))

    def test_texture_stems(self):
        self.assertEqual(kbshared.texture_stems("m0", [14, 9, 14]), {9: "kb_m0_t0", 14: "kb_m0_t1"})


if __name__ == "__main__":
    unittest.main()
