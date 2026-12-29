-- Calling a Heartless or a Nobody and sending them away: the menu's commands (plan 2026-12-26 heartless-nobodies, T7; words and rules: core/mobpage.lua). Loaded after sv_mob.lua.
--   kh2sora_enemy <kind> [n]   n of them (1), one a tick, around where he looks and undone together (decided, 2026-12-28); each is one of them where the player looks, its face to him. Who may: KH2Sora.MobMay. A wall or a ceiling: the floor in front of it. A refusal is a sentence
--       to him (KH2Sora.Say), the same one at most once a second. GMod's undo and its clean-up ("sents") know it; the remover needs nothing (sv_mob.lua hears it)
--   kh2sora_enemy_clear        the host, an admin and the console: all of them, Twilight Town's too; anybody else: those he called. They fade
--   kh2sora_set_enemy_level | _difficulty | _limit | _admins <number>     the host's settings, as sh_player_class.lua's setInt: host / admin, remembered (KH2Sora.HostKeep);
--       the limits are core/hostset.lua SETTINGS', and what is outside is refused
-- The feature on, but none of them in this server's build: one line in the log, once a map
if not SERVER then return end
KH2Sora = KH2Sora or {}

local Units = include("kh2sora/core/units.lua")
local MobPage, MobRows, HostSet = include("kh2sora/core/mobpage.lua"), include("kh2sora/core/mobrows.lua"), include("kh2sora/core/hostset.lua")

local function admin(ply) return not IsValid(ply) or ply:IsAdmin() or ply:IsListenServerHost() or game.SinglePlayer() end
local weak = { __mode = "k" }
local asked, told = setmetatable({}, weak), setmetatable({}, weak)
local function refuse(ply, why, e)
	local line, now, t = MobPage.line(why, e), CurTime(), told[ply]
	if t and t[1] == line and now >= t[2] and now - t[2] < 1 then return end
	told[ply] = { line, now }
	KH2Sora.Say(ply, line, "enemy", 3) -- (the menu stays open: at once all the same, and the newest alone)
end

local DROP = 4096 -- u: how far down from a wall or a ceiling a floor is looked for (ours)
-- a player, an NPC or a thing there: no room (KH2Sora.MobSpawn asks the map alone). Another enemy is none: they push each other apart
local function free(at)
	local box = Vector(MobPage.HALF, MobPage.HALF, 0)
	local over = at + Vector(0, 0, 2)
	return not util.TraceHull({ start = over, endpos = over, mins = box * -1, maxs = box + Vector(0, 0, 72), mask = MASK_SOLID, filter = function(e) return not e.kh2sora_mob end }).StartSolid
end
-- the place he means -> Vector | nil, why
local function place(ply)
	local tr = ply:GetEyeTrace()
	if not tr.Hit or tr.HitSky then return nil, "sky" end
	local at, n = tr.HitPos, tr.HitNormal
	if not MobPage.stands(n.z) then
		local from = at + n * (MobPage.HALF * 1.5) -- (its box turned by 45 degrees is out of the wall too)
		local down = KH2Sora.MapLine({ start = from, endpos = from - Vector(0, 0, DROP) }, ply)
		if not down.Hit or down.StartSolid or down.HitSky or not MobPage.stands(down.HitNormal.z) then return nil, "place" end
		at, n = down.HitPos, down.HitNormal
	end
	at = at + Vector(0, 0, MobPage.lift(n.x, n.y, n.z))
	if not free(at) then return nil, "place" end
	return at
