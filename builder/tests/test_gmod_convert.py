"""KH2 bake -> Source converter units (plan Task 7): pose locals, the bone split, the SMD writer, texture byte order.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_convert.py
Only made-up numbers here; test_split_limits reads the real skel.txt of the local bake and is skipped without it.
"""
import os
import shutil
import struct
import sys
import tempfile
import unittest

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
SKEL_TXT = os.path.join(devpaths.BAKE, "skel.txt")
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
from gmod import skel, smd, split, textures  # noqa: E402
from gmod import compile as gcompile  # noqa: E402


def rot(axis, a):
    c, s = np.cos(a), np.sin(a)
    m = np.eye(4)
    i, j = [(1, 2), (2, 0), (0, 1)][axis]
    m[i, i], m[i, j], m[j, i], m[j, j] = c, -s, s, c
    return m


def trans(x, y, z):
    m = np.eye(4)
    m[:3, 3] = (x, y, z)
    return m


class LocalPose(unittest.TestCase):
    def test_local_roundtrip(self):
        parents = [-1, 0, 1]
        model = np.array([trans(1, 2, 3) @ rot(2, 0.3),
                          trans(1, 2, 3) @ rot(2, 0.3) @ trans(0, 5, 0) @ rot(0, -0.7),
                          trans(1, 2, 3) @ rot(2, 0.3) @ trans(0, 5, 0) @ rot(0, -0.7) @ trans(0, 0, 4) @ rot(1, 1.1)])
        local = skel.to_local(model, parents)
        self.assertTrue(np.allclose(local[0], model[0], atol=1e-5))
        for b in (1, 2):
            self.assertTrue(np.allclose(model[parents[b]] @ local[b], model[b], atol=1e-5), b)
        # the production path: compile.frames_for (SMD pos + euler per node) chained back gives the model matrices
        fr = gcompile.frames_for(model[None], [0, 1, 2], parents)[0]
        acc = None
        for b, (pos, e) in enumerate(fr):
            m = np.eye(4)
            m[:3, :3], m[:3, 3] = smd.rot_from_euler(e), pos
            acc = m if acc is None else acc @ m
            self.assertTrue(np.allclose(acc, model[b], atol=1e-5), b)

    def test_axis_mapping(self):
        """KH2 +x left, +y up, +z forward -> Source +y left, +z up, +x forward; a rotation (no mirror)"""
        self.assertTrue(np.allclose(skel.points_to_source([1, 0, 0], 1), [0, 1, 0]))
        self.assertTrue(np.allclose(skel.points_to_source([0, 1, 0], 1), [0, 0, 1]))
        self.assertTrue(np.allclose(skel.points_to_source([0, 0, 1], 1), [1, 0, 0]))
        self.assertAlmostEqual(float(np.linalg.det(skel.KH2_TO_SOURCE)), 1.0)
        self.assertTrue(np.allclose(skel.points_to_source([0, 2.54, 0], 1 / 2.54), [0, 0, 1]))


class Split(unittest.TestCase):
    @unittest.skipUnless(os.path.isfile(SKEL_TXT), "no bake skel.txt (tools/Build-KH2.ps1)")
    def test_split_limits(self):
        sk = skel.read(SKEL_TXT)
        n = len(sk.parents)
        parts = split.plan(sk, max_bones=128)
        self.assertEqual(parts[0].name, "body")
        body = set(parts[0].bones)
        self.assertIn(178, body)   # the Keyblade's bone (Task 6 bake: weapon on 178)
        owned = []
        for p in parts:
            self.assertLessEqual(len(p.bones) + len(p.shared), 128, p.name)
            owned += p.bones
            self.assertFalse(set(p.bones) & set(p.shared), p.name)
        self.assertEqual(sorted(owned), list(range(n)))   # every bone owned exactly once
        self.assertEqual(parts[0].shared, [])
        for p in parts[1:]:
            anc = set()
            for b in p.bones:
                a = sk.parents[b]
                while a >= 0:
                    anc.add(a)
                    a = sk.parents[a]
            self.assertTrue(set(p.shared) <= body, p.name)
            self.assertTrue(set(p.shared) <= anc, p.name)


    def test_split_shares_cross_triangle_bones(self):
        """a part triangle that also uses a body bone off its ancestor chain shares that bone (and its chain)"""
        sk = skel.read(SKEL_TXT) if os.path.isfile(SKEL_TXT) else None
        if sk is None:
            self.skipTest("no bake skel.txt")
        coat = [b for b in split.plan(sk)[1:] if b.name == "coat"][0]
        self.assertNotIn(75, coat.shared)
        parts = split.plan(sk, tri_bones=[(75, coat.bones[0])])
        coat = [b for b in parts if b.name == "coat"][0]
        self.assertIn(75, coat.shared)
        self.assertIn(74, coat.shared)   # its parent too: the shared set stays a closed chain
        for b in coat.shared:
            self.assertTrue(sk.parents[b] < 0 or sk.parents[b] in coat.shared, b)
        self.assertEqual(split.assign(parts, [(75, coat.bones[0])]), [parts.index(coat)])


class Smd(unittest.TestCase):
    def test_smd_header(self):
        out = smd.write_text(["root"], [-1], [[(np.zeros(3), np.zeros(3))]], triangles=None)
        lines = [ln.strip() for ln in out.splitlines() if ln.strip()]
        self.assertEqual(lines[0], "version 1")
        self.assertEqual(lines[1], "nodes")
        self.assertEqual(lines[2], '0 "root" -1')
        self.assertEqual(lines[3], "end")
        self.assertEqual(lines[4], "skeleton")
        self.assertEqual(lines[5], "time 0")


    def test_euler_roundtrip(self):
        for e in ([0.3, -0.2, 1.1], [-2.5, 0.7, 3.0], [0.1, 1.2, -0.4]):
            r = smd.rot_from_euler(e)
            self.assertTrue(np.allclose(smd.rot_from_euler(smd.euler(r)), r, atol=1e-6), e)
        r = (rot(2, 0.4) @ rot(1, np.pi / 2) @ rot(0, 0.3))[:3, :3]   # gimbal
        self.assertTrue(np.allclose(smd.rot_from_euler(smd.euler(r)), r, atol=1e-6))


class Facing(unittest.TestCase):
    def test_face_compensates_studiomdl_z90(self):
        """KH2 front = +z (toes, skel.txt). to_source maps it to Source +x; FACE turns it to -y so studiomdl's default
        +90 deg z rotation of the SMDs brings it back to +x (a GMod model's front). Up stays +z."""
        p = gcompile.source_points(np.array([[0.0, 0.0, 1.0], [0.0, 1.0, 0.0]]), 2.0)
        self.assertTrue(np.allclose(p, [[0, -2, 0], [0, 0, 2]]), p)
        m = gcompile.source_mats(trans(0, 0, 1)[None], 2.0)[0]
        self.assertTrue(np.allclose(m[:3, 3], [0, -2, 0]), m)
        self.assertTrue(np.allclose(m[:3, :3], gcompile.FACE))   # the bones turn with the model


class Qc(unittest.TestCase):
    def test_sequences_and_blend_variants(self):
        from gmod import qc
        out = qc.text("kh2sora/x.mdl", "x.smd", [("idle", "a/idle.smd"), ("jump", "a/jump.smd")])
        lines = out.splitlines()
        self.assertIn('$animation "a_idle" "a/idle.smd" fps 60 loop', lines)
        self.assertIn('$animation "a_jump" "a/jump.smd" fps 60', lines)
        # the first sequence is the default: idle, a cut (snap)
        seqs = [ln for ln in lines if ln.startswith("$sequence")]
        self.assertTrue(seqs[0].startswith('$sequence "idle" "a_idle"'), seqs[0])
        self.assertIn("snap", seqs[0])
        # fade-in = KH2 blend frames / 60; fade-out >= every fade-in (Source fades min(prev fade-out, new fade-in))
        self.assertIn('$sequence "idle_b8" "a_idle" fadein 0.133333 fadeout 0.266667', lines)
        self.assertIn('$sequence "jump_b16" "a_jump" fadein 0.266667 fadeout 0.266667', lines)
        self.assertEqual(len(seqs), 6)


class ScaleKeys(unittest.TestCase):
    def test_ratio_in_source_axes(self):
        from gmod import scalekeys
        ref = np.eye(4)
        ref[:3, :3] = np.diag([1.0, 2.0, 1.0])            # KH2 bone: y axis scaled 2 in the reference pose
        f1 = rot(2, 0.5)
        f1[:3, :3] = f1[:3, :3] @ np.diag([1.0, 3.0, 0.5])  # rotated, y 3, z 0.5
        s = scalekeys.ratio(np.stack([ref, f1]), ref)
        self.assertTrue(np.allclose(s[0], 1.0))
        # KH2 (x, y, z) -> Source (z, x, y) axes (skel.KH2_TO_SOURCE): ratios y 1.5, z 0.5 -> Source (0.5, 1, 1.5)
        self.assertTrue(np.allclose(s[1], [0.5, 1.0, 1.5]), s[1])

    def test_lua_text(self):
        from gmod import scalekeys
        txt = scalekeys.lua_text({"idle": {"b007": np.array([[1, 1, 1], [0.5, 1, 2]])}})
        self.assertIn('["idle"]', txt)
        self.assertIn('["b007"]={1,1,1,0.5,1,2}', txt)
        self.assertTrue(txt.startswith("-- GENERATED"))


MOTION_BIN = os.path.join(devpaths.BAKE, "out", "sora_motion.bin")
PHASE2 = {"roll": 838, "flinch_f": 42, "flinch_f_low": 46, "flinch_b": 50, "flinch_b_low": 54, "airflinch_f": 58,
          "airflinch_b": 62, "blow_f": 66, "blow_f_land": 70, "blow_b": 74, "blow_b_land": 78}


class Phase2(unittest.TestCase):
    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_rootmotion_roll(self):
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())
        r = rm["roll"]
        self.assertEqual(len(r["z"]), 53)
        self.assertEqual(r["z"][0], 0.0)
        self.assertAlmostEqual(r["z"][1], 23.06, delta=0.01)
        self.assertAlmostEqual(r["z"][24], 438.42, delta=0.01)
        self.assertAlmostEqual(r["z"][52], 435.37, delta=0.01)
        self.assertTrue(all(v == 0 for v in r["x"] + r["y"]))
        self.assertNotIn("flinch_f", rm)   # no root track in the bake: not listed

    def test_write_lua_zero_based(self):
        import tempfile
        from gmod import rootmotion
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "rootmotion.lua")
            rootmotion.write_lua({"roll": {"z": [0.0, 1.5, 3.0], "x": [0.0] * 3, "y": [0.0] * 3}}, p)
            txt = open(p, encoding="ascii").read()
        self.assertTrue(txt.startswith("-- GENERATED"))
        self.assertIn('["roll"]={', txt)
        self.assertIn("z={[0]=0,1.5,3}", txt)

    def test_slots_phase2(self):
        slots = gcompile.load_slots()
        for name, n in PHASE2.items():
            self.assertEqual(slots.get(name), n, name)

    def test_qc_loops(self):
        from gmod import qc
        out = qc.text("kh2sora/x.mdl", "x.smd", [(n, f"a/{n}.smd") for n in ("idle", "blow_f", "blow_b", "roll")])
        lines = out.splitlines()
        self.assertIn('$animation "a_blow_f" "a/blow_f.smd" fps 60', lines)   # once-through (R2): looped in animpick.lua
        self.assertIn('$animation "a_blow_b" "a/blow_b.smd" fps 60', lines)
        self.assertIn('$animation "a_roll" "a/roll.smd" fps 60', lines)
        self.assertEqual(sum(" loop" in ln for ln in lines if ln.startswith("$animation")), 1)   # idle only

    def test_slots_battle_loops(self):   # s7 combo-smooth: KH2 battle mode loops, mset slot = motion x 4 + 0
        slots = gcompile.load_slots()
        self.assertEqual((slots.get("bidle"), slots.get("bwalk"), slots.get("brun")), (0, 4, 8))
        self.assertEqual(next(iter(slots)), "idle")   # the model's default sequence stays the field idle

    def test_qc_battle_loops(self):
        from gmod import qc
        out = qc.text("kh2sora/x.mdl", "x.smd", [(n, f"a/{n}.smd") for n in ("bidle", "bwalk", "brun", "a300")])
        lines = out.splitlines()
        for n in ("bidle", "bwalk", "brun"):
            self.assertIn(f'$animation "a_{n}" "a/{n}.smd" fps 60 loop', lines)
            self.assertIn(f'$sequence "{n}_b8" "a_{n}" fadein {8 / 60.0:.6f} fadeout {16 / 60.0:.6f}', lines)
        self.assertIn('$animation "a_a300" "a/a300.smd" fps 60', lines)

    @unittest.skipUnless(os.path.isfile(os.path.join(devpaths.BAKE, "out",
                                                     "sora_pose.bin")), "no bake (tools/Build-KH2.ps1)")
    def test_swings_start_end_on_battle_idle(self):   # s7: the evidence for the battle loops (DATA pose bake)
        from gmod import skrp
        pose = skrp.Pose(os.path.join(devpaths.BAKE, "out", "sora_pose.bin"))
        bidle = pose.slot(0)[0, :228, :3, 3]
        field = pose.slot(2)[0, :228, :3, 3]
        for s in (604, 608, 612, 616, 620):
            p = pose.slot(s)[:, :228, :3, 3]
            self.assertLess(np.linalg.norm(p[0] - bidle, axis=-1).mean(), 1.0, s)    # KH cm, mean over the body
            self.assertLess(np.linalg.norm(p[-1] - bidle, axis=-1).mean(), 1.0, s)
            self.assertGreater(np.linalg.norm(p[-1] - field, axis=-1).mean(), 20.0, s)


BAKE = devpaths.BAKE
HITS_BIN = os.path.join(BAKE, "out", "sora_hits.bin")
BODY_JSON = os.path.join(BAKE, "params", "body_sora.json")
ATKP_JSON = os.path.join(BAKE, "params", "atkp.json")
PHASE3 = {"a300": 604, "a301": 608, "a302": 612, "a303": 616, "a304": 620, "a330": 724, "a331": 728, "a332": 732,
          "a333": 736}
# aircombo2 task 5: the air ability swings (DATA 00battle ptya motion 191 / 192 / 194 / 196 -> mset slot = motion x 4)
AIR2 = {"a340": 764, "a341": 768, "a343": 776, "a345": 784}
GA = {"a311": 648, "a312": 652, "a313": 656, "a314": 660, "a318": 676}   # abilities_a task 6: DATA ptya motion x 4
HAVE_BAKE = all(os.path.isfile(p) for p in (MOTION_BIN, HITS_BIN, BODY_JSON, ATKP_JSON))


class GuardSeqs(unittest.TestCase):
    def test_slots_have_guard_reflect(self):   # guard plan task 2: Guard 692, Reflect 168
        slots = gcompile.load_slots()
        self.assertEqual(slots.get("guard"), 692)
        self.assertEqual(slots.get("reflect"), 168)

    def test_qc_guard_reflect_once_cut(self):
        from gmod import qc
        out = qc.text("kh2sora/x.mdl", "x.smd", [(n, f"a/{n}.smd") for n in ("idle", "guard", "reflect", "roll")])
        lines = out.splitlines()
        for n in ("guard", "reflect"):
            self.assertIn(f'$animation "a_{n}" "a/{n}.smd" fps 60', lines)   # once through, 60 fps
            self.assertIn(f'$sequence "{n}" "a_{n}" snap fadeout {qc.FADEOUT:.6f}', lines)   # cut
        self.assertEqual(sum(" loop" in ln for ln in lines if ln.startswith("$animation")), 1)

    def test_slots_have_airrecover(self):   # aerialrec plan task 1: A212 = slot 162
        self.assertEqual(gcompile.load_slots().get("airrecover"), 162)

    def test_qc_airrecover_once_cut(self):
        from gmod import qc
        out = qc.text("kh2sora/x.mdl", "x.smd", [(n, f"a/{n}.smd") for n in ("idle", "airrecover", "roll")])
        lines = out.splitlines()
        self.assertIn('$animation "a_airrecover" "a/airrecover.smd" fps 60', lines)
        self.assertIn(f'$sequence "airrecover" "a_airrecover" snap fadeout {qc.FADEOUT:.6f}', lines)
        self.assertEqual(sum(" loop" in ln for ln in lines if ln.startswith("$animation")), 1)

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_airrecover_no_root_motion(self):
        from gmod import rootmotion
        self.assertNotIn("airrecover", rootmotion.build(MOTION_BIN, gcompile.load_slots()))

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_no_root_motion(self):
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())
        for n in ("reflect",):   # (guard: a yaw-only row since aircombo1 task 4, test_root_yaw_only)
            self.assertNotIn(n, rm)

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_root_yaw_only(self):   # aircombo1 task 4: A332 / A333 / A322 Guard root yaw (DATA P_EX100.mset 732 / 736 / 692)
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())
        for n in ("a332", "a333", "guard"):
            self.assertTrue(n in rm, f"{n} has no root row")
            r = rm[n]
            self.assertEqual(max(abs(v) for v in r["z"] + r["x"] + r["y"]), 0, n)
            self.assertGreater(max(abs(v) for v in r["yaw"]), 0.01, n)
            self.assertEqual(r["yaw"][0], 0.0, n)
        for n in ("a330", "a331"):
            self.assertNotIn(n, rm, n)


SKKM = os.environ.get("GMODSORA_KH2MOT") or os.path.join(devpaths.ROOT, "build", "kh2mot", "sora_kh2mot.skkm")   # kit tool kh2mot on P_EX100 (Convert-Sora makes it)


