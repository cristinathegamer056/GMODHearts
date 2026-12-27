-- Touching a boss (our notes, user 2026-12-21: "You actually can't touch him or else you get stuck in a falling animation"). The real
-- Move hook (lib/move_stub.lua) with the real entity's own Initialize (what he is to GMod's collision) and hull traces that meet
-- entity boxes as Source's do. KH2: bodies push each other apart and never stop or carry anybody (EXE).
local check = require("lib.check")
local Stub = require("lib.move_stub")
local Boss = require("lib.boss_stub")
local Actor = require("kh2sora.core.actor")
local fixture = require("fixtures.combat_ref")
local V = Stub.V

-- his solid / collision group, from entities/kh2sora_boss.lua
local function initialized(e)
	local keep = { ENT = _G.ENT, SERVER = _G.SERVER, CLIENT = _G.CLIENT, Vector = _G.Vector, AddCSLuaFile = _G.AddCSLuaFile, KH2Sora = _G.KH2Sora }
	_G.ENT, _G.SERVER, _G.CLIENT, _G.Vector, _G.AddCSLuaFile = {}, true, false, V, function() end
	_G.MOVETYPE_NONE, _G.SOLID_BBOX, _G.COLLISION_GROUP_NPC, _G.COLLISION_GROUP_WEAPON, _G.SIMPLE_USE = 0, 2, 9, 11, 3
	dofile("addon/kh2sora/lua/entities/kh2sora_boss.lua")
	local ENT = _G.ENT
	for k, v in pairs(keep) do _G[k] = v end
	_G.ENT = keep.ENT
	e.kh2sora_setup, e.HULL_MIN, e.HULL_MAX = true, ENT.HULL_MIN, ENT.HULL_MAX
	e.SetMoveType, e.SetUseType = function() end, function() end
	e.SetSolid = function(s, v) s.solid = v end
	e.SetCollisionGroup = function(s, v) s.group = v end
	e.SetCollisionBounds = function(s, a, b) s.mn, s.mx = a, b end
	ENT.Initialize(e)
	return e
end

-- a swept hull against the entity boxes, as Source: the filter (one, a list, a function) and the collision groups decide who counts
local function hullEnts(W, t, tr)
	local d = t.endpos - t.start
	for _, e in ipairs(W.ents) do
		local skip = not e.valid or (e.GetSolid and e:GetSolid() == 0)
		local f = t.filter
		if type(f) == "function" then skip = skip or not f(e)
		elseif type(f) == "table" and f[1] ~= nil then for _, x in ipairs(f) do skip = skip or x == e end
		else skip = skip or f == e end
		if t.collisiongroup == COLLISION_GROUP_PLAYER_MOVEMENT and e.group == 11 then skip = true end -- a weapon's group: not for players
		if not skip then
			local mn, mx = e:WorldSpaceAABB()
			local t0, t1, axis = -1e9, 1, nil
			for _, k in ipairs({ "x", "y", "z" }) do
				local lo, hi = mn[k] - t.maxs[k], mx[k] - t.mins[k]
				if math.abs(d[k]) < 1e-9 then
					if t.start[k] <= lo or t.start[k] >= hi then t0, t1 = 2, 0 end
				else
					local a, b = (lo - t.start[k]) / d[k], (hi - t.start[k]) / d[k]
					if math.min(a, b) > t0 then t0, axis = math.min(a, b), k end
					t1 = math.min(t1, math.max(a, b))
				end
			end
			if t0 < t1 then
				if t0 < 0 then
					return { Hit = true, Fraction = 0, HitPos = t.start, HitNormal = V(0, 0, 0), StartSolid = true, AllSolid = true, Entity = e }
				elseif t0 < tr.Fraction then
					local n = V(0, 0, 0)
					n[axis] = d[axis] > 0 and -1 or 1
					tr = { Hit = true, Fraction = t0, HitPos = t.start + d * t0, HitNormal = n, StartSolid = false, AllSolid = false, Entity = e }
				end
			end
		end
	end
	return tr
end

