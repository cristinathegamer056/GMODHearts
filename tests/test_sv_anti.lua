-- Anti task 5: sv_anti.lua + sv_drive.lua under small GMod stubs (no game): the roll inside the Drive request, points per player,
-- refunds, the refusal without Anti's body / tables, heal block, x1.5, weapon holster, feature 0 = no trace.
local check = require("lib.check")

-- ---------------------------------------------------------------- stubs
local hooks, callbacks = {}, {}
local cv = {}
local function defaults()
	cv = { kh2sora_feature_drive = 1, kh2sora_feature_anti = 1, kh2sora_feature_master = 1, kh2sora_valor_level = 1, kh2sora_master_level = 1,
		kh2sora_drive_max = 9, kh2sora_debug_move = 0, kh2sora_hp_scale = 5 }
end
defaults()
local logs, players, now = {}, {}, 100
local files, globals = {}, {}
_G.SERVER, _G.NULL = true, { valid = false }
_G.util = { AddNetworkString = function() end }
_G.net = { Receive = function() end }
_G.concommand = { Add = function() end }
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.cvars = { AddChangeCallback = function(n, fn) callbacks[n] = fn end }
_G.GetConVar = function(n)
	return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetInt = function() return cv[n] or 0 end, GetFloat = function() return cv[n] or 0 end }
