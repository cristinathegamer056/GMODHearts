-- Guard task 4: sv_hurt.lua's damage hook under small GMod stubs (no game). Proves the glue: feature 0 changes nothing,
-- a block takes the damage away, pellets queue one Reflect, invuln, a combo bracket, melee repel.
local check = require("lib.check")

-- ---------------------------------------------------------------- stubs
local VM = {}
VM.__index = VM
local function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return Vector(a.x * b, a.y * b, a.z * b)
end
VM.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
function VM:Length() return math.sqrt(self.x * self.x + self.y * self.y + self.z * self.z) end
function VM:IsZero() return self.x == 0 and self.y == 0 and self.z == 0 end

local hooks = {}
local cvars = { kh2sora_feature_hurt = 1, kh2sora_feature_guard = 0, kh2sora_debug_move = 1 }
local logs = {}
local tick = 1
_G.Vector = Vector
_G.SCHED_FLINCH_PHYSICS = 99
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.GetConVar = function(n) return { GetBool = function() return (cvars[n] or 0) ~= 0 end } end
_G.IsValid = function(e) return e ~= nil and e ~= false and (e.valid ~= false) end
_G.engine = { TickCount = function() return tick end, TickInterval = function() return 1 / 60 end } -- 1 tick = 1 GFR here
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local reacts = {}
local consent = true -- KH2Sora.CanHitPlayer (pvp / duel consent) for the repel tests
_G.KH2Sora = {
	IsSora = function(e) return e.sora == true end,
	IsDead = function() return false end,
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	ReactStart = function(sora, ent, kind, plan, row, dir) reacts[#reacts + 1] = { ent = ent, kind = kind, plan = plan } end,
	CanHitPlayer = function(sora, att) return consent end,
}
local Pack = require("kh2sora.core.loco_pack")

local function ent(t)
	t.valid = true
	t.GetClass = function(s) return s.class or "npc_zombie" end
	t.IsWorld = function() return false end
	t.IsPlayer = function(s) return s.player == true end
	t.IsNPC = function(s) return s.npc == true end
	t.IsNextBot = function() return false end
	t.IsWeapon = function(s) return s.weapon == true end
	t.Alive = function() return true end
	t.GetPos = function(s) return s.pos end
	t.SetSchedule = function(s, v) s.sched = v end
	return t
end

local function sora(mode, gfr, inv)
	local s = ent({ sora = true, player = true, pos = Vector(0, 0, 0), yaw = 0, mode = Pack.mode_id(mode), gfr = gfr,
		inv = inv or 0, bseq = 0, bdone = 0, hseq = 0, iframes = 0, vel = nil })
	s.GetMode = function(e) return e.mode end
	s.GetModeGFR = function(e) return e.gfr end
	s.GetYaw = function(e) return e.yaw end
	s.GetKS_guard_inv = function(e) return e.inv end
	s.GetKS_block_done = function(e) return e.bdone end
	s.GetBlockSeq = function(e) return e.bseq end
	s.SetBlockSeq = function(e, v) e.bseq = v end
	s.SetBlockDir = function(e, v) e.bdir = v end
	s.GetKS_iframes = function(e) return e.iframes end
	s.GetHitSeq = function(e) return e.hseq end
	s.SetHitSeq = function(e, v) e.hseq = v end
	s.SetHitReact = function(e, v) e.hreact = v end
	s.SetHitKs1 = function() end
	s.SetHitKs2 = function() end
	s.SetHitDir = function(e, v) e.hdir = v end
	s.SetVelocity = function(e, v) e.vel = v end
	return s
end

local function dmginfo(t, att, inf, amount)
	return {
		GetAttacker = function() return att end,
		GetInflictor = function() return inf or att end,
		GetDamageType = function() return t end,
		GetDamage = function() return amount or 10 end,
		GetDamageForce = function() return Vector(0, 0, 0) end,
		GetDamagePosition = function() return Vector(0, 0, 0) end,
	}
end

local ok, err = pcall(dofile, "addon/kh2sora/lua/kh2sora/sv_hurt.lua")
assert(ok, err)
local take = hooks["EntityTakeDamage/kh2sora_hurt"]
assert(take, "hook missing")

-- GMod yaw 0 faces +x; an attacker ahead at +x, behind at -x
local AHEAD, BEHIND = Vector(100, 0, 0), Vector(-100, 0, 0)
local BULLET, CLUB, BLAST = 2, 128, 64

check.run("hook_feature_off", function()
	cvars.kh2sora_feature_guard = 0
	local s = sora("guard", 10)
	local z = ent({ npc = true, pos = AHEAD })
	local r = take(s, dmginfo(CLUB, z))
	check.eq(r, nil, "damage not taken away")
	check.eq(s.bseq, 0, "no block queued")
	check.eq(s.hseq, 1, "the hurt mapping ran")
	check.eq(#reacts, 0, "no repel")
end)

check.run("hook_block_window", function()
	cvars.kh2sora_feature_guard = 1
	logs = {}
	local s = sora("guard", 10)
	local z = ent({ npc = true, pos = AHEAD })
	check.eq(take(s, dmginfo(BULLET, z)), true, "blocked")
	check.eq(s.bseq, 1, "queued")
	check.eq(s.hseq, 0, "no hit")
	check.near(s.bdir.x, -1, 1e-9, "dir: pushed away from the attacker (-x)")
	check.eq(#reacts, 0, "a bullet repels nobody")
	check.eq(logs[1]:match("^GUARD block kind=window dmg=10 type=2 dir=%-1%.00,") ~= nil, true, logs[1])
end)

check.run("hook_back_passes", function()
	local s = sora("guard", 10)
	local z = ent({ npc = true, pos = BEHIND })
	check.eq(take(s, dmginfo(BULLET, z)), nil, "not blocked")
	check.eq(s.bseq, 0, "nothing queued")
	check.eq(s.hseq, 1, "hurt mapping")
	check.eq(take(s, dmginfo(BLAST, ent({ npc = true, pos = AHEAD }))), nil, "blast passes")
end)

check.run("hook_pellets", function()
	tick = 50
	local s = sora("guard", 20)
	local p = ent({ player = true, pos = AHEAD })
	for _ = 1, 7 do check.eq(take(s, dmginfo(BULLET + 536870912, p)), true, "pellet blocked") end
	check.eq(s.bseq, 1, "one Reflect")
	-- next tick, not applied yet (no move step): not queued again
	tick = 51
	check.eq(take(s, dmginfo(BULLET, p)), true, "blocked")
	check.eq(s.bseq, 1, "pending: no second")
	-- applied: Loco is in reflect with 80 frames -> reflect blocks, nothing queued
	s.bdone, s.mode, s.gfr, s.inv = 1, Pack.mode_id("reflect"), 2, 78
	tick = 52
	check.eq(take(s, dmginfo(BULLET, p)), true, "reflect blocked")
	check.eq(s.bseq, 1, "reflect queues nothing")
end)

check.run("hook_invuln", function()
	local s = sora("idle", 0, 40)
	check.eq(take(s, dmginfo(BULLET, ent({ npc = true, pos = BEHIND }))), true, "invuln from behind: no damage")
	check.eq(s.bseq, 0, "no Reflect")
	check.eq(s.hseq, 0, "no hit")
	reacts = {}
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), true, "invuln club")
	check.eq(#reacts, 0, "invuln does not repel")
end)

check.run("hook_repel", function()
	tick = 60
	reacts = {}
	local s = sora("guard", 10)
	local z = ent({ npc = true, pos = AHEAD })
	check.eq(take(s, dmginfo(CLUB, z)), true, "club blocked")
	check.eq(#reacts, 1, "npc repelled")
	check.eq(reacts[1].kind, "npc", "kind")
	check.eq(reacts[1].plan and reacts[1].plan.kind, "push", "a push plan")
	check.eq(z.sched, 99, "stagger schedule")
	check.eq(take(s, dmginfo(CLUB, z)), true, "again same tick")
	check.eq(#reacts, 1, "once per attacker per tick")
	-- another Sora swinging (combo bracket, any damage type): his own Loco gets a light hit, away from me
	local other = sora("attack", 10)
	other.pos = AHEAD
	_G.KH2Sora.GuardCombo = { ent = s }
	check.eq(take(s, dmginfo(256, other)), true, "combo blocked")
	check.eq(_G.KH2Sora.GuardCombo.blocked, "window", "bracket learns it")
	_G.KH2Sora.GuardCombo = nil
	check.eq(other.hseq, 1, "attacker Sora hit queued")
	check.eq(other.hreact, 0x0C, "light push react")
	check.near(other.hdir.x, 1, 1e-9, "pushed away from me (+x)")
	-- a plain player with a crowbar: a velocity kick
	local pl = ent({ player = true, pos = AHEAD })
	pl.SetVelocity = function(e, v) e.vel = v end
	check.eq(take(s, dmginfo(CLUB, pl)), true, "crowbar blocked")
	check.eq(pl.vel ~= nil and pl.vel.x > 0, true, "kicked away")
end)

-- fix round 1 (project decision): the 80 invulnerable frames vs unblockable / sourceless damage
check.run("hook_invuln_unblockable", function()
	cvars.kh2sora_feature_guard = 1
	local world = ent({ pos = Vector(0, 0, 0) })
	world.IsWorld = function() return true end
	local trig = ent({ class = "trigger_hurt", pos = Vector(0, 0, 0) })
	-- a grenade from an NPC during the frames: blocked (no damage, no hit, no repel)
	reacts = {}
	local s = sora("reflect", 50, 30)
	check.eq(take(s, dmginfo(BLAST, ent({ npc = true, pos = BEHIND }))), true, "npc blast in inv: blocked")
	check.eq(s.hseq, 0, "no hit")
	check.eq(#reacts, 0, "no repel")
	-- a trigger_hurt during the frames: hurts, and no reaction (as outside the frames: a trigger never reacts)
	check.eq(take(s, dmginfo(0, trig)), nil, "trigger_hurt in inv: damage stays")
	check.eq(s.hseq, 0, "trigger_hurt: no hit (consistent with the Loco refusing one)")
	local s0 = sora("idle", 0, 0)
	check.eq(take(s0, dmginfo(0, trig)), nil, "trigger_hurt outside: damage")
	check.eq(s0.hseq, 0, "trigger_hurt outside: no hit either")
	-- a sourceless blast (the world) during the frames: it would react, the Loco refuses -> no damage either
	check.eq(take(s, dmginfo(BLAST, world)), true, "world blast in inv: no damage")
	check.eq(s.hseq, 0, "world blast in inv: no hit")
	-- the same with the guard feature at 0 (frames left from before): health still agrees with the Loco
	cvars.kh2sora_feature_guard = 0
	check.eq(take(s, dmginfo(BLAST, world)), true, "world blast in inv, feature 0: no damage")
	cvars.kh2sora_feature_guard = 1
	-- after the 80 frames: normal (npc blast and world blast hurt and react)
	s.inv, s.mode, s.gfr = 0, Pack.mode_id("idle"), 0
	check.eq(take(s, dmginfo(BLAST, ent({ npc = true, pos = AHEAD }))), nil, "npc blast after: damage")
	check.eq(s.hseq, 1, "npc blast after: hit")
	check.eq(take(s, dmginfo(BLAST, world)), nil, "world blast after: damage")
	check.eq(s.hseq, 2, "world blast after: hit")
end)

-- final fix I1: Mode 0 (the engine moves him: ladder, noclip, vehicle, deep water; no Loco state) = no invulnerable
-- frames, even when KS_guard_inv was left > 0 by a block just before
check.run("hook_mode0_no_invuln", function()
	cvars.kh2sora_feature_guard = 1
	local s = sora("guard", 10, 50)
	s.mode = 0
	check.eq(take(s, dmginfo(BULLET, ent({ npc = true, pos = AHEAD }))), nil, "bullet in mode 0 with inv 50: damage")
	check.eq(s.hseq, 1, "hurt mapping ran")
	local world = ent({ pos = Vector(0, 0, 0) })
	world.IsWorld = function() return true end
	check.eq(take(s, dmginfo(BLAST, world)), nil, "world blast in mode 0 with inv 50: damage")
end)

-- a boss's or an enemy's blow (decided, 2026-12-29: Sephiroth's long blade got through the Guard): from him, wherever the blade touches; his script's attack
-- from where it is (core/bosshits.lua guard_from)
check.run("hook_boss_blow_from_him", function()
	cvars.kh2sora_feature_guard = 1
	local BossHits = require("kh2sora.core.bosshits")
	local function hit(at, r, pos)
		tick = tick + 200
		local s, b = sora("guard", 10), ent({ npc = true, pos = at })
		_G.KH2Sora.BossAtk = BossHits.bracket(b, { react = 3, type = 0 }, BossHits.guard_from(r, pos))
		local got, ba = take(s, dmginfo(4, b)), _G.KH2Sora.BossAtk
		_G.KH2Sora.BossAtk = nil
		return got == true and ba.blocked or false
	end
	check.eq(hit(AHEAD, { motion = true }, BEHIND), "window", "his blade reaches past Sora: still from the front")
	check.eq(hit(BEHIND, { motion = true }, AHEAD), false, "he stands behind him: no Guard, wherever the blade is")
	check.eq(hit(AHEAD, {}, BEHIND), false, "an orb that comes from behind")
	check.eq(hit(BEHIND, {}, AHEAD), "window", "an orb from the front, he behind")
end)

-- kh2sora_feature_easyguard (decided, 2026-12-29): the last blow of Sephiroth's combo met the Guard at GFR 59
check.run("hook_easyguard", function()
	cvars.kh2sora_feature_guard = 1
	local function hit(easy, mode, gfr, at)
		tick = tick + 200
		cvars.kh2sora_feature_easyguard = easy
		local s, b = sora(mode, gfr), ent({ npc = true, pos = at or AHEAD })
		local got = take(s, dmginfo(CLUB, b))
		cvars.kh2sora_feature_easyguard = nil
		return got == true, s.bseq
	end
	local got, seq = hit(0, "guard", 59)
	check.eq(got, false, "off: KH2's own window, 6..37"); check.eq(seq, 0)
	got, seq = hit(1, "guard", 59)
	check.eq(got, true, "on: blocked to the end"); check.eq(seq, 1, "a full block: the Reflect and its 80 frames")
	check.eq((hit(1, "guard", 5)), false, "the start is KH2's")
	check.eq((hit(1, "guard", 59, BEHIND)), false, "still only from the front")
	check.eq((hit(1, "ground", 59)), false, "no Guard, no block")
end)

-- type1guard (EXE): another Sora's Type 1 swing (bracket magic, sv_combat.lua) is not blocked and not repelled
check.run("hook_type1_swing", function()
	tick = 150
	local s, other = sora("guard", 10), sora("attack", 10)
	other.pos = AHEAD
	_G.KH2Sora.GuardCombo = { ent = s, magic = true }
	check.eq(take(s, dmginfo(CLUB, other)), nil, "the hit deals its damage")
	check.eq(_G.KH2Sora.GuardCombo.blocked, nil); check.eq(other.hseq, 0, "no repel")
	_G.KH2Sora.GuardCombo = nil
end)

-- the Aerial Recovery bubble (atkp 124, Type 3) stops a Type 1 swing too, but such a swing (RefactSelf 2) is not repelled (EXE)
check.run("hook_aerial_type1", function()
	cvars.kh2sora_feature_aerialrecovery = 1
	for _, magic in ipairs({ false, true }) do
		tick = tick + 10
		local s, other = sora("airrecover", 5), sora("attack", 10)
		s.iframes = 12
		other.pos = AHEAD
		other.NearestPoint = function(_, p) return p end
		_G.KH2Sora.GuardCombo = { ent = s, magic = magic or nil }
		check.eq(take(s, dmginfo(CLUB, other)), true, "no damage")
		check.eq(_G.KH2Sora.GuardCombo.blocked, "aerial")
		check.eq(other.hseq, magic and 0 or 1, magic and "the Type 1 swing goes on" or "a Type 0 swing is repelled as before")
		_G.KH2Sora.GuardCombo = nil
	end
	cvars.kh2sora_feature_aerialrecovery = nil
end)

-- final fix I2: the repel of a player / Sora attacker needs pvp / duel consent; the block itself does not
check.run("hook_repel_consent", function()
	cvars.kh2sora_feature_guard = 1
	consent = false
	tick = 200
	reacts = {}
	local s = sora("guard", 10)
	local other = sora("attack", 10)
	other.pos = AHEAD
	_G.KH2Sora.GuardCombo = { ent = s }
	check.eq(take(s, dmginfo(CLUB, other)), true, "still blocked")
	_G.KH2Sora.GuardCombo = nil
	check.eq(other.hseq, 0, "no consent: the attacking Sora is not pushed")
	local pl = ent({ player = true, pos = AHEAD })
	pl.SetVelocity = function(e, v) e.vel = v end
	check.eq(take(s, dmginfo(CLUB, pl)), true, "crowbar still blocked")
	check.eq(pl.vel, nil, "no consent: the player is not kicked")
	local z = ent({ npc = true, pos = AHEAD })
	check.eq(take(s, dmginfo(CLUB, z)), true, "npc club blocked")
	check.eq(#reacts, 1, "NPCs need no consent")
	consent = true
	tick = 201
	check.eq(take(s, dmginfo(CLUB, pl)), true, "blocked")
	check.eq(pl.vel ~= nil, true, "with consent: kicked")
end)

-- guesses2-ghidra 10: the deflect windows through the real hook. Attacker at deg off his facing (GMod yaw 0 = +x).
local Blade = require("kh2sora.core.blade")
local REF = require("fixtures.combat_ref")
local function around(deg)
	local a = math.rad(deg)
	return Vector(math.cos(a) * 100, math.sin(a) * 100, 0)
end
local function swinger(swing, gfr)
	local s = sora("attack", gfr)
	s.atk, s.sseq = require("kh2sora.core.attack").motion_id(swing), 0
	s.GetKS_atk = function(e) return e.atk end
	s.GetSparkSeq = function(e) return e.sseq end
	s.SetSparkSeq = function(e, v) e.sseq = v end
	s.SetSparkDir = function(e, v) e.sdir = v end
	return s
end
local function swing_on(on)
	cvars.kh2sora_feature_guard, cvars.kh2sora_feature_abilities_a = 1, on
	Blade.set_data(require("fixtures.blade_ref"))
	_G.KH2Sora.Blade, _G.KH2Sora.CombatGen = Blade, { atkp = REF.atkp }
	logs, reacts = {}, {}
end

check.run("hook_guard_cone", function()
	cvars.kh2sora_feature_guard = 1
	tick = 300
	for _, deg in ipairs({ 110, -110 }) do
		local s = sora("guard", 10)
		check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = around(deg) }))), true, "blocked at " .. deg)
		check.eq(s.bseq, 1, "Reflect queued")
	end
	local s = sora("guard", 10)
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = around(130) }))), nil, "130 hurts")
	check.eq(s.bseq, 0)
