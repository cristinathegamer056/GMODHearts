-- KH2 Limit Form's commands on the server (limit task 9): requests, MP, the projectiles' hits. The moves themselves are predicted
-- (core/loco.lua modes limit / airlimit, core/limit.lua). Off: nobody is in form 3 while kh2sora_feature_limit or kh2sora_feature_drive is 0.
--   Request: net kh2sora_drive op 3 + UInt(4) index (or kh2sora_dbg_limit_as) -> KH2Sora.DriveRequest (its rate limit) ->
--     KH2Sora.LimitRequest(ply, idx): Limit.decide, the Keyblade in his hands (as a spell; GUESS), then the MP is paid (KH2 pays at the
--     command: EXE) and the Drive queue takes 16 + idx.
--   The step that takes it starts the Limit or refuses it (air / busy / form): then, and when the queue entry is gone in any other way, the
--     MP goes back. MP Charge stands still while a Limit runs (KH2Sora.MPPause; EXE: limit research).
--   A Limit lives until its last shot is gone (DATA limi script L5841: trap_limit_reference; EXE): till then no new one (why =
--     limit) and no MP Charge. The thrown Keyblade is no part of that (trap_magic_start_thread); it ends with its motion anyway.
--   KH2Sora.LimitStale(ply) -> bool: his Limit motion is longer on the server's clock than it is: his client stands still or runs slow.
--     After STALE_GRACE more its NO_HIT frames protect him no more (sv_hurt.lua), and the throw is over (core/limitshot.lua `life`).
--   KH2Sora.LimitStep(ply, s, pos): sh_move.lua, after each server Loco step with the Drive feature on.
--   Projectiles: core/limitshot.lua through sh_limit.lua, whole GFR of game time in the Tick hook. Hits only here: a throw takes each
--     target once (atkp 1866 / 1867), a shot one target (1862), through sv_combat.lua's KH2Sora.LimitShotHit (Keyblade damage
--     rules: duel / pvp, party, KH2 reaction, gauge). No lag compensation (game time, as the spells).
-- Logs: kh2sora: LIMIT req ply=%d cmd=%s ok=%d why=%s mp=%d | LIMIT start ply=%d cmd=%s seq=%d | LIMIT refused ply=%d why=%s |
--   LIMIT press ply=%d cmd=%d name=%s motion=%s left=%d | LIMIT end ply=%d why=done|land|fall|hit|revert|off|death|become|reset |
--   LSHOT spawn ply=%d kind=raid|judgment|shot n=%d | LSHOT end ply=%d kind=%s why=hit|wall|caught|life|cut gfr=%d (the shots: one line
--   when the last of a ring is gone, with hits=%d)
--   kh2sora_debug_move 1: LIMIT step ply=%d motion=%s seq=%d | LIMIT lost ply=%d motion=%s gfr=%d (a press with no offer)
if not SERVER then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Limit = need("kh2sora/core/limit.lua")
local Drive = need("kh2sora/core/drive.lua")
local Forms = need("kh2sora/core/forms.lua")
local MP = need("kh2sora/core/mp.lua")
local Attack = need("kh2sora/core/attack.lua")
local Pack = need("kh2sora/core/loco_pack.lua")
local Units = need("kh2sora/core/units.lua")
local M = need("kh2sora/core/movemath.lua")
local GFR_S = need("kh2sora/core/clock.lua").GFR_PER_SECOND

local cvDebug = GetConVar("kh2sora_debug_move")
local live = {} -- ply -> { p, ... }
local running = {} -- ply -> { key, over = why its motions ended | nil, till = when the motion now must be over }

