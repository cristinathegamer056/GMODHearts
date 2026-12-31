-- The other bodies of a boss's fight, server glue (four members plan, lane W; core/bosskin.lua does the work): Larxene's twins, Saix's claymore. sv_boss.lua includes this once, for the
-- first boss with def.kin. Each body has an entity of its own, class kh2sora_boss like the first: NetworkVar BodyNo 0 = the one who leads, "the boss" for bar, room and song; the others
-- count from 1. f itself keeps what is of the leading body's entity (OF_BODY); a body that does not lead has the same fields in its own record b. So sv_boss.lua's functions take either.
--   start(f)                the first body's record; f.kin
--   frame(f, evs, t[, slow]) -> evs of all bodies { { h, evs }, .. }     after BossRun.frame: who leads, new bodies, who left, the others' places and events. t = that frame's server time
--   sync(f)                 who leads now (a last blow makes the struck one lead at once)
--   tick(f)                 once a tick: what the engine needs of the others; who has left goes
--   body(f, ent) -> b, V    a body that is there (its script has begun, it has not left) | nil       each(f, fn(b, V))   all of those but the one who leads
--   ent(f, h) -> its entity | nil: gone      name(f, h) -> the name its motions, model and gen table have
--   over(f, t, seen) -> evs   the fight is over: nobody of them stays but the one who leads. t = the server time they vanish at; seen = they fade out then (he is beaten), else they are gone at once
--   gone(ent) -> true       an entity whose body has left: its Think; it is removed after LINGER, when what it had started is over (core/bosskin.lua ghosts)
-- Log: "BOSS body <n> <name> h=<handle> ent=<index>" (made), "BOSS body <n> leads", "BOSS body <n> gone"
local Actor = include("kh2sora/core/actor.lua")
local LINGER = 2 -- s (ours): its last effects and sounds play out on the clients, who draw a little behind
local OF_BODY = { "send", "hist", "balls", "frame", "drawrec", "drawnew", "body", "bits", "pose3", "fromPos", "fromYaw", "cries", "s0", "s1" }
local AWAY = Actor.NOLOCK + Actor.NOAUTO + Actor.NOBODY

