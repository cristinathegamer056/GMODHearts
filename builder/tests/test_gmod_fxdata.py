"""fx plan Task 2: builder/gmod/fxdata.py turns the fxrec recording (kh2_fx.bin, PHF2 v4) into gen/fx.lua + VTF sources.

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_fxdata.py
Only made-up data: a small PHF2 file written here, a made-up W_EX010 PAX, a made-up sounds table. No KH2 file is read.
"""
import json
import os
import re
import struct
import sys
import tempfile
import unittest
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
import devpaths  # noqa: E402
from gmod import combatdata, fxdata, fxpack  # noqa: E402

BATCH = struct.Struct("<HBB4B4B4Bf4f4f3f3f3f9fII")
VERT = struct.Struct("<3f3f2fHH4H")
assert BATCH.size == 132 and VERT.size == 44


def dds32(w, h, bgra):
    words = [124, 0x100F, h, w, w * 4, 0, 1] + [0] * 11 + [32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000] + [0x1000, 0, 0, 0, 0]
    return struct.pack("<4s31I", b"DDS ", *words) + bytes(bgra)


def vert(x, y, z, ox, oy, oz, u, v, rgba=(16384, 8192, 4096, 32767)):
    return (x, y, z, ox, oy, oz, u, v, 0, 0) + tuple(rgba)


def batch(tex, flags, dst, verts, clamp=(0, 0), enable=1):
    """one PHF2 batch: tex index, flags (1 offsets ...), D3D dest blend (2 ONE, 6 INVSRCALPHA, 1 ZERO)"""
    f = [tex, 0, flags, enable, 1, 5, dst, 0, 0, 0, 0, 0, clamp[0], clamp[1], 0, 0.0] + [0.0] * 4 + [0.0] * 4 + [0.0] * 9 + [0.0] * 9 + [0, len(verts)]
    assert len(f) == 44, len(f)
    return BATCH.pack(*f) + b"".join(VERT.pack(*v) for v in verts)


def frame_blob(batches):
    return zlib.compress(struct.pack("<I", len(batches)) + b"".join(batches))


def write_phf2(path, textures, effects):
    """textures = [dds bytes]; effects = {name: (frames, flags_dict)} frames = [[batch bytes]]"""
    head = 24
    tex_tab = head
    eff_tab = tex_tab + 8 * len(textures)
    blob_at = eff_tab + 60 * len(effects)
    out_tex, body = [], b""
    for t in textures:
        out_tex.append((blob_at + len(body), len(t)))
        body += t
    recs = []
    for name, (frames, opt) in effects.items():
        blobs = [frame_blob(fr) for fr in frames]
        offs, q = [], 0
        for b in blobs:
            offs.append(q)
            q += len(b)
        offs.append(q)
        tab = struct.pack(f"<{len(offs)}I", *offs)
        recs.append((name, blob_at + len(body), len(frames), opt))
        body += tab + b"".join(blobs)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sIIIII", b"PHF2", 4, len(textures), len(effects), tex_tab, eff_tab))
        for o, s in out_tex:
            f.write(struct.pack("<II", o, s))
        for name, off, nf, opt in recs:
            f.write(struct.pack("<32sIIIIIhHI", name.encode(), off, 0, 0, nf, opt.get("loops", 0), opt.get("bone", 0), opt.get("flags", 0), 0))
        f.write(body)


def tex4(c=(10, 20, 30, 255)):
    return dds32(4, 4, bytes(c) * 16)


def fixture_effects():
    """the seven recorded elements, tiny: sparks 2 frames (a pair of identical frames), kiseki 3 frames (frame 0 empty)"""
    quad = [vert(1, 2, 3, 0.5, 0.25, 0, 0.0, 0.0), vert(2, 2, 3, 0.5, 0.25, 0, 1.0, 0.0), vert(2, 3, 3, 0.5, 0.25, 0, 1.0, 1.0)]
    add = batch(0, 1, 2, quad, clamp=(1, 1))
    ribbon = [vert(0, 0, 0, 0, 0, 0, 0.0, 1.0, (15616, 14336, 11520, 0))] * 6 * 64
    kis = batch(1, 0, 2, ribbon)
    fx = {}
    for n in ("w_ex010.1", "w_ex010.2", "w_ex010.3", "system.11", "system.12", "system.13", "sora.0"):
        fx[n] = ([[add], [add]], {})
    fx["w_ex010.10"] = ([[], [kis], [kis]], {"loops": 1, "bone": 2, "flags": 2049})
    return fx


def make_bake(d, effects=None, textures=None):
    fxd = os.path.join(d, "fx")
    os.makedirs(fxd)
    write_phf2(os.path.join(fxd, "kh2_fx.bin"), textures or [tex4(), tex4((200, 100, 50, 255))], effects or fixture_effects())
    with open(os.path.join(fxd, "kh2_fx.json"), "w") as f:
        json.dump({"_meta": {}, "effects": {}}, f)
    return d


def run_build(bake, out, **kw):
    gen = os.path.join(out, "lua", "kh2sora", "gen")
    os.makedirs(gen, exist_ok=True)
    msgs = []
    r = fxdata.build(bake, out, os.path.join(out, "work"), log=msgs.append, **kw)
    return r, gen, msgs


def lua_dump(path):
    """a tiny reader: the generated file is `return {...}` of numbers / strings / tables; evaluate it through json-ish text"""
    txt = open(path, encoding="ascii").read()
    body = txt[txt.index("return") + 6:]
    body = re.sub(r"\[\"([\w.~]+)\"\]=", r'"\1":', body)
    body = re.sub(r"\[(\d+)\]=", r'"\1":', body)
    body = re.sub(r"(?<![\"\w])([a-zA-Z_]\w*)=", r'"\1":', body)
    # Lua {a,b} arrays vs {"k":v} maps: convert by hand-written recursive parser
    pos = [0]

    def ws():
        while body[pos[0]] in " \n\t,":
            pos[0] += 1

    def val():
        ws()
        c = body[pos[0]]
        if c == "{":
            pos[0] += 1
            items, mp = [], {}
            while True:
                ws()
                if body[pos[0]] == "}":
                    pos[0] += 1
                    return mp if mp else items
                if body[pos[0]] == '"':
                    m = re.match(r'"([^"]*)":', body[pos[0]:])
                    if m:
                        pos[0] += m.end()
                        mp[m.group(1)] = val()
                        continue
                items.append(val())
        if c == '"':
            m = re.match(r'"([^"]*)"', body[pos[0]:])
            pos[0] += m.end()
            return m.group(0)[1:-1]
        m = re.match(r"true|false", body[pos[0]:])
        if m:
            pos[0] += m.end()
            return m.group(0) == "true"
        m = re.match(r"-?[\d.]+(e[+-]?\d+)?", body[pos[0]:])
        pos[0] += m.end()
        return float(m.group(0))
    return val()