class GuardPose(unittest.TestCase):
    def test_graft_synthetic(self):
        from gmod import kh2mot
        def mat(x):
            m = np.eye(4); m[0, 3] = x; return m
        bake = np.array([[mat(0), mat(1), mat(2)]])             # chain 0 <- 1 <- 2
        kh2 = np.array([[mat(0), mat(1), mat(2)]])
        kh2[0, 1] = mat(5)                                       # bone 1 differs in local
        kh2[0, 2] = mat(6)                                       # (bone 2's local stays 1)
        out, took = kh2mot.graft(bake, kh2, [-1, 0, 1])
        self.assertEqual(took[0], 1)
        self.assertAlmostEqual(out[0, 1][0, 3], 5.0)
        self.assertAlmostEqual(out[0, 2][0, 3], 6.0)             # child keeps its own local (1) under the moved parent
        same, t0 = kh2mot.graft(bake, bake.copy(), [-1, 0, 1])
        self.assertEqual(int(t0[0]), 0)
        self.assertTrue(np.array_equal(same, bake))

    @unittest.skipUnless(HAVE_BAKE and os.path.isfile(SKKM), "no bake / sora_kh2mot.skkm")
    def test_guard_reflect_bake_numbers(self):
        from gmod import kh2mot, skel, skrp, combatdata
        sk = skel.read(os.path.join(BAKE, "skel.txt"))
        pose = skrp.Pose(os.path.join(BAKE, "out", "sora_pose.bin"))
        parents = list(sk.parents) + [178] * (pose.n_bones - len(sk.parents))   # the Keyblade flat under b178 (compile.py)
        f = kh2mot.parse(SKKM)
        slots = gcompile.load_slots()
        # DATA lengths: poses = GFR + 1 (Dusklight guard.hpp 60 / 70, re-measured from our bake)
        self.assertEqual(pose.slot(slots["guard"]).shape[0], 61)
        self.assertEqual(pose.slot(slots["reflect"]).shape[0], 71)
        m = combatdata.build_combat(BAKE, slots)["motion"]
        self.assertEqual((m["guard"]["frames"], m["guard"]["free_from"]), (60, 52))
        self.assertEqual((m["reflect"]["frames"], m["reflect"]["free_from"]), (70, 40))
        # the left-arm difference Dusklight documents: palm (bone 85) up to 84.6 cm over GFR 4..59 (692), 42.6 cm over 32..55 (168)
        for name, gfr, palm in (("guard", (4, 59), 84.6), ("reflect", (32, 55), 42.6)):
            b = pose.slot(slots[name])
            o, took = kh2mot.graft(b, kh2mot.frames(f, slots[name]), parents)
            d = np.linalg.norm(o[:, 85, :3, 3] - b[:, 85, :3, 3], axis=1)
            self.assertAlmostEqual(float(d.max()), palm, delta=0.05, msg=name)
            moved = np.nonzero(d > 0.01)[0]
            self.assertEqual((int(moved[0]), int(moved[-1])), gfr, name)
            self.assertEqual(int(took.max()), 4)   # left arm chain 77-79 + 85
            self.assertLess(float(np.abs(o[:gfr[0]] - b[:gfr[0]]).max()), 0.02, name)   # before the switch: the bake (one reflect frame, 19, differs 0.015 cm on one bone)


def _mat(x):
    m = np.eye(4)
    m[0, 3] = x
    return m


def _write(p, b):
    with open(p, "wb") as f:
        f.write(b)


def _skkm_bytes(slots_frames, nb):
    """an SKKM v1 file: {slot: n frames} of identity rows"""
    import struct
    hdr = struct.pack("<IiII", 0x4D4B4B53, 1, len(slots_frames), nb)
    off = 16 + 8 * len(slots_frames)
    dirs, data = b"", b""
    for s, n in slots_frames.items():
        dirs += struct.pack("<HHI", s, n, off + len(data))
        data += np.tile(np.array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "<f4"), n * nb).tobytes()
    return hdr + dirs + data


class ArmPoses(unittest.TestCase):
    """guard plan task 2c: every slots.json motion with constraint switches takes KH2's own pose (kh2mot.apply)"""

    def test_switch_slots(self):
        from gmod import kh2mot
        # DATA: the 18 P_EX100 motions kh2mot.exe writes (switches turn a constraint away from its flag); same list as
        # Dusklight builder/sorabuild/dusk/kh2mot_list.txt, re-measured 2026-12-11 (kh2mot.exe on the Epic exe: "18 written")
        self.assertEqual(kh2mot.SWITCH_SLOTS, (30, 34, 58, 62, 168, 236, 244, 644, 656, 660, 668, 676, 684, 688, 692,
                                               724, 768, 784))

    def test_apply_synthetic(self):
        from gmod import kh2mot
        bake = np.array([[_mat(0), _mat(1), _mat(2)]] * 3)
        far = bake.copy()
        far[1:, 1] = [_mat(5), _mat(5)]                          # bone 1 local +4 cm on frames 1..2
        far[1:, 2] = [_mat(6), _mat(6)]                          # (bone 2 keeps its local)
        near = bake.copy()
        near[2, 1] = _mat(1.5)                                   # +0.5 cm: under MIN_CM
        nb, b = 3, None
        f = (nb, {7: (3, 0), 8: (3, 0)}, b)
        frames = {7: far, 8: near}
        orig = kh2mot.frames
        kh2mot.frames = lambda skkm, s: frames[s]
        try:
            out, info = kh2mot.apply(bake, f, 7, [-1, 0, 1], hand={"x": (1,)})
            self.assertTrue(info["grafted"])
            self.assertAlmostEqual(info["x"], 4.0)
            self.assertAlmostEqual(info["any"], 4.0)
            self.assertEqual(info["gfr"], (1, 2))
            self.assertEqual(info["bones"], 1)
            self.assertAlmostEqual(out[2, 2][0, 3], 6.0)
            out, info = kh2mot.apply(bake, f, 8, [-1, 0, 1], hand={"x": (1,)})
            self.assertFalse(info["grafted"])                    # moves less than MIN_CM: the bake stays
            self.assertAlmostEqual(info["any"], 0.5)
            self.assertIs(out, bake)
            out, info = kh2mot.apply(bake, f, 9, [-1, 0, 1])
            self.assertIsNone(info)                              # not in the file: no constraint switches
            self.assertIs(out, bake)
            with self.assertRaises(ValueError):
                kh2mot.apply(bake[:2], f, 7, [-1, 0, 1])        # frame count differs from the bake
        finally:
            kh2mot.frames = orig

    def test_make_runs_only_when_stale(self):
        import tempfile
        import time
        from gmod import kh2mot
        with tempfile.TemporaryDirectory() as d:
            ins = []
            for n in ("kh2mot.exe", "game.exe", "P_EX100.mdlx", "P_EX100.mset"):
                p = os.path.join(d, n)
                _write(p, b"x")
                ins.append(p)
            out = os.path.join(d, "build", "kh2mot", "sora_kh2mot.skkm")
            calls = []

            def good(cmd):
                calls.append(cmd)
                _write(cmd[-1], _skkm_bytes({s: 2 for s in kh2mot.SWITCH_SLOTS}, 228))
                return 0

            self.assertTrue(kh2mot.stale(out, ins))
            self.assertEqual(kh2mot.make(*ins, out, runner=good), "wrote")
            self.assertEqual(len(calls), 1)
            exe_copy = calls[0][0]
            self.assertEqual(os.path.dirname(exe_copy), os.path.join(os.path.dirname(out), "tool"))   # never run in the kit
            self.assertEqual(calls[0][1:], ins[1:] + [out + ".tmp"])
            self.assertFalse(kh2mot.stale(out, ins))
            self.assertEqual(kh2mot.make(*ins, out, runner=good), "up to date")
            self.assertEqual(len(calls), 1)
            t = time.time() + 5
            os.utime(ins[3], (t, t))                             # newer mset: run again
            self.assertTrue(kh2mot.stale(out, ins))
            self.assertEqual(kh2mot.make(*ins, out, runner=good), "wrote")
            self.assertEqual(len(calls), 2)

    def test_make_refuses_bad_output(self):
        import tempfile
        from gmod import kh2mot
        with tempfile.TemporaryDirectory() as d:
            ins = []
            for n in ("kh2mot.exe", "game.exe", "P_EX100.mdlx", "P_EX100.mset"):
                p = os.path.join(d, n)
                _write(p, b"x")
                ins.append(p)
            out = os.path.join(d, "o", "sora_kh2mot.skkm")

            def missing(cmd):   # one switch slot (724) not written
                _write(cmd[-1], _skkm_bytes({s: 2 for s in kh2mot.SWITCH_SLOTS if s != 724}, 228))
                return 0
            with self.assertRaisesRegex(RuntimeError, "724"):
                kh2mot.make(*ins, out, runner=missing)
            self.assertFalse(os.path.exists(out))
            self.assertFalse(os.path.exists(out + ".tmp"))
            with self.assertRaisesRegex(RuntimeError, "exit 3"):
                kh2mot.make(*ins, out, runner=lambda cmd: 3)
            self.assertFalse(os.path.exists(out))

    @unittest.skipUnless(HAVE_BAKE and os.path.isfile(SKKM), "no bake / sora_kh2mot.skkm")
    def test_per_slot_graft_numbers(self):
        """every slots.json motion: in the skkm (= has constraint switches) y/n; travel (KH cm, max over frames) of the
        left palm 85, left hand 86, right palm 177, right hand 178 (Keyblade mount), the Keyblade 228.., any body bone"""
        from gmod import kh2mot, skel, skrp
        sk = skel.read(os.path.join(BAKE, "skel.txt"))
        pose = skrp.Pose(os.path.join(BAKE, "out", "sora_pose.bin"))
        parents = list(sk.parents) + [178] * (pose.n_bones - len(sk.parents))
        f = kh2mot.parse(SKKM)
        slots = {n: s for n, s in gcompile.load_slots().items() if s in pose.dir}   # base has no `entry` (215)
        # name: (palm_l, hand_l, palm_r, hand_r, keyblade, any, gfr moved > 0.1 cm, bones that take KH2's local)
        # DATA P_EX100.mset through KH2's own motion code (kh2mot.exe), measured 2026-12-11
        want = {"airflinch_f": (0.00, 3.69, 0.00, 5.71, 24.23, 24.23, (24, 36), 2),
                "airflinch_b": (0.00, 3.69, 0.04, 5.75, 19.82, 20.14, (28, 36), 3),
                "guard": (84.59, 94.49, 0.00, 0.00, 0.00, 119.88, (4, 59), 4),
                "reflect": (42.59, 44.04, 0.00, 0.00, 0.00, 48.03, (32, 55), 4),
                "a330": (0.00, 0.00, 0.04, 6.96, 23.87, 24.34, (42, 60), 2),
                # aircombo2 task 5: DATA P_EX100.mset through kh2mot.exe, measured 2026-12-14 (research 2: palm_l ~71.4 / 69.9)
                "a341": (71.35, 78.01, 0.00, 0.00, 0.00, 92.49, (0, 72), 4),
                "a345": (69.91, 71.10, 0.00, 0.00, 0.00, 87.65, (0, 70), 4),
                # magic task 4: Blizzard on the ground / in the air, through kh2mot.exe, measured 2026-12-15
                "m059": (69.46, 70.37, 0.03, 0.03, 0.06, 84.40, (0, 72), 6),
                "m061": (0.00, 0.00, 0.03, 11.34, 63.82, 63.82, (0, 76), 2),
                # abilities_a task 6: DATA P_EX100.mset through kh2mot.exe, measured 2026-12-14 (a311 / a312: no switches)
                "a313": (86.84, 92.21, 0.05, 0.05, 28.32, 103.09, (0, 49), 5),
                "a314": (87.33, 93.65, 0.03, 0.03, 0.03, 113.12, (0, 21), 5),
                "a318": (40.24, 40.24, 0.03, 0.02, 0.08, 42.81, (26, 59), 5),
                # abilities_c: DATA P_EX100.mset through kh2mot.exe, measured 2026-12-16 (a342 / a346: no switches)
                "a310": (86.38, 94.66, 0.04, 0.04, 0.04, 116.53, (14, 63), 6),
                "a316": (0.00, 0.00, 81.91, 84.22, 91.77, 103.14, (0, 64), 4),
                "a320": (88.81, 96.85, 0.00, 0.00, 0.00, 122.12, (0, 55), 4),
                "a321": (80.86, 86.23, 0.05, 0.05, 0.06, 103.63, (0, 72), 6),
                # the ledge grab: DATA P_EX100.mset through kh2mot.exe, measured 2026-12-16
                "hang": (58.84, 63.03, 88.01, 92.58, 129.64, 129.64, (0, 190), 8),
                "climb": (87.28, 92.63, 86.96, 92.05, 139.39, 139.39, (0, 30), 8)}
        got = {}
        for name, s in slots.items():
            b = pose.slot(s)
            o, info = kh2mot.apply(b, f, s, parents)
            if info is None:
                self.assertIs(o, b, name)
                continue
            got[name] = info
            self.assertTrue(info["grafted"], name)
            w = want[name]
            for k, v in zip(("palm_l", "hand_l", "palm_r", "hand_r", "keyblade", "any"), w[:6]):
                self.assertAlmostEqual(info[k], v, delta=0.05, msg=f"{name} {k}")
            self.assertEqual(info["gfr"], w[6], name)
            self.assertEqual(info["bones"], w[7], name)
            if w[6][0] > 0:   # a341 / a345 switch at GFR 0: no frame before it
                self.assertLess(float(np.abs(o[:w[6][0]] - b[:w[6][0]]).max()), 0.1, name)   # before the switch: the bake
        self.assertEqual(sorted(got), sorted(want))   # the other 33 slots (attacks a300-a304 / a331-a333 / a340 / a343 incl.): no switches


class Phase3(unittest.TestCase):
    def test_slots_phase3(self):
        slots = gcompile.load_slots()
        for name, n in PHASE3.items():
            self.assertEqual(slots.get(name), n, name)

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_root_attacks(self):
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())   # Ref 29
        self.assertAlmostEqual(rm["a300"]["z"][48], 150.0, delta=0.1)
        self.assertAlmostEqual(rm["a300"]["z"][28], 94.3, delta=0.1)
        self.assertAlmostEqual(rm["a302"]["z"][32], 219.8, delta=0.1)
        self.assertAlmostEqual(rm["a302"]["z"][48], 264.4, delta=0.1)
        self.assertAlmostEqual(rm["a303"]["z"][80], 145.3, delta=0.1)
        self.assertAlmostEqual(rm["a303"]["yaw"][80], -2 * np.pi, delta=0.01)
        self.assertAlmostEqual(rm["a304"]["z"][64], 157.1, delta=0.1)
        self.assertNotIn("a330", rm)
        self.assertEqual(len(rm["a300"]["yaw"]), 49)

    def test_write_lua_yaw(self):
        import tempfile
        from gmod import rootmotion
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "r.lua")
            rootmotion.write_lua({"a303": {"z": [0.0, 1.0], "x": [0.0] * 2, "y": [0.0] * 2, "yaw": [0.0, -6.2832]}}, p)
            txt = open(p, encoding="ascii").read()
        self.assertIn("yaw={[0]=0,-6.2832}", txt)

    def test_the_hit_line_follows_the_drawn_hand(self):   # D-HIT-1: a constraint pose's blade segments turn with KH2's hand
        from gmod import combatdata
        old = np.tile(np.eye(4), (4, 3, 1, 1))
        old[:, 2, :3, 3] = (10.0, 100.0, 0.0)
        new = old.copy()
        new[1, 2, :3, :3] = [[0, 0, 1], [0, 1, 0], [-1, 0, 0]]   # a quarter turn round the hand
        new[2, 2, :3, 3] = (10.0, 100.1, 0.0)                     # noise between the two evaluators
        new[3, 2, :3, 3] = (30.0, 100.0, 0.0)
        seg = [(10.0, 100.0, 0.0, 60.0, 100.0, 0.0)] * 4
        out = combatdata.follow(seg, old, new, 2)
        self.assertEqual(sorted(out), [1, 3])
        np.testing.assert_allclose(out[1], (10, 100, 0, 10, 100, -50), atol=1e-9)
        np.testing.assert_allclose(out[3], (30, 100, 0, 80, 100, 0), atol=1e-9)
        self.assertEqual(combatdata.follow(seg, old, new, 2, skip={1, 3}), {})   # a body shape's GFR: not the hand's
        t, lines = {"x": {"win": [(0, 4, 7, 1, 10)], "seg": list(seg)}, "y": {"win": [(0, 4, 7, 1, 10)], "seg": list(seg)}}, []
        got = combatdata.follow_windows(t, {"x": 8, "y": 12}, lambda n, s: (old, new) if s == 8 else None, 2, {}, lines.append)
        self.assertEqual((t["x"]["seg"], t["y"]["seg"]), (seg, seg))   # the shared table stays plain: the same from the PC and the disc
        self.assertEqual(got, {"x": {1: (10, 100, 0, 10, 100, -50), 3: (30, 100, 0, 80, 100, 0)}})
        self.assertEqual(len(lines), 1)
        self.assertIn("in 2 of 4 GFR: grip up to 20.0", lines[0])

    def test_hitlines_file(self):   # only the hands that have a moved GFR; nothing = no file, a stale one goes
        from gmod import combatdata
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "hitlines.lua")
            combatdata.write_hitlines({"sora": {"a313": {10: (1.0, 2.0, 3.0, 4.0, 5.0, 6.5)}}, "valor_r": {}}, d)
            txt = open(p, encoding="ascii").read()
            self.assertIn("sora={a313={[10]={1,2,3,4,5,6.5}}},", txt.replace('["a313"]', "a313"))
            self.assertNotIn("valor_r", txt)
            combatdata.write_hitlines({"sora": {}}, d)
            self.assertFalse(os.path.isfile(p))

    def test_body_frames_of_a_hits_file(self):   # SKRH: pad[0] > 0 = a body window, its end included
        from gmod import combatdata
        win = struct.pack("<6H4B", 5, 8, 1, 18, 250, 1, 9, 3, 175, 0) + struct.pack("<6H4B", 20, 30, 1, 1, 10, 1, 0, 0, 0, 0)
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "h.bin")
            with open(p, "wb") as f:
                f.write(struct.pack("<4I", 0x48524B53, 1, 1, 0) + struct.pack("<4H2I", 668, 2, 0, 0, 32, 64) + win)
            self.assertEqual(combatdata.body_frames(p), {668: {5, 6, 7, 8}})

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_combat_ranges(self):   # Ref 29
        from gmod import combatdata
        m = combatdata.build_combat(BAKE, gcompile.load_slots())["motion"]
        self.assertEqual(m["a300"]["frames"], 48)
        self.assertEqual(m["a300"]["combo_from"], 23)
        self.assertEqual(m["a300"]["rc"], [(8, 47)])
        self.assertEqual(m["a300"]["turn"], [(0, 12, 15)])
        self.assertEqual(m["a300"]["cmdlock"], 8)
        self.assertNotIn("free_from", m["a300"])
        self.assertEqual(m["a302"]["turn"], [(0, 12, 15), (32, 44, 15)])
        self.assertEqual(m["a303"]["fin"], (35, 64))
        self.assertEqual(m["a303"]["nofall"], (0, 38))
        self.assertEqual(m["a304"]["turn"], [(0, 4, 45), (32, 38, 5)])
        self.assertEqual(m["a330"]["combo_from"], 22)
        self.assertEqual(m["a331"]["combo_from"], 20)
        self.assertEqual(m["a332"]["fin"], (21, 50))
        self.assertEqual(m["a333"]["turn"], [(0, 10, 18)])
        self.assertEqual(m["a333"]["fin"], (23, 52))
        self.assertEqual(m["roll"]["free_from"], 36)
        self.assertEqual(m["idle"]["free_from"], 0)

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_combat_ptya(self):   # Ref 28.4
        from gmod import combatdata
        p = combatdata.read_ptya(BODY_JSON)
        self.assertEqual(len(p), 37)
        self.assertEqual((p[21]["id"], p[21]["type"], p[21]["sub"], p[21]["motion"], p[21]["slot"]), (5, 3, 6, 151, 604))
        a = p[30]
        self.assertEqual((a["jump"], a["jmax"], a["smin"], a["smax"], a["distadj"], a["slot"]), (21, 71, -8, 8, 85, 724))
        self.assertEqual((p[26]["smin"], p[26]["smax"], p[26]["slot"]), (12, 18, 732))

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_combat_atkp(self):   # Ref 28.5
        from gmod import combatdata
        a = combatdata.read_atkp(ATKP_JSON)
        r = a[126]
        self.assertEqual((r["power"], r["react"], r["ks1"], r["ks2"], r["flags"]), (100, 3, 125, 0, 1))
        r = a[129]
        self.assertEqual((r["power"], r["react"], r["ks1"], r["ks2"]), (200, 7, 3, 45))
        r = a[147]
        self.assertEqual((r["power"], r["react"], r["ks1"]), (33, 3, 125))

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_blade_windows(self):   # Ref 7.1 / 29
        from gmod import combatdata
        b = combatdata.blade(HITS_BIN, gcompile.load_slots())
        self.assertEqual([w[:4] for w in b["a300"]["win"]], [(15, 23, 126, 1)])
        self.assertEqual([w[:3] for w in b["a302"]["win"]], [(20, 32, 128), (38, 47, 147)])
        self.assertEqual(b["a303"]["win"][0][:4], (23, 38, 130, 2))
        self.assertEqual(b["a330"]["win"][0][:3], (12, 23, 131))
        self.assertEqual(len(b["a300"]["seg"]), 49)
        self.assertEqual(len(b["a300"]["seg"][0]), 6)

    def test_write_lua_tables(self):
        import tempfile
        from gmod import combatdata
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "c.lua")
            combatdata.write_lua({"ptya": {21: {"id": 5, "near": 0.999962}}, "motion": {"a300": {"turn": [(0, 12, 15)]}}}, p)
            txt = open(p, encoding="ascii").read()
        self.assertTrue(txt.startswith("-- GENERATED"))
        self.assertIn('ptya={[21]={["id"]=5,["near"]=0.999962}}', txt)
        self.assertIn('motion={["a300"]={["turn"]={{0,12,15}}}}', txt)


