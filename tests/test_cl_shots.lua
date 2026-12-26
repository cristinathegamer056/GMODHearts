-- cl_shots.lua under small GMod stubs (wisdom task 9): each drawn shot starts once, a Sora first seen mid-swing sends no burst, the ends,
-- the recorded elements through KH2Sora.FX.code or the plain glow, the Quick Run effect by level. Made-up tables (no KH2 data).
local check = require("lib.check")
local Params = require("kh2sora.core.params")
local Units = require("kh2sora.core.units")

local V
local VM = { __index = function(_, k) if k == "isv" then return true end end }
V = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
local cv, logs, hooks, now, players, cands, sprites, wallX
local code, ended, sounds
local function world()
	cv = { kh2sora_feature_drive = 1, kh2sora_feature_wisdom = 1, kh2sora_debug_fx = 1, kh2sora_wisdom_level = 7, kh2sora_valor_level = 1,
		kh2sora_master_level = 1 }
	logs, hooks, now, players, cands, sprites, wallX, code, ended, sounds = {}, {}, 10, {}, {}, 0, nil, {}, {}, {}
	_G.CLIENT, _G.SERVER, _G.SOLID_BSP, _G.SOLID_VPHYSICS, _G.MASK_SOLID = true, false, 1, 6, 1
	_G.Vector, _G.Color = V, function() return {} end
	_G.GetConVar = function(n) return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetInt = function() return cv[n] or 0 end } end
	_G.hook = { Add = function(e, _, f) hooks[e] = f end }
	_G.IsValid = function(e) return e ~= nil and e.valid ~= false end
	_G.UnPredictedCurTime = function() return now end
	_G.util = { TraceLine = function(t)
		local a, b = t.start, t.endpos
		if not wallX or b.x < wallX then return { Hit = false } end
		if a.x >= wallX then return { Hit = true, StartSolid = true, HitPos = a } end
		local k = (wallX - a.x) / (b.x - a.x)
		return { Hit = true, HitPos = V(wallX, a.y + (b.y - a.y) * k, a.z + (b.z - a.z) * k) }
	end }
	_G.player = { GetAll = function() return players end }
	_G.Material = function() return {} end
	_G.render = { SetMaterial = function() end, DrawSprite = function() sprites = sprites + 1 end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.KH2Sora = {
		Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
		IsSora = function() return true end, IsDead = function(e) return e.dead == true end, DrawYaw = function() return 0 end,
		Anim = function(p) p.asked = (p.asked or 0) + 1; return p.pick end,
		TargetCands = function() return cands, {} end,
		FormGen = { [2] = { motion = { a300 = { shots = { { 10, 25 }, { 20, 26 }, { 30, 27 } }, tip = { [10] = { 0, 100, 50 } } } } } },
		Sound = { play_effect = function(_, e, f) sounds[#sounds + 1] = e .. ":" .. tostring(f) end },
	}
	dofile("addon/kh2sora/lua/kh2sora/sh_mapask.lua")
	dofile("addon/kh2sora/lua/kh2sora/cl_shots.lua")
end
local function sora(id)
	local p = { valid = true, form = 2, pick = { base = "a300", mode = "attack", frame = 0, mseq = 1, form = 2 } }
	p.EntIndex = function() return id end
	p.IsDormant = function() return p.dorm == true end
	p.Alive = function() return not p.dead end
	p.GetPos = function() return V(0, 0, 0) end
	p.GetKS_form = function() return p.form end
	p.GetLockTarget = function() return p.lock end
	players[#players + 1] = p
	return p
end
local function frames(n, p, rate) -- n frames at 60 / s, the motion running with them
	for _ = 1, n do
		now = now + 1 / 60
		if p then p.pick.frame = p.pick.frame + (rate or 1) end
		hooks.Think()
		hooks.PostDrawTranslucentRenderables(false, false)
	end
end
local function count(pat)
	local n = 0
	for _, l in ipairs(logs) do if l:find(pat) then n = n + 1 end end
	return n
end
local function fx()
	KH2Sora.FX = {
		code = function(_, what, at) code[#code + 1] = { what = what, at = at }; return 1 end,
		code_end = function(_, tag) ended[#ended + 1] = tag end,
	}
end

check.run("each_shot_once_in_order", function()
	world()
	local p = sora(1)
	hooks.Think()
	frames(35, p)
	check.eq(count("SHOTDRAW spawn"), 3)
	check.eq(count("el=25 fx=0"), 1); check.eq(count("el=27 fx=0"), 1)
	check.eq(count("FX no wisdom effects"), 1, "said once")
	check.eq(true, sprites > 0, "the plain glow")
	p.pick.frame = 12; frames(20, p)
	check.eq(count("SHOTDRAW spawn"), 3, "a correction back over them sends none again")
	p.pick = { base = "a300", mode = "attack", frame = 0, mseq = 2, form = 2 }; frames(12, p)
	check.eq(count("SHOTDRAW spawn"), 4, "the next swing does")
end)

check.run("first_seen_mid_swing", function()
	world()
	local p = sora(1)
	p.pick.frame = 15
	hooks.Think(); check.eq(count("SHOTDRAW spawn"), 0)
	frames(20, p); check.eq(count("SHOTDRAW spawn"), 2, "only the ones still to come")
	world(); p = sora(1); hooks.Think()
	p.dorm = true; frames(25, p); p.dorm = false
	frames(10, p); check.eq(count("SHOTDRAW spawn"), 1, "back in view at 26")
end)

check.run("life_and_flight", function()
	world()
	local p = sora(1)
	p.pick.frame = 9; p.pick.mseq = 5
	hooks.Think(); p.pick.frame = 10; hooks.Think()
	local b = KH2Sora.ShotsDrawn()[1]
	check.eq(true, b ~= nil)
	check.near(b.pos.y, 100, 1e-6); check.near(b.pos.z, 50, 1e-6)
	p.pick = { base = "idle", mode = "idle", frame = 0, mseq = 6, form = 2 }
	frames(5); check.eq(b.age, 5); check.eq(true, b.pos.z > 50 + 5 * Params.shotSpeed0.value)
	frames(Params.shotLife.value + Params.shotFade.value)
	check.eq(#KH2Sora.ShotsDrawn(), 0); check.eq(count("why=life"), 1); check.eq(#sounds, 0, "no burst")
end)

check.run("hit_wall_gone", function()
	local function one(set)
		world(); fx()
		local p = sora(1); p.pick.frame = 10
		p.pick.frame = 1; hooks.Think(); p.pick.frame = 10
		if set then set(p) end
		hooks.Think()
		p.pick = { base = "idle", mode = "idle", frame = 0, mseq = 6, form = 2 }
		return p
	end
	one(function() cands = { { x = 0, y = 80, z = 300, r = 40, h = 80, alive = true } } end)
	frames(20)
	check.eq(count("why=hit"), 1); check.eq(code[1].what, "shot"); check.eq(code[2].what, "end0"); check.eq(#ended, 1)
	check.eq(sounds[1], "shot21:2"); check.eq(count("FX no wisdom"), 0); check.eq(sprites, 0, "KH2's own effect, no glow")
	check.eq(code[1].at(), nil, "its follower says gone")
	one(function() cands = { { x = 0, y = 80, z = 300, r = 40, h = 80, alive = false } } end)
	frames(40); check.eq(count("why=life"), 1, "a dead one stops nothing")
	one(function() wallX = Units.khcm_to_u(200) end)
	frames(20); check.eq(count("why=wall"), 1); check.eq(code[2].what, "end0")
	local p = one(); p.form = 0
	frames(2); check.eq(count("why=gone"), 1, "he reverted"); check.eq(#code, 1, "no burst")
	one(function() wallX = Units.khcm_to_u(20) end) -- the tip is behind a wall
	check.eq(count("why=wall"), 1); check.eq(#KH2Sora.ShotsDrawn(), 0)
end)

check.run("Twilight Town: another player's bullets end at KH2's attack wall, those of one without this ground fly on", function()
	for _, plain in ipairs({ false, true }) do
		world()
		KH2Sora.MapGround({ valid = true, kh2sora_townground = true })
		KH2Sora.TownWalls = function(set) return set == "attack" or nil end
		local x = Units.khcm_to_u(200)
		KH2Sora.TownRay = function(_, a, b) if a.x < x and b.x >= x then return (x - a.x) / (b.x - a.x), "w", -1, 0, 0 end end
		util.TraceLine = function(t) return { Hit = false, StartSolid = false, Fraction = 1, HitPos = t.endpos } end
		VM.__sub, VM.__add = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end, function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
		VM.__mul = function(a, k) return V(a.x * k, a.y * k, a.z * k) end
		local p = sora(1) p.kh2sora_townplain = plain or nil
		p.pick.frame = 1; hooks.Think(); p.pick.frame = 10; hooks.Think(); frames(20)
		local n = 0 for _, l in ipairs(logs) do if l:find("why=wall", 1, true) then n = n + 1 end end
		check.eq(n > 0, not plain, plain and "plain" or "has it")
	end
end)

check.run("targets_follow", function()
	world()
	local p, t = sora(1), { valid = true }
	t.WorldSpaceCenter = function() return V(Units.khcm_to_u(300), Units.khcm_to_u(600), Units.khcm_to_u(100)) end
	p.pick.frame = 1; p.lock = t; hooks.Think(); p.pick.frame = 10; hooks.Think()
	local b = KH2Sora.ShotsDrawn()[1]
	frames(10); check.eq(true, math.abs(b.dir.x) > 0.2, "turned toward him")
	t.dead = true; local d = b.dir.x; frames(3); check.near(b.dir.x, d, 1e-9, "straight on once he is dead")
end)

check.run("three_soras_apart", function()
	world()
	local a, b, c = sora(1), sora(2), sora(3)
	c.form = 1; c.pick.form = 1
	hooks.Think()
	for _ = 1, 12 do a.pick.frame = a.pick.frame + 1; b.pick.frame = b.pick.frame + 2; frames(1) end
	check.eq(count("spawn ply=1"), 1); check.eq(count("spawn ply=2"), 2); check.eq(count("spawn ply=3"), 0, "Valor does not shoot")
end)

check.run("quick_run", function()
	local function run(form, lv)
		world(); fx(); cv.kh2sora_wisdom_level = lv
		local p = sora(1); p.form = form
		p.pick = { base = "qrun", mode = "qrun", frame = 0, mseq = 1, form = form ~= 0 and form or nil }
		hooks.Think(); frames(5, p); check.eq(#sounds, 0); frames(60, p)
		return code[1] and code[1].what or nil, sounds[1]
	end
	local e, s = run(2, 7); check.eq(e, "qrun4"); check.eq(s, "qrun:2"); check.eq(#sounds, 1)
	e, s = run(2, 1); check.eq(e, nil, "LV1 has none"); check.eq(s, nil)
	e, s = run(0, 7); check.eq(e, "qrun3"); check.eq(s, "qrun:nil")
end)

check.run("off_costs_nothing", function()
	world()
	local p = sora(1)
	hooks.Think(); frames(12, p); check.eq(#KH2Sora.ShotsDrawn(), 1)
	cv.kh2sora_feature_wisdom = 0; p.asked = 0
	frames(10, p); check.eq(#KH2Sora.ShotsDrawn(), 0); check.eq(p.asked, 0)
	cv.kh2sora_feature_wisdom = 1; frames(1, p)
	check.eq(count("SHOTDRAW spawn"), 2 - 1, "on again mid-swing: no burst")
end)
