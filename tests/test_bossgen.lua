-- Tests for core/bossgen.lua (plan 3 Task 3): a boss's gen table (builder/gmod/bossdata.py, git-ignored) -> the def
-- sv_boss.lua registers (core/bosstest.lua's shape). Fake numbers, no KH2 data.
local check = require("lib.check")
local BossGen = require("kh2sora.core.bossgen")

local function gen()
	local hp = {}
	for i = 1, 32 do hp[i] = i end
	return {
		v = 1, name = "roxas", obj = "B_EX390", ai = "bdxbytes",
		motions = { [0] = { len = 212, loop_top = 0, set = 1 } },
		motion_sets = { [161] = { [0] = { len = 78, loop_top = 18, set = 2 } } },
		missing_slots = { 44, 45 },
		sheets = { story = { id = 213, level = 0, hp = hp, w44 = 1, w46 = 2, elem = { 1, 2, 3, 4, 5, 6, 7 } },
			data = { id = 242, level = 99, hp = hp, w44 = 3, w46 = 4, elem = { 1, 2, 3, 4, 5, 6, 7 } } },
		lv = { [1] = { 100, 1, 2, 3, 4, 5 } }, atkp = { [7] = { power = 9 } }, cmd = { [3] = { execute = 1 } },
		scaleparts = { models = { "boss/roxas", "boss/roxas_2" } },
		fx = { pax = "B_EX390.a.us", ids = { 71 }, el = { [71] = { loop = false, total = 120, off = { 0, 0, 918 } } } },
	}
end

check.run("test_bossgen_def", function()
	local d, why = BossGen.def("roxas", gen())
	check.eq(why, nil)
	check.eq(d.name, "roxas"); check.eq(d.label, "Roxas"); check.eq(d.bdx, "bdxbytes")
	check.eq(d.model, "models/kh2sora/boss/roxas.mdl", "the first scalepart model")
	check.eq(d.tables.enmp[213].w44, 1, "Story's row by its enmp id"); check.eq(d.tables.enmp[242].w46, 4, "Data's")
	check.eq(d.tables.lv[1][2], 1); check.eq(d.tables.atkp[7].power, 9)
	check.eq(d.motions[0].len, 212); check.eq(d.motion_sets[161][0].len, 78)
	check.eq(d.motions_exact, true, "the real motions: a slot in neither set plays none (EXE)")
end)

check.run("test_bossgen_refuses_a_broken_table", function()
	check.eq(BossGen.def("roxas", nil), nil)
	local t = gen(); t.ai = nil
	local d, why = BossGen.def("roxas", t)
	check.eq(d, nil); check.eq(type(why), "string")
	t = gen(); t.v = 2
	check.eq((BossGen.def("roxas", t)), nil, "another version")
	t = gen(); t.scaleparts = nil
	check.eq(BossGen.def("roxas", t).model, "models/kh2sora/boss/roxas.mdl", "no scaleparts: the default path")
end)

-- plan 5 Task 1: his PAX element table (builder/boss/paxlife.py) reaches the def; a gen made before it is refused
check.run("test_bossgen_fx_elements", function()
	check.eq(BossGen.def("roxas", gen()).fx.el[71].off[3], 918)
end)

check.run("test_bossgen_refuses_a_gen_without_fx_el", function()
	local WHY = "no effect table (run Build-KH2 + Convert-Sora)"
	local t = gen(); t.fx = nil
	local d, why = BossGen.def("roxas", t)
	check.eq(d, nil); check.eq(why, WHY)
	t = gen(); t.fx.el = nil -- a plan 3 / 4 gen: fx with only its numbers
	d, why = BossGen.def("roxas", t)
	check.eq(d, nil); check.eq(why, WHY)
end)