class Elements(unittest.TestCase):
    def test_elements_present(self):
        with tempfile.TemporaryDirectory() as d:
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake")), os.path.join(d, "addon"))
            self.assertEqual(r, "ok")
            t = lua_dump(os.path.join(gen, "fx.lua"))
        self.assertEqual(sorted(t["elements"]), ["aerialrec", "hit", "hit_finish", "hit_guard", "kiseki", "sys11", "sys12", "sys13"])
        self.assertEqual(t["frameHz"], 60)
        self.assertEqual(len(t["elements"]["hit"]["frames"]), 2)

    def test_vert_layout(self):
        """11 numbers per vertex: x,y,z (Sora frame: unbound = (-x, -y, z)), ox, oy (camera right, up = -KH down), u, v, r,g,b,a"""
        with tempfile.TemporaryDirectory() as d:
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake")), os.path.join(d, "addon"))
            t = lua_dump(os.path.join(gen, "fx.lua"))
        b = t["elements"]["hit"]["frames"][0]["batches"][0]
        v = b["verts"]
        self.assertEqual(len(v), 3 * 11)
        self.assertEqual(v[:7], [-1.0, -2.0, 3.0, 0.5, -0.25, 0.0, 0.0])
        # colour = KH2 colour x 1.992188 clamped (fxbake): 16384 -> 254, 8192 -> 127, 4096 -> 64, 32767 -> 255
        self.assertEqual(v[7:11], [254.0, 127.0, 64.0, 255.0])
        self.assertEqual(v[11:13], [-2.0, -2.0])   # second vertex x, y
        self.assertEqual(b["blend"], 0)
        self.assertEqual(b["flags"], 1)
        self.assertEqual(b["tex"], "fx0")

    def test_blend2_skipped(self):
        fx = fixture_effects()
        quad = [vert(1, 1, 1, 0, 0, 0, 0.0, 0.0)] * 3
        keep, drop, alpha = batch(0, 1, 2, quad), batch(0, 1, 1, quad), batch(1, 1, 6, quad)
        fx["w_ex010.1"] = ([[keep, drop, alpha]], {})
        with tempfile.TemporaryDirectory() as d:
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake"), fx), os.path.join(d, "addon"))
            t = lua_dump(os.path.join(gen, "fx.lua"))
        bs = t["elements"]["hit"]["frames"][0]["batches"]
        self.assertEqual([b["blend"] for b in bs], [0, 1])   # dest ZERO (blend 2) is dropped; ONE = additive 0, INVSRCALPHA = alpha 1

    def test_frames_kept_as_recorded(self):
        """research B s3: fxrec records at frame time 1.0, every 30 Hz step is already there twice: no frame is dropped, frameHz 60"""
        fx = fixture_effects()
        quad = [vert(1, 1, 1, 0, 0, 0, 0.0, 0.0)] * 3
        a, b = batch(0, 1, 2, quad), batch(1, 1, 2, quad)
        fx["w_ex010.1"] = ([[a], [a], [b], [b], [a], [a]], {})
        with tempfile.TemporaryDirectory() as d:
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake"), fx), os.path.join(d, "addon"))
            t = lua_dump(os.path.join(gen, "fx.lua"))
        self.assertEqual(len(t["elements"]["hit"]["frames"]), 6)
        self.assertEqual(t["frameHz"], 60)

    def test_aerialrec_packs_sora0_bound_kept(self):
        fx = fixture_effects()
        quad = fx["sora.0"][0][0][0]
        fx["sora.0"] = ([[quad], [quad]], {"flags": 1})   # PAX flag bit 0: bound
        with tempfile.TemporaryDirectory() as d:
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake"), fx), os.path.join(d, "addon"))
            t = lua_dump(os.path.join(gen, "fx.lua"))
        self.assertEqual(len(t["elements"]["aerialrec"]["frames"]), 2)
        self.assertTrue(t["elements"]["aerialrec"].get("bound"))
        self.assertFalse(t["elements"]["hit"].get("bound"))

    def test_missing_element_is_left_out(self):
        fx = fixture_effects()
        del fx["system.13"]
        with tempfile.TemporaryDirectory() as d:
            r, gen, msgs = run_build(make_bake(os.path.join(d, "bake"), fx), os.path.join(d, "addon"))
            t = lua_dump(os.path.join(gen, "fx.lua"))
        self.assertNotIn("sys13", t["elements"])
        self.assertTrue(any("sys13" in m for m in msgs))


# ---- formfx job: Drive form effects (sora.1..27 drive-in / revert in fx.lua, valor / wisdom / final in gen/fx_<form>.lua)
def form_effects():
    fx = fixture_effects()
    quad = fx["w_ex010.1"][0][0][0]
    fx["sora.1"] = ([[quad], [quad]], {"bone": 16384, "flags": 1})   # 0x4000 = the actor root
    fx["sora.2"] = ([[quad]], {"bone": 67})
    fx["sora.15"] = ([[quad]], {"bone": 67})
    fx["sora.110"] = ([[quad]], {})
    fx["valor.0"] = ([[quad]], {"bone": 16384, "flags": 1})
    wrap = batch(0, 1, 2, [vert(1, 2, 3, 0.5, 0.25, 0, 0.0, 0.0), vert(2, 2, 3, 0.5, 0.25, 0, 1.0, 0.0), vert(2, 3, 3, 0.5, 0.25, 0, 1.0, 1.0)])
    fx["valor.1"] = ([[wrap], [wrap], [wrap]], {"bone": 16384, "loops": 1})   # texture 0 wrapped (the sparks clamp it)
    fx["valor.100"] = ([[quad]], {"bone": 67})
    fx["valor.13"] = ([[quad]], {"bone": 16389})
    fx["final.20"] = ([[batch(1, 1, 2, [vert(0, 0, 0, 0, 0, 0, 0.0, 0.0)] * 3)]], {})
    return fx


def write_recipe(bake, actors=None, json_loops=None):
    """a made-up sounds_recipe.json (Build-KH2 copies the real one to <bake>/sounds/) and kh2_fx.json loop counts"""
    trig = lambda f, e: {"frame": f, "kind": "fx", "type": "effect_caster", "fx": e}  # noqa: E731
    actors = actors if actors is not None else {
        "0": {"name": "sora", "slots": {"210": {"name": "A120", "triggers": [trig(0, "sora.1"), trig(0, "sora.2")]}}},
        "10": {"name": "valor", "slots": {
            "215": {"name": "215", "triggers": [trig(0, "valor.1"), trig(0, "valor.100")]},
            "620": {"name": "B303", "triggers": [trig(0, "valor.13"), trig(42, "valor.15"),
                                                 {"frame": 3, "kind": "sfx", "type": "play_sound", "sounds": []}]},
            "162": {"name": "A212", "triggers": [trig(0, "valor.0")]}}},
        "14": {"name": "final", "slots": {"612": {"name": "E302", "triggers": [trig(26, "final.20")]}}},
    }
    os.makedirs(os.path.join(bake, "sounds"), exist_ok=True)
    with open(os.path.join(bake, "sounds", "sounds_recipe.json"), "w") as f:
        json.dump({"actors": actors, "effects": {}}, f)
    if json_loops is not None:
        with open(os.path.join(bake, "fx", "kh2_fx.json"), "w") as f:
            json.dump({"_meta": {}, "effects": {k: {"loops": v} for k, v in json_loops.items()}}, f)


def read_index(gen):
    return lua_dump(os.path.join(gen, "fxdrive.lua"))


def pack_elems(gen, pack):
    out = os.path.dirname(os.path.dirname(os.path.dirname(gen)))
    return {n: fxpack.decode_element(p) for n, p in fxpack.read_pack(os.path.join(out, "data_static", "kh2sora", "fx", pack + ".dat")).items()}


