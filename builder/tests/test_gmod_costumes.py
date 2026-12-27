"""builder/gmod/costumes.py: Sora's world costumes as models that hang on the hidden Sora. A made-up body; with GMODSORA_BAKE = a bake that has
out/outfits, the real four are prepared too (no compile).

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_costumes.py
"""
import os
import re
import shutil
import struct
import sys
import tempfile
import types
import unittest
from unittest import mock

import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "builder"))
from costume import roster  # noqa: E402
from gmod import compile as c, costumes, forms, kbshared, skel, skrg, split  # noqa: E402

N = 228
FINGER, HAIR, COAT = 90, 150, 60    # one bone of each extra part in the made-up skeleton


def skeleton():
    """228 bones; the palms, the head's top and the chest at their own numbers (split.py), one child each; the rest under the root"""
    par = [-1] + [(0, FINGER, HAIR, COAT)[b % 4] for b in range(1, N)]   # (the body under Source's 128 bones)
    par[3] = 0
    par[68], par[74], par[166], par[136] = 3, 68, 68, 68
    par[86], par[178], par[141] = 74, 166, 136
    par[FINGER], par[HAIR], par[COAT] = 86, 141, 68
    pos = np.array([[b % 17, 100 + b % 23, b % 13] for b in range(N)], float)
    # split.plan wants a parent before its child in ancestors() only, not in the numbers
    return skel.Skel(par, pos, [1] * N)


def pose(sk, lift=0.0):
    m = np.tile(np.eye(4), (N, 1, 1))
    m[:, :3, 3] = sk.bind
    m[:, 1, 3] += lift
    return m


def tex(v, w=4, h=4, alpha=255):
    return skrg.Texture(w, h, bytes([v, v, v, alpha]) * (w * h))


def body(sk, textures, groups):
    """groups = [(texture, attr, [(bones of the three corners: a bone or ((bone, weight), ..)) ..])]"""
    verts, infl, idx, gs = [], [], [], []
    for t, attr, tris in groups:
        first = len(idx)
        for tri in tris:
            for k, bs in enumerate(tri):
                bs = bs if isinstance(bs, tuple) else ((bs, 1.0),)
                at = sum(w * sk.bind[b] for b, w in bs) + np.eye(3)[k]
                idx.append(len(verts))
                verts.append((len(infl), len(bs), k / 4, k / 8))
                for b, w in bs:
                    infl.append((b, np.append((at - sk.bind[b]) * w, w)))
        gs.append(skrg.Group(t, attr, first, len(idx) - first))
    return skrg.Model(240, textures, gs, np.array(verts, skrg.VERT), np.array(infl, skrg.INFL), np.array(idx, "<u4"))


