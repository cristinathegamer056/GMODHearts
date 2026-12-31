-- Engine calls of the groups target / attack / btlobj / enemy / sheet / damage / teamwork / strike / limit
-- (core/bdxcall/battle.lua) on a BossObj in a BossFight. Meanings from the PC exe (sets 1, 2, 6, 10;
-- our notes section 5). Made-up tables, no KH2 data.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math")
require("kh2sora.core.bdxcall.obj")
local Battle = require("kh2sora.core.bdxcall.battle")
local BossObj = require("kh2sora.core.bossobj")
local BossFight = require("kh2sora.core.bossfight")

local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke
local EPS = 1e-5
local W = BdxVM.WORK
local PI = 3.1415927410125732

local NAMES = {}
for set, ids in pairs(BdxVM.CALLS) do for id, d in pairs(ids) do NAMES[d.name] = { set, id } end end

local OBJ, PL, T, V, U = W + 0x400, W + 0x500, W + 0x600, W + 0x700, W + 0x710

local function tables()
	local hp = {}
	for i = 1, 32 do hp[i] = 0 end
	hp[1] = 1000
	return {
		enmp = { [213] = { level = 0, hp = hp, w44 = 0, w46 = 0, elem = { 100, 50, 100, 100, 100, 100, 100 } } },
		lv = { [49] = { 100, 10, 20, 30, 40 } },
	}
end

local function setup(ids, dist)
	local vm = BdxVM.new(BdxVM.load(string.rep("\0", 64)), {})
	local o = BossObj.new({})
	poke(vm, OBJ + 4, o.handle)
	local pos = {}
	for i, id in ipairs(ids) do pos[id] = { dist[i], 0, 0 } end
	local fight = BossFight.new({ boss = o, fighters = ids, level = 49, rng = 1, tables = tables(),
		pos = function(id) local p = pos[id]; if p then return p[1], p[2], p[3] end end })
	local ctx = { boss = o, world = {}, fight = fight }
	return vm, o, fight, ctx, pos
end
local function call(vm, ctx, name, args)
	local sid = assert(NAMES[name], name)
	local r = assert(BdxCall.get(sid[1], sid[2]), "not registered: " .. name)
	return r.fn(vm, args, ctx, { tag = "t" }) or {}
end
local function setv(vm, a, x, y, z, w)
	poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w or 0))
end
local function getv(vm, a) return b2f(peek(vm, a)), b2f(peek(vm, a + 4)), b2f(peek(vm, a + 8)), b2f(peek(vm, a + 12)) end

check.run("the groups are registered with their EXE tags", function()
	local want = { target = 13, attack = 18, btlobj = 4, enemy = 6, sheet = 4, damage = 6, sysobj = 1, teamwork = 1, strike = 1, limit = 1 } -- (sheet, damage, sysobj: 1, 2 and 1 of them for Data Saix, Xigbar and Larxene: tests/test_bdxcall_org.lua)
	local got = {}
	for _, d in ipairs(Battle.DEFS) do
		local r = BdxCall.get(d[1], d[2])
		got[r.group] = (got[r.group] or 0) + 1
		check.eq(r.tag:find(check.EXE) ~= nil, true, "tag of " .. d[1] .. "," .. d[2])
	end
	for g, n in pairs(want) do check.eq(got[g], n, g) end
end)

check.run("target_search answers the fighter rule 7 picks; target_pos is where that one is", function()
	local vm, o, fight, ctx = setup({ 1, 2 }, { 500, 200 })
	call(vm, ctx, "trap_target_search", { T, OBJ, 0 })
	check.eq(peek(vm, T), BossFight.handle(fight, 2), "the nearest")
	check.eq(peek(vm, T + 12), 0, "kind kept")
	local a = call(vm, ctx, "trap_target_pos", { T })[1]
	local x, y, z, w = getv(vm, a)
	check.near(x, 200, EPS); check.near(w, 1, EPS, "w 1")
	check.eq(call(vm, ctx, "trap_target_is_exist", { T })[1], 1)
	setv(vm, V, 0, 0, 0, 0)
	check.near(b2f(call(vm, ctx, "trap_target_dist", { T, V })[1]), 200, EPS, "plain distance")
end)