class DriveForms(unittest.TestCase):
    def build(self, fx=None, recipe=True, loops=None):
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        bake = make_bake(os.path.join(d, "bake"), fx or form_effects())
        if recipe:
            write_recipe(bake, json_loops=loops)
        r, gen, msgs = run_build(bake, os.path.join(d, "addon"))
        return r, gen, msgs

    def test_fx_lua_byte_identical(self):
        """the Keyblade elements' gen/fx.lua does not change when the recording also holds Drive elements"""
        r1, gen1, _ = self.build(fx=fixture_effects())
        r2, gen2, _ = self.build()
        self.assertEqual(open(os.path.join(gen1, "fx.lua"), "rb").read(), open(os.path.join(gen2, "fx.lua"), "rb").read())
        self.assertFalse(os.path.exists(os.path.join(gen2, "fx")))

    def test_index(self):
        r, gen, _ = self.build()
        self.assertEqual(r, "ok")
        t = read_index(gen)
        self.assertEqual(t["frameHz"], 60)
        self.assertEqual(t["change"], ["sora.1", "sora.2"])   # in id order, only the recorded ones
        self.assertEqual(t["revert"], ["sora.15"])
        self.assertEqual(t["quickrun"], ["sora.110"])
        self.assertEqual(sorted(t["packs"]), ["drive", "final", "valor"])   # wisdom: nothing recorded
        self.assertEqual(t["packs"]["valor"]["file"], "data_static/kh2sora/fx/valor.dat")
        self.assertEqual(t["packs"]["valor"]["elements"], 4)
        self.assertEqual(t["pack_of"], {"sora.1": "drive", "sora.2": "drive", "sora.15": "drive", "sora.110": "drive",
                                        "valor.0": "valor", "valor.1": "valor", "valor.13": "valor", "valor.100": "valor",
                                        "final.20": "final"})
        f = t["forms"]
        self.assertEqual(f["valor"]["elements"], ["valor.0", "valor.1", "valor.13", "valor.100"])
        self.assertEqual(f["valor"]["entry"], ["valor.1", "valor.100"])   # slot 215 @0 set (DATA), recorded ones
        self.assertEqual(f["valor"]["aerialrec"], "valor.0")
        self.assertNotIn("aerialrec", f["final"])

    def test_pack_elements(self):
        r, gen, _ = self.build(loops={"valor.1": 1, "valor.13": 0})
        e = pack_elems(gen, "drive")
        self.assertEqual(sorted(e), ["sora.1", "sora.110", "sora.15", "sora.2"])
        self.assertEqual(e["sora.1"]["bone"], 16384)
        self.assertTrue(e["sora.1"]["bound"])
        self.assertEqual(len(e["sora.1"]["frames"]), 2)
        self.assertEqual(e["sora.2"]["bone"], 67)
        v = pack_elems(gen, "valor")
        self.assertTrue(v["valor.1"]["loop"])
        self.assertFalse(v["valor.13"]["loop"])
        self.assertEqual(v["valor.13"]["bone"], 16389)
        tex, blend, flags, vs = v["valor.1"]["frames"][0][0]
        self.assertEqual((tex, blend, flags), ("fx0_00", 0, 1))   # fx0 is clamped for the Keyblade elements, wrapped here
        self.assertEqual(len(vs), 3)
        # values as gen/fx.lua would hold them (unbound: (-x, -y, z), oy = -oy), within the quantization step
        for got, want in zip(vs[0], (-1, -2, 3, 0.5, -0.25, 0.0, 0.0, 254, 127, 64, 255)):
            self.assertAlmostEqual(got, want, delta=0.01)

    def test_conflicting_texture_gets_own_vtf_source(self):
        r, gen, _ = self.build()
        work = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(gen))), "work", "materialsrc", "kh2sora", "fx")
        self.assertTrue(os.path.isfile(os.path.join(work, "fx0_00.tga")))
        self.assertNotEqual(open(os.path.join(work, "fx0.txt")).read(), open(os.path.join(work, "fx0_00.txt")).read())
        self.assertTrue(os.path.isfile(os.path.join(work, "fx1.tga")))   # final.20's texture (kiseki uses it too, same clamps)

    def test_texture_wrapped_and_clamped_in_packs_gets_two_vtfs(self):
        """a pack-only texture used wrapped by one batch and clamped by another: each batch keeps its own clamps (a wrapped batch's
        u / v go past 1: one clamped VTF for both would smear it)"""
        fx = form_effects()
        tri = [vert(0, 0, 0, 0, 0, 0, 0.0, 0.0), vert(1, 0, 0, 0, 0, 0, 1.9, 0.0), vert(1, 1, 0, 0, 0, 0, 1.9, 1.0)]
        fx["final.21"] = ([[batch(2, 1, 2, tri), batch(2, 1, 2, tri, clamp=(1, 1))]], {})
        fx["final.22"] = ([[batch(3, 1, 2, tri)]], {})   # one use only: the plain name
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        _r, gen, _m = run_build(make_bake(os.path.join(d, "bake"), fx, [tex4()] * 4), os.path.join(d, "addon"))
        e = pack_elems(gen, "final")
        self.assertEqual([b[0] for b in e["final.21"]["frames"][0]], ["fx2_00", "fx2_11"])
        self.assertEqual(e["final.22"]["frames"][0][0][0], "fx3")
        work = os.path.join(d, "addon", "work", "materialsrc", "kh2sora", "fx")
        self.assertEqual(sorted(n for n in os.listdir(work) if n.startswith("fx2") and n.endswith(".txt")), ["fx2_00.txt", "fx2_11.txt"])
        self.assertNotEqual(open(os.path.join(work, "fx2_00.txt")).read(), open(os.path.join(work, "fx2_11.txt")).read())

    def test_triggers_from_recipe(self):
        """effect_caster rows of the form's motions, keyed by the slots.json sequence name (else "s<slot>"); rows for an element
        the recording lacks are left out"""
        r, gen, msgs = self.build()
        f = read_index(gen)
        self.assertEqual(f["forms"]["valor"]["triggers"], {"a304": [[0.0, "valor.13"]], "entry": [[0.0, "valor.1"], [0.0, "valor.100"]],
                                                          "airrecover": [[0.0, "valor.0"]]})
        self.assertEqual(f["forms"]["final"]["triggers"], {"a302": [[26.0, "final.20"]]})
        self.assertEqual(f["triggers"], {"drivein": [[0.0, "sora.1"], [0.0, "sora.2"]]})   # base Sora's drive-in motion A120 (slots.json drivein 210, drive work)
        self.assertTrue(any("valor.15" in m for m in msgs))

    def test_no_recipe_no_triggers(self):
        r, gen, _ = self.build(recipe=False)
        f = read_index(gen)
        self.assertNotIn("triggers", f["forms"]["valor"])
        self.assertNotIn("triggers", f)
        self.assertEqual(f["forms"]["valor"]["entry"], ["valor.1", "valor.100"])   # the static slot 215 list (DATA) still holds

    def test_no_drive_elements_no_index(self):
        """an old recording (Keyblade elements only): fx.lua as before, no fxdrive.lua, no packs, one log line"""
        r, gen, msgs = self.build(fx=fixture_effects())
        self.assertFalse(os.path.exists(os.path.join(gen, "fxdrive.lua")))
        out = os.path.dirname(os.path.dirname(os.path.dirname(gen)))
        self.assertFalse(os.path.exists(os.path.join(out, "data_static", "kh2sora", "fx")))
        self.assertEqual(len([m for m in msgs if "no Drive form effects" in m]), 1)

    def test_stale_files_removed(self):
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        out = os.path.join(d, "addon")
        gen = os.path.join(out, "lua", "kh2sora", "gen")
        os.makedirs(os.path.join(gen, "fx"))
        os.makedirs(os.path.join(out, "data_static", "kh2sora", "fx"))
        for f in (os.path.join(gen, "fx", "valor_1.lua"), os.path.join(gen, "fxdrive.lua"), os.path.join(out, "data_static", "kh2sora", "fx", "wisdom.dat")):
            open(f, "w").write("stale")
        r, gen, _ = run_build(make_bake(os.path.join(d, "bake"), form_effects()), out)
        self.assertFalse(os.path.exists(os.path.join(gen, "fx")))
        self.assertFalse(os.path.exists(os.path.join(out, "data_static", "kh2sora", "fx", "wisdom.dat")))
        self.assertTrue(os.path.exists(os.path.join(out, "data_static", "kh2sora", "fx", "valor.dat")))

    def test_frame_cap(self):
        """a 600-frame loop is cut at fxdata.FORM_FRAME_CAP frames (file size); a shorter one is kept whole"""
        fx = form_effects()
        quad = fx["w_ex010.1"][0][0][0]
        fx["valor.1"] = ([[quad]] * (fxdata.FORM_FRAME_CAP + 5), {"loops": 1})
        r, gen, msgs = self.build(fx=fx)
        v = pack_elems(gen, "valor")
        self.assertEqual(len(v["valor.1"]["frames"]), fxdata.FORM_FRAME_CAP)
        self.assertEqual(v["valor.1"]["recorded"], fxdata.FORM_FRAME_CAP + 5)
        self.assertNotIn("recorded", v["valor.13"])


    def test_frame_cap_spares_a_one_shot(self):
        """a long element KH2 does not loop (kh2_fx.json loops 0; Master's D334 spin, 241 frames) keeps every frame"""
        fx = form_effects()
        quad = fx["w_ex010.1"][0][0][0]
        n = fxdata.FORM_FRAME_CAP + 5
        fx["valor.13"] = ([[quad]] * n, {})
        fx["valor.1"] = ([[quad]] * n, {})
        r, gen, msgs = self.build(fx=fx, loops={"valor.1": 1, "valor.13": 0})
        v = pack_elems(gen, "valor")
        self.assertEqual(len(v["valor.13"]["frames"]), n)
        self.assertNotIn("recorded", v["valor.13"])
        self.assertEqual(len(v["valor.1"]["frames"]), fxdata.FORM_FRAME_CAP)


