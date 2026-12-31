-- KH2's two short scenes round an Organization boss's battle, server glue (D-BOSS-604; core/bossending.lua has the rules, cl_boss.lua the pictures). sv_boss.lua includes this once.
-- The arrival belongs to the fight: his script waits before its first frame, so all that holds in KH2's start scene (nobody is hurt, nobody is moved) holds here too. Every fighter
-- stands on Sora's mark before him; it ends at its length, or when every human fighter has pressed a button; then the start scene, as ever. Not when the one who calls him has just
-- lost to him in this fight's mode (a retry), and not when a fighter finds no free place for it.
-- It begins when every human fighter's screen has the room, as KH2's begins after its loading (D-BOSS-653; Ending.WAIT at most): until then its start lies ahead and all is black.
-- The farewell comes after KH2's finish scene, whose white hides the change: his body stays for it, who was in the finish scene is on his mark, and each is free as soon as he ends it
-- on his own screen. Over at its length, or with the last who watches. The fight itself was over before: ring and slot are free.
-- Host's switch kh2sora_boss_scenes (1). Both are told as the start scene is (NW2 kh2sora_introt, kh2sora_intro with a kind), the farewell's boss is NW2Entity kh2sora_scene.
--   G.arrive(f, ids, lead, dir) -> bool    at the spawn: this fight begins with it (f.arrive = { s, t0, placed, .. })
--   G.wait(ent, f, now) -> done            its tick; done: all have seen it (or need not): sv_boss.lua goes on with the start scene
--   G.lost(f, why)                         the fight is over: who may skip the next arrival (every boss's fight, also of one without scenes)
--   G.ready(ent, fin)                      under the finish scene's full white: its fighters to their marks. true: there is a farewell
--   G.due(fin) -> bool                     it is still to come
--   G.leave(ent) -> bool                   the finish scene is over: his body stays for the farewell
--   G.on[ent], G.think(ent)                it runs, its tick        G.free(p[, new]) he is out of it (new: a new fight has him)
--   G.over(ent), G.clear(name)             ends one, all (of that boss); the bodies go
-- Net "kh2sora_boss_scene" (client -> server, empty): he has pressed, or cannot see it.
-- Net "kh2sora_boss_there" (client -> server, empty): the room is on his screen.
-- Logs: "BOSS arrive fighters=<n>", "BOSS arrive end why=<time|pressed>", "BOSS arrive none: <why>", "BOSS farewell players=<n>", "BOSS farewell end"
local Actor = include("kh2sora/core/actor.lua")
local STILL = Actor.NOLOCK + Actor.NOAUTO
local ONE = 1 / 60
local TICKS = 240 -- KH2 frames in one tick at most: a server that hung

return function(M, D) -- D = { places, sendPlace, setRec, sendEvents, flushEvents, hpVars, log, tell (f): when the arrival begins, to its fighters }
	local E = M.BossEnding
	local G = { on = setmetatable({}, { __mode = "k" }) }
	local soon = setmetatable({}, { __mode = "k" }) -- entity -> its farewell, before it begins
	local cv = GetConVar("kh2sora_boss_scenes")
	local waits -- the fight whose arrival runs
	local function on() return cv == nil or cv:GetBool() end

	-- his body up to moment now. a = { s, t0, dir, run, send, hist, p = his place, g = the last frame done, slot }
	local function drive(ent, a, now)
		local g = math.floor((now - a.t0) * 60 + 1e-3)
		if g < 0 then return end
		for k = math.max((a.g or -1) + 1, g - TICKS), math.min(g, a.s.len) do
			local t = a.t0 + k * ONE
			D.sendPlace(ent, a.send, a.hist, t, a.p, a.was, a.was == nil)
			a.was = a.p
			if k == a.s.fx[1] then
				local x, _, z = M.Ring.from_gmod(a.ring, a.p[1], a.p[2], a.p[3])
				local c, h = E.cubes(a.s, x, z, a.dir), (a.run.boss.fx0 or M.BossObj.FX0) + 16 * a.handle
				a.cubes = h
				D.sendEvents(ent, a.run, { { "fx_pos", E.FX, c.x, 0, c.z, handle = h }, { "fx_set_scale", h, c.scale, c.scale, c.scale }, { "fx_set_rot", h, 0, c.turn, 0 } }, t)
			end
		end
		a.g = g
		local m = E.him(a.s, math.min(g, a.s.len))
		local seen, hide = E.seen(a.s, g)
		if m.key ~= a.key or hide ~= a.hide then
			a.key, a.hide = m.key, hide
			D.setRec(ent, { slot = m.slot, set = 1, start = a.t0 + m.start * ONE, f0 = m.f0, speed = 1, blend = m.blend, hide = hide })
		end
		if seen ~= a.seen then
			a.seen = seen
			G.show(ent, seen, a.t0 + g * ONE)
		end
	end
	function G.show(ent, seen, t)
		if not ent.SetFade then return end
		ent:SetFadeT(t)
		ent:SetFade(M.BossDraw.fade_code(seen and 1 or 0, 1))
	end
	local function place(f, s) -- { his, Sora's } distance from the ring's middle, as BossGen.START: he stands where the start scene has him
		local at = f.def.start_at
		return { at[1], s.apart - at[1], x = at.x }
	end

	-- ---------------------------------------------------------------- the arrival
	local function none(why) D.log("arrive none: %s", why); return false end
	function G.arrive(f, ids, lead, dir)
		local s = f.def.arrive
		if not (s and f.def.start_at) then return false end
		if not on() then return none("switched off") end
		if IsValid(lead) and lead.kh2sora_lostto == f.name .. "/" .. f.mode then return none("a retry") end
		local placed = D.places(f, ids, lead, place(f, s), dir)
		for _, id in ipairs(ids) do if not placed[id] then return none("no room") end end
		f.arrive = { s = s, t0 = CurTime() + E.WAIT, dir = dir, lead = lead, placed = placed, pressed = {}, there = {}, ring = f.ring, send = f.send, hist = f.hist, handle = 65535 }
		f.introAt, waits = f.arrive.t0, f
		D.log("arrive fighters=%d", #ids)
		return true
	end
	local function cubesOut(ent, a, now) -- the scene is left before its end: they go with it (the farewell's go with his body)
		if not a.cubes then return end
		D.sendEvents(ent, a.run, { { "fx_kill", a.cubes } }, now)
		a.cubes = nil
	end
	local function everybody(f, said) -- the humans still in it have
		for id, p in pairs(f.ply) do
			if IsValid(p) and M.BossFight.is_in(f.run.fight, id) and not p:IsBot() and not said[id] then return false end
		end
		return true
	end
	-- before it begins (D-BOSS-653): he is on his place, not seen -> it begins now
	local function begins(ent, f, a, now)
		if a.begun then return true end
		if not a.seen0 then
			a.seen0, a.seen = true, false
			D.sendPlace(ent, a.send, a.hist, now, a.p, nil, true)
			a.was = a.p
			G.show(ent, false, now)
		end
		if now < a.t0 and not everybody(f, a.there) then return false end
		a.begun = true
		if now < a.t0 then
			a.t0, f.introAt = now, now
			D.tell(f)
		end
		return true
	end
	function G.wait(ent, f, now)
		local a = f.arrive
		if not a.run then
			local at, ang = ent:GetPos(), M.BossRun.gmod_yaw(a.dir)
			a.run, a.p = f.run, { at.x, at.y, at.z, ang }
			if ent.SetBodyBits then ent:SetBodyBits(STILL + Actor.FIXED) end
		end
		if not begins(ent, f, a, now) then return false end
		drive(ent, a, now)
		local all = everybody(f, a.pressed)
		local over = now >= a.t0 + a.s.len * ONE
		if not (all or over) then return false end
		f.arrive, waits, f.frame = nil, nil, a.p
		if not over then cubesOut(ent, a, now) end
		if not a.seen then G.show(ent, true, now) end
		D.log("arrive end why=%s", over and "time" or "pressed")
		return true
	end
	function G.lost(f, why)
		if waits == f then waits = nil end
		if f.arrive and IsValid(f.ent) then cubesOut(f.ent, f.arrive, CurTime()) end
		for _, p in pairs(f.ply) do
			if IsValid(p) then p.kh2sora_lostto = why == "lost" and f.name .. "/" .. f.mode or nil end
		end
	end

	-- ---------------------------------------------------------------- the farewell
	function G.free(p, new)
		for _, l in ipairs({ soon, G.on }) do
			for _, a in pairs(l) do
				if a.players[p] then
					a.players[p] = nil
					if IsValid(p) then
						p:SetNW2Entity("kh2sora_scene", NULL)
						if not new then p:SetNW2Float("kh2sora_introt", 0) end
					end
				end
			end
		end
	end
	function G.ready(ent, fin, inside)
		if fin.farewell ~= nil then return fin.farewell end
		fin.farewell = false
		local f = fin.f
		local s = f.def.leave
		if not (s and f.def.start_at and f.dir and on()) then return false end
		local ids = {}
		for id, p in pairs(f.ply) do if IsValid(p) and p:Alive() and inside(p) then ids[#ids + 1] = id end end
		table.sort(ids)
		if not ids[1] then return false end
		-- D-BOSS-682: KH2 loads the room anew for it: Xigbar's has its plain floor again, whichever shape he was beaten in. Under the full white, and it reaches round all the others
		local was = M.Ring.room(ent)
		if was and (was.shape or 0) ~= 0 then f.room = KH2Sora.RingRoom(f.ring, ent, f.name, 0) or f.room end
		local placed = D.places(f, ids, f.lead, place(f, s), f.dir)
		local t0 = fin.t0 + M.BossFinish.END * ONE
		local x, y = M.Ring.to_gmod(f.ring, M.Ring.turned(f.dir, f.def.start_at.x or 0, 0, f.def.start_at[1]))
		local a = { s = s, t0 = t0, dir = f.dir, run = f.run, ring = f.ring, send = fin.send, hist = fin.hist, handle = 65534, name = f.name, players = {},
			p = { x, y, f.ring.z, M.BossRun.gmod_yaw(f.dir) }, g = 0 } -- (0: that frame was the finish scene's last)
		for _, id in ipairs(ids) do
			local p, at = f.ply[id], placed[id]
			if at then
				a.players[p] = id
				p:SetNW2Entity("kh2sora_scene", ent)
				p:SetNW2String("kh2sora_intro", M.BossIntro.text(t0, s.len * ONE, at, at[4], E.LEAVE))
				p:SetNW2Float("kh2sora_introt", t0)
				p:SetNW2Float("kh2sora_camreset", t0)
			end
		end
		if next(a.players) == nil then return false end
		soon[ent], fin.farewell = a, true
		return true
	end
	function G.leave(ent)
		local a = soon[ent]
		soon[ent] = nil
		if not a or next(a.players) == nil then return false end
		G.on[ent] = a
		if ent.SetBodyBits then ent:SetBodyBits(STILL + Actor.NOBODY) end
		local n = 0
		for _ in pairs(a.players) do n = n + 1 end
		D.log("farewell players=%d", n)
		G.think(ent)
		return true
	end
	function G.over(ent)
		local a = G.on[ent] or soon[ent]
		if not a then return end
		for p in pairs(a.players) do G.free(p) end
		G.on[ent], soon[ent] = nil, nil
	end
	function G.think(ent)
		local a, now = G.on[ent], CurTime()
		for p in pairs(a.players) do
			if not (IsValid(p) and p:Alive() and KH2Sora.IsSora(p)) then G.free(p) end
		end
		if now >= a.t0 + a.s.len * ONE or next(a.players) == nil then
			G.over(ent)
			ent:Remove()
			D.log("farewell end")
			return
		end
		drive(ent, a, now)
		ent:SetPos(Vector(a.p[1], a.p[2], a.p[3]))
		ent:SetAngles(Angle(0, a.p[4], 0))
		D.flushEvents(ent)
	end
	function G.clear(name)
		for e, a in pairs(G.on) do
			if not name or a.name == name then
				G.over(e)
				if IsValid(e) then e:Remove() end
			end
		end
	end
	function G.due(fin) return fin.farewell ~= false and fin.f.def.leave ~= nil and on() end

	util.AddNetworkString("kh2sora_boss_there")
	net.Receive("kh2sora_boss_there", function(_, p)
		local f = waits
		if IsValid(p) and f and f.arrive and f.ply[p:UserID()] == p then f.arrive.there[p:UserID()] = true end
	end)
	util.AddNetworkString("kh2sora_boss_scene")
	net.Receive("kh2sora_boss_scene", function(_, p)
		if not IsValid(p) then return end
		local f, id = waits, p:UserID()
		if f and f.arrive and f.ply[id] == p then f.arrive.pressed[id] = true return end
		for _, a in pairs(G.on) do if a.players[p] then return G.free(p) end end
		for _, a in pairs(soon) do if a.players[p] then return G.free(p) end end
	end)
	for _, ev in ipairs({ "PlayerDeath", "PlayerSilentDeath", "PlayerSpawn", "PlayerDisconnected" }) do
		hook.Add(ev, "kh2sora_boss_scene", function(p) G.free(p) end)
	end
	return G
end