end
local STEP = 40 -- u: a seat in the ring may be so much higher than the middle, and lower by that or by its distance (ours: a slope, not a roof's edge)
local function seat(ply, mid, dx, dy)
	local from = mid + Vector(0, 0, STEP)
	local to = from + Vector(dx, dy, 0)
	local way = KH2Sora.MapLine({ start = from, endpos = to }, ply)
	if way.Hit or way.StartSolid then return nil end
	local down = KH2Sora.MapLine({ start = to, endpos = to - Vector(0, 0, STEP + math.max(STEP, math.sqrt(dx * dx + dy * dy))) }, ply)
	if not down.Hit or down.StartSolid or down.HitSky or not MobPage.stands(down.HitNormal.z) then return nil end
	local n = down.HitNormal
	local at = down.HitPos + Vector(0, 0, MobPage.lift(n.x, n.y, n.z))
	return free(at) and at or nil
end

local function try(...) -- (another addon's error in GMod's lists is not ours)
	local ok, err = pcall(...)
	if not ok then KH2Sora.Log("MOB ERROR undo: %s", tostring(err)) end
end
local function remember(ply, ents, label)
	if undo then
		try(function()
			undo.Create(label)
			for _, e in ipairs(ents) do undo.AddEntity(e) end
			undo.SetPlayer(ply)
			undo.SetCustomUndoText("Undone " .. label)
			undo.Finish()
		end)
	end
	if cleanup then for _, e in ipairs(ents) do try(cleanup.Add, ply, "sents", e) end end
end

local function face(ply, name, at)
	local me = ply:GetPos()
	return KH2Sora.MobSpawn(name, at, math.deg(math.atan2(me.y - at.y, me.x - at.x)), ply)
end
local function full(ply, why)
	local n, cvLimit = 0, GetConVar("kh2sora_enemy_limit")
	for _ in pairs(KH2Sora.Mobs()) do n = n + 1 end
	refuse(ply, why, { limit = cvLimit and cvLimit:GetInt(), n = n })
end

-- the rest of a call for several: one a tick for each player, so that sixty at once are no hitch
local rest = setmetatable({}, weak) -- player -> { { name, label, mid, seats, i = the last seat tried, left, ents } .. }
local function finish(ply, job)
	local there = {}
	for _, e in ipairs(job.ents) do if IsValid(e) then there[#there + 1] = e end end
	if #there > 0 then remember(ply, there, #there > 1 and #there .. " x " .. job.label or job.label) end
end
local function stop(ply)
	local jobs = rest[ply]
	rest[ply] = nil
	if IsValid(ply) then for _, job in ipairs(jobs or {}) do finish(ply, job) end end
end
local function more(ply, jobs)
	local job, cvOn = jobs[1], GetConVar("kh2sora_feature_enemies")
	if not IsValid(ply) or not ply:Alive() or not (cvOn and cvOn:GetBool()) or not KH2Sora.MobMay(ply) then return stop(ply) end
	local ent, why
	while not ent and why ~= "full" and job.i < #job.seats do
		job.i = job.i + 1
		local at = seat(ply, job.mid, job.seats[job.i][1], job.seats[job.i][2])
		if at then ent, why = face(ply, job.name, at) end
		if not ent and why ~= "full" and job.i % 8 == 0 then return end -- (a narrow place: on with it in the next tick)
	end
	if not ent and why ~= "full" then ent, why = face(ply, job.name, job.mid) end -- no seat is left: in the middle, they push each other apart
	if ent then
		job.ents[#job.ents + 1], job.left = ent, job.left - 1
		if job.left > 0 then return end
	elseif why == "full" then
		stop(ply)
		return full(ply, why)
	end
	table.remove(jobs, 1)
	if #jobs == 0 then rest[ply] = nil end
	finish(ply, job)
end
hook.Add("Tick", "kh2sora_mobcall", function()
	if next(rest) == nil then return end
	local now = {}
	for ply, jobs in pairs(rest) do now[ply] = jobs end
	for ply, jobs in pairs(now) do more(ply, jobs) end
end)

concommand.Add("kh2sora_enemy", function(ply, _, args)
	if not IsValid(ply) then return KH2Sora.Log("MOB ERROR kh2sora_enemy: only for a player in the game, it comes where he looks") end
	if not MobPage.ask(asked, ply, CurTime()) then return end
	local cvOn, name = GetConVar("kh2sora_feature_enemies"), string.lower(args[1] or "")
	if not (cvOn and cvOn:GetBool()) then return refuse(ply, "off") end
	if not KH2Sora.MobMay(ply) then return refuse(ply, "admins") end
	if not ply:Alive() then return refuse(ply, "down") end
	local row = MobRows.ROWS[name]
	if not row or not KH2Sora.BossShare.has(name) then return refuse(ply, "nobuild") end
	local at, why = place(ply)
	if not at then return refuse(ply, why) end
	local ent
	ent, why = face(ply, name, at)
	if not ent then return full(ply, why) end
	local n = MobPage.many(args[2])
	if n == 1 then return remember(ply, { ent }, row.label) end
	rest[ply] = rest[ply] or {}
	table.insert(rest[ply], { name = name, label = row.label, mid = at, seats = MobPage.seats(Units.khcm_to_u(row.r or 40)), i = 1, left = n - 1, ents = { ent } })
end, nil, "Call Heartless or Nobodies where you are looking: kh2sora_enemy <kind> [how many]")

concommand.Add("kh2sora_enemy_clear", function(ply)
	if IsValid(ply) and not MobPage.ask(asked, ply, CurTime()) then return end
	local all = admin(ply)
	for p in pairs(rest) do if all or p == ply then rest[p] = nil end end -- those still to come too
	for ent in pairs(KH2Sora.Mobs(true)) do -- (a dead one too that still holds a player in the air: he is let go)
		local f = KH2Sora.MobFight(ent)
		if f and (all or f.owner == ply) then KH2Sora.MobRemove(ent, (f.wake or f.ghost) and "now" or "leave") end -- (one that is not there yet, or that nobody sees any more, has nothing to fade)
	end
end, nil, "Send the Heartless and Nobodies away: the host and admins all, others those they called")

for _, what in ipairs({ "enemy_level", "enemy_difficulty", "enemy_limit", "enemy_admins" }) do
	local cmd, cvar = "kh2sora_set_" .. what, "kh2sora_" .. what
	local r = HostSet.setting(cvar)
	concommand.Add(cmd, function(ply, _, args)
		local v = HostSet.value(cvar, args[1])
		if not v then return KH2Sora.AskLog(ply, "ERROR usage: %s %d..%d", cmd, r.lo, r.hi) end
		if not KH2Sora.HostOrAdmin(ply, what) then return end
		RunConsoleCommand(cvar, v)
		KH2Sora.HostKeep(ply, cvar, v)
		KH2Sora.Log("%s set %s", what, v)
	end, nil, ("Host / admin: set %s %d..%d"):format(cvar, r.lo, r.hi))
end

local said = false
local function look(on)
	if said or not on then return end
	for _, name in ipairs(MobRows.LIST) do if KH2Sora.BossShare.has(name) then return end end
	said = true
	KH2Sora.Log("MOB none of the Heartless and Nobodies is in this server's build: the menus do not show them. Run Setup again")
end
cvars.AddChangeCallback("kh2sora_feature_enemies", function(_, _, new) look(tonumber(new) == 1) end, "kh2sora_mobcall")
do
	local cv = GetConVar("kh2sora_feature_enemies")
	look(cv ~= nil and cv:GetBool())
end