class LaterForms(unittest.TestCase):
    """formfx2 job: Master / Limit / Anti and base Sora's ground abilities (Guard Break A314, Flash Step A318)"""

    def build(self, drive=True):
        fx = form_effects() if drive else fixture_effects()
        quad = fx["w_ex010.1"][0][0][0]
        for n in ("master.0", "master.1", "master.100", "master.20", "limit.0", "limit.2", "limit.40", "limit.20", "limit.23", "limit.32",
                  "limit.34", "limit.24", "limit.37", "limit.46", "anti.0", "anti.12", "anti.13", "anti.14", "anti.15", "anti.16", "anti.23",
                  "sora.30", "sora.31", "sora.32", "sora.53", "sora.54", "sora.55", "sora.56"):
            fx[n] = ([[quad]], {"bone": 16384, "flags": 1})
        trig = lambda f, e: {"frame": f, "kind": "fx", "type": "effect_caster", "fx": e}  # noqa: E731
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        bake = make_bake(os.path.join(d, "bake"), fx)
        write_recipe(bake, actors={
            "0": {"name": "sora", "slots": {"660": {"triggers": [trig(24, "sora.31"), trig(28, "sora.30"), trig(30, "sora.32")]},
                                            "676": {"triggers": [trig(8, "sora.53")]}, "664": {"triggers": [trig(0, "sora.44")]}}},
            "12": {"name": "limit", "slots": {"844": {"triggers": [trig(0, "limit.40")]}, "215": {"triggers": [trig(0, "limit.2")]}}},
            "13": {"name": "master", "slots": {"736": {"triggers": [trig(20, "master.20")]}}},
            "15": {"name": "anti", "slots": {"616": {"triggers": [trig(4, "anti.23")]}, "160": {"triggers": [trig(0, "anti.0")]}}}})
        r, gen, msgs = run_build(bake, os.path.join(d, "addon"))
        self.assertEqual(r, "ok")
        return gen, read_index(gen)

    def test_forms(self):
        gen, t = self.build()
        for f, n in (("master", 4), ("limit", 10), ("anti", 7)):
            self.assertEqual(t["packs"][f]["elements"], n, f)
            self.assertEqual(len(pack_elems(gen, f)), n)
            self.assertEqual(t["forms"][f]["aerialrec"], f + ".0")    # slot 162 @0 (Anti: F212 slot 160), DATA recipe
        self.assertEqual(t["forms"]["master"]["entry"], ["master.1", "master.100"])
        self.assertEqual(t["forms"]["master"]["triggers"], {"a333": [[20.0, "master.20"]]})
        self.assertEqual(t["forms"]["limit"]["triggers"], {"entry": [[0.0, "limit.2"]], "k400": [[0.0, "limit.40"]]})
        self.assertEqual(t["forms"]["anti"]["triggers"], {"a303": [[4.0, "anti.23"]], "s160": [[0.0, "anti.0"]]})

    def test_hit_and_code_elements(self):
        """hit = atkp EffectOnHit -> the form's own hit spark (PAX key 1 / mask 1 << (EffectOnHit - 1)); code = started by KH2's
        code, no motion trigger"""
        _gen, t = self.build()
        f = t["forms"]
        self.assertEqual(f["anti"]["hit"], {"1": "anti.13", "2": "anti.16", "3": "anti.14", "4": "anti.15"})
        self.assertEqual(f["limit"]["hit"], {"1": "limit.24", "2": "limit.37", "3": "limit.46"})
        self.assertEqual(f["limit"]["code"], {"charge": "limit.20", "shot": "limit.23", "trail": "limit.32", "catch": "limit.34"},
                         "no arcanum: limit.35 / .36 are not in this recording")
        for k in ("hit", "code"):
            self.assertNotIn(k, f["master"])
            self.assertNotIn(k, f["valor"])

    def test_limit_code(self):
        """fx hookup task 4: Ars Arcanum's two blade glows are one key with a list; only recorded elements"""
        fx = form_effects()
        quad = fx["w_ex010.1"][0][0][0]
        for have, want in (((35, 36), ["limit.35", "limit.36"]), ((36,), ["limit.36"])):
            f2 = dict(fx)
            for i in (20, 23, 32, 34) + have:
                f2["limit.%d" % i] = ([[quad]], {"bone": 16387, "flags": 1})
            d = tempfile.mkdtemp()
            self.addCleanup(lambda d=d: __import__("shutil").rmtree(d, ignore_errors=True))
            _r, gen, _m = run_build(make_bake(os.path.join(d, "bake"), f2), os.path.join(d, "addon"))
            self.assertEqual(read_index(gen)["forms"]["limit"]["code"], {"charge": "limit.20", "shot": "limit.23", "trail": "limit.32",
                                                                         "catch": "limit.34", "arcanum": want})

    def test_ground_abilities(self):
        gen, t = self.build()
        self.assertEqual(t["ground"], {"a314": ["sora.30", "sora.31", "sora.32"], "a318": ["sora.53", "sora.54", "sora.55", "sora.56"]})
        self.assertEqual(t["packs"]["ground"]["elements"], 7)
        self.assertEqual(t["pack_of"]["sora.53"], "ground")
        self.assertEqual(t["pack_of"]["sora.1"], "drive")
        self.assertEqual(sorted(pack_elems(gen, "drive")), ["sora.1", "sora.110", "sora.15", "sora.2"])   # the drive pack stays
        tr = {s: v for s, v in t["triggers"].items()}
        self.assertEqual(sorted(sum(([e for _f, e in v] for v in tr.values()), [])), ["sora.30", "sora.31", "sora.32", "sora.53"])

    def test_ground_absent(self):
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        _r, gen, _m = run_build(make_bake(os.path.join(d, "bake"), form_effects()), os.path.join(d, "addon"))
        t = read_index(gen)
        for k in ("ground", "air", "bodyhit"):
            self.assertNotIn(k, t)
            self.assertNotIn(k, t["packs"])
        self.assertNotIn("sora.14", t["pack_of"])


