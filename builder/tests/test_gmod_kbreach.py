"""gen/kbreach.lua: each KH2 Keyblade's attack spheres (GMODHearts drive task 3, builder/gmod/kbreach.py).

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_kbreach.py
Made-up BAR files, plus one bake-gated check against the KH2 extract the bake was made from (<bake>.work/kh2).
"""
import os
import shutil
import struct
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
from gmod import kbreach  # noqa: E402

BAKE = devpaths.BAKE
KH2 = BAKE + ".work/kh2"
LUAJIT = next((p for p in (os.path.join(BUILDER, "..", "tools", "luajit", "bin", "luajit.exe"),
                           os.path.join(devpaths.ROOT, "tools", "luajit", "bin", "luajit.exe")) if os.path.isfile(p)), None)


def bar(rows, entry_type=23):
    """a BAR with one entry of `entry_type`: u32 count, rows from +0x40, 20 bytes each
    (group, parts, arg, type, shape, bone, x, y, z, ph, r, h)"""
    body = struct.pack("<i", len(rows)) + b"\0" * 0x3c
    for r in rows:
        body += struct.pack("<BBhBBhhhhhhh", *r)
    head = b"BAR\x01" + struct.pack("<I", 1) + b"\0" * 8
    return head + struct.pack("<HH4sII", entry_type, 0, b"coll", 32, len(body)) + body


def sph(g, x, r, typ=6, shape=3, bone=2):
    return (g, 0, 0, typ, shape, bone, x, 0, 0, 0, r, r)