class AirCombo2(unittest.TestCase):   # aircombo2 task 3: range 3 export, atkp SubId rows, the generic report (no bake)
    def test_ranges_nograv(self):
        from gmod import combatdata
        skrm = {768: {"frames": 72, "bits": [8 if 16 <= f <= 24 else 0 for f in range(72)], "ft": []}}
        self.assertEqual(combatdata.ranges(skrm, 768, [])["nograv"], (16, 24))
        skrm = {768: {"frames": 72, "bits": [0] * 72, "ft": []}}
        self.assertNotIn("nograv", combatdata.ranges(skrm, 768, []))

    def test_ranges_rc(self):   # D-MF-14: range 14 ALLOW_RC (KH2's Revert takes it: EXE, command flag bit 8)
        from gmod import combatdata
        skrm = {604: {"frames": 48, "bits": [1 << 14 if 8 <= f <= 20 or f >= 30 else 0 for f in range(48)], "ft": []}}
        self.assertEqual(combatdata.ranges(skrm, 604, [])["rc"], [(8, 20), (30, 47)])
        skrm = {604: {"frames": 48, "bits": [0] * 48, "ft": []}}
        self.assertNotIn("rc", combatdata.ranges(skrm, 604, []))

    def test_ranges_own(self):   # formroot: a form's table also has range 41, every finisher window and the exact turn windows
        from gmod import combatdata
        n = 120
        bits = [(1 << 28 if f <= 66 else 0) | (1 << 21 if 73 <= f <= 85 or 97 <= f else 0) | (1 << 17 if f >= 10 else 0) for f in range(n)]
        skrm = {612: {"frames": n, "bits": bits, "ft": []}}
        tl = [{"slot": 612, "start": 0, "end": 8, "deg": 6}, {"slot": 612, "start": 8, "end": 66, "deg": 15}, {"slot": 8, "start": 0, "end": 5, "deg": 1}]
        base = combatdata.ranges(skrm, 612, tl)
        own = combatdata.ranges(skrm, 612, tl, own=True)
        self.assertEqual({k: v for k, v in own.items() if k in base}, base)   # what the switch at 0 reads is unchanged
        self.assertEqual((base["turn"], base["fin"]), ([(0, 66, 6)], (73, 85)))
        self.assertEqual({k: v for k, v in own.items() if k not in base},
                         {"move": (10, 119), "fins": [(73, 85), (97, 119)], "turnx": [(0, 8, 6), (8, 66, 15)]})
        skrm[612]["bits"] = [1 << 28 if f <= 8 else 0 for f in range(n)]
        self.assertEqual(combatdata.ranges(skrm, 612, tl[:1], own=True), combatdata.ranges(skrm, 612, tl[:1]))   # nothing to add

    def test_read_atkp_subs(self):
        import json
        import tempfile
        from gmod import combatdata
        cols = ["Id", "SubId", "Power", "EnemyReaction", "KnockbackStrength1", "KnockbackStrength2", "Flags", "Type",
                "EffectOnHit", "ReflectHitSound", "Interval", "DriveDrain"]
        rows = [[909, 0, 50, 3, 125, 0, 1, 0, 0, 0, 10, 0], [909, 1, 40, 3, 125, 0, 1, 0, 0, 0, 14, 0],
                [126, 0, 100, 3, 125, 0, 1, 0, 0, 0, 0, 4], [859, 0, 10, 3, 0, 0, 1, 1, 0, 0, 0, 1], [859, 768, 50, 3, 0, 0, 33, 1, 0, 0, 0, 1]]
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "atkp.json")
            with open(p, "w", encoding="utf-8") as f:
                json.dump({"cols": cols, "rows": rows}, f)
            a = combatdata.read_atkp(p)
        self.assertEqual(a[909]["interval"], 10)
        self.assertEqual(a[909]["power"], 50)
        self.assertEqual([s["interval"] for s in a[909]["subs"]], [10, 14])
        self.assertEqual([s["power"] for s in a[909]["subs"]], [50, 40])
        self.assertEqual(len(a[126]["subs"]), 1)
        self.assertEqual([s["flags"] for s in a[859]["subs"]], [1, 33])     # D-BOSS-60: 0x20 = may take a boss's last HP

    def test_generic_report(self):
        from gmod import combatdata

        def sub(interval):
            return {"power": 10, "react": 3, "ks1": 0, "ks2": 0, "flags": 0, "type": 0, "effect": 0, "sound": 0,
                    "interval": interval}
        combat = {
            "ptya": {0: {"motion": 151, "flag": 0, "jump": 0},          # a300: ground
                     1: {"motion": 182, "flag": 1, "jump": 17},         # a331: AIR
                     2: {"motion": 191, "flag": 0xA, "jump": 17}},      # a340: new (ground -> air)
            "atkp": {909: dict(sub(10), subs=[sub(10), sub(14)]), 126: dict(sub(0), subs=[sub(0)])},
            "motion": {"a330": {"frames": 40, "nograv": (2, 4)}, "a340": {"frames": 60, "nograv": (16, 24), "cmdlock": 24},
                       "a300": {"frames": 48, "cmdlock": 8}, "a331": {"frames": 40, "cmdlock": 6},
                       "a333": {"frames": 68}},
        }
        blade = {"a333": {"win": [(10, 20, 909, 1, 100)]}, "a300": {"win": [(15, 23, 126, 1, 100)]},
                 "a343": {"win": [(20, 30, 909, 6, 100)]}}
        self.assertEqual(combatdata.generic_report(combat, blade),
                         ["a330: nograv 2..4", "a331: air cmdlock 6", "a333: rehit atkp 909 interval 10 subs 2"])
        self.assertEqual(combatdata.generic_report({"ptya": {}, "atkp": {}, "motion": {"a300": {"frames": 48}}}, {}), [])


class WisdomTables(unittest.TestCase):   # wisdom task 3 on made-up data
    def skrm(self):
        bits = [1 << 18 | (1 << 17 if f <= 46 else 0) for f in range(62)]
        return {604: {"frames": 62, "bits": bits, "ft": [(5, 1, 3, 0), (10, 1, 25, 0), (20, 1, 26, 0), (21, 19, 30, 0)]}}

    def test_ranges_shots(self):
        from gmod import combatdata
        r = combatdata.ranges(self.skrm(), 604, [], shots=True)
        self.assertEqual((r["move"], r["keep"], r["shots"]), ((0, 46), (0, 61), [(10, 25), (20, 26)]))

    def test_ranges_default_unchanged(self):   # base / Valor / Master tables: as before (Master's A333 has range 41 in the data)
        from gmod import combatdata
        self.assertEqual(sorted(combatdata.ranges(self.skrm(), 604, [])), ["frames"])

    def test_shot_tips(self):
        """the blade tip = the Keyblade chain's bone 2, TIP_CM along its -x (the keychain's bones 3.. are not the blade)"""
        from gmod import combatdata

        class Pose:
            def slot(self, s):
                m = np.zeros((63, 240, 4, 4))
                m[:] = np.eye(4)
                m[10, 230] = trans(1, 60, 5) @ rot(1, np.pi / 2)   # bone 2: its -x points along +z
                m[10, 239, :3, 3] = (9, 9, 9)
                return m
        motion = {"a300": {"frames": 62, "shots": [(10, 25)]}, "idle": {"frames": 4}}
        combatdata.shot_tips(Pose(), {"a300": 604, "idle": 2}, motion)
        tip = motion["a300"]["tip"]
        self.assertEqual(sorted(tip), [10])
        self.assertTrue(np.allclose(tip[10], (1, 60, 5 + combatdata.TIP_CM)), tip)
        self.assertNotIn("tip", motion["idle"])

    def test_shot_rows(self):
        import json
        import tempfile
        from gmod import combatdata
        cols = ["Id", "SubId", "Power", "EnemyReaction", "KnockbackStrength1", "KnockbackStrength2", "Flags", "Type",
                "EffectOnHit", "ReflectHitSound", "Interval", "DriveDrain", "CriticalAdjust"]
        rows = [[859, 0, 1, 3, 0, 0, 1, 1, 1, -1, 0, 1, 1], [859, 768, 2, 3, 0, 0, 33, 1, 1, -1, 0, 1, 1], [1, 0, 9, 3, 0, 0, 1, 0, 0, 0, 0, 0, 0]]
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "atkp.json")
            with open(p, "w", encoding="utf-8") as f:
                json.dump({"cols": cols, "rows": rows}, f)
            s = combatdata.read_shot_rows(p)
        self.assertEqual({k: (v["power"], v["stat"], v["atkp"]) for k, v in s.items()}, {0: (1, 1, 859), 768: (2, 1, 859)})

    def test_blade_of_a_form_without_hits(self):
        """no hit file: both hands, trails only, and an empty window list (the server must not sweep base Sora's blade)"""
        import json
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "sounds"))
            with open(os.path.join(d, "sounds", "kh2_sounds.kh.json"), "w", encoding="utf-8") as f:
                json.dump({"actors": {"11": {"slots": {"604": {"trails": [[3, 9]]}}}}}, f)
            b = gcompile.form_blade(d, "wisdom", {"a300": 604, "idle": 2})
        self.assertEqual(b, {"r": {"a300": {"win": [], "seg": {}, "trail": [[3, 9]]}}, "l": {}})

    def test_remove_one_form(self):
        """a form that failed or is not in this bake: its own files go, the others' stay"""
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            gen = os.path.join(d, "lua", "kh2sora", "gen")
            mdl = os.path.join(d, "models", "kh2sora")
            os.makedirs(gen)
            os.makedirs(mdl)
            for p in (os.path.join(gen, "wisdom_combat.lua"), os.path.join(gen, "valor_combat.lua"), os.path.join(gen, "forms.lua"),
                      os.path.join(mdl, "wisdom_body.mdl"), os.path.join(mdl, "master_body.mdl")):
                open(p, "w").close()
            gcompile.remove_form_outputs(d, ["wisdom"])
            self.assertEqual(sorted(os.listdir(gen)), ["forms.lua", "valor_combat.lua"])
            self.assertEqual(os.listdir(mdl), ["master_body.mdl"])
            gcompile.remove_form_outputs(d)
            self.assertEqual((os.listdir(gen), os.listdir(mdl)), ([], []))

    def test_optional_form_failure(self):
        """a damaged Wisdom bake file: one WARNING, None; the same in a form that is not optional stops the convert"""
        from unittest import mock
        with mock.patch.object(gcompile, "build_form", side_effect=ValueError("bad file")), \
                mock.patch.object(gcompile, "remove_form_outputs") as rm:
            args = mock.Mock(out="x")
            self.assertIsNone(gcompile.try_form(args, "wisdom", None, None, None, None, None))
            rm.assert_called_once_with("x", ["wisdom"])
            self.assertRaises(ValueError, gcompile.try_form, args, "valor", None, None, None, None, None)

    def test_ranges_moves(self):
        """final task 2: ranges 41 / 42 and both finisher windows with own, none of them without"""
        from gmod import combatdata as c
        bits = [0] * 40
        for a, b, bit in ((2, 5, c.BIT_ALLOW_FINISHER), (10, 12, c.BIT_ALLOW_FINISHER), (4, 9, c.BIT_MOVE), (6, 39, c.BIT_KEEP)):
            for f in range(a, b + 1):
                bits[f] |= 1 << bit
        skrm = {612: {"frames": 40, "bits": bits, "ft": [(1, 1, 30, 0)]}}
        r = c.ranges(skrm, 612, [], own=True)
        self.assertEqual(r, {"frames": 40, "fin": (2, 5), "fins": [(2, 5), (10, 12)], "move": (4, 9), "keep": (6, 39)})
        self.assertEqual(c.ranges(skrm, 612, []), {"frames": 40, "fin": (2, 5)})

    def test_qrun_slots(self):   # DATA P_EX100.mset A150 / A151
        s = gcompile.load_slots()
        self.assertEqual((s["qrun"], s["qrun_end"]), (814, 818))


class AbilitiesA(unittest.TestCase):   # abilities_a task 3: trigger 21 after frame 0, the stage A report lines (no bake)
    def test_ranges_lockturn(self):
        from gmod import combatdata
        skrm = {660: {"frames": 76, "bits": [0] * 76, "ft": [(0, 21, 360, 0), (28, 21, 30, 0)]}}
        r = combatdata.ranges(skrm, 660, [])
        self.assertEqual(r["snap"], 360)
        self.assertEqual(r["lockturn"], [(28, 30)])
        skrm[660]["ft"] = [(0, 21, 360, 0)]
        self.assertNotIn("lockturn", combatdata.ranges(skrm, 660, []))

    def test_ranges_combo_runs(self):   # abilities_c task 2: A321 has two range-11 windows; one window: no new key; a form: as it was
        from gmod import combatdata
        bits = [1 << 11 if 22 <= f <= 36 or 44 <= f <= 71 else 0 for f in range(72)]
        skrm = {688: {"frames": 72, "loop": 0, "bits": bits, "ft": []}, 604: {"frames": 48, "loop": 0, "bits": bits[:40] + [0] * 8, "ft": []}}
        r = combatdata.ranges(skrm, 688, [])
        self.assertEqual((r["combo_from"], r["combo"]), (22, [(22, 36), (44, 71)]))
        self.assertNotIn("combo", combatdata.ranges(skrm, 604, []))
        self.assertNotIn("combo", combatdata.ranges(skrm, 688, [], own=True))

    def test_ranges_nohit(self):   # abilities_b task 3: range 27 NO_HIT, every run, raw ends as fin
        from gmod import combatdata
        bits = [1 << 27 if 32 <= f <= 64 or 70 <= f <= 72 else 0 for f in range(88)]
        skrm = {664: {"frames": 88, "bits": bits, "ft": []}, 604: {"frames": 48, "bits": [0] * 48, "ft": []}}
        self.assertEqual(combatdata.ranges(skrm, 664, [])["nohit"], [(32, 64), (70, 72)])
        self.assertNotIn("nohit", combatdata.ranges(skrm, 604, []))

    def test_generic_report_nohit(self):   # only the swings (aNNN): Loco reads it there alone
        from gmod import combatdata
        combat = {"ptya": {}, "atkp": {}, "motion": {"a300": {"frames": 48, "nohit": [(2, 5)]}, "a315": {"frames": 88, "nohit": [(32, 64)]},
                                                    "drivein": {"frames": 160, "nohit": [(0, 159)]}}}
        self.assertEqual(combatdata.generic_report(combat, {}, new=("a315",)), ["a300: nohit 2..5"])

    def test_generic_report_stage_a(self):
        from gmod import combatdata

        def row(typ, power):
            return {"power": power, "react": 0, "ks1": 0, "ks2": 0, "flags": 0, "type": typ, "effect": 0, "sound": 0,
                    "interval": 0}
        combat = {"ptya": {}, "atkp": {161: dict(row(2, 0), subs=[row(2, 0)]), 162: dict(row(2, 0), subs=[row(2, 0)]),
                                       876: dict(row(1, 250), subs=[row(1, 250)])},
                  "motion": {"a300": {"frames": 48, "lockturn": [(10, 30)]}, "a314": {"frames": 76, "lockturn": [(28, 30)]},
                             "guard": {"frames": 60}}}
        blade = {"guard": {"win": [(6, 37, 161, 2, 0)]},
                 "a314": {"win": [(28, 42, 876, 5, 250), (5, 42, 162, 2, 0)]}}
        self.assertEqual(combatdata.generic_report(combat, blade, new=("a314",)),
                         ["a300: lockturn 10 30", "guard: deflect atkp 161 6..37"])
        blade["a300"] = {"win": [(10, 20, 876, 5, 250)]}
        self.assertIn("a300: group5 atkp 876", combatdata.generic_report(combat, blade, new=("a314",)))


class GroundA(unittest.TestCase):   # abilities_a task 6: the five ground ability swings (stage A)
    NEW = tuple(GA)

    def test_slots_ga(self):
        slots = gcompile.load_slots()
        for name, n in GA.items():
            self.assertEqual(slots.get(name), n, name)

    def test_qc_ga_once_cut(self):
        from gmod import qc
        out = qc.text("kh2sora/x.mdl", "x.smd", [(n, f"a/{n}.smd") for n in ("idle",) + self.NEW + ("roll",)])
        lines = out.splitlines()
        for n in self.NEW:
            self.assertIn(f'$animation "a_{n}" "a/{n}.smd" fps 60', lines)
            self.assertIn(f'$sequence "{n}" "a_{n}" snap fadeout {qc.FADEOUT:.6f}', lines)
        self.assertEqual(sum(" loop" in ln for ln in lines if ln.startswith("$animation")), 1)

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_combat_ga(self):   # DATA P_EX100.mset ranges / frame triggers of the bake, read 2026-12-14
        from gmod import combatdata
        m = combatdata.build_combat(BAKE, gcompile.load_slots())["motion"]
        self.assertEqual((m["a311"]["combo_from"], m["a311"]["cmdlock"]), (15, 8))
        self.assertEqual(m["a312"]["combo_from"], 58)
        self.assertEqual(m["a313"]["combo_from"], 24)
        self.assertEqual(m["a314"]["fin"], (48, 60))
        self.assertEqual(m["a314"]["nofall"], (0, 40))
        self.assertEqual(m["a314"]["lockturn"], [(28, 30)])
        self.assertNotIn("cmdlock", m["a314"])
        self.assertEqual(m["a318"]["nofall"], (0, 17))
        self.assertEqual(m["a318"]["combo_from"], 30)

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_blade_ga(self):   # DATA sora_hits.bin
        from gmod import combatdata
        slots = gcompile.load_slots()
        b = combatdata.blade(HITS_BIN, slots)
        self.assertEqual(sorted(b["a314"]["win"]), sorted([(28, 42, 876, 5, 250), (5, 42, 162, 2, 0)]))
        self.assertEqual(b["a318"]["win"], [(8, 17, 1896, 2, 50), (19, 25, 1897, 6, 100), (17, 22, 162, 2, 0),
                                            (22, 30, 161, 2, 0)])
        for name in slots:
            if name != "a314":
                self.assertFalse([w for w in b.get(name, {}).get("win", []) if w[3] == 5], name)   # group 5: a314 only

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_root_ga(self):   # DATA sora_motion.bin root track
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())
        pins = {"a311": {32: 50}, "a312": {72: 300}, "a313": {16: 310, 48: 700}, "a314": {24: -123, 64: 260},
                "a318": {16: 338, 32: 400}}
        for name, zs in pins.items():
            t = rm[name]
            for g, z in zs.items():
                self.assertAlmostEqual(t["z"][g], z, delta=1, msg=f"{name} z[{g}]")
            for k in ("x", "yaw"):
                for v in (t.get(k) or {}).values() if isinstance(t.get(k), dict) else (t.get(k) or []):
                    self.assertAlmostEqual(v, 0, delta=1e-3, msg=f"{name} {k}")


