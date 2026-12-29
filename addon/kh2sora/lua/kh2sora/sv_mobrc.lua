-- An ordinary enemy's reaction commands and holds on the server (plan 2026-12-26 heartless-nobodies, T8; core/mobrc.lua: who gets which). f = KH2Sora.MobFight's
-- record; the holding itself is the bosses' (KH2Sora.BossShare), and so are the messages and the client's half (cl_bosshud.lua, cl_boss.lua).
-- NW2Entity "kh2sora_mob" on a player: the enemy that holds him; else the one whose command he is offered; else the nearest one with commands within MobRc.NEAR.
-- The last is why his client knows the enemy before the command comes: a command without one is dropped there (cl_bosshud.lua slotEntry), and an entity and a
-- message do not arrive in a fixed order. Where both begin in one moment the command is said once more, SETTLE later.
--   KH2Sora.MobHoldFrame(f, evs, ft)   after each KH2 frame of its script: when holds and cameras begin and end, the white
--   KH2Sora.MobHoldTick(f)             once a tick: who is held, where; who may not be held any more goes free
--   KH2Sora.MobPress(p, cmd, slot)     he pressed (sv_boss.lua's net message): the first one gets it
--   KH2Sora.MobLetGo(f)                it goes, however: whom it held is free, on a place where he has room, without its white and its camera
-- Offered to Soras only: the held one's motion is in Sora's models. Log: "MOB press refused .." (kh2sora_debug_boss 1), "MOB ERROR .."
if not SERVER then return end
KH2Sora = KH2Sora or {}

local MobRc = include("kh2sora/core/mobrc.lua")
local share = KH2Sora.MobShare -- (sv_mob.lua: its mobs, log, the loaded cores M and S)
local mobs = share.mobs
local SETTLE = 0.25 -- s (ours)
local BLANK = { fight = { f = {} } } -- a run in which nobody is offered anything (KH2Sora.BossShare.offers)

local told = {} -- id -> { p, ent = what his kh2sora_mob is, was, wasAt = the one before, new = since when he has one at all, cam = the camera text an enemy put on him }
local book = {} -- id -> his offer as it was sent last (KH2Sora.BossShare.offers' f.offer, one for all enemies)
local NOTHING, AGAIN = "0,0,0,0,0", "again" -- in the book: he was told that there is none; what there is now is to be said, whatever it is
local used = nil -- the cores MobRc has
local room = {} -- core/mobrun.lua MobRun.room

local function cores()
	if used ~= share.M then
		used = share.M
		MobRc.use(used)
		used.MobRun.room = room
	end
	return share.M, share.S
end
local function stands(p) return IsValid(p) and p:Alive() and not (KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0) end
local function may(p) return stands(p) and KH2Sora.IsSora(p) and not KH2Sora.MobSpares(p) end
-- what one enemy asks about the server's others (core/mobrun.lua room)
function room.taken(mob, id)
	local f = mob.ent and mobs[mob.ent]
	if not f then return nil end
	local p = f.ply[id]
	if IsValid(p) and not may(p) then return true end
	return MobRc.taken(mobs, f, id)
end
function room.others(mob, x, y, z, r)
	local f, M, out = mob.ent and mobs[mob.ent], share.M, {}
	if not f then return out end
	local function place(g)
		local p = g.run.boss.pos
		return M.Ring.from_gmod(f.ring, M.Ring.to_gmod(g.ring, p.x, p.y, p.z))
	end
	for ent, g in pairs(mobs) do
		if g ~= f and KH2Sora.MobUp(ent) then
			local ax, ay, az = place(g)
			local d = (ax - x) ^ 2 + (ay - y) ^ 2 + (az - z) ^ 2
			if d <= r * r then
				out[#out + 1] = { key = g, obj = g.run.boss, d = d, place = function()
					if mobs[ent] ~= g or not KH2Sora.MobUp(ent) then return nil end
					local bx, by, bz = place(g)
					return bx, by, bz, g.run.boss.dir
				end }
			end
		end
	end
	table.sort(out, function(a, b) return a.d < b.d end)
	return out
end
local function has(t, k) return t ~= nil and next(t) ~= nil and (k == nil or t[k] ~= nil) end

local function camOff(t)
	if t.cam and IsValid(t.p) and t.p:GetNW2String("kh2sora_cam", "") == t.cam then t.p:SetNW2String("kh2sora_cam", "") end -- (a boss's is not ours)
	t.cam = nil
end
local function point(p, ent) -- ent | nil
	local id = p:UserID()
	local t = told[id]
	if not t or t.p ~= p then
		if not ent then return end
		t = { p = p }
		told[id] = t
	end
	if t.ent == ent then return end
	camOff(t) -- (its camera runs on after a hold, as in KH2, while the enemy is there and his)
	if t.ent then t.was, t.wasAt = t.ent, CurTime() else t.new = CurTime() end
	t.ent = ent
	p:SetNW2Entity("kh2sora_mob", ent or NULL)
end

local function whiteOff(f, id, p)
	if not has(f.whiteOn, id) then return end
	f.whiteOn[id] = nil
	if f.whiteOpen then f.whiteOpen[id] = nil end
	if IsValid(p) then share.S.whiteClear(p) end
end
-- the end of a hold that is not its motion's: nothing of it stays. stay: he is somewhere else already (a new life), so he is not put down beside the enemy
local function free(f, id, stay)
	local M, S = cores()
	local p = f.ply[id]
	M.BossRun.let_go(f.run, id)
	if f.duel and f.duel.id == id then f.duel = nil end
	S.holdMarks(f, math.max(f.stamp or 0, CurTime()))
	if stay then
		f.hold[id], f.at[id] = nil, nil
		if f.placed then f.placed[id] = nil end
		KH2Sora.BossUnhold(p, "spawn")
		if IsValid(p) then p:SetNW2String("kh2sora_capcam", "") end
		if f.camsent then f.camsent[id] = nil end
		if f.watchsent then f.watchsent[id] = nil end
	else S.holds(f) end
	whiteOff(f, id, p)
	if IsValid(p) then point(p, nil) end
end

function KH2Sora.MobHoldFrame(f, evs, ft)
	local M, S = cores()
	f.run.ent = f.ent -- (whose windows these are: BossRun.capture_hits)
	S.holdMarks(f, ft)
	S.camMarks(f, evs, ft)
	for _, e in ipairs(evs) do
		if e[1] == "screen" then
			f.white = f.white or {}
			f.white[#f.white + 1] = { e[2], ft, e[3] or 0, who = e.who }
		elseif e[1] == "freeze" then -- (once each, core/bdxcall/mob.lua 6,46 / 6,47; a duel that is broken off ends by itself: MobRc.duel)
			local id = e[2] and e[2] ~= 0 and (e.id or M.BossRun.holding(f.run))
			f.duel = id and { id = id, at = f.run.frames } or nil
		elseif e[1] == "pattack" then -- an attack of the player's that its script makes: whom it holds, or held last
			local fight = f.run.fight
			local id = e.id or fight.captured and M.BossFight.id_of(fight, fight.captured)
			local p = id and M.BossFight.is_in(fight, id) and share.plyOf(f, id)
			e[7] = e[7] or e.h
			if p and KH2Sora.MobScriptAttack then KH2Sora.MobScriptAttack(f, p, e) end
		end
	end
end

function KH2Sora.MobHoldTick(f)
	local M, S = cores()
	for id in pairs(M.BossRun.holds(f.run)) do
		local p = f.ply[id]
		if f.leaves or not may(p) then free(f, id) else point(p, f.ent) end
	end
	S.holds(f)
	for id in pairs(f.whiteOn or {}) do if not M.BossFight.is_in(f.run.fight, id) then whiteOff(f, id, f.ply[id]) end end
	for id in pairs(f.camn or {}) do
		local p, t = f.ply[id], told[id]
		if t and IsValid(p) and t.p == p and t.ent == f.ent and M.BossFight.is_in(f.run.fight, id) then t.cam = p:GetNW2String("kh2sora_cam", "") end
	end
end

-- who stands still for a duel: its script's frames (core/mobrun.lua still), and its effects on every screen (cl_bossfx.lua)
local function stills()
	local some = false
	for _, f in pairs(mobs) do if f.duel or f.mob.frozen then some = true break end end
	if not some then return end
	for ent, on in pairs(MobRc.stills(mobs)) do
		local f = mobs[ent]
		if on ~= (f.mob.frozen ~= nil) then
			share.M.MobRun.still(f.mob, on)
			ent:SetNW2Bool("kh2sora_still", on)
		end
	end
end

function KH2Sora.MobLetGo(f)
	local S = KH2Sora.BossShare
	if share.M then share.M.MobRun.forget(f.mob) end
	f.duel = nil
	local was = {}
	for id in pairs(f.hold or {}) do was[#was + 1] = id end
	local ok, err = pcall(S.holdsClear, f)
	for _, id in ipairs(was) do KH2Sora.BossUnhold(f.ply[id], "gone") end -- (whom an error left)
	for id in pairs(f.whiteOn or {}) do if IsValid(f.ply[id]) then S.whiteClear(f.ply[id]) end end
	f.whiteOn, f.rc = nil, nil
	for _, t in pairs(told) do if t.ent == f.ent and IsValid(t.p) then point(t.p, nil) end end
	if not ok then error(err, 0) end
end

function KH2Sora.MobPress(p, cmd, slot)
	if not (IsValid(p) and next(mobs)) or not may(p) then return end
	local M = cores()
	local id, t, late = p:UserID(), told[p:UserID()], M.BossCmd.late_frames(p:Ping() / 1000)
	if not t or t.p ~= p then return end
	local ok, why
	local function try(ent)
		if not (ent and mobs[ent]) then return end
		share.guarded(ent, function() ok, why = MobRc.press(mobs, id, ent, cmd, slot, late) end)
		if ok and mobs[ent] then point(p, ent) end
	end
	try(t.ent)
	-- (what he pressed may have been the one before's, which another enemy has taken the place of meanwhile)
	if not ok and why ~= "taken" and why ~= "float" and t.was ~= t.ent and t.wasAt and (CurTime() - t.wasAt) * M.Clock.GFR_PER_SECOND <= late then try(t.was) end
	if not ok and share.debug() then share.L("press refused %d cmd=%d slot=%d why=%s", id, cmd, slot, tostring(why)) end
end

-- ------------------------------------------------------------------ whose command each player sees
local function speak(p, run)
	local id = p:UserID()
	share.S.offers({ run = run, ply = { [id] = p }, offer = book })
end
local function choose()
	cores()
	local ids, who = {}, {}
	for _, p in ipairs(player.GetAll()) do
		if may(p) then local id = p:UserID(); ids[#ids + 1] = id; who[id] = p end
	end
	stills()
	local out = MobRc.offers(mobs, ids)
	for _, id in ipairs(ids) do
		local p, o = who[id], out[id]
		point(p, o and o[1] or MobRc.beside(mobs, id))
		local t, run = told[id], o and (o.held or o[2] ~= 0) and mobs[o[1]].run or BLANK
		if t and t.new and CurTime() - t.new > SETTLE then
			t.new = nil
			-- said again, or that it is over if it ended in this very moment. Never an empty book for who has been told something: it reads "he was told nothing",
			-- and then its end is not said and it stays on his screen for good
			if book[id] and book[id] ~= NOTHING then book[id] = AGAIN end
		end
		speak(p, run)
	end
	for id, t in pairs(told) do
		if not IsValid(t.p) then told[id], book[id] = nil, nil
		elseif not who[id] then speak(t.p, BLANK); point(t.p, nil); told[id], book[id] = nil, nil end
	end
end
local broken = {} -- one line for each error
local function safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if ok or broken[err] then return end
	broken[err] = true
	share.L("ERROR commands: %s", tostring(err))
end
hook.Add("Think", "kh2sora_mobrc", function() if share.S and (next(mobs) or next(told)) then safe(choose) end end)

-- at once, before anything else of his new state is set
local function gone(p, stay)
	for _, f in pairs(mobs) do
		for id in pairs(f.hold or {}) do if f.ply[id] == p then safe(free, f, id, stay) end end
	end
end
hook.Add("PlayerDeath", "kh2sora_mobrc", function(p) gone(p) end)
hook.Add("PlayerSilentDeath", "kh2sora_mobrc", function(p) gone(p) end)
hook.Add("PlayerDisconnected", "kh2sora_mobrc", function(p) gone(p) end)
hook.Add("PlayerSpawn", "kh2sora_mobrc", function(p) gone(p, true) end)