check.run("fighter gone is never a target", function()
	local vm, o, fight, ctx, pos = setup({ 1, 2, 3 }, { 100, 500, 900 })
	local t = call(vm, ctx, "trap_btlobj_target", { OBJ })[1]
	check.eq(peek(vm, t), BossFight.handle(fight, 1), "first: the nearest")
	local dup = call(vm, ctx, "trap_target_dup", { t })[1]
	BossFight.out(fight, 1, "left") -- the player left the server
	check.eq(call(vm, ctx, "trap_target_is_exist", { dup })[1], 0, "an old copy: not existing")
	local x = getv(vm, call(vm, ctx, "trap_target_pos", { dup })[1])
	check.near(x, 0, EPS, "a gone target's position is 0 (KH2's answer), not the player")
	local h1 = BossFight.handle(fight, 1)
	check.eq(call(vm, ctx, "trap_sysobj_is_exist", { h1 })[1], 0, "sysobj_is_exist")
	for now = 1, 100 do
		fight.now = now
		t = call(vm, ctx, "trap_btlobj_target", { OBJ })[1]
		check.eq(peek(vm, t) ~= h1, true, "the boss's own target moved on")
		check.eq(call(vm, ctx, "trap_sysobj_player", {})[1] ~= h1, true, "sysobj_player")
		call(vm, ctx, "trap_target_search", { T, OBJ, 2 })
		check.eq(peek(vm, T) ~= h1, true, "a search")
	end
	pos[2] = nil -- an entity gone before `out` was called
	BossFight.out(fight, 3, "model")
	fight.now = 101
	t = call(vm, ctx, "trap_btlobj_target", { OBJ })[1]
	check.eq(call(vm, ctx, "trap_target_is_exist", { t })[1], 0, "nobody left")
	check.eq(call(vm, ctx, "trap_sysobj_player", {})[1], 0, "no player")
	poke(vm, PL + 4, h1)
	local atk = call(vm, ctx, "trap_attack_new", { OBJ, 1851, -1, 0 })[1]
	call(vm, ctx, "trap_attack_strike", { atk, PL, 0, 0 })
	check.eq(#fight.strikes, 0, "a strike on a gone fighter does nothing")
	check.eq(BossFight.attack_hit(fight, fight.attacks[atk], 1, "hit"), nil, "a hit on him is refused")
	check.eq(call(vm, ctx, "trap_attack_is_hit", { atk })[1], 0)
end)

check.run("target_set_obj, target_clear, target_searcher_search_obj, target_free", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	poke(vm, PL + 4, BossFight.handle(fight, 1))
	call(vm, ctx, "trap_target_set_obj", { T, PL })
	check.eq(peek(vm, T), BossFight.handle(fight, 1)); check.eq(peek(vm, T + 12), -1, "kind -1")
	call(vm, ctx, "trap_target_clear", { T })
	check.eq(peek(vm, T), 0); check.eq(call(vm, ctx, "trap_target_is_exist", { T })[1], 0)
	setv(vm, V, 0, 0, 0, 0)
	call(vm, ctx, "trap_target_searcher_search_obj", { T, PL, V })
	check.eq(peek(vm, T), BossFight.handle(fight, 1), "the fighter's part 0")
	local d1 = call(vm, ctx, "trap_target_dup", { T })[1]
	call(vm, ctx, "trap_target_free", { d1 })
	check.eq(call(vm, ctx, "trap_target_dup", { T })[1], d1, "the freed record is reused")
end)

check.run("attack record: atkp row, shape, owner; hits reported by the glue", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	local atk = call(vm, ctx, "trap_attack_new", { OBJ, 1930, -1, 0 })[1]
	local r = fight.attacks[atk]
	check.eq(r.atkp_row, 1930); check.eq(r.owner, o.handle); check.eq(r.bone, nil)
	check.eq(call(vm, ctx, "trap_attack_get_param_id", { atk })[1], 1930)
	call(vm, ctx, "trap_attack_set_radius", { atk, f2b(100), f2b(700) })
	check.near(r.shape.r, 100, EPS); check.near(r.shape.r2, 700, EPS)
	call(vm, ctx, "trap_attack_set_radius", { atk, f2b(50), f2b(0) })
	check.near(r.shape.r2, 50, EPS, "r2 <= 0 -> r")
	setv(vm, V, 10, 0, 0, 1)
	call(vm, ctx, "trap_attack_set_pos", { atk, V })
	check.near(r.shape.from[1], 10, EPS, "first time: from = pos")
	setv(vm, V, 20, 0, 0, 1)
	call(vm, ctx, "trap_attack_set_pos", { atk, V })
	check.near(r.shape.from[1], 10, EPS, "sweep from the last position")
	check.eq(bit.band(r.flags, 4), 4, "moved more than 2 x frametime")
	call(vm, ctx, "trap_attack_set_time", { atk, f2b(13), f2b(100), f2b(300) })
	check.near(r.shape.time.frames, 13, EPS); check.near(r.shape.time.r_to, 300, EPS)
	setv(vm, U, 0, 0, 50, 1)
	call(vm, ctx, "trap_attack_set_line", { atk, V, U })
	check.eq(r.shape.line, true); check.near(r.shape.from[3], 50, EPS)
	call(vm, ctx, "trap_attack_set_hit_callback", { atk, 4250, 7 })
	check.eq(call(vm, ctx, "trap_attack_is_hit", { atk })[1], 0)
	local cb = BossFight.attack_hit(fight, r, 1, "hit")
	check.eq(cb.entry, 4250, "the callback for the glue")
	check.eq(call(vm, ctx, "trap_attack_is_hit", { atk })[1], 1)
	check.eq(call(vm, ctx, "trap_attack_is_hit_bg", { atk })[1], 0)
	BossFight.attack_hit(fight, r, 1, "reflect")
	check.eq(call(vm, ctx, "trap_attack_is_reflect", { atk })[1], 1)
	check.eq(call(vm, ctx, "trap_attack_reflecter", { atk })[1], BossFight.handle(fight, 1))
	check.eq(#BossFight.attacks_live(fight), 1)
	call(vm, ctx, "trap_attack_free", { atk })
	check.eq(#BossFight.attacks_live(fight), 0, "freed")
	BossFight.attacks_sweep(fight)
	check.eq(fight.attacks[atk], nil, "dropped after the frame")
end)

check.run("attack_new and target_search are re-pick boundaries; btlobj_target holds the pick", function()
	local vm, o, fight, ctx = setup({ 1, 2 }, { 100, 500 })
	BossFight.hit_boss(fight, 2, 1, 0)
	local t = call(vm, ctx, "trap_btlobj_target", { OBJ })[1]
	local r0 = fight.rolls
	for now = 1, 50 do fight.now = now; call(vm, ctx, "trap_btlobj_target", { OBJ }) end
	check.eq(fight.rolls, r0, "frames alone never roll")
	call(vm, ctx, "trap_attack_new", { OBJ, 1851, -1, 0 })
	call(vm, ctx, "trap_sysobj_player", {})
	check.eq(fight.rolls, r0 + 1, "a new pick before the attack")
	call(vm, ctx, "trap_target_search", { T, OBJ, 0 })
	check.eq(fight.rolls, r0 + 2, "an explicit search")
end)

check.run("a saved handle of an out fighter no longer resolves (obj calls)", function()
	local vm, o, fight, ctx = setup({ 1, 2 }, { 100, 500 })
	local fake = BossObj.new({ handle = BossFight.handle(fight, 1) })
	fake.motion.slot = 5
	fake.pos.x = 77
	ctx.world.obj = function(h) if h == fake.handle then return fake end end
	check.eq(call(vm, ctx, "trap_sysobj_motion_id", { fake.handle })[1], 5, "in: resolves")
	poke(vm, PL + 4, fake.handle)
	check.eq(getv(vm, call(vm, ctx, "trap_obj_pos", { PL })[1]), 77, "in: his position")
	BossFight.out(fight, 1, "left")
	check.eq(call(vm, ctx, "trap_sysobj_motion_id", { fake.handle })[1], 0, "out: nothing")
	local x = getv(vm, call(vm, ctx, "trap_obj_pos", { PL })[1])
	check.eq(x, 0, "obj_pos of his record: no object")
end)

check.run("attack_strike: an event on that fighter", function()
	local vm, o, fight, ctx = setup({ 1, 2 }, { 300, 400 })
	poke(vm, PL + 4, BossFight.handle(fight, 2))
	local atk = call(vm, ctx, "trap_attack_new", { OBJ, 1839, -1, 0 })[1]
	call(vm, ctx, "trap_attack_strike", { atk, PL, 0, 0 })
	check.eq(#fight.strikes, 1); check.eq(fight.strikes[1].who, 2); check.eq(fight.strikes[1].atk.atkp_row, 1839)
end)

check.run("attack_get_reflect_vector points from the attack back to the boss", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	o.def.target_height = 0
	local atk = call(vm, ctx, "trap_attack_new", { OBJ, 1851, -1, 0 })[1]
	setv(vm, V, 0, 0, 400, 1)
	call(vm, ctx, "trap_attack_set_pos", { atk, V })
	BossFight.attack_hit(fight, fight.attacks[atk], 1, "reflect")
	local x, y, z = getv(vm, call(vm, ctx, "trap_attack_get_reflect_vector", { atk })[1])
	check.near(x, 0, EPS); check.near(z, -1, EPS, "toward the boss at 0")
end)

check.run("btlobj_set_sheet / obj_sheet / sheet_hp_rate / sheet_set_element_rate", function()
	local vm, o, fight, ctx = setup({ 1, 2 }, { 300, 400 })
	call(vm, ctx, "trap_btlobj_set_sheet", { OBJ, 213, 0 })
	local s = call(vm, ctx, "trap_obj_sheet", { OBJ })[1]
	check.eq(s, BossFight.SHEET)
	check.eq(peek(vm, s + 4), 1650, "x 1.65 for 2")
	check.near(b2f(call(vm, ctx, "trap_sheet_hp_rate", { s, 0 })[1]), 1, EPS)
	BossFight.hit_boss(fight, 1, 165, 0)
	check.near(b2f(call(vm, ctx, "trap_sheet_hp_rate", { s, 0 })[1]), 0.9, EPS)
	check.eq(bit.band(bit.rshift(peek(vm, s + 0x1A8), 8), 0xFF), 50, "element 1 from the row")
	call(vm, ctx, "trap_sheet_set_element_rate", { s, 1, 150 })
	check.eq(bit.band(bit.rshift(peek(vm, s + 0x1A8), 8), 0xFF), 75, "ceil(50 x 150 / 100)")
	check.eq(bit.band(peek(vm, s + 0x1A8), 0xFF), 100, "element 0 untouched")
end)

check.run("enemy_set_karma_limit / enemy_is_no_control / btlobj_is_reflect_motion", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	call(vm, ctx, "trap_enemy_set_karma_limit", { OBJ, f2b(85) }) -- Data Roxas' value (DATA B_EX390.bdx)
	check.near(fight.karma_limit, 85, EPS)
	check.eq(call(vm, ctx, "trap_enemy_is_no_control", { OBJ })[1], 0)
	o.motion.no_control = true
	check.eq(call(vm, ctx, "trap_enemy_is_no_control", { OBJ })[1], 1)
	o.motion.slot = 145
	check.eq(call(vm, ctx, "trap_btlobj_is_reflect_motion", { OBJ })[1], 1)
	o.motion.slot = 151
	check.eq(call(vm, ctx, "trap_btlobj_is_reflect_motion", { OBJ })[1], 0)
end)

check.run("damage_is_reaction groups the reaction kind", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	local want = { [0] = 0, [1] = 0, [2] = 1, [3] = 1, [4] = 1, [5] = 1, [12] = 0, [14] = 1 }
	for k, v in pairs(want) do
		local d = Battle.damage_rec(vm, k)
		check.eq(call(vm, ctx, "trap_damage_is_reaction", { d })[1], v, "kind " .. k)
	end
end)

check.run("damage_attack_param_id: the hit's attack row, each record its own (EXE)", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	local function id(d) return call(vm, ctx, "trap_damage_attack_param_id", { d })[1] end
	local A2 = Battle.DMG + Battle.DMG_STEP
	local d1, d2 = Battle.damage_rec(vm, 17, Battle.DMG, nil, nil, 2034), Battle.damage_rec(vm, 3, A2, nil, true, 40000)
	check.eq(id(d1), 2034); check.eq(id(d2), 40000, "a u16")
	check.eq(call(vm, ctx, "trap_damage_is_reaction", { d1 })[1], 1); check.eq(call(vm, ctx, "trap_damage_is_reaction", { d2 })[1], 0, "immune")
	check.eq(bit.band(peek(vm, peek(vm, d1 + 0x20)), 0xFFFF), 0)
	check.eq(id(Battle.damage_rec(vm, 3, Battle.DMG)), 0, "a hit without a row; the last one's number is gone"); check.eq(id(d2), 40000)
	check.eq(id(0), 0, "no record")
end)

check.run("teamwork_alloc: one block per id, the second ask marks it", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	local a = call(vm, ctx, "trap_teamwork_alloc", { 5, 8 })[1]
	check.eq(bit.band(peek(vm, a), 0xFF), 0)
	local b = call(vm, ctx, "trap_teamwork_alloc", { 5, 8 })[1]
	check.eq(b, a); check.eq(bit.band(peek(vm, a), 0xFF), 1)
	check.eq(call(vm, ctx, "trap_teamwork_alloc", { 6, 8 })[1] ~= a, true, "another id, another block")
end)

check.run("strike_raid_calc_xyzrot: along +z with up +y turns pi about x; u is rewritten", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	setv(vm, V, 0, 0, 5, 0); setv(vm, U, 0, 3, 0, 0)
	local a = call(vm, ctx, "trap_strike_raid_calc_xyzrot", { V, U })[1]
	local x, y, z = getv(vm, a)
	check.near(x, PI, EPS); check.near(y, 0, EPS); check.near(z, 0, EPS)
	local ux, uy, uz = getv(vm, U)
	check.near(ux, 0, EPS); check.near(uy, 1, EPS, "v x row0"); check.near(uz, 0, EPS)
	local vx, vy, vz = getv(vm, V)
	check.near(vz, 5, EPS, "v itself untouched")
end)

check.run("limit_effect_start: an event, an effect handle", function()
	local vm, o, fight, ctx = setup({ 1 }, { 300 })
	check.eq(call(vm, ctx, "trap_limit_effect_start", { o.handle, 39, 0 })[1], 0, "no element table")
	o.def.fx = { el = { [39] = { loop = true, total = 32 } } } -- plan 5 Task 2: the boss's own table (GUESS, D-BOSS-9)
	local h = call(vm, ctx, "trap_limit_effect_start", { o.handle, 39, 0 })[1]
	check.eq(h ~= 0, true)
	check.eq(o.events[#o.events][1], "fx_limit"); check.eq(o.events[#o.events][2], 39)
end)

-- Data Axel plan Task 7
check.run("sheet_hp(sheet, i): row i's HP now (EXE); sheet 0: 0", function()
	local vm, _, fight, ctx = setup({ 1 }, { 500 })
	call(vm, ctx, "trap_btlobj_set_sheet", { OBJ, 213, 0 })
	local s = fight.sheet_addr
	check.eq(call(vm, ctx, "trap_sheet_hp", { s, 0 })[1], peek(vm, s))
	poke(vm, s, 77); poke(vm, s + 4, 100); poke(vm, s + 24, 5)
	check.eq(call(vm, ctx, "trap_sheet_hp", { s, 0 })[1], 77, "not the most he can have")
	check.eq(call(vm, ctx, "trap_sheet_hp", { s, 2 })[1], 5, "12 bytes a row")
	poke(vm, 0, 999)
	check.eq(call(vm, ctx, "trap_sheet_hp", { 0, 0 })[1], 0)
end)

check.run("enemy_is_damage_motion: motion slot 10 to 39 (EXE)", function()
	local vm, o, _, ctx = setup({ 1 }, { 500 })
	for slot, want in pairs({ [-1] = 0, [9] = 0, [10] = 1, [39] = 1, [40] = 0, [140] = 0 }) do
		o.motion.slot = slot
		check.eq(call(vm, ctx, "trap_enemy_is_damage_motion", { OBJ })[1], want, "slot " .. slot)
	end
	check.eq(call(vm, ctx, "trap_enemy_is_damage_motion", { W + 0x900 })[1], 0, "nobody")
end)