class GroundB(unittest.TestCase):   # abilities_b task 7: Explosion, Vicinity Break (stage B)
    NEW = ("a315", "a319")

    def test_slots_gb(self):   # DATA ptya motion x 4
        s = gcompile.load_slots()
        self.assertEqual((s.get("a315"), s.get("a319")), (664, 680))

    def test_qc_gb_once_cut(self):
        from gmod import qc
        lines = qc.text("kh2sora/x.mdl", "x.smd", [(n, f"a/{n}.smd") for n in ("idle",) + self.NEW + ("roll",)]).splitlines()
        for n in self.NEW:
            self.assertIn(f'$animation "a_{n}" "a/{n}.smd" fps 60', lines)
            self.assertIn(f'$sequence "{n}" "a_{n}" snap fadeout {qc.FADEOUT:.6f}', lines)

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_combat_gb(self):   # DATA P_EX100.mset ranges / trigger 16 of the bake, read 2026-12-15 (whole rows)
        from gmod import combatdata
        m = combatdata.build_combat(BAKE, gcompile.load_slots())["motion"]
        self.assertEqual(m["a315"], {"frames": 88, "rc": [(8, 32), (64, 87)], "fin": (60, 72), "nohit": [(32, 64)], "turn": [(0, 12, 15)]})
        self.assertEqual(m["a319"], {"frames": 62, "combo_from": 32, "rc": [(8, 61)], "turn": [(0, 8, 22)], "cmdlock": 8})

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_blade_gb(self):   # a315's are its body windows (sorabake FBODY); core/blade.lua has no group 19
        from gmod import combatdata
        b = combatdata.blade(HITS_BIN, gcompile.load_slots())
        self.assertEqual(b["a315"]["win"], [(32, 57, 911, 19, 25), (57, 64, 912, 19, 150)])
        self.assertEqual(b["a319"]["win"], [(14, 32, 162, 2, 0)])

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_atkp_gb(self):   # DATA 00battle atkp: what the body windows deal
        from gmod import combatdata
        a = combatdata.build_combat(BAKE, gcompile.load_slots())["atkp"]
        keys = ("power", "react", "ks1", "ks2", "type", "interval", "sound")
        for n, want in {911: (25, 9, 3, -1, 1, 8, -1), 912: (150, 11, 15, 30, 1, 0, -1), 1869: (125, 3, 150, 0, 1, 0, -1)}.items():
            self.assertEqual(tuple(a[n][k] for k in keys), want, n)

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_root_gb(self):
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())
        self.assertNotIn("a319", rm)
        for g, z in {32: 0, 64: 0, 72: -50, 80: -100, 88: -100}.items():
            self.assertAlmostEqual(rm["a315"]["z"][g], z, delta=0.5, msg=str(g))
        for k in ("x", "y", "yaw"):
            self.assertLess(max(abs(v) for v in rm["a315"][k]), 1e-3, k)


class GroundC(unittest.TestCase):   # abilities_c: Upper Slash .. Magnet Burst (stage C)
    SLOTS = {"a310": 644, "a316": 668, "a320": 684, "a321": 688, "a342": 772, "a346": 788}

    def test_slots_gc(self):   # DATA ptya motion (161 / 167 / 171 / 172 / 193 / 197) x 4
        from gmod import combatdata
        s = gcompile.load_slots()
        self.assertEqual({n: s.get(n) for n in self.SLOTS}, self.SLOTS)
        self.assertEqual(sorted(combatdata.ABIL_C_MOTIONS), sorted(self.SLOTS))

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_combat_gc(self):   # DATA P_EX100.mset ranges / triggers of the bake, read 2026-12-16 (whole rows)
        from gmod import combatdata
        m = combatdata.build_combat(BAKE, gcompile.load_slots())["motion"]
        for n, want in {
                "a310": {"frames": 76, "combo_from": 44, "rc": [(8, 75)], "nofall": (0, 28), "turn": [(0, 12, 15)], "cmdlock": 8},
                "a316": {"frames": 64, "rc": [(8, 24), (48, 63)], "nograv": (1, 63), "nohit": [(24, 38)], "turn": [(0, 8, 22)], "lockturn": [(30, 1)]},
                "a320": {"frames": 56, "combo_from": 34, "rc": [(8, 55)], "nohit": [(0, 20)], "turn": [(0, 8, 22)], "cmdlock": 8},
                "a321": {"frames": 72, "combo_from": 22, "combo": [(22, 36), (44, 71)], "rc": [(8, 71)], "nograv": (20, 36), "turn": [(22, 50, 15)], "snap": 360},
                "a342": {"frames": 60, "combo_from": 39, "rc": [(8, 59)], "nograv": (16, 44), "turn": [(0, 44, 15)], "cmdlock": 24},
                "a346": {"frames": 90, "rc": [(8, 89)], "fin": (70, 86), "nograv": (16, 82), "turn": [(0, 12, 15)], "cmdlock": 32}}.items():
            self.assertEqual(m[n], want, n)

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_blade_gc(self):   # groups 3 / 18 / 23 are the body's windows (sorabake FBODY): sv_combat.lua keeps group 2 only
        from gmod import combatdata
        b = combatdata.blade(HITS_BIN, gcompile.load_slots())
        self.assertEqual({n: b[n]["win"] for n in self.SLOTS}, {
            "a310": [(19, 28, 170, 2, 100)], "a316": [(34, 38, 854, 18, 250)], "a320": [(20, 28, 1581, 3, 100)],
            "a321": [(2, 22, 1582, 2, 100), (36, 50, 1583, 2, 65)], "a342": [(12, 22, 963, 2, 50), (36, 44, 967, 2, 100)],
            "a346": [(64, 70, 1903, 3, 150), (20, 56, 1901, 23, 25)]})

    @unittest.skipUnless(HAVE_BAKE and os.path.isdir(BAKE + ".work"), "no bake with its extract (tools/Build-KH2.ps1)")
    def test_more_windows(self):   # DATA range trigger 33 of W_EX010.mset / W_EX010_KH1F.mset, read 2026-12-29; the hits file has range 10 only
        from gmod import combatdata
        slots = gcompile.load_slots()
        spin, middle = (20, 33, 975, 2, 100, 1), (23, 30, 963, 2, 50, 1)
        got = combatdata.more_windows(BAKE, "W_EX010", slots)
        trinity = {n: got.pop(n) for n in combatdata.TRINITY_MOTIONS if n in got}   # a bake from after 2026-12-29: test_trinity.py
        self.assertEqual(got, {"a313": [spin], "a342": [middle]})
        self.assertEqual(combatdata.more_windows(BAKE, "W_EX010_KH1F", {"a313": 656}), {"a313": [spin]})
        old, new = combatdata.build_blade(BAKE, slots), combatdata.build_blade(BAKE, slots, mset="W_EX010")
        self.assertEqual(new["a342"]["win"], [(12, 22, 963, 2, 50), middle, (36, 44, 967, 2, 100)])
        self.assertEqual(new["a313"]["win"], [(9, 20, 968, 2, 100), spin])
        self.assertEqual({n for n in new if new[n] != old[n]}, {"a313", "a342"} | (set(trinity) & set(new)))

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_atkp_gc(self):   # DATA 00battle atkp
        from gmod import combatdata
        a = combatdata.build_combat(BAKE, gcompile.load_slots())["atkp"]
        keys = ("power", "react", "ks1", "ks2", "type", "interval", "sound")
        for n, want in {170: (100, 4, 40, 10, 0, 0, 500012), 854: (250, 9, 50, -5, 1, 0, -1), 963: (50, 4, 3, 8, 0, 0, 500001), 967: (100, 3, 200, 0, 0, 0, 500008),
                        1581: (100, 8, 75, 0, 1, 0, -1), 1582: (100, 4, 20, 5, 0, 10, 500000), 1583: (65, 3, 125, 0, 0, 0, 500007),
                        1900: (0, 5, 0, 0, 1, 0, -1), 1901: (25, 9, 20, -2, 1, 0, -1), 1903: (150, 11, 30, 40, 1, 0, -1)}.items():
            self.assertEqual(tuple(a[n][k] for k in keys), want, n)
        self.assertEqual([s["power"] for s in a[1582]["subs"]], [100, 25])
        self.assertEqual(a[1900]["swirl"], 20)

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_root_gc(self):
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())
        self.assertEqual([n for n in self.SLOTS if n in rm], ["a310", "a316", "a320"])
        for n, k, want in (("a310", "z", {0: 0, 24: 85.5, 64: 150, 76: 150}), ("a316", "z", {24: 118.3, 48: 222.2, 64: 250}),
                           ("a316", "y", {16: 49, 24: 66.2, 32: 0, 40: 37.8, 48: 107.9, 64: 150}), ("a320", "z", {16: 84.5, 56: 120})):
            for g, v in want.items():
                self.assertAlmostEqual(rm[n][k][g], v, delta=0.5, msg=f"{n} {k} {g}")


class DriveConvert(unittest.TestCase):   # drive task 2: slots.json drive rows, atkp DriveDrain (no bake)
    def test_slots_magic(self):   # magic task 4: DATA 00battle magc motion ids, mset slot = id x 4
        s = gcompile.load_slots()
        self.assertEqual({n: v for n, v in s.items() if n.startswith("m0")},
                         {"m%03d" % i: i * 4 for i in (56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 67, 68, 70, 71, 72, 73)})

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no KH2 bake")
    def test_magic_slots(self):
        """the 16 cast sequences are in the base bake (pose + motion) at 60 fps = GFR lengths"""
        from gmod import combatdata, skrp
        pose = skrp.Pose(os.path.join(BAKE, "out", "sora_pose.bin"))
        skrm = combatdata.skrm_slots(MOTION_BIN)
        want = {224: 80, 228: 100, 232: 84, 236: 72, 240: 92, 244: 76, 248: 68, 252: 94, 256: 72, 260: 68, 268: 72,
                272: 94, 280: 72, 284: 80, 288: 100, 292: 84}
        self.assertEqual({s: skrm[s]["frames"] for s in want}, want)
        self.assertTrue(set(want) <= set(pose.dir))
        for s, n in want.items():
            self.assertGreaterEqual(len(pose.slot(s)), n, s)

    def test_slots_drive(self):   # DATA P_EX100.mset 210 (160 GFR) / 806 (64 GFR); P_EX100_BTLF.mset 215 (6 GFR): ValorBake
        s = gcompile.load_slots()
        self.assertEqual((s["drivein"], s["hjump"], s["entry"]), (210, 806, 215))

    def test_read_atkp_drive(self):
        import json
        import tempfile
        from gmod import combatdata
        cols = ["Id", "SubId", "Power", "EnemyReaction", "KnockbackStrength1", "KnockbackStrength2", "Flags", "Type",
                "EffectOnHit", "ReflectHitSound", "Interval", "DriveDrain", "RefactSelf", "RefactOther"]
        rows = [[126, 0, 100, 3, 125, 0, 1, 0, 0, 0, 0, 4, 0, 0], [126, 1, 100, 3, 125, 0, 1, 0, 0, 0, 0, 2, 2, 1]]
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "atkp.json")
            with open(p, "w", encoding="utf-8") as f:
                json.dump({"cols": cols, "rows": rows}, f)
            a = combatdata.read_atkp(p)
        self.assertEqual(a[126]["drive"], 4)
        self.assertEqual((a[126]["refself"], a[126]["refother"]), (0, 0))   # repel work: KH2's rule when two attacks meet
        self.assertEqual([s["drive"] for s in a[126]["subs"]], [4, 2])
        self.assertEqual([(s["refself"], s["refother"]) for s in a[126]["subs"]], [(0, 0), (2, 1)])

    # ---------------------------------------------------------------- support_a task 2: the Combo Boost bits
    def test_boost_field_synthetic(self):
        """boost = the baked column Kind = byte +0x2E of the 48-byte atkp row (docs/formats/kh2params-outputs.md row atkp:
        the last two bytes are Kind, HpDrain), which is the byte EXE tests"""
        import json
        import tempfile
        from gmod import combatdata
        cols = ["Id", "SubId", "Power", "EnemyReaction", "KnockbackStrength1", "KnockbackStrength2", "Flags", "Type",
                "EffectOnHit", "ReflectHitSound", "Interval", "DriveDrain", "Kind"]
        rows = [[7, 0, 100, 3, 125, 0, 1, 0, 0, 0, 0, 4, 3], [7, 1, 100, 3, 125, 0, 1, 0, 0, 0, 0, 2, 2],
                [8, 0, 100, 3, 125, 0, 1, 0, 0, 0, 0, 4, 0]]
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "atkp.json")
            with open(p, "w", encoding="utf-8") as f:
                json.dump({"cols": cols, "rows": rows}, f)
            a = combatdata.read_atkp(p)
        self.assertEqual(a[7]["boost"], 3)
        self.assertEqual([s["boost"] for s in a[7]["subs"]], [3, 2])
        self.assertEqual(a[8]["boost"], 0)

    @unittest.skipUnless(os.path.isfile(ATKP_JSON), "no params (tools/Build-KH2.ps1)")
    def test_boost_column(self):
        """Kind holds flag values only (0, 1, 2, 4 over all rows; no other unnamed column does), and it is the row's
        second last byte = +0x2E (0x30 bytes a row)"""
        import json
        with open(ATKP_JSON, encoding="utf-8") as f:
            t = json.load(f)
        self.assertEqual(t["cols"][-2:], ["Kind", "HpDrain"])
        k = t["cols"].index("Kind")
        self.assertEqual({r[k] for r in t["rows"]}, {0, 1, 2, 4})

    @unittest.skipUnless(os.path.isfile(ATKP_JSON) and os.path.isfile(os.path.join(BAKE, "out", "sora_hits.bin")),
                         "no bake (tools/Build-KH2.ps1)")
    def test_boost_keyblade_rows(self):
        """DATA: the bits sit on the FINISHERS only (KH2's ability text: "Increases the damage of the finishing move"), never
        on the swings before them: the windows of each base swing, read through its own atkp rows"""
        from gmod import combatdata
        a = combatdata.read_atkp(ATKP_JSON)
        b = combatdata.build_blade(BAKE, gcompile.load_slots())
        want = {"a300": 0, "a301": 0, "a302": 0, "a303": 1, "a304": 1, "a330": 0, "a331": 0, "a332": 2, "a333": 2,
                "a340": 0, "a341": 0, "a343": 2, "a345": 0}
        got = {n: {a[w[2]]["boost"] for w in b[n]["win"]} for n in want}
        self.assertEqual(got, {n: {v} for n, v in want.items()})

    def test_atkp_element(self):   # magic 2 task 7: 1 fire / 2 blizzard / 3 thunder on the row, nothing for every other element
        from gmod import combatdata
        r = dict.fromkeys(("Power", "EnemyReaction", "KnockbackStrength1", "KnockbackStrength2", "Flags", "Type", "EffectOnHit",
                           "ReflectHitSound", "Interval", "DriveDrain"), 0)
        self.assertEqual([combatdata._atkp_row(dict(r, Element=e)).get("element") for e in (0, 1, 2, 3, 4, 5)], [None, 1, 2, 3, None, None])
        self.assertNotIn("element", combatdata._atkp_row(r))
        # task 10 fix round 1 (I1): the raw Element of every row (0 = physical: none) for the boss's resistance bytes
        self.assertEqual([combatdata._atkp_row(dict(r, Element=e)).get("res_el") for e in (0, 1, 2, 3, 4, 5, 6)], [None, 1, 2, 3, 4, 5, 6])
        self.assertNotIn("res_el", combatdata._atkp_row(r))

    def test_remove_form_outputs(self):   # a bake without out/forms: no stale Valor files stay in the addon
        import tempfile
        with tempfile.TemporaryDirectory() as out:
            keep, gone = [], []
            for d, fns in ((("lua", "kh2sora", "gen"), ("forms.lua", "valor_combat.lua", "combat.lua")),
                           (("models", "kh2sora"), ("valor_body.mdl", "sora_body.mdl")),
                           (("materials", "models", "kh2sora"), ("valor_t0.vmt", "sora_t0.vmt"))):
                os.makedirs(os.path.join(out, *d))
                for fn in fns:
                    open(os.path.join(out, *d, fn), "w").close()
                    (gone if fn.startswith("valor_") or fn == "forms.lua" else keep).append(os.path.join(out, *d, fn))
            gcompile.remove_form_outputs(out)
            self.assertEqual([p for p in keep + gone if os.path.exists(p)], keep)

    def test_build_combat_body_motion(self):
        import inspect
        from gmod import combatdata
        sig = inspect.signature(combatdata.build_combat)
        self.assertEqual(sig.parameters["body"].default, "sora")
        self.assertEqual(sig.parameters["motion"].default, "out/sora_motion.bin")


