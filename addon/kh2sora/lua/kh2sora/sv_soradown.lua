-- Sora beaten by a boss, server (D-BOSS-80 to 84; core/soradown.lua, sh_soradown.lua). KH2 runs its game over event at 0 HP; ours: the blow that
-- would kill a fighter of a boss fight leaves him 1 HP and "down": out of the fight (sv_boss.lua: D-BOSS-47 counts from here), his form and his
-- moves dropped (KH2Sora.Reset, what his death does), the KO voice, no control, no damage, no healing, no NPC goes for him. GMod's death comes
-- under the full white (SoraDown.DIE), or, from the first moment of the full white, when he presses a respawn button (SoraDown.press): one death, by the boss, so kill notices and
-- other addons' death hooks see it once and then. Every other death (sandbox, duels, `kill`, no boss fight) is GMod's as before.
--   KH2Sora.DownTake(ply, dmg) -> true | nil     sv_hurt.lua, the engine's last question before his health goes: after god mode, Guard, Damage
--       Control, Second Chance and Once More. true = the gamemode's armour has been asked here already
-- Never for ever: each server tick looks after him: dead, a new life, gone, no more Sora, an error, at most SoraDown.LIMIT.
-- Logs: "DOWN ply=%d by=%s", "DOWN end ply=%d why=time|press|unsora|limit|killed|spawn t=%.2f", "DOWN ERROR .."
KH2Sora = KH2Sora or {}
local SoraDown = include("kh2sora/core/soradown.lua")
local Support = include("kh2sora/core/support.lua")
assert(SoraDown and Support, "kh2sora: core/soradown.lua or core/support.lua did not load")

local GFR = 60
local downs = setmetatable({}, { __mode = "k" }) -- player -> { t0, att, type, keys, press, nt }

local KEYS = bit.bor(IN_ATTACK, IN_ATTACK2, IN_JUMP) -- GM:PlayerDeathThink's
local still = setmetatable({}, { __mode = "k" }) -- player -> those of KEYS he has held since he was down: not his until he lets go of them
local function clear(p, why)
	local s = downs[p]
	downs[p] = nil
	if not IsValid(p) then return end
	if s and why ~= "press" and (s.held or 0) ~= 0 then still[p] = s.held end
	local t0 = KH2Sora.DownT0(p)
	if t0 > 0 then p:SetNW2Float("kh2sora_down", 0) end
	if s and not s.nt then p:SetNoTarget(false) end
	if s or t0 > 0 then KH2Sora.Log("DOWN end ply=%d why=%s t=%.2f", p:EntIndex(), why, CurTime() - (s and s.t0 or t0)) end
