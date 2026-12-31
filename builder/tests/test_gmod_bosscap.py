"""plan 4 Task 7: a boss's capture motions as sequences of Sora's own models (builder/gmod/bosscap.py).

Made-up SKRP files and tables (no KH2 data). The bake: boss/<name>/capture_pose.bin = the boss's capture entries (DATA
B_EX390.mset 252..256 for Roxas) posed on Sora's skeleton (Build-KH2 step boss_<name>)."""
import json
import os
import shutil
import struct
import sys
import tempfile
import unittest

import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "builder"))
from gmod import bosscap, skrp  # noqa: E402


def skrp_bytes(slots, n_bones):
    """{slot: n poses} -> an SKRP v1 file whose pose p of bone b has translation (slot, p, b)"""
    head = struct.pack("<4I", skrp.MAGIC, 1, len(slots), n_bones)
    off = 16 + 8 * len(slots)
    dirs, body = b"", b""
    for s, n in slots.items():
        dirs += struct.pack("<HHI", s, n, off + len(body))
        for p in range(n):
            for b in range(n_bones):
                body += struct.pack("<12f", 1, 0, 0, 0, 1, 0, 0, 0, 1, s, p, b)
    return head + dirs + body


def bake(caps=None, pose=None, n_bones=5):
    d = tempfile.mkdtemp()
    b = os.path.join(d, "out", "boss", "roxas")
    os.makedirs(b)
    if caps is not None:
        with open(os.path.join(b, "roxas.json"), "w", encoding="utf-8") as f:
            json.dump({"captures": {str(s): {"len": n} for s, n in caps.items()}}, f)
    if pose is not None:
        with open(os.path.join(b, "capture_pose.bin"), "wb") as f:
            f.write(skrp_bytes(pose, n_bones))
    return d


class Sequences(unittest.TestCase):
    def run_it(self, d, n_bones=5, bosses=("roxas",)):
        lines = []
        return bosscap.sequences(d, n_bones, log=lines.append, bosses=bosses), lines

    def test_every_capture_slot(self):
        d = bake({253: 2, 252: 3}, {252: 4, 253: 3})
        seqs, lines = self.run_it(d)
        self.assertEqual(list(seqs), ["roxas_cap252", "roxas_cap253"])
        self.assertEqual(seqs["roxas_cap252"].shape, (4, 5, 4, 4))
        self.assertEqual(tuple(seqs["roxas_cap253"][2, 4, :3, 3]), (253, 2, 4))
        self.assertEqual([ln for ln in lines if "WARNING" in ln], [])

    def test_every_boss_of_the_roster(self):
        """Axel's come after Roxas'; a build without him costs only his"""
        self.assertEqual(tuple(bosscap.BOSSES), ("roxas", "axel", "sephiroth", "shadow", "dusk", "soldier", "neoshadow",
                                                   "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer",
                                                   "saix", "xaldin", "xigbar", "larxene"))
        d = bake({252: 3}, {252: 4})
        seqs, lines = self.run_it(d, bosses=bosscap.BOSSES)
        self.assertEqual((list(seqs), len([ln for ln in lines if ln.startswith("WARNING boss axel: ")])), (["roxas_cap252"], 1))
        shutil.copytree(os.path.join(d, "out", "boss", "roxas"), os.path.join(d, "out", "boss", "axel"))
        os.rename(os.path.join(d, "out", "boss", "axel", "roxas.json"), os.path.join(d, "out", "boss", "axel", "axel.json"))
        self.assertEqual(list(self.run_it(d, bosses=bosscap.BOSSES)[0]), ["roxas_cap252", "axel_cap252"])

    def test_a_kind_nobody_holds_sora_in(self):
        """the Shadow: his table names no capture, so nothing is missing: no line"""
        d = bake({252: 3}, {252: 4})
        p = os.path.join(d, "out", "boss", "roxas")
        os.remove(os.path.join(p, "capture_pose.bin"))
        with open(os.path.join(p, "roxas.json"), "w", encoding="utf-8") as f:
            f.write('{"captures": {}}')
        os.rename(os.path.join(p, "roxas.json"), os.path.join(p, "shadow.json"))
        os.rename(p, os.path.join(d, "out", "boss", "shadow"))
        self.assertEqual(self.run_it(d, bosses=("shadow",)), ({}, []))

    def test_name_rule(self):   # the server's name for it (core/bosscmd.lua BossCmd.hold_seq)
        self.assertEqual(bosscap.seq_name("roxas", 253), "roxas_cap253")

    def one_warning(self, d, n_bones=5):
        seqs, lines = self.run_it(d, n_bones)
        self.assertEqual(seqs, {})
        self.assertEqual(len(lines), 1, lines)
        self.assertRegex(lines[0], r"^WARNING boss roxas: ")
        return lines[0]

    def test_no_boss(self):
        self.one_warning(bake())

    def test_no_capture_pose(self):   # a bake made before plan 4 Task 7
        self.assertIn("capture_pose.bin", self.one_warning(bake({252: 3})))

    def test_other_skeleton(self):
        self.assertIn("bones", self.one_warning(bake({252: 3}, {252: 4}, n_bones=4)))

    def test_slot_missing(self):
        self.assertIn("253", self.one_warning(bake({252: 3, 253: 2}, {252: 4})))

    def test_added_after_soras_own(self):
        """Sora's own sequences keep their order and frames; the captures come after them"""
        seq = {"idle": np.zeros((2, 3, 4, 4)), "walk": np.ones((2, 3, 4, 4))}
        bosscap.add(seq, {"roxas_cap252": np.full((4, 3, 4, 4), 2.0)}, lambda m: m * 10)
        self.assertEqual(list(seq), ["idle", "walk", "roxas_cap252"])
        self.assertEqual(float(seq["walk"][0, 0, 0, 0]), 1.0)
        self.assertEqual(float(seq["roxas_cap252"][0, 0, 0, 0]), 20.0)

    def test_name_clash_refused(self):
        seq = {"roxas_cap252": np.zeros((1, 1, 4, 4))}
        with self.assertRaises(SystemExit):
            bosscap.add(seq, {"roxas_cap252": np.zeros((1, 1, 4, 4))}, lambda m: m)