class Abilities(unittest.TestCase):
    """formfx3 job: the effects of the ground abilities B / C (pack "ground") and the air abilities (pack "air"), Sora's own hit sparks"""
    GROUND = {"a314": [30, 31, 32], "a315": [44, 45, 46, 47, 48], "a316": [33, 34], "a318": [53, 54, 55, 56], "a319": [49, 50],
              "a320": [40, 41], "a321": [39]}
    AIR = {"a343": [35, 36, 37, 38], "a346": [51, 52]}
    # slot -> [(GFR, element)] = frame trigger 1 of P_EX100.mset (DATA recipe actor 0)
    TRIG = {660: [(24, 31), (28, 30), (30, 32)], 664: [(0, 44), (0, 45), (0, 46), (0, 47), (34, 48)], 668: [(2, 33), (28, 34)],
            676: [(8, 53), (18, 54), (18, 55), (18, 56)], 680: [(14, 49), (14, 50)], 684: [(18, 40), (18, 41)], 688: [(0, 39)],
            776: [(18, 35), (32, 36), (48, 37), (80, 38)], 788: [(10, 51), (60, 52)]}

    def build(self, leave=()):
        fx = form_effects()
        quad = fx["w_ex010.1"][0][0][0]
        for i in [14] + list(range(30, 57)):
            if i not in leave:
                fx["sora.%d" % i] = ([[quad]], {"bone": 16384, "flags": 1})
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        bake = make_bake(os.path.join(d, "bake"), fx)
        write_recipe(bake, actors={"0": {"name": "sora", "slots": {str(s): {"triggers": [
            {"frame": f, "kind": "fx", "type": "effect_caster", "fx": "sora.%d" % e} for f, e in v]} for s, v in self.TRIG.items()}}})
        r, gen, _m = run_build(bake, os.path.join(d, "addon"))
        self.assertEqual(r, "ok")
        return gen, read_index(gen)

    def test_moves_and_packs(self):
        gen, t = self.build()
        names = lambda m: {k: ["sora.%d" % i for i in v] for k, v in m.items()}  # noqa: E731
        self.assertEqual(t["ground"], names(self.GROUND))
        self.assertEqual(t["air"], names(self.AIR))
        self.assertEqual(sorted(pack_elems(gen, "ground")), sorted(sum(names(self.GROUND).values(), []) + ["sora.42", "sora.43"]))
        self.assertEqual(sorted(pack_elems(gen, "air")), sorted(sum(names(self.AIR).values(), []) + ["sora.14"]))
        self.assertEqual(sorted(pack_elems(gen, "drive")), ["sora.1", "sora.110", "sora.15", "sora.2"])   # the drive pack stays
        for pk in ("ground", "air"):
            for n in pack_elems(gen, pk):
                self.assertEqual(t["pack_of"][n], pk)

    def test_body_hit_sparks(self):
        """atkp EffectOnHit -> Sora's own spark (PAX key 1, mask 1 << (EffectOnHit - 1))"""
        _gen, t = self.build()
        self.assertEqual(t["bodyhit"], {"1": "sora.14", "2": "sora.42", "3": "sora.43"})

    def test_triggers(self):
        """every ability's rows, keyed by the slots.json name or "s<slot>"; a move's triggered elements = its set"""
        _gen, t = self.build()
        names = fxdata.seq_names()
        for s, rows in self.TRIG.items():
            self.assertEqual(t["triggers"][names.get(s, "s%d" % s)], [[float(f), "sora.%d" % e] for f, e in rows], s)
        fired = {e for v in self.TRIG.values() for _f, e in v}
        self.assertEqual(fired, {i for m in (self.GROUND, self.AIR) for v in m.values() for i in v})

    def test_sets_are_recorded(self):
        """every id a pack wants is in the recorder's keep list"""
        sys.path.insert(0, os.path.join(BUILDER, "sorabuild", "steps"))
        import fxrec
        want = {i for m in (fxdata.GROUND_SETS, fxdata.AIR_SETS, fxdata.DRIVE_SETS) for v in m.values() for i in v} | set(fxdata.BODY_HIT.values())
        self.assertEqual(want - set(fxrec.keep_list()["P_EX100.a.us"]), set())
        self.assertEqual(set(fxdata.GROUND_HITS) | set(fxdata.AIR_HITS), set(fxdata.BODY_HIT.values()))

    def test_partial_recording(self):
        """a formfx2 recording (Guard Break / Flash Step only): no air pack, no hit sparks, the ground pack as it was"""
        gen, t = self.build(leave=[14] + list(range(33, 53)))
        self.assertEqual(sorted(t["ground"]), ["a314", "a318"])
        self.assertEqual(t["packs"]["ground"]["elements"], 7)
        for k in ("air", "bodyhit"):
            self.assertNotIn(k, t)
        self.assertNotIn("air", t["packs"])


def magic_effects(drive=True):
    """the Keyblade fixture (+ the Drive fixture) + recorded spell elements (magic task 3 names: <spell>_<tier>.<id>, tails ~<f>)"""
    fx = form_effects() if drive else fixture_effects()
    quad = fx["w_ex010.1"][0][0][0]
    black = batch(0, 1, 2, [vert(1, 2, 3, 0, 0, 0, 0.0, 0.0, (0, 0, 0, 0))] * 3)
    fx["fire_1.0"] = ([[quad]] * 4, {"bone": 16387, "loops": 1})   # the cast glow loop itself: only its tails ship
    fx["fire_1.0~22"] = ([[quad]] * 3, {"bone": 16387})
    fx["fire_1.0~28"] = ([[quad]] * 3, {"bone": 16387})
    fx["fire_1.2"] = ([[quad], [quad]], {"bone": 16384, "flags": 1})
    fx["fire_1.9"] = ([[quad]], {})                                 # Final Form's (formmagic)
    fx["fire_2.2"] = ([[quad]], {"bone": 16384, "flags": 1})
    fx["fire_2.3"] = ([[black]], {})                                # draws nothing: not shipped
    fx["blizzard_1.0~16"] = ([[quad]], {})
    fx["blizzard_1.2"] = ([[quad]], {})
    fx["cure_3.4"] = ([[quad]], {"bone": 16393})
    return fx


def magic2_effects():
    """+ Magnet and Reflect (magic 2 task 1): Magnet has a cast glow, Reflect's element 0 is the barrier"""
    fx = magic_effects()
    quad = fx["w_ex010.1"][0][0][0]
    fx["magnet_1.0"] = ([[quad]] * 4, {"bone": 16387, "loops": 1})
    fx["magnet_1.0~30"] = ([[quad]] * 3, {"bone": 16387})
    fx["magnet_1.0~34"] = ([[quad]] * 3, {"bone": 16387})
    fx["magnet_1.3"] = ([[quad]] * 600, {"loops": 1})
    for i in (0, 2, 4, 8, 12, 16):
        fx["reflect_1.%d" % i] = ([[quad]], {"bone": 16384, "flags": 577})
    return fx


REAL_BAKE = devpaths.BAKE