end
_G.GetGlobalBool = function(n, d) if globals[n] == nil then return d end return globals[n] end
_G.IsValid = function(e) return e ~= nil and e.valid ~= false end
_G.RealTime = function() return now end
local sysNow = 12.5
_G.SysTime = function() return sysNow end
_G.engine = { TickInterval = function() return 1 / 60 end }
_G.player = { GetAll = function() return players end }
_G.file = { Exists = function(p) return files[p] == true end }
_G.ents = { FindByClass = function() return {} end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.KH2Sora = {
	IsSora = function(e) return e ~= nil and e.sora == true end,
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	DriveState = function() return { grounded = true, free = true, cmd = true } end,
	FormData = {},
}
local BODY = "models/kh2sora/anti_body.mdl"
local function build(on) -- this server's Anti build: tables, blades, body
	KH2Sora.FormData = { [1] = true, [4] = true, [6] = on or nil }
	KH2Sora.BodyVolData = { [6] = on }
	files[BODY] = on
end

local KB = "weapon_kh2_keyblade"
local function wep(class) return { valid = true, GetClass = function() return class end } end
local function newPly(id, weps)
	local v = { DriveSeq = 0, DriveReq = 0, DrivePts = 0, FormLeft = 0, FormTotal = 0, KS_drive_done = 0, KS_bmode = 1, KS_form = 0 }
	local p = { valid = true, sora = true, id = id, hp = 50, maxhp = 100, v = v, alive = true, weps = {}, active = NULL, sets = 0 }
	for k in pairs(v) do
		p["Get" .. k] = function(s) return s.v[k] end
		p["Set" .. k] = function(s, x) s.v[k] = x end
	end
	for _, c in ipairs(weps or { KB }) do p.weps[c] = wep(c); p.active = p.weps[c] end
	p.IsPlayer = function() return true end
	p.EntIndex = function(s) return s.id end
	p.Health = function(s) return s.hp end
	p.SetHealth = function(s, h) s.hp = h; s.sets = s.sets + 1 end
	p.armor = 0
	p.Armor = function(s) return s.armor end
	p.SetArmor = function(s, a) s.armor = a end
	p.GetMaxHealth = function(s) return s.maxhp end
	p.Alive = function(s) return s.alive end
	p.HasWeapon = function(s, c) return s.weps[c] ~= nil end
	p.GetActiveWeapon = function(s) return s.active end
	p.SetActiveWeapon = function(s, w) s.active = w end
	p.SelectWeapon = function(s, c) -- as the engine: the switch hook may refuse it
		local w = s.weps[c]
		if w and w ~= s.active and not hooks["PlayerSwitchWeapon/kh2sora_anti"](s, s.active, w) then s.active = w end
	end
	return p
end

require("kh2sora.sv_drive")
require("kh2sora.sv_anti")
local Forms = require("kh2sora.core.forms")

local function clear() for i = #logs, 1, -1 do logs[i] = nil end end
local function count(pat)
	local n = 0
	for _, l in ipairs(logs) do if l:find(pat) then n = n + 1 end end
	return n
end
local function has(pat) return count(pat) > 0 end
local function tick() for _, n in ipairs({ "kh2sora_drive", "kh2sora_anti" }) do hooks["Tick/" .. n]() end end
local function take(p, ev, form) -- the Loco step that takes the queue head
	p.v.KS_drive_done, p.v.KS_form = p.v.DriveSeq, form or 0
	KH2Sora.DriveStep(p, { ev = ev, drive_done = p.v.DriveSeq, form = form or 0 }, 7)
end
local function request(p, form) now = now + 2; return KH2Sora.DriveRequest(p, 1, form, "net") end
local function enterAnti(p) -- a forced Anti, through the request and the step
	KH2Sora.DriveFill(p, 450); KH2Sora.AntiForce(p, true)
	check.eq(request(p, 1), true); check.eq(p.v.DriveReq, 6, "rolled Anti")
	take(p, { drive_start = 6 }); take(p, { form_enter = 6 }, 6)
end
local function revert(p) take(p, { revert = "queue" }) end
local function start(...)
	defaults(); build(true); clear()
	players = { ... }
	return ...
end

-- ---------------------------------------------------------------- tests
check.run("sv_anti_feature_off_no_trace", function()
	local p = start(newPly(1)); cv.kh2sora_feature_anti = 0
	KH2Sora.DriveFill(p, 450); KH2Sora.AntiForce(p, true); clear()
	check.eq(request(p, 1), true)
	check.eq(p.v.DriveReq, 1); check.eq(p.v.DrivePts, 150, "main's spend"); check.eq(KH2Sora.AntiPts(p), 0, "no point counted")
	check.eq(logs[1], "DRIVE req ply=1 form=valor ok=1 why=- pts=150", "main's line"); check.eq(#logs, 1)
	take(p, { drive_start = 1 }); take(p, { form_enter = 1 }, 1); p.hp = 300; tick()
	check.eq(p.hp, 300); check.eq(count("ANTI"), 0)
end)

check.run("sv_anti_points_count", function()
	local p = start(newPly(2))
	for i = 0, 2 do
		KH2Sora.DriveFill(p, 900); clear()
		check.eq(request(p, i == 1 and 4 or 1), true)
		check.eq(has("^ANTI roll ply=2 form=%a+ pts=" .. i .. " chance=0 r=%d+ battle=1 %-> %a+ pts=" .. (i + 1) .. " nodata=0$"), true, logs[1])
		check.eq(p.v.DriveReq ~= 6, true, "chance 0")
		take(p, { drive_start = 1 }); take(p, { form_enter = p.v.DriveReq }, p.v.DriveReq); revert(p)
	end
	check.eq(KH2Sora.AntiPts(p), 3)
	-- a refused request never rolls
	KH2Sora.DriveFill(p, 0); clear()
	check.eq(select(2, request(p, 1)), "bars"); check.eq(KH2Sora.AntiPts(p), 3); check.eq(count("ANTI"), 0)
	check.eq(select(2, request(p, 6)), "nomenu", "Anti itself is never taken from a client")
end)

check.run("sv_anti_odds_at_ten_points", function()
	local p = start(newPly(3)); local n = 0
	for _ = 1, 4000 do
		KH2Sora.AntiSetPts(p, 10); KH2Sora.DriveFill(p, 900); clear(); request(p, 1)
		if p.v.DriveReq == 6 then n = n + 1; check.eq(KH2Sora.AntiPts(p), 5) else check.eq(KH2Sora.AntiPts(p), 11) end
		take(p, { drive_refused = "air" })
	end
	check.eq(n > 880 and n < 1120, true, "about 25 %: " .. n .. " of 4000")
end)

check.run("sv_anti_forced_takes_all", function()
	local p = start(newPly(4)); enterAnti(p)
	check.eq(p.v.DrivePts, 0, "the whole gauge (9 bars asked, 4 and a half held)")
	check.eq(has("ANTI roll ply=4 form=valor pts=0 chance=100 r=%d+ battle=1 %-> anti pts=0 nodata=0"), true)
	check.eq(has("DRIVE req ply=4 form=valor ok=1 why=%- pts=0 to=anti"), true)
	check.eq(has("DRIVE enter ply=4 form=anti lv=1 left=3600 hp=100"), true)
	check.eq(has("ANTI enter ply=4 hp=100 holster=%-"), true)
	-- force is used up by one roll
	revert(p); KH2Sora.DriveFill(p, 900); clear(); request(p, 1)
	check.eq(has("chance=0"), true); check.eq(p.v.DriveReq, 1)
end)

check.run("sv_anti_no_battle", function()
	local p = start(newPly(5)); p.v.KS_bmode = 0
	KH2Sora.DriveFill(p, 450); KH2Sora.AntiForce(p, true); request(p, 1)
	check.eq(p.v.DriveReq, 1); check.eq(p.v.DrivePts, 150, "the chosen form's cost"); check.eq(KH2Sora.AntiPts(p), 1)
end)

-- the conductor's rule: never into a form this server cannot draw or move
check.run("sv_anti_refused_without_body_or_tables", function()
	for _, miss in ipairs({ "body", "tables", "blade", "all" }) do
		local p = start(newPly(6))
		if miss == "body" or miss == "all" then files[BODY] = nil end
		if miss == "tables" or miss == "all" then KH2Sora.FormData[6] = nil end
		if miss == "blade" or miss == "all" then KH2Sora.BodyVolData = {} end
		check.eq(KH2Sora.AntiReady(), false, miss)
		KH2Sora.AntiSetPts(p, 10); KH2Sora.AntiForce(p, true); KH2Sora.DriveFill(p, 450); clear()
		check.eq(request(p, 1), true, miss)
		check.eq(p.v.DriveReq, 1, miss .. ": the chosen form"); check.eq(p.v.DrivePts, 150); check.eq(KH2Sora.AntiPts(p), 11, "+1, no -6")
		check.eq(has("%-> valor pts=11 nodata=1"), true, logs[1])
	end
	build(true); check.eq(KH2Sora.AntiReady(), true)
end)

check.run("sv_anti_refused_step_gives_all_back", function()
	local p = start(newPly(7)); KH2Sora.AntiSetPts(p, 9)
	KH2Sora.DriveFill(p, 450); KH2Sora.AntiForce(p, true); request(p, 1)
	check.eq(p.v.DriveReq, 6); check.eq(KH2Sora.AntiPts(p), 4)
	take(p, { drive_refused = "air" })
	check.eq(p.v.DrivePts, 450, "part bar too"); check.eq(KH2Sora.AntiPts(p), 9, "a Drive that never was never rolled")
	-- dropped from the queue (death before the step)
	KH2Sora.AntiForce(p, true); request(p, 1); check.eq(p.v.DrivePts, 0)
	KH2Sora.DriveReset(p, "death"); check.eq(p.v.DrivePts, 450); check.eq(KH2Sora.AntiPts(p), 9)
	-- taken, then death in the drive-in: the spend and the points stay
	KH2Sora.AntiForce(p, true); request(p, 1); take(p, { drive_start = 6 })
	KH2Sora.DriveReset(p, "death"); check.eq(p.v.DrivePts, 0); check.eq(KH2Sora.AntiPts(p), 4)
	-- an old roll is never given back twice, nor after the feature went off
	KH2Sora.DriveFill(p, 900); cv.kh2sora_feature_anti = 0; request(p, 1); take(p, { drive_refused = "air" })
	check.eq(KH2Sora.AntiPts(p), 4)
end)

check.run("sv_anti_heal_block", function()
	local p = start(newPly(8)); enterAnti(p); tick()
	check.eq(p.hp, 100, "the form's own full HP stands")
	check.eq(KH2Sora.InAnti(p), true)
	p.hp = 60; tick(); clear()
	p.hp = 85; tick()
	check.eq(p.hp, 60, "put back"); check.eq(count("^ANTI heal ply=8 from=85 to=60$"), 1)
	local n = p.sets; tick(); tick(); check.eq(p.sets, n, "nothing to do, nothing set"); check.eq(count("ANTI heal"), 1)
	for _ = 1, 40 do p.hp = 61; tick(); check.eq(p.hp, 60, "a charger: put back every tick") end
	check.eq(count("ANTI heal"), 1, "one line a second")
	sysNow = sysNow + 1; p.hp = 61; tick(); check.eq(count("ANTI heal"), 2); sysNow = 12.5
	revert(p); p.hp = 90; tick()
	check.eq(KH2Sora.InAnti(p), false); check.eq(p.hp, 90, "after the Revert he heals"); check.eq(has("ANTI exit ply=8 weapon=%-"), true)
end)

-- user 2026-12-15: Anti blocks healing only, suit chargers keep working
check.run("sv_anti_armour_free", function()
	local p = start(newPly(14)); enterAnti(p); p.hp = 60; tick(); clear()
	for a = 10, 100, 10 do p:SetArmor(a); tick(); check.eq(p:Armor(), a, "charged") end
	check.eq(p.hp, 60); check.eq(#logs, 0, "nothing blocked, no line")
	p:SetArmor(50); p.hp = 90; tick() -- a pickup that gives both
	check.eq(p.hp, 60, "the health part is put back"); check.eq(p:Armor(), 50, "the armour part stays")
	local d = { GetDamage = function() return 20 end, SetDamage = function(_, x) check.eq(x, 30) end, GetInflictor = function() return NULL end }
	KH2Sora.AntiDamage(p, d); check.eq(p:Armor(), 50)
	revert(p); tick(); check.eq(p:Armor(), 50)
end)

-- user 2026-12-15: the form gauge rules follow the Drive switch, there is no switch of their own
check.run("sv_anti_form_gauge_follows_drive", function()
	for _, anti in ipairs({ 0, 1 }) do
		local p = start(newPly(15)); cv.kh2sora_feature_anti = anti
		KH2Sora.DriveFill(p, 900); request(p, 1); take(p, { drive_start = 1 }); take(p, { form_enter = 1 }, 1)
		local left = p.v.FormLeft
		KH2Sora.DriveHit(p, 4, 1); check.eq(p.v.FormLeft, left - 12, "a hit costs time in Valor")
		KH2Sora.OrbTake(p, false); check.eq(p.v.FormLeft, left, "an orb gives it back")
	end
	local p = start(newPly(16)); enterAnti(p)
	KH2Sora.DriveHit(p, 4, 1); check.eq(p.v.FormLeft, 3588); KH2Sora.OrbTake(p, false); check.eq(p.v.FormLeft, 3576, "Anti: an orb costs")
	for _, f in ipairs({ "autorun/kh2sora_init", "kh2sora/sv_drive", "kh2sora/sv_anti", "kh2sora/core/drive", "kh2sora/core/forms" }) do
		local h = assert(io.open("addon/kh2sora/lua/" .. f .. ".lua", "rb")); local src = h:read("*a"); h:close()
		check.eq(src:find("feature_formgauge", 1, true), nil, f)
	end
end)

local function dmg(n, class)
	local d = { n = n }
	d.GetDamage = function(s) return s.n end
	d.SetDamage = function(s, x) s.n = x end
	d.GetInflictor = function() return class and wep(class) or NULL end
	return d
end

check.run("sv_anti_damage", function()
	local p = start(newPly(9)); local d = dmg(20)
	KH2Sora.AntiDamage(p, d); check.eq(d.n, 20, "base Sora")
	enterAnti(p)
	d = dmg(20); KH2Sora.AntiDamage(p, d); check.eq(d.n, 30)
	d = dmg(35, KB); KH2Sora.AntiDamage(p, d); check.eq(d.n, 50, "a Keyblade hit: 7 KH2 points -> 10")
	d = dmg(35, "weapon_crowbar"); KH2Sora.AntiDamage(p, d); check.eq(d.n, 52)
	local npc = { valid = true, sora = false }
	d = dmg(20); KH2Sora.AntiDamage(npc, d); check.eq(d.n, 20, "an NPC")
	-- a heal and a hit in one tick do not add up
	p.hp = 50; tick(); p.hp = 80
	KH2Sora.AntiDamage(p, dmg(10)); check.eq(p.hp, 50, "the heal is gone before the hit lands")
end)

check.run("sv_anti_weapon_holster", function()
	local p = start(newPly(10, { KB, "weapon_smg1" })); enterAnti(p)
	check.eq(p.active:GetClass(), KB); check.eq(has("ANTI enter ply=10 hp=100 holster=weapon_smg1"), true)
	p:SelectWeapon("weapon_smg1"); check.eq(p.active:GetClass(), KB, "no GMod weapon in Anti")
	revert(p); tick()
	check.eq(p.active:GetClass(), "weapon_smg1", "back"); check.eq(has("ANTI exit ply=10 weapon=weapon_smg1"), true)
	p:SelectWeapon(KB); tick(); check.eq(p.active:GetClass(), KB, "given back once, not held")
	-- lost meanwhile
	p:SelectWeapon("weapon_smg1"); enterAnti(p); p.weps.weapon_smg1 = nil; revert(p); tick()
	check.eq(p.active:GetClass(), KB)
	-- no Keyblade (combat off): empty hands, then his weapon
	local q = start(newPly(11, { "weapon_smg1" })); enterAnti(q)
	check.eq(q.active, NULL); revert(q); tick(); check.eq(q.active:GetClass(), "weapon_smg1")
end)

check.run("sv_anti_ends_by_death_off_become", function()
	local p = start(newPly(12, { KB, "weapon_smg1" })); KH2Sora.AntiSetPts(p, 9); enterAnti(p)
	p.alive, p.hp = false, 0; KH2Sora.DriveReset(p, "death"); tick()
	p.weps = { weapon_smg1 = wep("weapon_smg1"), [KB] = wep(KB) }; p.active = p.weps[KB]; p.alive, p.hp, p.v.KS_form = true, 100, 0
	tick()
	check.eq(p.hp, 100, "respawned whole"); check.eq(p.active:GetClass(), KB, "no old weapon forced on the new life")
	check.eq(KH2Sora.AntiPts(p), 4, "points kept through death")
	-- respawned without dying: KS_form is 0 before the gauge knows
	enterAnti(p); p.hp = 10; tick(); p.v.KS_form, p.hp = 0, 100; tick(); check.eq(p.hp, 100)
	take(p, {}, 0)
	-- the feature goes off in Anti: the step ends it, the weapon comes back
	p:SelectWeapon("weapon_smg1"); enterAnti(p); cv.kh2sora_feature_anti = 0
	take(p, { revert = "off" }); tick(); check.eq(p.active:GetClass(), "weapon_smg1"); cv.kh2sora_feature_anti = 1
	-- become 0 and back: gauge gone, points kept
	enterAnti(p); local pts = KH2Sora.AntiPts(p); KH2Sora.AntiSetPts(p, 8)
	KH2Sora.DriveReset(p, "off"); p.sora = false; tick(); check.eq(p.active:GetClass(), "weapon_smg1")
	check.eq(pts <= 8 and KH2Sora.AntiPts(p), 8)
end)

check.run("sv_anti_revert_rules", function()
	local p = start(newPly(13)); enterAnti(p); now = now + 2
	local seq = p.v.DriveSeq
	check.eq(select(2, KH2Sora.DriveRequest(p, 2, 0, "net")), "anti"); check.eq(p.v.DriveSeq, seq)
	p.v.KS_bmode = 0; check.eq(KH2Sora.DriveRequest(p, 2, 0, "net"), true); revert(p)
	-- the empty gauge ends it in battle too; an orb drains it
	p.v.KS_bmode = 1; enterAnti(p); KH2Sora.DriveFormLeft(p, 20); clear()
	KH2Sora.OrbTake(p, false)
	check.eq(p.v.FormLeft, 8); check.eq(has("ORB take ply=13 big=0 %-12 GFR left=8"), true, logs[1])
	for _ = 1, 9 do tick() end
	check.eq(p.v.DriveReq, 0); revert(p); check.eq(has("DRIVE revert ply=13 why=empty"), true)
end)

-- 3+ players, a late joiner, a disconnect in the middle
check.run("sv_anti_many_players", function()
	local a, b, c = start(newPly(21, { KB, "weapon_smg1" }), newPly(22), newPly(23))
	KH2Sora.AntiSetPts(a, 3); KH2Sora.AntiSetPts(b, 7); enterAnti(a)
	KH2Sora.DriveFill(c, 900); request(c, 1)
	check.eq(KH2Sora.AntiPts(a), 0); check.eq(KH2Sora.AntiPts(b), 7, "untouched"); check.eq(KH2Sora.AntiPts(c), 1)
	check.eq(c.v.DriveReq, 1, "the force was a's alone")
	b.hp = 99; tick(); b.hp = 100; tick(); check.eq(b.hp, 100, "only Anti cannot heal")
	local late = newPly(24); players[4] = late
	check.eq(KH2Sora.AntiPts(late), 0); tick()
	hooks["PlayerDisconnected/kh2sora_drive"](a); hooks["PlayerDisconnected/kh2sora_anti"](a)
	players = { b, c, late }; clear(); tick(); tick()
	check.eq(#logs, 0); check.eq(KH2Sora.AntiPts(a), 0)
	enterAnti(late); check.eq(late.v.DriveReq, 6)
end)

check.run("sv_anti_no_client_roll", function()
	local h = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local src = h:read("*a"); h:close()
	check.eq(src:find('AddCSLuaFile("kh2sora/core/anti.lua")', 1, true), nil, "the roll is not sent to clients")
	check.eq(src:find('AddCSLuaFile("kh2sora/sv_anti.lua")', 1, true), nil)
	check.eq(src:find('include("kh2sora/sv_anti.lua")', 1, true) ~= nil, true)
	check.eq(src:find('CreateConVar("kh2sora_feature_anti", "1", FCVAR_REPLICATED', 1, true) ~= nil, true, "on from the start (user 2026-12-16)")
	for _, f in ipairs({ "sh_move", "cl_drive", "cl_cmenu", "cl_input", "core/loco", "core/drive" }) do
		local g = assert(io.open("addon/kh2sora/lua/kh2sora/" .. f .. ".lua", "rb")); local s = g:read("*a"); g:close()
		check.eq(s:find("core/anti", 1, true), nil, f)
	end
end)

check.run("D-BOSS-71: Anti ends in a beaten boss's end scene, where no weapon changes hands: his comes back after it", function()
	local p = start(newPly(71, { KB, "weapon_x" }))
	enterAnti(p); check.eq(p.active, p.weps[KB])
	local on, real = true, hooks["PlayerSwitchWeapon/kh2sora_anti"]
	KH2Sora.BossScene = function() return on and 200 or nil end
	hooks["PlayerSwitchWeapon/kh2sora_anti"] = function(...) return on or real(...) end
	revert(p); tick(); tick(); check.eq(p.active, p.weps[KB])
	on = false; tick(); check.eq(p.active, p.weps.weapon_x)
	hooks["PlayerSwitchWeapon/kh2sora_anti"], KH2Sora.BossScene = real, nil
end)

-- ---------------------------------------------------------------- Anti Form in the Drive list (decided, 2026-12-26)
local function wish(p, v) -- his own setting, as the engine hands it over
	p.info, p.nw, p.said = v, {}, 0
	p.GetInfo = function(s, n) check.eq(n, "kh2sora_anti_pick"); return s.info or "" end
	p.SetNW2Bool = function(s, k, x) s.nw[k] = x; s.said = s.said + 1 end
	return p
end
local function self(p) return p.nw.kh2sora_antiself == true end
local function revertAsk(p) now = now + 2; return KH2Sora.DriveRequest(p, 2, 0, "net") end
local function pickAnti(p)
	check.eq(request(p, 6), true, "picked"); check.eq(p.v.DriveReq, 6)
	take(p, { drive_start = 6 }); take(p, { form_enter = 6 }, 6)
end

check.run("sv_antipick: 3 bars, no roll, no Anti point given or taken, the forced roll stays for the next one; as long as any Anti Form", function()
	local p = wish(start(newPly(31)), "1"); cv.kh2sora_feature_antipick = 1
	KH2Sora.AntiSetPts(p, 7); KH2Sora.AntiForce(p, true); KH2Sora.DriveFill(p, 750); clear()
	pickAnti(p)
	check.eq(p.v.DrivePts, 450); check.eq(KH2Sora.AntiPts(p), 7); check.eq(count("ANTI roll"), 0); check.eq(p.v.FormLeft, 3600); check.eq(p.v.FormTotal, 3600)
	check.eq(has("^DRIVE req ply=31 form=anti ok=1 why=%- pts=450$"), true); check.eq(has("ANTI enter ply=31"), true, "Anti's own rules hold")
	check.eq(self(p), true); check.eq(p.said, 1)
	-- in a fight he may go back
	check.eq(p.v.KS_bmode, 1); check.eq(revertAsk(p), true); revert(p); check.eq(self(p), false); check.eq(p.said, 2)
	-- and the next Drive's surprise is KH2's
	KH2Sora.DriveFill(p, 900); check.eq(request(p, 1), true); check.eq(p.v.DriveReq, 6, "the force was not used up"); check.eq(p.v.DrivePts, 0); check.eq(KH2Sora.AntiPts(p), 2)
	take(p, { drive_start = 6 }); take(p, { form_enter = 6 }, 6); check.eq(self(p), false)
	check.eq(select(2, revertAsk(p)), "anti"); check.eq(p.said, 2)
end)

check.run("sv_antipick_refused: every check is the server's", function()
	local p = wish(start(newPly(32)), "1"); KH2Sora.DriveFill(p, 900)
	local function no(want, why) check.eq(select(2, request(p, 6)), want, why); check.eq(p.v.DrivePts >= 0 and p.v.DriveSeq, 0, why); check.eq(p.said, 0, why) end
	cv.kh2sora_feature_antipick = 0; no("nomenu", "the host forbids it"); cv.kh2sora_feature_antipick = 1
	for _, v in ipairs({ "0", "", "2", "yes" }) do p.info = v; no("nomenu", "not his wish: " .. v) end
	p.info = "1"; cv.kh2sora_feature_anti = 0; no("off"); cv.kh2sora_feature_anti = 1
	files[BODY] = nil; no("nodata", "no body on the server"); build(true); KH2Sora.BodyVolData = {}; no("nodata", "no hit shapes"); build(true)
	KH2Sora.FightOver = function() return true end; no("over"); KH2Sora.FightOver = nil
	KH2Sora.DriveFill(p, 299); no("bars"); check.eq(p.v.DrivePts, 299)
	KH2Sora.DriveFill(p, 300); check.eq(request(p, 6), true); check.eq(p.v.DrivePts, 0); check.eq(select(2, request(p, 6)), "queue")
end)

check.run("sv_antipick_given_back: a Drive that never was costs nothing, and the mark goes with every end of the form", function()
	local p = wish(start(newPly(33)), "1"); cv.kh2sora_feature_antipick = 1
	KH2Sora.AntiSetPts(p, 4); KH2Sora.DriveFill(p, 360)
	-- an earlier roll's points are not given back by it
	KH2Sora.DriveFill(p, 900); request(p, 1); take(p, { drive_start = 1 }); take(p, { form_enter = 1 }, 1); revert(p); check.eq(KH2Sora.AntiPts(p), 5)
	KH2Sora.DriveFill(p, 360); request(p, 6); check.eq(self(p), true); take(p, { drive_refused = "air" })
	check.eq(p.v.DrivePts, 360); check.eq(KH2Sora.AntiPts(p), 5); check.eq(self(p), false)
	request(p, 6); KH2Sora.DriveReset(p, "death"); check.eq(p.v.DrivePts, 360); check.eq(self(p), false)
	request(p, 6); take(p, { drive_start = 6 }); KH2Sora.DriveCut(p); check.eq(p.v.DrivePts, 360, "put elsewhere in the change"); check.eq(self(p), false)
	for _, how in ipairs({ "death", "reset", "off", "class" }) do
		KH2Sora.DriveFill(p, 900); pickAnti(p); check.eq(self(p), true, how); KH2Sora.DriveReset(p, how); check.eq(self(p), false, how); p.v.KS_form = 0
	end
	KH2Sora.DriveFill(p, 900); pickAnti(p); callbacks.kh2sora_feature_drive(nil, nil, "0"); check.eq(self(p), false, "Drive Forms off"); p.v.KS_form = 0
	KH2Sora.DriveFill(p, 900); pickAnti(p); KH2Sora.DriveFormLeft(p, 0); tick(); check.eq(p.v.DriveReq, 0); revert(p); check.eq(self(p), false, "the gauge ran out")
	-- the host forbids it while he is in it: he stays, and may still go back
	KH2Sora.DriveFill(p, 900); pickAnti(p); cv.kh2sora_feature_antipick = 0; check.eq(revertAsk(p), true)
end)

check.run("sv_antipick_many: chosen and surprise side by side, a third in Valor, a bot; without the wish nothing more is sent", function()
	local a, b, c, bot = start(wish(newPly(34), "1"), wish(newPly(35), "1"), wish(newPly(36), "0"), wish(newPly(37), nil)); cv.kh2sora_feature_antipick = 1
	KH2Sora.DriveFill(a, 900); pickAnti(a); enterAnti(b); KH2Sora.DriveFill(c, 900); request(c, 1); take(c, { drive_start = 1 }); take(c, { form_enter = 1 }, 1)
	check.eq(self(a), true); check.eq(self(b), false); check.eq(revertAsk(a), true); check.eq(select(2, revertAsk(b)), "anti"); check.eq(revertAsk(c), true)
	check.eq(b.said, 0); check.eq(c.said, 0); KH2Sora.DriveFill(bot, 900); check.eq(select(2, request(bot, 6)), "nomenu")
end)
