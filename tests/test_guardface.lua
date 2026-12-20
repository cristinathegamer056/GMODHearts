-- fbguard: the Guard faces the locked target, else the auto target (kh2sora_feature_guardface): the real sh_move.lua as server and as client under
-- tests/lib/move_harness.lua, one command stream. Data: tests/fixtures/combat_ref.lua.
local check = require("lib.check")
local H = require("lib.move_harness")
local ref, root = require("fixtures.combat_ref"), require("fixtures.root_ref")
local IN = H.IN
local TRIG = { [0] = { 0, 200 }, [90] = { 200, 0 }, [180] = { 0, -200 }, [-90] = { -200, 0 } }

local function target(r, deg, o)
	local e = H.ent({ pos = H.Vector(0, 0, 0), index = o and o.id or 50 })
	local a = TRIG[deg]
	local c = { id = 50, x = a[1], y = 80, z = a[2], r = 30, h = 60, alive = true, kind = "npc", ent = e,
		aim = { dx = a[1], dz = a[2], dist = 200, dy = 0, radius = 30 } }
	for k, v in pairs(o or {}) do c[k] = v end
	r.cands, r.byId = { c }, { [50] = e }
	return e, c
end
local function realm(server, cv)
	local c = { kh2sora_feature_guard = 1, kh2sora_feature_guardface = 1, kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1, kh2sora_feature_roll = 1,
		kh2sora_debug_move = 1 }
	for k, v in pairs(cv or {}) do c[k] = v end
	return H.realm({ server = server, cvars = c, gen = { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = ref.motion, atkp = ref.atkp or {} },
		["kh2sora/gen/rootmotion.lua"] = root } })
end
-- becomes ready, presses the Guard once -> the step it started on
local function guard(r)
	local at
	for i = 1, 30 do
		for _, s in ipairs(r:cmd({ keys = i > 10 and i < 14 and IN.SPEED or 0 })) do at = at or s.ev.guard_start and s or nil end
	end
	return at
end
local function deg(y) return math.floor(math.deg(y) + 0.5) % 360 end

for _, side in ipairs({ "server", "client" }) do
	local server = side == "server"
	check.run("with a lock he faces it on the start step: " .. side, function()
		for d in pairs(TRIG) do
			local r = realm(server)
			r.ply:SetLockTarget((target(r, d)))
			local s = guard(r)
			check.eq(s ~= nil, true, "a Guard"); check.eq(deg(s.yaw), d % 360); check.eq(r.ply:GetLockTarget() ~= nil, true, "the lock stays")
		end
	end)
	check.run("without a lock he faces the auto target, as KH2; the lock goes first: " .. side, function()
		for _, d in ipairs({ 0, 90, -90 }) do
			local r = realm(server); target(r, d)
			check.eq(deg(guard(r).yaw), d % 360, "auto target at " .. d); check.eq(r.ply:GetLockTarget(), r.env.NULL, "no lock made")
		end
		local r = realm(server); local near = target(r, 90); local c1, e1 = r.cands[1], near
		local far = target(r, -90, { id = 51 }); local c2 = r.cands[1]
		r.cands, r.byId = { c1, c2 }, { [50] = e1, [51] = far }; r.ply:SetLockTarget(far)
		check.eq(deg(guard(r).yaw), 270, "the lock, not the auto target")
	end)
	check.run("nobody there, the switch off, a dead or gone target: as before: " .. side, function()
		local r = realm(server); r.cands, r.byId = {}, {}
		check.eq(guard(r).yaw, 0, "no target")
		r = realm(server); target(r, 90, { alive = false })
		check.eq(guard(r).yaw, 0, "a dead one, no lock")
		r = realm(server, { kh2sora_feature_guardface = 0 }); target(r, 90)
		check.eq(guard(r).yaw, 0, "off, no lock")
		r = realm(server, { kh2sora_feature_guardface = 0 }); r.ply:SetLockTarget((target(r, 90)))
		check.eq(guard(r).yaw, 0, "off")
		r = realm(server); r.ply:SetLockTarget((target(r, 90, { alive = false })))
		check.eq(guard(r).yaw, 0, "dead"); check.eq(r.ply:GetLockTarget(), r.env.NULL)
		r = realm(server); local e = target(r, 90); r.ply:SetLockTarget(e); e.valid = false; r.cands, r.byId = {}, {}
		check.eq(guard(r).yaw, 0, "removed")
		r = realm(server); r.ply:SetLockTarget((target(r, 90))); r.cands = {}
		check.eq(guard(r).yaw, 0, "no candidate any more")
	end)
end

check.run("server and client agree, also after the client plays the commands again", function()
	local a, b = realm(true), realm(false)
	for _, r in ipairs({ a, b }) do r.ply:SetLockTarget((target(r, 180))) end
	local function key(r) return r.ply:GetMode() .. " " .. r.ply:GetModeGFR() .. " " .. string.format("%.6f", r.ply:GetYaw()) end
	local save
	for i = 1, 60 do
		local c = { keys = i > 10 and i < 14 and IN.SPEED or 0, n = i }
		if i == 9 then save = b:save() end
		a:cmd(c) b:cmd(c)
		check.eq(key(b), key(a), "command " .. i)
	end
	b:restore(save)
	for i = 9, 60 do b:cmd({ keys = i > 10 and i < 14 and IN.SPEED or 0, n = i }) end
	check.eq(key(b), key(a), "predicted again")
	local n = 0
	for _, l in ipairs(a.logs) do if l:find("GUARD turn from=") then n = n + 1 end end
	check.eq(n, 1, "one log line")
end)