class Made(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.d = tmp.name
        self.sk = skeleton()
        self.args = types.SimpleNamespace(bake=os.path.join(self.d, "bake"), out=os.path.join(self.d, "out"), work=os.path.join(self.d, "work"),
                                          game=os.path.join(self.d, "game", "garrysmod"), bin="", scale=1.0)
        self.gen = os.path.join(self.args.out, "lua", "kh2sora", "gen")
        for p in (self.gen, self.args.work, self.args.game, os.path.join(self.args.bake, "out", "outfits")):
            os.makedirs(p)
        self.bodies = {b: pose(self.sk, i) for i, b in enumerate(roster.BODIES)}
        self.models = {}
        for key in roster.KEYS:
            for i, (b, p) in enumerate(zip(roster.BODIES, roster.outputs(key))):
                path = os.path.join(self.args.bake, "out", p)
                open(path, "w").close()
                # all bodies share the first picture; Valor has another second one
                self.models[os.path.normpath(path)] = body(self.sk, [tex(10), tex(99 if b == "valor" else 20, alpha=40)], [
                    (0, 0, [(3, 3, ((3, 0.25), (68, 0.75))), (FINGER, FINGER, 86), (HAIR, HAIR, 141)]), (1, 3, [(3, 68, 68)])])
        self.said = []
        for p in (mock.patch.object(c, "log", self.said.append), mock.patch.object(costumes, "read", lambda p: self.models[os.path.normpath(p)])):
            p.start()
            self.addCleanup(p.stop)

    def try_all(self):
        return costumes.try_all(self.args, self.sk, self.bodies, self.gen)

    def warnings(self):
        return [s for s in self.said if "WARNING" in s]

    def text(self, *p):
        with open(os.path.join(*p), encoding="ascii") as f:
            return f.read()

    def test_four_models_a_body(self):
        jobs = self.try_all()
        self.assertEqual([j["form"] for j in jobs], ["costume_" + k for k in roster.KEYS])
        self.assertEqual(self.warnings(), [])
        for j, key in zip(jobs, roster.KEYS):
            self.assertEqual([m for m, _ in j["models"]], [f"costume/{key}/{b}_{p}" for b in roster.BODIES for p in ("body", "fingers", "hair", "coat")])
            self.assertEqual(len(j["qcs"]), 28)
        qc = self.text(jobs[3]["qcs"][5])                                        # Valor's fingers
        self.assertIn('$modelname "kh2sora/costume/wi/valor_fingers.mdl"', qc)
        self.assertIn('$includemodel "kh2sora/valor_fingers.mdl"', qc)
        self.assertNotIn("$animation", qc)
        for b in ("b090", "b086"):
            self.assertIn(f'$bonemerge "{b}"', qc)

    def test_says_where_the_face_is(self):
        """gmod/face.py looks for the face at that material; equal pictures are one, so its number is not KH2's"""
        for m in self.models.values():
            m.textures += [tex(20, alpha=40), tex(77)]
            m.groups.append(skrg.Group(3, 0, 0, 3))
        jobs = self.try_all()
        self.assertEqual(set(jobs[1]["skin"]), set(roster.BODIES))
        self.assertEqual((jobs[0]["skin"]["sora"], jobs[1]["skin"]["sora"]), ("cos_nm_t0", "cos_xm_t2"))
        self.assertEqual(jobs[2]["skin"]["valor"], None, "no triangle wears that picture: no face")

    def test_a_corner_on_two_bones_keeps_both(self):
        self.try_all()
        rows = [ln.split() for ln in self.text(self.args.work, "costume", "wi", "sora_body.smd").split("triangles")[1].splitlines()]
        names = dict(re.findall(r'^(\d+) "(b\d+)" ', self.text(self.args.work, "costume", "wi", "sora_body.smd"), re.M))
        two = [r for r in rows if len(r) > 9 and r[9] == "2"]
        self.assertEqual([[(names[r[10]], r[11]), (names[r[12]], r[13])] for r in two], [[("b003", "0.250000"), ("b068", "0.750000")]])

    def test_a_part_without_triangles_has_its_file(self):
        self.try_all()
        t = self.text(self.args.work, "costume", "wi", "sora_coat.smd").split("triangles")[1]
        self.assertEqual(len([ln for ln in t.splitlines() if ln.startswith("cos_")]), 1)

    # ---- how each costume looks (the user's choices, 2026-12-24)
    def corners(self, key, name):
        """[(material, [(x, y, z), (normal), (u, v)] x 3)] of a model"""
        L = self.text(self.args.work, "costume", key, name + ".smd").split("triangles\n")[1].splitlines()
        num = lambda ln: [float(x) for x in ln.split()[1:9]]   # noqa: E731
        return [(L[i], [(tuple(n[:3]), tuple(n[3:6]), tuple(n[6:8])) for n in map(num, L[i + 1:i + 4])]) for i in range(0, len(L) - 1, 4)]

    def test_soft_and_solid(self):
        """Christmas Town's fur: the same triangle twice, a hard core and a soft rim, both sides"""
        self.try_all()
        t = [x for x in self.corners("xm", "sora_body") if x[0].startswith("cos_xm_t1")]
        self.assertEqual([m for m, _ in t], ["cos_xm_t1_a", "cos_xm_t1_b"])
        self.assertEqual(t[0][1], t[1][1])
        d = c.blade_mat_dir(self.args.out)
        self.assertEqual(self.text(d, "cos_xm_t1_a.vmt"), '"VertexLitGeneric"\n{\n\t"$basetexture" "models/kh2sora/cos_xm_t1"\n\t"$alphatest" "1"\n\t"$alphatestreference" "0.5"\n\t"$nocull" "1"\n}\n')
        self.assertEqual(self.text(d, "cos_xm_t1_b.vmt"), '"VertexLitGeneric"\n{\n\t"$basetexture" "models/kh2sora/cos_xm_t1"\n\t"$translucent" "1"\n\t"$nocull" "1"\n}\n')

    def test_a_picture_without_see_through_pixels_is_solid(self):
        for m in self.models.values():
            m.textures[1] = tex(20)
        self.try_all()
        self.assertEqual({m for m, _ in self.corners("xm", "sora_body")}, {"cos_xm_t0", "cos_xm_t1"})
        self.assertNotIn("alphatest", self.text(c.blade_mat_dir(self.args.out), "cos_xm_t1.vmt"))

    def test_corners_in_one_place_have_one_normal(self):
        """no seams in the fur; a piece that is there twice, once for each side, does not cancel itself out"""
        a, b = [(68, 68, 68), (68, 68, 68)], [(68, 68, 68)]
        m = body(self.sk, [tex(10), tex(20, alpha=40)], [(0, 0, [(3, 3, 3), (FINGER, FINGER, 86)]), (1, 3, a + b)])
        i = m.idx.reshape(-1, 3)
        i[3] = i[2][[0, 2, 1]]                                   # the same triangle, seen from behind
        n = m.verts["fi"][i[4][2]]                               # a second one that shares an edge and is bent
        m.infl[n]["p"][:3] += (0, 0, 5)
        for k in self.models:
            self.models[k] = m
        self.try_all()
        at = {}
        for _, vs in self.corners("xm", "sora_body"):
            for p, nrm, _ in vs:
                self.assertAlmostEqual(sum(x * x for x in nrm), 1.0, 4, msg="a normal, not nothing")
                at.setdefault(p, set()).add(nrm)
        self.assertTrue(all(len(s) == 1 for s in at.values()), at)

    def test_fur_is_lit_as_one_round_thing(self):
        """each piece of Christmas Town's fur looks away from its own middle: the thin cards that stand up in it are not lit on their own"""
        pos = np.array([[0, 0, 0], [4, 0, 0], [4, 4, 0], [0, 4, 0], [2, 2, 3],     # a piece: a floor and a card standing on it
                        [20, 0, 0], [22, 0, 0], [20, 2, 0], [0, 0, 0], [0, 0, 5], [0, 5, 0]], float)   # another piece; cloth in the same place as the first
        tris = [np.array(t) for t in ([0, 1, 2], [0, 2, 3], [0, 2, 4], [2, 0, 4], [5, 6, 7], [8, 9, 10])]
        n = costumes.fur_normals(pos, tris[:5])
        mid = pos[:5].mean(0)
        for i in range(5):
            np.testing.assert_allclose(n[i], (pos[i] - mid) / np.linalg.norm(pos[i] - mid), atol=1e-6)
        self.assertGreater(float(np.dot(n[6], [1, -.5, 0])), 0, "from the middle of its own piece")
        self.assertEqual(float(np.abs(n[8:]).max()), 0.0, "nothing for the cloth")

    def test_only_the_fur(self):
        self.assertEqual(roster.FUR, {"xm": 2})
        with mock.patch.dict(roster.FUR, {"xm": 1}), mock.patch.object(costumes, "fur_normals", side_effect=costumes.fur_normals) as f:
            self.try_all()
        self.assertEqual(f.call_count, 7, "once a body, no other costume's")
        fur = [vs for m, vs in self.corners("xm", "sora_body") if m.startswith("cos_xm_t1")]
        self.assertEqual(len(fur), 2, "its hard and its soft layer")
        for vs in fur:   # what stands in the written file: away from the middle of the piece (here one triangle)
            mid = np.mean([p for p, _, _ in vs], 0)
            for p, n, _ in vs:
                np.testing.assert_allclose(n, (np.array(p) - mid) / np.linalg.norm(np.array(p) - mid), atol=2e-3)
        flat = [vs for m, vs in self.corners("wi", "sora_body") if m.startswith("cos_wi_t1")][0]
        self.assertLess(np.ptp([n for _, n, _ in flat], 0).max(), 1.0)

    GLOW = 1 << 29

    def suit(self, line=(100, 50, 0), hole=0, shine=200):
        """Space Paranoids as KH2 has it: a glow (flag Specular), the suit in the same place above it, one glow piece bare, one plain picture"""
        px = np.zeros((4, 8, 4), np.uint8)
        px[:] = (*line, 255)
        px[:, 4:, 3] = hole
        glow = np.zeros((64, 128, 4), np.uint8)
        glow[:, :64] = (shine, shine, shine, 255)
        glow[:, 64:] = (1, 2, 3, 4)                              # (the PS2's memory: other data)
        m = body(self.sk, [skrg.Texture(8, 4, px.tobytes()), skrg.Texture(128, 64, glow.tobytes()), tex(7)],
                 [(1, self.GLOW, [(3, 3, 68), (68, 68, 3)]), (0, 7, [(3, 3, 68)]), (2, 0, [(FINGER, FINGER, 86)])])
        return m

    def test_the_glow_moves(self):
        m, other = self.suit(), self.suit(line=(0, 0, 90))
        for k in self.models:
            if os.path.basename(k).startswith("tr_"):
                self.models[k] = other if "valor" in k else m
        jobs = {j["form"]: j for j in self.try_all()}
        self.assertEqual(self.warnings(), [])
        self.assertEqual([x for x, _ in self.corners("tr", "sora_body")], ["cos_tr_b0", "cos_tr_s0"], "one layer: the glow under the suit is not drawn by itself")
        self.assertEqual([x for x, _ in self.corners("tr", "valor_body")], ["cos_tr_b0", "cos_tr_s1"])
        d = c.blade_mat_dir(self.args.out)
        self.assertEqual(self.text(d, "cos_tr_s1.vmt"), '"VertexLitGeneric"\n{\n\t"$basetexture" "models/kh2sora/cos_tr_s1"\n\t"$envmap" "models/kh2sora/cos_tr_g0"\n\t"$envmaptint" "[1 1 1]"\n'
                         '\t"$envmapframe" "0"\n\t"$envmapmask" "models/kh2sora/cos_tr_s1m"\n}\n')
        self.assertNotIn("envmapmask", self.text(d, "cos_tr_b0.vmt"))
        self.assertIn('"$envmap" "models/kh2sora/cos_tr_g0"', self.text(d, "cos_tr_b0.vmt"))
        self.assertEqual(self.text(d, "cos_tr_s0f.vmt"), '"VertexLitGeneric"\n{\n\t"$basetexture" "models/kh2sora/cos_tr_s0f"\n}\n')
        job = jobs["costume_tr"]
        his, valors = {"cos_tr_b0": "cos_tr_b0f", "cos_tr_s0": "cos_tr_s0f"}, {"cos_tr_b0": "cos_tr_b0f", "cos_tr_s1": "cos_tr_s1f"}
        self.assertEqual(job["glow"], {b: valors if b == "valor" else his for b in roster.BODIES}, "by body: the game loads only what is worn")
        self.assertEqual(list(job["made"]), ["cos_tr_g0"], "the same glow once")
        src = os.path.join(self.args.work, "materialsrc", "models", "kh2sora")

        def px(n):
            with open(os.path.join(src, n + ".tga"), "rb") as f:
                return np.frombuffer(f.read()[18:], np.uint8).reshape(-1, 8, 4)
        self.assertEqual((px("cos_tr_s0")[0, 0].tolist(), px("cos_tr_s0")[0, 5].tolist()), ([100, 50, 0, 255], [0, 0, 0, 255]), "the suit, black where the glow shows")
        self.assertEqual((px("cos_tr_s0m")[0, 0].tolist(), px("cos_tr_s0m")[0, 5].tolist()), ([0, 0, 0, 255], [255, 255, 255, 255]))
        self.assertEqual((px("cos_tr_s0f")[0, 0].tolist(), px("cos_tr_s0f")[0, 5].tolist()), ([100, 50, 0, 255], [200, 200, 200, 255]), "the glow painted in, for mat_specular 0")
        t = self.text(self.gen, "costumes.lua")
        self.assertIn('\tglow = { yaws = 64, pitches = { -75, -50, -25, 0, 25, 50, 75 }, mats = {\n', t)
        self.assertIn('\t\tvalor = { cos_tr_b0 = "cos_tr_b0f", cos_tr_s1 = "cos_tr_s1f" },\n', t)
        self.assertEqual(costumes.read_lua(self.gen)[2], job["glow"], "read back, for a costume that is dropped later")

    def test_the_glows_cube(self):
        from gmod import costumeglow
        px = np.zeros((64, 64, 4), np.uint8)
        px[:, :32], px[:, 32:] = (0, 0, 255, 0), (255, 0, 0, 0)            # left red, right blue (BGRA)
        b = costumeglow.turned(px)
        head = struct.unpack_from("<4s2IIHHIHH", b)
        self.assertEqual((head[0], head[1:4], head[4:6], head[7]), (b"VTF\0", (7, 2, 80), (16, 16), 64 * 7))
        self.assertTrue(head[6] & 0x4000, "a cube")
        self.assertEqual(len(b), 80 + 64 * 7 * 7 * 16 * 16 * 4, "seven faces before version 7.5")
        # looking along +x (yaw 0, pitch 0: frame 3 * 64): a normal to the right of the picture mirrors the view to the right (-y in Source)
        f = np.frombuffer(b, np.uint8, 7 * 16 * 16 * 4, 80 + 3 * 64 * 7 * 16 * 16 * 4).reshape(7, 16, 16, 4)
        self.assertEqual((f[3, 8, 8].tolist(), f[2, 8, 8].tolist()), ([255, 0, 0, 255], [0, 0, 255, 255]), "face 3 = -y, face 2 = +y")

    def test_the_glow_goes_with_its_costume(self):
        for k in self.models:
            if os.path.basename(k).startswith("tr_"):
                self.models[k] = self.suit()
        jobs = [j for j in self.try_all() if j["form"] in ("costume_tr", "costume_wi")]
        failed, _ = self.compile(jobs)
        self.assertEqual(failed, {})
        d = c.blade_mat_dir(self.args.out)
        self.assertTrue(os.path.isfile(os.path.join(d, "cos_tr_g0.vtf")))
        self.assertGreater(os.path.getsize(os.path.join(d, "cos_tr_g0.vtf")), 1000, "a small one's own file")
        costumes.drop(self.args, "tr", "x", self.gen)
        self.assertNotIn("glow", self.text(self.gen, "costumes.lua"))
        self.assertFalse([m for m in os.listdir(d) if "_tr_" in m])

    def test_the_pose_is_each_bodys_own(self):
        self.try_all()
        z = [float(self.text(self.args.work, "costume", "wi", b + "_body.smd").split("triangles")[1].splitlines()[2].split()[3]) for b in ("sora", "valor")]
        self.assertAlmostEqual(z[1] - z[0], 1.0, 4)

    def test_equal_pictures_once_and_names_nobody_else_takes(self):
        jobs = self.try_all()
        self.assertEqual(jobs[0]["tex"], ["cos_nm_t0", "cos_nm_t1", "cos_nm_t2"])
        mats = sorted(os.listdir(c.blade_mat_dir(self.args.out)))
        self.assertEqual([m for m in mats if "_wi_" in m], ["cos_wi_t0.vmt", "cos_wi_t1_a.vmt", "cos_wi_t1_b.vmt", "cos_wi_t2_a.vmt", "cos_wi_t2_b.vmt"])
        for m in mats:   # sh_crown.lua hides the one, cl_face.lua takes the other for the face
            self.assertIsNone(re.search(r"kh2sora/[A-Za-z]+_t2_a$|kh2sora/[A-Za-z]+_t1$", "models/kh2sora/" + m[:-4]), m)
        d = c.blade_mat_dir(self.args.out)
        self.assertIn('"models/kh2sora/cos_wi_t1"', self.text(d, "cos_wi_t1_a.vmt"))
        self.assertIn("$alphatest", self.text(d, "cos_wi_t1_a.vmt"))
        self.assertNotIn("$alphatest", self.text(d, "cos_wi_t0.vmt"))
        self.assertIn("cos_wi_t2_a", self.text(self.args.work, "costume", "wi", "valor_body.smd"))

    def test_six_bodies_are_no_costume(self):
        os.remove(os.path.join(self.args.bake, "out", roster.outputs("tr")[4]))
        old = os.path.join(self.args.out, "models", "kh2sora", "costume", "tr")
        os.makedirs(old)
        open(os.path.join(old, "sora_body.mdl"), "w").close()
        jobs = self.try_all()
        self.assertEqual([j["form"] for j in jobs], ["costume_nm", "costume_xm", "costume_wi"])
        self.assertEqual(len(self.warnings()), 1)
        self.assertIn("Space Paranoids", self.warnings()[0])
        self.assertFalse(os.path.exists(old))
        self.assertFalse([m for m in os.listdir(c.blade_mat_dir(self.args.out)) if "_tr_" in m])
        self.assertNotIn("tr", re.findall(r"(\w+) = \{ tris", self.text(self.gen, "costumes.lua")))

    def test_a_form_this_build_lacks(self):
        """its costume models would take their moves from a body that is not there"""
        del self.bodies["wisdom"]
        self.assertEqual(self.try_all(), [])
        self.assertEqual(len(self.warnings()), 1)
        self.assertIn("wisdom", self.warnings()[0])

    def test_a_bake_without_costumes(self):
        """as before: nothing but one line, nothing written, an earlier convert's are gone"""
        shutil.rmtree(os.path.join(self.args.bake, "out", "outfits"))
        with open(os.path.join(self.gen, "costumes.lua"), "w") as f:
            f.write("x")
        self.assertEqual(self.try_all(), [])
        self.assertEqual((self.warnings(), len(self.said)), ([], 1))
        self.assertEqual(os.listdir(self.gen), [])

    # ---- the Keyblades in the worlds' colours
    def blades(self, first, skip=None):
        """a model with all 24 Keyblades: two groups each on one texture (one of them see-through); its texture i is all `first + i`"""
        alts = sorted(kbshared.main_alts().items())
        verts, infl, idx, gs, ts = [], [], [], [], [tex(1)]      # (texture 0: nobody's Keyblade)
        for i, (st, alt) in enumerate(alts):
            ts.append(tex(first + i))
            if st == skip:
                continue
            for attr in (0, skrg.ATTR_ALPHA):
                n = len(idx)
                for k in range(3):
                    idx.append(len(verts))
                    verts.append((len(infl), 1, 0.0, 0.0))
                    infl.append((228 + k, np.array([k, 0.0, 0.0, 1.0])))
                gs.append(skrg.Group(i + 1, attr | skrg.ATTR_WEAPON | alt << 24, n, 3))
        return skrg.Model(240, ts, gs, np.array(verts, skrg.VERT), np.array(infl, skrg.INFL), np.array(idx, "<u4"))

    def worlds(self, base, **models):
        for w, m in models.items():
            path = os.path.join(self.args.bake, "out", roster.kb_outputs(w)[0])
            open(path, "w").close()
            self.models[os.path.normpath(path)] = m
        jobs = self.try_all()
        return jobs, costumes.try_blades(self.args, base, self.gen, jobs)

    def kb_rows(self):
        t = self.text(self.gen, "costumes.lua")
        return {m[0]: dict(re.findall(r'(\w+) = "(\w+)"', m[1])) for m in re.findall(r'^\t\t\["(\w+)"\] = \{(.*)\},$', t, re.M)}

    def test_every_keyblade_in_every_world(self):
        base = self.blades(100)
        _, jobs = self.worlds(base, nm=self.blades(130), tr=self.blades(160), wi=self.blades(190))
        self.assertEqual([j["form"] for j in jobs], ["costume_kb_nm", "costume_kb_tr", "costume_kb_wi"])
        self.assertEqual([len(j["tex"]) for j in jobs], [24] * 3)
        rows, mats = self.kb_rows(), set(os.listdir(c.blade_mat_dir(self.args.out)))
        want = {f"kb_{st}_t0{a}" for st, _, _ in forms.KEYBLADES for a in ("", "_a")}
        kk = kbshared.main_alts()["00"]
        own = {c.material(g) for g in base.groups if g.alt == kk}      # the Kingdom Key that hangs on Sora has names of its own
        self.assertEqual(set(rows), want | own)
        self.assertEqual(len(own), 2)
        for name, r in rows.items():
            self.assertEqual(set(r), {"nm", "tr", "wi"}, name)
            for w, m in r.items():
                self.assertEqual(m.endswith("_a"), name.endswith("_a"))
                self.assertIn(m + ".vmt", mats)
        self.assertEqual(rows["kb_00_t0"], rows[next(n for n in own if not n.endswith("_a"))])
        self.assertIn('"models/kh2sora/kbw_wi_10_t0"', self.text(c.blade_mat_dir(self.args.out), "kbw_wi_10_t0.vmt"))
        self.assertEqual(self.warnings(), [])

    def test_a_picture_that_is_the_normal_one_has_no_row(self):
        self.worlds(self.blades(100), nm=self.blades(100))
        self.assertEqual(self.kb_rows(), {})
        self.assertFalse([m for m in os.listdir(c.blade_mat_dir(self.args.out)) if m.startswith("kbw_")])

    def test_a_world_that_lacks_one_or_has_none(self):
        _, jobs = self.worlds(self.blades(100), nm=self.blades(130, skip="10"), tr=self.blades(160))
        self.assertEqual([j["form"] for j in jobs], ["costume_kb_nm", "costume_kb_tr"])
        rows = self.kb_rows()
        self.assertEqual((set(rows["kb_10_t0"]), set(rows["kb_20_t0"])), ({"tr"}, {"nm", "tr"}))
        w = self.warnings()
        self.assertEqual(len(w), 2, w)
        self.assertTrue(any("10" in x and "Halloween" in x for x in w) and any("Timeless River" in x for x in w), w)

    def test_a_worlds_colours_fail_alone(self):
        jobs, kb = self.worlds(self.blades(100), nm=self.blades(130), tr=self.blades(160), wi=self.blades(190))
        jobs = [j for j in jobs if j["form"] == "costume_wi"] + kb
        failed, _ = self.compile(jobs, fail=("kbw_tr_20_t0.txt",))
        self.assertEqual(list(failed), ["costume_kb_tr"])
        costumes.drop(self.args, "kb_tr", failed["costume_kb_tr"], self.gen)
        self.assertEqual({w for r in self.kb_rows().values() for w in r}, {"nm", "wi"})
        self.assertIn("wi = { tris", self.text(self.gen, "costumes.lua"))
        left = os.listdir(c.blade_mat_dir(self.args.out))
        self.assertFalse([m for m in left if m.startswith("kbw_tr_")])
        self.assertEqual(len([m for m in left if m.startswith("kbw_nm_") and m.endswith(".vtf")]), 24)

    def test_no_costume_no_colours(self):
        shutil.rmtree(os.path.join(self.args.bake, "out", "outfits"))
        os.makedirs(os.path.join(self.args.bake, "out", "outfits"))
        _, jobs = self.worlds(self.blades(100), nm=self.blades(130))
        self.assertEqual((jobs, os.listdir(self.gen)), ([], []))

    # ---- compile_jobs with a made-up picture writer and studiomdl
    def compile(self, jobs, fail=(), stop=None):
        def run(cmd, cwd):
            last = os.path.basename(cmd[-1])
            if last in fail:
                raise SystemExit("boom " + last)
            name = re.search(r'\$modelname "([^"]+)\.mdl"', self.text(cmd[-1])).group(1)
            p = os.path.join(self.args.game, "models", *name.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            for e in (".dx80.vtx", ".dx90.vtx", ".mdl", ".vvd"):
                open(p + e, "w").close()

        def make(txt, outdir):
            last = os.path.basename(txt)
            if last in fail:
                raise ValueError("boom " + last)
            open(os.path.join(outdir, last.replace(".txt", ".vtf")), "w").close()
        names = {m: len(b) for j in jobs for m, b in j["models"]}
        failed, moved, real = {}, [0], shutil.move

        def move(a, b):
            if stop is not None and moved[0] >= stop:
                raise KeyboardInterrupt
            moved[0] += 1
            return real(a, b)
        with mock.patch.object(c, "run", run), mock.patch.object(c.plainvtf, "make", make), mock.patch.object(shutil, "move", move), \
                mock.patch.object(c, "mdl_header", lambda p: {"numbones": names[os.path.relpath(p, os.path.join(self.args.game, "models", "kh2sora")).replace("\\", "/")[:-4]],
                                                              "hull_min": 0, "hull_max": 0}):
            c.compile_jobs(self.args, jobs, failed=failed)
        return failed, moved[0]

    def left(self, key):
        d = os.path.join(self.args.out, "models", "kh2sora", "costume", key)
        return sorted(os.listdir(d)) if os.path.isdir(d) else []

    def test_compiled_and_one_that_fails(self):
        jobs = self.try_all()
        failed, _ = self.compile(jobs, fail=("costume_nm_final_hair.qc",))
        self.assertEqual(list(failed), ["costume_nm"])
        self.assertEqual((len(self.left("nm")), len(self.left("wi"))), (0, 28 * 4))
        costumes.drop(self.args, "nm", failed["costume_nm"], self.gen)
        self.assertFalse([m for m in os.listdir(c.blade_mat_dir(self.args.out)) if "_nm_" in m])
        self.assertEqual(re.findall(r"(\w+) = \{ tris", self.text(self.gen, "costumes.lua")), ["xm", "tr", "wi"])

    def test_a_dropped_costume_takes_its_face_and_portraits(self):
        """it failed in the compiler, after all the rest had been written"""
        from gmod import face, huddata
        gen, hud, pics = self.gen, os.path.join(self.args.out, *huddata.MAT_DIR), os.path.join(self.args.out, *face.MAT)
        block = {"u": 0, "v": 0, "w": 8, "h": 4, "cols": 1, "y": 0, "n": 1, "dfl": 0, "slot": {0: 0}, "script": [[(0, 2, 2, 0)]]}
        tab = lambda **k: {"eyes": block, "mouth": block, "motion": {"idle": [(0, 1, 2)]}, **k}   # noqa: E731
        rows = {"sora": tab(), "boss_axel": tab()}
        for k in ("nm", "wi"):
            rows[f"cos_{k}_sora"] = tab(skin="s", pic="p", sw=8, sh=8)
            rows[f"cos_{k}_valor"] = {"as": f"cos_{k}_sora", "skin": "s", "pic": "p", "sw": 8, "sh": 8}
            for d, n in ((pics, f"cos_{k}_sora.vtf"), (hud, f"cos_{k}_0.vtf"), (os.path.join(gen, "costume"), f"{k}.lua")):
                os.makedirs(d, exist_ok=True)
                open(os.path.join(d, n), "w").close()
        for order in (("nm", "wi"), ("wi", "nm")):
            with open(os.path.join(gen, "face.lua"), "w", encoding="ascii", newline="\n") as f:
                f.write(face.lua_text(rows))
            for i, k in enumerate(order):
                costumes.drop(self.args, k, "x", gen)
                left = {n: r for n, r in rows.items() if not any(n.startswith(f"cos_{o}_") for o in order[:i + 1])}
                self.assertEqual(self.text(gen, "face.lua"), face.lua_text(left), order)
        self.assertEqual((os.listdir(pics), os.listdir(hud), os.listdir(os.path.join(gen, "costume"))), ([], [], []))

    def _leftovers(self, keys):
        """what an earlier step of the converter has written for a costume before try_all: its portraits and their table"""
        from gmod import huddata
        hud, tab = os.path.join(self.args.out, *huddata.MAT_DIR), os.path.join(self.gen, "costume")
        for d in (hud, tab):
            os.makedirs(d, exist_ok=True)
        for k in keys:
            open(os.path.join(hud, f"cos_{k}_0.png"), "w").close()
            open(os.path.join(tab, f"{k}.lua"), "w").close()
        return lambda: (sorted(os.listdir(hud)), sorted(os.listdir(tab)))

    def test_one_that_fails_at_once_leaves_no_portraits(self):
        there = self._leftovers(roster.KEYS)
        self.models[os.path.normpath(os.path.join(self.args.bake, "out", roster.outputs("nm")[2]))].idx = np.zeros(0, "<u4")
        self.models[os.path.normpath(os.path.join(self.args.bake, "out", roster.outputs("nm")[2]))].groups = []
        self.assertEqual([j["form"] for j in self.try_all()], ["costume_xm", "costume_tr", "costume_wi"])
        self.assertEqual(there(), ([f"cos_{k}_0.png" for k in ("tr", "wi", "xm")], [f"{k}.lua" for k in ("tr", "wi", "xm")]))

    def test_a_form_this_build_lacks_leaves_no_portraits(self):
        there = self._leftovers(roster.KEYS)
        del self.bodies["wisdom"]
        self.try_all()
        self.assertEqual(there(), ([], []))

    def test_a_dropped_timeless_river_takes_his_voice(self):
        wav = os.path.join(self.args.out, "sound", "kh2sora", "wi")
        os.makedirs(wav)
        open(os.path.join(wav, "011.wav"), "w").close()
        rest = "return {\ncombat={},\nfiles={[\"a\"]={[\"file\"]=\"x.wav\"}},\n}\n"
        for key, left in (("nm", True), ("wi", False)):
            with open(os.path.join(self.gen, "sounds.lua"), "w", encoding="ascii", newline="\n") as f:
                f.write(rest.replace("files={[", "costume={[\"wi\"]={[\"files\"]={}}},\nfiles={["))
            costumes.drop(self.args, key, "x", self.gen)
            self.assertEqual((os.path.isdir(wav), "costume=" in self.text(self.gen, "sounds.lua")), (left, left), key)
        self.assertEqual(self.text(self.gen, "sounds.lua"), rest)

    def test_a_mdl_never_stands_alone(self):
        """the game asks for the 28 .mdl only (core/costume.lua): a convert broken off at any file leaves no .mdl without its companions and pictures, and
        never 28 of a new one mixed with an old one"""
        jobs = [j for j in self.try_all() if j["form"] == "costume_wi"]
        _, n = self.compile(jobs)
        self.assertEqual(n, 28 * 4)
        whole = self.left("wi")
        for stop in range(0, n, 5):
            with self.assertRaises(KeyboardInterrupt):
                self.compile(jobs, stop=stop)
            left = self.left("wi")
            for m in [f for f in left if f.endswith(".mdl")]:
                self.assertEqual([f for f in whole if f.startswith(m[:-4] + ".")], [f for f in left if f.startswith(m[:-4] + ".")], (stop, m))
            self.assertLess(len([f for f in left if f.endswith(".mdl")]), 28, stop)
            shutil.rmtree(os.path.join(self.args.game, "models"), ignore_errors=True)
        self.compile(jobs)
        self.assertEqual(self.left("wi"), whole)

    def test_a_convert_that_stops_leaves_the_old_costume_whole(self):
        jobs = [j for j in self.try_all() if j["form"] == "costume_wi"]
        self.compile(jobs)
        mats = lambda: sorted(m for m in os.listdir(c.blade_mat_dir(self.args.out)) if m.startswith("cos_wi"))   # noqa: E731
        old = self.left("wi"), mats()
        self.assertEqual(len(old[1]), 8)
        again = self.try_all()   # (and the compiler's runs: nothing of the addon has gone yet)
        self.assertEqual((self.left("wi"), mats()), old)
        for m in self.models.values():
            m.textures[1] = m.textures[0]
        again = [j for j in self.try_all() if j["form"] == "costume_wi"]
        self.compile(again)
        self.assertEqual([m for m in mats() if m.endswith(".vtf")], ["cos_wi_t0.vtf"], "a picture this one has not is gone")

    def test_removed_mdl_first(self):
        gone = []
        jobs = [j for j in self.try_all() if j["form"] == "costume_wi"]
        self.compile(jobs)
        with mock.patch.object(costumes.os, "remove", lambda p, real=os.remove: (gone.append(os.path.basename(p)), real(p))):
            costumes.remove_models(os.path.join(self.args.out, "models", "kh2sora"), "wi")
        self.assertEqual({g.rsplit(".", 1)[1] for g in gone[:28]}, {"mdl"})
        self.assertEqual(self.left("wi"), [])


@unittest.skipUnless(os.path.isfile(os.path.join(os.environ.get("GMODSORA_BAKE", ""), "out", "outfits", "wi_sora_model.bin")), "no bake with costumes (GMODSORA_BAKE)")
class RealBake(unittest.TestCase):
    def test_all_four(self):
        bake = os.environ["GMODSORA_BAKE"]
        from gmod import forms, skrp
        sk = skel.read(os.path.join(bake, "skel.txt"))
        with tempfile.TemporaryDirectory() as d:
            args = types.SimpleNamespace(bake=bake, out=os.path.join(d, "out"), work=os.path.join(d, "work"), scale=c.KH_CM_TO_UNITS)
            gen = os.path.join(args.out, "lua", "kh2sora", "gen")
            os.makedirs(gen)
            os.makedirs(args.work)
            bodies = {}
            for b in roster.BODIES:
                p = skrp.Pose(os.path.join(bake, "out", "sora_pose.bin" if b == "sora" else forms.FORMS[b]["pose"]))
                bodies[b] = p.slot(c.REF_SLOT if c.REF_SLOT in p.dir else min(p.dir))[0]
            said = []
            with mock.patch.object(c, "log", said.append):
                jobs = costumes.try_all(args, sk, bodies, gen)
            self.assertEqual([j["form"] for j in jobs], ["costume_" + k for k in roster.KEYS], [s for s in said if "WARNING" in s])
            for j in jobs:
                self.assertLessEqual(max(len(b) for _, b in j["models"]), 128)
            with mock.patch.object(c, "log", said.append):
                kb = costumes.try_blades(args, skrg.read(os.path.join(bake, "out", "sora_model.bin")), gen, jobs)
            self.assertEqual([len(j["tex"]) for j in kb], [24] * 3, "each blade's picture in each world")
            self.assertEqual([s for s in said if "WARNING" in s], [])
            self.assertEqual([len(j["glow"]) for j in jobs], [0, 0, 7, 0])
            self.assertEqual(len({m for g in jobs[2]["glow"].values() for m in g}), 14, "seven suits, seven bare fins")
            # cl_face.lua puts a plain picture in the place of the material his face is on: no glowing line may be on it (DATA: they are on texture 0 alone)
            self.assertEqual({s for j in jobs for s in j["skin"].values() for g in j["glow"].values() if s in g}, set())
            self.assertEqual({len([v for v in j["skin"].values() if v]) for j in jobs}, {7})
            for n in jobs[2]["models"]:
                with open(os.path.join(args.work, n[0] + ".smd"), encoding="ascii") as f:
                    self.assertNotIn("nan", f.read())
            self.assertEqual(len(jobs[3]["tex"]), 2, "Timeless River: one picture, Anti Form's another")


if __name__ == "__main__":
    unittest.main()