def rot_z(deg, t=(0, 0, 0)):
    a = np.radians(deg)
    m = np.eye(4)
    m[:2, :2] = [[np.cos(a), -np.sin(a)], [np.sin(a), np.cos(a)]]
    m[:3, 3] = t
    return m


class FormBodies(unittest.TestCase):
    """task 10 fix 1: every model Sora can be in while held (each Drive form, Anti) gets the capture sequences. Small made-up
    skeleton: 6 body bones, chains of 2, right root 4, left root 2 (the real one: 228 / 12 / 178 / 86, forms.CHAINS)"""
    NB, CL = 6, 2
    CH = {"r": {"root": 4}, "l": {"root": 2}}

    def caps(self, poses=3):
        fr = np.zeros((poses, self.NB + self.CL, 4, 4))
        for p in range(poses):
            for b in range(self.NB + self.CL):
                fr[p, b] = rot_z(10 * p + b, (b, p, 7))
        return {"roxas_cap252": fr}

    def ref(self, n_chains):
        return np.stack([rot_z(3 * b, (100 + b, 2 * b, -b)) for b in range(self.NB + n_chains * self.CL)])

    def make(self, hands, spare=0):
        ref = self.ref(len(hands) + spare)
        out = bosscap.for_body(self.caps(), ref, hands, spare, n_body=self.NB, chain_len=self.CL, chains=self.CH)
        return out["roxas_cap252"], ref

    def rigid(self, out, ref, root, bones):
        cap = self.caps()["roxas_cap252"]
        for p in range(len(cap)):
            for b in bones:
                np.testing.assert_allclose(out[p, b], cap[p, root] @ np.linalg.inv(ref[root]) @ ref[b], atol=1e-9)

    def test_two_hands(self):   # Valor / Master / Final: body = the capture, right chain = the capture's Keyblade, left = held rigid
        out, ref = self.make(("r", "l"))
        cap = self.caps()["roxas_cap252"]
        self.assertEqual(out.shape, (3, self.NB + 2 * self.CL, 4, 4))
        np.testing.assert_allclose(out[:, :self.NB + self.CL], cap)
        self.rigid(out, ref, 2, range(self.NB + self.CL, self.NB + 2 * self.CL))

    def test_one_hand(self):   # Wisdom / Limit
        out, ref = self.make(("r",))
        np.testing.assert_allclose(out, self.caps()["roxas_cap252"])

    def test_anti_spare_chain(self):   # Anti: no Keyblade, one spare chain on the right hand that nothing draws
        out, ref = self.make((), spare=1)
        np.testing.assert_allclose(out[:, :self.NB], self.caps()["roxas_cap252"][:, :self.NB])
        self.rigid(out, ref, 4, range(self.NB, self.NB + self.CL))

    def test_no_caps(self):
        self.assertEqual(bosscap.for_body({}, self.ref(2), ("r", "l"), 0, n_body=self.NB, chain_len=self.CL, chains=self.CH), {})

    def test_real_layout_default(self):   # the defaults are the real skeleton's (forms.CHAINS, 228 body bones, 12 per chain)
        from gmod import forms
        import inspect
        d = inspect.signature(bosscap.for_body).parameters
        self.assertEqual((d["n_body"].default, d["chain_len"].default), (228, forms.CHAIN_LEN))
        self.assertIs(d["chains"].default, forms.CHAINS)


class Convert(unittest.TestCase):
    def test_build_adds_them(self):
        """compile.build puts them into seq_s before Sora's models and the Keyblade animation models are made"""
        with open(os.path.join(REPO, "builder", "gmod", "compile.py"), encoding="utf-8") as f:
            src = f.read()
        at = src.index("bosscap.add(seq_s, args.boss_caps")
        self.assertLess(src.index("seq_s = {name: source_mats"), at)
        self.assertLess(at, src.index("jobs = [prepare_models(args, \"sora\""))
        self.assertLess(at, src.index("if args.kb_spike:"))

    def test_forms_get_them(self):
        """task 10 fix 1: build_form adds the same captures (bosscap.for_body) to the form's seq_s before its body / part models
        and its Keyblade animation models are made (a held Valor fighter: PARTS no sequence roxas_cap254 on valor_body.mdl)"""
        with open(os.path.join(REPO, "builder", "gmod", "compile.py"), encoding="utf-8") as f:
            src = f.read()
        body = src[src.index("def build_form("):src.index("def compile_blades(")]
        at = body.index("bosscap.add(seq_s, bosscap.for_body(")
        self.assertLess(body.index("seq_s = {n: source_mats"), at)
        self.assertLess(at, body.index("blades = form_blades("))
        self.assertLess(at, body.index("jobs = [prepare_models(args, name"))
        self.assertIn("\"boss_caps\"", body)
        self.assertLess(src.index("args.boss_caps = "), src.index("made = try_form("))


if __name__ == "__main__":
    unittest.main()
