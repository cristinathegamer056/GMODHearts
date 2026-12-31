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
import unittest.mock
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
import devpaths  # noqa: E402
from gmod import combatdata, fxdata, fxpack, fxpush  # noqa: E402
sys.path.insert(0, HERE)
import test_gmod_ppp as made  # noqa: E402
from test_gmod_fxpush import pushed  # noqa: E402

BATCH = struct.Struct("<HBB4B4B4Bf4f4f3f3f3f9fII")
VERT = struct.Struct("<3f3f2fHH4H")
assert BATCH.size == 132 and VERT.size == 44


def dds32(w, h, bgra):
    words = [124, 0x100F, h, w, w * 4, 0, 1] + [0] * 11 + [32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000] + [0x1000, 0, 0, 0, 0]
    return struct.pack("<4s31I", b"DDS ", *words) + bytes(bgra)


def vert(x, y, z, ox, oy, oz, u, v, rgba=(16384, 8192, 4096, 32767)):
    return (x, y, z, ox, oy, oz, u, v, 0, 0) + tuple(rgba)


def batch(tex, flags, dst, verts, clamp=(0, 0), enable=1, op=1, src=5, zfunc=0):
    """one PHF2 batch: tex index, flags (1 offsets ...), D3D dest blend (2 ONE, 6 INVSRCALPHA, 1 ZERO), op (1 add, 3 reverse subtract),
    source blend (5 SRCALPHA, 1 ZERO)"""
    f = [tex, 0, flags, enable, op, src, dst, 0, 0, zfunc, 0, 0, clamp[0], clamp[1], 0, 0.0] + [0.0] * 4 + [0.0] * 4 + [0.0] * 9 + [0.0] * 9 + [0, len(verts)]
    assert len(f) == 44, len(f)
    return BATCH.pack(*f) + b"".join(VERT.pack(*v) for v in verts)


def str_tex(i, _s, _c):
    return "t%d" % i


def raw(*batches):
    """one frame of batch() blobs as Phf2.frames gives it"""
    out = []
    for d in batches:
        b = BATCH.unpack_from(d, 0)
        out.append((b, [VERT.unpack_from(d, BATCH.size + k * VERT.size) for k in range(b[43])]))
    return [out]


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
        self.assertEqual(v[7:11], [128.0, 64.0, 32.0, 255.0])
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
        for got, want in zip(vs[0], (-1, -2, 3, 0.5, -0.25, 0.0, 0.0, 128, 64, 32, 255)):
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
        _r, gen, _m = run_build(make_bake(os.path.join(d, "bake"), fx, [tex4((c, 0, 0, 255)) for c in range(4)]), os.path.join(d, "addon"))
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

    def test_an_element_of_the_other_table_is_not_missed(self):
        # sora.0 (Aerial Recovery) is in gen/fx.lua: the packs do not need it, and the log must not say it is lost
        recipe, said = {"actors": {"0": {"slots": {"162": {"triggers": [{"type": "effect_caster", "frame": 0, "fx": n} for n in ("sora.0", "sora.9")]}}}}}, []
        self.assertEqual(fxdata.recipe_triggers(recipe, "0", set(), said.append, {"sora.0"}), {})
        self.assertEqual(said, ["fx: recipe actor 0 starts sora.9, not in the recording: left out"])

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


# ---- plan 5 Task 3: a boss's effects (Roxas: B_EX390.a.us + his two Keyblades)
def boss_effects(base=None):
    fx = base or fixture_effects()
    quad = fx["w_ex010.1"][0][0][0]
    unseen = batch(0, 1, 2, [vert(1, 2, 3, 0, 0, 0, 0.0, 0.0, (0, 0, 0, 0))] * 3)
    fx["bex390.0"] = ([[quad]] * 600, {"loops": 1, "bone": 120, "flags": 1})
    fx["bex390.14"] = ([[quad]] * 600, {"loops": 1, "bone": 0})
    fx["bex390.14~60"] = ([[]] * 60 + [[quad]] * 44, {"bone": 0})
    fx["bex390.71"] = ([[quad]] * 170, {"bone": 16384, "flags": 3})
    fx["bex390.72"] = ([[quad]], {"bone": 44, "flags": 1})
    fx["bex390.73"] = ([[unseen]], {"bone": 44, "flags": 1})
    fx["rxkbl.10"] = ([[quad]], {"bone": 2, "flags": 1})
    fx["rxkbl.3"] = ([[quad]], {"bone": 2, "flags": 1})
    fx["rxkbd.3"] = ([[quad]], {"bone": 2, "flags": 1})
    return fx