class GenSizes(unittest.TestCase):
    """GMod sends a client no Lua file over 64 KB compressed (LZMA; public wiki): every gen file the server sends stays under 60 000 bytes"""
    def big(self, d, log=None):
        return gcompile.gen_sizes(d, log or (lambda m: None))

    def test_limit(self):
        import random
        import tempfile
        rnd = random.Random(1)
        said = []
        with tempfile.TemporaryDirectory() as d:
            for fn, n in (("a_blade.lua", 70000), ("b_blade.lua", 20000), ("fx.lua", 70000), ("boss_x.lua", 70000)):   # the last two are never sent
                with open(os.path.join(d, fn), "wb") as f:
                    f.write(rnd.randbytes(n))
            self.assertEqual([n for n, _ in self.big(d, said.append)], ["a_blade.lua"])
        self.assertEqual(len(said), 1)
        self.assertIn("WARNING a_blade.lua", said[0])

    def test_converted_build(self):   # this tree's own convert, every file of it
        gen = os.path.join(BUILDER, "..", "addon", "kh2sora", "lua", "kh2sora", "gen")
        if not os.path.isdir(gen):
            self.skipTest("no converted build in this tree")
        self.assertEqual(self.big(gen), [])

    @unittest.skipUnless(os.path.isfile(os.path.join(BAKE, "out", "sora_hits.bin")), "no bake")
    def test_blades_of_the_bake(self):   # as the next convert writes them, the form's own slots picked
        import tempfile
        from gmod import combatdata, forms, skrp
        slots = gcompile.load_slots()
        with tempfile.TemporaryDirectory() as d:
            combatdata.write_lua(combatdata.build_blade(BAKE, slots), os.path.join(d, "blade.lua"))
            for n in forms.available(BAKE):
                f = forms.FORMS[n]
                have = set(skrp.Pose(os.path.join(BAKE, "out", f["pose"])).dir) & set(combatdata.skrm_slots(os.path.join(BAKE, "out", f["motion"])))
                combatdata.write_lua(gcompile.form_blade(BAKE, n, forms.pick_slots(slots, have)), os.path.join(d, f"{n}_blade.lua"))
            self.assertEqual(self.big(d), [])


class SharedKeyblades(unittest.TestCase):   # keyblades task 4: the base Keyblade models (no bake)
    def job(self, d, fail=(), form=False, failed=None):
        """compile_jobs on a blade job with a fake picture writer / studiomdl; fail = the files they fail on -> (log lines, models left)"""
        import struct
        import types
        from unittest import mock
        from gmod import compile as c, kbshared
        out, game, work = (os.path.join(d, n) for n in ("out", "game/garrysmod", "work"))
        mat = c.blade_mat_dir(out)
        for p in (mat, os.path.join(out, "models", "kh2sora", "kb"), game, work):
            os.makedirs(p, exist_ok=True)
        names = ["b178"] + [f"kb{i:02d}" for i in range(12)]
        inc = "kh2sora/kb/anim_sora_r.mdl"
        blades = [{"model": f"kb/{s}_sora_r", "set": s, "anim": inc, "qc": f"{s}.qc", "names": names, "tex": [f"kb_{s}_t0"]}
                  for s in ("00", "m0")]
        for s in ("00", "m0"):   # an earlier convert's files
            for p in (os.path.join(mat, f"kb_{s}_t0.vmt"), os.path.join(out, "models", "kh2sora", "kb", f"{s}_sora_r.mdl")):
                open(p, "w").close()
        job = {"qcs": [], "models": [], "tex": ["kb_00_t0", "kb_m0_t0"], "blades": blades, "strict": False,
               "anims": [{"model": "kb/anim_sora_r", "qc": "anim.qc", "names": names}]}
        jobs = [job]
        if form:   # keyblades task 10: a form's blades on the same textures, its Kingdom Key and animation required
            f = form if isinstance(form, str) else "valor"
            jobs.append({"form": f, "qcs": [f"{f}_body.qc"], "models": [(f"{f}_body", names)], "tex": [f"{f}_t0"]})
            jobs.append({"form": f, "qcs": [], "models": [], "tex": [], "strict": False, "required": {f"kb/anim_{f}_r", f"kb/00_{f}_r"},
                         "anims": [{"model": f"kb/anim_{f}_r", "qc": f"anim_{f}_r.qc", "names": names}],
                         "blades": [dict(b, model=b["model"].replace("sora", f), anim=f"kh2sora/kb/anim_{f}_r.mdl",
                                         qc=f"{b['set']}_{f}_r.qc") for b in blades]})

        def run(cmd, cwd):
            last = os.path.basename(cmd[-1])
            self.assertEqual((os.path.basename(cmd[0]), "-nop4" in cmd), ("studiomdl.exe", False), "the one tool of the game's own; it is without Perforce anyway")
            if last in fail:
                raise SystemExit(f"boom {last}")
            m = os.path.join(game, "models", "kh2sora", "kb", "../" + last[:-3] if last.endswith("_body.qc") else
                             last[:-3] if last.endswith("_r.qc") else
                             "anim_sora_r" if last == "anim.qc" else last[:2] + "_sora_r")
            os.makedirs(os.path.dirname(m), exist_ok=True)
            for e in (".mdl", ".vvd"):
                with open(m + e, "wb") as f:
                    f.write(struct.pack("<I", 1))

        def make(txt, outdir):
            last = os.path.basename(txt)
            if last in fail:
                raise ValueError(f"boom {last}")
            open(os.path.join(outdir, last.replace(".txt", ".vtf")), "w").close()

        said = []
        with mock.patch.object(c, "run", run), mock.patch.object(c.plainvtf, "make", make), mock.patch.object(c, "log", said.append), \
                mock.patch.object(c, "mdl_header", lambda p: {"numbones": 13, "hull_min": 0, "hull_max": 0}):
            c.compile_jobs(types.SimpleNamespace(out=out, game=game, work=work, bin=""), jobs, failed=failed)
        return [s for s in said if "WARNING" in s], sorted(
            f for p in (mat, os.path.join(out, "models", "kh2sora", "kb")) if os.path.isdir(p) for f in os.listdir(p))

    def test_kb_one_fails(self):
        import tempfile
        whole = ["00_sora_r.mdl", "00_sora_r.vvd", "anim_sora_r.mdl", "anim_sora_r.vvd", "kb_00_t0.vmt", "kb_00_t0.vtf"]
        for bad in ("kb_m0_t0.txt", "m0.qc"):
            with tempfile.TemporaryDirectory() as d:
                said, left = self.job(d, (bad,))
                self.assertEqual(len(said), 1, (bad, said))
                self.assertIn("m0", said[0])
                self.assertEqual(left, whole, bad)
        with tempfile.TemporaryDirectory() as d:   # no animation model: no blade at all, the old files gone
            said, left = self.job(d, ("anim.qc",))
            self.assertEqual((len(said), left), (2, []))
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.job(d)[0], [])

    def test_optional_form_compile_fails(self):
        """an optional form's failing picture or studiomdl run, in its body or its required Keyblades, takes only that form"""
        import tempfile
        for bad in ("final_t0.txt", "final_body.qc", "00_final_r.qc", "anim_final_r.qc"):
            with tempfile.TemporaryDirectory() as d:
                failed = {}
                _, left = self.job(d, (bad,), form="final", failed=failed)
                self.assertEqual(list(failed), ["final"], bad)
                self.assertEqual([f for f in left if "final" in f], [], bad)
                self.assertFalse(os.path.exists(os.path.join(d, "out", "models", "kh2sora", "final_body.mdl")), bad)
                self.assertIn("m0_sora_r.mdl", left)
        with tempfile.TemporaryDirectory() as d:
            failed = {}
            _, left = self.job(d, form="final", failed=failed)
            self.assertEqual((failed, "m0_final_r.mdl" in left, "final_t0.vtf" in left), ({}, True, True))
            self.assertTrue(os.path.exists(os.path.join(d, "out", "models", "kh2sora", "final_body.mdl")))

    def test_kb_form_fails(self):
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            said, left = self.job(d, ("m0_valor_r.qc",), form=True)
            self.assertEqual(len(said), 1)
            self.assertIn("m0_sora_r.mdl", left)   # the base blade and its texture stay
            self.assertIn("kb_m0_t0.vmt", left)
            self.assertNotIn("m0_valor_r.mdl", left)
            self.assertIn("00_valor_r.mdl", left)
        for bad in ("kb_m0_t0.txt", "m0.qc"):   # its texture is gone: the form's blade goes with it
            with tempfile.TemporaryDirectory() as d:
                said, left = self.job(d, (bad,), form=True)
                self.assertEqual(len(said), 2, bad)
                self.assertEqual([f for f in left if "m0" in f], [], bad)
        for bad in ("00_valor_r.qc", "anim_valor_r.qc", "kb_00_t0.txt"):   # the form's right hand must have its Kingdom Key
            with tempfile.TemporaryDirectory() as d:
                with self.assertRaises((SystemExit, ValueError)):
                    self.job(d, (bad,), form=True)
                # a convert that stops leaves the old build whole (second review, 4)
                out = os.path.join(d, "out")
                self.assertEqual(sorted(f for _, _, fs in os.walk(out) for f in fs),
                                 ["00_sora_r.mdl", "kb_00_t0.vmt", "kb_m0_t0.vmt", "m0_sora_r.mdl"], bad)

    def test_kb_form_blades(self):
        """made-up model: Valor's left Star Seeker stand-in (m0) = the base mesh on the left hand's bones, in the form's pose"""
        import tempfile
        import types
        from gmod import compile as c, skrg
        verts = np.zeros(6, dtype=skrg.VERT)
        verts["n"] = 1
        infl = np.zeros(6, dtype=skrg.INFL)
        infl["b"] = [230] * 6
        infl["p"] = [(0, 0, 0, 1), (1, 0, 0, 1), (0, 1, 0, 1)] * 2
        groups = [skrg.Group(k, skrg.ATTR_WEAPON | a << 24, 3 * k, 3) for k, a in enumerate((1, 21))]
        base = skrg.Model(240, [skrg.Texture(1, 1, b"\0\0\0\xff")] * 2, [skrg.Group(0, 0, 0, 3)] + groups, verts, infl,
                          np.arange(6, dtype=np.uint32))
        ref = np.repeat(np.eye(4)[None], 252, axis=0)
        ref[230, 0, 3], ref[242, 0, 3] = 100, 200   # bone 2 of the right / left chain
        with tempfile.TemporaryDirectory() as d:
            args = types.SimpleNamespace(scale=1.0, work=os.path.join(d, "work"), out=os.path.join(d, "out"))
            jobs = c.form_blades(args, "valor", base, [-1] * 228 + [178] * 12 + [86] * 12, ref, {"idle": ref[None]}, ["00", "m0"])
            self.assertEqual([[m for m, _ in j["models"]] for j in jobs],
                             [[f"kb/00_valor_{h}", f"kb/m0_valor_{h}", f"kb/anim_valor_{h}"] for h in "rl"])
            self.assertEqual([j["tex"] for j in jobs], [[], []])
            self.assertEqual(jobs[1]["blades"][0]["names"][:2], ["b086", "kc00"])
            self.assertEqual(jobs[1]["required"], {"kb/anim_valor_l", "kb/00_valor_l"})
            self.assertFalse(os.path.isdir(os.path.join(args.out, "materials")))
            at = {}
            for h in "rl":
                with open(os.path.join(args.work, "kb", f"m0_valor_{h}.smd"), encoding="ascii") as f:
                    t = f.read()
                at[h] = np.array([[float(x) for x in ln.split()[1:4]] for ln in t[t.index("triangles"):].split("\n") if len(ln.split()) > 8])
            d_rl = np.unique(np.round(np.linalg.norm(at["l"] - at["r"], axis=1), 3))
            self.assertEqual(list(d_rl), [100.0])   # each hand's mesh sits at its own chain

    def test_clear_old(self):
        import tempfile
        from gmod import compile as c
        with tempfile.TemporaryDirectory() as d:
            m, t = os.path.join(d, "models", "kh2sora"), c.blade_mat_dir(d)
            for p in (m, t):
                os.makedirs(p)
            for p in (os.path.join(m, "valor_kb_l_30.mdl"), os.path.join(m, "valor_body.mdl"), os.path.join(t, "valor_t9.vtf"),
                      os.path.join(t, "valor_t0_a.vmt"), os.path.join(t, "valor_t0.vtf"), os.path.join(t, "kb_m0_t0.vtf"),
                      os.path.join(t, "kb_30_t0.vtf"), os.path.join(t, "sora_t1.vtf")):
                open(p, "w").close()
            c.clear_old(d, {"valor_t0", "kb_30_t0"}, ["valor"])
            self.assertEqual((sorted(os.listdir(m)), sorted(os.listdir(t))),
                             (["valor_body.mdl"], ["kb_30_t0.vtf", "sora_t1.vtf", "valor_t0.vtf", "valor_t0_a.vmt"]))

    def test_kb_models_listed(self):
        from gmod import compile as c, forms, kbshared
        anims, meshes = kbshared.base_plans()
        self.assertEqual([a["model"] for a in anims], ["kb/anim_sora_r"])
        self.assertEqual([m["model"] for m in meshes], [f"kb/{s}_sora_r" for s, _, _ in forms.KEYBLADES])
        self.assertEqual(c.BASE_KB["model"], "keyblade_kingdomkey")   # feature 0 draws it

    def test_kb_textures_once(self):
        """made-up model: two blades that share a bake texture; each file is written once, named after its blade"""
        import tempfile
        import types
        from gmod import compile as c, kbshared, skrg
        n = 240
        groups = [skrg.Group(0, 0, 0, 3)] + [skrg.Group(t, skrg.ATTR_WEAPON | a << 24, 3 * k, 3)
                                             for k, (a, t) in enumerate(((1, 5), (1, 4), (21, 5)), 1)]
        verts = np.zeros(12, dtype=skrg.VERT)
        verts["n"] = 1
        infl = np.zeros(12, dtype=skrg.INFL)
        infl["b"] = [0] * 3 + [230] * 9
        infl["p"] = [(0, 0, 0, 1), (1, 0, 0, 1), (0, 1, 0, 1)] * 4
        mdl = skrg.Model(n, [skrg.Texture(1, 1, b"\0\0\0\xff")] * 6, groups, verts, infl, np.arange(12, dtype=np.uint32))
        with tempfile.TemporaryDirectory() as d:
            args = types.SimpleNamespace(scale=1.0, work=os.path.join(d, "work"), out=os.path.join(d, "out"))
            eye = np.repeat(np.eye(4)[None], n, axis=0)
            job = c.prepare_blades(args, mdl, [-1] * 228 + [178] * 12, eye, {"idle": eye[None]}, [kbshared.anim_plan("sora", "r")],
                                   [kbshared.mesh_plan("00"), kbshared.mesh_plan("m0")])
            self.assertEqual(job["tex"], ["kb_00_t0", "kb_00_t1", "kb_m0_t0"])
            self.assertEqual([m for m, _ in job["models"]], ["kb/00_sora_r", "kb/m0_sora_r", "kb/anim_sora_r"])
            self.assertEqual([len(b) for _, b in job["models"]], [13, 13, 13])
            said = []
            from unittest import mock
            with mock.patch.object(c, "log", said.append):   # a blade the bake lacks: left out, the rest is built
                job2 = c.prepare_blades(args, mdl, [-1] * 228 + [178] * 12, eye, {"idle": eye[None]}, [kbshared.anim_plan("sora", "r")],
                                        [kbshared.mesh_plan("10"), kbshared.mesh_plan("m0")])
            self.assertEqual([b["set"] for b in job2["blades"]], ["m0"])
            self.assertEqual(len([s for s in said if "WARNING" in s]), 1)
            with self.assertRaises(SystemExit):
                c.prepare_blades(args, mdl, [-1] * 228 + [178] * 12, eye, {"idle": eye[None]}, [], [kbshared.mesh_plan("10")], strict=True)
            vmts = sorted(os.listdir(os.path.join(args.out, "materials", "models", "kh2sora")))
            self.assertEqual(vmts, ["kb_00_t0.vmt", "kb_00_t1.vmt", "kb_m0_t0.vmt"])


class Textures(unittest.TestCase):
    def test_bgra(self):
        self.assertEqual(textures.bgra_to_rgba(bytes([10, 20, 30, 40])), bytes([30, 20, 10, 40]))


class QcPhys(unittest.TestCase):
    # captured from qc.text before the phys parameter existed: a --no-phys build (phys=None) stays byte-identical to
    # the pre-ragdoll QC (physics is the default build since s6)
    EXPECTED = ('$modelname "kh2sora/x.mdl"\n$cdmaterials "models/kh2sora/"\n$surfaceprop "flesh"\n'
                '$illumposition 0 0 32\n$body "body" "x.smd"\n$bonemerge "b178"\n'
                '$animation "a_idle" "a/idle.smd" fps 60 loop\n$animation "a_jump" "a/jump.smd" fps 60\n'
                '$sequence "idle" "a_idle" snap fadeout 0.266667\n$sequence "jump" "a_jump" snap fadeout 0.266667\n'
                '$sequence "idle_b8" "a_idle" fadein 0.133333 fadeout 0.266667\n'
                '$sequence "jump_b8" "a_jump" fadein 0.133333 fadeout 0.266667\n'
                '$sequence "idle_b16" "a_idle" fadein 0.266667 fadeout 0.266667\n'
                '$sequence "jump_b16" "a_jump" fadein 0.266667 fadeout 0.266667\n')
    ARGS = ("kh2sora/x.mdl", "x.smd", [("idle", "a/idle.smd"), ("jump", "a/jump.smd")])

    def test_qc_text_unchanged_no_phys(self):
        from gmod import qc
        self.assertEqual(qc.text(*self.ARGS, keep=("b178",)), self.EXPECTED)
        self.assertEqual(qc.text(*self.ARGS, keep=("b178",), phys=None), self.EXPECTED)

    def test_qc_text_phys_after_bonemerge(self):
        from gmod import qc
        out = qc.text(*self.ARGS, keep=("b178",), phys='$collisionjoints "p.smd" {\n}\n')
        lines = out.splitlines()
        i = lines.index('$bonemerge "b178"')
        self.assertEqual(lines[i + 1:i + 3], ['$collisionjoints "p.smd" {', '}'])
        self.assertTrue(lines[i + 3].startswith("$animation"))

    def test_qc_attachments(self):
        """weapons T1: each (name, bone, x, y, z) -> one $attachment line after the $bonemerge lines, before phys"""
        from gmod import qc
        out = qc.text(*self.ARGS, keep=("b178",), phys='$collisionjoints "p.smd" {\n}\n',
                      attachments=[("anim_attachment_RH", "b172", 0, 0, 0)])
        lines = out.splitlines()
        i = lines.index('$bonemerge "b178"')
        self.assertEqual(lines[i + 1], '$attachment "anim_attachment_RH" "b172" 0 0 0 rotate 0 0 0')
        self.assertEqual(lines[i + 2], '$collisionjoints "p.smd" {')
        out = qc.text(*self.ARGS, keep=("b178",), attachments=[("a", "b001", 1.5, -2, 0.25)])
        self.assertIn('$attachment "a" "b001" 1.5 -2 0.25 rotate 0 0 0\n$animation', out)
        self.assertEqual(qc.text(*self.ARGS, keep=("b178",), attachments=()), self.EXPECTED)


class PhysConvert(unittest.TestCase):
    def test_phy_solid_count(self):
        import struct
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "x.phy")
            with open(p, "wb") as f:
                f.write(struct.pack("<iiii", 16, 0, 15, 12345))   # size, id, solidCount, checksum
            self.assertEqual(gcompile.phy_solid_count(p), 15)

    def test_main_has_phys_flag(self):
        ap = gcompile.arg_parser()
        base = ["--bake", "b", "--game", "g", "--out", "o"]
        self.assertTrue(ap.parse_args(base).phys)                       # s6: physics is the default build
        self.assertTrue(ap.parse_args(base + ["--phys"]).phys)
        self.assertFalse(ap.parse_args(base + ["--no-phys"]).phys)
        with self.assertRaises(SystemExit):                              # one or the other
            ap.parse_args(base + ["--phys", "--no-phys"])

    def test_check_phys_log(self):
        ok = "Processing jointed collision model\nCollision model completed.\n"
        gcompile.check_phys_log(ok)
        for bad in ("Processing jointed collision model\n",
                    ok + "Can't build ragdoll\n", ok + "Bad constraint on b012\n"):
            with self.assertRaises(SystemExit):
                gcompile.check_phys_log(bad)



