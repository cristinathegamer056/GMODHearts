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

check.run("his own sound bank, for what he sounds like when struck (sv_boss.lua); a table without it: none", function()
	local t = gen()
	check.eq(BossGen.def("roxas", t).seb, nil)
	t.sounds = { seb = 777 }; check.eq(BossGen.def("roxas", t).seb, 777)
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

-- Data Axel plan Task 6
check.run("groups0, the collision groups that are on by default, reaches the def; a gen without it: nil (group 0)", function()
	local t = gen()
	check.eq(BossGen.def("axel", t).groups0, nil)
	t.groups0 = 2097155; check.eq(BossGen.def("axel", t).groups0, 2097155)
end)

-- Data Axel plan Task 3: every number of one boss sits under his name; another boss gets none of it
local function keys(t) local o = {}; for k, v in pairs(t or {}) do if v == true then o[#o + 1] = k end end table.sort(o); return table.concat(o, " ") end
check.run("Roxas' reaction-command slots and The End reach his def; Axel and any other boss have none", function()
	local d = assert(BossGen.def("roxas", gen()))
	check.eq(keys(d.rc_slots), "242 246 247"); check.eq(d.the_end, 242)
	for _, name in ipairs({ "axel", "other" }) do
		local o = assert(BossGen.def(name, gen()))
		check.eq(o.rc_slots, nil, name); check.eq(o.the_end, nil, name); check.eq(o.clash_slot, nil, name); check.eq(o.clash_rows, nil, name)
	end
end)

check.run("Axel's own numbers: name, song, the stopped slice, only Data, his ring; Roxas has both fights and the host's ring", function()
	check.eq(table.concat(BossGen.LIST, " "), "roxas axel sephiroth saix xaldin xigbar larxene")
	check.eq(BossGen.FEATURE.axel, "kh2sora_feature_axel"); check.eq(BossGen.FEATURE.roxas, nil)
	local a, r = assert(BossGen.def("axel", gen())), assert(BossGen.def("roxas", gen()))
	check.eq(a.label, "Axel"); check.eq(BossGen.SONGS.axel, "151")
	check.eq(a.reflect[1982].push, -1); check.eq(a.reflect[1982].act, "mode_revenge"); check.eq(a.reflect[1820], nil)
	check.eq(keys(a.modes), "data"); check.eq(r.modes, nil)
	check.eq(a.ring, 700, "cm"); check.eq(r.ring, nil); check.eq(a.stop, 607); check.eq(r.stop, 1156)
	check.eq(BossGen.STOP.axel, 607, "cm"); check.eq(BossGen.CAMERA.axel, 675); check.eq(BossGen.CAMERA.roxas, nil, "DATA eh21: no wall for the camera")
	check.eq(a.target_height, 121); check.eq(r.target_height, 72)
end)

-- Data Axel plan Task 7
check.run("no_hurting: only a Roxas build from before his weapons, whose script never hears of a hurt motion of ours", function()
	local new = gen(); new.ally = { light = { ai = "x", motions = {} } }
	check.eq(BossGen.def("roxas", gen()).no_hurting, true); check.eq(BossGen.def("roxas", new).no_hurting, nil); check.eq(BossGen.def("axel", gen()).no_hurting, nil)
end)

check.run("an object of his with a script of its own (gen kin: Saix's claymore) reaches def.kin by the number his script makes it with, and stands in the fight", function()
	local F = require("lib.bosskin_fix")
	check.eq(BossGen.def("axel", gen()).kin, nil)
	local t = gen()
	t.kin = { claymore = { id = F.GEAR, model = "B_TOOL", ai = F.OWN, motions = { [0] = { len = 10, loop_top = 0 } }, captures = { [253] = { len = 20, loop_top = -1 } },
		reactions = { { group = 4, cmd = 493, shape = 3, bone = 16384, x = 0, y = 0, z = 0, ph = 0, r = 300, h = 300 } }, hurt = {}, groups0 = 17, el = { [2] = { loop = true, total = 9, tail = 1 } } } }
	local kin = BossGen.def("saix", t).kin
	check.eq(kin[F.GEAR].name, "saix_claymore"); check.eq(kin[F.GEAR].sheet, "own", "never he")
	local f = F.fight({ edit = function(d) d.kin[F.GEAR] = kin[F.GEAR] end })
	local h = f.add(0, F.GEAR); f.step(2)
	local V = f.view(h)
	check.eq(V.full, false); check.eq(V.name_of, "saix_claymore"); check.eq(V.reactions[1].cmd, 493); check.eq(V.captures[253].len, 20)
	check.eq(require("kh2sora.core.bossobj").group_on(V.boss, 4), true, "its own groups"); check.eq(V.boss.def.fx.el[2].total, 9)
	-- its script hides the parts of the looks it has not (B_EX220_LV99: obj_hide_part 0 to 2): only those go, not the whole (seen in the game: Sora swung nothing)
	local BossDraw = require("kh2sora.core.bossdraw")
	t.kin.claymore.scaleparts = { parts = { [0] = {}, [1] = {}, [2] = {} } }
	kin = BossGen.def("saix", t).kin
	f = F.fight({ edit = function(d) d.kin[F.GEAR] = kin[F.GEAR] end })
	h = f.add(0, F.GEAR); f.step(2)
	local o = f.view(h).boss
	require("kh2sora.core.bossobj").motion_start(o, 0)
	o.parts_hidden[1] = true
	check.eq(BossDraw.now(o).hide, 4, "one part's bit, not 1 = all of it")
end)

-- Data Axel plan Task 12b
check.run("how far fighters go: 114 cm before the edge of Roxas' ring whatever its size, 200 to 3000 u, never nearer than the start scene's places nor over the ring; Axel 607; both of them stop there too on their own steps", function()
	check.near(BossGen.stop("roxas", 1270), 1156, 1e-9, "KH2's own size")
	for _, u in ipairs({ 200, 300, 500, 1000, 3000 }) do
		local r = u * 2.54
		check.near(r - BossGen.stop("roxas", r), 114, 1e-9, u .. " u"); check.eq(BossGen.stop("axel", r), 607)
	end
	local far = 0 -- the start scene's places for eight, and for as many as there are
	for _, p in ipairs(require("kh2sora.core.bossintro").spots(BossGen.START.roxas, 0)) do far = math.max(far, math.sqrt(p.x ^ 2 + p.z ^ 2)) end
	check.eq(far <= BossGen.STOP_MIN and BossGen.STOP_MIN < 508 - 114, true, "places up to " .. far)
	check.eq(BossGen.stop("roxas", 420), 390); check.eq(BossGen.stop("roxas", 300), 300, "not over the ring"); check.eq(BossGen.stop("test", 1270), nil, "no row: to the edge")
	check.eq(BossGen.def("axel", gen()).stop_self, true); check.eq(BossGen.def("roxas", gen()).stop_self, true)
end)

check.run("Data Axel plan Task 20: the start scene and KH2's two places reach the def of either boss, only when the build has the scene", function()
	for name, at in pairs({ axel = "165 185", roxas = "170 180" }) do
		local t = gen()
		local d = BossGen.def(name, t); check.eq(d.start, nil); check.eq(d.start_at, nil, "a build from before")
		t.start = require("lib.startcam")()
		d = BossGen.def(name, t); check.eq(d.start, t.start); check.eq(table.concat(d.start_at, " "), at)
		t.start = {}; check.eq(BossGen.def(name, t).start_at, nil)
	end
	local t = gen(); t.start = require("lib.startcam")()
	check.eq(BossGen.def("other", t).start_at, nil)
end)

check.run("D-BOSS-604: his arrival and farewell reach the def, whole ones only, and only with the start scene they lead to", function()
	local make, t = require("lib.endcam"), gen()
	t.start, t.arrive, t.leave = require("lib.startcam")(), make("arrive"), make("leave")
	local d = BossGen.def("saix", t); check.eq(d.arrive, t.arrive); check.eq(d.leave, t.leave)
	t.leave.fx = nil; d = BossGen.def("saix", t); check.eq(d.arrive, t.arrive); check.eq(d.leave, nil)
	t.start = nil; check.eq(BossGen.def("saix", t).arrive, nil)
end)

-- Sephiroth plan Task 2
check.run("Sephiroth's own numbers: one fight, of KH2's own level, Sora as in a Data fight; nobody else's change", function()
	check.eq(BossGen.FEATURE.sephiroth, "kh2sora_feature_sephiroth")
	local s = assert(BossGen.def("sephiroth", gen()))
	check.eq(s.label, "Sephiroth"); check.eq(BossGen.SONGS.sephiroth, "188"); check.eq(keys(s.modes), "story"); check.eq(s.ring, 1525); check.eq(s.target_height, 141)
	check.eq(s.reflect, nil, "DATA: none of his rows sends him back"); check.eq(s.chain, nil); check.eq(s.floor, nil)
	for _, r in ipairs({ { "sephiroth", "story", 80, "data", "X" }, { "axel", "data", nil, "data", "Data X" }, { "roxas", "data", nil, "data", "Data X" }, { "roxas", "story", nil, "story", "Story X" },
		{ "new", "data", nil, "data", "Data X" } }) do
		check.eq(BossGen.level(r[1], r[2]), r[3], r[1]); check.eq(BossGen.sora(r[1], r[2]), r[4], r[1]); check.eq(BossGen.fight_label(r[1], r[2], "X"), r[5])
	end
	local a = BossGen.START.sephiroth
	check.eq(a[1] + a[2], 750, "DATA ard/hb01.ard"); check.eq(a[1] + BossGen.EDGE.sephiroth.self < 1165, true)
end)

-- Sephiroth plan Tasks 5, 6: his room
check.run("The Dark Depths' numbers: the two places of the start scene, his script's own places, how far everybody goes", function()
	local t = gen(); t.start = require("lib.startcam")()
	local s = assert(BossGen.def("sephiroth", t))
	-- DATA ard/us/hb01.ard b_60: he (-325, 1533), Sora (-325, 783); the middle (-200, 550)
	check.eq(s.start_at[1], 983); check.eq(s.start_at[2], -233); check.eq(s.start_at.x, -125)
	check.eq(table.concat(s.room_pos[16], " "), "-550 -600 1700"); check.eq(table.concat(s.room_pos[32], " "), "50 0 -200")
	local least = 1165
	check.eq(BossGen.EDGE.sephiroth.fighter, 90); check.eq(BossGen.EDGE.sephiroth.self, 150)
	check.eq(s.stop, least - 90); check.eq(s.stop_self, true); check.eq(BossGen.stop("sephiroth", 1525), least - 90, "without the edge: the largest circle that fits")
	check.eq(s.leap > math.sqrt(550 ^ 2 + 1700 ^ 2), true, "the meteors' place lies over the cliff"); check.eq(s.leap < 2500, true)
	check.eq(BossGen.CAMERA.sephiroth > 2500, true)
	for _, n in ipairs({ "axel", "roxas" }) do check.eq(BossGen.EDGE[n], nil); check.eq(BossGen.def(n, gen()).room_pos, nil) end
end)