end)

check.run("hook_guardbreak_all_round_spark_only", function()
	swing_on(1)
	for i, deg in ipairs({ 0, 110, 180 }) do
		tick = 310 + i
		local s = swinger("a314", 20)
		check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = around(deg) }))), true, "blocked at " .. deg)
		check.eq(s.bseq, 0, "no Reflect")
		check.eq(s.hseq, 0, "no hurt")
		check.eq(s.sseq, 1, "one system.13 spark")
		check.near(s.sdir.x, -around(deg).x / 100, 1e-9, "dir: attacker -> Sora")
		check.eq(#reacts, i, "repelled")
	end
	check.eq(logs[1]:find("kind=deflect", 1, true) ~= nil and logs[1]:find("swing=a314 row=162", 1, true) ~= nil, true, logs[1])
	-- pellets: one spark a tick
	tick = 320
	local s = swinger("a314", 20)
	for _ = 1, 5 do take(s, dmginfo(BULLET, ent({ npc = true, pos = AHEAD }))) end
	check.eq(s.sseq, 1, "one spark a tick")
end)

check.run("hook_flashstep_windows", function()
	swing_on(1)
	tick = 330
	local s = swinger("a318", 19)
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = BEHIND }))), true, "17..22: all round")
	check.eq(s.bseq, 0); check.eq(s.sseq, 1)
	tick = 331
	s = swinger("a318", 25)
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = around(110) }))), true, "22..30: 110 deg")
	check.eq(s.bseq, 1, "the full deflect is queued")
	check.eq(s.sseq, 0, "its spark comes with BlockSeq")
	local l = logs[#logs - 1]
	check.eq(l:find("kind=window", 1, true) ~= nil and l:find("queued=1", 1, true) ~= nil
		and l:find("swing=a318 row=161", 1, true) ~= nil, true, l)
	tick = 332
	s = swinger("a318", 25)
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = around(130) }))), nil, "22..30: 130 deg hurts")
	check.eq(s.bseq, 0); check.eq(s.hseq, 1)
	check.eq(logs[#logs - 1]:find("GUARD pass why=back", 1, true) ~= nil, true, "the miss is logged: " .. logs[#logs - 1])
end)

check.run("hook_deflect_feature_off", function()
	swing_on(0)
	local s = swinger("a318", 25)
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), nil, "abilities_a 0: hurts")
	check.eq(s.bseq, 0); check.eq(s.sseq, 0)
	swing_on(1)
	cvars.kh2sora_feature_guard = 0
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), nil, "guard 0: hurts")
	cvars.kh2sora_feature_guard = 1