@unittest.skipUnless(os.path.isfile(os.path.join(REAL_BAKE, fxdata.RECIPE_REL)), "no sounds_recipe.json in the bake")
class CodeStarted(unittest.TestCase):
    def test_not_by_a_motion_too(self):
        """cl_limit.lua / cl_shots.lua start the `code` elements, cl_fx.lua's motion path the triggers: one in both lists is drawn twice"""
        recipe = fxdata.read_recipe(REAL_BAKE, lambda *a: None)
        for f, ids in fxdata.FORM_CODE.items():
            code = {"%s.%d" % (f, j) for i in ids.values() for j in (i if isinstance(i, list) else [i])}
            tr = fxdata.recipe_triggers(recipe, fxdata.FORM_ACTORS[f], {"%s.%d" % (f, i) for i in range(200)}, lambda *a: None)
            self.assertTrue(tr, f)
            twice = {e for rows in tr.values() for _, e in rows} & code
            self.assertEqual(twice, set(), f)
            self.assertFalse(code & {"%s.%d" % (f, i) for i in list(fxdata.FORM_HIT.get(f, {}).values()) + fxdata.FORM_ENTRY}, f)


class Magic(unittest.TestCase):
    def build(self, fx=None):
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        bake = make_bake(os.path.join(d, "bake"), fx or magic_effects())
        write_recipe(bake)
        return run_build(bake, os.path.join(d, "addon"))

    def test_magic_index(self):
        r, gen, msgs = self.build()
        self.assertEqual(r, "ok")
        t = read_index(gen)
        self.assertEqual(t["packs"]["magic"]["file"], "data_static/kh2sora/fx/magic.dat")
        self.assertEqual(t["packs"]["magic"]["elements"], 8)
        m = t["magic"]
        self.assertEqual(sorted(m), ["blizzard", "cure", "fire"])          # thunder, magnet, reflect: none recorded
        self.assertEqual(m["fire"]["1"]["elements"], ["fire_1.2", "fire_1.9"])
        self.assertEqual(m["fire"]["1"]["glow"], {"56": "fire_1.0~22", "57": "fire_1.0~28", "58": "fire_1.0~28"})
        self.assertEqual(m["fire"]["2"]["elements"], ["fire_2.2"])
        self.assertNotIn("glow", m["fire"]["2"])
        self.assertNotIn("2", m["blizzard"])
        self.assertEqual(m["blizzard"]["1"]["glow"], {"59": "blizzard_1.0~16"})
        self.assertEqual(m["cure"]["3"]["elements"], ["cure_3.4"])
        self.assertEqual(t["magic_motions"], {"fire": [56.0, 57.0, 58.0], "blizzard": [59.0, 60.0, 61.0], "thunder": [62.0, 63.0, 64.0],
                                        "cure": [65.0, 67.0], "magnet": [68.0, 70.0], "reflect": [71.0, 72.0, 73.0]})
        for n in ("fire_1.2", "fire_1.0~22", "cure_3.4"):
            self.assertEqual(t["pack_of"][n], "magic")
        for n in ("fire_1.0", "fire_2.3"):
            self.assertNotIn(n, t["pack_of"])
        self.assertTrue(any("fire_2.3" in x and "draws nothing" in x for x in msgs))
        self.assertTrue(any(x.startswith("kh2sora: FX magic ") for x in msgs))
        # the Drive part is unchanged by the magic elements
        self.assertEqual(t["forms"]["valor"]["elements"], ["valor.0", "valor.1", "valor.13", "valor.100"])
        self.assertNotIn("fire_1.2", t["forms"]["valor"]["elements"])

    def test_reflect_element0_kept(self):
        r, gen, msgs = self.build(magic2_effects())
        m = read_index(gen)["magic"]
        self.assertEqual(m["reflect"]["1"], {"elements": ["reflect_1.0", "reflect_1.2", "reflect_1.4", "reflect_1.12", "reflect_1.16"]}, "element 0 = the barrier, 12+ = the forms', 7..11 never started")
        self.assertEqual(m["magnet"]["1"], {"elements": ["magnet_1.3"], "glow": {"68": "magnet_1.0~34", "70": "magnet_1.0~30"}})
        e = pack_elems(gen, "magic")
        self.assertEqual(len(e["magnet_1.3"]["frames"]), 302, "the 600-frame loop is cut to the longest life (Master: grow 16 + hold 270 + shrink 16)")

    def test_magic_pack_elements(self):
        r, gen, _ = self.build()
        e = pack_elems(gen, "magic")
        self.assertEqual(sorted(e), ["blizzard_1.0~16", "blizzard_1.2", "cure_3.4", "fire_1.0~22", "fire_1.0~28", "fire_1.2", "fire_1.9", "fire_2.2"])
        self.assertEqual(e["fire_1.2"]["bone"], 16384)
        self.assertTrue(e["fire_1.2"]["bound"])
        self.assertEqual(len(e["fire_1.0~22"]["frames"]), 3)
        self.assertEqual(e["cure_3.4"]["bone"], 16393)

    def test_magic_without_drive(self):
        """a recording with the Keyblade + spell elements only: the index still lists the magic pack"""
        r, gen, msgs = self.build(magic_effects(drive=False))
        t = read_index(gen)
        self.assertEqual(sorted(t["packs"]), ["magic"])
        self.assertNotIn("forms", t)
        self.assertEqual(t["magic"]["fire"]["1"]["elements"], ["fire_1.2", "fire_1.9"])

    def test_no_magic_no_magic_pack(self):
        r, gen, msgs = self.build(form_effects())
        t = read_index(gen)
        self.assertNotIn("magic", t["packs"])
        self.assertNotIn("magic", t)
        self.assertNotIn("magic_motions", t)