local function idx(ply) return ply:EntIndex() end
local function dbg(fmt, ...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end
local function flag(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end
local function modeOf(ply)
	local m = ply.GetMode and ply:GetMode() or 0
	return m ~= 0 and Pack.mode_name(m) or nil
end

-- ---------------------------------------------------------------- the request
-- the MP of a command that did not start goes back
local function refund(ply)
	local pay = ply.kh2sora_limit_pay
	if not pay then return end
	ply.kh2sora_limit_pay = nil
	KH2Sora.MPPause(ply, false)
	KH2Sora.MPRefund(ply, pay.cost, pay.started)
end

function KH2Sora.LimitRequest(ply, i)
	local c = Limit.CMDS[i]
	local pool = KH2Sora.MPOf(ply)
	local ok, why = Limit.decide(pool or MP.new(), i, {
		queued = not Drive.queue_free(ply:GetDriveSeq(), ply:GetKS_drive_done()), on = pool ~= nil and Forms.enabled(Limit.FORM, flag),
		form = ply:GetKS_form(), data = KH2Sora.FormData ~= nil and KH2Sora.FormData[Limit.FORM] == true,
		st = KH2Sora.DriveState and KH2Sora.DriveState(ply) or nil, running = Limit.MODES[modeOf(ply)] == true or running[ply] ~= nil,
		over = KH2Sora.FightOver ~= nil and KH2Sora.FightOver(ply),
	}, MP)
	if ok and not KH2Sora.HasKeyblade(ply) then ok, why = nil, "weapon" end
	if ok then
		local started, no = KH2Sora.MPSpend(ply, c.mp, "limit")
		if started == nil then
			ok, why = nil, no
		else
			ply.kh2sora_limit_pay = { cost = c.mp, started = started }
			KH2Sora.MPPause(ply, true)
			KH2Sora.DriveQueue(ply, Limit.REQ + i)
		end
	end
	KH2Sora.Log("LIMIT req ply=%d cmd=%s ok=%d why=%s mp=%d", idx(ply), c and c.key or tostring(i), ok and 1 or 0, ok and "-" or tostring(why),
		pool and pool.mp or 0)
	return ok == true, why
end

-- ---------------------------------------------------------------- the steps
local STALE_GRACE = 0.1 -- s: the jitter of a healthy connection must not cost him his NO_HIT frames (ours)
local function serverTime() return engine.TickCount() * engine.TickInterval() end -- (CurTime is the client's inside a Move)

function KH2Sora.LimitStale(ply)
	if KH2Sora.TrinityStale and KH2Sora.TrinityStale(ply) then return true end -- (sv_trinity.lua: the same for Trinity Limit)
	local r = running[ply]
	return r ~= nil and r.till ~= nil and Limit.MODES[modeOf(ply)] == true and serverTime() > r.till + STALE_GRACE
end

local function shotsOut(ply)
	for _, p in ipairs(live[ply] or {}) do
		if p.kind == "shot" then return true end
	end
	return false
end

-- its motions are over: so is the Limit, once no shot flies
local function ended(ply, why)
	local r = running[ply]
	if not r then return end
	r.over = r.over or why
	if shotsOut(ply) then return end
	why = r.over
	running[ply] = nil
	KH2Sora.MPPause(ply, false)
	KH2Sora.Log("LIMIT end ply=%d why=%s", idx(ply), tostring(why))
end

local function spawn(ply, s, pos)
	local ev = s.ev
	local list = KH2Sora.LimitSpawn(ply, { throw = ev.limit_throw, ring = ev.limit_ring }, pos, s.yaw, s.swing)
	if #list == 0 then return end
	local group = { left = #list, hits = 0 }
	live[ply] = live[ply] or { acc = 0 }
	for _, p in ipairs(list) do
		p.group, p.yaw, p.swing = group, s.yaw, s.swing
		table.insert(live[ply], p)
	end
	KH2Sora.Log("LSHOT spawn ply=%d kind=%s n=%d", idx(ply), ev.limit_throw or "shot", #list)
end

function KH2Sora.LimitStep(ply, s, pos)
	local ev = s.ev
	if ev.limit_refused then
		KH2Sora.Log("LIMIT refused ply=%d why=%s", idx(ply), ev.limit_refused)
		refund(ply)
	end
	if ev.limit_end and running[ply] then ended(ply, ev.limit_end) end
	if ev.limit_start then
		ply.kh2sora_limit_pay = nil
		running[ply] = { key = ev.limit_start }
		KH2Sora.Log("LIMIT start ply=%d cmd=%s seq=%d", idx(ply), ev.limit_start, s.drive_done or 0)
	end
	if ev.limit_press then
		KH2Sora.Log("LIMIT press ply=%d cmd=%d name=%s motion=%s left=%d", idx(ply), ev.limit_press, tostring(Limit.LABEL[ev.limit_press]),
			tostring(s.atk), s.d75 or 0)
	end
	if ev.limit_step and running[ply] then
		local row = KH2Sora.FormGen and KH2Sora.FormGen[Limit.FORM] and KH2Sora.FormGen[Limit.FORM].motion[ev.limit_step]
		running[ply].till = row and serverTime() + row.frames / GFR_S or nil
	end
	if ev.limit_step then dbg("LIMIT step ply=%d motion=%s seq=%d", idx(ply), ev.limit_step, s.swing or 0) end
	if ev.limit_lost then dbg("LIMIT lost ply=%d motion=%s gfr=%d", idx(ply), tostring(s.atk), s.gfr) end
	if ev.limit_throw or ev.limit_ring then spawn(ply, s, pos) end
end

-- ---------------------------------------------------------------- the projectiles
local function kh(v) return M.from_gmod(v.x, v.y, v.z) end
local function gm(p) return Vector(M.to_gmod(p)) end

-- a target's body for LimitShot.hits (as sv_magic.lua's)
local function body(ply, ent)
	local kind = IsValid(ent) and KH2Sora.HitKind(ply, ent)
	if not kind then return nil end
	local mn, mx = ent:WorldSpaceAABB()
	local t = { ent = ent, key = ent:EntIndex(), kind = kind, pos = kh((mn + mx) * 0.5), r = Units.u_to_khcm(math.min(mx.x - mn.x, mx.y - mn.y) * 0.5),
		h = Units.u_to_khcm((mx.z - mn.z) * 0.5), mn = mn, mx = mx }
	if ent.kh2sora_boss and KH2Sora.BossTarget then return KH2Sora.BossTarget(t, kh) end -- the balls on his bones
	return t
end

local function strike(ply, p, ctx)
	local LS = KH2Sora.LimitShot
	if p.kind == "shot" and p.age <= p.wait then return end
	local at = p.mid or p.pos -- (Judgment's attack does not wobble)
	local c, r = gm(at), Units.khcm_to_u(LS.radius(p))
	local targets = {}
	for _, ent in ipairs(ctx.near or {}) do
		local b = ctx.bodies[ent]
		if b == nil and IsValid(ent) then
			local mn, mx = ent:WorldSpaceAABB()
			local dx, dy, dz = math.max(mn.x - c.x, 0, c.x - mx.x), math.max(mn.y - c.y, 0, c.y - mx.y), math.max(mn.z - c.z, 0, c.z - mx.z)
			if ent.kh2sora_boss or dx * dx + dy * dy + dz * dz <= r * r then -- (who he is only for those in reach)
				b = body(ply, ent) or false
				ctx.bodies[ent] = b
			end
		end
		if b then targets[#targets + 1] = b end
	end
	if #targets == 0 then return end
	for _, t in ipairs(LS.hits(p, targets)) do
		if IsValid(t.ent) and not (t.kind ~= "prop" and KH2Sora.IsDead(t.ent)) then
			local near = KH2Sora.HitNear(t, c, t.ball)
			local d = gm({ x = p.dir.x, y = 0, z = p.dir.z }) -- pushed along the flight (GUESS)
			p.group.hits = p.group.hits + 1
			local spark, _, rel, ball = KH2Sora.HitContact(ply, t.kind, c, t.mn, t.mx, t.ent, t.at, t.ball)
			KH2Sora.LimitShotHit(ply, { ent = t.ent, kind = t.kind, atkp = LS.atkp(p), swing = p.swing, pos = near, at = spark, rel = rel, ball = ball, dir = d, yaw = p.yaw,
				vol = { c = at, r = LS.radius(p), h = LS.radius(p) } })
		end
	end
end

local function gone(ply, p, why)
	local g = p.group
	g.left = g.left - 1
	if g.left > 0 then return end
	KH2Sora.Log("LSHOT end ply=%d kind=%s why=%s gfr=%d hits=%d", IsValid(ply) and idx(ply) or 0, p.kind == "shot" and "shot" or p.judgment and "judgment"
		or "raid", tostring(why), p.age, g.hits)
end

local function stepAll(ply, list, n)
	local mode, form = modeOf(ply), ply:GetKS_form()
	local ctx = KH2Sora.LimitCtx(ply, ply:Alive() and KH2Sora.IsSora(ply) and mode or nil, form,
		Limit.MODES[mode] and Attack.motion_name(ply:GetKS_atk()) or nil, ply:GetKS_swing(), list)
	ctx.bodies = {}
	if ctx.near and KH2Sora.BossNear then ctx.near = KH2Sora.BossNear(ply, ctx.near) end -- (his balls may reach out of his box)
	for _ = 1, n do
		for i = #list, 1, -1 do
			local p = list[i]
			local ok, why = KH2Sora.LimitShot.step(p, ctx)
			if ok then
				strike(ply, p, ctx)
				if p.done then ok, why = false, p.done end
			end
			if not ok then
				table.remove(list, i)
				gone(ply, p, why)
			end
		end
	end
end

hook.Add("Tick", "kh2sora_limit", function()
	for ply in pairs(running) do -- ended outside a Loco step
		if not IsValid(ply) then
			running[ply] = nil
		elseif not ply:Alive() then
			ended(ply, "death")
		elseif not KH2Sora.IsSora(ply) then
			ended(ply, "become")
		elseif running[ply].over or not Limit.MODES[modeOf(ply)] then
			ended(ply, "reset")
		end
	end
	for _, ply in ipairs(player.GetAll()) do -- a queue entry dropped without a step (death, become, a teleport)
		if ply.kh2sora_limit_pay and (not ply.GetDriveSeq or Drive.queue_free(ply:GetDriveSeq(), ply:GetKS_drive_done())) then refund(ply) end
	end
	if next(live) == nil then return end
	local due = engine.TickInterval() * GFR_S
	for ply, list in pairs(live) do
		if not IsValid(ply) or not ply.GetKS_form then
			live[ply] = nil
		else
			list.acc = list.acc + due
			local n = math.floor(list.acc + 1e-6)
			list.acc = list.acc - n
			if n > 0 then stepAll(ply, list, n) end
			if #list == 0 then live[ply] = nil end
		end
	end
end)

hook.Add("PlayerDisconnected", "kh2sora_limit", function(ply) live[ply], running[ply] = nil, nil end)