end)

-- atkp 162 is A321's own window too: each hit repelled there shows system.13, with no new Reflect (guesses2-ghidra 10)
check.run("hook_reflect_spark", function()
	swing_on(0) -- the Guard alone, abilities_a 0
	for i, deg in ipairs({ 0, 180 }) do
		tick = 340 + i
		local s = swinger("a300", 10)
		s.mode, s.inv = Pack.mode_id("reflect"), 60
		check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = around(deg) }))), true, "blocked at " .. deg)
		check.eq(s.sseq, 1, "system.13 at " .. deg)
		check.eq(s.bseq, 0, "no new Reflect")
	end
	tick = 345
	local s = swinger("a300", 50)
	s.mode, s.inv = Pack.mode_id("reflect"), 30
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), true, "past the window: the 80 frames")
	check.eq(s.sseq, 0, "no spark for an invulnerable frame")
	s = swinger("a300", 10)
	s.mode = Pack.mode_id("guard")
	tick = 346
	take(s, dmginfo(CLUB, ent({ npc = true, pos = AHEAD })))
	check.eq(s.bseq, 1); check.eq(s.sseq, 0, "the Guard's own block: system.11 only")
end)

-- Valor's air finisher a332 (right hand, DATA gen/valor_blade.lua 29..46 atkp 162) deflects as the ground 162 windows
check.run("hook_air_deflect", function()
	swing_on(1)
	local seg = {}
	for f = 0, 100 do seg[f] = { 0, 100, 0, 0, 100, 100 } end
	Blade.set_data({ a332 = { win = { { 29, 46, 162, 2, 0 } }, seg = seg } }, "valor_r")
	_G.KH2Sora.CombatHands = function(form) return form == 1 and { { key = "valor_r" }, { key = "valor_l" } } or nil end
	cvars.kh2sora_feature_drive = 1
	local function air(swing, gfr, form)
		local s = swinger(swing, gfr)
		s.mode, s.form = Pack.mode_id("airattack"), form
		s.GetKS_form = function(e) return e.form end
		return s
	end
	for i, deg in ipairs({ 0, 130, 180 }) do
		tick = 350 + i
		local s = air("a332", 36, 1)
		check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = around(deg) }))), true, "a332 at " .. deg)
		check.eq(s.sseq, 1); check.eq(s.bseq, 0, "spark only"); check.eq(s.hseq, 0)
	end
	check.eq(logs[1]:find("kind=deflect", 1, true) ~= nil and logs[1]:find("mode=airattack", 1, true) ~= nil
		and logs[1]:find("swing=a332 row=162", 1, true) ~= nil, true, logs[1])
	tick = 360
	for _, c in ipairs({ { "a332", 28, 1 }, { "a332", 47, 1 }, { "a330", 36, 1 }, { "a332", 36, 0 } }) do
		local s = air(c[1], c[2], c[3])
		check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), nil, c[1] .. "@" .. c[2] .. " form " .. c[3] .. ": hurts")
		check.eq(s.sseq, 0)
	end
	cvars.kh2sora_feature_abilities_a = 0
	local s = air("a332", 36, 1)
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), nil, "feature 0: main")
	cvars.kh2sora_feature_drive, _G.KH2Sora.CombatHands = 0, nil
