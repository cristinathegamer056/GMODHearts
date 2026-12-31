-- Trinity Limit alone, both realms: who may, what the Move hook gives to and takes from core/trinmove.lua (the rules: core/trinity.lua). The server's half: sv_trinity.lua ; the screen:
-- cl_trinity.lua ; the menu's list: cl_trinmenu.lua. Switch kh2sora_feature_trinity (0): off, nobody starts it and who is in it falls out of it at once.
--   KH2Sora.TrinityOn() -> bool ; KH2Sora.TrinityState(ply) -> s     for Trinity.can: may he now? The step asks the same, with what only it knows ; s.below: KH2's orange row
--   KH2Sora.TrinityOf(ply) -> f | nil           he is in it: f = what TrinMove.brk / left / stops take, from the networked state, for every player ; also a late joiner's
--   KH2Sora.TrinityAsk()                        client: the row was chosen (he is in it: "Stop"). Goes out as a press in his commands (core/presshold.lua PRESS), so his own PC starts it in
--                                               the same command as the server, whatever the ping ; KH2Sora.TakeTrinity() -> press | 0   once, cl_input.lua's sender
--   KH2Sora.TrinityPose(ply) -> "fall" | "idle" | nil     what is drawn in a gap (the motion is over, the Limit is not)
-- Where the target is. An enemy that walks is somewhere else on each side of the line, so he would be put right again and again. So the server says where it has the targets
-- (net kh2sora_trin, unreliable, only while he could begin it or is in it, only when something moved), numbered; his commands carry the number his PC used (the command's upmove,
-- nothing else reads it), and both sides work every step out of the same rows, run again or not. A number the server does not know any more, or whose rows were true more than AGE ago,
-- a bot, singleplayer: his own rows. Whom a warp goes to must also be a target of his on the server at this moment. No Trinity for him now: the server forgets the rows, number 0 tells him so.
--   KH2Sora.TrinityRows is cl_trinmenu.lua's ; KH2Sora.TrinitySeen() -> number for the command ; KH2Sora.TrinityHear(n, rec) puts one in (the net message, tests)
-- For sh_move.lua: TrinityLatch (the press, kept until a step takes it), TrinityInput (before a step), TrinityAfter (after it), and on the server TrinityShare (after the tick's steps)
-- No NetworkVar of its own: mode "trinity", the rest as TrinMove.pack says
KH2Sora = KH2Sora or {}
local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Pack = need("kh2sora/core/loco_pack.lua")
local TrinMove = need("kh2sora/core/trinmove.lua")
local Trinity = TrinMove.Trinity
local PressHold = need("kh2sora/core/presshold.lua")
local Combo = need("kh2sora/core/combo.lua")
local Target = need("kh2sora/core/target.lua")
local Params = need("kh2sora/core/params.lua")
local M = need("kh2sora/core/movemath.lua")
local Units = need("kh2sora/core/units.lua")
local cvOn, cvDebug, cvStance = GetConVar("kh2sora_feature_trinity"), nil, GetConVar("kh2sora_feature_battlestance")
local MODE, MOTION, LACKS, WAIT = Pack.mode_id(TrinMove.MODE), TrinMove.MOTION, "kh2sora_trin_nobuild", 262144
local LOCO -- sh_move.lua's Loco, whose Combo has the build's motions (KH2Sora.TrinityLoco)

function KH2Sora.TrinityOn() return cvOn ~= nil and cvOn:GetBool() end
function KH2Sora.TrinityLoco(L) LOCO = L end

local function door(ply) return KH2Sora.TownPassing ~= nil and KH2Sora.TownPassing(ply) and true or false end -- on his way through a door of Twilight Town (the server knows)
-- the host's build has the motion ; a client also asks its own: he would stand there without a picture
local function data()
	if GetGlobalBool(LACKS, false) then return false end
	local C = LOCO and LOCO.Combo or Combo
	if CLIENT and KH2Sora.TrinityDrawn and not KH2Sora.TrinityDrawn() then return false end
	return C.can_end(MOTION, 0) and true or false
end
KH2Sora.TrinityData = data

local F = {} -- (one table, used again each time)
local function facts(ply)
	local s = F
	for k in pairs(s) do s[k] = nil end
	s.on = KH2Sora.TrinityOn() and KH2Sora.IsSora(ply) and ply.GetKS_y ~= nil
	if not s.on then return s end
	s.data = data()
	local set = KH2Sora.AbilKept(ply).set
	s.ability, s.boost = (set.trinitylimit or 0) > 0, (set.combinationboost or 0) > 0
	s.over = KH2Sora.FightOver ~= nil and KH2Sora.FightOver(ply)
	s.duel = KH2Sora.DuelOpp ~= nil and KH2Sora.DuelOpp(ply) ~= nil
	s.form = ply:GetKS_form() ~= 0 and ply:GetKS_form() or ply:GetMode() == Pack.mode_id("drive") and 1 or 0
	s.battle = not (cvStance and cvStance:GetBool()) or ply:GetKS_bmode() ~= 0 -- (without KH2's battle stance nobody knows: ours)
	s.charging = ply:GetNW2Float("kh2sora_mpcharge", 0) > 0
	s.queued = ply:GetDriveSeq() ~= ply:GetKS_drive_done()
	s.running = ply:GetMode() == MODE
	return s
end
function KH2Sora.TrinityState(ply)
	local s = facts(ply)
	if not s.on then return s end
	local st = KH2Sora.DriveState and KH2Sora.DriveState(ply)
	s.free = st ~= nil and st.cmd and KH2Sora.HasKeyblade(ply) and not door(ply) and true or false
	s.running = s.running or st ~= nil and Pack.mode_name(ply:GetMode()):find("limit", 1, true) ~= nil
	s.below = true -- KH2 compares its 255 as a number (EXE) and its Sora never has as much: orange, with full MP too. (Here a host may give him more: the look stays KH2's)
	return s
end

local V = {}
function KH2Sora.TrinityOf(ply)
	if not ply.GetKS_y or ply:GetMode() ~= MODE then return nil end
	V.mode, V.gfr, V.d74, V.d75, V.bmin = TrinMove.MODE, ply:GetModeGFR(), ply:GetKS_d74(), ply:GetKS_d75(), ply:GetKS_bmin()
	return V
end
function KH2Sora.TrinityPose(ply)
	if not ply.GetKS_atk or ply:GetMode() ~= MODE or ply:GetKS_atk() > 0 then return nil end
	return ply:GetKS_w_on_ground() and "idle" or "fall"
end

-- ---------------------------------------------------------------- the rows both sides use
local KEEP = 256 -- numbers: 1 .. 255, then again (0 = none) ; more than a second of them at every tick rate
local heard = setmetatable({}, { __mode = "k" }) -- ply -> { [n] = rec, last = n }
KH2Sora.TrinityHeard = heard
function KH2Sora.TrinityHear(ply, n, rec) -- rec = { rows, auto = the id of the first one | nil }
	local h = heard[ply] or {}
	heard[ply] = h
	h.last = n
	if n == 0 then return end -- (his PC: the server has none any more ; the rows stay for commands that are run again)
	h[n] = rec
	local old = (n + 28) % KEEP -- (the oldest go: a number that comes round again is never an old one)
	for i = 0, 3 do h[(old + i) % KEEP] = nil end
end
local OWN = { rows = nil, auto = nil }
local AGE = 1 -- s: longer than any playable connection is behind (ours)
local function serverTime() return engine.TickCount() * engine.TickInterval() end -- (CurTime is the client's inside a Move)
local function record(ply, mv, cands, autoId)
	local n = math.floor((mv.GetUpSpeed and mv:GetUpSpeed() or 0) + 0.5)
	local h = heard[ply]
	local r = n > 0 and h and h[n]
	if r and (CLIENT or serverTime() - (r.seen or -AGE) <= AGE) then return r end
	OWN.rows, OWN.auto = cands or {}, autoId
	return OWN
end
local function rowOf(rec, id)
	if not id then return nil end
	for _, c in ipairs(rec.rows) do if c.id == id then return c end end
end

-- whom he may be warped to: the server asks who is a target of his now (dead, gone, a friend, in another area: no way there, whatever the command says)
local MAY = { rows = nil, auto = nil }
local function may(rec, cands, autoId)
	if CLIENT or rec == OWN then return rec end
	MAY.rows, MAY.auto = {}, rec.auto
	for _, r in ipairs(rec.rows) do
		for _, c in ipairs(cands or {}) do if c.id == r.id and Target.usable(c) then MAY.rows[#MAY.rows + 1] = r end end
	end
	if MAY.rows[1] or not rec.rows[1] then return MAY end
	OWN.rows, OWN.auto = cands or {}, autoId -- none of them is left: as it is here now
	return OWN
end
-- somebody else has set his place (sh_move.lua, both sides), d u from where he was: farther than KH2 lets him fly to his target (core/trinity.lua FAR) and he has none any more: he would fly
-- back through half the map. KH2's script moves nobody so ; ours. In the networked state, which a tick without a step has too
function KH2Sora.TrinityMoved(ply, d)
	if ply:GetMode() ~= MODE or Units.u_to_khcm(d) <= Trinity.FAR then return end
	ply:SetKS_d75(TrinMove.lose(ply:GetKS_d75()))
	ply:SetKS_cmd_lock(0)
end

-- ---------------------------------------------------------------- the Move hook's
-- press = this command's (0: none, or counted before), kept = one waits since the last step, n = the steps of this tick -> what KS_cast_latch keeps of it ; cl.trin = for the first step
function KH2Sora.TrinityLatch(cl, press, kept, n)
	if not KH2Sora.TrinityOn() then return 0 end
	local ask = press == PressHold.TRINITY or kept > 0
	if n > 0 then
		cl.trin = ask or nil
		return 0
	end
	return ask and WAIT or 0
end
local I = {}
-- clear(ply, pos, to) -> Vector: how far he comes (sh_move.lua CV.TrinClear) ; armed = the Keyblade is out and KH2's attacks are on
function KH2Sora.TrinityInput(ply, input, s, cl, mv, pos, cands, lockId, autoId, armed, clear)
	local f, t = facts(ply), I
	for k in pairs(t) do t[k] = nil end
	input.trinity = t
	t.ask, cl.trin = cl.trin, nil
	t.brk, cl.brk = cl.brk, nil
	t.me = M.from_gmod(pos.x, pos.y, pos.z)
	local rec = record(ply, mv, cands, autoId)
	t.row = function(id) -- (the server took another one than his PC meant: until his number has him, as he is here)
		return rowOf(rec, id) or SERVER and cands and rowOf({ rows = cands }, id) or nil
	end
	t.place = function()
		local w = may(rec, cands, autoId)
		local place = Trinity.warp({ target = rowOf(w, lockId) or rowOf(w, w.auto), list = w.rows, yaw = s.yaw }, t.me, function(_, to)
			local gx, gy, gz = M.to_gmod(to)
			t.at = clear(ply, pos, Vector(gx, gy, gz))
			local k = M.from_gmod(t.at.x, t.at.y, t.at.z)
			return k.x, k.y, k.z
		end)
		place.pos = t.at or pos
		return place
	end
	if s.trin then
		t.cut = not f.on and "off" or not armed and "weapon" or f.duel and "duel" or (s.form or 0) ~= 0 and "form" or nil
	else
		f.free = armed and not door(ply)
		f.running = false
		f.form = (s.form or 0) ~= 0 and s.form or f.form
		local _, why = Trinity.can(f)
		t.why, t.boost = why, f.boost
	end
end
function KH2Sora.TrinityAfter(ply, s)
	local ev = s.ev
	if SERVER and KH2Sora.TrinityStep then KH2Sora.TrinityStep(ply, s) end
	cvDebug = cvDebug or GetConVar("kh2sora_debug_move") -- (made by sh_move.lua, which loads after this file)
	if not (ev.trin_start or ev.trin_brk or ev.trin_stop or ev.trin_end or ev.trin_refused) or not (cvDebug and cvDebug:GetBool()) or CLIENT and not IsFirstTimePredicted() then return end
	local cmd, tag = ply:GetCurrentCommand(), SERVER and "TRINITY step" or "TRINITY pred"
	local n, id = cmd and cmd:CommandNumber() or -1, ply:EntIndex()
	local p = ev.trin_start or ev.trin_brk
	if p then
		KH2Sora.Log("%s %s ply=%d target=%s to=%.1f,%.1f,%.1f stopped=%d time=%.1f cmd=%d", tag, ev.trin_start and "start" or "break", id, tostring(p.id or "spot"), p.pos.x, p.pos.y, p.pos.z,
			p.stopped and 1 or 0, s.trin and s.trin.time or 0, n)
	end
	if ev.trin_stop then KH2Sora.Log("%s stop ply=%d cmd=%d", tag, id, n) end
	if ev.trin_end then KH2Sora.Log("%s end ply=%d why=%s cmd=%d", tag, id, tostring(ev.trin_end), n) end
	if ev.trin_refused then KH2Sora.Log("%s refused ply=%d why=%s cmd=%d", tag, id, tostring(ev.trin_refused), n) end
end

if SERVER then
	-- what the server says about the targets
	util.AddNetworkString("kh2sora_trin")
	local NetEnd = need("kh2sora/core/netend.lua") -- how a net message ends and goes
	local MOST, STICK, AGAIN = 5, 1, 0.25 -- rows ; s a target stays in them ; s until the same are said again to one who has not said yet that he has them (ours)
	local said = setmetatable({}, { __mode = "k" }) -- ply -> { n, rows, auto, at, since = { [id] = time } }
	local function near(cands, pos) -- the nearest as Trinity.warp looks for one
		local k = M.from_gmod(pos.x, pos.y, pos.z)
		local p = Trinity.warp({ list = cands, yaw = 0 }, k, function(from) return from.x, from.y, from.z end)
		return p.id
	end
	local function same(a, b)
		if a.auto ~= b.auto or #a.rows ~= #b.rows then return false end
		for i, r in ipairs(a.rows) do
			local q = b.rows[i]
			if r.id ~= q.id or r.x ~= q.x or r.y ~= q.y or r.z ~= q.z or r.r ~= q.r or r.h ~= q.h or r.up ~= q.up or r.noauto ~= q.noauto then return false end
		end
		return true
	end
	local bye = setmetatable({}, { __mode = "k" }) -- ply -> when he was told last that there are none
	local function hush(ply, mv)
		local h = heard[ply]
		said[ply] = nil
		if not h then return end
		if next(h, next(h)) ~= nil then heard[ply] = { last = h.last } end -- (the numbers go on: an old one never means a new row)
		local now = serverTime()
		if mv:GetUpSpeed() < 0.5 or bye[ply] and now - bye[ply] < AGAIN then return end
		bye[ply] = now
		net.Start("kh2sora_trin", true)
		net.WriteUInt(0, 8)
		net.WriteUInt(0, 13)
		net.WriteUInt(0, 3)
		NetEnd.to(ply)
	end
	function KH2Sora.TrinityShare(ply, s, mv, pos, cands, lockId, autoId)
		if not cands or ply:IsBot() or game.SinglePlayer() then return end
		local in_it = s.trin ~= nil or ply:GetMode() == MODE
		if not in_it then
			local f = facts(ply)
			f.free, f.charging = true, false
			if not Trinity.can(f) then return hush(ply, mv) end
		end
		local t = said[ply] or { n = heard[ply] and heard[ply].last or 0, rows = {}, at = -1, since = {} }
		local now = serverTime()
		local first = lockId or autoId
		local at = s.trin and s.trin.id or not s.trin and in_it and ply:GetKS_cmd_lock() or 0 -- (a tick without a step has the networked state only)
		local must = { at > 0 and at or false, first or false, near(cands, pos) or false } -- in this order, then the others that stay a while, the nearest first
		for _, id in ipairs(must) do if id then t.since[id] = now end end
		local rec, by, rest, has = { rows = {}, auto = first }, {}, {}, {}
		local k = M.from_gmod(pos.x, pos.y, pos.z)
		for _, c in ipairs(cands) do
			by[c.id] = c
			local at = t.since[c.id]
			if at and now - at <= STICK and Target.usable(c) then
				local rank = c.id == must[1] and 1 or c.id == must[2] and 2 or c.id == must[3] and 3 or 4
				rest[#rest + 1] = { id = c.id, rank = rank, d = (c.x - k.x) ^ 2 + (c.z - k.z) ^ 2 }
			end
		end
		table.sort(rest, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end if a.d ~= b.d then return a.d < b.d end return a.id < b.id end)
		for i = 1, math.min(MOST, #rest) do has[rest[i].id] = true end
		for _, c in ipairs(cands) do -- (by id: the same ones in the same order are the same rows)
			if has[c.id] then
				local a, b = Vector(c.x, c.y, c.z), Vector(c.r or Params.tgtR.value, c.h or Params.tgtUp.value, c.up or c.h or Params.tgtUp.value) -- 32 bits, as the message has them
				rec.rows[#rec.rows + 1] = { id = c.id, x = a.x, y = a.y, z = a.z, r = b.x, h = b.y, up = b.z, noauto = c.noauto and true or nil, alive = true }
			end
		end
		for id, at in pairs(t.since) do if now - at > STICK or not by[id] then t.since[id] = nil end end
		if rec.auto and not rowOf(rec, rec.auto) then rec.auto = nil end
		local fresh = t.n == 0 or not said[ply] or not same(rec, t)
		if fresh then
			t.n = t.n % (KEEP - 1) + 1
			t.rows, t.auto = rec.rows, rec.auto
			t.rec = rec
			KH2Sora.TrinityHear(ply, t.n, rec)
		end
		t.rec.seen = now -- (still true)
		if not fresh and (math.floor(mv:GetUpSpeed() + 0.5) == t.n or now - t.at < AGAIN) then return end
		said[ply], t.at = t, now
		net.Start("kh2sora_trin", true)
		net.WriteUInt(t.n, 8)
		net.WriteUInt(t.auto or 0, 13)
		net.WriteUInt(#t.rows, 3)
		for _, r in ipairs(t.rows) do
			net.WriteUInt(r.id, 13)
			net.WriteBool(r.noauto == true)
			for _, k in ipairs({ "x", "y", "z", "r", "h", "up" }) do net.WriteFloat(r[k]) end
		end
		NetEnd.to(ply)
	end
	local lacks, told = false, false
	local function tell()
		if not lacks or told or not KH2Sora.TrinityOn() then return end
		told = true
		KH2Sora.Log("TRINITY not in this build: nobody can start it (run Setup again)")
	end
	KH2Sora.GenLoad:when("kh2sora/gen/combat.lua", {}, function(t)
		lacks = not (t and t.motion and t.motion[MOTION])
		SetGlobalBool(LACKS, lacks)
		tell()
	end)
	cvars.AddChangeCallback("kh2sora_feature_trinity", tell, "kh2sora_trinity")
	return
end

net.Receive("kh2sora_trin", function()
	local n, auto = net.ReadUInt(8), net.ReadUInt(13)
	local rec = { rows = {}, auto = auto > 0 and auto or nil }
	for i = 1, net.ReadUInt(3) do
		local r = { id = net.ReadUInt(13), noauto = net.ReadBool() or nil, alive = true }
		for _, k in ipairs({ "x", "y", "z", "r", "h", "up" }) do r[k] = net.ReadFloat() end
		rec.rows[i] = r
	end
	local ply = LocalPlayer()
	if IsValid(ply) then KH2Sora.TrinityHear(ply, n, rec) end
end)
function KH2Sora.TrinitySeen()
	if not KH2Sora.TrinityOn() then return 0 end
	local h = heard[LocalPlayer()]
	return h and h.last or 0
end
local want = 0
function KH2Sora.TrinityAsk() want = PressHold.TRINITY end
function KH2Sora.TakeTrinity()
	local w = want
	want = 0
	return KH2Sora.TrinityOn() and w or 0
end