class ExtraBones(unittest.TestCase):
    def test_extra_bones(self):
        """weapons T1: a vertex-free bone appended under a named parent, zero offset / rotation in every frame"""
        names, parents = ["b000", "b172"], [-1, 0]
        row = (np.array([1.0, 2.0, 3.0]), np.array([0.1, 0.2, 0.3]))
        frames = [[row, row], [row, row], [row, row]]
        n2, p2, f2 = gcompile.extra_bones(names, parents, frames, [("ValveBiped.Bip01_R_Hand", "b172")])
        self.assertEqual(n2, ["b000", "b172", "ValveBiped.Bip01_R_Hand"])
        self.assertEqual(p2, [-1, 0, 1])
        self.assertEqual(len(f2), 3)
        for fr in f2:
            self.assertEqual(len(fr), 3)
            self.assertTrue(np.allclose(fr[2][0], 0) and np.allclose(fr[2][1], 0))
            self.assertTrue(np.allclose(fr[0][0], row[0]) and np.allclose(fr[1][1], row[1]))
        self.assertEqual((names, parents, len(frames[0])), (["b000", "b172"], [-1, 0], 2))   # inputs not changed
        with self.assertRaises(ValueError):
            gcompile.extra_bones(names, parents, frames, [("x", "b999")])


class Recovery(unittest.TestCase):
    """recovery work: KH2's stance-switch motion A010 (motion 6, EXE): slot 24 (field -> battle, 26 GFR) and
    slot 27 (battle -> field, 70 GFR) baked as sequences a010_24 / a010_27, once-through cuts (core/animpick.lua)"""

    def test_slots_have_a010(self):
        slots = gcompile.load_slots()
        self.assertEqual((slots.get("a010_24"), slots.get("a010_27")), (24, 27))
        self.assertEqual(next(iter(slots)), "idle")

    def test_qc_a010_once_cut(self):
        from gmod import qc
        out = qc.text("kh2sora/x.mdl", "x.smd", [(n, f"a/{n}.smd") for n in ("idle", "a010_24", "a010_27")])
        lines = out.splitlines()
        for n in ("a010_24", "a010_27"):
            self.assertIn(f'$animation "a_{n}" "a/{n}.smd" fps 60', lines)   # once through
            self.assertIn(f'$sequence "{n}" "a_{n}" snap fadeout {qc.FADEOUT:.6f}', lines)
        self.assertEqual(sum(" loop" in ln for ln in lines if ln.startswith("$animation")), 1)

    @unittest.skipUnless(os.path.isfile(os.path.join(BAKE, "out", "sora_pose.bin")), "no bake (tools/Build-KH2.ps1)")
    def test_a010_bake_numbers(self):
        """DATA pose bake: lengths 26 / 70 GFR (Params animA010InLen / animA010OutLen); 24 runs field idle 2 -> battle
        idle 0, 27 runs battle idle 0 / every swing's, Guard's and Reflect's last pose -> field idle 2 (so both cuts are
        seamless); land / roll / hurt end on the field idle (what 24 starts from)"""
        from gmod import skrp
        pose = skrp.Pose(os.path.join(BAKE, "out", "sora_pose.bin"))
        p = lambda s: pose.slot(s)[:, :228, :3, 3]
        d = lambda a, b: float(np.linalg.norm(a - b, axis=-1).mean())
        self.assertEqual(p(24).shape[0], 27)
        self.assertEqual(p(27).shape[0], 71)
        self.assertLess(d(p(24)[0], p(2)[0]), 0.5)
        self.assertLess(d(p(24)[-1], p(0)[0]), 0.5)
        self.assertLess(d(p(27)[0], p(0)[0]), 0.5)
        self.assertLess(d(p(27)[-1], p(2)[0]), 0.5)
        for s in (604, 608, 612, 616, 620, 692, 168):
            self.assertLess(d(p(27)[0], p(s)[-1]), 1.0, s)   # KH cm mean (a303: 0.68)
        for s in (22, 838, 42):
            self.assertLess(d(p(24)[0], p(s)[-1]), 0.5, s)
            self.assertGreater(d(p(0)[0], p(s)[-1]), 20.0, s)   # what the cut to bidle pops today
        for s in (20, 836, 40, 25, 26):   # no other variant of land / roll / flinch / A010 in the bake
            self.assertNotIn(s, pose.dir, s)

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_a010_no_root_motion(self):
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())
        for n in ("a010_24", "a010_27"):
            self.assertNotIn(n, rm)




class TestRangesSnap(unittest.TestCase):   # aircombo1 task 3: frame trigger 21 @ 0
    def test_ranges_snap(self):
        from gmod import combatdata
        skrm = {732: {"frames": 66, "bits": [0] * 66, "ft": [(0, 21, 360, 0), (0, 14, 5, 0)]}}
        self.assertEqual(combatdata.ranges(skrm, 732, [])["snap"], 360)
        skrm[732]["ft"] = [(10, 21, 360, 0)]
        self.assertNotIn("snap", combatdata.ranges(skrm, 732, []))

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_combat_snap(self):
        from gmod import combatdata
        m = combatdata.build_combat(BAKE, gcompile.load_slots())["motion"]
        self.assertEqual(m["a332"]["snap"], 360)
        self.assertNotIn("snap", m["a330"])
        self.assertNotIn("snap", m["a331"])
        self.assertNotIn("snap", m["a333"])


class Air2(unittest.TestCase):   # aircombo2 task 5: the four air ability swings
    NEW = ("a340", "a341", "a343", "a345")

    def test_slots_air2(self):
        slots = gcompile.load_slots()
        for name, n in AIR2.items():
            self.assertEqual(slots.get(name), n, name)

    def test_qc_air2_once_cut(self):
        from gmod import qc
        out = qc.text("kh2sora/x.mdl", "x.smd", [(n, f"a/{n}.smd") for n in ("idle",) + self.NEW + ("roll",)])
        lines = out.splitlines()
        for n in self.NEW:
            self.assertIn(f'$animation "a_{n}" "a/{n}.smd" fps 60', lines)   # once through, 60 fps
            self.assertIn(f'$sequence "{n}" "a_{n}" snap fadeout {qc.FADEOUT:.6f}', lines)   # cut
        self.assertEqual(sum(" loop" in ln for ln in lines if ln.startswith("$animation")), 1)

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_combat_air2(self):   # DATA P_EX100.mset ranges / frame triggers (research 2)
        from gmod import combatdata
        m = combatdata.build_combat(BAKE, gcompile.load_slots())["motion"]
        self.assertEqual(m["a343"]["nograv"], (16, 100))
        self.assertEqual(m["a343"]["fin"], (89, 108))
        self.assertEqual(m["a343"]["cmdlock"], 24)
        self.assertEqual(m["a341"]["nograv"], (16, 24))
        self.assertNotIn("cmdlock", m["a341"])
        self.assertEqual(m["a345"]["nograv"], (46, 54))
        self.assertEqual(m["a345"]["cmdlock"], 8)
        self.assertEqual(m["a340"]["snap"], 360)
        self.assertEqual(m["a340"]["cmdlock"], 24)
        self.assertNotIn("nograv", m["a340"])

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_blade_air2(self):   # DATA sora_hits.bin (P_EX100.mset range 2 windows)
        from gmod import combatdata
        slots = gcompile.load_slots()
        b = combatdata.blade(HITS_BIN, slots)
        self.assertEqual([w[:4] for w in b["a340"]["win"]], [(4, 40, 909, 2)])
        self.assertEqual([w[:4] for w in b["a341"]["win"]], [(14, 55, 1131, 2)])
        self.assertEqual([w[:4] for w in b["a345"]["win"]], [(8, 48, 1882, 2)])
        self.assertEqual([w[:4] for w in b["a343"]["win"]],
                         [(18, 31, 915, 6), (31, 40, 916, 6), (50, 60, 917, 6), (81, 89, 927, 6)])
        for name in slots:
            if name not in ("a343", "a318"):   # abilities_a task 6: Flash Step's atkp 1897 window is group 6 too
                self.assertFalse([w for w in b.get(name, {}).get("win", []) if w[3] == 6], name)   # group 6: a343 / a318 only

    @unittest.skipUnless(os.path.isfile(MOTION_BIN), "no bake sora_motion.bin (tools/Build-KH2.ps1)")
    def test_air2_no_root_motion(self):
        from gmod import rootmotion
        rm = rootmotion.build(MOTION_BIN, gcompile.load_slots())
        for n in self.NEW:
            self.assertNotIn(n, rm, n)

    @unittest.skipUnless(HAVE_BAKE, "no bake (tools/Build-KH2.ps1)")
    def test_generic_report_bake(self):
        """the existing motions the generic range 3 / air trigger 16 / repeat-hit rules change (aircombo2 task 3):
        DATA P_EX100.mset + 00battle atkp of the bake, read 2026-12-14; any line here is a our notes row"""
        from gmod import combatdata
        slots = gcompile.load_slots()
        new = combatdata.NEW_MOTIONS + combatdata.DRIVE_MOTIONS + combatdata.ABIL_A_MOTIONS + combatdata.ABIL_B_MOTIONS + combatdata.ABIL_C_MOTIONS + combatdata.TRINITY_MOTIONS
        rep = combatdata.generic_report(combatdata.build_combat(BAKE, slots), combatdata.blade(HITS_BIN, slots), new=new)
        # abilities_a task 3: the Guard's own deflect windows (Power 0, atkp Type 2) are listed and expected: they are the
        # rows the Guard already blocks with (sv_hurt), not a change
        self.assertEqual(rep, ["guard: deflect atkp 161 6..37", "reflect: deflect atkp 162 0..40"])


# ---------------------------------------------------------------- GMODHearts drive task 1: the Valor bake (form_valor)
VALOR_DIR = os.path.join(BAKE, "out", "forms")
VALOR_MOTION = os.path.join(VALOR_DIR, "valor_motion.bin")
BODY_VALOR = os.path.join(BAKE, "params", "body_valor.json")
# (slot, frames): DATA P_EX100_BTLF.mset via sorabake, measured 2026-12-14 (research R4 = Kairi's list)
VALOR_SLOTS = {0: 300, 4: 72, 8: 28, 14: 64, 18: 32, 22: 26, 215: 6, 604: 64, 608: 94, 612: 74, 616: 120, 620: 112,
               724: 48, 728: 44, 732: 90, 736: 112, 806: 64}
VALOR_CHAINS = ((range(228, 240), "chain 1 (W_EX010_BTLF_R on b178)"), (range(240, 252), "chain 2 (W_EX010_BTLF_L on b086)"))


def _group_bones(mdl, g):
    """the heaviest bones of the vertices group g draws"""
    from gmod import skrg
    if not hasattr(mdl, "_vbone"):
        mdl._vbone = skrg.main_bone(mdl)
    v = mdl.idx[g.first:g.first + g.n]
    return {int(b) for b in mdl._vbone[v]}