end)

-- anti task 6: Anti Form's F332 / F333 windows are on his body (atkp 455, Range 0: all round, the spark only), whatever abilities_a is
check.run("hook_anti_deflect", function()
	swing_on(0)
	local BodyVol = require("kh2sora.core.bodyvol")
	BodyVol.set_data({ motion = { a332 = { win = { { 10, 30, 455, 5 } } } }, shape = {} }, { [455] = { power = 0, type = 2 } }, "anti")
	KH2Sora.BodyVol, KH2Sora.BodyVolData, cvars.kh2sora_feature_drive = BodyVol, { [6] = true }, 1
	local function air(gfr, form)
		local s = swinger("a332", gfr)
		s.mode, s.GetKS_form = Pack.mode_id("airattack"), function() return form end
		return s
	end
	tick = 365
	for _, pos in ipairs({ AHEAD, BEHIND }) do
		tick = tick + 1
		local s = air(20, 6)
		check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = pos }))), true); check.eq(s.sseq, 1); check.eq(s.bseq, 0); check.eq(s.hseq, 0)
	end
	check.eq(logs[1]:find("swing=a332 row=455", 1, true) ~= nil, true, logs[1])
	for _, c in ipairs({ { 9, 6 }, { 30, 6 }, { 20, 0 }, { 20, 5 } }) do
		check.eq(take(air(c[1], c[2]), dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), nil, c[1] .. " form " .. c[2])
	end
	KH2Sora.BodyVol, KH2Sora.BodyVolData, cvars.kh2sora_feature_drive = nil, nil, 0