class Boss(unittest.TestCase):
    CAPS = {"252": {"ft": [[14, 0, [7]], [1, 0, [72]], [1, 0, [73]], [8, 1, [393, 73, 0, 0]]]}, "253": {"ft": [[1, 126, [66]]]},
            "256": {"ft": [[8, 1, [393, 83, 0, 0]]]}}

    def build(self, fx=None, boss=True, totals=None, kh2=None):
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        fx = fx or boss_effects()
        bake = make_bake(os.path.join(d, "bake"), fx)
        write_recipe(bake, json_loops={n: 0 if "~" in n else v[1].get("loops", 0) for n, v in fx.items()})   # (phf2write: a tail has none)
        if boss:
            os.makedirs(os.path.join(bake, "out", "boss", "roxas"))
            with open(os.path.join(bake, "out", "boss", "roxas", "roxas.json"), "w") as f:
                json.dump({"captures": self.CAPS, "fx": {"el": {i: {"loop": True, "total": n} for i, n in dict({"0": 240, "14": 120}, **(totals or {})).items()}}}, f)
        return run_build(bake, os.path.join(d, "addon"))

    def test_index(self):
        r, gen, msgs = self.build()
        self.assertEqual(r, "ok")
        t = read_index(gen)
        self.assertEqual(sorted(t["packs"]), ["bex390"])
        self.assertEqual(t["packs"]["bex390"]["file"], "data_static/kh2sora/fx/bex390.dat")
        b = t["boss"]["roxas"]
        self.assertEqual(b["pack"], "bex390")
        self.assertEqual(b["el"], {"0": "bex390.0", "14": "bex390.14", "71": "bex390.71", "72": "bex390.72"}, "73 draws nothing: left out")
        self.assertEqual(b["kb"], {"light": {"3": "rxkbl.3", "10": "rxkbl.10"}, "dark": {"3": "rxkbd.3"}})
        self.assertEqual(b["tail"], {"14": "bex390.14~60"})
        self.assertEqual(b["cap"], {"252": [[0, 72], [0, 73]], "253": [[126, 66]]}, "frame trigger 1 rows of his captures")
        self.assertEqual({n for n, p in t["pack_of"].items() if p == "bex390"},
                         {"bex390.0", "bex390.14", "bex390.14~60", "bex390.71", "bex390.72", "rxkbl.3", "rxkbl.10", "rxkbd.3"})
        self.assertEqual(len([m for m in msgs if re.match(r"kh2sora: FX pack bex390 elements=8 bytes=\d+$", m)]), 1, msgs)

    def test_elements(self):
        _r, gen, _ = self.build()
        e = pack_elems(gen, "bex390")
        self.assertEqual((e["bex390.0"]["bound"], e["bex390.0"]["bone"], e["bex390.0"]["loop"]), (True, 120, True))
        self.assertFalse(e["bex390.71"]["loop"])
        self.assertEqual(len(e["bex390.71"]["frames"]), 170, "a one-shot is never cut")
        self.assertEqual(len(e["bex390.14~60"]["frames"]), 104)

    def test_keyblade_tails(self):
        """the loop ends of his Keyblades' own effects (they fight for Sora after The End)"""
        fx = boss_effects()
        a = fx["bex390.71"][0][0]
        fx["rxkbl.11"], fx["rxkbl.11~20"] = ([a] * 600, {"loops": 1}), ([[]] * 20 + [a] * 7, {})
        _r, gen, _ = self.build(fx)
        b = read_index(gen)["boss"]["roxas"]
        self.assertEqual((b["kb"]["light"]["11"], b["kbtail"]), ("rxkbl.11", {"light": {"11": "rxkbl.11~20"}}))
        self.assertEqual(len(pack_elems(gen, "bex390")["rxkbl.11~20"]["frames"]), 27)

    def test_a_late_tail(self):
        """the frame loop_end was sent at is in the name, and stays"""
        fx = boss_effects()
        a = fx["bex390.71"][0][0]
        fx["bex390.21"], fx["bex390.21~400"] = ([a] * 600, {"loops": 1}), ([[]] * 400 + [a] * 109, {})
        _r, gen, _ = self.build(fx)
        self.assertEqual(read_index(gen)["boss"]["roxas"]["tail"], {"14": "bex390.14~60", "21": "bex390.21~400"})
        self.assertEqual(len(pack_elems(gen, "bex390")["bex390.21~400"]["frames"]), 509)

    def test_a_long_loop_gets_its_second_round(self):
        """two rounds of 380 do not fit in the recorder's 600 frames. The client goes round in the last 380 it gets, so those may
        hold nothing of the first round: the recorded part of the second one goes round"""
        fx = boss_effects()
        tri = lambda k: [batch(0, 1, 2, [vert(k, 0, 0, 0, 0, 0, 0.0, 0.0)] * 3)]   # noqa: E731
        fx["bex390.14"] = ([tri(k) for k in range(600)], {"loops": 1})
        _r, gen, _ = self.build(fx, totals={"14": 380})
        fr = pack_elems(gen, "bex390")["bex390.14"]["frames"]
        x = lambda k: round(-fr[k][0][3][0][0])   # noqa: E731  (unbound: -x)
        self.assertEqual((len(fr), x(599), x(600), x(759)), (760, 599, 380, 539))

    def test_loop_keeps_its_rounds(self):
        """a boss loop is cut after two of its own rounds (its total), not at the forms' 160 frames: the second is the steady one"""
        _r, gen, _ = self.build()
        e = pack_elems(gen, "bex390")
        self.assertEqual((len(e["bex390.0"]["frames"]), e["bex390.0"]["recorded"]), (480, 600))
        self.assertEqual(len(e["bex390.14"]["frames"]), 240)

    def test_without_the_boss_table(self):
        """a bake without his table: the drawing is there, no capture rows, the loops cut as the forms' are"""
        _r, gen, _ = self.build(boss=False)
        self.assertNotIn("cap", read_index(gen)["boss"]["roxas"])
        self.assertEqual(len(pack_elems(gen, "bex390")["bex390.0"]["frames"]), fxdata.FORM_FRAME_CAP)

    def blends(self, dst, src=5, op=1, rgba=(16384, 8192, 4096, 16384), form=False):
        """[(texture, blend, first vertex's colour)] as packed, of an element with one batch of that D3D blend; form = in a form's pack"""
        n = "valor.13" if form else "bex390.72"
        fx = boss_effects(form_effects())
        fx[n] = ([[batch(0, 1, dst, [vert(1, 2, 3, 0, 0, 0, 0.0, 0.0, rgba)] * 3, op=op, src=src)]], {})
        _r, gen, self.msgs = self.build(fx)
        e = pack_elems(gen, "valor" if form else "bex390")
        return [(t or None, bl, tuple(vs[0][7:11])) for t, bl, _f, vs in (e[n]["frames"][0] if n in e else [])]

    def test_blends_of_a_boss(self):
        """what KH2 draws (EXE, as recorded): GS 0x48 = source alpha + 1; 0x44 = alpha; 0x46 = picture x (1 - alpha), the same sum
        as alpha with a black source; 0x41 / 0x42 = picture - source x alpha: pack blend 2; dest ZERO = source x alpha alone: the
        picture is blacked out first (no texture: alpha 1), then it is added"""
        rgb, a = (128, 64, 32), fxdata.colour(16384)
        self.assertEqual(self.blends(2), [("fx0_00", 0, (*rgb, a))])
        self.assertEqual(self.blends(6), [("fx0_00", 1, (*rgb, a))])
        self.assertEqual(self.blends(6, src=1), [("fx0_00", 1, (0, 0, 0, a))])
        self.assertEqual(self.blends(2, op=3), [("fx0_00", 2, (*rgb, a))])
        self.assertEqual(self.blends(1), [(None, 1, (0, 0, 0, 255)), ("fx0_00", 0, (*rgb, a))])
        self.assertEqual(self.blends(1, rgba=(0, 0, 0, 16384)), [(None, 1, (0, 0, 0, 255))], "a black source: only the black")

    def test_soras_blends(self):
        """D-FX-17: KH2's own blend for Sora's, the forms', Limits' and spells' too: taken away is not added, dest ZERO (Curaga's flower) is a
        solid shape seen from its front only"""
        want = (128, 64, 32, fxdata.colour(16384))
        self.assertEqual(self.blends(2, op=3, form=True), [("fx0_00", 2, want)])
        self.assertEqual(self.blends(1, form=True), [("fx0_00", 3, want)])
        self.assertEqual(self.blends(2, form=True), [("fx0_00", 0, want)])
        self.assertEqual(self.blends(6, form=True), [("fx0_00", 1, want)])
        self.assertEqual(self.one(batch(0, 0, 1, [vert(1, 2, 3, 0, 0, 0, 0.0, 0.0, (9, 9, 9, 9))] * 3), form=True)[2], fxdata.FRONT)
        self.assertEqual(self.blends(4, op=2, form=True), [])
        self.assertEqual([m for m in self.msgs if "blend" in m], ["WARNING fx: valor.13: a blend with no GMod draw (1, 2, 5, 4), 1 batches left out"])

    def one(self, b, form=False):
        n = "valor.13" if form else "bex390.72"
        fx = boss_effects(form_effects())
        fx[n] = ([[b]], {})
        _r, gen, _ = self.build(fx)
        return pack_elems(gen, "valor" if form else "bex390")[n]["frames"][0][0]

    def test_a_draw_without_a_picture_is_plain(self):
        """the recorder names the page bound before it. KH2 gives such a draw the texture point (2048, 2048) of 4096 at every corner (the
        white sky, 36 / 43: DATA model 52)"""
        at = lambda *uv: batch(0, 0, 2, [vert(1, 2, 3, 0, 0, 0, u, v) for u, v in uv])   # noqa: E731
        self.assertIsNone(self.one(at((0.5, 0.5), (0.5, 0.5), (0.5, 0.5)))[0] or None)
        self.assertEqual(self.one(at((0.5, 0.5), (0.5, 0.5), (0.5, 0.625)))[0], "fx0_00")
        self.assertEqual(self.one(at((0.25, 0.5), (0.25, 0.5), (0.25, 0.5)))[0], "fx0_00")
        self.assertEqual(self.one(at((0.5, 0.5), (0.5, 0.5), (0.5, 0.5)), form=True)[0] or None, None, "Sora's too (Thunder's flashes, Curaga)")

    def test_a_draw_over_everything(self):
        """its D3D depth test is ALWAYS (8): flag 16. LESS (2) is the usual one"""
        at = lambda z: batch(0, 1, 2, [vert(1, 2, 3, 4, 0, 0, 0.0, 0.0)] * 3, zfunc=z)   # noqa: E731
        self.assertEqual([self.one(at(z))[2] for z in (0, 2, 8)], [1, 1, 1 | fxdata.OVER])
        self.assertEqual(self.one(at(8), form=True)[2], 1 | fxdata.OVER, "Sora's too (Counterguard, Magnet Burst)")
        gone = batch(0, 1, 2, [vert(1, 2, 3, 4, 0, 0, 0.0, 0.0, (0, 0, 0, 0))] * 3, zfunc=8)
        self.assertEqual(fxdata.pack_frames(raw(gone), False, str_tex)[0][0][2], 1, "nothing to see: nothing to ask for")

    def test_colours_are_kh2s_own(self):
        """D-FX-19: a corner's colour goes up to 2 x full (EXE, its shaders) and is cut only after the picture: Explosion's white balls were grey
        glass. The packs keep KH2's byte, 128 = full, and say so (half); the alpha is GMod's, cut at full"""
        for c in (0, 1, 64, 127, 128, 129, 200, 255):
            self.assertEqual(fxdata.half(c * 32767.5 / 255), c)
        self.assertEqual([fxdata.half(c * 32767.5 / 255) for c in (255.5, 256, 260, -1)], [255, 255, 255, 0], "KH2's 2 x full (cure_2.3 has 256) is a byte's end: one more lost every effect")
        q = vert(0, 0, 0, 0, 0, 0, 0, 0, (32767, 16448, 1, 32767))
        self.assertEqual(fxdata.rgba(q), (255, 128, 0, 255))
        lit = batch(3, 1, 2, [vert(k, 2, 3, 4, 0, 0, 0.25, 0.5, (32767, 24672, 8224, 16448)) for k in range(3)])
        for pack in (fxdata.pack_frames, fxdata.boss_frames):
            got = pack(raw(lit), False, str_tex, "x", print)[0]
            self.assertEqual([(t, bl, fl, tuple(vs[0][7:11])) for t, bl, fl, vs in got], [("t3", 0, 1, (255, 192, 64, 255))], "one draw")
        _r, gen, _ = self.build(boss_effects(form_effects()))
        for pack, n in (("valor", "valor.13"), ("bex390", "bex390.72")):
            self.assertTrue(pack_elems(gen, pack)[n]["half"])
        t = lua_dump(os.path.join(gen, "fx.lua"))["elements"]
        self.assertTrue(all(t[n]["half"] for n in t))

    def test_an_unknown_blend_is_said(self):
        self.assertEqual(self.blends(4, op=2), [])
        self.assertEqual([m for m in self.msgs if "blend" in m], ["WARNING fx: bex390.72: a blend with no GMod draw (1, 2, 5, 4), 1 batches left out"])

    def test_the_rest_stays(self):
        """Sora's packs and index are the same with and without the boss in the recording"""
        _r, gen1, _ = self.build(form_effects())
        _r, gen2, _ = self.build(boss_effects(form_effects()))
        a, b = read_index(gen1), read_index(gen2)
        self.assertNotIn("boss", a)
        for k in a:
            if k not in ("packs", "pack_of"):
                self.assertEqual(a[k], b[k], k)
        for pk in a["packs"]:
            self.assertEqual(a["packs"][pk], b["packs"][pk])
            self.assertEqual(pack_elems(gen1, pk), pack_elems(gen2, pk))


def second_boss(**kw):
    import test_boss_roster as r
    return unittest.mock.patch.dict(fxdata.BOSSES, made=r.ONE._replace(**kw))


