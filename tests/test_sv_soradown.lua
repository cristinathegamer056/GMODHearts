-- sh_soradown.lua + sv_soradown.lua under small GMod stubs (D-BOSS-80 to 84): the blow that takes a fighter's last HP does not kill him; he is
-- down (1 HP, no control, nothing hurts or heals him) until the full white or his own press, then GMod's death comes once, by the boss.
local check = require("lib.check")
local hooks, logs, now, tick, players, calls, noDamage = {}, {}, 100, 0, {}, {}, false
_G.SERVER, _G.CLIENT = true, false
_G.IN_ATTACK, _G.IN_ATTACK2, _G.IN_JUMP, _G.FL_NOTARGET, _G.DMG_NEVERGIB, _G.DMG_SLASH = 1, 2048, 2, 65536, 4096, 4
_G.CurTime = function() return now end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
_G.game = { GetWorld = function() return "world" end }
local gm = {}
_G.gmod = { GetGamemode = function() return gm end }
local function run(ev, ...) for k, fn in pairs(hooks) do if k:find("^" .. ev .. "/") then local r = fn(...); if r ~= nil then return r end end end end
_G.DamageInfo = function()
	local d = { force = "?" }
	for _, k in ipairs({ "Attacker", "Inflictor", "Damage", "DamageType", "DamageForce" }) do
		d["Set" .. k] = function(s, v) s[k] = v end
		d["Get" .. k] = function(s) return s[k] end
	end
	return d