end)

-- Final Form's hover (both hands, gen/final_blade.lua 1..100 atkp 162) deflects all round; base Sora's hover has no window
-- support abilities in Anti Form: none of Sora's count (DEFS ownAbilities = false)
check.run("hook_anti_no_support_abilities", function()
	local old = KH2Sora.AbilSet
	KH2Sora.AbilSet = function() return { secondchance = 1 } end
	local s = sora("idle", 0)
	s.GetKS_form = function() return 6 end
	check.eq(next(KH2Sora.OwnAbils(s)), nil); s.GetKS_form = function() return 1 end
	check.eq(KH2Sora.OwnAbils(s).secondchance, 1)
	KH2Sora.AbilSet = old
end)
check.run("hook_hover_deflect", function()
	swing_on(1)
	local seg = {}
	for g = 0, 100 do seg[g] = { 0, 0, 0, 0, 0, 0 } end
	Blade.set_data({ hover = { win = { { 1, 99, 162, 1, 0 } }, seg = seg } }, "final_r")
	local old, hands = cvars.kh2sora_feature_drive, _G.KH2Sora.CombatHands
	cvars.kh2sora_feature_drive = 1
	_G.KH2Sora.CombatHands = function(f) return f == 5 and { { key = "final_r" } } or nil end
	for form, want in pairs({ [5] = true, [0] = false }) do
		local s = sora("hover", 40)
		s.GetKS_form = function() return form end
		s.GetKS_atk = function() return 0 end
		check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = BEHIND }))) == true, want, "form " .. form)
	end
	cvars.kh2sora_feature_drive, _G.KH2Sora.CombatHands = old, hands
end)

-- abila guard review I1: the 80 frames start with the move step; until it takes the queued block the server holds them
local function swinger2(mode, gfr)
	local s = swinger("a300", gfr)
	s.mode = Pack.mode_id(mode)
	return s