return function(M, D) -- D = { sendFade, setRec, sendEvents, flushEvents, bodyFrame, bodyTick, slowFrame, hpVars, placeOf, log }
	local G = {}
	local going = setmetatable({}, { __mode = "k" }) -- entity -> CurTime() when it goes

	function G.start(f)
		local K = f.run.kin
		local b = { n = 0, h = K.lead.h, V = K.lead, ent = f.ent, shown = true }
		f.kin = { K = K, n = 0, by = { [b.h] = b }, ents = { [f.ent] = b }, lead = b }
		f.run.ent_of = function(h) return G.ent(f, h) end -- (sv_boss.lua queueFx)
	end

	function G.ent(f, h)
		local b = f.kin.by[h]
		return b and IsValid(b.ent) and b.ent or nil
	end
	function G.name(f, h)
		local b = f.kin.by[h]
		return b and b.V.name_of or f.name
	end
	local function there(b) return b.shown and not b.left and not b.V.boss.left and IsValid(b.ent) end
	function G.body(f, ent)
		local b = f.kin.ents[ent]
		if b and there(b) then return b == f.kin.lead and f or b, b.V end
	end
	function G.each(f, fn)
		for _, V in ipairs(f.kin.K.bodies) do
			local b = f.kin.by[V.h]
			if b and b ~= f.kin.lead and there(b) then fn(b, V) end
		end
	end

	local function make(f, V)
		local kin, row = f.kin, f.kin.K.rows[V.id_of] or {}
		kin.n = kin.n + 1
		local b = { n = kin.n, h = V.h, V = V, send = M.BossClock.sender(), hist = M.BossClock.history(), balls = M.BossBody.new(row.motions and row.hurt or not row.motions and f.def.hurt or nil),
			always = row.bits or 0, -- (row.bits: core/actor.lua's bits that this kind always has)
			nohit = row.sheet == "own" and row.motions ~= nil and row.hurt ~= nil and row.hurt[1] == nil or nil } -- KH2's object has no ball to be hit on: no attack finds it (DATA B_EX220_LV99.mdlx: no row of type 2)
		kin.by[b.h] = b
		local ent = ents.Create("kh2sora_boss")
		if not IsValid(ent) then D.log("ERROR body %d: no entity", b.n); return b end
		b.ent, kin.ents[ent] = ent, b
		ent.kh2sora_setup = true
		local name, p = V.name_of or f.name, D.placeOf(f.ring, V.boss)
		ent:SetBossName(name); ent:SetBodyNo(b.n)
		ent:SetPos(Vector(p[1], p[2], p[3])); ent:SetAngles(Angle(0, p[4], 0))
		M.Ring.put(ent, f.ring)
		if IsValid(f.ent) then ent:SetRingYaw(f.ent:GetRingYaw()); ent:SetRingEdge(f.ent:GetRingEdge() or "") end
		ent:SetFadeT(CurTime()); ent:SetFade(M.BossDraw.fade_code(0, 0)) -- not seen before its script's first frame has placed it
		ent:SetBodyBits(AWAY)
		ent:SetModel(row.motions and "models/kh2sora/boss/" .. name .. ".mdl" or f.def.model)
		ent:Spawn()
		ent:SetNotSolid(true)
		ent.kh2sora_boss = true
		D.log("body %d %s h=%d ent=%d", b.n, name, b.h, ent:EntIndex())
		return b
	end
	local function show(b, t)
		b.shown = true
		if not IsValid(b.ent) then return end
		if not b.nohit then b.ent:SetNotSolid(false) end
		if not b.V.boss.faded then b.ent:SetFadeT(t); b.ent:SetFade(M.BossDraw.fade_code(1, 0)) end -- (else its script's own fade: sendFade)
	end
	local function hide(b, t)
		b.left = true
		if not IsValid(b.ent) then return end
		D.sendFade(b.ent, b.V.boss, t) -- (core/bosskin.lua leave has faded it out, at once)
		b.ent.kh2sora_done = true
		b.ent:SetNotSolid(true); b.ent:SetBodyBits(AWAY)
		D.log("body %d gone", b.n)
	end

	function G.sync(f)
		local kin = f.kin
		local a, b = kin.lead, kin.by[kin.K.lead.h]
		if a == b or not b then return false end
		for _, k in ipairs(OF_BODY) do a[k], f[k], b[k] = f[k], b[k], nil end
		kin.lead, f.ent, f.probe = b, b.ent, nil
		if IsValid(a.ent) then a.ent:SetBodyNo(math.max(a.n, 1)) end
		if IsValid(b.ent) then b.ent:SetBodyNo(0) end
		if a.n == 0 then a.n, b.n = math.max(b.n, 1), 0 end
		for id, p in pairs(f.ply) do
			if IsValid(p) and M.BossFight.is_in(f.run.fight, id) then p:SetNW2Entity("kh2sora_boss", IsValid(b.ent) and b.ent or NULL)
			elseif IsValid(p) and IsValid(b.ent) and KH2Sora.BossFallen and KH2Sora.BossFallen(p) then p:SetNW2Entity("kh2sora_fallen", b.ent) end -- (he looks on)
		end
		D.hpVars(f)
		D.log("body h=%d leads", b.h)
		return true
	end

	-- the events of all but the one who leads, each on its entity
	local function events(f, t, out)
		for _, e in ipairs(M.BossKin.take(f.kin.K)) do
			local b = f.kin.by[e.h]
			if b and IsValid(b.ent) then D.sendEvents(b.ent, e.V, e.evs, t, e.V.boss.fx0, e.V.boss) end
			out[#out + 1] = { h = e.h, evs = e.evs }
		end
		return out
	end

	function G.frame(f, evs, t, slow)
		local kin = f.kin
		G.sync(f)
		for _, V in ipairs(kin.K.bodies) do
			local b = kin.by[V.h] or make(f, V)
			if V.begun and not b.shown then show(b, t) end
			if b ~= kin.lead and b.shown then (slow and D.slowFrame or D.bodyFrame)(f, b, V, t, slow) end
		end
		local out = events(f, t, { { h = kin.lead.h, evs = evs or {} } })
		for _, b in pairs(kin.by) do if b.V.boss.left and not b.left then hide(b, t) end end
		return out
	end

	local function remove(kin, b)
		kin.by[b.h] = nil
		if not b.ent then return end
		kin.ents[b.ent] = nil
		if IsValid(b.ent) then going[b.ent] = CurTime() + LINGER end
	end
	function G.tick(f)
		local kin = f.kin
		local still = {}
		for _, V in ipairs(kin.K.ghosts) do still[V.h] = true end
		for _, b in pairs(kin.by) do
			if b ~= kin.lead and IsValid(b.ent) then
				if there(b) then D.bodyTick(f, b, b.V) end
				D.flushEvents(b.ent)
			end
		end
		local out = {}
		for h, b in pairs(kin.by) do if b.left and b ~= kin.lead and not still[h] then out[#out + 1] = b end end
		for _, b in ipairs(out) do remove(kin, b) end
	end

	function G.gone(ent)
		local at = going[ent]
		if not at then return false end
		if CurTime() >= at then going[ent] = nil; ent:Remove() end
		return true
	end

	function G.over(f, t, seen)
		local kin = f.kin
		local out = seen and events(f, t, {}) or {}
		local l = {}
		for _, b in pairs(kin.by) do if b ~= kin.lead then l[#l + 1] = b end end
		for _, b in ipairs(l) do
			local e = b.ent
			if seen and IsValid(e) then
				if not b.left then
					if not b.V.boss.left then M.BossObj.fade(b.V.boss, 0, 0) end
					hide(b, t)
				end
				D.flushEvents(e)
				remove(kin, b)
			elseif IsValid(e) then
				e.kh2sora_done = true
				e:Remove()
			end
		end
		if not seen then f.kin.by, f.kin.ents = { [kin.lead.h] = kin.lead }, {} end
		return out
	end
	return G
end