class Pack(unittest.TestCase):
    """builder/gmod/fxpack.py on its own: quantization bound, delta frames, lossless culling, the LZMA container"""
    def frames(self):
        tri = lambda d, a: [(10.0 + d, -20.5, 3.25, 0.5, -0.75, 0.125, 0.875, 200, 100, 50, a)] * 3  # noqa: E731
        return [[("fxA", 0, 1, tri(0, 255) + tri(1, 0)), (None, 1, 0, tri(2, 128))],
                [("fxA", 0, 1, tri(0.5, 255) + tri(1, 0)), (None, 1, 0, tri(2.5, 128))]]

    def test_roundtrip_error_and_cull(self):
        p, st = fxpack.encode_element(self.frames(), True, 16389, True, 0, None)
        e = fxpack.decode_element(p)
        self.assertEqual((e["bound"], e["loop"], e["bone"]), (True, True, 16389))
        self.assertEqual(len(e["frames"]), 2)
        t, bl, fl, vs = e["frames"][0][0]
        self.assertEqual((t, bl, fl, len(vs)), ("fxA", 0, 1, 3))   # the alpha-0 triangle is left out
        self.assertEqual(e["frames"][0][1][0], None)
        for fi, f in enumerate(self.frames()):
            for (t0, _b0, _f0, want), (t1, _b1, _f1, got) in zip(f, e["frames"][fi]):
                want = fxpack.cull(want, _b0)
                for w, g in zip(want, got):
                    self.assertEqual(tuple(g[7:]), tuple(w[7:]))   # colours exact
                    for k in range(7):
                        self.assertLessEqual(abs(g[k] - w[k]), max(st["err_pos"], st["err_off"], st["err_uv"]) + 1e-9)
        self.assertLess(st["err_pos"], 0.002)

    def test_delta_mode(self):
        p, _ = fxpack.encode_element(self.frames(), False, 0, False, 0, None)
        e = fxpack.decode_element(p)
        self.assertAlmostEqual(e["frames"][1][0][3][0][0], 10.5, delta=0.001)

    def test_lzma_container(self):
        raw = bytes(range(256)) * 50
        c = fxpack.gmod_lzma(raw)
        self.assertEqual(c[0], 0x5D)   # props lc 3 lp 0 pb 2
        self.assertEqual(struct.unpack_from("<Q", c, 5)[0], len(raw))   # the real size (util.Decompress allocates by it)
        self.assertEqual(fxpack.gmod_unlzma(c), raw)

    def test_big_payload_in_chunks(self):
        """a payload over CHUNK is written as method 2: {u32 length, LZMA block} per CHUNK bytes; a small one stays method 1"""
        big, small = bytes((i * 7 + i // 251) % 256 for i in range(fxpack.CHUNK * 2 + 5)), b"small" * 9
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "x.dat")
            fxpack.write_pack(path, [("a.1", big), ("a.2", small)])
            raw = open(path, "rb").read()
            self.assertEqual(fxpack.read_pack(path), {"a.1": big, "a.2": small})
        off, size, method, rawlen = struct.unpack_from("<IIBI", raw, 8 + 4)
        self.assertEqual((method, rawlen), (fxpack.METHOD_CHUNKS, len(big)))
        self.assertEqual(struct.unpack_from("<IIBI", raw, 8 + 17 + 4)[2], fxpack.METHOD_LZMA)
        q, sizes = off, []
        while q < off + size:
            ln = struct.unpack_from("<I", raw, q)[0]
            sizes.append(len(fxpack.gmod_unlzma(raw[q + 4:q + 4 + ln])))
            q += 4 + ln
        self.assertEqual(sizes, [fxpack.CHUNK, fxpack.CHUNK, 5])

    def test_lua_fixture_is_current(self):
        """tests/fixtures/fxpack_ref.lua (made-up data) = what this encoder writes; the Lua decoder test (tests/test_fxpack.lua)
        reads it. Regenerate after a deliberate format change: <kit python> -I builder/tests/test_gmod_fxdata.py --regen"""
        self.assertEqual(open(FXPACK_REF, encoding="ascii").read(), fxpack_ref_text(),
                         "tests/fixtures/fxpack_ref.lua is stale: regenerate (see this test's docstring)")


FXPACK_REF = os.path.normpath(os.path.join(BUILDER, "..", "tests", "fixtures", "fxpack_ref.lua"))


def fxpack_ref_text():
    """a stored (method 0) two-element pack of made-up values + the values a decoder must give, as Lua"""
    tri = lambda d, a: [(10.0 + d, -20.5, 3.25, 0.5, -0.75, 0.125, 0.875, 200, 100, 50, a)] * 3  # noqa: E731
    fa = [[("fx7", 0, 1, tri(0, 255) + tri(1, 0)), (None, 1, 9, tri(2, 128))], [("fx7", 0, 1, tri(-0.5, 255) + tri(1, 0)), (None, 1, 9, tri(2.5, 128))]]
    fb = [[("fx8_d", 1, 0, [(-3.0, 4.0, 5.0, 0.0, 0.0, 1.0, 0.0, 1, 2, 3, 4)] * 3)]]
    pa, _ = fxpack.encode_element(fa, True, 16389, True, 0, None)
    pb, _ = fxpack.encode_element(fb, False, 67, False, 600, None)
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "x.dat")
        fxpack.write_pack(path, [("valor.1", pa), ("sora.2", pb)], method=fxpack.METHOD_STORED)
        raw = open(path, "rb").read()
    exp = {n: fxpack.decode_element(p) for n, p in (("valor.1", pa), ("sora.2", pb))}

    def lnum(x):
        return combatdata._num(x)

    lines = ["-- GENERATED by builder/tests/test_gmod_fxdata.py (fxpack_ref_text): made-up data, not KH2. A KFX1 pack (method 0)",
             "-- and the decoded values core/fxpack.lua must give. Regenerate: <kit python> -I builder/tests/test_gmod_fxdata.py --regen",
             "return {", "dat = \"" + "".join("\\%d" % c for c in raw) + "\",", "expect = {"]
    for n, e in exp.items():
        fr = []
        for f in e["frames"]:
            bs = []
            for t, bl, fl, vs in f:
                bs.append("{tex=%s,blend=%d,flags=%d,verts={%s}}" % ('"%s"' % t if t else "nil", bl, fl,
                                                                      ",".join(lnum(c) for v in vs for c in v)))
            fr.append("{batches={%s}}" % ",".join(bs))
        lines.append('["%s"] = {bound=%s,loop=%s,bone=%d,recorded=%s,frames={%s}},' % (
            n, "true" if e["bound"] else "false", "true" if e["loop"] else "false", e["bone"], e.get("recorded", "nil"), ",".join(fr)))
    lines += ["},", "}", ""]
    return "\n".join(lines)


class Contact(unittest.TestCase):
    """builder/gmod/fxcontact.py (dev look at a recording): one row per element of the prefix, frames drawn"""
    def test_contact_sheet(self):
        from gmod import fxcontact
        from PIL import Image
        with tempfile.TemporaryDirectory() as d:
            bake = make_bake(os.path.join(d, "bake"), form_effects())
            png = os.path.join(d, "c.png")
            n = fxcontact.contact(bake, png, ["valor."], nframes=3, tile=32, log=lambda m: None)
            self.assertEqual(n, 4)
            with Image.open(png) as im:
                self.assertEqual(im.size, (150 + 3 * 32, 4 * 32))
                self.assertGreater(max(im.getextrema()[0][1], im.getextrema()[1][1]), 24)   # something drawn on the grey


def pax_fixture(segs_word=130, samples=8, id10=True):
    """a W_EX010.a.us-shaped PAX: element 4 = id 10, DPX word 0 = 2M+2, and the dpd 4 command table laid out as in the real file
    (entries then data, entry offsets relative to the table start - 0x30)"""
    n_el = 5
    dpx_off = 0x10 + 0x50 * n_el
    pax = bytearray(b"PAX_" + struct.pack("<III", 0x1A0, n_el, dpx_off))
    for i in range(n_el):
        pax += struct.pack("<HH", i, 10 if (i == 4 and id10) else i) + bytes(0x4C)
    dpx = bytearray(0x400)
    struct.pack_into("<I", dpx, 0, segs_word)
    T = 0x100   # table start inside the DPX
    cmds = [(0x1F, 0xC, [0, 0, 0], [[0x1000, 0x00110022, 0x00330044]]),
            (0x27, 0xC, [0, 0, 0], [[0x1000, 0x00550066, 0x00770088]]),
            (0x2B, 0xC, [0, 0x0A0B0C0D, 0x01020304], [[0x1000, 0, 0, 0x5000, 0x00AA00BB, 0x00CC00DD]]),
            (0xC8, 0x14, [0, 4, 2, 0x00080000, 0], [])]
    data, ents = bytearray(), []
    first = 8 + 16 * len(cmds)
    for cid, sz, params, lists in cmds:
        a = len(data) + first
        data += struct.pack(f"<{len(params)}I", *params)
        for lst in lists:
            data += struct.pack(f"<{len(lst)}I", *lst) + struct.pack("<I", 0xFFFFF000)
        if not lists:
            data += struct.pack("<I", 0xFFFFF000)
        ents.append((cid, sz, a, len(data) + first))
        data += bytes(8)   # the real file leaves 8 bytes between two commands
    # the real offsets are table-relative + 0x30
    tab = struct.pack("<IHH", 0xF0, 0, len(cmds))
    for cid, sz, a, b in ents:
        tab += struct.pack("<IHHII", cid, sz, 2, a + 0x30, b + 0x30)
    tab += bytes(data)
    dpx[T:T + len(tab)] = tab
    # make the 0xC8 params byte +0xE = samples
    return bytes(pax[:dpx_off]) + bytes(dpx), samples