end
check.run("hook_queued_block_protects", function()
	local function cases(make, name, t0)
		for i, second in ipairs({ { CLUB, BEHIND, "rear" }, { BLAST, AHEAD, "blast" } }) do
			swing_on(1)
			tick = t0 + i * 200
			local s = make()
			check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), true, name .. ": front")
			check.eq(s.bseq, 1)
			local z = ent({ npc = true, pos = second[2] })
			check.eq(take(s, dmginfo(second[1], z)), true, name .. ": " .. second[3] .. " in the same tick")
			check.eq(s.hseq, 0, "no hit queued: the deflect is not cancelled")
			check.eq(s.bseq, 1, "one Reflect")
			check.eq(#reacts, 1, "only the front one is repelled")
			check.eq(logs[#logs]:find("kind=invuln", 1, true) ~= nil and logs[#logs]:find("inv=80", 1, true) ~= nil, true, logs[#logs])
			-- a world blast would react: health and reaction agree, as in the 80 frames
			local world = ent({ pos = Vector(0, 0, 0) })
			world.IsWorld = function() return true end
			check.eq(take(s, dmginfo(BLAST, world)), true, name .. ": world blast")
			-- the step took it (also as `late`), or death / respawn / become dropped it: KS_block_done = BlockSeq
			s.bdone = s.bseq
			check.eq(take(s, dmginfo(second[1], z)), nil, name .. ": taken or dropped, no 80 frames: hurts")
			-- no move step at all (a client that stopped sending): never longer than KH2's 80
			s.bdone, s.hseq = 0, 0
			tick = tick + 79
			check.eq(take(s, dmginfo(second[1], z)), true, "GFR 79")
			tick = tick + 1
			check.eq(take(s, dmginfo(second[1], z)), nil, "GFR 80: over")
			tick = tick - 80
			s.mode, s.hseq = 0, 0
			check.eq(take(s, dmginfo(second[1], z)), nil, "the engine moves him: none")
		end
	end
	cases(function() return swinger2("guard", 12) end, "guard", 1000)
	cases(function() return swinger("a318", 25) end, "flash step 24", 2000)
end)

check.run("hook_162_grants_nothing", function()
	swing_on(1)
	tick = 3000
	local s = swinger("a314", 20)
	check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = BEHIND }))), true, "the spark-only deflect")
	check.eq(take(s, dmginfo(BLAST, ent({ npc = true, pos = AHEAD }))), nil, "a blast in the same tick hurts")
	check.eq(s.hseq, 1)
end)

check.run("hook_unknown_row_logged_once", function() -- M5
	swing_on(1)
	_G.KH2Sora.CombatGen = { atkp = setmetatable({ [999] = { type = 2 } }, { __index = REF.atkp }) }
	local seg = {}
	for f = 0, 100 do seg[f] = { 0, 100, 0, 0, 100, 100 } end
	Blade.set_data({ a300 = { win = { { 5, 40, 999, 2, 0 } }, seg = seg } })
	for i = 1, 3 do
		tick = 3100 + i
		check.eq(take(swinger("a300", 20), dmginfo(CLUB, ent({ npc = true, pos = AHEAD }))), nil, "an unknown row blocks nothing")
	end
	local n = 0
	for _, l in ipairs(logs) do if l:find("no deflect rule for atkp 999", 1, true) then n = n + 1 end end
	check.eq(n, 1, "one line")
	swing_on(1)
end)

