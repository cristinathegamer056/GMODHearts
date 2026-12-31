"""A KH2 actor that is not Sora as GMod models (plan 3 Task 2, builder/gmod/actor.py): bake reader, model plan (two parts),
KH2's animated bone scale (scale-to-zero parts = bodygroups switched by scaleparts events; other scale = scaleparts.soft +
a WARNING), and the per-frame vertex check (tools/actor_check.py).

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_actor.py
Made-up inputs only, except:
  GMODSORA_BAKE=<Build-KH2 output with out/boss/roxas>           Roxas' own bake numbers (DATA)
  GMODSORA_BOSS_ADDON=<convert --out with models/kh2sora/boss>   + the compiled models: the vertex check on slots 0 / 201
"""
import io
import os
import struct
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from types import SimpleNamespace

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
ROOT = os.path.normpath(os.path.join(BUILDER, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
sys.path.insert(0, os.path.join(ROOT, "tools"))
from gmod import actor, combatdata, qc, skrg, skrp  # noqa: E402

BAKE = os.environ.get("GMODSORA_BAKE") or ""
BOSS = os.path.join(BAKE, "out", "boss", "roxas")
ADDON = os.environ.get("GMODSORA_BOSS_ADDON") or ""


def info(parents, weighted, tris=()):
    """the fields plan() reads: every bone in `weighted` carries vertices"""
    w = [1 if b in weighted else 0 for b in range(len(parents))]
    return {"name": "ex330", "bones": len(parents), "parents": parents, "weights": w, "tri_bones": list(tris)}


def chain(n, root=-1, first=0):
    return [root if i == 0 else first + i - 1 for i in range(n)]


class Plan(unittest.TestCase):
    def test_plan_one_model(self):
        p = actor.plan(info(chain(90), set(range(90))))
        self.assertEqual(p, [{"model": "ex330", "bones": list(range(90))}])

    def test_plan_split(self):
        # a body chain 0..5; limbs of 60 bones under 5, 60 under 5, 60 under 3: 186 bones
        parents = chain(6) + chain(60, 5, 6) + chain(60, 5, 66) + chain(60, 3, 126)
        p = actor.plan(info(parents, set(range(186))))
        self.assertEqual([m["model"] for m in p], ["ex330", "ex330_2"])
        a, b = set(p[0]["bones"]), set(p[1]["bones"])
        self.assertLessEqual(len(a), 128)
        self.assertLessEqual(len(b), 128)
        self.assertEqual(a | b, set(range(186)))
        for m in (a, b):   # every bone's parent is in its own model: the shared chain is in both
            self.assertTrue(all(parents[x] < 0 or parents[x] in m for x in m))

    def test_plan_split_seam_triangle(self):
        """a triangle across the seam must fit in one model: the second one also gets its body bone"""
        parents = chain(6) + chain(60, 5, 6) + chain(60, 5, 66) + chain(60, 3, 126)
        p = actor.plan(info(parents, set(range(186)), tris=[(5, 126), (70, 71)]))
        for t in ((5, 126), (70, 71)):
            self.assertTrue(any(set(t) <= set(m["bones"]) for m in p), t)

    def test_plan_no_dead_bones(self):
        parents = [-1, 0, 1, 1, 2, 4, -1]
        self.assertEqual(actor.plan(info(parents, {2, 5})), [{"model": "ex330", "bones": [0, 1, 2, 4, 5]}])

    def test_plan_joins_weightless_bones(self):
        p = actor.plan(info(chain(220), set(range(1, 220, 2))))
        self.assertEqual(p, [{"model": "ex330", "bones": [0] + list(range(1, 220, 2))}])

    def test_plan_no_split_fits(self):
        with self.assertRaises(ValueError):
            actor.plan(info(chain(300), set(range(300))))


# ---------------------------------------------------------------- a made-up bake
def mat(s=(1, 1, 1), t=(0, 0, 0)):
    """KH2 rows r0..r3 (row form) of a bone scaled s along its own axes, at t"""
    return struct.pack("<12f", s[0], 0, 0, 0, s[1], 0, 0, 0, s[2], *t)


def write_bake(d, slots, parents=(-1, 0, 0), pose2=None):
    """bones: 0 root, 1 and 2 under it at y 10 / y 20; triangle A on bone 1, B on bone 2 (one influence each); a third dead
    weapon bone. slots = {slot: [per frame {bone: scale}]} (set 1, pose.bin); pose2 = the same for set 2 (pose_2.bin)"""
    nb = len(parents) + 1
    with open(os.path.join(d, "skel.txt"), "w", encoding="ascii") as f:
        f.write("# made up: %d bones. idx parent depth kids infl | bind world x y z\n" % len(parents))
        for i, p in enumerate(parents):
            f.write("%3d %4d  0  0     3 |     0.00 %8.2f     0.00\n" % (i, p, 10.0 * i))
    tris = [(1, ((0, 0, 0), (2, 0, 0), (0, 2, 0))), (2, ((0, 0, 0), (2, 0, 0), (0, 0, 2)))]
    verts = b"".join(struct.pack("<2I2f", 3 * i + k, 1, 0.1 * k, 0.1 * i) for i in range(2) for k in range(3))
    infl = b"".join(struct.pack("<I4f", b, x, y, z, 1) for b, ps in tris for x, y, z in ps)
    head = struct.pack("<8I", skrg.MAGIC, 1, nb, 1, 1, 6, 6, 6)
    off = 32 + 16 + 16 + len(verts) + len(infl) + 24
    with open(os.path.join(d, "model.bin"), "wb") as f:
        f.write(head + struct.pack("<4I", 1, 1, off, 0) + struct.pack("<4I", 0, 0, 0, 6) + verts + infl
                + struct.pack("<6I", 0, 1, 2, 3, 4, 5) + b"\xff" * 4)

    def pose(path, sl):
        dirs, body, o = b"", b"", 16 + 8 * len(sl)
        for s, frames in sorted(sl.items()):
            dirs += struct.pack("<HHI", s, len(frames), o + len(body))
            for fr in frames:
                for b in range(nb):
                    v = fr.get(b, 1)
                    body += mat(v if isinstance(v, tuple) else (v, v, v), (0, 10.0 * b if b < len(parents) else 0, 0))
        with open(path, "wb") as f:
            f.write(struct.pack("<4I", skrp.MAGIC, 1, len(sl), nb) + dirs + body)

    def motion(path, sl):
        ent, data, o = b"", b"", 16 + 24 * len(sl)
        for s, frames in sorted(sl.items()):
            ent += struct.pack("<4H3IHH", s, len(frames) - 1, 0, 0, 0, o + len(data), 0, 0, 0)
            data += b"\0" * 4 * len(frames)
        with open(path, "wb") as f:
            f.write(struct.pack("<4I", combatdata.SKRM_MAGIC, 1, len(sl), 0) + ent + data)

    pose(os.path.join(d, "pose.bin"), slots)
    motion(os.path.join(d, "motion.bin"), slots)
    if pose2:
        pose(os.path.join(d, "pose_2.bin"), pose2)
        motion(os.path.join(d, "motion_2.bin"), pose2)


def frames(n, scaled=None, bone=2, s=0.003):
    """n frames; bone scaled by s on the frames in `scaled`"""
    return [{bone: s} if scaled and t in scaled else {} for t in range(n)]


class ReadInfo(unittest.TestCase):
    def test_read_info_both_sets(self):
        with tempfile.TemporaryDirectory() as t:
            write_bake(t, {0: frames(5), 201: frames(7)}, pose2={0: frames(4), 212: frames(3)})
            i = actor.read_info(t, "roxas")
        self.assertEqual((i["name"], i["bones"], i["meshes"]), ("roxas", 4, 1))
        self.assertEqual(i["seqs"], {"p000": 4, "p201": 6, "p000_161": 3, "p212_161": 2})
        self.assertEqual(i["parents"], [-1, 0, 0, -1])
        self.assertEqual(i["tri_bones"], [(1,), (2,)])
        self.assertEqual(actor.plan(i), [{"model": "roxas", "bones": [0, 1, 2]}])

    def test_seq_names(self):
        self.assertEqual((actor.seq_name(0), actor.seq_name(201, 1), actor.seq_name(212, 161)), ("p000", "p201", "p212_161"))


class ScaleParts(unittest.TestCase):
    """KH2 animates bone scale; Source bones carry none (research s16 must-carry 2)"""

    def analyse(self, slots, pose2=None):
        with tempfile.TemporaryDirectory() as t:
            write_bake(t, slots, pose2=pose2)
            lines = []
            a = actor.analyse(t, "roxas", log=lines.append)
        return a, lines

    def test_scale_zero_part(self):
        """a bone scaled to 0.003 for frames 10-38 becomes a bodygroup off for those frames"""
        a, lines = self.analyse({0: frames(30), 201: frames(50, range(10, 39))})
        sp = a["scaleparts"]
        self.assertEqual(len(sp["groups"]), 1)
        g = sp["groups"][1]
        self.assertEqual((g["model"], g["bones"], g["bodygroup"]), ("boss/roxas", [2], 1))
        self.assertEqual(sp["events"][201], {0: [[1, True]], 10: [[1, False]], 39: [[1, True]]})
        self.assertEqual(sp["events"][0], {0: [[1, True]]})   # every slot states every group at frame 0
        self.assertEqual(sp["soft"], {})
        self.assertFalse([ln for ln in lines if "WARNING" in ln])

    def test_zero_part_in_set_2(self):
        """set 2's own slots (pose_2.bin) carry their own events: a part hidden all through one"""
        a, _ = self.analyse({0: frames(30)}, pose2={0: frames(20, range(20), s=0.001)})
        sp = a["scaleparts"]
        self.assertEqual(sp["sets"][161]["events"][0], {0: [[1, False]]})
        self.assertEqual(sp["events"][0], {0: [[1, True]]})

    def test_soft_scale_listed(self):
        """a bone scaled 0.2-1.0 (not near zero) is listed in scaleparts.soft with a WARNING (Source cannot scale it)"""
        a, lines = self.analyse({0: frames(30), 201: frames(40, range(5, 20), s=0.5)})
        sp = a["scaleparts"]
        self.assertEqual(sp["groups"], {})
        self.assertEqual(sp["soft"][201]["b002"]["frames"], [[5, 19]])
        self.assertAlmostEqual(sp["soft"][201]["b002"]["min"], 0.5, places=4)
        warn = [ln for ln in lines if ln.startswith("WARNING boss roxas: ")]
        self.assertEqual(len(warn), 1)
        self.assertIn("b002", warn[0])
        self.assertIn("Source cannot scale", warn[0])

    def test_one_axis_squash_is_soft(self):
        """a bone flattened along one axis only (Roxas' b212 in p201: x 0.003, y z 1) still shows: soft, not hidden"""
        a, _ = self.analyse({0: frames(30), 201: frames(40, range(10, 20), s=(0.003, 1, 1))})
        self.assertEqual(a["scaleparts"]["groups"], {})
        self.assertEqual(a["scaleparts"]["soft"][201]["b002"]["frames"], [[10, 19]])

    def test_soft_keys_per_frame(self):
        """plan 3 Task 3 (Task 2 project decision): the soft bones carry per-frame ManipulateBoneScale factors from their first
        to their last soft frame (D-T7-1 as Sora's scalekeys.py: Source bone axes = skel.KH2_TO_SOURCE of KH2's)"""
        a, _ = self.analyse({0: frames(30), 201: frames(40, range(5, 20), s=0.5)})
        e = a["scaleparts"]["soft"][201]["b002"]
        self.assertEqual(e["from"], 5)
        self.assertEqual(len(e["f"]), 3 * 15)
        self.assertTrue(all(abs(v - 0.5) < 1e-4 for v in e["f"]))
        # one axis: KH2 x -> Source y (KH2_TO_SOURCE rows: Source x = KH2 z, y = KH2 x, z = KH2 y)
        a, _ = self.analyse({0: frames(30), 201: frames(40, range(10, 20), s=(0.003, 1, 1))})
        e = a["scaleparts"]["soft"][201]["b002"]
        self.assertEqual((e["from"], len(e["f"])), (10, 30))
        self.assertEqual([round(v, 4) for v in e["f"][:3]], [1.0, 0.003, 1.0])

    def test_soft_keys_span_every_run(self):
        """two soft runs: one key list from the first run's start to the last run's end (frames between are ~1)"""
        sc = {t: v for t, v in zip(range(10, 16), (0.6, 0.3, 0.05, 0.003, 0.05, 0.4))}
        fr = [{2: sc[t]} if t in sc else {} for t in range(30)]
        a, _ = self.analyse({0: frames(30), 201: fr})
        e = a["scaleparts"]["soft"][201]["b002"]
        self.assertEqual((e["from"], len(e["f"]) // 3), (10, 6))
        self.assertAlmostEqual(e["f"][0], 0.6, places=4)
        self.assertAlmostEqual(e["f"][3 * 5], 0.4, places=4)

    def test_ramp_into_zero(self):
        """a part that shrinks over frames: soft on the way down, hidden once near zero, soft on the way up"""
        sc = {t: v for t, v in zip(range(10, 16), (0.6, 0.3, 0.05, 0.003, 0.05, 0.4))}
        fr = [{2: sc[t]} if t in sc else {} for t in range(30)]
        a, _ = self.analyse({0: frames(30), 201: fr})
        sp = a["scaleparts"]
        self.assertEqual(sp["events"][201], {0: [[1, True]], 12: [[1, False]], 15: [[1, True]]})
        self.assertEqual(sp["soft"][201]["b002"]["frames"], [[10, 11], [15, 15]])

    def test_one_that_changes_its_shape_by_scale(self):
        """the Creeper (boss/mobs.py SHRINKS; DATA M_EX880.mset 201: 20 of its 24 bones to a hundredth, the hands' to 3 times): no triangle is ever switched off"""
        from unittest import mock
        from boss import mobs
        slots = {0: frames(3), 1: frames(6, (2, 3, 4), s=0.00001)}
        self.assertTrue(self.analyse(slots)[0]["scaleparts"]["groups"])
        with mock.patch.object(mobs, "SHRINKS", ("roxas",)):
            a, _lines = self.analyse(slots)
        sp = a["scaleparts"]
        self.assertEqual((sp["groups"], {h for _g, _t, _w, h in a["tris"]}, any(sp["events"].values())), ({}, {0}, False))
        f = sp["soft"][1]["b002"]
        self.assertEqual((f["from"], min(f["f"])), (2, 0.001), "never 0")

    def test_hidden_in_reference_pose_refused(self):
        with self.assertRaises(ValueError):
            self.analyse({0: frames(5, range(5))})


class Prepare(unittest.TestCase):
    """the SMD / QC a hidden part makes (no compile)"""

    def test_bodygroup_qc(self):
        with tempfile.TemporaryDirectory() as t:
            bake, work, out = (os.path.join(t, n) for n in ("bake", "work", "out"))
            for d in (bake, work, out):
                os.makedirs(d)
            write_bake(bake, {0: frames(30), 201: frames(50, range(10, 39))}, pose2={212: frames(4)})
            args = SimpleNamespace(scale=1 / 2.54, work=work, out=out, bake=os.path.join(t, "bake"))
            with redirect_stdout(io.StringIO()):
                job, sp = actor.prepare(args, bake, "roxas", log=lambda s: None)
            with open(job["qcs"][0], encoding="ascii") as f:
                q = f.read()
            self.assertIn('$modelname "kh2sora/boss/roxas.mdl"', q)
            self.assertIn('$bodygroup "hide1"', q)
            self.assertIn("blank", q)
            for s in ("p000", "p201", "p212_161"):
                self.assertIn(f'$sequence "{s}" ', q)
            self.assertEqual(job["models"][0][0], "boss/roxas")
            self.assertEqual(job["form"], "boss_roxas")
            self.assertEqual(job["tex"], ["boss_roxas_t0"])
            self.assertTrue(os.path.isfile(os.path.join(work, "boss", "roxas_hide1.smd")))
            self.assertEqual(sp["groups"][1]["bodygroup"], 1)

    def test_ally_models(self):
        """his two Keyblades (they fight for Sora): a model each, all motions; one that is not in the bake or fails costs only itself"""
        from gmod import compile as gc
        with tempfile.TemporaryDirectory() as t:
            args = SimpleNamespace(scale=1 / 2.54, work=os.path.join(t, "work"), out=os.path.join(t, "out"), bake=os.path.join(t, "bake"))
            d = os.path.join(args.bake, "out", "boss", "roxas")
            for p in (args.work, args.out, d):
                os.makedirs(p)
            write_bake(d, {0: frames(30)})
            for f in ("model.bin", "pose.bin", "skel.txt"):
                __import__("shutil").copy(os.path.join(d, f), os.path.join(d, "ally_light_" + f))
            with open(os.path.join(d, "ally_dark_model.bin"), "wb") as f:
                f.write(b"broken")
            out = io.StringIO()
            with redirect_stdout(out):
                jobs, sps = gc.prepare_bosses(args)
            self.assertEqual([j["form"] for j in jobs], ["boss_roxas", "boss_roxas_light"])
            self.assertEqual(jobs[1]["models"][0][0], "boss/roxas_light"); self.assertEqual(jobs[1]["tex"], ["boss_roxas_light_t0"])
            self.assertEqual(sorted(sps), ["roxas"], "the gen's scaleparts are his body's")
            self.assertEqual(len([ln for ln in out.getvalue().splitlines() if "WARNING" in ln and "roxas_dark" in ln]), 1, out.getvalue())

    def test_qc_bodygroups_default_unchanged(self):
        a = qc.text("m.mdl", "r.smd", [("idle", "i.smd")])
        self.assertNotIn("$bodygroup", a)
        b = qc.text("m.mdl", "r.smd", [("idle", "i.smd")], bodygroups=[("hide1", "h.smd")])
        self.assertIn('$bodygroup "hide1"\n{\n\tstudio "h.smd"\n\tblank\n}', b)


class LuaReader(unittest.TestCase):
    def test_lua_value(self):
        import actor_check
        from gmod.huddata import lua
        t = {"ai": "a\"b\\c\x01{}", "scaleparts": {"groups": {1: {"name": "hide1", "bones": [96, 97]}},
                                                     "events": {0: {0: [[1, True]], 12: [[1, False]]}}, "scale": 0.3937}}
        self.assertEqual(actor_check.lua_value("return " + lua(t), "scaleparts"),
                         {"groups": {1: {"name": "hide1", "bones": {1: 96, 2: 97}}},
                          "events": {0: {0: {1: {1: 1, 2: True}}, 12: {1: {1: 1, 2: False}}}}, "scale": 0.3937})

    def test_state_at(self):
        import actor_check
        ev = {0: {1: {1: 1, 2: True}}, 10: {1: {1: 1, 2: False}}, 39: {1: {1: 1, 2: True}}}
        self.assertEqual([actor_check.state_at(ev, f, [1])[1] for f in (0, 9, 10, 38, 39)], [True, True, False, False, True])


class RemoveBossModels(unittest.TestCase):
    def test_lit_parts_have_their_own_material(self):
        """D-BOSS-477: the blades of Xigbar's guns are twice as light as their picture; nobody else has such parts"""
        from boss import roster
        from gmod import textures
        self.assertEqual([n for n in roster.BOSSES if roster.lit(n)], ["xigbar"])
        self.assertEqual(roster.lit("saix_claymore"), ())
        self.assertIn('"$color2" "[2 2 2]"', textures.vmt("x", lit=True))
        self.assertNotIn("$color2", textures.vmt("x"))

    def test_models_and_materials_go(self):
        """plan 3 Task 3 (Task 2 review minor): a boss's models AND its VMT / VTF go; other files stay"""
        from gmod import compile as gc
        with tempfile.TemporaryDirectory() as t:
            mdl = os.path.join(t, "models", "kh2sora")
            mat = os.path.join(t, "materials", "models", "kh2sora")
            os.makedirs(os.path.join(mdl, "boss"))
            os.makedirs(mat)
            for f in ("boss/roxas.mdl", "boss/roxas.vvd", "boss/roxas_2.mdl", "sora_body.mdl"):
                open(os.path.join(mdl, f), "w").close()
            for f in ("boss_roxas_t0.vmt", "boss_roxas_t0.vtf", "boss_roxas_t3_a.vmt", "sora_t0.vmt", "boss_xemnas_t0.vmt"):
                open(os.path.join(mat, f), "w").close()
            gc.remove_boss_models(mdl, "roxas")
            self.assertFalse(os.path.isdir(os.path.join(mdl, "boss")))
            self.assertTrue(os.path.isfile(os.path.join(mdl, "sora_body.mdl")))
            self.assertEqual(sorted(os.listdir(mat)), ["boss_xemnas_t0.vmt", "sora_t0.vmt"])


@unittest.skipUnless(os.path.isfile(os.path.join(BOSS, "model.bin")), "no Roxas bake (GMODSORA_BAKE with out/boss/roxas)")
class RoxasBake(unittest.TestCase):
    def test_roxas_plan(self):
        i = actor.read_info(BOSS, "roxas")
        # 273 body bones (DATA B_EX390.mdlx, research 2026-12-20) + the 12 Kingdom Key bones sorabake always hangs on
        self.assertEqual(i["bones"], 273 + 12)
        self.assertEqual(sum(1 for w in i["weights"] if w), 148)   # DATA (research s16 must-carry 2)
        p = actor.plan(i)
        self.assertEqual([len(m["bones"]) for m in p], [122, 33])   # the spike's split (research s16)
        self.assertEqual(set(i["seqs"]) >= {"p000", "p201", "p000_161", "p212_161"}, True)

    def test_roxas_scale(self):
        a = actor.analyse(BOSS, "roxas", log=lambda s: None)
        sp = a["scaleparts"]
        # DATA pose_2.bin: set 2's own slots 0 / 212 hold bones 96-116 (the weighted ones) at 0.001 all through
        hidden = {b for g in sp["groups"].values() for b in g["bones"]}
        self.assertEqual(hidden, {96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116})
        for s in (0, 212):
            self.assertEqual({e[1] for e in sum(sp["sets"][161]["events"][s].values(), [])}, {False})
        # DATA pose.bin p201: b212 / b213 flattened on one axis (x 0.003 at GFR 181), not hidden: soft
        self.assertIn("b212", sp["soft"][201])
        self.assertIn("b213", sp["soft"][201])


@unittest.skipUnless(os.path.isfile(os.path.join(BOSS, "model.bin")) and
                     os.path.isfile(os.path.join(ADDON, "models", "kh2sora", "boss", "roxas.mdl")),
                     "no Roxas bake + compiled boss models (GMODSORA_BAKE, GMODSORA_BOSS_ADDON)")
class RoxasVertices(unittest.TestCase):
    def test_roxas_vertices(self):
        """roxas vertices within 0.5 cm of the bake on every frame of slots 0 and 201 except soft-scaled bones"""
        import actor_check
        lines = []
        worst, n, soft, cov, nv, scaled = actor_check.run(BOSS, ADDON, "roxas", {0, 201}, 0.5, log=lines.append)
        print("\nCHECK max_vertex_cm=%.3f frames=%d verts=%d/%d soft=%.3f scaled=%.3f" % (worst, n, cov, nv, soft, scaled))
        self.assertEqual(cov, nv)
        self.assertLessEqual(worst, 0.5, "\n".join(lines))
        self.assertEqual(n, 2 * (213 + 267 + 79))   # both models, every frame of p000 (212 GFR), p201 (266) and set 2's p000 (78)


if __name__ == "__main__":
    unittest.main()
