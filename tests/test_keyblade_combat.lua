-- keyblades task 7: sv_combat.lua under GMod stubs (no game): the held Keyblade's reach and Attack, read at the swing's
-- start; Valor's two hands (held + form slot); feature 0 = the Kingdom Key as on main; another melee weapon = not his Keyblade.
local check = require("lib.check")
local Units = require("kh2sora.core.units")
local M = require("kh2sora.core.movemath")

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, k) return V(a.x * k, a.y * k, a.z * k) end
VM.LengthSqr = function(a) return a.x ^ 2 + a.y ^ 2 + a.z ^ 2 end
VM.Normalize = function(a) local l = math.sqrt(a:LengthSqr()); a.x, a.y, a.z = a.x / l, a.y / l, a.z / l end

-- a straight blade: grip at 100 cm height, along KH +z (his front), one window 0..10 of group 1, power 100
local seg = {}
for g = 0, 12 do seg[g] = { 0, 100, 0, 0, 100, 100 } end
local function swing() return { a300 = { win = { { 0, 10, 7, 1, 100 } }, seg = seg }, a301 = { win = { { 0, 12, 7, 1, 100 } }, seg = seg } } end
local GEN = {
	["kh2sora/gen/blade.lua"] = swing(),
	["kh2sora/gen/valor_blade.lua"] = { r = swing(), l = swing() },
	["kh2sora/gen/kbreach.lua"] = { ["00"] = { [1] = { { -50, 10 } } }, ["30"] = { [1] = { { -150, 10 } } },
		m0 = { [1] = { { -250, 10 } } } }, -- made-up reaches: 50 / 150 / 250 cm in front
}
local cv = { kh2sora_feature_combat = "1", kh2sora_hp_scale = "5", kh2sora_debug_combat = "1", kh2sora_valor_keyblade = "30" }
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
local lastSrc
local on, held, slot, class = false, "00", nil, "weapon_kh2_keyblade"
_G.KH2Sora = {
	GenLoad = { read = function(_, rel) return GEN[rel], "server" end },
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	IsSora = function() return true end, IsDead = function() return false end, IsFriendly = function() return false end,
	DuelCanHit = function() return false end, ReactStart = function(...) lastSrc = select(7, ...); return "none" end,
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
local function newSwing() n = n + 1; return n end
local function step(sw, g0, g1, form, atk)
	local s = { atk = atk or "a300", swing = sw, gfr = g1, pos = V(0, 0, 0), yaw = 0, form = form }
	_G.KH2Sora.CombatStep(ply, g0 and { atk = atk or "a300", swing = sw, gfr = g0 } or {}, s)
	hooks.FinishMove(ply)
end
local function targets() near = { npc(50), npc(150), npc(250) }; logs = {} end
local function got() local o = {}; for i, e in ipairs(near) do o[i] = table.concat(e.dmg, "+") end; return table.concat(o, " ") end
local function last(pat) for i = #logs, 1, -1 do if logs[i]:find(pat) then return logs[i] end end return "" end

check.run("test_keyblade_combat_base", function()
	on, held = true, "m0"
	targets(); step(newSwing(), nil, 4)
	check.eq(got(), "  45", "Fenrir: 250 cm away, (2 + 7) x 5")
	check.eq(last("^HIT"):match(" kb=.*$"), " kb=m0 str=9")
	held = "00"
	targets(); step(newSwing(), nil, 4)
	check.eq(got(), "25  ", "Kingdom Key")
	held = "zz"
	targets(); step(newSwing(), nil, 4)
	check.eq(near[3].dmg[1], nil); check.eq(last("ERROR"), "", "a set no table knows: Params' spheres, no error")
end)

check.run("test_keyblade_combat_pick_mid_swing", function()
	on, held = true, "m0"
	local sw = newSwing()
	near, logs = {}, {}
	step(sw, nil, 2)
	held = "00"
	targets(); step(sw, 2, 4)
	check.eq(got(), "  45", "the running swing keeps Fenrir"); check.eq(last("^HIT"):match(" kb=.*$"), " kb=m0 str=9")
	targets(); step(newSwing(), nil, 4)
	check.eq(got(), "25  ", "the next one has the new Keyblade")
end)

check.run("test_keyblade_combat_valor", function()
	on, held, slot = true, "m0", "30"
	targets(); step(newSwing(), nil, 4, 1)
	check.eq(got(), " 60 60", "left 150 cm, right 250 cm; Attack 2 + 7 + 3 for both")
	slot = "00" -- review I4: a Kingdom Key in the slot
	targets(); step(newSwing(), nil, 4, 1)
	check.eq(got(), "60  60")
	slot = nil
end)

check.run("test_keyblade_combat_off", function()
	on, held = false, "m0"
	targets(); step(newSwing(), nil, 4)
	check.eq(got():find("45"), nil); check.eq(last("^HIT"):find(" kb="), nil, "main's HIT line")
	check.eq(near[3].dmg[1], nil)
	targets(); step(newSwing(), nil, 4, 1)
	check.eq(near[2].dmg[1], 40, "Valor: the slot's reach, Master's rule: the slot adds its Attack (Str 8)"); check.eq(near[3].dmg[1], nil, "no held reach left over")
end)

-- type1guard: the bracket sv_hurt.lua reads says whether this hit is an attack of Type 1 (no Guard stops it)
check.run("test_combat_bracket_type1", function()
	on, held = false, "00"
	local seen = {}
	local K = _G.KH2Sora
	K.CanHitPlayer, K.DuelHitBegin, K.DuelHitEnd = function() return true end, function() end, function() end
	local was = { K.CombatGen, K.FormGen, K.DuelCanHit }
	K.DuelCanHit = function() return true end
	for _, c in ipairs({ { 1, true }, { 0, nil }, { 2, nil } }) do
		for _, form in ipairs({ 0, 1 }) do
			local gen, other = { atkp = { [7] = { power = 100, react = 3, ks1 = 1, ks2 = 0, type = c[1] } } }, { atkp = { [7] = { power = 100, react = 3, ks1 = 1, ks2 = 0, type = 5 } } }
			K.CombatGen, K.FormGen = form == 0 and gen or other, { [1] = form == 1 and gen or other }
			local p = npc(50)
			p.IsPlayer = function() return true end
			p.Alive, p.Health = p.IsPlayer, function() return 100 end
			p.TakeDamageInfo = function() seen[#seen + 1] = K.GuardCombo end
			near, logs, seen = { p }, {}, {}
			step(newSwing(), nil, 4, form)
			check.eq(#seen > 0, true, "the hit reaches him, type " .. c[1] .. " form " .. form)
			for _, b in ipairs(seen) do check.eq(b.ent, p); check.eq(b.magic, c[2], "type " .. c[1] .. " form " .. form) end
			check.eq(K.GuardCombo, nil); check.eq(last("ERROR"), "")
		end
	end
	K.CombatGen, K.FormGen, K.DuelCanHit = was[1], was[2], was[3]
end)

-- repel work: the bracket carries the row's RefactSelf; a swing that met a block has connected (EXE sets +0x120 bit 25 first)
check.run("test_combat_blocked_connects", function()
	on, held = false, "00"
	local K = _G.KH2Sora
	local conn, seen = 0, nil
	local was = { K.CombatGen, K.DuelCanHit, K.CanHitPlayer, K.DuelHitBegin, K.DuelHitEnd, rawget(ply, "SetKS_connected"), rawget(ply, "GetKS_swing") }
	K.DuelCanHit, K.CanHitPlayer, K.DuelHitBegin, K.DuelHitEnd = function() return true end, function() return true end, function() end, function() end
	ply.SetKS_connected = function(_, v) if v then conn = conn + 1 end end
	for _, c in ipairs({ { 0, true, 1 }, { 2, true, 1 }, { 0, nil, 0 } }) do
		K.CombatGen = { atkp = { [7] = { power = 100, react = 3, ks1 = 1, ks2 = 0, type = 0, refself = c[1], refother = 0 } } }
		local p = npc(50)
		p.IsPlayer = function() return true end
		p.Alive, p.Health = p.IsPlayer, function() return 100 end
		p.TakeDamageInfo = function() seen = K.GuardCombo; seen.blocked, seen.met = "window", c[2] end
		near, logs, conn, seen = { p }, {}, 0, nil
		local sw = newSwing()
		ply.GetKS_swing = function() return sw end
		step(sw, nil, 4)
		check.eq(seen and seen.refself, c[1])
		check.eq(conn, c[3], "connected, met " .. tostring(c[2])); check.eq(last("ERROR"), "")
	end
	K.CombatGen, K.DuelCanHit, K.CanHitPlayer, K.DuelHitBegin, K.DuelHitEnd, ply.SetKS_connected, ply.GetKS_swing = unpack(was, 1, 7)
end)

check.run("test_keyblade_combat_melee", function()
	on, held, class = true, "m0", "weapon_crowbar"
	targets(); step(newSwing(), nil, 4)
	check.eq(near[3].dmg[1], nil, "a crowbar has no Fenrir reach"); check.eq(last("^HIT"):find(" kb="), nil)
	check.eq(last("ERROR"), "")
	class = "weapon_kh2_keyblade"
end)

-- limit: the throw (Strength) and the shots (atkp CriticalAdjust 1 = Magic) hit with the Keyblade he held when the motion began
check.run("test_keyblade_combat_limit_shots", function()
	local K = _G.KH2Sora
	K.FormGen = { [3] = { atkp = { [1866] = { power = 100, react = 0 }, [1862] = { power = 100, react = 0, stat = 1 } } } }
	K.HeldRow = function() return { mag = held == "m0" and 1 or 4 } end
	local function shot(id, sw)
		targets()
		K.LimitShotHit(ply, { ent = near[1], kind = "npc", atkp = id, swing = sw, pos = V(0, 0, 0), at = V(0, 0, 0), dir = V(1, 0, 0), yaw = 0 })
		return near[1].dmg[1]
	end
	on, held = true, "m0"
	local sw = newSwing()
	step(sw, nil, 2, 3)
	check.eq(shot(1866, sw), 45, "Fenrir: (2 + 7) x 5"); check.eq(last("^HIT"):match(" kb=.*$"), " kb=m0 str=9")
	held = "30"
	check.eq(shot(1866, sw), 45, "a pick in the air changes nothing"); check.eq(shot(1862, sw), 35, "Fenrir's Magic 1: (6 + 1) x 5")
	sw = newSwing(); step(sw, nil, 2, 3)
	check.eq(shot(1862, sw), 50, "the next one's: (6 + 4) x 5")
	on = false
	check.eq(shot(1862, newSwing()), 35, "feature 0: the Kingdom Key's")
	K.FormGen, K.HeldRow, held = nil, nil, "00"
end)

-- bladeend work: a catch is told the attack's end as the hits see it (Blade win.over), not the baked stop
check.run("test_combat_react_gets_the_window_end", function()
	on, held = false, "00"
	targets(); step(newSwing(), nil, 4)
	check.eq(lastSrc and lastSrc.stop, 10, "0..10: over at GFR 10")
	lastSrc = nil
	targets(); step(newSwing(), nil, 4, nil, "a301")
	check.eq(lastSrc and lastSrc.stop, 13, "0..12 of a 12 GFR motion (an open end): its last GFR is in")
end)

-- a body window (Explosion's) has no `over`: its stop is the first GFR out already (core/bodyvol.lua)
check.run("test_combat_react_body_window_end", function()
	on, held = false, "00"
	local K = _G.KH2Sora
	K.BodyVol.set_data({ motion = { a315 = { win = { { 0, 9, 911, 19 } } } }, shape = { [19] = { { row = 1, shape = 3, bone = 16384, pos = { 0, 100, 0 }, ph = 0, r = 80, h = 0 } } } },
		{ [911] = { power = 100, react = 4, type = 1 } })
	cv.kh2sora_feature_abilities_b, lastSrc = "1", nil
	targets(); step(newSwing(), nil, 4, nil, "a315")
	check.eq(last("^HIT") ~= "", true, "hit"); check.eq(lastSrc and lastSrc.stop, 9)
	cv.kh2sora_feature_abilities_b = nil
	K.BodyVol.set_data(nil)
end)