-- magic: a spell (the bracket's spell = true) against a guarding Sora, and against the Aerial Recovery bubble
check.run("hook_spell_through_guard", function()
	swing_on(0)
	cvars.kh2sora_feature_guard = 1
	tick = 4000
	reacts = {}
	local caster = sora("cast", 20)
	caster.pos = AHEAD
	local s = sora("guard", 10)
	local c = { ent = s, spell = true, vol = { c = { x = 0, y = 100, z = 0 }, r = 80, h = 80 } }
	_G.KH2Sora.GuardCombo = c
	check.eq(take(s, dmginfo(0, caster)), nil, "hurts")
	check.eq(c.blocked, nil); check.eq(s.bseq, 0, "no Reflect"); check.eq(s.hseq, 1, "the reaction"); check.eq(caster.hseq, 0)
	check.eq(logs[#logs - 1]:find("GUARD pass why=magic", 1, true) ~= nil, true, logs[#logs - 1])
	s = sora("guard", 10, 40)
	c.ent = s
	check.eq(take(s, dmginfo(0, caster)), true, "the 80 frames"); check.eq(c.refused, true, "iframehit's rule: refused, not blocked"); check.eq(c.blocked, nil)
	_G.KH2Sora.GuardCombo = nil
end)

check.run("hook_limit_swing_through_guard", function() -- limit task 9: a Keyblade hit of attack Type 1 (GuardCombo.magic)
	swing_on(0)
	cvars.kh2sora_feature_guard = 1
	tick = 4050
	local att = sora("limit", 20)
	att.pos = AHEAD
	local s = sora("guard", 10)
	local c = { ent = s, magic = true }
	_G.KH2Sora.GuardCombo = c
	check.eq(take(s, dmginfo(128, att)), nil, "hurts"); check.eq(c.blocked, nil); check.eq(att.hseq, 0, "nobody is thrown back")
	c = { ent = s }; _G.KH2Sora.GuardCombo = c
	s = sora("guard", 10); c.ent = s
	check.eq(take(s, dmginfo(128, att)), true, "a Type 0 swing is blocked"); check.eq(c.blocked, "window")
	_G.KH2Sora.GuardCombo = nil
end)

check.run("hook_limit_stale_iframes", function() -- limit: a stalled client's NO_HIT frames end with the motion on the server's clock
	swing_on(0)
	cvars.kh2sora_feature_hurt = 1
	tick = 4070
	local att, s = sora("attack", 20), sora("idle", 10)
	att.pos, s.iframes = AHEAD, 12
	local stale = false
	_G.KH2Sora.LimitStale = function(e) return e == s and stale end
	check.eq(take(s, dmginfo(128, att)), true)
	stale = true
	check.eq(take(s, dmginfo(128, att)), nil)
	_G.KH2Sora.LimitStale = nil
end)

check.run("hook_combo_refused", function() -- a Sora's hit that his i-frames / the 80 frames after a block refuse: .refused (as iframehit work), no Guard block
	swing_on(0)
	cvars.kh2sora_feature_hurt = 1
	tick = 4080
	local att = sora("attack", 20)
	att.pos = AHEAD
	local function hit(s, magic)
		local c = { ent = s, magic = magic }
		_G.KH2Sora.GuardCombo = c
		local r = take(s, dmginfo(128, att))
		_G.KH2Sora.GuardCombo = nil
		return r, c.refused, c.blocked
	end
	local s = sora("idle", 10)
	local r, ref, bl = hit(s)
	check.eq(r, nil); check.eq(ref, nil, "a plain hit"); check.eq(bl, nil)
	s.iframes = 12
	r, ref, bl = hit(s)
	check.eq(r, true); check.eq(ref, true, "roll"); check.eq(bl, nil)
	_G.KH2Sora.LimitStale = function(e) return e == s end
	r, ref = hit(s); check.eq(r, nil); check.eq(ref, nil, "stale"); _G.KH2Sora.LimitStale = nil
	r, ref, bl = hit(sora("idle", 10, 40), true) -- (blocked = invuln here, refused once iframehit work is in: neither heals)
	check.eq(r, true); check.eq(ref or bl ~= nil, true, "Type 1 in the 80 frames")
	r, ref, bl = hit(sora("idle", 10, 40))
	check.eq(r, true); check.eq(ref or bl ~= nil, true)
end)

check.run("hook_spell_aerial_bubble", function()
	cvars.kh2sora_feature_aerialrecovery = 1
	tick = 4100
	local Units, Params = require("kh2sora.core.units"), require("kh2sora.core.params")
	local caster = sora("cast", 20)
	caster.pos = Vector(5000, 0, 0) -- far away: the spell's own volume counts, not his box
	caster.NearestPoint = function(e) return e.pos end
	local function try(x, y, vol_r, gfr)
		local s = sora("airrecover", gfr or 5)
		s.iframes = 12
		local c = { ent = s, spell = true, vol = { c = { x = x, y = Params.aerialRecParryY.value + y, z = 0 }, r = vol_r, h = vol_r } }
		_G.KH2Sora.GuardCombo = c
		check.eq(take(s, dmginfo(0, caster)), true, "no damage either way: his own frames")
		_G.KH2Sora.GuardCombo = nil
		check.eq(caster.hseq, 0, "the caster is never pushed (EXE flag 0x100)")
		return c.blocked
	end
	check.eq(try(150, 0, 80), "aerial", "70 cm from the centre"); check.eq(try(165, 0, 80), nil, "85 cm")
	check.eq(try(0, 155, 80), "aerial"); check.eq(try(0, 165, 80), nil)
	check.eq(try(50, 0, 80, 17), nil, "its window is over")
	cvars.kh2sora_feature_aerialrecovery = 0
end)

-- abilities_b task 6: Vicinity Break's deflect row 162 (GFR 14..32) with stage B alone, and only for its own swing
check.run("hook_vicinity_deflect", function()
	for i, c in ipairs({ { 0, 1, "a319", 20, true }, { 0, 1, "a319", 13, nil }, { 0, 1, "a319", 33, nil }, { 0, 0, "a319", 20, nil },
		{ 0, 1, "a314", 20, nil }, { 1, 0, "a314", 20, true } }) do
		for j, pos in ipairs({ AHEAD, BEHIND }) do
			swing_on(c[1])
			cvars.kh2sora_feature_abilities_b = c[2]
			tick = 9000 + i * 10 + j
			local s = swinger(c[3], c[4])
			local name = c[3] .. " " .. c[4] .. " A" .. c[1] .. " B" .. c[2]
			check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = pos }))), c[5], name)
			check.eq(s.sseq, c[5] and 1 or 0, name .. ": the spark"); check.eq(s.bseq, 0, name .. ": no Reflect")
		end
	end
	cvars.kh2sora_feature_abilities_b = nil
	swing_on(0)
end)

-- abilities_c: Magnet Burst's body window (atkp 406, GFR 20..70) turns hits away as a 162 does; the Type-3 bubble (atkp 124) of
-- Finishing Leap 24..38 / Counterguard 0..20 repels a melee attacker; both only with the feature, base Sora, their own swing
check.run("hook_c_deflect", function()
	local BV, ref, old = require("kh2sora.core.bodyvol"), require("fixtures.bodyvol_ref"), _G.KH2Sora.BodyVol
	BV.set_data(ref.gen, ref.atkp)
	_G.KH2Sora.BodyVol = BV
	for i, c in ipairs({ { 1, "a346", 20, true }, { 1, "a346", 69, true }, { 1, "a346", 19, nil }, { 1, "a346", 70, nil }, { 0, "a346", 30, nil },
		{ 1, "a300", 30, nil } }) do
		cvars.kh2sora_feature_abilities_c = c[1]
		tick = 12000 + i * 10
		local s = swinger(c[2], c[3])
		check.eq(take(s, dmginfo(CLUB, ent({ npc = true, pos = BEHIND }))), c[4], c[2] .. " " .. c[3] .. " C" .. c[1])
		check.eq(s.sseq, c[4] and 1 or 0); check.eq(s.bseq, 0)
	end
	for i, c in ipairs({ { 1, "a316", 24, 1 }, { 1, "a316", 37, 1 }, { 1, "a316", 38, 0 }, { 1, "a320", 0, 1 }, { 1, "a320", 20, 0 }, { 0, "a316", 24, 0 } }) do
		cvars.kh2sora_feature_abilities_c = c[1]
		tick = 12500 + i * 10
		local s, other = swinger(c[2], c[3]), sora("attack", 10)
		s.iframes = 2 -- Loco's NO_HIT frames
		other.pos = AHEAD
		other.NearestPoint = function(_, p) return p end
		_G.KH2Sora.GuardCombo = { ent = s }
		check.eq(take(s, dmginfo(CLUB, other)), true, "no damage in the NO_HIT frames")
		_G.KH2Sora.GuardCombo = nil
		check.eq(other.hseq, c[4], c[2] .. " " .. c[3] .. " C" .. c[1] .. ": the attacker is repelled")
	end
	cvars.kh2sora_feature_abilities_c = nil
	_G.KH2Sora.BodyVol = old
end)