class MoreBosses(unittest.TestCase):
    """Data Axel plan Task 14: any boss of the roster gets his pack and his index, by his row alone; those before him keep theirs"""
    def build(self, *pres):
        fx = boss_effects()
        look = fx["bex390.71"][0][0]
        unseen = fx["bex390.73"][0][0]
        for pre in pres:
            fx[pre + ".7"] = ([look] * 90, {"bone": 3, "flags": 1})
            fx[pre + ".12"] = ([unseen] * 90, {"loops": 1, "bone": 0})
            fx[pre + ".21"] = ([look] * 600, {"loops": 1, "bone": 0})
            fx[pre + ".21~60"] = ([[]] * 60 + [look] * 9, {"bone": 0})
        with tempfile.TemporaryDirectory() as d:
            bake = make_bake(os.path.join(d, "bake"), fx)
            write_recipe(bake, json_loops={n: 0 if "~" in n else v[1].get("loops", 0) for n, v in fx.items()})
            for n in ("roxas", "axel", "made"):
                os.makedirs(os.path.join(bake, "out", "boss", n))
                with open(os.path.join(bake, "out", "boss", n, n + ".json"), "w") as f:
                    json.dump({"captures": {"254": {"ft": [[1, 40, [7]]]}}, "fx": {"el": {"21": {"loop": True, "total": 120}}}}, f)
            r, gen, msgs = run_build(bake, os.path.join(d, "addon"))
            self.assertEqual(r, "ok")
            t = read_index(gen)
            packs = {}
            for pk, p in t["packs"].items():
                with open(os.path.join(d, "addon", *p["file"].split("/")), "rb") as f:
                    packs[pk] = f.read()
            self.els = {pk: pack_elems(gen, pk) for pk in packs}
        return t, packs, msgs

    def test_new_bosses_pictures_have_no_smaller_copies(self):
        """D-BOSS-664: files of their own, the picture alone; the others' keep their names and copies"""
        from test_boss_roster import second
        with second(), unittest.mock.patch.object(fxdata, "WHOLE", ("made",)):
            self.build("bex110", "bmade")
        names = {pk: {b[0] for e in els.values() for fr in e["frames"] for b in fr if b[0]} for pk, els in self.els.items()}
        self.assertTrue(names["bmade"] and all(n.endswith("w") for n in names["bmade"]), names)
        self.assertFalse([n for pk in ("bex110", "bex390") for n in names[pk] if n.endswith("w")])

    def test_a_third_boss_needs_no_code(self):
        from test_boss_roster import second
        with second():
            t, packs, msgs = self.build("bex110", "bmade")
        self.assertEqual((sorted(t["boss"]), sorted(packs)), (["axel", "made", "roxas"], ["bex110", "bex390", "bmade"]))
        for n, pre in (("axel", "bex110"), ("made", "bmade")):
            self.assertEqual(t["boss"][n], {"pack": pre, "el": {"7": pre + ".7", "21": pre + ".21"}, "tail": {"21": pre + ".21~60"}, "kb": [], "cap": {"254": [[40, 7]]}})
            self.assertEqual(len([m for m in msgs if pre + ".12" in m]), 1, "it draws nothing: one line")
        self.assertEqual([m for m in msgs if "WARNING" in m and "no ribbons" not in m], [], "(there is no KH2 extract here)")

    def test_a_loop_that_ends_as_it_starts(self):
        """a row's `ended` (D-BOSS-507): its loops once more with loop_end at the start, in the pack and in the index with their length; a build that
        cannot play them has a WARNING and the recording's loop ends"""
        from unittest import mock
        import test_boss_roster as r
        from gmod import ppprec
        shape = frame_blob([batch(0, 1, 2, [vert(k, 9, 9 * k, 0, 0, 0, 0.0, 0.0) for k in range(3)])])
        asked = []
        def one(pax, numbers, ident, tail=None, **kw):   # noqa: E306
            asked.append((numbers, ident, tail, kw))
            return struct.pack("<13I", *[k * len(shape) for k in range(13)]) + shape * 12, 12, 0, False
        with mock.patch.dict(fxdata.BOSSES, made=r.ONE._replace(ended=(21,))), mock.patch.object(ppprec, "own", lambda src, n, pax, i, tail=None, make=None: make("numbers")), \
                mock.patch.object(ppprec, "one", one), mock.patch.object(fxdata, "in_extract", lambda kh2, rel: b"x" if rel == "obj/B_MADE.a.us" else None), \
                mock.patch("gmod.ppp.Pax", lambda raw: "pax"), \
                mock.patch.multiple(fxdata, boss_ribbons=lambda *a: {}, boss_screen=lambda *a: [], boss_layers=lambda *a: {}, boss_hits=lambda *a: {}):
            t, _packs, msgs = self.build("bmade")
        self.assertEqual(asked, [("numbers", 21, 0, {"widths": True})])
        self.assertEqual([m for m in msgs if "WARNING" in m], [])
        self.assertEqual((t["boss"]["made"]["born"], t["boss"]["made"]["tail"], t["pack_of"]["bmade.21~0"]), ({"21": ["bmade.21~0", 12]}, {"21": "bmade.21~60"}, "bmade"))
        with second_boss(ended=(21,)):
            t, _packs, msgs = self.build("bmade")
        self.assertNotIn("born", t["boss"]["made"])
        self.assertEqual(len([m for m in msgs if re.match("WARNING fx: made: .*bmade.21 end as", m)]), 1, msgs)

    def test_where_a_loop_goes_round(self):
        """D-BOSS-520: a loop whose light beats in 50 frames and whose total says 40 goes round in 50, for the packs of TURNS; one that fits keeps its total"""
        beat = lambda n: frame_blob([batch(0, 1, 2, [vert(k, 9, 9 * k, 0, 0, 0, 0.0, 0.0) for k in range(3 if n % 50 < 25 else 6)])])   # noqa: E731
        frames = lambda per: [[(batch(0, 1, 2, []), [vert(k, n % per, 9 * k, 0, 0, 0, 0.0, 0.0) for k in range(3)])] for n in range(160)]   # noqa: E731
        self.assertEqual(fxdata.turn_of(frames(50), 40), 50)
        self.assertIsNone(fxdata.turn_of(frames(40), 40), "its total fits")
        self.assertIsNone(fxdata.turn_of(frames(50)[:70], 40), "less than two rounds")
        self.assertIsNone(fxdata.turn_of([[] for _n in range(160)], 40), "nothing in it")
        self.assertIsNone(fxdata.turn_of(frames(1000), 40), "it never comes back: no better place")
        self.assertIsNone(fxdata.turn_of(frames(50), 0))
        d = {"pack": "b", "el": {1: "b.1", 2: "b.2"}, "tail": {}, "kb": {}, "kbtail": {}, "kin": {"c": {"el": {9: "k.9"}, "tail": {}}}}
        got = fxdata.boss_index(d, {}, {"b.1": 1, "b.2": 1, "k.9": 1}, {}, {"b.2": 50, "k.9": 70})
        self.assertEqual((got["turn"], got["kin"]["c"]["turn"]), ({2: 50}, {9: 70}))
        self.assertNotIn("turn", fxdata.boss_index(d, {}, {"b.1": 1}, {}))
        self.assertEqual({k for k, ids in fxdata.TURNS.items() if ids is None}, {"bex130", "bex140", "bex160", "bex220", "bex400"})
        self.assertEqual({k: sorted(ids) for k, ids in fxdata.TURNS.items() if ids}, {
            "bex390": [2, 3, 16, 17, 39, *range(45, 53), 62, 63], "bex110": [41, 42], "nhb630": [23, 24, 26, 27, 30, 31, 32], "mex420": [8, 10], "mex050": [7, 10], "mex760": [17],
            "mex930": [13, 14]}, "D-BOSS-522: of the published ones those that come nearer to KH2 so, each measured")
        self.assertEqual([fxdata.turns_in(n) for n in ("bex130.4", "bex390.62", "bex390.37", "bex110.11", "sora.2")], [True, True, False, False, False])
        # every second picture other pieces than ever before: half of it does not fit in any round
        other = [[(batch(1 + n % 50 if n % 2 else 1000 + n, 1, 2, []), [vert(k, 5 * (n // 50), 9 * k, 0, 0, 0, 0.0, 0.0) for k in range(3)])] for n in range(160)]
        self.assertIsNone(fxdata.turn_of(other, 40))
        seen = []
        with unittest.mock.patch.object(fxdata, "TURNS", {"bmade": None}), unittest.mock.patch.object(fxdata, "turn_of", lambda f, t: seen.append((len(f), t)) or 77), second_boss():
            t, _packs, _msgs = self.build("bmade")
        self.assertEqual((seen, t["boss"]["made"]["turn"]), ([(240, 120)], {"21": 77}))
        with second_boss():
            self.assertNotIn("turn", self.build("bmade")[0]["boss"]["made"])

    def test_elements_our_player_makes(self):
        """a row's `played`: those elements' frames come from ppprec.own; when it cannot make them, one WARNING and the recording's stay"""
        from unittest import mock
        import test_boss_roster as r
        from gmod import ppprec
        other = frame_blob([batch(0, 1, 2, [vert(k, 9, 9 * k, 0, 0, 0, 0.0, 0.0) for k in range(3)])])
        asked = []
        def own(src, name, pax, ident, tail=None):   # noqa: E306
            asked.append((name, pax, ident, tail))
            n = src.effects[name][1]
            return struct.pack("<%dI" % (n + 1), *[k * len(other) for k in range(n + 1)]) + other * n
        with mock.patch.dict(fxdata.BOSSES, made=r.ONE._replace(played=(21,))), mock.patch.object(ppprec, "own", own), \
                mock.patch.object(fxdata, "in_extract", lambda kh2, rel: b"x" if rel == "obj/B_MADE.a.us" else None), mock.patch("gmod.ppp.Pax", lambda raw: "pax"), \
                mock.patch.multiple(fxdata, boss_ribbons=lambda *a: {}, boss_screen=lambda *a: [], boss_layers=lambda *a: {}, boss_hits=lambda *a: {}):
            _t, packs, msgs = self.build("bmade")
        self.assertEqual(asked, [("bmade.21", "pax", 21, None), ("bmade.21~60", "pax", 21, 60)])
        self.assertEqual([m for m in msgs if "WARNING" in m], [])
        with second_boss(played=(21,)):
            _t, lost, msgs = self.build("bmade")
        self.assertEqual(len([m for m in msgs if re.match("WARNING fx: made: .*recording", m)]), 1, msgs)
        self.assertNotEqual(packs["bmade"], lost["bmade"])
        with second_boss():
            self.assertEqual(self.build("bmade")[1]["bmade"], lost["bmade"], "the recording's own")
        self.assertEqual(packs["bex390"], lost["bex390"])
        # whatever goes wrong, the file's reading too, costs his trails only: a line, the build goes on
        real = fxdata.in_extract
        def unreadable(kh2, rel):   # noqa: E306
            if rel == "obj/B_MADE.a.us" and not asked:
                asked.append(rel)
                raise PermissionError("held by another program")
            return real(kh2, rel)
        def broken(*a):   # noqa: E306
            raise TypeError("not a kind our player knows")
        for what in ("file", "player", "pax"):
            asked[:] = [] if what == "file" else [0]
            with mock.patch.dict(fxdata.BOSSES, made=r.ONE._replace(played=(21,))), mock.patch.object(ppprec, "own", broken if what == "player" else own), \
                    mock.patch.object(fxdata, "in_extract", unreadable if what == "file" else lambda kh2, rel: b"x" if rel == "obj/B_MADE.a.us" else None), \
                    mock.patch("gmod.ppp.Pax", broken if what == "pax" else lambda raw: "pax"), \
                    mock.patch.multiple(fxdata, boss_ribbons=lambda *a: {}, boss_screen=lambda *a: [], boss_layers=lambda *a: {}, boss_hits=lambda *a: {}):
                _t, one, msgs = self.build("bmade")
            self.assertEqual(one, lost, what)
            self.assertEqual(len([m for m in msgs if re.match("WARNING fx: made: ", m)]), 2 if what == "player" else 1, (what, msgs))

    def test_roxas_stays(self):
        one, two = self.build(), self.build("bex110")
        self.assertEqual((one[0]["boss"]["roxas"], one[1]["bex390"]), (two[0]["boss"]["roxas"], two[1]["bex390"]))


def ribbon_files(kh2, moved=1, command=200, hit=(0, 0), stem="B_EX390"):
    """a made-up B_EX390.a.us (element 19: PAX flag 0x10000, points on bones 1 / 2) and .mdlx (3 joints, +0x1C = 10 / 20 / 30)"""
    d = os.path.join(kh2, "kh2_fifth", "original", "obj")
    os.makedirs(d, exist_ok=True)
    keys = bytearray(0x14)
    keys[0xE] = 6
    keys[6] = 3
    aus = bytearray(made.pax(made.dpd([made.effect(4 * made.STEP, [made.program([(command, [bytes(keys)], (0x40, 0))])])]),
                             elements=((7, 19),), flags=0x10AA1, place=(1, -2, 3), turn=(4, 5, 0.5)))
    struct.pack_into("<HHffI", aus, 0x20 + 0x10 + 0x40, 1, 2, -0.5, -4.0, moved)
    struct.pack_into("<2I", aus, 0x20 + 0x10 + 8, *hit)
    joints = bytearray(3 * 0x40)
    for i in range(3):
        struct.pack_into("<f", joints, i * 0x40 + 0x1C, 10.0 * (i + 1))
    m = bytearray(0x90 + 0x20) + joints
    struct.pack_into("<H", m, 0x90 + 0x10, 3)
    struct.pack_into("<I", m, 0x90 + 0x14, 0x20)
    mdlx = b"BAR\x01" + struct.pack("<3I", 1, 0, 0) + struct.pack("<HH4sII", 4, 0, b"made", 0x20, len(m)) + bytes(m)
    for n, b in ((stem + ".a.us", bytes(aus)), (stem + ".mdlx", mdlx)):
        with open(os.path.join(d, n), "wb") as f:
            f.write(b)


class Ribbon(unittest.TestCase):
    """plan 5 Task 5's request: a Keyblade ribbon is drawn from live bones; the recording only has its look (one point, alpha 0)"""
    def build(self, files=True, **kw):
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        band = lambda c: batch(1, 1, 6, [vert(0, 0, 0, 0, 0, 0, 0.0, 1.0, (*c, 0))] * 6 * 8)   # noqa: E731
        white, blue, dark = (16384, 16384, 16384), (0, 0, 16384), (0, 0, 4096)
        fx = boss_effects()
        fx["bex390.19"] = ([[]] + [[band(white)]] * 599, {"loops": 1, "bone": 96, "flags": 0xAA1})
        fx["bex390.19~60"] = ([[]] * 60 + [[band(white)], [band(blue)], [band(blue)], [band(dark)], [band(dark)], []], {"bone": 96, "flags": 0xAA1})
        bake, kh2 = make_bake(os.path.join(d, "bake"), fx), os.path.join(d, "kh2")
        write_recipe(bake, json_loops={"bex390.19": 1})
        os.makedirs(kh2)
        if files:
            ribbon_files(kh2, **kw)
        _r, gen, self.msgs = run_build(bake, os.path.join(d, "addon"), kh2=kh2)
        self.out = os.path.join(d, "addon")
        return read_index(gen)["boss"]["roxas"]

    def test_row(self):
        b = self.build()
        self.assertNotIn("19", b["el"], "the recorded one draws nothing")
        self.assertEqual(b["ribbon"], {"19": {
            "tex": "fx1", "blend": 1, "color": [128, 128, 128], "half": True, "tail": [[0, 0, 128], [0, 0, 32]], "samples": 6, "segs": 8,
            "a": {"bone": 1, "x": -0.5 * 20 + 1, "y": -2, "z": 3}, "b": {"bone": 2, "x": -4.0 * 30 + 4, "y": 5, "z": 0.5}}})
        self.assertTrue(os.path.isfile(os.path.join(self.out, "work", "materialsrc", "kh2sora", "fx", "fx1.tga")), "its picture is made")

    def test_the_ribbon_of_a_keyblade_of_its_own(self):
        """D-BOSS-55: when they fight for Sora each draws its own ribbon (element 10 of its own file); and what a hit of theirs shows"""
        fx = boss_effects()
        fx["rxkbl.19"] = ([[]] + [[batch(1, 1, 6, [vert(0, 0, 0, 0, 0, 0, 0.0, 1.0, (16384, 0, 0, 0))] * 48)]] * 599, {"loops": 1, "bone": 2, "flags": 0xAA1})
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        bake, kh2 = make_bake(os.path.join(d, "bake"), fx), os.path.join(d, "kh2")
        write_recipe(bake, json_loops={"rxkbl.19": 1})
        os.makedirs(kh2)
        ribbon_files(kh2)
        ribbon_files(kh2, stem="W_EX010_ROXAS_LIGHT", hit=(1, 1))
        _r, gen, _ = run_build(bake, os.path.join(d, "addon"), kh2=kh2)
        b = read_index(gen)["boss"]["roxas"]
        self.assertEqual((sorted(b["kbribbon"]), b["kbribbon"]["light"]["19"]["samples"], b["kbribbon"]["light"]["19"]["color"]), (["light"], 6, [128, 0, 0]))
        self.assertEqual(b["kbhit"], {"light": {"1": 19}})

    def test_screen_effects_are_named(self):
        """an element that draws nothing because it only bends the picture behind it (PPP command 160, D-FX-12) is not a lost one"""
        self.assertEqual(self.build(command=160)["screen"], [19])
        self.assertNotIn("screen", self.build())

    def test_the_layer_an_effect_asks_for(self):
        """PPP command 202, key byte 6 (EXE): the white sky 36 / 43 has 3, the clouds 37 have 1"""
        self.assertEqual(self.build(command=202)["layer"], {"19": 3})
        self.assertNotIn("layer", self.build())

    def test_what_a_hit_shows(self):
        """EXE: the first element whose PAX key has bit (EffectOnHit - 1) of the high word and 1 of the low one (4: he takes no hurt)"""
        self.assertEqual(self.build(hit=(1, 8))["hit"], {"4": 19})
        self.assertEqual(self.build(hit=(6, 2))["hit_off"], {"2": 19})
        self.assertNotIn("hit", self.build(hit=(0x100, 2)))
        b = self.build(hit=(0x102, 2))
        self.assertFalse({"hit_floor", "hit_wall"} & set(b), "a boss that is out: as he was (D-BOSS-567)")
        with unittest.mock.patch.object(fxdata, "BG_SPARKS", ("roxas",)):
            b = self.build(hit=(0x102, 2))
            self.assertEqual((b["hit_floor"], b["hit_wall"]), ({"2": 19}, {"2": 19}), "0x100: a shot met a floor, 2: a wall (EXE)")
            self.assertNotIn("hit_wall", self.build(hit=(0x100, 2)))
        b = self.build(hit=(0xC00, 8))
        self.assertEqual((b.get("hit_body"), "hit" in b), ({"4": 19}, False), "0x400: on the struck player's own body (EXE)")
        self.assertNotIn("hit_body", self.build(hit=(0x801, 8)))
        b = self.build(hit=(0x10, 8))
        self.assertEqual((b.get("hit_guard"), "hit" in b), ({"4": 19}, False), "0x10: his guard met another attack (EXE)")
        self.assertNotIn("hit_guard", self.build(hit=(1, 8)))
        self.assertNotIn("hit", self.build())

    def test_an_effect_of_more_than_its_ribbon(self):
        """the Dancer's 4, 5 and 6: other pictures come first, the ribbon only from GFR 36 / 60 on. Its look is the ribbon's, not theirs; a mob's row says when"""
        from unittest import mock
        spark = batch(0, 1, 6, [vert(5, 0, 0, 1, 1, 0, 0.0, 1.0, (16384, 0, 0, 16384))] * 6)
        curl = batch(0, 1, 6, [vert(0, 0, 0, 0, 0, 0, 0.0, 1.0, (0, 16384, 0, 0))] * 12)   # (another trail, not yet grown: as flat as the ribbon, shorter)
        band = batch(1, 1, 6, [vert(0, 0, 0, 0, 0, 0, 0.0, 1.0, (16384, 16384, 16384, 0))] * 48)
        frames = [[]] + [[spark]] * 60 + [[curl, band]] * 11 + [[spark, band]] * 5 + [[spark]] * 4 + [[band]] * 2 + [[]] * 5
        def build(frames, mob):   # noqa: E306
            fx = boss_effects()
            fx["bex390.19"] = (frames, {"bone": 96, "flags": 0xAA1})
            d = tempfile.mkdtemp()
            self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
            bake, kh2 = make_bake(os.path.join(d, "bake"), fx), os.path.join(d, "kh2")
            write_recipe(bake)
            os.makedirs(kh2)
            ribbon_files(kh2)
            with mock.patch.object(fxdata.roster, "is_mob", lambda n: mob):
                _r, gen, self.msgs = run_build(bake, os.path.join(d, "addon"), kh2=kh2)
            return read_index(gen)["boss"]["roxas"]
        b = build(frames, True)
        r = b["ribbon"]["19"]
        self.assertEqual((r["tex"], r["color"], r["segs"], r["on"]), ("fx1", [128, 128, 128], 8, [[61, 76], [81, 82]]))
        self.assertIn("19", b["el"], "the rest of it is drawn as every other effect")
        self.assertNotIn("on", build(frames, False)["ribbon"]["19"], "the bosses stay as they were")
        self.assertNotIn("on", build([[]] + [[band]] * 9 + [[]] * 2, True)["ribbon"]["19"], "as long as the effect: nothing to say")
        self.assertEqual(build([[]] * 21 + [[band]] * 9, True)["ribbon"]["19"]["on"], [[21, 99999]], "to the end of the recording: as long as it lives")

    def test_offsets_only_when_the_row_says_so(self):
        r = self.build(moved=0)["ribbon"]["19"]
        self.assertEqual((r["a"], r["b"]), ({"bone": 1, "x": -10, "y": 0, "z": 0}, {"bone": 2, "x": -120, "y": 0, "z": 0}))

    def test_what_cannot_be_read_is_said(self):
        self.assertNotIn("ribbon", self.build(files=False))
        self.assertEqual([m for m in self.msgs if "ribbon" in m], ["WARNING fx: roxas: no ribbons: no obj/%s.a.us / .mdlx in the KH2 extract" % n
                                                                    for n in ("B_EX390", "W_EX010_ROXAS_LIGHT", "W_EX010_ROXAS_DARK")])
        self.assertNotIn("ribbon", self.build(command=201))
        self.assertEqual([m for m in self.msgs if "ribbon 19" in m], ["WARNING fx: roxas: no ribbon 19: no PPP command 200 in it"])


def pieces_aus(programs, total=200, loop=None):
    """a made-up B_EX390.a.us: element 19 with one PPP program per ribbon; programs = (start step, steps, colour keys)"""
    blade = bytearray(0x14)
    blade[0xE] = 6
    colour = lambda t, *c: struct.pack("<I4H", t * made.STEP, *(x & 0xFFFF for x in c))   # noqa: E731
    progs = [made.program([(43, [colour(*k) for k in keys], (0x40, 0)), (200, [bytes(blade)], (0x40, 0x60))], end=n * made.STEP, start=at * made.STEP, **(loop or {}))
             for at, n, keys in programs]
    band = made.model(0, [(0, 0, 0), (8, 0, 0), (0, 8, 0), (8, 8, 0)])
    aus = bytearray(made.pax(made.dpd([made.effect(total * made.STEP, progs, loops=1 if loop else 0)], models=[band]), elements=((7, 19),), flags=0x10001))
    struct.pack_into("<HHffI", aus, 0x20 + 0x10 + 0x40, 1, 2, -0.5, -4.0, 0)
    return bytes(aus)


class RibbonPieces(unittest.TestCase):
    """one element may draw several ribbons one after the other: each PPP program has a ring of its own (EXE), so each starts from nothing"""
    WHITE = (0, 0x2000, 0x2000, 0x2000, 0x2000)     # 64 in each

    def build(self, programs, drawn, length=400, loop=None):
        """drawn = [(first GFR, last, recorded colour)]"""
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        at = lambda g: next((c for a, b, c in drawn if a <= g <= b), None)   # noqa: E731
        band = lambda c: [batch(1, 1, 6, [vert(0, 0, 0, 0, 0, 0, 0.0, 1.0, (*c, 0))] * 48)] if c else []   # noqa: E731
        fx = boss_effects()
        fx["bex390.19"] = ([band(at(g)) for g in range(length)], {"loops": 0, "bone": 96, "flags": 1})
        fx.pop("bex390.19~60", None)
        bake, kh2 = make_bake(os.path.join(d, "bake"), fx), os.path.join(d, "kh2")
        write_recipe(bake)
        os.makedirs(kh2)
        ribbon_files(kh2)
        with open(os.path.join(kh2, "kh2_fifth", "original", "obj", "B_EX390.a.us"), "wb") as f:
            f.write(pieces_aus(programs, loop=loop))
        _r, gen, self.msgs = run_build(bake, os.path.join(d, "addon"), kh2=kh2)
        return read_index(gen)["boss"]["roxas"].get("ribbon", {}).get("19")

    def test_a_ribbon_that_starts_late(self):
        """nothing is drawn in the first 60 frames: it was taken for one that is never drawn"""
        r = self.build([(50, 3, [self.WHITE])], [(101, 106, (16384,) * 3)])
        self.assertEqual((r["color"], r["samples"], r["segs"]), ([128, 128, 128], 6, 8))
        self.assertEqual((r.get("on"), r["look"]), (None, [[101, 128, 128, 128, 128], [107, 128, 128, 128, 0]]), "one piece, gone with its program")

    def test_two_programs_are_two_pieces_with_their_own_look(self):
        blue = (1, -0x1000, -0x1000, 0, -0x1000)     # its second step: 32 32 64 32
        r = self.build([(60, 2, [self.WHITE]), (10, 4, [self.WHITE, blue])],
                       [(21, 22, (16384,) * 3), (23, 28, (8192, 8192, 16384)), (121, 124, (16384,) * 3)])
        self.assertEqual(r["on"], [[21, 28], [121, 124]], "in the order of time, whatever their order in the file")
        self.assertEqual(r["look"], [[21, 128, 128, 128, 128], [23, 64, 64, 128, 64], [121, 128, 128, 128, 128]])
        self.assertEqual(r["color"], [128, 128, 128])

    def test_a_program_that_shows_nothing_for_a_while_is_one_piece(self):
        """its ring goes on unseen: no new start (DATA: an element of B_EX170 goes to alpha 0 and back three times)"""
        off, on = (2, 0, 0, 0, -0x2000), (4, 0, 0, 0, 0x2000)
        r = self.build([(10, 6, [self.WHITE, off, on])], [(21, 24, (16384,) * 3), (29, 32, (16384,) * 3)])
        self.assertNotIn("on", r)
        self.assertEqual([x[:1] + x[4:] for x in r["look"]], [[21, 128], [25, 0], [29, 128], [33, 0]], "unseen in between")

    def test_one_program_that_changes_its_colour_and_fades(self):
        """a strength of 128 is full, 255: the ribbon's own corner starts at 128 (EXE), 128 / 255 x 128 / 128 x 1.992188 = 1"""
        full, turn = (0, 0x2000, 0x2000, 0x2000, 0x4000), (2, 0, -0x1000, -0x1000, -0x3000)
        r = self.build([(0, 4, [full, turn])], [(1, 4, (16384,) * 3), (5, 8, (16384, 8192, 8192))])
        self.assertEqual(r["look"], [[1, 128, 128, 128, 255], [5, 128, 64, 64, 64], [9, 128, 64, 64, 0]])

    def test_a_strength_under_zero_is_full(self):
        """EXE: pppColor takes its sum as a number without a sign: 128 - 129 is 255, not 0"""
        r = self.build([(0, 4, [self.WHITE, (2, 0, 0, 0, -0x2080)])], [(1, 8, (16384,) * 3)])
        self.assertEqual([x[0:1] + x[4:] for x in r["look"]], [[1, 128], [5, 508], [9, 0]])

    def test_a_loops_end_is_the_programs_own(self):
        """no end of it was recorded: after loop_end its program runs on to its own end, one entry for each step"""
        keys = [self.WHITE, (2, 0, -0x1000, 0, -0x1000), (3, 0, 0, 0, -0x1000)]
        r = self.build([(0, 5, keys)], [(1, 399, (16384,) * 3)], loop={"pre": 0, "loop": made.STEP})
        self.assertEqual((r["look"], r["tail"]), ([[1, 128, 128, 128, 128]], [[128, 128, 128, 128], [128, 64, 128, 64]]))

    def test_colours_unlike_the_recording_are_said(self):
        r = self.build([(0, 4, [self.WHITE])], [(1, 8, (8192,) * 3)])
        self.assertNotIn("look", r)
        self.assertEqual([m for m in self.msgs if "ribbon 19" in m], ["WARNING fx: roxas: ribbon 19 keeps its first colour: its program is not what the recording draws"])

    def test_pieces_unlike_the_recording_are_said(self):
        r = self.build([(60, 2, [self.WHITE]), (10, 4, [self.WHITE])], [(21, 28, (16384,) * 3)])
        self.assertIsNone(r)
        self.assertEqual([m for m in self.msgs if "ribbon 19" in m], ["WARNING fx: roxas: no ribbon 19: its pieces are not where the recording draws them"])


def kb_effects(sets=("n0", "10")):
    """the fixture + the five elements of two more Keyblades: picture 2 is picture 0 again (each file brings its own copy)"""
    fx = fixture_effects()
    tri = [vert(1, 2, 3, 0.5, 0.25, 0, 0.0, 0.0), vert(2, 2, 3, 0.5, 0.25, 0, 1.0, 0.0), vert(2, 3, 3, 0.5, 0.25, 0, 1.0, 1.0)]
    for st in sets:
        for i in (0, 1, 2, 3):
            fx["w_ex010_%s.%d" % (st, i)] = ([[batch(2 if st == "n0" else 3, 1, 2, tri, clamp=(1, 1))]] * (i + 2), {"bone": 0 if i else 2, "flags": 0 if i else 0xA41})
        fx["w_ex010_%s.10" % st] = ([[], [batch(3, 0, 6, [vert(0, 0, 0, 0, 0, 0, 0.0, 1.0, (16384, 8192, 0, 0))] * 6 * 64)]], {"loops": 1, "bone": 2, "flags": 0x801})
    return fx


class Keyblades(unittest.TestCase):
    """kbhit: every Keyblade's own hit, finisher, wall and appearing in a pack of its own, the look of its trail in the index"""
    def build(self, fx=None):
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        tex = [tex4(), tex4((200, 100, 50, 255)), tex4(), tex4((1, 2, 3, 255))]
        self.out = os.path.join(d, "addon")
        r, gen, self.msgs = run_build(make_bake(os.path.join(d, "bake"), fx or kb_effects(), tex), self.out)
        self.assertEqual(r, "ok")
        return gen

    def test_index_and_packs(self):
        gen = self.build()
        t = read_index(gen)
        self.assertEqual(set(t["kb"]), {"n0", "10"})
        self.assertEqual(t["kb"]["n0"]["el"], {str(i): "w_ex010_n0.%d" % i for i in range(4)})
        self.assertEqual({t["pack_of"]["w_ex010_n0.%d" % i] for i in range(4)}, {"kb_n0"})
        self.assertEqual(t["packs"]["kb_10"]["elements"], 4)
        e = pack_elems(gen, "kb_n0")
        self.assertEqual([(len(e[n]["frames"]), e[n]["bound"], e[n]["bone"]) for n in ("w_ex010_n0.1", "w_ex010_n0.0")], [(3, False, 0), (2, True, 2)])
        self.assertTrue(any("keyblades=2" in m for m in self.msgs), self.msgs)

    def test_trail(self):
        t = read_index(self.build())["kb"]["10"]["trail"]
        self.assertEqual(t, {"tex": "fx3_00", "blend": 1, "color": [128, 64, 0], "half": True, "segs": 64})
        self.assertTrue(os.path.isfile(os.path.join(self.out, "work", "materialsrc", "kh2sora", "fx", "fx3_00.tga")))

    def test_a_picture_two_files_have_is_made_once(self):
        gen = self.build()
        self.assertEqual(pack_elems(gen, "kb_n0")["w_ex010_n0.1"]["frames"][0][0][0], "fx0")
        self.assertNotIn("fx2.tga", os.listdir(os.path.join(self.out, "work", "materialsrc", "kh2sora", "fx")))

    def test_the_kingdom_key_stays_as_it_was(self):
        a, b = self.build(kb_effects(())), self.build()
        self.assertEqual(*[open(os.path.join(g, "fx.lua"), "rb").read() for g in (a, b)])
        self.assertFalse(os.path.exists(os.path.join(a, "fxdrive.lua")), "a recording without them: no table, as before")

    def test_a_missing_one(self):
        fx = kb_effects()
        del fx["w_ex010_n0.2"], fx["w_ex010_n0.10"]
        t = read_index(self.build(fx))["kb"]["n0"]
        self.assertEqual((sorted(t["el"]), "trail" in t), (["0", "1", "3"], False))

    def test_corners_without_end_are_left_out(self):
        """Fatal Crest's finisher has a model whose size runs over: no number in its corners, or none a map holds"""
        for bad in (float("nan"), float("inf"), 1e30):
            fx = kb_effects(("n0",))
            fx["w_ex010_n0.2"] = ([[batch(1, 1, 2, [vert(x, 0, 0, 0, 0, 0, 0, 0) for x in (bad, 5, 5, -10, -10, -10)])]], {})
            vs = pack_elems(self.build(fx), "kb_n0")["w_ex010_n0.2"]["frames"][0][0][3]
            self.assertEqual((len(vs), round(vs[0][0], 2)), (3, 10.0), bad)

    def test_whole_pages_of_a_slide_are_taken_off(self):
        """Gull Wing's appearing slides its picture 512 pages away; a repeated picture is the same there, and the pack's steps stay fine"""
        def uv(clamp):
            fx = kb_effects(("n0",))
            tri = [vert(1, 2, 3, 0, 0, 0, 0.25, v - 511) for v in (0.0, 0.5, 0.75)]
            fx["w_ex010_n0.0"] = ([[batch(1, 0, 2, tri, clamp=clamp)]], {"bone": 2, "flags": 0xA41})
            return [round(v[6], 3) for v in pack_elems(self.build(fx), "kb_n0")["w_ex010_n0.0"]["frames"][0][0][3]]
        self.assertEqual(uv((0, 0)), [0, 0.5, 0.75])
        self.assertAlmostEqual(uv((1, 1))[0], -511, delta=0.02)


def rib_vert(p, o, uv, age, a=32767):
    return (*p, *o, *uv, age, 0, 16384, 8192, 4096, a)


def rib_strip(line, wide, ages, noise=0.0, fade=1):
    """KH2's ribbon as the recorder has it (EXE): two quads across per segment, corners 0 1 2 2 1 3, the offset = the way x width"""
    n, out, k = len(line) - 1, [], [0]

    def off(j):
        a, b = line[min(j, n - 1)], line[min(j, n - 1) + 1]
        d = [x - y for x, y in zip(a, b)]
        s = sum(x * x for x in d) ** 0.5
        return [x / s * wide for x in d]

    def wob(p):   # the solver's rounding: the two rows of one line differ in the last digits
        k[0] += 1
        return [x + noise * (k[0] % 3 - 1) for x in p]
    for j in range(n):
        for i in range(2):
            c = [rib_vert(wob(line[e]), [x * (1 - r) for x in off(e)], (r / 2, e / n), ages[e], 32767 if e < n else int(32767 * fade))
                 for r in (i, i + 1) for e in (j, j + 1)]
            out += [c[q] for q in (0, 1, 2, 2, 1, 3)]
    return out


class CameraParts(unittest.TestCase):
    """D-FX-18: what the recorder's camera split up is put so that any other camera draws it as KH2 does"""
    def head(self, flags):
        return fxdata.BATCH.unpack(batch(0, flags, 2, [])[:fxdata.BATCH.size])

    def rows(self, flags, vs, bound=False):
        return fxdata.batch_rows(self.head(flags), vs, bound)

    def test_the_height_of_an_upright_part_is_in_the_point(self):
        """the recorder splits it as it likes (B_EX390 21: 384 - 319 in one step, -142 + 207 in the next)"""
        a = self.rows(5, [vert(1, -384, 5, 7, 319, 2, .5, .25)])
        b = self.rows(5, [vert(1, 142, 5, 7, -207, 2, .5, .25)])
        self.assertEqual(a, b)
        self.assertEqual(a[0][:5], (-1, 65, 5, 7, 2))   # the free number = its forward part (D-BOSS-85)
        self.assertEqual(self.rows(1, [vert(1, -384, 5, 7, 319, 2, .5, .25)])[0][:5], (-1, 384, 5, 7, -319))   # a plain one keeps both
        self.assertEqual(self.rows(5, [vert(1, -384, 5, 7, 319, 2, .5, .25)], True)[0][:5], (1, 65, -5, 7, 2))

    def test_a_disc_on_the_floor_stays_a_disc(self):
        """D-BOSS-85: B_EX390 14, the light at a pillar's foot. Its size to the front and back is only in the offset's third number"""
        disc = [vert(0, h, 0, x, -1 - h, z, .5, .5) for h, x, z in ((39.1, -178.4, -178.4), (39.1, 178.4, -178.4), (-39.1, 178.4, 178.4))]
        r = self.rows(5, disc)
        self.assertEqual([tuple(round(c, 3) for c in v[:5]) for v in r], [(0, 1, 0, -178.4, -178.4), (0, 1, 0, 178.4, -178.4), (0, 1, 0, 178.4, 178.4)])

    def test_an_owner_on_his_side(self):
        """the part turns about its OWNER's up (the batch's second axis), and along that the recorder splits (measured: final.52, sora.32, his 16 / 17)"""
        def head(up):
            b = list(self.head(5))
            b[33:42] = [0, 0, 1.4] + [1.4 * c for c in up] + [0, 0, 0]
            return tuple(b)
        for bound, up, want in ((True, (-1, 0, 0), (1, 0, 0)), (False, (0, 0, 1), (0, 0, -1)), (False, (0, 1, 0), (0, 1, 0))):
            b = head(up)
            a = fxdata.batch_rows(b, [vert(*[10 + 300 * c for c in up], 7, -300, 2, .5, .25)], bound)
            c = fxdata.batch_rows(b, [vert(*[10 - 90 * c for c in up], 7, 90, 2, .5, .25)], bound)
            for k in range(5):
                self.assertAlmostEqual(a[0][k], c[0][k], places=4)
            self.assertEqual(a[0][3:5], (7, 2))
            got = fxdata.own_up([[(b, [vert(0, 0, 0, 7, 0, 2, .5, .25)])]], bound)
            self.assertEqual(tuple(round(c, 4) + 0.0 for c in got), tuple(float(c) for c in want))
        self.assertIsNone(fxdata.own_up([[(self.head(1), [vert(0, 0, 0, 7, 0, 2, .5, .25)])]], False))

    def test_a_ball_that_faces_the_camera_stays_round(self):
        """D-BOSS-87: a plain billboard's forward part (the Drive's ball sora.1: 160 cm). It comes behind the age; a flat one has none"""
        ball = [vert(0, 0, 0, 7, 3, z, .5, .5) for z in (-160, 40, 159)]
        rows = self.rows(1, ball)
        self.assertEqual([r[11:] for r in rows], [(0, -160), (0, 40), (0, 159)])
        self.assertEqual(rows[0][3:5], (7, -3))
        self.assertEqual({len(r) for r in self.rows(1, [vert(0, 0, 0, 7, 3, .5, .5, .5)] * 3)}, {11})
        flat = self.rows(1, [vert(0, 0, 0, 7, 3, 0, .5, .5)] * 3)
        p, _ = fxpack.encode_element([[("a", 0, 1, rows), ("a", 0, 1, flat, -80)], [("a", 0, 1, rows, -80), ("a", 0, 1, flat)]], False, 0, False, 0, None)
        e = fxpack.decode_element(p)["frames"]
        for f in e:
            self.assertEqual((f[0][2], len(f[1][3][0])), (1, 11), "no ages")
            for v, z in zip(f[0][3], (-160, 40, 159)):
                self.assertEqual(v[11], 0)
                self.assertAlmostEqual(v[12], z, places=1)
        self.assertEqual((e[0][1][4], e[1][0][4]), (-80, -80))

    def test_a_corner_that_is_no_number(self):
        """DATA w_ex010_j0.2 frame 16: KH2 sends a flat particle's corners as NaN; its card draws nothing of them. They keep their count (fxpush.split)"""
        nan = float("nan")
        good = [vert(1, 2, 3, 0, 0, 0, .5, .5)] * 3
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "x.bin")
            write_phf2(path, [], {"a.0": ([[batch(0xFFFE, 0, 2, good + [vert(nan, nan, nan, nan, nan, nan, .5, .5), *good[:2]] + good)]], {})})
            (_b, vs), = fxdata.Phf2(path).frames("a.0")[0]
        self.assertEqual(len(vs), 9)
        self.assertEqual((vs[:3], vs[6:]), (good, good))
        self.assertEqual({tuple(v[:6]) + tuple(v[13:]) for v in vs[3:6]}, {(0, 0, 0, 0, 0, 0, 0)})
        rows = fxdata.pack_frames([[(self.head(0), vs)]], False, str_tex)
        self.assertEqual(len(fxpack.decode_element(fxpack.encode_element(rows, False, 0, False, 0, None)[0])["frames"][0][0][3]), 6)

    def test_the_header_says_so(self):
        rows = self.rows(5, [vert(1, -384, 5, 7, 319, 2, .5, .25)] * 3)
        p, _ = fxpack.encode_element([[("a", 0, 5, rows)]], False, 0, False, 600, None, up=(0, 0.6, -0.8))
        e = fxpack.decode_element(p)
        self.assertEqual((p[0] & 16, e["recorded"]), (16, 600))
        for a, b in zip(e["up"], (0, 0.6, -0.8)):
            self.assertAlmostEqual(a, b, places=4)
        self.assertAlmostEqual(e["frames"][0][0][3][0][4], 2, places=2)
        q, _ = fxpack.encode_element([[("a", 0, 5, rows)]], False, 0, False, 600, None)
        self.assertEqual((q[0] & 16, "up" in fxpack.decode_element(q), len(p) - len(q)), (0, False, 6))

    def test_the_sparks_of_fx_lua_too(self):
        _bl, _fl, raw = fxdata.convert_batch(self.head(5), [vert(1, -384, 5, 7, 319, 2, .5, .25)], False, None)
        self.assertTrue(str(raw).startswith("{-1,65,5,7,2,"), str(raw)[:60])

    def test_a_ribbon_has_its_line_its_width_and_its_ages(self):
        line = [(0, 0, 0), (10, 0, 0), (20, 5, 0), (30, 5, 9)]
        # the recorder knows an age only where a line falls on a whole frame: here the second and the last
        r = self.rows(9, rib_strip(line, 6, [0, 0, 4, 0], noise=0.001))
        self.assertEqual(len(r), 36)
        for s in range(3):
            for q in range(2):
                v = r[(s * 2 + q) * 6:(s * 2 + q) * 6 + 6]
                for k, e in enumerate((s, s + 1, s, s, s + 1, s + 1)):
                    self.assertEqual(v[k][:3], r[e * 12 if e < 3 else 25][:3])         # exactly one point a line
                    self.assertLess(abs(v[k][0] + line[e][0]), 0.01)
                    self.assertAlmostEqual(v[k][3], 6 * (1 - (q, q, q + 1, q + 1, q, q + 1)[k]), places=4)
                    self.assertEqual(v[k][4], 0)
                    self.assertAlmostEqual(v[k][11], (0, 2, 4, 6)[e])

    def test_two_ribbons_in_one_batch(self):
        a, b = [(0, 0, 0), (10, 0, 0), (20, 0, 0)], [(500, 0, 0), (500, 8, 0), (500, 16, 0)]
        r = self.rows(9, rib_strip(a, 6, [0, 2, 4]) + rib_strip(b, 3, [1, 3, 5]))
        self.assertEqual([r[k][11] for k in (0, 1, 13, 24, 25, 37)], [0, 2, 4, 1, 3, 5])
        self.assertAlmostEqual(r[24][3], 3)

    def test_left_behind_points_keep_their_age(self):
        r = self.rows(1, [vert(1, 2, 3, 4, 5, 6, .5, .5)[:8] + (12,) + vert(1, 2, 3, 4, 5, 6, .5, .5)[9:]] * 3)
        self.assertEqual([v[11] for v in r], [12, 12, 12])

    def jumps(self, frames):
        """the general check: [text] of what a camera that looks down sees jump between two steps though the recording has it in one place. An
        upright part's height = point + offset; no offset may be left that slides along that camera's up, and a ribbon must be whole lines"""
        out, seen = [], {}
        for i, fr in enumerate(frames):
            for j, (b, vs) in enumerate(fr):
                if not vs or not b[2] & (fxdata.UPRIGHT | fxdata.RIBBON):
                    continue
                rows = fxdata.batch_rows(b, vs, False)
                if b[2] & fxdata.UPRIGHT:
                    a, u = fxdata.own_axis(b), fxdata.own_up([fr], False)
                    true = [-(sum(p * c for p, c in zip(v[:3], a)) + v[4]) for v in vs]     # along its owner's up: what every camera saw
                    down = [sum(p * c for p, c in zip(r[:3], u)) * 0.8 for r in rows]       # on the screen of one that looks down (cos = 0.8): the point's
                    if any(r[4] != v[5] for r, v in zip(rows, vs)):
                        out.append("frame %d batch %d: no forward part" % (i, j))
                    old = seen.get((j, len(vs)))                                    # height shrinks, an offset along its up does not
                    if old:
                        for t0, d0, t1, d1 in zip(*old, true, down):
                            if abs(d1 - d0) > abs(t1 - t0) + 0.01:
                                out.append("frame %d batch %d: %.1f cm where KH2 moves %.1f" % (i, j, d1 - d0, t1 - t0))
                                break
                    seen[j, len(vs)] = true, down
                elif len(rows) % 6 or any(r[4] for r in rows) or any(rows[k + a][:3] != rows[k + c][:3] for k in range(0, len(rows), 6)
                                                                     for a, c in ((0, 2), (0, 3), (1, 4), (1, 5))):
                    out.append("frame %d batch %d: a ribbon without whole lines" % (i, j))
        return out

    def test_nothing_jumps_for_another_camera(self):
        up = lambda h, o: (self.head(5), [vert(1, -h, 5, 7, h - 65, 2, .5, .25)] * o)  # noqa: E731
        steps = [[up(384, 3)], [up(-142, 3)], [up(283, 3)]]
        self.assertEqual(self.jumps(steps), [])
        with unittest.mock.patch.object(fxdata, "UPRIGHT", 0):                      # as it was: the offset stays an offset
            rows = [fxdata.batch_rows(b, vs, False)[0] for ((b, vs),) in steps]
        self.assertGreater(abs((rows[1][1] * 0.8 + rows[1][4]) - (rows[0][1] * 0.8 + rows[0][4])), 100)

    @unittest.skipUnless(os.environ.get("KH2SORA_PHF2"), "KH2SORA_PHF2 = a build's fx/kh2_fx.bin: every element of it (minutes)")
    def test_nothing_jumps_in_a_whole_recording(self):
        src, bad, n = fxdata.Phf2(os.environ["KH2SORA_PHF2"]), [], 0
        for name in src.effects:
            frames = src.frames(name, 120)
            if any(b[2] & 12 for fr in frames for b, _ in fr):
                n += 1
                bad += [name + ": " + m for m in self.jumps(frames)[:2]]
        self.assertGreater(n, 50)
        self.assertEqual(bad, [])

    def test_the_pack_carries_them(self):
        """flag 128 = one more plane: the ages, in quarter frames; and a ribbon is never cut up (its lines come from its neighbours)"""
        line = [(0, 0, 0), (10, 0, 0), (20, 5, 0)]
        rows = self.rows(9, rib_strip(line, 6, [0, 3, 6], fade=0))
        old = self.rows(1, [vert(1, 2, 3, 4, 5, 0, .5, .5)] * 3)
        p, _ = fxpack.encode_element([[("a", 0, 9, rows), ("b", 0, 1, old)], [("a", 0, 9, rows), ("b", 0, 1, old)]], False, 0, False, 0, None)
        self.assertFalse(p[0] & 64)
        for f in fxpack.decode_element(p)["frames"]:
            self.assertEqual((f[0][2], f[1][2]), (9 | fxpack.AGED, 1))
            self.assertEqual(len(f[0][3]), 24)
            self.assertEqual([v[11] for v in f[0][3][:2]], [0, 3])
            self.assertEqual(len(f[1][3][0]), 11)

    def test_what_stays_behind_longer(self):
        """D-BOSS-271: a byte of quarters ends at 63.75 frames. An element with an older corner has all its ages in halves (element flag 64), up to
        127.5; never one with a ribbon, whose curve counts in quarters"""
        def ages(*old, fl=1, also=()):
            rows = self.rows(fl, [(*vert(1, 2, 3, 4, 5, 0, .5, .5)[:8], a, 0, 16384, 8192, 4096, 32767) for a in old])
            p, _ = fxpack.encode_element([[("b", 0, fl, rows), *also]], False, 0, False, 0, None)
            return p[0] & 64, [v[11] for v in fxpack.decode_element(p)["frames"][0][0][3]]
        self.assertEqual(ages(0, 20, 63), (0, [0, 20, 63]))
        self.assertEqual(ages(0, 65, 117), (64, [0, 65, 117]))
        self.assertEqual(ages(0, 96, 300), (64, [0, 96, 127.5]))
        ribbon = ("a", 0, 9, self.rows(9, rib_strip([(0, 0, 0), (10, 0, 0), (20, 5, 0)], 6, [0, 3, 6], fade=0)))
        self.assertEqual(ages(0, 65, 90, also=[ribbon]), (0, [0, 63.75, 63.75]))


class Depth(unittest.TestCase):
    """kbhit: how far KH2 draws a part nearer in depth (gmod/fxpush.py) reaches gen/fx.lua and the packs, a batch of its own for each push"""
    def test_along_the_owners_axes(self):
        """the shift turns with the points: (-x, -y, z), of a tied element (x, -y, -z)"""
        fr = [[((0,) * 44, list("abc"))]]
        self.assertEqual([fxdata.near(fr, [[[3, (10, -20, -50)]]], bound)[0][0][0][fxdata.PUSH] for bound in (False, True)], [[-10, 20, -50], [10, 20, 50]])
        rows = [(1.0, 0, 0, 0, 0, 0, 0, 9, 9, 9, 9)] * 3
        p, _ = fxpack.encode_element([[("t", 0, 1, rows, [-10, 20, -300]), ("t", 0, 1, rows, -80)]] * 2, False, 0, False, 0, None)
        self.assertEqual([[b[4] for b in f] for f in fxpack.decode_element(p)["frames"]], [[[-10, 20, -300], -80]] * 2)

    def test_a_mask(self):
        """a part KH2 only writes into the depth is one draw of its own kind in the packs, whatever its blend was, a boss's and Sora's"""
        tri = [vert(1, 2, 3, 0, 0, 0, 0.5, 0.5), vert(2, 2, 3, 0, 0, 0, 0.5, 0.5), vert(2, 3, 3, 0, 0, 0, 0.5, 0.5)]
        solid = batch(0, 1, 1, tri)
        for pack in (fxdata.boss_frames, fxdata.pack_frames):
            fr = fxdata.near(raw(solid, solid), [[[3, 0], [3, fxpush.Mask(-20)]]], False)
            got = pack(fr, False, lambda *a: "t", "x", print)[0]
            self.assertEqual([(d[0], d[1], d[4:]) for d in got if d[1] == fxdata.MASK], [(None, 4, (-20,))])
            self.assertEqual(sum(d[1] == fxdata.MASK for d in got), 1)
            p, _ = fxpack.encode_element([got] * 2, False, 0, False, 0, None)
            self.assertEqual([(b[1], len(b[3]), b[4]) for b in fxpack.decode_element(p)["frames"][1] if b[1] == 4], [(4, 3, -20)])
            got = pack(fxdata.near(raw(solid), [[[3, fxpush.Mask(0)]]], False), False, lambda *a: "t", "x", print)[0]
            self.assertEqual([(d[1], len(d)) for d in got], [(4, 4)], "no push")

    def test_from_the_effect_files(self):
        d = tempfile.mkdtemp()
        self.addCleanup(lambda: __import__("shutil").rmtree(d, ignore_errors=True))
        tri = [vert(1, 2, 3, 0.5, 0.25, 0, 0.0, 0.0), vert(2, 2, 3, 0.5, 0.25, 0, 1.0, 0.0), vert(2, 3, 3, 0.5, 0.25, 0, 1.0, 1.0)]
        fx = kb_effects(("n0",))
        for n in ("w_ex010.1", "w_ex010_n0.1"):
            fx[n] = ([[batch(0, 1, 2, tri * 4, clamp=(1, 1))]] * 2, {})
        bake, kh2 = make_bake(os.path.join(d, "bake"), fx, [tex4(), tex4((200, 100, 50, 255)), tex4(), tex4((1, 2, 3, 255))]), os.path.join(d, "kh2")
        with open(os.path.join(bake, "fx", "kh2_fx.json"), "w") as f:
            json.dump({"effects": {n: {"file": "obj/X.a.us", "loops": 0} for n in ("w_ex010.1", "w_ex010_n0.1")}}, f)
        os.makedirs(os.path.join(kh2, "kh2_first", "original", "obj"))
        with open(os.path.join(kh2, "kh2_first", "original", "obj", "X.a.us"), "wb") as f:
            f.write(made.pax(made.dpd([made.effect(4 * made.STEP, [made.sprite(), pushed(-80.0)])], shapes=[made.shape(0, [(10, -1, (128,) * 4, 0x48)])]),
                             elements=((7, 1),)))
        _r, gen, _m = run_build(bake, os.path.join(d, "addon"), kh2=kh2)
        e = pack_elems(gen, "kb_n0")["w_ex010_n0.1"]
        self.assertEqual([(len(b[3]), b[4] if len(b) > 4 else 0) for b in e["frames"][0]], [(6, 0), (6, -80)])
        lua = lua_dump(os.path.join(gen, "fx.lua"))["elements"]["hit"]["frames"][0]["batches"]
        self.assertEqual([b.get("push") for b in lua], [None, -80])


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
    fb = [[("fx8_d", 1, 0, [(-3.0, 4.0, 5.0, 0.0, 0.0, 1.0, 0.0, 1, 2, 3, 4)] * 3), ("fx9", 1, 1, [(-3.0, 4.0, 5.0, 0.0, 0.0, 1.0, 0.0, 1, 2, 3, 4, 5.25, 2.5)] * 3),
           ("fx9", 1, 1, [(-3.0, 4.0, 5.0, 0.0, 0.0, 1.0, 0.0, 1, 2, 3, 4)] * 3, -80),
           ("fx9", 1, 1, [(-3.0, 4.0, 5.0, 0.0, 0.0, 1.0, 0.0, 1, 2, 3, 4)] * 3, [-10, 20, -300])]] * 2
    pa, _ = fxpack.encode_element(fa, True, 16389, True, 0, None)
    pb, _ = fxpack.encode_element(fb, False, 67, False, 600, None, up=(0.0, 1.0, 0.0))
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
            for t, bl, fl, vs, *_push in f:
                ages = ",ages={%s}" % ",".join(lnum(v[11]) for v in vs) if fl & fxpack.AGED else ""
                ages += ",fwd={%s}" % ",".join(lnum(v[12]) for v in vs) if vs and len(vs[0]) > 12 else ""
                bs.append("{tex=%s,blend=%d,flags=%d,verts={%s}%s}" % ('"%s"' % t if t else "nil", bl, fl,
                                                                      ",".join(lnum(c) for v in vs for c in v[:11]), ages))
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
        self.assertEqual(k["color"], [122.0, 112.0, 90.0])     # 15616 / 14336 / 11520 of 32767.5: KH2's own numbers
        self.assertTrue(k["half"])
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
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake")), os.path.join(d, "addon"), vtfs=True)
            src = os.path.join(d, "addon", "work", "materialsrc", "kh2sora", "fx")
            self.assertEqual(sorted(os.listdir(src)), ["fx0.tga", "fx0.txt", "fx1.tga", "fx1.txt"])
            self.assertEqual(open(os.path.join(src, "fx0.tga"), "rb").read()[18:22], bytes((10, 20, 30, 255)))   # BGRA texels as they are
            self.assertIn('"clamps" "1"', open(os.path.join(src, "fx0.txt")).read())   # the sparks' batch clamps u and v
            self.assertNotIn("clamp", open(os.path.join(src, "fx1.txt")).read())
            mats = os.path.join(d, "addon", "materials", "kh2sora", "fx")
            self.assertEqual(sorted(os.listdir(mats)), ["fx0.vtf", "fx1.vtf"])
            flags = [struct.unpack_from("<I", open(os.path.join(mats, n), "rb").read(), 20)[0] for n in ("fx0.vtf", "fx1.vtf")]
            self.assertEqual([f & 0xC for f in flags], [0xC, 0])

    def test_no_compile_writes_sources_only(self):
        with tempfile.TemporaryDirectory() as d:
            r, gen, _ = run_build(make_bake(os.path.join(d, "bake")), os.path.join(d, "addon"))
            self.assertTrue(os.path.isfile(os.path.join(d, "addon", "work", "materialsrc", "kh2sora", "fx", "fx0.tga")))
            self.assertTrue(os.path.isfile(os.path.join(gen, "fx.lua")))
            self.assertFalse(os.path.isdir(os.path.join(d, "addon", "materials")))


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
