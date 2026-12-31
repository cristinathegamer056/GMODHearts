-- Trinity Limit, what the server believes of a command's number (sh_trinity.lua): how old a row may be, who may still be warped to, who gets a row in a crowd ; and he is moved by somebody else
-- in the middle of it, and where he ends. Through the real Move hook (tests/lib/move_world.lua) ; both sides together: tests/test_trinity_move.lua
local check = require("lib.check")
local X = require("lib.move_world")
local PH = require("kh2sora.core.presshold")
local Pack = require("kh2sora.core.loco_pack")
local Units = require("kh2sora.core.units")
local Friend = require("kh2sora.core.friend")
local fix = require("lib.trinity_fix")
local IN, V, ROW = X.IN, X.V, PH.TRINITY
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end

local function wire(out) -- every message the server sends: { name, numbers ... }
	local cur
	local N = { Start = function(name) cur = { name = name } end, Send = function() if cur then out[#out + 1] = cur end cur = nil end, Receive = function(name, fn) out.recv = out.recv or {} out.recv[name] = fn end }
	for _, k in ipairs({ "UInt", "Float", "Bool" }) do
		N["Write" .. k] = function(v) cur[#cur + 1] = v end
		N["Read" .. k] = function() local m = out.reading m.at = (m.at or 0) + 1 return m[m.at] end
	end
	return setmetatable(N, { __index = function() return function() return N end end })
end
local function new(o)
	o = o or {}
	local c = {} for k, v in pairs(cv) do c[k] = v end
	c.kh2sora_feature_trinity = 1
	for k, v in pairs(o.cv or {}) do c[k] = v end
	local out = {}
	local W = X.new({ server = not o.client, cv = c, dt = X.f32(1 / 66), gen = (fix.gen({})), net = wire(out) })
	W.out, W.boxes = out, o.boxes or {}
	local p = W:player({ pos = { 0, 0, 0 } })
	p.S = { h = PH.new(), n = 0 }
	return W, p
end
local function enemy(W, x, y, z) local e = W:npc({ pos = { x, y, z or 0 }, disp = 1 }) for k = 1, 8 do e.nw2[Friend.hkey(k)] = true end return e end
local function cmd(W, p, c, want)
	p.S.n = p.S.n + 1
	local v, ph = PH.send(p.S.h, want or 0, p.S.n, false)
	W:cmd(p, { imp = v ~= 0 and PH.impulse(v, ph) or 0, keys = c and c.keys, fwd = c and c.fwd, side = c and c.side, up = c and c.up })
end
local function run(W, p, n, c, want) for i = 1, n do cmd(W, p, c, i == 1 and want or 0) W:tick() end end
local function mode(p) return Pack.mode_name(p:GetMode()) end
local function last(W, p) local h = W.K.TrinityHeard[p] return h and h.last or 0 end
local function start(W, p, up) run(W, p, 4, { up = up or last(W, p) }, ROW) check.eq(mode(p), "trinity") end
local function upto(W, p, gfr) for _ = 1, 400 do if mode(p) ~= "trinity" or p:GetKS_atk() <= 0 or p:GetModeGFR() >= gfr then return end run(W, p, 1, { up = last(W, p) }) end end
local function ids(W, p) local t = {} for _, r in ipairs(W.K.TrinityHeard[p][last(W, p)].rows) do t[r.id] = r end return t end

check.run("a slow connection: a number of most of a second ago still says where the enemy stood for him", function()
	local W, p = new() local e = enemy(W, 300, 0) run(W, p, 100) local old = last(W, p) check.eq(old > 0, true)
	for i = 1, 50 do e.pos = V(300, i * 6, 0) run(W, p, 1, { up = old }) end
	check.eq(last(W, p) ~= old, true) start(W, p, old) check.near(p.pos.y, 0, 1, "his own picture") check.eq(p.pos.x > 150, true) check.eq(p:GetKS_cmd_lock(), e.index)
end)

check.run("a number older than a second, or the last one after a silence: where the enemy is now", function()
	for _, quiet in ipairs({ false, true }) do
		local W, p = new() local e = enemy(W, 300, 0) run(W, p, 100) local old = last(W, p)
		if quiet then e.pos = V(0, 300, 0) for _ = 1, 100 do W:tick() end else for i = 1, 100 do e.pos = V(300 - i * 3, i * 3, 0) run(W, p, 1, { up = old }) end end
		start(W, p, old) check.near(p.pos.x, 0, 3, tostring(quiet)) check.eq(p.pos.y > 150, true, tostring(quiet) .. " " .. p.pos.y)
	end
end)

check.run("no way to one who is dead, gone, a friend now, or in another area, though the number is a fresh one ; the next one is taken, else on the spot", function()
	local GONE = { dead = function(_, e) e.health = 0 end, gone = function(_, e) e.valid = false end, friend = function(_, e) e.disp = 3 end,
		apart = function(W, e) W.K.TownWorld, W.K.TownApart = {}, function(_, x) return x == e end end }
	for why, f in pairs(GONE) do
		for _, two in ipairs({ false, true }) do
			for _, lock in ipairs({ false, true }) do
				local W, p = new({ cv = { kh2sora_feature_battlestance = 0 } }) local e = enemy(W, 300, 0) local o = two and enemy(W, 0, 350) or nil
				run(W, p, 100) if lock then p:SetLockTarget(e) run(W, p, 4) end
				local old = last(W, p) check.eq(ids(W, p)[e.index] ~= nil, true, why)
				f(W, e) start(W, p, old) check.eq(p:GetKS_cmd_lock(), o and o.index or 0, why) check.near(p.pos.x, 0, 3, why)
				check.eq(o and p.pos.y > 150 or not o and math.abs(p.pos.y) < 3, true, why .. " " .. p.pos.y)
			end
		end
	end
	local W, p = new() local e = enemy(W, 300, 0) run(W, p, 100) start(W, p) upto(W, p, 215) local old = last(W, p) check.eq(p:GetKS_cmd_lock(), e.index)
	local o = enemy(W, p.pos.x, p.pos.y + 250) e.health = 0 run(W, p, 1, { up = old, keys = IN.GRENADE1 }) run(W, p, 3, { up = old }) check.eq(p:GetKS_d74(), 2) check.eq(p:GetKS_cmd_lock(), o.index, "Break too")
end)

check.run("no Trinity for him now: the server forgets its rows and tells him so, until his commands say he knows ; then nothing more goes out", function()
	local W, p = new() local e = enemy(W, 300, 0) run(W, p, 100) local old = last(W, p)
	W.K.DuelOpp = function() return e end run(W, p, 2, { up = old })
	local h = W.K.TrinityHeard[p] for k in pairs(h) do check.eq(k, "last", "an old row is still there") end
	local m = W.out[#W.out] check.eq(m.name .. table.concat(m, " "), "kh2sora_trin0 0 0 0", "no number, nobody ; the last 0 is how every message ends")
	local n = #W.out run(W, p, 66, { up = old }) check.eq(#W.out - n >= 3 and #W.out - n <= 5, true, "again, not each tick: " .. #W.out - n) n = #W.out run(W, p, 66, { up = 0 }) check.eq(#W.out, n)
	W.K.DuelOpp = nil run(W, p, 4) check.eq(last(W, p) > old, true, "the numbers go on: an old one never means a new row")
	local C, q = new({ client = true }) C.K.TrinityHear(q, 7, { rows = {} }) check.eq(C.K.TrinitySeen(), 7) C.out.reading = { 0, 0, 0 } C.out.recv.kh2sora_trin() check.eq(C.K.TrinitySeen(), 0)
end)

check.run("a crowd: he whom he is at, the locked one or the automatic target, then the nearest ; five at most", function()
	for _, n in ipairs({ 6, 12 }) do
		local W, p = new() for i = 1, n do enemy(W, 60 + i * 20, i % 2 == 0 and 60 or -60) end local far = enemy(W, 600, 0)
		run(W, p, 20) p:SetLockTarget(far)
		for _ = 1, 100 do run(W, p, 1, { fwd = 10000, up = last(W, p) }) local r = ids(W, p) check.eq(p:GetLockTarget() ~= far or r[far.index] ~= nil, true, "the locked one has a row") end
		check.eq(p:GetLockTarget(), far)
		local c = 0 for _ in pairs(ids(W, p)) do c = c + 1 end check.eq(c <= 5 and c >= 2, true)
		start(W, p) check.eq(p:GetKS_cmd_lock(), far.index, "to the locked one")
		p:SetLockTarget(W.NULL) for _ = 1, 40 do far.pos = V(p.pos.x, p.pos.y + 330, 0) for i, e in ipairs(W.ents) do if e.kind == "npc" and e ~= far then e.pos = V(p.pos.x + math.sin(i + W.n) * 60, p.pos.y + math.cos(i * 2 + W.n) * 60, 0) end end
			run(W, p, 1, { up = last(W, p) }) check.eq(ids(W, p)[far.index] ~= nil, true, "the one he is at") end
	end
end)

check.run("the lock before the automatic target, that one before the nearest ; one nobody aims at by himself is never the nearest", function()
	for _, server in ipairs({ true, false }) do
		local W, p = new({ client = not server }) local a, b = enemy(W, 300, 0), enemy(W, 0, 200) local function row(e, x) return { id = e.index, x = X.f32(e.pos.y == 0 and 0 or -500), y = 90, z = X.f32(e.pos.y == 0 and 700 or 0), r = 30, h = 60, up = 60, noauto = x, alive = true } end
		run(W, p, 100)
		local function go(rec, lock) local s = W:save(p) rec.seen = math.huge W.K.TrinityHear(p, 200, rec) if lock then p:SetLockTarget(lock) else p:SetLockTarget(W.NULL) end run(W, p, 4, { up = 200 }, ROW) local id = p:GetKS_cmd_lock() check.eq(mode(p), "trinity")
			W:restore(p, s) if server then W.K.TrinityHeard[p] = nil end p.nw2.kh2sora_mpcharge = 0 return id end
		check.eq(go({ rows = { row(a), row(b) } }), b.index, "the nearest") check.eq(go({ rows = { row(a), row(b) }, auto = a.index }), a.index, "the automatic one")
		check.eq(go({ rows = { row(a), row(b) }, auto = b.index }, a), a.index, "the locked one") check.eq(go({ rows = { row(a), row(b, true) } }), a.index, "noauto")
	end
end)
check.run("noauto goes over the wire", function()
	local W, p = new() local e = enemy(W, 300, 0) run(W, p, 100) local real = W.K.TargetCands
	W.K.TargetCands = function(...) local c, by = real(...) for _, r in ipairs(c) do if r.id == e.index then r.noauto = true end end return c, by end
	p:SetLockTarget(e) e.pos = V(310, 0, 0) run(W, p, 4)
	local m = W.out[#W.out] check.eq(m.name, "kh2sora_trin") check.eq(ids(W, p)[e.index].noauto, true)
	local C, q = new({ client = true }) C.out.reading = m m.at = nil C.out.recv.kh2sora_trin() check.eq(C.K.TrinityHeard[q][m[1]].rows[1].noauto, true)
end)

-- ---------------------------------------------------------------- moved by somebody else
check.run("set somewhere else in the middle (a map's or an addon's teleport): he does not fly back, he ends his motion there, a Break takes one who is near ; a small shove changes nothing", function()
	for at = 1, 2 do -- (on a tick with a step, and on one without)
		local W, p = new() local e = enemy(W, 300, 0) run(W, p, 100) start(W, p) run(W, p, 12 + at, { up = last(W, p) }) check.eq(p:GetKS_cmd_lock(), e.index)
		p.pos = V(-1500, 900, 0) run(W, p, 60, { up = last(W, p) }) check.near(p.pos.x, -1500, 12 * Units.khcm_to_u(1) + 0.5) check.near(p.pos.y, 900, 12 * Units.khcm_to_u(1) + 0.5) check.eq(mode(p), "trinity") check.eq(p:GetKS_cmd_lock(), 0)
		local o = enemy(W, -1500, 1200) upto(W, p, 215) run(W, p, 1, { up = last(W, p), keys = IN.GRENADE1 }) run(W, p, 3, { up = last(W, p) }) check.eq(p:GetKS_cmd_lock(), o.index)
	end
	local W, p = new() local e = enemy(W, 300, 0) run(W, p, 100) start(W, p) run(W, p, 12) p.pos = p.pos + V(-10, 40, 0) run(W, p, 4) check.eq(p:GetKS_cmd_lock(), e.index)
end)

check.run("he turns with the enemy, and stays at him", function()
	local W, p = new() local e = enemy(W, 300, 0) run(W, p, 100) start(W, p)
	for i = 1, 60 do e.pos = V(300 - i, i * 4, 0) run(W, p, 1, { up = last(W, p) }) end
	local d = e.pos - p.pos check.near(p:GetYaw(), math.deg(math.atan2(d.y, d.x)), 6) check.eq(p:GetYaw() > 20, true)
end)

-- ---------------------------------------------------------------- the way and the ground
check.run("the way over a wall as high as he is ; a roof over him: not through it ; begun inside something he does not go through it", function()
	local W, p = new({ boxes = { { V(100, -2000, 0), V(110, 2000, 60) } } }) enemy(W, 300, 0) run(W, p, 100) start(W, p) check.eq(p.pos.x > 200, true, "over it: " .. p.pos.x)
	W, p = new({ boxes = { { V(100, -2000, 0), V(110, 2000, 60) }, { V(-500, -2000, 74), V(500, 2000, 90) } } }) enemy(W, 300, 0) run(W, p, 100) start(W, p) check.eq(p.pos.x < 84.1, true, "no room to go over: " .. p.pos.x)
	W, p = new({ boxes = {} }) enemy(W, 300, 0) run(W, p, 100) W.boxes = { { V(-30, -30, 5), V(30, 30, 200) } } start(W, p) check.eq(p.pos:Length2D() < 1, true, tostring(p.pos))
end)

-- ---------------------------------------------------------------- where he ends
check.run("he never ends inside another player or an enemy: the last thrust goes through them, KH2's push takes them apart", function()
	local function apart(a, b, name) local dx, dy = math.abs(a.pos.x - b.pos.x), math.abs(a.pos.y - b.pos.y) check.eq(dx * dx + dy * dy > 15 * 15, true, ("%s: %.1f %.1f"):format(name, dx, dy)) end
	for _, push in ipairs({ 1, 0 }) do for x = 260, 560, 60 do
		for _, kind in ipairs({ "npc", "player", "still" }) do
			local W, p = new({ cv = { kh2sora_feature_actorpush = push } }) enemy(W, 300, 0) local o
			if kind == "player" then o = W:player({ pos = { x, 0, 0 } }) o.S = { h = PH.new(), n = 0 } else o = enemy(W, x, 0) if kind == "still" then o.movetype = 0 end end
			local function both(n, c, want) for i = 1, n do if kind == "player" then cmd(W, o) end cmd(W, p, c, i == 1 and want or 0) W:tick() end end
			both(100) both(4, { up = last(W, p) }, ROW) check.eq(mode(p), "trinity") both(460) check.eq(mode(p) == "trinity", false)
			for _, e in ipairs(W.ents) do if e ~= p and e.kind ~= "weapon" then apart(p, e, push .. " " .. kind .. " " .. x) end end
			local at = p.pos both(40, { side = 10000 }) check.eq((p.pos - at):Length2D() > 40, true, "stuck: " .. push .. " " .. kind .. " " .. x)
		end
	end end
end)

-- ---------------------------------------------------------------- lines no test had an eye on (the review's list)
check.run("not hurt: his time begins anew with every Break, so the second pass is as safe as the first to its last frame", function()
	local W, p = new() enemy(W, 300, 0) run(W, p, 100) start(W, p) upto(W, p, 216) run(W, p, 1, { up = last(W, p), keys = IN.GRENADE1 }) run(W, p, 3) check.eq(p:GetKS_d74(), 2)
	for _ = 1, 230 do run(W, p, 1) check.eq(W.K.TrinityHolds(p), true) check.eq(W.K.TrinityStale(p), false) end
end)
check.run("no item while he is in it, whatever the ground under him says", function()
	local W, p = new() enemy(W, 300, 0) run(W, p, 100) local _, busy = W.K.ItemStateOf(p) check.eq(busy, false) start(W, p)
	for _ = 1, 260 do run(W, p, 1) if mode(p) == "trinity" then local ground, no = W.K.ItemStateOf(p) check.eq(ground, false) check.eq(no, true) end end
end)
check.run("on his way through a door of the town: the row says busy, and the step says so too", function()
	local W, p = new() enemy(W, 300, 0) run(W, p, 100) local T = require("kh2sora.core.trinity") check.eq(T.can(W.K.TrinityState(p)), true)
	W.K.TownPassing = function(q) return q == p end check.eq(select(2, T.can(W.K.TrinityState(p))), "busy") run(W, p, 6, nil, ROW) check.eq(mode(p), "idle")
	W.K.TownPassing = nil run(W, p, 60) run(W, p, 6, nil, ROW) check.eq(mode(p), "trinity")
end)