-- anti task 5: x1.5 runs in this hook, after everything that may take the damage away
check.run("hook_anti_damage_last", function()
	swing_on(1); cvars.kh2sora_feature_guard = 1; tick = 5000
	local seen = {}
	_G.KH2Sora.AntiDamage = function(e, d) seen[#seen + 1] = { e, d, e.hseq } end
	local z = ent({ npc = true, pos = AHEAD })
	local s = sora("guard", 10)
	check.eq(take(s, dmginfo(CLUB, z)), true, "blocked"); check.eq(#seen, 0, "nothing to scale")
	s = sora("idle", 10); local d = dmginfo(CLUB, z)
	check.eq(take(s, d), nil); check.eq(#seen, 1); check.eq(seen[1][1], s); check.eq(seen[1][2], d)
	check.eq(seen[1][3], 1, "the reaction is picked from the unscaled damage")
	cvars.kh2sora_feature_hurt = 0
	take(sora("idle", 10), dmginfo(CLUB, z)); check.eq(#seen, 2, "also with the hurt mapping off")
	cvars.kh2sora_feature_hurt = 1; _G.KH2Sora.AntiDamage = nil
	check.eq(take(sora("idle", 10), dmginfo(CLUB, z)), nil, "without sv_anti: main")
end)

-- repel work: a blocked KH2 swing. Its row's RefactSelf decides what its owner does (EXE), not the light push
check.run("hook_rebound", function()
	local REBOUND = require("kh2sora.core.hurt").REBOUND
	cvars.kh2sora_feature_aerialrecovery = 1
	local function case(mode, gfr, inv, refself, air, more)
		tick = tick + 10
		local s, other = sora(mode, gfr, inv), sora(air and "airattack" or "attack", 10)
		if mode == "airrecover" then s.iframes = 12 end
		other.pos = AHEAD
		other.NearestPoint = function(_, p) return p end
		local b = { ent = s, refself = refself }
		for k, v in pairs(more or {}) do b[k] = v end
		_G.KH2Sora.GuardCombo = b
		local r = take(s, dmginfo(CLUB, other)); _G.KH2Sora.GuardCombo = nil
		if not (more and mode == "guard") then check.eq(r, true, "blocked") end
		check.eq(other.vel, nil)
		return other.hseq, other.hreact, b
	end
	for _, m in ipairs({ { "guard", 10 }, { "reflect", 10 }, { "airrecover", 5 } }) do
		local n, r, b = case(m[1], m[2], 0, 0)
		check.eq(n, 1, m[1]); check.eq(r, REBOUND, m[1]); check.eq(b.met, true)
		n, r = case(m[1], m[2], 0, 0, true); check.eq(n, 1); check.eq(r, REBOUND, m[1] .. ", he swings in the air")
		n, r, b = case(m[1], m[2], 0, 2); check.eq(n, 0, m[1] .. ": RefactSelf 2 goes on"); check.eq(b.met, true, "it still connected")
		n, r = case(m[1], m[2], 0, nil); check.eq(n, 1); check.eq(r, 0x0C, m[1] .. ": an old build keeps the push")
	end
	-- with magic / Limit / the body hits: a Type 1 row goes through a Guard and only meets the Aerial Recovery bubble (RefactSelf 2: he goes
	-- on, it connected); a spell or projectile meets nothing of its caster's
	for _, c in ipairs({ { "guard", 10, nil }, { "airrecover", 5, true } }) do
		local n, _, b = case(c[1], c[2], 0, 2, false, { magic = true })
		check.eq(n, 0, c[1]); check.eq(b.met, c[3], c[1] .. ": Type 1")
		n, _, b = case(c[1], c[2], 0, nil, false, { magic = true, spell = true, vol = { c = { x = 0, y = 100, z = 0 }, r = 80, h = 80 } })
		check.eq(n, 0, c[1]); check.eq(b.met, nil, c[1] .. ": a spell")
	end
	local n, _, b = case("guard", 45, 40, 0)
	check.eq(n, 0, "the 80 frames: no attack of mine meets his"); check.eq(b.met, nil)
	consent = false
	check.eq((case("guard", 10, 0, 0)), 0, "no consent: nothing happens to him")
	consent = true
	cvars.kh2sora_feature_aerialrecovery = nil
end)

-- Data Axel plan Task 7: KH2's "nothing can hurt him" for a boss's script (EXE)
check.run("HurtStar: a roll, the 80 GFR after a block (from the block on), Reflect's barrier, Leaf Bracer; not a free, a guarding or a flinching one", function()
	local K = _G.KH2Sora
	local guard = cvars.kh2sora_feature_guard
	cvars.kh2sora_feature_guard = 1
	check.eq(K.HurtStar(sora("idle", 5)), false); check.eq(K.HurtStar(sora("flinch", 5)), false)
	check.eq(K.HurtStar(sora("guard", 10)), false, "holding his Guard: KH2's fire burns him")
	local s = sora("roll", 5); s.iframes = 12; check.eq(K.HurtStar(s), true, "a roll")
	K.LimitStale = function(p) return p == s end; check.eq(K.HurtStar(s), false, "a Limit whose player has gone quiet"); K.LimitStale = nil
	check.eq(K.HurtStar(sora("guard", 45, 40)), true, "after a block")
	s = sora("guard", 10); s.bseq, s.bdone, s.kh2sora_block_tick = 1, 0, tick; check.eq(K.HurtStar(s), true, "a block of this tick")
	s.bdone = 1; check.eq(K.HurtStar(s), false)
	for _, n in ipairs({ "ReflectUp", "LeafOn" }) do
		s = sora("idle", 5)
		K[n] = function(p) return p == s end; check.eq(K.HurtStar(s), true, n); check.eq(K.HurtStar(sora("idle", 5)), false, "another one's"); K[n] = nil
	end
	check.eq(K.HurtStar(ent({ player = true })), false, "no Sora")
	cvars.kh2sora_feature_guard = guard
end)
