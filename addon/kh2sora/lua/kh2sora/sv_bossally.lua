-- A boss's weapons that fight for the player who won his reaction command, server glue (D-BOSS-55; core/bossally.lua does the work). sv_boss.lua
-- includes this once and hands over its parts; returns { motion, make, frame, tick, owner, scene, gone }.
--   motion(p) -> KH2 motion number, frame, loops   what a fighter does now, for the script that lets the blades answer it
--   make(f)            their entities, with the boss's (hidden: every client can load what it needs before The End)
--   frame(f, t, balls) one KH2 frame at server time t: places, motion, effects; -> their hits on him { { id, row, sub, ball, at } } (at: GMod)
--   tick(f)            once a tick: what the engine needs
--   owner(f) -> player | nil   whom they fight for now
--   scene(f, g, t, B) -> true   GFR g (server time t) of the end scene of the beaten boss (B = core/bossfinish.lua): they hang where they are, or stay
--       with their player, their motion on the scene's time. No script of theirs runs any more (ours: KH2 not seen, no recording has them there)
--   gone(f)            they go
-- Log: "BOSS ally on for <id>" / "ally off" (core), debug: "BOSS ally hit by=<id> row=<n> <hand>"
return function(M, D) -- D = { sendPlace, setRec, queueFx, flushFx }
	local G = {}

	function G.motion(p)
		if not (IsValid(p) and KH2Sora.Anim and KH2Sora.IsSora(p)) then return 0, 0, true end
		local a = KH2Sora.Anim(p)
		if not (a and a.seq) then return 0, 0, true end
		return M.BossAlly.motion(a.seq, a.frame)
	end

	function G.make(f)
		local A = f.run and f.run.ally
		if not A then return end
		f.ally = {}
		for hand, e in pairs(A.hands) do
			local ent = ents.Create("kh2sora_bossally")
			if IsValid(ent) then
				local name = f.name .. "_" .. hand
				ent.kh2sora_setup = true
				ent:SetBossName(name)
				ent:SetMHide(1)
				ent:SetPos(f.ent:GetPos())
				M.Ring.put(ent, f.ring)
				ent:SetModel("models/kh2sora/boss/" .. name .. ".mdl")
				ent:Spawn()
				f.ally[hand] = { ent = ent, e = e, send = M.BossClock.sender(), hist = M.BossClock.history() }
			end
		end
	end

	-- where it is: with its player (each client puts it where it draws him) or a place of its own; how it is turned: GMod angles of the object's axes
	local function place(f, o, who)
		local X, Y, Z = M.BossObj.rot_rows(o) -- his left, down, his back; boss space x, y, z = GMod -y, -z, x
		local fx, fy, fz = -Z[3], Z[1], Z[2]
		local yaw, pitch = math.deg(math.atan2(fy, fx)), math.deg(math.atan2(-fz, math.sqrt(fx * fx + fy * fy)))
		if fx * fx + fy * fy < 1e-9 then yaw = math.deg(math.atan2(X[3], X[1])) end
		local px, py, pz
		if who then px, py, pz = M.BossFight.where(f.run.fight, who) end
		if px and (px - o.pos.x) ^ 2 + (py - o.pos.y) ^ 2 + (pz - o.pos.z) ^ 2 < 1 then return { 0, 0, 0, yaw, pitch, true } end
		local x, y, z = M.Ring.to_gmod(f.ring, o.pos.x, o.pos.y, o.pos.z)
		return { x, y, z, yaw, pitch, false }
	end

	function G.frame(f, t, balls)
		local run, out = f.run, {}
		local A = run and run.ally
		if not (A and f.ally) then return out end
		for _, a in pairs(f.ally) do
			local o = a.e.o
			if IsValid(a.ent) then
				if not o.hidden then
					local p = place(f, o, A.owner)
					D.sendPlace(a.ent, a.send, a.hist, t, p, a.shown and a.was or nil, not a.shown or a.was[6] ~= p[6])
					a.was = p
				end
				a.shown = not o.hidden
				local rec = M.BossDraw.anchor(o.def, a.rec, M.BossDraw.now(o), t)
				if rec then a.rec, a.new = rec, true end
				D.queueFx(a.ent, run, M.BossObj.drain(o), t, o.fx0, o)
			else M.BossObj.drain(o) end
		end
		if not M.BossRun.ally_swings(run) or not balls then return out end
		for _, h in ipairs(M.BossRun.ally_hits(run, balls)) do
			h.at = Vector(M.Ring.to_gmod(f.ring, h.pos[1], h.pos[2], h.pos[3]))
			out[#out + 1] = h
		end
		return out
	end

	-- what a hit of theirs shows: the first element of the blade's own file for the row's EffectOnHit (EXE; each client finds it)
	function G.show(f, h, row, p)
		local a = f.ally and f.ally[h.hand or ""]
		if not (a and IsValid(a.ent)) or (row.effect or 0) < 1 then return end
		local o, q = f.ent:GetPos(), p:GetPos()
		local yaw = math.deg(math.atan2(o.y - q.y, o.x - q.x))
		D.queueFx(a.ent, f.run, { { "hit", row.effect, f.run.boss.handle, h.at.x - o.x, h.at.y - o.y, h.at.z - o.z, yaw, false } }, f.stamp or CurTime())
	end

	function G.tick(f)
		for _, a in pairs(f.ally or {}) do
			if IsValid(a.ent) then
				if a.new then a.new = false; D.setRec(a.ent, a.rec) end
				local p = Player(f.run.ally.owner or -1)
				if a.of ~= p then a.of = p; a.ent:SetAllyOf(IsValid(p) and p or NULL) end
				if a.was and a.shown then
					local at = a.was[6] and IsValid(p) and p:GetPos() or not a.was[6] and Vector(a.was[1], a.was[2], a.was[3])
					if at then a.ent:SetPos(at) end
				end
				D.flushFx(a.ent)
			end
		end
	end

	function G.owner(f)
		local A = f.run and f.run.ally
		local p = A and A.was and A.owner and Player(A.owner) or nil
		return IsValid(p) and p or nil
	end

	function G.scene(f, g, t, B)
		for _, a in pairs(f.ally) do
			local o = a.e.o
			if IsValid(a.ent) then
				local k = g > 0 and B.scale(g - 1) or 0
				if k > 0 and not o.hidden then M.BossObj.begin(o, k, f.run.world) end
				D.queueFx(a.ent, f.run, M.BossObj.drain(o), t, o.fx0, o)
				local st = M.BossDraw.now(o)
				if st then st.speed = st.speed * B.scale(g) end
				local rec = M.BossDraw.anchor(o.def, a.rec, st, t)
				if rec then a.rec, a.new = rec, true end
				if g == 0 then a.ent:SetFinish(t) end -- its effects too (cl_bossfx.lua)
			end
		end
		G.tick(f)
		return true
	end

	function G.gone(f)
		for _, a in pairs(f.ally or {}) do
			if IsValid(a.ent) then pcall(D.flushFx, a.ent); a.ent:Remove() end
		end
		f.ally = nil
	end
	return G
end