class Kiseki(unittest.TestCase):
    def kis(self, with_pax=True, segs_word=130):
        with tempfile.TemporaryDirectory() as d:
            kh2 = os.path.join(d, "kh2")
            if with_pax:
                p = os.path.join(kh2, "kh2_first", "original", "obj")
                os.makedirs(p)
                raw, _ = pax_fixture(segs_word)
                # the fixture's 0xC8 params: bytes [0xE] = 8 -> (0x00080000 is the 4th word: bytes 12..15 = 00 00 08 00)
                open(os.path.join(p, "W_EX010.a.us"), "wb").write(raw)
            r, gen, msgs = run_build(make_bake(os.path.join(d, "bake")), os.path.join(d, "addon"), kh2=kh2)
            return lua_dump(os.path.join(gen, "fx.lua"))["elements"]["kiseki"], msgs

    def test_kiseki_from_recording_and_pax(self):
        k, _ = self.kis()
        self.assertEqual(k["tex"], "fx1")
        self.assertEqual(k["blend"], 0)
        self.assertEqual(k["color"], [242.0, 222.0, 179.0])    # 15616 / 14336 / 11520 x 1.992188
        self.assertEqual(k["samples"], 8.0)                    # DATA W_EX010.a.us command byte +0xE
        self.assertEqual(k["segs"], 64.0)                      # 2M + 2 = 130 verts; the recorded ribbon has 6 x 64 vertices
        keys = k["keys"]
        self.assertEqual(sorted(keys), ["colAccele", "colMove", "color"])
        self.assertEqual(keys["colAccele"]["lists"], [[[4096.0, float(0x00110022), float(0x00330044)]]])
        self.assertEqual(keys["color"]["params"], [0.0, float(0x0A0B0C0D), float(0x01020304)])
        self.assertEqual(len(keys["color"]["lists"][0]), 2)    # two keys: time 0x1000 and 0x5000

    def test_kiseki_without_pax_keeps_recording_values(self):
        k, msgs = self.kis(with_pax=False)
        self.assertEqual(k["segs"], 64.0)
        self.assertNotIn("samples", k)
        self.assertNotIn("keys", k)
        self.assertTrue(any("W_EX010.a.us" in m for m in msgs))

    def test_kiseki_pax_segs_disagree_warns(self):
        k, msgs = self.kis(segs_word=66)
        self.assertTrue(any("WARNING" in m and "segs" in m for m in msgs))


class Textures(unittest.TestCase):
    def test_tga_and_clamp(self):
        with tempfile.TemporaryDirectory() as d:
            made = []

            def vtex(txts, outdir):
                made.append((sorted(os.path.basename(t) for t in txts), outdir))
                for t in txts:
                    open(os.path.join(outdir, os.path.splitext(os.path.basename(t))[0] + ".vtf"), "wb").write(b"vtf")
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake")), os.path.join(d, "addon"), vtex=vtex)
            src = os.path.join(d, "addon", "work", "materialsrc", "kh2sora", "fx")
            self.assertEqual(sorted(os.listdir(src)), ["fx0.tga", "fx0.txt", "fx1.tga", "fx1.txt"])
            self.assertEqual(open(os.path.join(src, "fx0.tga"), "rb").read()[18:22], bytes((10, 20, 30, 255)))   # BGRA texels as they are
            self.assertIn('"clamps" "1"', open(os.path.join(src, "fx0.txt")).read())   # the sparks' batch clamps u and v
            self.assertNotIn("clamp", open(os.path.join(src, "fx1.txt")).read())
            self.assertEqual(made[0][1], os.path.join(d, "addon", "materials", "kh2sora", "fx"))
            self.assertTrue(os.path.isfile(os.path.join(made[0][1], "fx0.vtf")))

    def test_no_compile_writes_sources_only(self):
        with tempfile.TemporaryDirectory() as d:
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake")), os.path.join(d, "addon"))
            self.assertTrue(os.path.isfile(os.path.join(d, "addon", "work", "materialsrc", "kh2sora", "fx", "fx0.tga")))
            self.assertTrue(os.path.isfile(os.path.join(gen, "fx.lua")))


class NoFx(unittest.TestCase):
    def test_missing_bin(self):
        with tempfile.TemporaryDirectory() as d:
            bake = os.path.join(d, "bake")
            os.makedirs(bake)
            out = os.path.join(d, "addon")
            gen = os.path.join(out, "lua", "kh2sora", "gen")
            os.makedirs(gen)
            open(os.path.join(gen, "fx.lua"), "w").write("stale")   # an earlier convert's file must go
            os.makedirs(os.path.join(out, "materials", "kh2sora", "fx"))
            open(os.path.join(out, "materials", "kh2sora", "fx", "fx0.vtf"), "w").write("stale")
            msgs = []
            r = fxdata.build(bake, out, os.path.join(d, "work"), log=msgs.append)
            self.assertEqual(r, "no fx")
            self.assertFalse(os.path.exists(os.path.join(gen, "fx.lua")))
            self.assertFalse(os.path.exists(os.path.join(out, "materials", "kh2sora", "fx")))
            self.assertEqual(len([m for m in msgs if "fx" in m]), 1)

    def test_broken_bin_is_no_fx(self):
        with tempfile.TemporaryDirectory() as d:
            bake = os.path.join(d, "bake")
            os.makedirs(os.path.join(bake, "fx"))
            open(os.path.join(bake, "fx", "kh2_fx.bin"), "wb").write(b"junk")
            out = os.path.join(d, "addon")
            os.makedirs(os.path.join(out, "lua", "kh2sora", "gen"))
            r = fxdata.build(bake, out, os.path.join(d, "work"), log=lambda m: None)
            self.assertEqual(r, "no fx")


class TrailWindows(unittest.TestCase):
    def sounds(self, d, slots):
        p = os.path.join(d, "sounds")
        os.makedirs(p)
        with open(os.path.join(p, "kh2_sounds.kh.json"), "w") as f:
            json.dump({"actors": {"0": {"slots": slots}}}, f)
        return os.path.join(p, "kh2_sounds.kh.json")

    def test_trail_windows(self):
        with tempfile.TemporaryDirectory() as d:
            p = self.sounds(d, {"604": {"trails": [[13, 23]]}, "612": {"trails": [[20, 32], [38, 47]]}, "608": {"trails": []}, "692": {"trails": [[8, 37]]}})
            t = combatdata.trails(p, {"a300": 604, "a301": 608, "a302": 612, "idle": 2})
        self.assertEqual(t, {"a300": [[13, 23]], "a302": [[20, 32], [38, 47]]})

    def test_trail_next_to_win_in_blade(self):
        with tempfile.TemporaryDirectory() as d:
            bake = os.path.join(d, "bake")
            os.makedirs(os.path.join(bake, "out"))
            hdr = struct.pack("<4I", combatdata.SKRH_MAGIC, 1, 1, 0)
            ent = struct.pack("<4H2I", 604, 1, 0, 0, 32, 44)
            win = struct.pack("<6H", 15, 23, 126, 1, 100, 0)
            open(os.path.join(bake, "out", "sora_hits.bin"), "wb").write(hdr + ent + win)
            self.sounds(bake, {"604": {"trails": [[13, 23]]}})
            b = combatdata.build_blade(bake, {"a300": 604})
            out = os.path.join(d, "blade.lua")
            combatdata.write_lua(b, out)
            txt = open(out, encoding="ascii").read()
        self.assertEqual(b["a300"]["trail"], [[13, 23]])
        self.assertIn('["trail"]={{13,23}}', txt)
        self.assertIn('["win"]={{15,23,126,1,100}}', txt)

    def test_no_sounds_file_no_trail(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(combatdata.trails(os.path.join(d, "none.json"), {"a300": 604}), {})


if __name__ == "__main__":
    if "--regen" in sys.argv:
        with open(FXPACK_REF, "w", encoding="ascii", newline="\n") as f:
            f.write(fxpack_ref_text())
        print("wrote", FXPACK_REF)
    else:
        unittest.main()
