-- abilities_c: sv_combat.lua under GMod stubs (no game): stage C's body volumes land (once; Magnet Burst's pull without damage, as a
-- catch), the sword's copy of those windows does not, Retaliating Slash repeats without airfinish, and with the feature 0 nothing of
-- it changes a hit. Scaffold = test_keyblade_combat.lua.
local check = require("lib.check")
local Units = require("kh2sora.core.units")
local M = require("kh2sora.core.movemath")
local ref = require("fixtures.bodyvol_ref")

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, k) return V(a.x * k, a.y * k, a.z * k) end
VM.LengthSqr = function(a) return a.x ^ 2 + a.y ^ 2 + a.z ^ 2 end
VM.Normalize = function(a) local l = math.sqrt(a:LengthSqr()); a.x, a.y, a.z = a.x / l, a.y / l, a.z / l end

-- a straight blade: grip at 100 cm height, along KH +z
local seg = {}
for g = 0, 90 do seg[g] = { 0, 100, 0, 0, 100, 100 } end
local GEN = {
	["kh2sora/gen/blade.lua"] = {
		a320 = { win = { { 20, 28, 1581, 3, 100 } }, seg = seg }, -- the body's window in the sword's list (sorabake FBODY)
		a346 = { win = { { 64, 70, 1903, 3, 150 }, { 20, 56, 1901, 23, 25 } }, seg = seg },
		a321 = { win = { { 2, 22, 1582, 2, 100 }, { 36, 50, 1583, 2, 65 } }, seg = seg },
		a342 = { win = { { 12, 22, 963, 2, 50 }, { 23, 30, 963, 2, 50, 1 }, { 36, 44, 967, 2, 100 } }, seg = seg }, -- DATA W_EX010.mset slot 772
		a313 = { win = { { 9, 20, 968, 2, 100 }, { 20, 33, 975, 2, 100, 1 } }, seg = seg }, -- DATA slot 656
		a300 = { win = { { 0, 10, 7, 1, 100 } }, seg = seg },
		a301 = { win = { { 0, 10, 7, 2, 100 }, { 10, 30, 8, 2, 100 } }, seg = seg }, -- two windows that touch, one part
		a302 = { win = { { 0, 10, 7, 2, 100 }, { 11, 30, 8, 2, 100 } }, seg = seg },
	},
	["kh2sora/gen/bodyvol.lua"] = ref.gen,
	["kh2sora/gen/kbreach.lua"] = { ["00"] = { [1] = { { -50, 10 } }, [2] = { { -50, 60 } }, [3] = { { -100, 140 }, { -240, 140 } } } },
}
local cv = { kh2sora_feature_combat = "1", kh2sora_hp_scale = "5", kh2sora_debug_combat = "1", kh2sora_feature_abilities_c = "1" }
local hooks, logs, near = {}, {}, {}
_G.SERVER, _G.CLIENT = true, false
_G.engine = { TickCount = function() return 0 end, TickInterval = function() return 1 / 66 end } -- Master's catch clock
_G.CurTime, _G.SysTime = function() return 0 end, function() return 0 end
_G.Vector, _G.IsValid, _G.DMG_CLUB, _G.MOVETYPE_VPHYSICS = V, function(e) return e ~= nil and e ~= false end, 128, 6
_G.hook = { Add = function(ev, _, fn) hooks[ev] = fn end }
_G.cvars = { AddChangeCallback = function() end }
_G.player = { GetAll = function() return {} end }
_G.ents = { FindInSphere = function() return near end }
_G.CreateConVar = function(n) return _G.GetConVar(n) end
_G.GetConVar = function(n)
	return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cv[n]) or 0 end,
		GetString = function() return cv[n] or "" end, GetInt = function() return tonumber(cv[n]) or 0 end }
end
_G.DamageInfo = function()
	return setmetatable({}, { __index = function(_, k)
		return function(s, v) rawset(s, k, v) end
	end })
end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local on, held, slot, class = true, "00", nil, "weapon_kh2_keyblade"
local atkp = {}
for k, v in pairs(ref.atkp) do atkp[k] = v end
atkp[7] = { power = 100, react = 0, ks1 = 0, ks2 = 0 }
atkp[8] = { power = 100, react = 0, ks1 = 0, ks2 = 0, revenge = 24 }
atkp[1582] = { power = 100, react = 4, ks1 = 20, ks2 = 5, interval = 10, subs = { { power = 100, react = 4, ks1 = 20, ks2 = 5, interval = 10 },
	{ power = 25, react = 4, ks1 = 5, ks2 = 5, interval = 0 } } } -- (DATA 00battle: the second row has none)