@unittest.skipUnless(os.path.isfile(VALOR_MOTION), "no Valor bake out/forms/valor_motion.bin (tools/Build-KH2.ps1)")
class ValorBake(unittest.TestCase):
    def model(self):
        from gmod import skrg
        if not hasattr(ValorBake, "_mdl"):
            ValorBake._mdl = skrg.read(os.path.join(VALOR_DIR, "valor_model.bin"))
        return ValorBake._mdl

    def test_skeleton(self):
        """valor_model.bin: 228 body + 12 + 12 weapon bones. SKRG carries no parents, so the body skeleton is read from
        P_EX100_BTLF.mdlx (`sorabake skel`, the bake's work tree): its first 228 parents = skel.txt's (P_EX100)"""
        import subprocess
        import tempfile
        self.assertEqual(self.model().n_bones, 252)
        work = BAKE + ".work"
        exe = os.path.join(work, "cs", "sorabake", "sorabake.exe")
        kh2 = os.path.join(work, "kh2")
        if not (os.path.isfile(exe) and os.path.isdir(kh2)):
            self.skipTest("no work tree <bake>.work (cs/sorabake, kh2)")
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "valor_skel.txt")
            subprocess.run([exe, "skel", "P_EX100_BTLF", out], cwd=d, env=dict(os.environ, SORABAKE_KH2=kh2), check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            vp = skel.read(out).parents
        sp = skel.read(SKEL_TXT).parents
        self.assertEqual(len(sp), 228)
        self.assertEqual(vp[:228], sp)

    def test_slots(self):
        from gmod import combatdata
        m = combatdata.skrm_slots(VALOR_MOTION)
        self.assertEqual({s: m[s]["frames"] for s in VALOR_SLOTS if s in m}, VALOR_SLOTS)

    def test_no_roll(self):   # Task 5 Forms.DEFS[1].roll = false / Task 6 roll_in_valor rest on this
        from gmod import combatdata
        self.assertNotIn(838, combatdata.skrm_slots(VALOR_MOTION))

    def test_alts(self):
        """weapon groups: chain 1 (bones 228..239) alts 1..24, 1 = Kingdom Key default (alt_main.txt); chain 2 (240..251)
        alts 1..24, 2 = Star Seeker W_EX010_30 default (SORABAKE_KB2_ID, alt_valor_left.txt)"""
        from gmod import skrg
        mdl = self.model()
        for g in mdl.groups:
            bones = _group_bones(mdl, g)
            if g.attr & skrg.ATTR_WEAPON:
                self.assertTrue(any(bones <= set(r) for r, _ in VALOR_CHAINS), (g, sorted(bones)))
            else:
                self.assertLess(max(bones), 228, g)
                self.assertEqual(g.alt, 0, g)
        for r, what in VALOR_CHAINS:
            alts = {g.alt for g in mdl.groups if g.attr & skrg.ATTR_WEAPON and _group_bones(mdl, g) <= set(r)}
            self.assertEqual(alts, set(range(1, 25)), what)

    def test_body_valor(self):
        import json
        with open(BODY_VALOR, encoding="utf-8") as f:
            d = json.load(f)
        self.assertEqual(d["body"], "valor")
        rows = [dict(zip(d["ptya"]["cols"], r)) for r in d["ptya"]["rows"]]
        self.assertEqual(len(rows), 15)
        self.assertEqual([r["motion"] for r in rows if r["id"] == 11], [181])
        self.assertIn("turn_lock", d)

    def test_base_slots(self):   # base sora_motion.bin of the same bake: High Jump 210, drive-in 806
        """DATA P_EX100.mset via sorabake, measured 2026-12-14: (frame, trigger id, p1, p2) in file order"""
        from gmod import combatdata
        m = combatdata.skrm_slots(MOTION_BIN)
        self.assertEqual(m[210]["frames"], 160)
        self.assertIn((0, 14, 8, 0), m[210]["ft"])
        self.assertEqual(m[210]["ft"], [(0, 14, 8, 0), (0, 31, 1, 0), (20, 31, 9, 0)] + [(0, 1, k, 0) for k in range(1, 14)])
        self.assertEqual(m[806]["frames"], 64)
        self.assertIn((4, 0, 0, 0), m[806]["ft"])
        self.assertEqual(m[806]["ft"], [(4, 0, 0, 0), (0, 19, 12, 0), (2, 19, 13, 0), (1, 2, 11, 0), (4, 8, 0, 303)])
        self.assertNotIn(215, m)   # base Sora has no entry slot (R17)


    def picked(self):
        from gmod import combatdata, forms
        return forms.pick_slots(gcompile.load_slots(), set(combatdata.skrm_slots(VALOR_MOTION)))

    def test_valor_pick(self):   # drive task 2: base names -> Valor slots (KH2 variant rows, EXE)
        p = self.picked()
        self.assertEqual({n: p[n] for n in ("idle", "walk", "run", "bidle", "jump", "fall", "land", "hjump", "entry")},
                         {"idle": 0, "walk": 4, "run": 8, "bidle": 0, "jump": 14, "fall": 18, "land": 22, "hjump": 806,
                          "entry": 215})
        self.assertEqual(p["a303"], 616)   # names follow slot numbers
        for n in ("roll", "drivein", "guard"):
            self.assertNotIn(n, p)

    def test_valor_forms_row(self):   # gen/forms.lua valor row: DATA P_EX100_BTLF.mset via sorabake, measured 2026-12-14
        from gmod import combatdata, forms
        r = forms.form_row(combatdata.skrm_slots(VALOR_MOTION), self.picked())
        self.assertEqual(len(r["seq"]), 41)   # 37 + hang, climb (the ledge grab), nwalk, nrun (empty hands)
        self.assertEqual(r["hjump"], 806)
        self.assertEqual(r["seq"]["hjump"], {"frames": 64, "loop": 34})
        self.assertEqual(r["seq"]["entry"], {"frames": 6, "loop": 6})
        self.assertEqual(r["seq"]["idle"], {"frames": 300, "loop": 0})
        self.assertEqual(r["seq"]["a300"]["frames"], 64)

    @unittest.skipUnless(os.path.isfile(ATKP_JSON) and os.path.isfile(BODY_VALOR), "no params (tools/Build-KH2.ps1)")
    def test_valor_combat(self):
        from gmod import combatdata
        c = combatdata.build_combat(BAKE, self.picked(), body="valor", motion="out/forms/valor_motion.bin")
        self.assertEqual(len(c["ptya"]), 15)
        self.assertEqual([combatdata.motion_name(r["motion"]) for r in c["ptya"].values() if r["id"] == 11], ["a330"])
        frames = {n: c["motion"][n]["frames"] for n in ("a300", "a301", "a302", "a303", "a304", "a330", "a331", "a332", "a333")}
        self.assertEqual(frames, {"a300": 64, "a301": 94, "a302": 74, "a303": 120, "a304": 112,   # VALOR_SLOTS (Task 1 pins)
                                  "a330": 48, "a331": 44, "a332": 90, "a333": 112})
        m = c["motion"]   # formroot
        self.assertEqual((m["a302"]["turnx"], m["a302"]["turn"]), ([(0, 8, 6), (8, 19, 15), (19, 66, 15)], [(0, 66, 6)]))
        self.assertEqual((m["a303"]["fins"], m["a333"]["fins"]), ([(73, 85), (97, 119)], [(63, 75), (89, 111)]))
        self.assertEqual([n for n, r in m.items() if "move" in r and n[0] == "a"], [])
        self.assertEqual((m["a303"]["nofall"][1], m["a303"]["nograv"]), (63, (63, 119)))
        # DATA 00battle atkp DriveDrain, SubId 0 (research R1): A300-A304 126-130, A330-A333 131-134
        self.assertEqual([c["atkp"][i]["drive"] for i in range(126, 135)], [4, 3, 3, 4, 3, 4, 4, 4, 3])


    # ---------------------------------------------------------------- drive task 3: Valor's two Keyblades
    @unittest.skipUnless(os.path.isfile(os.path.join(BAKE, "out", "sora_bodyvol.json")), "no body windows in the bake")
    def test_drivein_blade(self):   # formroot: A120's own hit (DATA P_EX100.mset slot 210 range 10, P_EX100.mdlx rows 16..18)
        from gmod import combatdata, skrp
        b = combatdata.drivein_blade(BAKE, skrp.Pose(os.path.join(BAKE, "out", "sora_pose.bin")).slot(210))
        w = b["win"][0]
        self.assertEqual((len(b["win"]), tuple(w), w.r, b["parry"], b["mag"]), (1, (18, 28, 125, 3, 200), 400, [150, 80], 1))
        self.assertTrue(100 < b["seg"][20][1] < 140 and b["seg"][20][:3] == b["seg"][20][3:])   # about his chest
        self.assertIsNone(combatdata.drivein_blade(os.path.join(BAKE, "nothing"), []))

    def test_form_root(self):   # formroot: the swings' own root tracks go with the form's combat table (Loco.set_root)
        from gmod import rootmotion
        rm = rootmotion.build(VALOR_MOTION, self.picked())
        t = gcompile.form_root(rm, {"a300": {}, "a303": {}, "a330": {}})
        self.assertEqual(sorted(t), ["a300", "a303"])   # A330 has none
        self.assertEqual((round(t["a300"]["z"][64]), round(t["a303"]["y"][120]), t["a303"]["y"][63]), (320, 125, 0.0))

    def test_valor_blades_same_mesh(self):
        """keyblades task 10: the base bake's blades skinned into Valor's pose = the vertices Valor's own bake has for them (both
        hands, all 24), so one set of meshes serves both bodies. gen/forms.lua keyblades = the left sets in KB table order"""
        from gmod import forms, kbshared, skrg, skrp
        form, base = self.model(), skrg.read(os.path.join(BAKE, "out", "sora_model.bin"))
        ref = skrp.Pose(os.path.join(BAKE, "out", "forms", "valor_pose.bin")).slot(self.picked()["idle"])[0]
        pf = skrg.positions(form, ref)
        left = forms.chain_alts("l")
        for hand, alts in (("r", {1: "00"}), ("l", left)):
            view, _ = kbshared.chain_view(ref, {}, forms.CHAINS[hand]["first"])
            pb = skrg.positions(base, view)
            for alt, st in alts.items():
                a = gcompile.kb_groups(form, {"first": forms.CHAINS[hand]["first"], "alt": alt})
                b = gcompile.kb_groups(base, kbshared.mesh_plan(st, body="valor", hand=hand))
                va = np.concatenate([pf[form.idx[g.first:g.first + g.n]] for g in a])
                vb = np.concatenate([pb[base.idx[g.first:g.first + g.n]] for g in b])
                self.assertEqual(va.shape, vb.shape, (hand, st))
                self.assertLess(np.abs(va - vb).max(), 0.01, (hand, st))   # KH cm
        self.assertEqual(len(left), 24)
        rows = forms.keyblade_rows([s for s in left.values() if s != "00"])
        self.assertEqual(len(rows), 23)
        self.assertEqual(rows[0], {"set": "30", "item": 0x1e0, "name": "Star Seeker"})
        self.assertEqual(rows[-1]["set"], "r0")

    @unittest.skipUnless(os.path.isfile(os.path.join(BAKE, "sounds", "kh2_sounds.kh.json")), "no bake sound data")
    def test_valor_blade_hands(self):
        """gen/valor_blade.lua: r from valor_hits_r.bin + recipe actor 10 weapon 0, l from valor_hits_l.bin + weapon 1.
        Window atkp ids pinned from the run 2026-12-14 (DATA P_EX100_BTLF.mset / W_EX010_BTLF_R|L.mset via sorabake)"""
        b = gcompile.form_blade(BAKE, "valor", self.picked())
        self.assertEqual(set(b), {"r", "l"})
        self.assertEqual([w[2] for w in b["r"]["a300"]["win"]], [178])
        self.assertEqual([w[2] for w in b["l"]["a300"]["win"]], [177])
        self.assertEqual([w[2] for w in b["r"]["a301"]["win"]], [171, 175])
        self.assertEqual([w[2] for w in b["l"]["a301"]["win"]], [172, 176])
        self.assertEqual(b["r"]["a300"]["trail"], [[30, 40]])
        self.assertEqual(b["l"]["a300"]["trail"], [[7, 20]])
        self.assertEqual(b["l"]["a332"]["trail"], [[19, 29]])
        self.assertNotIn("trail", b["r"]["a332"])   # a332's only trail is the left hand's


# ---------------------------------------------------------------- GMODHearts master tasks 2 / 3: the Master bake (form_master)
MASTER_MOTION = os.path.join(VALOR_DIR, "master_motion.bin")
BODY_MASTER = os.path.join(BAKE, "params", "body_master.json")
# (slot, frames): DATA P_EX100_TRIF.mset via sorabake, measured 2026-12-14 (research R4)
MASTER_SLOTS = {0: 96, 4: 64, 8: 28, 14: 26, 18: 32, 22: 26, 215: 6, 724: 60, 728: 64, 732: 132, 736: 254, 740: 52, 810: 12}

MASTER_L = {724: [(3, 24, 1059, 2), (31, 60, 1366, 2)], 728: [(2, 21, 1061, 2), (21, 37, 1063, 2)],
            732: [(5, 23, 1257, 6), (26, 42, 1368, 6), (45, 59, 1369, 6), (68, 83, 1370, 6), (104, 120, 1356, 5)],
            740: [(4, 24, 1076, 2)]}


def _skrh(path):
    """SKRH v1 -> {slot: ([window u16 x 6 + u8 reaction, effect, pad0, pad1], [segment x 6 floats per GFR])}"""
    import struct
    with open(path, "rb") as f:
        b = f.read()
    _m, _v, n, _r = struct.unpack_from("<4I", b, 0)
    out = {}
    for i in range(n):
        slot, nw, ns, _z, ow, os_ = struct.unpack_from("<4H2I", b, 16 + 16 * i)
        out[slot] = ([struct.unpack_from("<6H4B", b, ow + 16 * j) for j in range(nw)],
                     [struct.unpack_from("<6f", b, os_ + 24 * k) for k in range(ns)])
    return out


class BodyWindows(unittest.TestCase):   # master task 3: a hit file window with pad[0] > 0 = a body window (radius / 2)
    def write(self, pad0):
        import struct
        import tempfile
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        os.makedirs(os.path.join(d, "out"))
        win = struct.pack("<6H4B", 0, 1, 1100, 3, 10, 2, 5, 0, pad0, 20) + struct.pack("<6H4B", 1, 1, 7, 1, 33, 0, 4, 0, 0, 0)
        seg = struct.pack("<12f", *([0, 150, 0] * 4))
        with open(os.path.join(d, "out", "h.bin"), "wb") as f:
            f.write(struct.pack("<4I", 0x48524B53, 1, 1, 0) + struct.pack("<4H2I", 736, 2, 2, 0, 32, 64) + win + seg)
        return d

    def test_blade_body_radius(self):
        from gmod import combatdata
        b = combatdata.build_blade(self.write(200), {"a333": 736}, hits="out/h.bin", body_win=True)
        w = b["a333"]["win"]
        self.assertEqual(w[0].r, 400)
        self.assertEqual(tuple(w[0]), (0, 1, 1100, 3, 10))
        self.assertFalse(hasattr(w[1], "r"))
        self.assertEqual(combatdata._val(w), "{{0,1,1100,3,10,r=400},{1,1,7,1,33}}")
        b = combatdata.build_blade(self.write(0), {"a333": 736}, hits="out/h.bin", body_win=True)
        self.assertEqual(combatdata._val(b["a333"]["win"]), "{{0,1,1100,3,10},{1,1,7,1,33}}")

    def test_blade_body_ellipsoid(self):
        """limit review: a window whose group is one of the body's own shapes at his root (K304, group 20) carries that shape"""
        from gmod import combatdata
        b = combatdata.build_blade(self.write(0), {"a333": 736}, hits="out/h.bin", body_win=True, shapes={3: (750, 300, 250)})
        self.assertEqual(combatdata._val(b["a333"]["win"]), "{{0,1,1100,3,10,r=750,h=300,up=250},{1,1,7,1,33}}")

    def test_segment_decimals(self):
        """gen/*_blade.lua keeps 3 decimals of the segments (0.001 cm): Final's file stays under the size GMod sends"""
        import struct
        from gmod import combatdata
        d = self.write(0)
        p = os.path.join(d, "out", "h.bin")
        with open(p, "r+b") as f:
            f.seek(64)
            f.write(struct.pack("<6f", 12.3456789, -0.0001, 150.0005, 7.1, -33.33349, 0))
        seg = combatdata.build_blade(d, {"a333": 736}, hits="out/h.bin")["a333"]["seg"]
        self.assertEqual(combatdata._val(seg[0]), "{12.346,0,150.001,7.1,-33.333,0}")

    def test_base_ignores_pad(self):
        """Sora's own sora_hits.bin carries body windows on ability slots (664 / 668 / 684 / 788): not read as radii here"""
        from gmod import combatdata
        b = combatdata.build_blade(self.write(200), {"a333": 736}, hits="out/h.bin")
        self.assertEqual(combatdata._val(b["a333"]["win"]), "{{0,1,1100,3,10},{1,1,7,1,33}}")


@unittest.skipUnless(os.path.isfile(MASTER_MOTION), "no Master bake out/forms/master_motion.bin (tools/Build-KH2.ps1)")
class MasterBake(unittest.TestCase):
    def model(self):
        from gmod import skrg
        if not hasattr(MasterBake, "_mdl"):
            MasterBake._mdl = skrg.read(os.path.join(VALOR_DIR, "master_model.bin"))
        return MasterBake._mdl

    def picked(self):
        from gmod import combatdata, forms
        return forms.pick_slots(gcompile.load_slots(), set(combatdata.skrm_slots(MASTER_MOTION)))

    def test_skeleton(self):
        """228 body + 12 + 12 weapon bones; the first 228 parents of P_EX100_TRIF.mdlx = skel.txt's (P_EX100)"""
        import subprocess
        import tempfile
        self.assertEqual(self.model().n_bones, 252)
        work = BAKE + ".work"
        exe = os.path.join(work, "cs", "sorabake", "sorabake.exe")
        kh2 = os.path.join(work, "kh2")
        if not (os.path.isfile(exe) and os.path.isdir(kh2)):
            self.skipTest("no work tree <bake>.work (cs/sorabake, kh2)")
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "master_skel.txt")
            subprocess.run([exe, "skel", "P_EX100_TRIF", out], cwd=d, env=dict(os.environ, SORABAKE_KH2=kh2), check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            vp = skel.read(out).parents
        self.assertEqual(vp[:228], skel.read(SKEL_TXT).parents)

    def test_alts(self):
        """both weapon chains carry the 24 Keyblade alts (as Valor's), each weapon group on one chain"""
        from gmod import skrg
        mdl = self.model()
        for r, what in VALOR_CHAINS:
            alts = {g.alt for g in mdl.groups if g.attr & skrg.ATTR_WEAPON and _group_bones(mdl, g) <= set(r)}
            self.assertEqual(alts, set(range(1, 25)), what)

    def test_slots(self):
        from gmod import combatdata
        m = combatdata.skrm_slots(MASTER_MOTION)
        self.assertEqual({s: m[s]["frames"] for s in MASTER_SLOTS if s in m}, MASTER_SLOTS)
        self.assertEqual(m[810]["loop"], 4)
        self.assertEqual(combatdata.runs(m[810]["bits"], combatdata.BIT_AIR), [(4, 11)])   # A160: range 1 from 4

    def test_absent(self):   # no High Jump motion, no roll (Forms.DEFS[4].roll = false rests on it)
        from gmod import combatdata
        m = combatdata.skrm_slots(MASTER_MOTION)
        self.assertNotIn(806, m)
        self.assertNotIn(838, m)

    def test_body_master(self):
        """DATA 00battle ptya pointer 4 (research R5): 16 rows in pick order, no Id 11, every ground row leaves the ground"""
        import json
        with open(BODY_MASTER, encoding="utf-8") as f:
            d = json.load(f)
        self.assertEqual(d["body"], "master")
        rows = [dict(zip(d["ptya"]["cols"], r)) for r in d["ptya"]["rows"]]
        self.assertEqual([r["id"] for r in rows], [0, 6, 4, 5, 1, 7, 58, 25, 8, 10, 20, 22, 9, 23, 24, 21])   # table order measured (R5 groups 23 with 20 / 22)
        for r in rows:
            if not r["flag"] & 1:
                self.assertGreater(r["jump"], 0, r["id"])
                self.assertFalse(r["flag"] & 4, r["id"])   # no ground FINISHER row

    def test_d334_body(self):
        """D334 (slot 736): body windows only, group 3 = the sphere r 400 cm (pad0 = r / 2), one shape -> base == tip
        (DATA P_EX100_TRIF.mset / .mdlx via sorabake, unknowns-b section 2)"""
        w, seg = _skrh(os.path.join(VALOR_DIR, "master_hits_r.bin"))[736]
        self.assertEqual([(x[0], x[1], x[2], x[3], x[8], x[9]) for x in w],
                         [(20, 210, 1100, 3, 200, 20), (210, 218, 1101, 3, 200, 0)])
        for g in range(20, 219):
            self.assertEqual(seg[g][:3], seg[g][3:], g)
        self.assertNotIn(736, _skrh(os.path.join(VALOR_DIR, "master_hits_l.bin")))

    def test_blade_windows(self):
        """the Keyblade windows of the four named swings per hand (DATA W_EX010_TRIF_R / _L.mset via sorabake, measured
        2026-12-14); pad0 0 = a Keyblade window"""
        got = {}
        for h in "rl":
            t = _skrh(os.path.join(VALOR_DIR, f"master_hits_{h}.bin"))
            got[h] = {s: [x[:4] for x in t[s][0]] for s in (724, 728, 732, 740) if s in t}
            self.assertFalse([x for s in got[h] for x in t[s][0] if x[8]])
        self.assertEqual(got["r"], {724: [(24, 42, 1060, 6)], 728: [(31, 44, 1062, 6)],
                                    732: [(5, 15, 1252, 6), (36, 49, 1254, 6), (52, 63, 1255, 6), (104, 120, 1256, 5)],
                                    740: [(20, 39, 1077, 6)]})
        self.assertEqual(got["l"], MASTER_L)

    # ---------------------------------------------------------------- master task 3
    def test_master_combat(self):
        from gmod import combatdata
        c = combatdata.build_combat(BAKE, self.picked(), body="master", motion="out/forms/master_motion.bin")
        self.assertEqual(len(c["ptya"]), 16)
        self.assertEqual([combatdata.motion_name(r["motion"]) for r in c["ptya"].values() if r["id"] == 5], ["a334"])
        self.assertEqual({n: c["motion"][n]["frames"] for n in ("a330", "a331", "a332", "a333", "a334", "a160")},
                         {"a330": 60, "a331": 64, "a332": 132, "a333": 254, "a334": 52, "a160": 12})
        self.assertEqual(c["motion"]["a160"]["free_from"], 4)
        self.assertEqual(c["motion"]["a333"]["move"], (0, 200))   # formroot: D334, he walks while he spins
        self.assertEqual(len(c["motion"]["a332"]["fins"]), 2)     # formroot: D-MF-10
        self.assertEqual((c["atkp"][1100]["power"], c["atkp"][1100]["interval"], c["atkp"][1100]["drive"]), (10, 20, 1))
        self.assertEqual((c["atkp"][1101]["power"], c["atkp"][1101]["drive"]), (150, 9))

    def test_master_blade(self):
        b = gcompile.form_blade(BAKE, "master", self.picked())
        self.assertEqual([(tuple(w), w.r) for w in b["r"]["a333"]["win"]],
                         [((20, 210, 1100, 3, 10), 400), ((210, 218, 1101, 3, 150), 400)])
        self.assertNotIn("a333", b["l"])
        self.assertFalse([1 for h in "rl" for n in b[h] if n != "a333" for w in b[h][n]["win"] if hasattr(w, "r")])

    def test_master_keyblades(self):
        from gmod import forms, kbshared   # keyblades task 10: two animation models + every set's mesh per hand
        sets = [st for st, _, _ in forms.KEYBLADES]
        for hand in kbshared.BODIES["master"]:
            a, ms = kbshared.form_plans("master", hand, sets)
            self.assertEqual(a["model"], f"kb/anim_master_{hand}")
            self.assertEqual([m["model"] for m in ms], [f"kb/{s}_master_{hand}" for s in sets])


# ---------------------------------------------------------------- GMODHearts limit task 1: the Limit bake (form_limit)
LIMIT_MOTION = os.path.join(VALOR_DIR, "limit_motion.bin")
LIMIT_HITS = os.path.join(VALOR_DIR, "limit_hits.bin")
BODY_LIMIT = os.path.join(BAKE, "params", "body_limit.json")
# (slot, frames): DATA P_EX100_KH1F.mset; a different value = stop and report
LIMIT_SLOTS = {0: 300, 4: 72, 8: 32, 14: 26, 18: 32, 22: 26, 162: 30, 164: 60, 168: 70, 215: 6, 604: 48, 608: 56, 612: 72, 616: 100,
               620: 98, 648: 56, 656: 56, 692: 60, 724: 60, 728: 60, 732: 86, 764: 60, 838: 52, 844: 28, 848: 54, 852: 82, 884: 170,
               888: 60, 892: 60, 896: 60, 900: 60, 904: 60, 908: 80, 924: 24, 928: 52, 932: 86, 936: 62, 964: 18, 968: 14,
               972: 16, 976: 12, 980: 16, 984: 110, 988: 66, 992: 66}


@unittest.skipUnless(os.path.isfile(LIMIT_MOTION), "no Limit bake out/forms/limit_motion.bin (tools/Build-KH2.ps1)")
class LimitBake(unittest.TestCase):
    def skrm(self):
        from gmod import combatdata
        return combatdata.skrm_slots(LIMIT_MOTION)

    def test_slots(self):
        m = self.skrm()
        self.assertEqual({s: m[s]["frames"] for s in LIMIT_SLOTS if s in m}, LIMIT_SLOTS)
        for s in (210, 806, 736):   # no drive-in, no High Jump, no A333
            self.assertNotIn(s, m)

    def test_bits(self):
        """bit 27 = NO_HIT, bit 16 = the first follow-up range, bit 3 = no gravity (inclusive runs)"""
        from gmod.combatdata import runs
        m = self.skrm()
        r = lambda s, b: runs(m[s]["bits"], b)
        for s in (844, 924, 928, 932, 964, 968, 972, 976, 980):
            self.assertEqual(r(s, 27), [(0, m[s]["frames"] - 1)], s)
        ends = {848: 12, 852: 48, 884: 120, 908: 42, 984: 19, 988: 10, 992: 10, 620: 48}
        for s, e in ends.items():   # the end GFR itself: in or out is the bake's rounding, +-1
            self.assertEqual((len(r(s, 27)), r(s, 27)[0][0]), (1, 0), s)
            self.assertLessEqual(abs(r(s, 27)[0][1] - e), 1, s)
        self.assertEqual((r(848, 16)[0][0], r(936, 16)[0][0]), (16, 0))
        self.assertEqual((r(984, 3)[0][0], r(988, 3)[0][0]), (16, 0))

    def test_triggers(self):
        m = self.skrm()
        t = lambda s, i: [(f, p1) for f, tid, p1, _ in m[s]["ft"] if tid == i]
        self.assertEqual([[f for f, _ in t(s, 9)] for s in (928, 932, 984)], [[8], [27], [28]])
        self.assertEqual((t(988, 7), t(992, 7)), ([(2, 100)], [(2, 100)]))

    def test_body_limit(self):
        import json
        with open(BODY_LIMIT, encoding="utf-8") as f:
            d = json.load(f)
        rows = [dict(zip(d["ptya"]["cols"], r)) for r in d["ptya"]["rows"]]
        by = {r["id"]: r["motion"] for r in rows}
        self.assertEqual((d["body"], len(rows)), ("limit", 21))
        self.assertEqual((by[11], by[12]), (173, 173))
        self.assertEqual([by[i] for i in range(52, 57)], [242, 243, 244, 245, 246])
        self.assertEqual({r["ability"] for r in rows}, {0})

    def test_hits(self):
        from gmod import combatdata, msetraw
        b = combatdata.build_blade(BAKE, {"a300": 604, "a301": 608, "a302": 612, "a303": 616, "a304": 620, "guard": 692, "k401": 848,
                                          "k402": 852, "k410": 884}, hits="out/forms/limit_hits.bin", body_win=True,
                                   shapes=msetraw.body_shapes(BAKE, "P_EX100_KH1F"))
        w = {n: [tuple(x)[:4] for x in v["win"]] for n, v in b.items()}
        self.assertIn((15, 23, 126, 1), w["a300"])
        self.assertIn((20, 32, 127, 1), w["a301"])
        self.assertTrue({(20, 32, 128, 1), (38, 47, 147, 1)} <= set(w["a302"]))
        self.assertIn((34, 47, 1877, 2), w["a303"])
        self.assertIn((1, 35, 161, 2), w["guard"])
        self.assertEqual([x[0:2] for x in w["k401"] if x[2] == 1878], [(4, 27)])
        self.assertEqual([x[0:2] for x in w["k402"] if x[2] == 1879], [(16, 48)])
        self.assertEqual(len([x for x in w["k410"] if x[2] in range(1883, 1890)]), 7)
        body = [x for x in b["a304"]["win"] if x[2] == 1870]
        self.assertEqual([(x[0], x[1], x[3]) for x in body], [(30, 48, 20)])
        self.assertEqual((body[0].r, body[0].h, body[0].up), (750, 300, 250))   # P_EX100_KH1F.mdlx collision group 20, an ellipsoid


class LimitConvert(unittest.TestCase):
    """limit task 4: made-up data (no Limit bake needed)"""

    def test_names(self):
        from gmod import combatdata
        n = combatdata.motion_name
        self.assertEqual([n(i) for i in (211, 213, 221, 227, 231, 234, 241, 248)],
                         ["k400", "k402", "k410", "k416", "k420", "k423", "k430", "k437"])
        self.assertEqual([n(i) for i in (151, 183, 214, 220, 56)], ["a300", "a332", "m214", "m220", "m056"])
        sl = gcompile.load_slots()
        for name, s in sl.items():
            if name[0] == "k" and name[1:].isdigit():
                self.assertEqual(n(s // 4), name)
                self.assertEqual(s % 4, 0)

    def test_one_chain(self):
        from gmod import forms
        self.assertEqual(forms.n_chains("limit"), 1)
        from gmod import kbshared
        self.assertEqual(kbshared.BODIES["limit"], ("r",))
        a, ms = kbshared.form_plans("limit", "r", ["00", "m0"])
        self.assertEqual([a["model"]] + [m["model"] for m in ms], ["kb/anim_limit_r", "kb/00_limit_r", "kb/m0_limit_r"])
        self.assertTrue(forms.FORMS["limit"]["optional"])
        self.assertIn(os.path.join("out", "forms/limit_hits.bin"), forms.form_files("limit"))
        self.assertEqual(forms.n_chains("valor"), 2)

    def test_stats(self):
        import json
        import tempfile
        from gmod import combatdata
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "a.json")
            with open(p, "w", encoding="utf-8") as f:
                json.dump({"cols": ["Id", "SubId", "CriticalAdjust", "HpDrain"],
                           "rows": [[5, 0, 1, 8], [5, 1, 0, 3], [6, 0, 0, 0], [7, 0, 1, 2]]}, f)
            a = {5: {"subs": [{}, {}]}, 6: {}}
            combatdata.add_stats(a, p)
        self.assertEqual(a, {5: {"stat": 1, "drain": 8, "subs": [{"stat": 1, "drain": 8}, {"drain": 3}]}, 6: {}})

    def test_failed_form_costs_only_itself(self):
        """an optional form whose build fails: its files gone, no exception; a fixed form still stops the convert"""
        import tempfile
        import types
        with tempfile.TemporaryDirectory() as d:
            gen = os.path.join(d, "lua", "kh2sora", "gen")
            os.makedirs(gen)
            for fn in ("limit_combat.lua", "valor_combat.lua", "forms.lua"):
                open(os.path.join(gen, fn), "w").close()
            args = types.SimpleNamespace(out=d, bake=os.path.join(d, "none"), scale=1)
            self.assertIsNone(gcompile.try_form(args, "limit", None, gen, {}, None, ["00"]))
            self.assertEqual(sorted(os.listdir(gen)), ["forms.lua", "valor_combat.lua"])
            with self.assertRaises((Exception, SystemExit)):
                gcompile.try_form(args, "valor", None, gen, {}, None, ["00"])


# ---------------------------------------------------------------- GMODHearts wisdom tasks 1 / 3: the Wisdom bake (form_wisdom)
WISDOM_MOTION = os.path.join(VALOR_DIR, "wisdom_motion.bin")
BODY_WISDOM = os.path.join(BAKE, "params", "body_wisdom.json")
# (slot, frames): DATA P_EX100_MAGF.mset (our notes W3); a different value = stop and report
WISDOM_SLOTS = {0: 142, 4: 142, 8: 136, 14: 52, 18: 32, 22: 26, 162: 30, 215: 6, 604: 62, 616: 140, 724: 62, 814: 60, 818: 36}
WISDOM_SHOTS = {604: [(10, 25), (20, 26), (30, 27)],
                616: [(16, 28), (22, 29), (28, 30), (34, 31), (40, 32), (50, 33), (54, 34), (58, 35), (80, 36), (82, 37), (84, 38),
                      (86, 39), (88, 40)],
                724: [(10, 41), (20, 42), (30, 43)]}


@unittest.skipUnless(os.path.isfile(WISDOM_MOTION), "no Wisdom bake out/forms/wisdom_motion.bin (tools/Build-KH2.ps1)")
class WisdomBake(unittest.TestCase):
    def skrm(self):
        from gmod import combatdata
        return combatdata.skrm_slots(WISDOM_MOTION)

    def test_slots(self):
        m = self.skrm()
        self.assertEqual({s: m[s]["frames"] for s in WISDOM_SLOTS if s in m}, WISDOM_SLOTS)
        for s in (692, 806, 838):   # no Guard, no High Jump, no roll (Forms.DEFS[2] rests on it)
            self.assertNotIn(s, m)

    def test_bits(self):
        """range 41 = bit 17 (move while attacking), 42 = bit 18 (keep momentum), 50 = bit 21, 11 = bit 11, 3 = bit 3"""
        from gmod.combatdata import runs
        m = self.skrm()
        r = lambda s, b: runs(m[s]["bits"], b)
        self.assertEqual((r(604, 17), r(604, 18), r(604, 11)), ([(0, 46)], [(0, 61)], [(36, 61)]))
        self.assertEqual((r(616, 17), r(616, 21), r(616, 11)), ([(10, 80)], [(92, 124)], []))
        self.assertEqual((r(724, 17), r(724, 3), r(724, 1), r(724, 11), r(724, 21)), ([(0, 61)], [(16, 40)], [], [], []))
        for s in (0, 4, 8, 22):
            self.assertEqual(r(s, 18), [(0, m[s]["frames"] - 1)], s)

    def test_shot_triggers(self):   # frame trigger 1, p1 = the body effect element 25..43
        m = self.skrm()
        for s, want in WISDOM_SHOTS.items():
            self.assertEqual([(f, p1) for f, tid, p1, _ in m[s]["ft"] if tid == 1 and 25 <= p1 <= 43], want, s)

    def test_jump_row(self):   # take-off at GFR 7 (frame trigger 0), range 1 from 11
        from gmod.combatdata import runs, BIT_AIR
        m = self.skrm()[14]
        self.assertIn(7, [f for f, tid, _, _ in m["ft"] if tid == 0])
        self.assertEqual(runs(m["bits"], BIT_AIR)[0][0], 11)

    def test_body_wisdom(self):
        import json
        with open(BODY_WISDOM, encoding="utf-8") as f:
            d = json.load(f)
        self.assertEqual(d["body"], "wisdom")
        self.assertEqual([dict(zip(d["ptya"]["cols"], r))["id"] for r in d["ptya"]["rows"]], [3, 5, 1, 9, 40])

    def test_wisdom_combat(self):
        from gmod import combatdata, forms, skrp
        p = forms.pick_slots(gcompile.load_slots(), set(self.skrm()))
        c = combatdata.build_combat(BAKE, p, body="wisdom", motion="out/forms/wisdom_motion.bin", shots=True)
        combatdata.shot_tips(skrp.Pose(os.path.join(VALOR_DIR, "wisdom_pose.bin")), p, c["motion"])
        self.assertEqual([r["id"] for r in c["ptya"].values()], [3, 5, 1, 9, 40])
        m = c["motion"]
        self.assertEqual({n: len(m[n]["shots"]) for n in ("a300", "a303", "a330")}, {"a300": 3, "a303": 13, "a330": 3})
        self.assertEqual((m["a300"]["move"], m["a330"]["nograv"]), ((0, 46), (16, 40)))
        for n in ("a300", "a303", "a330"):
            self.assertEqual(sorted(m[n]["tip"]), [g for g, _ in m[n]["shots"]])
        self.assertEqual({k: (v["power"], v["react"], v["stat"]) for k, v in c["shot"].items()},
                         {0: (20, 3, 1), 768: (25, 3, 1), 1280: (100, 7, 1)})

    def test_wisdom_model(self):   # 228 body bones + ONE Keyblade chain, the Kingdom Key on it
        from gmod import skrg
        mdl = skrg.read(os.path.join(VALOR_DIR, "wisdom_model.bin"))
        self.assertEqual(mdl.n_bones, 240)
        self.assertTrue(gcompile.kb_groups(mdl, {"first": 228, "alt": 1}))

    def test_base_qrun(self):   # base Sora's Quick Run motions, and the roll's hand-over trigger 34 at GFR 10
        from gmod import combatdata
        m = combatdata.skrm_slots(os.path.join(BAKE, "out", "sora_motion.bin"))
        self.assertEqual((m[814]["frames"], m[818]["frames"]), (60, 36))
        self.assertIn(10, [f for f, tid, _, _ in m[838]["ft"] if tid == 34])


# ---------------------------------------------------------------- final task 1: Final Form's bake (our notes 2b, 3, 3b)
FINAL_MOTION = os.path.join(VALOR_DIR, "final_motion.bin")
BODY_FINAL = os.path.join(BAKE, "params", "body_final.json")
FINAL_SLOTS = {0: 160, 4: 64, 8: 48, 12: 48, 16: 36, 20: 32, 160: 30, 215: 6, 604: 96, 608: 68, 612: 140, 616: 140, 724: 100, 728: 48,
               732: 180, 820: 60, 824: 60, 828: 60, 832: 100}   # GFR; 616 = 560 would be the old x2 bake
FINAL_R = {604: [(8, 17, 1390), (32, 42, 1392), (55, 64, 1394), (64, 72, 1396), (76, 84, 1398)], 608: [(8, 64, 1400)],
           612: [(4, 30, 1404), (30, 74, 1404), (84, 93, 1423), (100, 109, 1425), (116, 125, 1427)], 616: [(11, 50, 1402), (83, 112, 1458)],
           724: [(0, 36, 1405), (42, 53, 1407), (56, 69, 1409), (74, 91, 1411)], 728: [(11, 45, 1413)],
           732: [(4, 27, 1415), (32, 85, 1417), (89, 118, 1419), (142, 165, 1421)]}
FINAL_L = {604: [(19, 28, 1391), (55, 64, 1393), (68, 76, 1395), (80, 89, 1397)], 608: [(8, 64, 1399)], 616: [(11, 50, 1401), (83, 112, 1457)],
           724: [(0, 36, 1406), (49, 61, 1408), (74, 91, 1410)], 728: [(8, 47, 1412)],
           732: [(4, 27, 1414), (32, 85, 1416), (89, 118, 1418), (142, 165, 1420)]}


@unittest.skipUnless(os.path.isfile(FINAL_MOTION) and os.path.isfile(BODY_FINAL), "no Final bake (Build-KH2 step form_final)")
class FinalBake(unittest.TestCase):
    def hits(self, hand):
        return _skrh(os.path.join(VALOR_DIR, f"final_hits_{hand}.bin"))

    def test_skeleton(self):
        from gmod import skrg
        self.assertEqual(skrg.read(os.path.join(VALOR_DIR, "final_model.bin")).n_bones, 252)
        import subprocess
        import tempfile
        exe, kh2 = os.path.join(BAKE + ".work", "cs", "sorabake", "sorabake.exe"), os.path.join(BAKE + ".work", "kh2")
        if not (os.path.isfile(exe) and os.path.isdir(kh2)):
            self.skipTest("no work tree <bake>.work (cs/sorabake, kh2)")
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "final_skel.txt")
            subprocess.run([exe, "skel", "P_EX100_ULTF", out], cwd=d, env=dict(os.environ, SORABAKE_KH2=kh2), check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self.assertEqual(skel.read(out).parents[:228], skel.read(SKEL_TXT).parents)

    def test_slots(self):
        from gmod import combatdata
        m = combatdata.skrm_slots(FINAL_MOTION)
        self.assertEqual({s: m[s]["frames"] for s in FINAL_SLOTS if s in m}, FINAL_SLOTS)
        self.assertEqual((m[12]["loop"], m[16]["loop"]), (24, 20))
        self.assertEqual([m[s]["loop"] for s in (820, 824, 828, 832)], [0, 0, 0, 0])

    def test_absent(self):   # no High Jump, Aerial Dodge, roll, Guard or Quick Run of his own; the drive-in is base Sora's
        from gmod import combatdata
        m = combatdata.skrm_slots(FINAL_MOTION)
        self.assertEqual([s for s in (210, 620, 736, 692, 168, 806, 810, 814, 818, 838) if s in m], [])

    def test_body_final(self):
        import json
        with open(BODY_FINAL, encoding="utf-8") as f:
            d = json.load(f)
        self.assertEqual(d["body"], "final")
        rows = [dict(zip(d["ptya"]["cols"], r)) for r in d["ptya"]["rows"]]
        self.assertEqual([r["id"] for r in rows], [0, 2, 3, 6, 4, 5, 32, 1, 7, 8, 9, 10])   # no Id 11: Square is no Guard

    def test_final_combat(self):
        """the converter's table = the numbers the Lua tests use (tests/fixtures/combat_ref.lua final)"""
        from gmod import combatdata, forms
        p = forms.pick_slots(gcompile.load_slots(), set(combatdata.skrm_slots(FINAL_MOTION)))
        m = combatdata.build_combat(BAKE, p, body="final", motion="out/forms/final_motion.bin")["motion"]
        self.assertEqual((m["a302"]["fins"][0], m["a332"]["fins"][0]), ((60, 72), (77, 89)))
        self.assertEqual({n: m[n].get("combo_from") for n in ("a300", "a301", "a330", "a331")}, {"a300": 82, "a301": 54, "a330": 84, "a331": 28})
        self.assertEqual({n: m[n].get("cmdlock") for n in ("a300", "a301", "a302", "a303", "a330", "a331", "a332")},
                         {"a300": 8, "a301": 8, "a302": 16, "a303": 60, "a330": 16, "a331": 16, "a332": 32})
        self.assertEqual({n: m[n]["nograv"][0] for n in ("a303", "a330", "a332")}, {"a303": 16, "a330": 16, "a332": 16})
        self.assertEqual((m["a303"]["move"], m["a303"]["keep"], m["jump"]["free_from"], m["jump"]["move"], "keep" in m["jump"]),
                         ((16, 36), (16, 36), 24, (0, 8), False))
        self.assertEqual((m["glide"]["frames"], m["hover"]["frames"], m["glide"]["free_from"]), (60, 100, 0))

    def test_blade_windows(self):
        for hand, want in (("r", FINAL_R), ("l", FINAL_L)):
            t = self.hits(hand)
            got = {s: [tuple(x[:3]) for x in t[s][0] if x[8] == 0 and x[4] > 0] for s in want if s in t}
            self.assertEqual({s: sorted(w) for s, w in got.items()}, {s: sorted(w) for s, w in want.items()}, hand)
            # Power 0 rows (atkp 162, research 3b): no damage, over these swings and the hover
            zero = {s: [tuple(x[:3]) for x in t[s][0] if x[4] == 0] for s in t}
            self.assertEqual({s: w for s, w in zero.items() if w},
                             {604: [(55, 84 if hand == "r" else 89, 162)], 612: [(4, 125, 162)], 732: [(4, 165, 162)], 832: [(1, 100, 162)]}, hand)

    def test_blades_outside_swings(self):
        """the floating Keyblades hit in jump, fall, land, E212 and the glides (research 3b)"""
        for hand, j in (("r", 0), ("l", 1)):
            t = self.hits(hand)
            first = {s: t[s][0][0][:3] for s in (12, 16, 20, 160, 820, 824, 828)}
            self.assertEqual({s: w[2] for s, w in first.items()},
                             {12: 1273 + j, 16: 1275 + j, 20: 1277 + j, 160: 1389 - j, 820: 1281 + j, 824: 1281 + j, 828: 1281 + j}, hand)
            self.assertEqual(first[12][:2], (2, 12))

    def test_e303_body(self):
        """E303 (slot 616): body windows 1456 (group 2) and 1737 (group 19) in the right file, pad0 > 0 = r / 2. The mset
        has 112..124: sorabake starts a body window after a Keyblade window (83..112) it overlaps (one segment a frame)"""
        w = [x for x in self.hits("r")[616][0] if x[8] > 0]
        self.assertEqual([tuple(x[:4]) for x in w], [(52, 82, 1456, 2), (113, 124, 1737, 19)])
        self.assertFalse([x for x in self.hits("l")[616][0] if x[8] > 0])


if __name__ == "__main__":
    unittest.main()