class Spheres(unittest.TestCase):
    def write(self, data):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        p = os.path.join(d, "W_EX010.mdlx")
        with open(p, "wb") as f:
            f.write(data)
        return p

    def test_spheres_synthetic(self):
        p = self.write(bar([sph(1, -40, 40), sph(2, 0, 60), sph(3, 0, 10, typ=15)]))   # type 15 (tip marker) skipped
        self.assertEqual(kbreach.spheres(p), [(1, 40, 40), (2, 0, 60)])

    def test_rejects_odd(self):
        for row in (sph(1, -40, 40, bone=3), sph(1, -40, 40, shape=2)):
            with self.assertRaises(SystemExit):
                kbreach.spheres(self.write(bar([row])))
        with self.assertRaises(SystemExit):   # no attack rows at all
            kbreach.spheres(self.write(bar([sph(1, 0, 10, typ=15)])))
        with self.assertRaises(SystemExit):   # not a BAR
            kbreach.spheres(self.write(b"XXXX" + b"\0" * 64))

    def test_groups_table(self):
        """every group the model has, d = -cm (Params' sign: negative toward the tip), file order; a radius per sphere"""
        sp = [(1, 0, 40), (1, 34, 40), (2, 0, 60), (5, 80, 120), (2, 68, 60), (5, 190, 80), (4, -50, 140)]
        self.assertEqual(kbreach.groups(sp), {1: [(0, 40), (-34, 40)], 2: [(0, 60), (-68, 60)],
                                              4: [(50, 140)], 5: [(-80, 120), (-190, 80)]})

    def test_col_rows(self):
        """every row of the collision table as (group, type, shape, bone, x, y, z, ph, r, h), file order (master task 3)"""
        p = self.write(bar([sph(1, -40, 40), (3, 0, 0, 6, 0, 67, 1, 2, 3, 4, 400, 90), sph(3, 0, 10, typ=15)]))
        self.assertEqual(kbreach.col_rows(p), [(1, 6, 3, 2, -40, 0, 0, 0, 40, 40), (3, 6, 0, 67, 1, 2, 3, 4, 400, 90),
                                               (3, 15, 3, 2, 0, 0, 0, 0, 10, 10)])

    def test_set_of(self):   # lower-case set codes everywhere (project decision)
        self.assertEqual(kbreach.set_of("W_EX010"), "00")
        self.assertEqual(kbreach.set_of("W_EX010_30"), "30")
        self.assertEqual(kbreach.set_of("W_EX010_A0"), "a0")
        self.assertEqual(kbreach.mdlx_of("a0"), "W_EX010_A0.mdlx")
        self.assertEqual(kbreach.mdlx_of("00"), "W_EX010.mdlx")

    @unittest.skipUnless(LUAJIT, "no LuaJIT (tools\\luajit\\bin)")
    def test_lua_roundtrip(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        p = os.path.join(d, "kbreach.lua")
        kbreach.write_lua({"00": {1: [(0, 40), (-34, 40)], 2: [(0, 60)], 5: [(-80, 120), (-190, 80)]}, "a0": {1: [(-10, 30)], 2: []}}, p)
        out = subprocess.run([LUAJIT, "-e", f"local t = dofile([[{p}]]); print(t['00'][1][2][1], t['00'][2][1][2], "
                                            f"t.a0[1][1][1], t.a0[2], t['00'][5][2][1], t['00'][5][2][2])"], capture_output=True, text=True)
        self.assertEqual(out.stdout.split(), ["-34", "60", "-10", "nil", "-190", "80"], out.stderr)


@unittest.skipUnless(os.path.isdir(KH2), "no KH2 extract <bake>.work/kh2 (tools/Build-KH2.ps1)")
class MasterBody(unittest.TestCase):
    def test_trif_row17(self):
        """DATA P_EX100_TRIF.mdlx type 23 (unknowns-b section 2): D334's group 3 = one attack sphere r 400 cm on bone 67"""
        rows = kbreach.col_rows(kbreach.kh2_obj(KH2, "P_EX100_TRIF.mdlx"))
        self.assertEqual(rows[17], (3, 6, 3, 67, 0, 0, 0, 0, 400, 400))
        self.assertEqual([i for i, r in enumerate(rows) if r[0] == 3 and r[1] == 6], [17])


@unittest.skipUnless(os.path.isdir(KH2), "no KH2 extract <bake>.work/kh2 (tools/Build-KH2.ps1)")
class KingdomKey(unittest.TestCase):
    def test_kingdom_key_matches_params(self):
        """DATA W_EX010.mdlx type-6 rows = core/params.lua bladeG1R / bladeG1D / bladeG2R / bladeG2D"""
        t = kbreach.build(KH2, ["00"])
        g1, g2 = t["00"][1], t["00"][2]
        self.assertEqual({d for d, _ in g1}, {0, -34, -40, -68})
        self.assertEqual({r for _, r in g1}, {40})
        self.assertEqual({d for d, _ in g2}, {0, -34, -68})
        self.assertEqual({r for _, r in g2}, {60})

    def test_groups_3_to_7_every_set(self):
        """DATA W_EX010*.mdlx type-6 rows: groups 3..7 are the same on every Keyblade, both hands' (master review I1)"""
        from gmod import forms
        sets = [st for st, _, _ in forms.KEYBLADES]
        self.assertGreater(len(sets), 20)
        for st, g in kbreach.build(KH2, sets).items():
            self.assertEqual({k: v for k, v in g.items() if k > 2},
                             {3: [(-100, 140), (-240, 140), (-380, 140)], 4: [(50, 140), (-90, 100)],
                              5: [(-80, 120), (-190, 80)], 6: [(-80, 120)], 7: [(-42, 130)]}, st)


@unittest.skipUnless(LUAJIT and os.path.isdir(KH2) and os.path.isdir(os.path.join(BAKE, "out", "forms")),
                     "no LuaJIT, KH2 extract or form bake")
class EveryWindow(unittest.TestCase):
    """master review I1: every damage window (Power > 0) of base Sora's and every form's swings gives at least one attack
    sphere in EVERY GFR it is open, through the real core/blade.lua with the hands sv_combat.lua passes (Blade.fit_hands,
    each left Keyblade set; base = no hand: core/params.lua)"""

    def test_every_damage_window(self):
        from gmod import combatdata, compile as gcompile, forms
        slots = gcompile.load_slots()
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        sets = [st for st, _, _ in forms.KEYBLADES]
        names = []
        base = combatdata.build_blade(BAKE, slots)
        combatdata.write_lua({"r": base}, os.path.join(d, "base.lua"))
        for f in forms.available(BAKE):
            combatdata.write_lua(gcompile.form_blade(BAKE, f, slots), os.path.join(d, f + ".lua"))
            names.append(f)
        self.assertIn("master", names)
        self.assertIn("valor", names)
        kbreach.write_lua(kbreach.build(KH2, sets), os.path.join(d, "kbreach.lua"))
        lua = os.path.join(BUILDER, "..", "addon", "kh2sora", "lua").replace("\\", "/")
        src = """
package.path = "%s/?.lua;" .. package.path
local B = require("kh2sora.core.blade")
local dir = "%s/"
local kb = dofile(dir .. "kbreach.lua")
local n, bad, g5 = 0, {}, 0
local function chk(tag, tbl, hand)
  B.set_data(tbl, tag)
  for name, e in pairs(tbl) do for i, w in ipairs(e.win) do if w.power > 0 and w.group ~= 19 and not (tag == nil and (name == "a316" or name == "a320" or name == "a346")) then -- body volumes (core/bodyvol.lua: Explosion; stage C's three), no blade
    n = n + 1
    if w.group == 5 then g5 = g5 + 1 end
    for g = w.start, w.stop do if B.window(name, g, tag) == w then
      local out = B.step(name, g - 1, g, {x=0,y=0,z=0}, 0, 1, true, hand, hand == nil) -- base: with abilities A (Guard Break, group 5)
      if #out == 0 then bad[#bad + 1] = (tag or "base") .. " " .. name .. " atkp " .. w.atkp .. " group " .. w.group break end
    end end
  end end end
end
chk(nil, dofile(dir .. "base.lua").r, nil)
for _, f in ipairs({ %s }) do
  local t = dofile(dir .. f .. ".lua")
  for set in pairs(kb) do
    local r, l = { key = f .. "_r" }, t.l and { key = f .. "_l" } or nil
    B.fit_hands(r, l, kb, set)
    chk(r.key, t.r, r)
    if l then chk(l.key, t.l, l) end
  end
end
local P = require("kh2sora.core.params") -- the right hand's groups 1 / 2 stay what they were without the file
for g = 1, 2 do
  local R, D = P["bladeG" .. g .. "R"].value, P["bladeG" .. g .. "D"].value
  for _, row in ipairs(kb["00"][g]) do -- the same spheres in any order
    local has = false
    for _, d in ipairs(D) do if d == row[1] then has = true end end
    if not has or row[2] ~= R then bad[#bad + 1] = "Params group " .. g end
  end
  if #D ~= #kb["00"][g] then bad[#bad + 1] = "Params count " .. g end
end
table.sort(bad)
print(n, g5, #bad, table.concat(bad, "; "))
""" % (lua, d.replace("\\", "/"), ", ".join('"%s"' % f for f in names))
        p = os.path.join(d, "run.lua")
        with open(p, "w", encoding="ascii") as f:
            f.write(src)
        out = subprocess.run([LUAJIT, p], capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stderr)
        n, g5, bad, what = (out.stdout.rstrip("\n") + "\t").split("\t")[:4]
        self.assertGreater(int(n), 40)
        self.assertGreater(int(g5), 4)
        self.assertEqual(int(bad), 0, what)


if __name__ == "__main__":
    unittest.main()