local function world(o)
	local fc = fixture.valor
	local W = Stub.new({ server = o.server ~= false, interval = o.interval, cv = { kh2sora_debug_move = 1, kh2sora_feature_actorpush = o.push or 1,
		kh2sora_feature_pushpost = 1, kh2sora_feature_battlestance = 1 }, gen = {
		["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion }, ["kh2sora/gen/blade.lua"] = {}, ["kh2sora/gen/rootmotion.lua"] = o.root and require("fixtures.root_ref") or nil,
		["kh2sora/gen/valor_combat.lua"] = { atkp = {}, ptya = fc.ptya, motion = fc.motion } } })
	local plain = _G.util.TraceHull
	_G.util.TraceHull = function(t) return hullEnts(W, t, plain(t)) end
	local line = _G.util.TraceLine
	_G.util.TraceLine = function(t) return line(t) end
	W.boss = initialized(Boss.new(V, { pos = V(3000, 0, 0) }))
	W.ents[#W.ents + 1] = W.boss
	W.shoved = { n = 0, x = 0, y = 0 }
	KH2Sora.BossShove = function(e, dx, dy) W.shoved.n, W.shoved.x, W.shoved.y = W.shoved.n + 1, W.shoved.x + dx, W.shoved.y + dy return e == W.boss end
	W.fs = {}
	for i = 1, o.n or 1 do W.fs[i] = W.player({ id = i, pos = V(0, (i - 1) * 100, 0), GetNetworkOrigin = function(s) return s.pos end,
		IsSolid = function() return true end, GetObserverMode = function() return 0 end }) end
	_G.OBS_MODE_NONE = 0
	Boss.fight(W.boss, W.fs)
	function W.step(cmd) local c = {} for _, p in ipairs(W.fs) do c[p] = cmd or {} end W.tick(c) end
	for _ = 1, 20 do W.step() end
	W.logs = {}
	return W
end
local function standing(p, why)
	check.near(p.pos.z, 0, 0.05, why .. ": on the floor")
	local mode = require("kh2sora.core.animpick").mode_name(p:GetMode())
	check.eq(mode ~= "fall" and mode ~= "airattack" and mode ~= "jump", true, why .. ": not in the falling pose (" .. tostring(mode) .. ")")
end
local function away(W, p) return math.sqrt((p.pos.x - W.boss.pos.x) ^ 2 + (p.pos.y - W.boss.pos.y) ^ 2) end
local CLEAR = (50 + 35) / 2.54 - 0.5 -- u: the two push bodies side by side (their widest places are 5 cm apart in height)
local TICKS = { { "66", 0.015 }, { "33", 1 / 33 }, { "22", 1 / 22 } }

for _, n in ipairs({ 1, 3, 4 }) do
	for _, tk in ipairs(TICKS) do
		local iv = tk[2]
		local function each(W, why) for i, p in ipairs(W.fs) do standing(p, why .. " " .. i) end end
		check.run(("%d fighter(s), %s tick: he warps into them, dashes through them and stands in them"):format(n, tk[1]), function()
			local W = world({ n = n, interval = iv })
			for i, p in ipairs(W.fs) do -- a warp onto each one
				W.boss.pos = V(p.pos.x + 3, p.pos.y + 2, 0)
				W.step(); each(W, "warp")
				for _ = 1, math.ceil(0.4 / iv) do W.step(); each(W, "after the warp") end
				check.eq(away(W, p) >= CLEAR, true, "out of his body: " .. away(W, p) .. " " .. i)
			end
			W.boss.bits = Actor.FIXED -- (as in his atk_keyblade) a slide of 60 u a tick along the row, through all of them
			for y = -300, 700, 60 do W.boss.pos = V(W.fs[1].pos.x, y, 0); W.step(); each(W, "dash") end
			check.eq(W.count("allsolid"), 0, "never stuck")
		end)
		check.run(("%d fighter(s), %s tick: he leaps, comes down on their heads and lands in them: nobody carries him or is carried"):format(n, tk[1]), function()
			local W = world({ n = n, interval = iv })
			local p = W.fs[n]
			for z = 250, 0, -25 do W.boss.pos = V(p.pos.x, p.pos.y, z); W.step(); each(W, "under him at " .. z) end
			for _ = 1, math.ceil(0.4 / iv) do W.step(); each(W, "landed") end
			for z = 0, 250, 25 do W.boss.pos = V(W.boss.pos.x, W.boss.pos.y, z); W.step(); each(W, "he leaps up") end
			check.eq(W.count("allsolid"), 0)
		end)
		check.run(("%d fighter(s), %s tick: jumping onto his head ends on the floor beside him"):format(n, tk[1]), function()
			local W = world({ n = n, interval = iv })
			local top = 0
			for i = 1, math.ceil(2.5 / iv) do
				if i == math.ceil(0.35 / iv) then W.boss.pos = V(W.fs[1].pos.x, W.fs[1].pos.y, 0) end -- under him now
				W.step({ down = i * iv < 0.3 and { [IN_JUMP] = true } or {} })
				top = math.max(top, W.fs[1].pos.z)
			end
			check.eq(top > 40, true, "he jumped: " .. top); each(W, "down again")
			check.eq(away(W, W.fs[1]) >= CLEAR, true); check.eq(W.count("allsolid"), 0)
		end)
		check.run(("%d fighter(s), %s tick: he presses them against a wall: not through it, not stuck, free when he goes"):format(n, tk[1]), function()
			local W = world({ n = n, interval = iv })
			W.wallX, W.boss.bits = 60, Actor.FIXED
			for x = -200, 60, 12 do
				for _, p in ipairs({ W.fs[1] }) do W.boss.pos = V(x, p.pos.y, 0) end
				W.step()
				for i, p in ipairs(W.fs) do check.eq(p.pos.x + 16 <= 60.01, true, "wall " .. i .. " " .. p.pos.x); standing(p, "at the wall " .. i) end
			end
			W.boss.pos = V(3000, 0, 0)
			local x0 = W.fs[1].pos.x
			for _ = 1, math.ceil(0.5 / iv) do W.step({ y = 1, yaw = 180 }) end
			check.eq(W.fs[1].pos.x < x0 - 10, true, "he walks away: " .. W.fs[1].pos.x)
			each(W, "free"); check.eq(W.count("allsolid"), 0)
		end)
	end
end

check.run("the push is KH2's: he weighs 500 to Sora's 100 (Sora takes 5/6), and nothing of it while he is immovable; none in a warp's frame", function()
	local function first(bits)
		local W = world({ n = 1 })
		W.boss.bits, W.boss.pos = bits, V(20, 0, 0)
		W.tick({ [W.fs[1]] = {} })
		local a = -W.fs[1].pos.x
		W.tick({ [W.fs[1]] = {} })
		return math.max(a, -W.fs[1].pos.x), W.shoved
	end
	local W = world({ n = 1 })
	W.boss.pos = V(20, 0, 0)
	for _ = 1, 20 do if W.shoved.n == 0 then W.step() end end
	local mine, his = -W.fs[1].nv.StepPos.x, W.shoved.x
	check.eq(W.shoved.n, 1)
	check.near(his / (mine + his), 1 / 6, 0.001, "his share"); check.eq(his > 0, true, "away from Sora")
	local _, s = first(Actor.FIXED); check.eq(s.n, 0)
	local a = first(Actor.NOBODY); check.near(a, 0, 1e-6)
	local gone = world({ n = 1 }); gone.boss.solid = 0; gone.boss.pos = V(20, 0, 0); for _ = 1, 10 do gone.step() end
	check.eq(math.abs(gone.fs[1].pos.x) > 1, true, "beaten, solid to nothing of GMod's: KH2's push goes on (D-BOSS-75)"); standing(gone.fs[1], "finish scene")
	local off = world({ n = 1 }); off.boss.solid, off.boss.bits, off.boss.pos = 0, Actor.NOBODY, V(20, 0, 0); for _ = 1, 10 do off.step() end
	check.near(off.fs[1].pos.x, 0, 1e-6, "no body: he has beaten them (D-BOSS-47), or his script took it")
end)

-- D-BOSS-75 (decided, 2026-12-22: "roxas appears to be bugged"): the last blow's step went on through him, so Sora stood behind him in the slow part
-- and Roxas hid him. From every side, on the scene's clock (stand, go, a tenth), both realms
check.run("the end scene: the finisher's own step ends in front of him, not in or behind him", function()
	for _, c in ipairs({ { true, true }, { false, true }, { true, false } }) do
		local server, body = c[1], c[2]
		for _, a in ipairs({ 0, 90, 180, 270, 33 }) do
			local W = world({ n = 1, server = server, root = true })
			local p, t = W.fs[1], 100
			_G.CurTime = function() return t end
			local r = math.rad(a)
			W.boss.pos, W.boss.solid = V(p.pos.x + math.cos(r) * 45, p.pos.y + math.sin(r) * 45, 0), 0
			W.boss.bits = Actor.NOLOCK + Actor.NOAUTO + (body and 0 or Actor.NOBODY)
			p:SetYaw(a) -- (he looks at him)
			local cmd = { yaw = a, y = 0, down = { [IN_ATTACK] = true } }
			W.step(cmd)
			for _ = 1, 60 do if p.nv.KS_atk ~= 0 and p.nv.ModeGFR >= 16 then break end W.step({ yaw = a }) end -- (the blow lands here)
			check.eq(p.nv.KS_atk ~= 0, true, "he swings")
			p.GetNW2Float = function(_, k, d) return k == "kh2sora_finish" and 100 or d end
			local from = away(W, p)
			for _ = 1, math.ceil(5 / 0.015) do t = t + 0.015; W.step({ yaw = a }) end
			local dx, dy = p.pos.x - W.boss.pos.x, p.pos.y - W.boss.pos.y
			if not body then
				check.eq(dx * math.cos(r) + dy * math.sin(r) > -10, true, "without his body the step does carry him into him: " .. away(W, p))
			else
			check.eq(away(W, p) >= CLEAR - 0.5, true, ("%d deg: %.1f u from him (began at %.1f)"):format(a, away(W, p), from))
			check.eq(dx * math.cos(r) + dy * math.sin(r) < 0, true, a .. " deg: still on his own side")
			end
		end
	end
end)

check.run("the client works out the same as the server from the same place of his (his networked one, not the drawn one)", function()
	local S = world({ n = 1 })
	local out = {}
	S.boss.pos = V(18, 6, 0)
	for i = 1, 30 do S.step({ y = 1, yaw = 0 }); out[i] = S.fs[1].pos end
	local C = world({ n = 1, server = false })
	C.boss.net, C.boss.pos = V(18, 6, 0), V(-40, 0, 0)
	for i = 1, 30 do
		C.step({ y = 1, yaw = 0 })
		check.near(C.fs[1].pos.x, out[i].x, 1e-6, "x " .. i); check.near(C.fs[1].pos.y, out[i].y, 1e-6, "y " .. i); check.near(C.fs[1].pos.z, 0, 0.05)
	end
	check.eq(C.shoved.n, 0, "only the server moves him")
end)

check.run("a held fighter (clash) is not moved by his body; let go beside him he stays where he was put", function()
	local W = world({ n = 3 })
	local p = W.fs[1]
	W.KH.BossHolding = function(q) return q == p end
	p.GetNW2Int = function(_, k, d) if k == "kh2sora_cap" then return p.cap or 0 end return d end
	p.cap = 241
	W.boss.bits, W.boss.pos = Actor.FIXED + Actor.NOLOCK, V(0, 0, 0)
	for _ = 1, 40 do W.step() end
	check.near(p.pos.x, 0, 1e-6); check.near(p.pos.y, 0, 1e-6); standing(W.fs[2], "the other one")
	p.pos, p.cap, W.boss.bits = V(34, 0, 0), 0, 0 -- sv_boss.lua release: out of his body, by SetPos
	W.step(); W.step()
	check.eq(p.pos.x >= 33.9, true, "not taken for the engine's physics shadow and put back into him: " .. p.pos.x)
	standing(p, "let go")
end)

check.run("a SetPos away from him is a teleport: he has no physics body whose shadow could have pushed", function()
	local W = world({ n = 1 })
	local p = W.fs[1]
	W.boss.pos = V(10, 0, 0)
	W.step()
	p.pos = V(p.pos.x - 30, 0, 0)
	local x = p.pos.x
	W.step()
	check.eq(p.pos.x <= x + 0.1, true, p.pos.x .. " from " .. x)
end)

check.run("with kh2sora_feature_actorpush 0 he is no wall and no floor either", function()
	local W = world({ n = 3, push = 0 })
	for i, p in ipairs(W.fs) do
		W.boss.pos = V(p.pos.x + 4, p.pos.y, 0)
		for _ = 1, 20 do W.step(); standing(p, "in him " .. i) end
	end
	check.eq(W.count("allsolid"), 0)
end)

check.run("what he is to GMod: a group no player's movement meets, and still solid to traces", function()
	local W = world({ n = 1 })
	check.eq(W.boss.group, 11, "COLLISION_GROUP_WEAPON"); check.eq(W.boss.solid, 2, "SOLID_BBOX")
end)

check.run("a push of his leaves no touch record (the physics shadow's rules are for bodies with a shadow)", function()
	local W = world({ n = 1 })
	W.boss.pos = V(10, 0, 0)
	for _ = 1, 10 do W.step() end
	check.eq(W.fs[1].pos.x < -5, true, "pushed"); check.eq(next(W.fs[1].kh2soraPushTouch or {}), nil)
end)

check.run("he is hit as a boss, and nobody but his own code rewinds him", function()
	local W = world({ n = 1 })
	KH2Sora.BossCanHit = function() return true end
	check.eq(KH2Sora.HitKind(W.fs[1], W.boss), "boss"); check.eq(W.boss.lc, nil)
end)

check.run("the battle stance knows him without a candidate (lock-on off), by the newest networked place", function()
	for _, server in ipairs({ true, false }) do
		local W = world({ n = 1, server = server })
		W.KH.TargetCands = function() return {}, {} end
		for _ = 1, 400 do W.step() end
		check.eq(W.fs[1]:GetKS_bmode(), 0, "nobody near")
		W.KH.BossOf = function() return W.boss end
		W.boss.pos, W.boss.net = V(server and 300 or 5000, 0, 0), V(300, 0, 0)
		for _ = 1, 60 do W.step() end
		check.eq(W.fs[1]:GetKS_bmode(), 1, server and "server" or "client")
	end
end)

-- review I1: KH2 solves the wall after the push (EXE): pressed against the ring's edge Sora stays there
local function ringed(o)
	local W = world(o)
	W.r = 300
	W.KH.BossOf = function() return W.boss end
	W.KH.BossRing = function(p) return not p.watcher and { x = 0, y = 0, z = 0, r = W.r, stop = W.stop } or nil end
	function W.net() -- sv_boss.lua fighters(): the pull back in the boss's Think, after the moves
		if o.server == false then return end
		for _, p in ipairs(W.fs) do
			local d = p.pos:Length2D()
			if d > W.r and not p.watcher then W.pulls = (W.pulls or 0) + 1; p.pos = V(p.pos.x * (W.r - 0.01) / d, p.pos.y * (W.r - 0.01) / d, p.pos.z) end
		end
	end
	return W
end
for _, n in ipairs({ 1, 3, 4 }) do
	for _, tk in ipairs(TICKS) do
		for _, server in ipairs({ true, false }) do
			check.run(("ring: %d fighter(s), %s tick, %s: he presses them outward at the edge: they stay on it, no shaking"):format(n, tk[1], server and "server" or "client"), function()
				local W = ringed({ n = n, interval = tk[2], server = server })
				for i, p in ipairs(W.fs) do local a = i * 1.3; p.pos = V(290 * math.cos(a), 290 * math.sin(a), 0) end
				W.step(); W.net()
				for i, p in ipairs(W.fs) do -- one after the other
					local a = i * 1.3
					W.boss.bits, W.boss.pos = Actor.FIXED, V(285 * math.cos(a), 285 * math.sin(a), 0)
					local lo, hi
					for k = 1, math.ceil(0.8 / tk[2]) do
						W.step(); W.net()
						standing(p, "pressed " .. i)
						if k > math.ceil(0.3 / tk[2]) then
							local d = p.pos:Length2D()
							lo, hi = math.min(lo or d, d), math.max(hi or d, d)
						end
					end
					check.near(hi, 300, 0.05, "on the edge"); check.near(hi - lo, 0, 0.02, "swings by")
				end
				check.eq(W.pulls or 0, 0, "the pull back in his Think had nothing to do"); check.eq(W.count("allsolid"), 0)
			end)
		end
	end
end
for _, n in ipairs({ 1, 4, 8 }) do
	for _, tk in ipairs(TICKS) do
		for _, server in ipairs({ true, false }) do
			check.run(("ring: %d fighter(s), %s tick, %s: they stop where KH2's room stops them; who joined farther out comes in without a jump"):format(n, tk[1], server and "server" or "client"), function()
				local W = ringed({ n = n, interval = tk[2], server = server })
				W.stop = 240
				local was = {}
				for i, p in ipairs(W.fs) do local a = i * 2 * math.pi / n; p.pos = V(290 * math.cos(a), 290 * math.sin(a), 0); was[i] = 290 end
				for k = 1, math.ceil(1.5 / tk[2]) do
					W.step(k > math.ceil(0.7 / tk[2]) and { y = 1, yaw = 0 } or {}); W.net()
					for i, p in ipairs(W.fs) do
						local d = p.pos:Length2D()
						check.eq(was[i] - d < 10, true, "in one step " .. (was[i] - d)); check.eq(k * tk[2] < 0.6 or d <= 240.01, true, i .. ": " .. d)
						was[i] = d
					end
				end
				for i, p in ipairs(W.fs) do standing(p, "fighter " .. i) end
				check.eq(W.pulls or 0, 0); check.eq(W.count("allsolid"), 0)
			end)
		end
	end
end
for _, tk in ipairs(TICKS) do
	for _, server in ipairs({ true, false }) do
		check.run(("ring: eight fighters in one heap at the room's wall, %s tick, %s: all run outward, nobody is pushed through it"):format(tk[1], server and "server" or "client"), function()
			local W = ringed({ n = 8, interval = tk[2], server = server })
			W.stop = 240
			for i, p in ipairs(W.fs) do p.pos = V(232 - 26 * ((i - 1) % 2), 13 * (i - 4.5), 0) end
			for _ = 1, math.ceil(1.5 / tk[2]) do
				W.step({ y = 1, yaw = 0 }); W.net()
				for i, p in ipairs(W.fs) do check.eq(p.pos:Length2D() <= 240.01, true, i .. ": " .. p.pos:Length2D()) end
			end
			local at = 0
			for i, p in ipairs(W.fs) do standing(p, "fighter " .. i) if p.pos:Length2D() > 239.9 then at = at + 1 end end
			check.eq(at >= 4, true, at .. " at the wall (the others behind them)")
			check.eq(W.pulls or 0, 0); check.eq(W.count("allsolid"), 0)
		end)
	end
end
check.run("ring: running and jumping outward ends on the edge too; along it he keeps moving; the height stays the mover's", function()
	local W = ringed({ n = 1 })
	local p, top = W.fs[1], 0
	p.pos = V(280, 0, 0)
	for i = 1, 160 do
		W.step({ y = 1, x = -1, yaw = 0, down = i > 20 and i < 40 and { [IN_JUMP] = true } or {} })
		top = math.max(top, p.pos.z)
		check.eq(p.pos:Length2D() <= 300.001, true, "tick " .. i .. ": " .. p.pos:Length2D())
	end
	check.eq(top > 30, true, "he jumped"); check.eq(math.abs(p.pos.y) > 60, true, "along the wall: " .. p.pos.y); standing(p, "landed")
end)
check.run("ring: a map wall inside it still holds (the pull to the edge is a move, not a jump); nobody outside is dragged in", function()
	local W = ringed({ n = 3 })
	W.wallX = 100
	W.fs[1].pos, W.boss.bits, W.boss.pos = V(60, 291, 0), Actor.FIXED, V(40, 280, 0)
	for _ = 1, 60 do W.step(); W.net(); check.eq(W.fs[1].pos.x <= 84.01, true); check.eq(W.fs[1].pos:Length2D() <= 300.05, true) end
	W.wallX = nil
	local out, watcher = W.fs[2], W.fs[3] -- a teleport past the edge: sv_boss.lua's to judge (out "ring"); a watcher has no ring
	out.pos, watcher.pos, watcher.watcher = V(0, -450, 0), V(0, 295, 0), true
	for _ = 1, 30 do W.step({ y = 1, yaw = 90 }) end
	check.eq(watcher.pos.y > 320, true, "a watcher walks through: " .. watcher.pos.y)
	check.eq(out.pos.y > -450 and out.pos.y < -300, true, "he walks, he is not put anywhere: " .. out.pos.y)
end)

-- Sephiroth plan Task 6: a room that is not round: the edge the server gives his boss, read by both realms
check.run("ring: a square room: the fighters stop a body before its walls, also where the circle goes on; its corner is theirs", function()
	local Ring, U = require("kh2sora.core.ring"), require("kh2sora.core.units").khcm_to_u
	local t = {}
	for k = 0, 71 do local a = k * math.pi / 36; t[k + 1] = 500 / math.max(math.abs(math.sin(a)), math.abs(math.cos(a))) end
	local text = Ring.edge_text(90, t)
	for _, server in ipairs({ true, false }) do
		local W = ringed({ n = 1, server = server })
		local ent = { GetRingEdge = function() return text end, GetRingYaw = function() return 0 end }
		W.KH.BossRing = function() return { x = 0, y = 0, z = 0, r = 300, ent = ent } end
		local p = W.fs[1]
		p.pos = V(100, 0, 0)
		local last = p.pos
		for i = 1, 200 do
			W.step({ y = 1, x = i > 60 and -1 or 0, yaw = 0 })
			check.eq(p.pos.x <= U(410) + 0.3, true, "tick " .. i .. ": " .. p.pos.x)
			local d = math.sqrt((p.pos.x - last.x) ^ 2 + (p.pos.y - last.y) ^ 2)
			check.eq(d < 12, true, "no jump: " .. d)
			last = p.pos
		end
		check.near(p.pos.x, U(410), 0.3); check.near(math.abs(p.pos.y), U(410), 0.5, "into the corner, outside the round room's " .. U(500))
	end
end)