end
local roxas = { name = "roxas" }
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function(p) return p.sora end,
	Reset = function(p, why) calls[#calls + 1] = "reset " .. why; p.yaw = 0 end,
	SoundSrv = { ko = function() calls[#calls + 1] = "ko" end },
	BossFighter = function(p) if p.boss then return "roxas" end end,
	BossDown = function(p, t0) calls[#calls + 1] = "down"; p.boss = nil; p.health = 330 end } -- (sv_boss.lua: out; his own health is given back)
local function sora(id)
	local p = { id = id, health = 40, armor = 0, alive = true, sora = true, boss = true, yaw = 77, nw2 = {}, flags = {}, deaths = {}, spawns = 0, isp = true }
	function p:IsPlayer() return true end
	function p:EntIndex() return self.id end
	function p:UserID() return self.id end
	function p:Alive() return self.alive end
	function p:Health() return self.health end
	function p:SetHealth(h) self.health = h end
	function p:Armor() return self.armor end
	function p:SetArmor(a) self.armor = a end
	function p:GetYaw() return self.yaw end
	function p:SetYaw(y) self.yaw = y end
	function p:SetNW2Float(k, v) self.nw2[k] = v end
	function p:SetNW2String(k, v) self.nw2[k] = v end
	function p:GetNW2Float(k, d) return self.nw2[k] or d end
	function p:IsFlagSet(f) return self.flags[f] == true end
	function p:SetNoTarget(b) self.flags[FL_NOTARGET] = b end
	function p:die(att) self.alive = false; self.deaths[#self.deaths + 1] = att; self.NextSpawnTime = now + 2; run("PlayerDeath", self) end
	function p:TakeDamageInfo(d)
		if self.scale then d:SetDamage(d:GetDamage() * self.scale) end -- another addon
		if noDamage or run("EntityTakeDamage", self, d) then return end
		if not KH2Sora.DownTake(self, d) and self.armor > 0 then d:SetDamage(d:GetDamage() * 0.2) end
		self.health = self.health - math.floor(d:GetDamage())
		if self.health <= 0 then self:die(d:GetAttacker()) end
	end
	function p:Kill() self:die("himself") end
	players[#players + 1] = p
	return p
end
_G.player = { GetAll = function() return players end }
local function blow(p, n, att)
	local d = DamageInfo()
	d:SetAttacker(att or roxas); d:SetInflictor(att or roxas); d:SetDamage(n); d:SetDamageType(DMG_SLASH)
	p:TakeDamageInfo(d)
end
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_soradown.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_soradown.lua"))()
local function step(p, keys, n)
	for _ = 1, n or 1 do
		now = now + 1 / 60
		local c = { b = keys or 0 }
		function c:GetButtons() return self.b end
		function c:SetButtons(b) self.b = b end
		function c:ClearMovement() self.still = true end
		function c:SetImpulse() end
		p.cmd = c
		run("StartCommand", p, c)
		run("Tick")
	end
end

check.run("a blow he survives is GMod's own business; the last one: no death, out of the fight, 1 HP, the KO voice, his facing kept", function()
	local p = sora(1)
	blow(p, 12); check.eq(p.health, 28); check.eq(KH2Sora.DownT0(p), 0)
	blow(p, 28)
	check.eq(p.alive, true); check.eq(#p.deaths, 0); check.eq(p.health, 1, "not what the end of the fight gave back"); check.eq(p.yaw, 77)
	check.eq(table.concat(calls, ","), "reset death,ko,down"); check.eq(KH2Sora.DownT0(p), now); check.eq(p.nw2.kh2sora_downb, "roxas"); check.eq(KH2Sora.FightOver(p), true)
	check.eq(p.flags[FL_NOTARGET], true, "nobody goes for him")
	step(p, IN_ATTACK, 100)
	check.eq(p.cmd.b, 0, "no button"); check.eq(p.cmd.still, true)
	blow(p, 50, { name = "zombie" }); check.eq(p.health, 1); check.eq(p.alive, true, "nothing hurts him")
	p.health = 60; step(p, IN_ATTACK); check.eq(p.health, 1, "nor heals him")
	check.eq(run("PlayerSwitchWeapon", p), true); check.eq(run("PlayerNoClip", p, true), false)
	step(p, IN_ATTACK, 136); check.eq(p.alive, true)
	step(p, 0, 5)
	check.eq(#p.deaths, 1, "once"); check.eq(p.deaths[1], roxas, "by him"); check.eq(p.alive, false)
	check.eq(KH2Sora.DownT0(p), 0); check.eq(p.flags[FL_NOTARGET], false); check.eq(p.NextSpawnTime <= now, true, "he may go on at once")
	step(p, 0, 400); check.eq(#p.deaths, 1)
end)

check.run("his press under the full white: dead at once, and the button is his again for GMod's respawn", function()
	local p = sora(2)
	blow(p, 99); step(p, IN_ATTACK, 5); step(p, 0, 5); step(p, IN_ATTACK, 5); check.eq(p.alive, true, "the fight's last presses")
	step(p, 0, 60); step(p, IN_JUMP, 5); check.eq(p.alive, true, "not yet white")
	step(p, IN_JUMP, 152); check.eq(p.alive, true, "held since before; mashing in the first white does not end it"); step(p); step(p, IN_JUMP)
	check.eq(p.alive, false); check.eq(p.cmd.b, 0); check.eq(p.deaths[1], roxas)
	step(p, IN_JUMP); check.eq(p.cmd.b, IN_JUMP)
end)

check.run("armour first, as the gamemode takes it; not in a boss fight: an ordinary death, at once", function()
	gm.HandlePlayerArmorReduction = function(_, p, d) p.armor = p.armor - 40; d:SetDamage(d:GetDamage() * 0.2) end
	local p = sora(3); p.armor = 100
	blow(p, 50); check.eq(p.health, 30, "ten got through, and only once"); check.eq(p.armor, 60)
	p.armor = 0; p.boss = nil
	blow(p, 50); check.eq(p.alive, false); check.eq(#p.deaths, 1); check.eq(p.nw2.kh2sora_down, nil)
	gm.HandlePlayerArmorReduction = nil
end)

check.run("nobody stays like that: a killed boss entity, god mode, no more Sora, another death, a new life, he leaves, an error", function()
	local p = sora(4)
	local gone = { name = "roxas" }
	blow(p, 99, gone); gone.removed = true; step(p, 0, 241); check.eq(p.deaths[1], "world", "a map cleanup took the boss")
	p = sora(5); blow(p, 99); noDamage = true; step(p, 0, 241); noDamage = false; check.eq(p.alive, false, "god mode: killed all the same")
	p = sora(6); blow(p, 99); p.sora = false; step(p); check.eq(p.alive, false)
	p = sora(7); blow(p, 99); p:Kill(); check.eq(KH2Sora.DownT0(p), 0); step(p, 0, 300); check.eq(#p.deaths, 1, "kill in the console")
	p = sora(8); blow(p, 99); run("PlayerSpawn", p); check.eq(KH2Sora.DownT0(p), 0); check.eq(p.flags[FL_NOTARGET], false); step(p, 0, 300); check.eq(#p.deaths, 0)
	p = sora(9); blow(p, 99); run("PlayerDisconnected", p); p.removed = true; step(players[1], 0, 300)
	p = sora(10); blow(p, 99); p.TakeDamageInfo = function() error("another addon") end; step(p, 0, 241); check.eq(p.alive, false)
	p = sora(11); p.nw2.kh2sora_down = now; step(p, 0, 361); check.eq(p.alive, false, "the file was loaded again: nobody remembers him but the network")
end)

check.run("review: an error in any step of his fall leaves him looked after; nothing but the network or only our table knows him: too", function()
	for _, k in ipairs({ "Reset", "BossDown" }) do
		local was = KH2Sora[k]
		KH2Sora[k] = function() error("broken " .. k) end
		local p = sora(20)
		blow(p, 99); KH2Sora[k] = was
		check.eq(p.alive, true); check.eq(p.health, 1, k); check.eq(KH2Sora.DownT0(p), now); check.eq(p.flags[FL_NOTARGET], true)
		step(p, 0, 241); check.eq(#p.deaths, 1, k); check.eq(p.deaths[1], roxas)
	end
	local p = sora(21); blow(p, 99); p.nw2.kh2sora_down = 0; step(p, 0, 241)
	check.eq(p.alive, false, "somebody cleared the network value"); check.eq(p.flags[FL_NOTARGET], false)
end)

check.run("review: an addon that makes his damage smaller does not change who beat him; one that revives him in his death: one death", function()
	local p = sora(22); blow(p, 99); p.scale = 0.1; step(p, 0, 241)
	check.eq(#p.deaths, 1); check.eq(p.deaths[1], roxas)
	for _, first in ipairs({ "PlayerDeath/a_revive", "PlayerDeath/zz_revive" }) do -- (before or after ours)
		p = sora(23); blow(p, 99)
		hooks[first] = function(q) if q == p then q.alive, q.health = true, 100; run("PlayerSpawn", q) end end
		step(p, 0, 241); hooks[first] = nil
		check.eq(#p.deaths, 1); check.eq(p.alive, true); check.eq(p.health, 100); check.eq(KH2Sora.DownT0(p), 0); check.eq(p.flags[FL_NOTARGET], false)
		blow(p, 10); check.eq(p.health, 90, "an ordinary player again")
	end
end)

check.run("review: what he still holds when the time is up does not respawn him: only after he let it go; what he presses new does", function()
	local p = sora(30)
	blow(p, 99); step(p, IN_ATTACK, 245)
	check.eq(p.alive, false); check.eq(#p.deaths, 1); check.eq(p.cmd.b, 0)
	step(p, IN_ATTACK, 100); check.eq(p.cmd.b, 0, "still the same press")
	step(p, IN_ATTACK + IN_JUMP + 8); check.eq(p.cmd.b, IN_JUMP + 8, "another button is his")
	step(p, 0); step(p, IN_ATTACK); check.eq(p.cmd.b, IN_ATTACK, "let go and pressed again")
	step(p, IN_ATTACK); check.eq(p.cmd.b, IN_ATTACK)
	p = sora(31); blow(p, 99); step(p, IN_ATTACK, 30); p:Kill(); step(p, IN_ATTACK); check.eq(p.cmd.b, 0, "killed some other way: the same")
end)

check.run("review: the damage of his death is no silly number", function()
	local p = sora(32); blow(p, 99)
	local take, n = p.TakeDamageInfo, nil
	p.TakeDamageInfo = function(q, d) n = d:GetDamage(); return take(q, d) end
	step(p, 0, 241); check.eq(n, 10000); check.eq(p.alive, false)
end)
