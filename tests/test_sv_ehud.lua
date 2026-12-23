-- sv_ehud.lua under GMod stubs (HUD H3 task 20): each Sora is told the health of HIS target only, on a change, at most
-- 10 times a second; 4 players.
local check = require("lib.check")

local function rig()
	local S = { now = 10, cv = { kh2sora_feature_hud = 1, kh2sora_pvp = 0, kh2sora_debug_hud = 1 }, sent = {}, logs = {}, plys = {}, duel = {} }
	_G.SERVER, _G.CLIENT = true, false
	_G.NULL = { nul = true }
	_G.IsValid = function(e) return e ~= nil and not e.nul and not e.gone end
	_G.CurTime = function() return S.now end
	_G.GetConVar = function(n) return { GetBool = function() return S.cv[n] == 1 end } end
	_G.util = { AddNetworkString = function(n) S.str = n end }
	_G.hook = { Add = function(ev, _, fn) if ev == "Think" then S.think = fn else S.spawn = fn end end }
	_G.player = { GetAll = function() return S.plys end }
	local m
	_G.net = require("lib.netend_stub")({ Start = function() m = {} end, WriteUInt = function(v, b) assert(v >= 0 and v < 2 ^ b); m[#m + 1] = v end, WriteInt = function(v) m[#m + 1] = v end,
		Send = function(p) S.sent[#S.sent + 1] = { p = p, unpack(m) } end })
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.KH2Sora = { Log = function(f, ...) S.logs[#S.logs + 1] = string.format(f, ...) end, IsSora = function(p) return p.sora end,
		DuelCanHit = function(a, b) return S.duel[a] == b end }
	dofile("addon/kh2sora/lua/kh2sora/sv_ehud.lua")
	function S.ent(id, hp, max, ply)
		local e = { hp = hp, max = max, lock = _G.NULL, sora = ply }
		function e:EntIndex() return id end
		function e:Health() return self.hp end
		function e:GetMaxHealth() return self.max end
		function e:IsPlayer() return ply ~= nil end
		function e:IsNPC() return ply == nil end
		if ply ~= nil then
			function e:GetLockTarget() return self.lock end
			S.plys[#S.plys + 1] = e
		end
		return e
	end
	function S.tick(n, f) for _ = 1, n or 1 do if f then f() end S.think(); S.now = S.now + 1 / 66 end end
	function S.of(p) local n, l = 0, nil; for _, x in ipairs(S.sent) do if x.p == p then n = n + 1; l = x end end return n, l end
	return S
end

check.run("test_sv_ehud_who", function()
	local S = rig()
	local a, b, c, d = S.ent(1, 100, 100, true), S.ent(2, 100, 100, true), S.ent(3, 100, 100, true), S.ent(4, 100, 100, false)
	local z1, z2 = S.ent(70, 50, 50), S.ent(71, 500, 500)
	S.tick(5); check.eq(#S.sent, 0, "nobody locks: nothing")
	a.lock, b.lock, d.lock = z1, z2, z1
	S.tick(5)
	local n, l = S.of(a); check.eq(n, 1); check.eq(l[1], 70); check.eq(l[2], 50); check.eq(l[3], 50)
	n, l = S.of(b); check.eq(n, 1); check.eq(l[1], 71); check.eq(S.of(c), 0, "locks nothing"); check.eq(S.of(d), 0, "not Sora")
	a.lock = z2; S.tick(); n, l = S.of(a); check.eq(n, 2, "switch: at once"); check.eq(l[1], 71)
	z2.gone = true; S.tick(); n, l = S.of(a); check.eq(l[1], 0, "removed"); n, l = S.of(b); check.eq(l[1], 0); S.tick(20); check.eq(S.of(b), 2, "said once")
	check.eq(S.logs[#S.logs]:find("target=none hp=0 max=0", 1, true) ~= nil, true)
end)

check.run("test_sv_ehud_rate", function() -- health changing every tick for 10 s, two Soras on one target
	local S = rig()
	local a, b = S.ent(1, 100, 100, true), S.ent(2, 100, 100, true); S.ent(3, 100, 100, true); S.ent(4, 100, 100, true)
	local z = S.ent(70, 5000, 5000); a.lock, b.lock = z, z
	S.tick(660, function() z.hp = z.hp - 1 end)
	check.eq(S.of(a) <= 101 and S.of(a) >= 80, true, "a: " .. S.of(a)); check.eq(S.of(b) <= 101, true)
	S.tick(10); local _, l = S.of(a); check.eq(l[2], z.hp, "the last value arrives"); local n = #S.sent; S.tick(60); check.eq(#S.sent, n, "still: nothing")
end)

check.run("test_sv_ehud_player", function()
	local S = rig()
	local a, b = S.ent(1, 100, 100, true), S.ent(2, 80, 100, true); S.ent(3, 100, 100, true); a.lock = b
	S.tick(3); check.eq(#S.sent, 0, "no pvp"); S.cv.kh2sora_pvp = 1; S.tick(); local _, l = S.of(a); check.eq(l[2], 80)
	KH2Sora.BossFriends = function(x, y) return x == a and y == b end; S.tick(); _, l = S.of(a); check.eq(l[1], 0, "a friend in a boss fight")
	KH2Sora.BossFriends = nil; S.tick(); _, l = S.of(a); check.eq(l[2], 80)
	S.cv.kh2sora_pvp = 0; S.tick(); _, l = S.of(a); check.eq(l[1], 0); S.duel[a] = b; S.tick(); _, l = S.of(a); check.eq(l[1], 2, "duel opponent"); check.eq(S.of(b), 0)
end)

check.run("test_sv_ehud_reuse", function()
	local S = rig()
	local a = S.ent(1, 100, 100, true); a.lock = S.ent(70, 50, 50); S.tick(); a.lock = S.ent(70, 50, 50); S.tick()
	check.eq(S.of(a), 2, "the same index, another entity"); S.cv.kh2sora_feature_hud = 0; a.lock.hp = 10; S.tick(20); check.eq(S.of(a), 2, "feature 0: nothing")
end)

check.run("test_sv_ehud_odd_health", function()
	local S = rig()
	local a, b, c = S.ent(1, 100, 100, true), S.ent(2, 100, 100, true), S.ent(3, 100, 100, true)
	local z = S.ent(70, 0, 0); a.lock = z
	S.tick(10); check.eq(#S.sent, 0, "a NextBot that reports 0 / 0: no bar")
	z.hp = 40; S.tick(); local _, l = S.of(a); check.eq(l[2], 40); check.eq(l[3], 40); z.hp = 0; S.tick(20); _, l = S.of(a); check.eq(l[1], 70); check.eq(l[2], 0); check.eq(l[3], 40, "killed")
	local y = S.ent(71, 1000, 50); a.lock, b.lock = y, y; S.tick(); y.hp = 960; S.tick(20)
	_, l = S.of(a); check.eq(l[2], 960); check.eq(l[3], 1000, "SetHealth without SetMaxHealth"); _, l = S.of(b); check.eq(l[3], 1000)
	c.lock = y; S.tick(); _, l = S.of(c); check.eq(l[2], 960); check.eq(l[3], 1000, "one max for everyone who locks it")
	a.lock = S.ent(71, 60, 50); S.tick(); _, l = S.of(a); check.eq(l[3], 60, "the index again, another entity: nothing kept")
	S.cv.kh2sora_pvp = 1; b.hp = 300; c.lock = b; S.tick(); _, l = S.of(c); check.eq(l[3], 300); c.lock = _G.NULL; S.tick()
	b.hp = 100; S.spawn(b); c.lock = b; S.tick(); _, l = S.of(c); check.eq(l[3], 100, "respawned while nobody looked")
end)
