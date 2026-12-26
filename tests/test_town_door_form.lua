-- Through a dark door of Twilight Town in a Drive Form, a Limit, on the skateboard (sv_town.lua TownBring; D-TOWN-15): the real Move hook, sv_drive, sv_mp,
-- sv_limit of lib/move_world.lua. That the doors use it: test_town_many.lua.
local check = require("lib.check")
local X = require("lib.move_world")
local fixture = require("fixtures.combat_ref")
local V, IN = X.V, X.IN
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end

local function world()
	local c = {} for k, v in pairs(cv) do c[k] = v end
	for _, n in ipairs({ "drive", "magic", "board", "limit", "items" }) do c["kh2sora_feature_" .. n] = 1 end
	local W = X.new({ server = true, cv = c, gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } } })
	local K, E = W.K, W.env
	K.TownLoad, K.Town, K.IsTownGround, K.TownPlain, K.InBossFight = require("kh2sora.core.townload"), { HOME = 1, FLOOR = -4 }, function() end, function() return false end, function() return false end
	E.ents = setmetatable({ FindInBox = function() return {} end, FindByClass = function() return {} end }, { __index = E.ents })
	E.include("kh2sora/sh_townarena.lua") E.game.GetMap = function() return "gm_construct" end E.include("kh2sora/sv_town.lua") -- (another map: only its functions are there)
	K.FormData = { true, true, true, true, true, true }
	local p = W:player({ pos = { 0, 0, 0 } })
	p.SetEyeAngles, p.SetLocalVelocity = function(s) s.eye = 0 end, function() end
	p.SetMoveType = function(s, m) s.movetype = m end
	local function go(n, k) for _ = 1, n do local a = {} for x, y in pairs(k or {}) do a[x] = y end W:cmd(p, a) W:tick() end end
	go(10)
	return W, K, p, go
end
local function inForm(p, form) p.kh2sora_drive = p.kh2sora_drive or {} local g = p.kh2sora_drive g.pts, g.form, g.left, g.total, g.pending = 200, form, 1000, 2000, false p:SetKS_form(form) end

for _, form in ipairs({ 1, 2, 4, 6 }) do
	check.run("form " .. form .. " goes with him, its gauge, HP and MP as they were; a jump and a stride are over, he stands there", function()
		local W, K, p, go = world()
		inForm(p, form) p.health = 37 go(20, { fwd = 10000 }) go(14, { keys = IN.JUMP, fwd = 10000 })
		check.eq(p:GetKS_form(), form) check.eq(p.pos.z > 5, true)
		if K.MPSet then K.MPSet(p, 41) end
		local left, mp = p.kh2sora_drive.left, p.kh2sora_mp and p.kh2sora_mp.mp
		K.TownBring(p, V(5000, 100, 0), 90)
		check.eq(p.pos.x, 5000) check.eq(p:GetMode(), 0) go(1) check.eq(p:GetKS_form(), form, "in his next step") go(30)
		check.eq(p:GetKS_form(), form) check.eq(p.kh2sora_drive.form, form) check.eq(p.kh2sora_drive.pts, 200) check.eq(p.kh2sora_drive.left < left and p.kh2sora_drive.left > left - 40, true, "only its own time runs")
		check.eq(p.health, 37) if mp then check.eq(p.kh2sora_mp.mp, mp) end
		check.near(p.pos.x, 5000, 0.5) check.near(p.pos.y, 100, 0.5) check.near(p.pos.z, 0, 0.1) check.near(p:GetYaw(), 90, 0.01)
		check.eq(p.kh2sora_held_form, nil, "used up")
	end)
end
check.run("in the dark the form's time stands still, as KH2's does while it loads", function()
	local W, K, p, go = world()
	inForm(p, 1) go(5) local left, dark = p.kh2sora_drive.left, true
	K.TownPassing = function(q) return dark and q == p end go(100) check.eq(p.kh2sora_drive.left, left) dark = false go(10) check.eq(p.kh2sora_drive.left < left, true)
end)
check.run("a change into a form that is cut off costs nothing, at whatever moment; one that is through goes along", function()
	for _, at in ipairs({ 0, 1, 5, 20, 40 }) do
		local W, K, p, go = world()
		K.DriveFill(p, math.huge) go(5) local pts = p.kh2sora_drive.pts check.eq(K.DriveRequest(p, 1, 1, "test"), true) check.eq(p.kh2sora_drive.pts < pts, true) go(at)
		check.eq(p.kh2sora_drive.pending, true, at) K.TownBring(p, V(5000, 0, 0), 0) go(60)
		check.eq(p.kh2sora_drive.pts, pts, at) check.eq(p:GetKS_form(), 0) check.eq(p.kh2sora_drive.pending, nil) check.eq(p.kh2sora_drive.form, 0)
		check.eq(K.DriveRequest(p, 1, 1, "test"), true, "and he can ask again") local n = 0 while p.kh2sora_drive.pending and n < 400 do go(1) n = n + 1 end check.eq(p:GetKS_form(), 1) check.eq(n < 150, true, "ticks: " .. n)
		pts = p.kh2sora_drive.pts K.TownBring(p, V(0, 0, 0), 0) go(20) check.eq(p:GetKS_form(), 1) check.eq(p.kh2sora_drive.pts, pts)
	end
end)
check.run("MP Charge stands still in the dark too", function()
	local W, K, p, go = world()
	go(5) K.MPSet(p, 5) K.MPSpend(p, 30, "test") go(5) local m, dark = p.kh2sora_mp, true
	local function left() local t = {} for k, v in pairs(m) do if type(v) == "number" then t[#t + 1] = k .. v end end table.sort(t) return table.concat(t, " ") end
	local a = left() go(10) check.eq(left() ~= a, true, "it charges: " .. a) a = left() K.TownPassing = function() return dark end go(60) check.eq(left(), a) dark = false go(10) check.eq(left() ~= a, true)
end)
check.run("base Sora stays base Sora; the skateboard ends; a lock-on on somebody back there is gone", function()
	local W, K, p, go = world()
	local foe = W:npc({ pos = { 60, 0, 0 } }) p:SetLockTarget(foe)
	p:SetBoardQ(V(1, require("kh2sora.core.board").REQ.on, 0)) go(6) check.eq(K.BoardMode(p) ~= nil, true) p:SetBoardQ(V(2, require("kh2sora.core.board").REQ.on, 1))
	K.TownBring(p, V(5000, 0, 0), 0) check.eq(p:GetLockTarget() == foe, false) go(20) check.eq(K.BoardMode(p), nil) check.eq(p:GetKS_form(), 0)
end)