atkp[963], atkp[967] = { power = 50, react = 4, ks1 = 3, ks2 = 8 }, { power = 100, react = 3, ks1 = 200, ks2 = 0 }
atkp[968] = { power = 100, react = 3, ks1 = 350, ks2 = 0 }
atkp[975] = { power = 100, react = 3, ks1 = 125, ks2 = 0, subs = { { power = 100, react = 3, ks1 = 125, ks2 = 0 }, { power = 25, react = 3, ks1 = 75, ks2 = 0 } } }
atkp[1583] = { power = 65, react = 3, ks1 = 125, ks2 = 0 }
local plans = {}
_G.KH2Sora = {
	CombatGen = { atkp = atkp },
	GenLoad = { read = function(_, rel) return GEN[rel], "server" end },
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	IsSora = function() return true end, IsDead = function() return false end, IsFriendly = function() return false end,
	DuelCanHit = function() return false end, ReactStart = function(_, _, _, plan, _, _, src) plans[#plans + 1] = { plan and plan.kind or "none", src.stop }; return "none" end,
	WeaponKind = function() return class ~= "weapon_kh2_keyblade" and "melee" or "keyblade" end,
	WeaponInfo = function() return {} end,
	KbOn = function() return on end, HeldKeyblade = function() return held end,
	HeldSlot = function(_, form) if form == 1 then return slot end end,
}
dofile("addon/kh2sora/lua/kh2sora/sv_combat.lua")

local wep = { GetClass = function() return class end, GetModel = function() return "" end, EmitSound = function() end }
local ply = { GetKS_swing = function() return 1 end, SetKS_connected = function() end, GetActiveWeapon = function() return wep end,
	GetWeapon = function() return wep end, LagCompensation = function() end, UserID = function() return 1 end,
	GetPos = function() return V(0, 0, 0) end, EntIndex = function() return 1 end }
-- an NPC d cm in front of him (a box of +-3 u)
local function npc(d)
	local x, y, z = M.to_gmod({ x = 0, y = 100, z = d })
	local c = V(x, y, z)
	local e = { c = c, dmg = {} }
	local function no() return false end
	e.GetOwner, e.GetParent, e.IsPlayer, e.IsNextBot, e.IsWorld = no, no, no, no, no
	e.IsNPC = function() return true end
	e.GetMoveType = function() return 3 end
	e.SetLagCompensated, e.EmitSound = no, no
	e.EntIndex = function() return 100 + d end
	e.WorldSpaceAABB = function() return c - V(3, 3, 3), c + V(3, 3, 3) end
	e.WorldSpaceCenter = function() return c end
	e.TakeDamageInfo = function(s, i) s.dmg[#s.dmg + 1] = rawget(i, "SetDamage") end
	return setmetatable(e, { __tostring = function() return "npc" .. d end })
end
local n = 0
local function play(atk, last, form)
	n = n + 1
	logs, plans = {}, {}
	local prev = {}
	for g = 0, last, 2 do
		local s = { atk = atk, swing = n, gfr = g, pos = V(0, 0, 0), yaw = 0, form = form }
		_G.KH2Sora.CombatStep(ply, prev, s)
		hooks.FinishMove(ply)
		prev = s
	end
end
local function hits()
	local o = {}
	for _, l in ipairs(logs) do
		local a = l:match("^HIT .-atkp=(%d+)")
		if a then o[#o + 1] = a .. (l:match(" g=(%d+)") and "@" .. l:match(" g=(%d+)") or "") end
	end
	return table.concat(o, " ")
end

check.run("abilc_magnet_burst", function()
	near = { npc(50) }
	play("a346", 90)
	check.eq(hits(), "1900@16 1901@20 1903@64", "each once; nothing from the sword's copy of 1901 / 1903")
	check.eq(near[1].dmg[1], 0, "the pull deals nothing")
	check.eq(plans[1][1], "catch"); check.eq(plans[1][2], 56, "held while its window is open")
	check.eq(plans[2][1], "blow"); check.eq(plans[3][1], "blow")
	near = { npc(600) }
	play("a346", 90)
	check.eq(hits(), "1900@16", "600 cm: the pull only (a still target)")
end)
check.run("abilc_counterguard_once", function()
	near = { npc(50) }
	play("a320", 56)
	check.eq(hits(), "1581@20")
end)
check.run("abilc_retaliating_repeats", function() -- atkp 1582 Interval 10, then 1583
	near = { npc(50) }
	play("a321", 72)
	check.eq(hits(), "1582@2 1582@12 1583@36")
	check.eq(#near[1].dmg, 3); check.eq(near[1].dmg[1] > near[1].dmg[2], true, "the second uses SubId 1 (25)")
end)
check.run("abilc_horizontal_three", function() -- KH2's range trigger 33: the same blow once more in between (50, 50, 100)
	for _, af in ipairs({ "0", "1" }) do
		cv.kh2sora_feature_airfinish = af
		near = { npc(50) }; play("a342", 60)
		check.eq((hits():gsub("@%d+", "")), "963 963 967", "feature " .. af)
		local d = near[1].dmg
		check.eq(d[1], d[2]); check.eq(d[3] > d[2], true, "the third swing is the strong one")
	end
	cv.kh2sora_feature_airfinish = nil
end)
check.run("abilc_slide_dash_spin", function() -- its spin goes on with the lunge's hit group: SubId 1 (25), alone 100 first
	cv.kh2sora_feature_airfinish = "1"
	near = { npc(50) }; play("a313", 48)
	check.eq((hits():gsub("@%d+", "")), "968 975 975", "the windows touch: twice, a frame apart")
	local d = near[1].dmg
	check.eq(d[2] < d[1], true); check.eq(d[2], d[3])
	local full, e = d[1], npc(50)
	near = {}
	n = n + 1; logs = {}
	local prev = {}
	for g = 0, 48, 2 do -- he comes into reach only at the spin
		if g >= 20 then near = { e } end
		local s = { atk = "a313", swing = n, gfr = g, pos = V(0, 0, 0), yaw = 0 }
		_G.KH2Sora.CombatStep(ply, prev, s); hooks.FinishMove(ply); prev = s
	end
	check.eq(e.dmg[1], full); check.eq(e.dmg[2] < full, true)
	cv.kh2sora_feature_airfinish = nil
end)
-- KH2 makes two attacks of a window that starts where the last one of its part ends (core/rehit.lua twins)
local function twice()
	near = { npc(50) }; play("a301", 48)
	check.eq((hits():gsub("@%d+", "")), "7 8 8", "two windows that touch: the second lands twice"); check.eq(#near[1].dmg, 3)
	near = { npc(50) }; play("a302", 48); check.eq((hits():gsub("@%d+", "")), "7 8", "a frame between them: once")
end
check.run("abilc_twin_window", twice)
check.run("abilc_twin_window_repeats", function() cv.kh2sora_feature_airfinish = "1"; twice(); cv.kh2sora_feature_airfinish = nil end)
check.run("abilc_twin_window_player", function() -- a hit player is safe from another attack for 30 GFR (EXE)
	local p = npc(50); p.IsPlayer = function() return true end; p.UserID = function() return 2 end
	p.Alive = function() return true end; p.InVehicle = function() return false end
	local keep = { KH2Sora.CanHitPlayer, KH2Sora.DuelHitBegin, KH2Sora.DuelHitEnd }
	KH2Sora.CanHitPlayer, KH2Sora.DuelHitBegin, KH2Sora.DuelHitEnd = function() return true end, function() end, function() end
	KH2Sora.DuelCanHit = function() return true end
	near = { p }; play("a301", 48); check.eq((hits():gsub("@%d+", "")), "7 8")
	KH2Sora.CanHitPlayer, KH2Sora.DuelHitBegin, KH2Sora.DuelHitEnd = keep[1], keep[2], keep[3]
	KH2Sora.DuelCanHit = function() return false end
end)
check.run("abilc_twin_window_prop", function() -- GMod's own things: once, with and without the repeat hits
	for _, af in ipairs({ "0", "1" }) do
		cv.kh2sora_feature_airfinish = af
		local p = npc(50)
		p.IsNPC, p.GetMoveType, p.GetPhysicsObject = function() return false end, function() return MOVETYPE_VPHYSICS end, function() return {} end
		near = { p }; play("a301", 48); check.eq((hits():gsub("@%d+", "")), "7 8", "a loose prop, " .. af)
	end
	cv.kh2sora_feature_airfinish = nil
end)
check.run("abilc_twin_window_crowbar", function()
	class = "weapon_crowbar"
	for _, af in ipairs({ "0", "1" }) do
		cv.kh2sora_feature_airfinish = af
		near = { npc(50) }; play("a301", 48); check.eq((hits():gsub("@%d+", "")), "7 8", af)
	end
	class, cv.kh2sora_feature_airfinish = "weapon_kh2_keyblade", nil
end)
check.run("abilc_twin_window_boss", function() -- the boss counts damage and karma twice, as KH2 (EXE)
	local b, got = npc(50), {}
	b.kh2sora_boss = true
	KH2Sora.BossCanHit = function() return true end
	KH2Sora.BossTakeHit = function(_, _, row) got[#got + 1] = (row.power or 0) .. "/" .. (row.revenge or 0) end
	near = { b }; play("a301", 48)
	check.eq(table.concat(got, " "), "100/0 100/24 100/24")
	KH2Sora.BossCanHit, KH2Sora.BossTakeHit = nil, nil
end)
check.run("abilc_boss_away", function() -- EXE: nobody looks at him while his script has him out of reach, so no hit is used up
	local b, got, away = npc(50), {}, true
	b.kh2sora_boss = true
	KH2Sora.BossCanHit = function() return true end
	KH2Sora.BossAway = function() return away end
	KH2Sora.BossTakeHit = function(_, _, row) if away then return true end got[#got + 1] = row.power end
	near = { b }
	n = n + 1
	local prev = {}
	for g = 0, 72, 2 do
		away = g < 8
		local s = { atk = "a321", swing = n, gfr = g, pos = V(0, 0, 0), yaw = 0 }
		KH2Sora.CombatStep(ply, prev, s); hooks.FinishMove(ply); prev = s
	end
	check.eq(table.concat(got, " "), "100 25 65", "back at GFR 8: all three still there")
	KH2Sora.BossCanHit, KH2Sora.BossTakeHit, KH2Sora.BossAway = nil, nil, nil
end)
check.run("abilc_slash_made_up", function() -- D-GC-11 (ours): a spin hit he was out of reach for lands with the slam; never more than the three
	local function go(from, till)
		local b, got, away = npc(50), {}, false
		b.kh2sora_boss = true
		KH2Sora.BossCanHit = function() return true end
		KH2Sora.BossAway = function() return away end
		KH2Sora.BossTakeHit = function(_, _, row) got[#got + 1] = row.power end
		near = { b }
		n = n + 1
		local prev = {}
		for g = 0, 72, 2 do
			away = g >= from and g < till
			local s = { atk = "a321", swing = n, gfr = g, pos = V(0, 0, 0), yaw = 0 }
			KH2Sora.CombatStep(ply, prev, s); hooks.FinishMove(ply); prev = s
		end
		KH2Sora.BossCanHit, KH2Sora.BossTakeHit, KH2Sora.BossAway = nil, nil, nil
		table.sort(got)
		return table.concat(got, " ")
	end
	check.eq(go(99, 99), "25 65 100", "there all the time: the three, no fourth")
	check.eq(go(4, 38), "25 65 100", "away for the second turn: the slam brings it")
	check.eq(go(0, 36), "25 65 100", "away for the whole spin")
	check.eq(go(4, 60), "100", "away to the end: nothing out of the air")
end)
check.run("abilc_off", function()
	cv.kh2sora_feature_abilities_c = "0"
	near = { npc(50) }
	play("a300", 48)
	check.eq(hits(), "7", "a normal swing: main's once-per-window path")
	cv.kh2sora_feature_abilities_b = "1"
	play("a346", 90)
	check.eq(hits():find("1900"), nil, "stage B alone opens none of stage C's volumes")
	cv.kh2sora_feature_abilities_b, cv.kh2sora_feature_abilities_c = "0", "1"
	play("a300", 48)
	check.eq(hits(), "7", "on: a normal swing is the same")
end)