end
-- one step of his fall: an error in it stops nothing of the rest
local function try(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then KH2Sora.Log("DOWN ERROR %s", tostring(err)) end
end

local ALL = 10000 -- ours: far more than he has, so that no addon that makes damage smaller leaves him alive (GMod would then see him kill himself)
local function die(p, why)
	local s = downs[p] or {}
	s.dying, p.kh2sora_dying = true, true
	try(function()
		local by = IsValid(s.att) and s.att or game.GetWorld()
		p:SetArmor(0)
		local d = DamageInfo()
		d:SetAttacker(by); d:SetInflictor(by)
		d:SetDamageType(bit.bor(s.type or 0, DMG_NEVERGIB))
		d:SetDamage(ALL)
		d:SetDamageForce(Vector(0, 0, 0))
		p:TakeDamageInfo(d)
	end)
	if not s.died and p:Alive() then p:Kill() end -- (god mode, another addon); died: he is alive again already, an addon's doing
	p.kh2sora_dying = nil
	clear(p, why)
	if p.NextSpawnTime then p.NextSpawnTime = math.min(p.NextSpawnTime, CurTime()) end -- the gamemode's wait has run while he lay there
end

-- known to the network and to the table before anything that could fail: from here on the Tick looks after him
local function start(p, name, dmg)
	local t0 = CurTime()
	p:SetNW2Float("kh2sora_down", t0)
	downs[p] = { t0 = t0, att = dmg:GetAttacker(), type = dmg:GetDamageType(), keys = {}, nt = p:IsFlagSet(FL_NOTARGET) }
	KH2Sora.Log("DOWN ply=%d by=%s", p:EntIndex(), name)
	local yaw = p:GetYaw()
	try(p.SetNoTarget, p, true)
	try(p.SetNW2String, p, "kh2sora_downb", name)
	try(KH2Sora.Reset, p, "death")
	try(p.SetYaw, p, yaw) -- (his body's facing, not his eye's)
	if KH2Sora.SoundSrv then try(KH2Sora.SoundSrv.ko, p) end -- (sv_death.lua: not again at his death)
	try(KH2Sora.BossDown, p)
	p:SetHealth(1)
end

function KH2Sora.DownTake(p, dmg)
	if downs[p] or p.kh2sora_dying then return nil end
	local name = KH2Sora.BossFighter and KH2Sora.BossFighter(p)
	if not name then return nil end
	local asked
	if p:Armor() > 0 then
		local gm = gmod.GetGamemode()
		if gm and gm.HandlePlayerArmorReduction then gm:HandlePlayerArmorReduction(p, dmg); asked = true end
	end
	-- the engine takes whole points and keeps the rest for later hits: counted here, so what it takes is what is asked
	local n, rest = Support.whole(dmg:GetDamage(), p.kh2sora_dmg_rest)
	p.kh2sora_dmg_rest = rest
	if SoraDown.deadly(n, p:Health()) then
		dmg:SetDamage(0)
		start(p, name, dmg)
	else dmg:SetDamage(n) end
	return asked
end

hook.Add("EntityTakeDamage", "kh2sora_soradown", function(p)
	if downs[p] and not p.kh2sora_dying then return true end
end)
local function no(p) if downs[p] then return true end end
hook.Add("PlayerSwitchWeapon", "kh2sora_soradown", no)
hook.Add("PlayerNoClip", "kh2sora_soradown", function(p) if downs[p] then return false end end)
hook.Add("StartCommand", "kh2sora_soradown", function(p, cmd)
	local s, b = downs[p], cmd:GetButtons()
	if not s then
		if still[p] then
			local h = bit.band(still[p], b)
			still[p] = h ~= 0 and h or nil
			cmd:SetButtons(bit.band(b, bit.bnot(h)))
		end
		return
	end
	s.held = bit.band(b, KEYS)
	if SoraDown.press(s.keys, s.held ~= 0, (CurTime() - s.t0) * GFR) then s.press = true end
	-- let go here, so that after his own press (die "press") the next command's is a new one: with it GMod's own respawn (GM:PlayerDeathThink) takes him
	cmd:SetButtons(0); cmd:ClearMovement(); cmd:SetImpulse(0)
end)

local function look(p, s)
	if not p:Alive() then return clear(p, "killed") end
	if p:Health() > 1 then p:SetHealth(1) end
	local t = CurTime() - s.t0
	local why = not KH2Sora.IsSora(p) and "unsora" or s.press and "press" or t * GFR >= SoraDown.DIE and "time" or t > SoraDown.LIMIT and "limit"
	if why then die(p, why) end
end
hook.Add("Tick", "kh2sora_soradown", function()
	local all = {}
	for p in pairs(downs) do all[p] = true end
	for _, p in ipairs(player.GetAll()) do if IsValid(p) and KH2Sora.DownT0(p) > 0 then all[p] = true end end
	for p in pairs(all) do
		if IsValid(p) then
			local s = downs[p]
			if not s then s = { t0 = KH2Sora.DownT0(p), keys = {} }; downs[p] = s end -- (this file was loaded again)
			local ok, err = pcall(look, p, s)
			if not ok then
				KH2Sora.Log("DOWN ERROR %s", tostring(err))
				p.kh2sora_dying = nil
				clear(p, "error")
				if not s.died and p:Alive() then p:Kill() end
			end
		else downs[p] = nil end
	end
end)
-- his death or his next life, from us (die: s.died) or from anybody else
local function over(why)
	return function(p)
		local s = downs[p]
		if s then s.died = true end
		if s and not s.dying then clear(p, why) end
	end
end
hook.Add("PlayerDeath", "kh2sora_soradown", over("killed"))
hook.Add("PlayerSilentDeath", "kh2sora_soradown", over("killed"))
hook.Add("PlayerSpawn", "kh2sora_soradown", function(p)
	p.kh2sora_dying = nil
	over("spawn")(p)
end)
hook.Add("PlayerDisconnected", "kh2sora_soradown", function(p) downs[p] = nil end)
