-- Sephiroth's Shadow Flare orbs as entities, server glue (core/bossorb.lua has their rules, entities/kh2sora_bossorb.lua is one). sv_boss.lua includes this once and hands over its parts;
-- returns { frame, tick, gone, add }.
--   frame(f, t)     one KH2 frame at server time t: where they are, kept for BossOrbSeen
--   tick(f)         once a tick: an entity for each one that can be hit, none for the others
--   gone(f)         the fight is over: all go
--   add(f, list)    the entities of the fight's orbs on top of a list a sweep has found
--   KH2Sora.BossOrbHit(ply, ent) -> bool                     an attack of his met that orb: it flies away from him. false: hit already, or not his fight's
--   KH2Sora.BossOrbSeen(ply, ent, tick) -> Vector | nil      from its place now to where he saw it when he sent a command of that tick: as KH2Sora.BossSeen, by the same limits
--       (D.seenAt: his ping and a little, never over sv_maxunlag). A hit is still only for one that is in the air on the server
return function(M, D) -- D = { seenAt, fight = function() return the fight | nil end, log, debug }
	local G = {}
	local MADE_MAX = 2 -- an orb's entity that something else removed (a cleanup of the map) is made anew once; then that has its way, and the orb flies on without a body
	local KEEP = 64 -- KH2 frames of places (about a second: more than any line may ask for)

	function G.frame(f, t)
		if f.run.orbs.n == 0 then return end
		f.orbs = f.orbs or {}
		for _, o in ipairs(M.BossOrb.list(f.run.orbs)) do
			local e = f.orbs[o.h]
			if not e then e = { n = 0, t = {}, at = {} }; f.orbs[o.h] = e end
			e.n = e.n + 1
			local i = e.n % KEEP
			e.t[i], e.at[i] = t, Vector(M.Ring.to_gmod(f.ring, o.x, o.y, o.z))
			e.pos = e.at[i]
		end
	end

	local function drop(f, h)
		local e = f.orbs[h]
		f.orbs[h] = nil
		if e and IsValid(e.ent) then e.ent:Remove() end
	end

	function G.tick(f)
		if not f.orbs then return end
		local live = {}
		for _, o in ipairs(M.BossOrb.list(f.run.orbs)) do live[o.h] = true end
		for h, e in pairs(f.orbs) do
			if not live[h] then drop(f, h)
			else
				if not IsValid(e.ent) and (e.made or 0) < MADE_MAX then
					e.made = (e.made or 0) + 1
					local ent = ents.Create("kh2sora_bossorb")
					if IsValid(ent) then
						ent.kh2sora_setup, ent.kh2sora_h = true, h
						ent:SetPos(e.pos)
						ent:Spawn()
						ent:SetBoss(f.ent)
						e.ent, e.fx = ent, nil
					end
				end
				if IsValid(e.ent) then
					e.ent:SetPos(e.pos)
					local fx = M.BossOrb.light(f.run.orbs, h, f.run.vm)
					fx = fx ~= 0 and (fx - M.BossObj.FX0) / 16 % 65536 or 0 -- (as the clients count his effects: core/bossfxnet.lua)
					if fx ~= e.fx then e.fx = fx; e.ent:SetFx(fx) end
				end
			end
		end
	end

	function G.gone(f) for h in pairs(f.orbs or {}) do drop(f, h) end end

	function G.add(f, list)
		if not (f.orbs and next(f.orbs)) then return end
		local has = {}
		for _, e in ipairs(list) do has[e] = true end
		for _, e in pairs(f.orbs) do if IsValid(e.ent) and not has[e.ent] then list[#list + 1] = e.ent end end
	end

	local function mine(ply, ent)
		local f = D.fight()
		local h = ent.kh2sora_h
		local e = f and f.run and f.orbs and h and f.orbs[h]
		if not (e and e.ent == ent and IsValid(ply) and f.ply[ply:UserID()] == ply and M.BossFight.is_in(f.run.fight, ply:UserID())) then return nil end
		return f, e, h
	end
	function KH2Sora.BossOrbHit(ply, ent)
		local f, _, h = mine(ply, ent)
		if not f or not M.BossOrb.hit(f.run.orbs, h, ply:UserID()) then return false end
		ent.kh2sora_gone = true -- (it is removed at the end of the tick)
		if D.debug() then D.log("orb hit by=%d", ply:UserID()) end
		return true
	end
	function KH2Sora.BossOrbSeen(ply, ent, tick)
		local f, e = mine(ply, ent)
		local t = f and D.seenAt(ply, tick)
		if not t then return nil end
		local old = math.max(1, e.n - KEEP + 1)
		for i = e.n, old, -1 do
			local a = i % KEEP
			if e.t[a] <= t or i == old then
				local b = (i + 1) % KEEP
				local p = e.at[a]
				if i < e.n and e.t[a] <= t then p = p + (e.at[b] - p) * math.min(1, (t - e.t[a]) / math.max(1e-6, e.t[b] - e.t[a])) end
				return p - ent:GetPos()
			end
		end
	end
	return G
end
