-- Wisdom Form's bullets on the server (wisdom task 8): the only ones that hit. Rules: core/shots.lua; the hit: sv_combat.lua KH2Sora.ShotHit.
-- Off (nothing is called, stepped or logged) while kh2sora_feature_drive or kh2sora_feature_wisdom is 0.
--   KH2Sora.ShotStep(ply, s, g1, pos, target)   sh_move.lua, after each Loco step with combat and Drive on. s = the Loco state, [s.gfr, g1) =
--       the motion frames of this step, pos = his feet (u), target = the lock target, else the auto target (nil / NULL: straight ahead).
--       A form with `shoots` in a swing: one bullet per shot frame (DATA frame trigger 1 of P_EX100_MAGF.mset, gen/wisdom_combat.lua shots),
--       from the Keyblade's tip on that frame along his facing. A swing that is cut sends no more.
--   Everything comes from the server's own state (its Loco, its targets, its tables); a client sends no shot, only its Attack press.
--   Objects: one flat list, stepped in the Tick hook by whole GFR of game time. A bullet ends at its first hit, at the map (DATA atkp 859
--       flag 1 = BG hit) or a solid prop / door (Shots.stops, the rule of the client's picture; a prop he may hit is hit), or after Params
--       shotLife + shotFade (it hits while it fades). It homes only on what it may hit now
--       (KH2Sora.HitKind: no friend, no player without pvp / duel, nothing dead), else it goes straight on.
--   Gone at once: he left, died, is not Sora, the engine moves him (Mode 0), the feature went off, the form changed (GUESS: ours).
--   More than Params shotMaxLive: the oldest go (ours).
-- Data missing (no tables, no SubId row): one log line, no bullets; nothing else of Wisdom stops.
-- Logs (kh2sora_debug_combat 1): kh2sora: SHOT spawn ply=%d motion=%s gfr=%d el=%d sub=%d tgt=%s |
--   SHOT end ply=%d el=%d why=hit|blocked|wall|life|off|death|become|engine|revert|gone|budget age=%d
if not SERVER then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Shots = need("kh2sora/core/shots.lua")
local Blade = need("kh2sora/core/blade.lua")
local Forms = need("kh2sora/core/forms.lua")
local Units = need("kh2sora/core/units.lua")
local M = need("kh2sora/core/movemath.lua")
local Params = need("kh2sora/core/params.lua")
local GFR_S = need("kh2sora/core/clock.lua").GFR_PER_SECOND

local cvDrive = GetConVar("kh2sora_feature_drive")
local cvWisdom = GetConVar("kh2sora_feature_wisdom")
local cvDebug = GetConVar("kh2sora_debug_combat")
local MARGIN = 16 -- u added to the entity query (as sv_combat.lua's)
local live, acc = {}, 0
local cost = { ticks = 0, ms = 0, max = 0, finds = 0, traces = 0, most = 0 } -- kh2sora_dbg_shot_info (ms only with kh2sora_debug_combat 1)
local warned = {}

local function on() return cvDrive ~= nil and cvDrive:GetBool() and cvWisdom ~= nil and cvWisdom:GetBool() end
local function debug() return cvDebug ~= nil and cvDebug:GetBool() end
local function kh(v) return M.from_gmod(v.x, v.y, v.z) end
local function gm(p) return Vector(M.to_gmod(p)) end
-- the map or a solid prop / door on the way a -> b -> where, what (a prop he may hit is hit there: strike)
local function wall(a, b, ply)
	cost.traces = cost.traces + 1
	local tr = KH2Sora.MapLine({ start = gm(a), endpos = gm(b), mask = MASK_SOLID, filter = Shots.stops, town = "attack" }, ply)
	if tr.StartSolid then return a, tr.Entity end
	if tr.Hit then return kh(tr.HitPos), tr.Entity end
	return nil
end
local function warn(key, fmt, ...)
	if warned[key] then return end
	warned[key] = true
	KH2Sora.Log(fmt, ...)
end

local function finish(b, why)
	if b.why then return end
	b.why = why
	if debug() then
		KH2Sora.Log("SHOT end ply=%d el=%d why=%s age=%d", IsValid(b.ply) and b.ply:EntIndex() or 0, b.el, why, b.age)
	end
end
local function sweepOut() -- drops the finished ones, in order
	local n = 0
	for i = 1, #live do
		local b = live[i]
		if not b.why then n = n + 1; live[n] = b end
	end
	for i = #live, n + 1, -1 do live[i] = nil end
end

-- a target's body (Shots.hits): its box as an upright cylinder, the narrower side, as sh_target.lua's rows
local function body(ply, ent)
	local kind = IsValid(ent) and KH2Sora.HitKind(ply, ent)
	if not kind then return nil end
	local mn, mx = ent:WorldSpaceAABB()
	local t = { ent = ent, kind = kind, pos = kh(Vector((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z)),
		r = Units.u_to_khcm(math.min(mx.x - mn.x, mx.y - mn.y) * 0.5), h = Units.u_to_khcm(mx.z - mn.z), mn = mn, mx = mx }
	if ent.kh2sora_boss and KH2Sora.BossTarget then return KH2Sora.BossTarget(t, kh) end -- the balls on his bones
	return t
end

local function owner(b) -- why the bullet has to go, nil = it flies on
	local p = b.ply
	if not IsValid(p) then return "gone" end
	if not on() then return "off" end
	if not p:Alive() then return "death" end
	if not KH2Sora.IsSora(p) or not p.GetKS_form then return "become" end
	if p:GetMode() == 0 then return "engine" end
	if p:GetKS_form() ~= b.form then return "revert" end
	return nil
end

local function strike(b, t, ball)
	local gen = KH2Sora.FormGen[b.form]
	local row = Shots.row(gen and gen.shot, b.el)
	if not row then
		warn("sub" .. b.el, "SHOT no atkp 859 row for el=%d: it hits nothing", b.el)
		return finish(b, "hit")
	end
	local near = KH2Sora.HitNear(t, gm(b.pos), ball)
	local res = KH2Sora.ShotHit(b.ply, { ent = t.ent, ball = ball, kind = t.kind, row = row, sub = Shots.sub(b.el) / 256, g = b.age, swing = b.swing,
		pos = near, at = near, dir = gm(b.dir), yaw = b.yaw, form = b.form })
	finish(b, res == "blocked" and "blocked" or "hit")
end

function KH2Sora.ShotStep(ply, s, g1, pos, target)
	local form = s.form or 0
	local def = form ~= 0 and Forms.DEFS[form] or nil
	if not def or not def.shoots or not s.atk or (s.mode ~= "attack" and s.mode ~= "airattack") or not on() then return end
	local gen = KH2Sora.FormGen and KH2Sora.FormGen[form]
	if not gen or not gen.motion or not gen.shot then
		warn("gen" .. form, "SHOT none: no shot data (gen/%s_combat.lua missing or old)", def.key)
		return
	end
	local row = gen.motion[s.atk]
	local list = Shots.spawns(row, s.gfr, g1)
	if #list == 0 then return end
	local feet = kh(pos)
	for _, sh in ipairs(list) do
		local t = row.tip and row.tip[sh.gfr]
		if not t then
			warn("tip" .. s.atk .. sh.gfr, "SHOT no tip for %s gfr %d: from his chest", s.atk, sh.gfr)
			t = { 0, 100, 0 } -- GUESS: about his chest
		end
		local from = Blade.world_point({ x = t[1], y = t[2], z = t[3] }, feet, s.yaw)
		local b = Shots.new(from, { x = math.sin(s.yaw), y = 0, z = math.cos(s.yaw) }, sh.el)
		b.ply, b.form, b.swing, b.yaw = ply, form, s.swing, s.yaw
		b.tgt = IsValid(target) and target or nil
		if debug() then
			KH2Sora.Log("SHOT spawn ply=%d motion=%s gfr=%d el=%d sub=%d tgt=%s", ply:EntIndex(), s.atk, sh.gfr, sh.el,
				Shots.sub(sh.el) / 256, tostring(b.tgt or "-"))
		end
		local stop, what = wall({ x = feet.x, y = from.y, z = feet.z }, from, ply)
		if stop then -- the tip is inside / behind something solid: nothing is shot through it (ours)
			b.pos = stop
			local t = body(ply, what)
			if t then strike(b, t) else finish(b, "wall") end
		else
			live[#live + 1] = b
		end
	end
	for _, b in ipairs(Shots.budget(live, Params.shotMaxLive.value)) do finish(b, "budget") end
end

-- review: what his bullets can touch in this tick (n GFR), asked once for all of them, not once per bullet and GFR
local function near(ply, n)
	local lo, hi
	for _, b in ipairs(live) do
		if b.ply == ply and not b.why then
			local p = b.pos
			lo = lo or { x = p.x, y = p.y, z = p.z }
			hi = hi or { x = p.x, y = p.y, z = p.z }
			for _, k in ipairs({ "x", "y", "z" }) do lo[k], hi[k] = math.min(lo[k], p[k]), math.max(hi[k], p[k]) end
		end
	end
	local a, c, list = gm(lo), gm(hi), {}
	cost.finds = cost.finds + 1
	local found = ents.FindInSphere((a + c) * 0.5, (c - a):Length() * 0.5
		+ Units.khcm_to_u(Params.shotRadius.value + n * Params.shotSpeedMax.value) + MARGIN)
	if KH2Sora.BossNear then found = KH2Sora.BossNear(ply, found) end -- (his balls may reach out of his box)
	for _, ent in ipairs(found) do
		list[#list + 1] = body(ply, ent)
	end
	return list
end

local Actor = include("kh2sora/core/actor.lua")
local function fly(b, list)
	local tgt = b.tgt
	if tgt and not (IsValid(tgt) and KH2Sora.HitKind(b.ply, tgt)) then b.tgt, tgt = nil, nil end
	local alive = Shots.step(b, tgt and kh(Actor.point_now(tgt)) or nil)
	local stop, what = wall(b.prev, b.pos, b.ply)
	if stop then b.pos = stop end
	local i, ball = Shots.hits(b, list)
	while i and not (IsValid(list[i].ent) and KH2Sora.HitKind(b.ply, list[i].ent)) do -- an earlier bullet of this tick killed it
		table.remove(list, i)
		i, ball = Shots.hits(b, list)
	end
	if i then return strike(b, list[i], ball) end
	if stop then
		local t = body(b.ply, what) -- a prop he may hit, touched away from its middle
		if t then return strike(b, t) end
		return finish(b, "wall")
	end
	if not alive then finish(b, "life") end
end

hook.Add("Tick", "kh2sora_shots", function()
	if #live == 0 then
		acc = 0
		return
	end
	acc = acc + engine.TickInterval() * GFR_S
	local n = math.floor(acc + 1e-6)
	acc = acc - n
	if n < 1 then return end
	local t0 = debug() and SysTime() or nil
	local memo = {}
	for i = 1, #live do
		local b = live[i]
		for _ = 1, n do
			if b.why then break end
			local why = owner(b) -- each GFR: a hit may have killed him / ended the duel
			if why then
				finish(b, why)
			else
				memo[b.ply] = memo[b.ply] or near(b.ply, n)
				fly(b, memo[b.ply])
			end
		end
	end
	cost.ticks, cost.most = cost.ticks + 1, math.max(cost.most, #live)
	if t0 then
		local ms = (SysTime() - t0) * 1000
		cost.ms, cost.max = cost.ms + ms, math.max(cost.max, ms)
	end
	sweepOut()
end)

function KH2Sora.ShotList() return live end -- kh2sora_dbg_shot_info
function KH2Sora.ShotCost() -- the numbers since the last call (the same command)
	local c = cost
	cost = { ticks = 0, ms = 0, max = 0, finds = 0, traces = 0, most = 0 }
	return c
end
