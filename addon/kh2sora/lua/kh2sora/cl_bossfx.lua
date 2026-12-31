-- A boss's effects on every client (plan 5 Task 5, D-BOSS-28): the server's effect records (net "kh2sora_boss_fx",
-- core/bossfxnet.lua; entities/kh2sora_boss.lua hands them to KH2Sora.BossFxEvents) drawn from this PC's own build.
-- Off (nothing kept, drawn or logged) with kh2sora_feature_bosses 0 or kh2sora_feature_fx 0.
--   Data: gen/boss_<name>.lua fx.el (each element's bone, flags, lengths; KH2Sora.BossFxTable) and gen/fxdrive.lua
--     boss.<name> = { pack, el = { [id] = name }, tail = { [id] = "<name>~<at>" } } + the pack itself
--     (data_static/kh2sora/fx/<pack>.dat, core/fxpack.lua).
--   When: core/bossfxplay.lua (pure: queue, handles, lengths, places). A record waits for the drawn time cl_boss.lua poses him
--     at (KH2Sora.BossDrawnTime), so an effect starts on its pose. The Think takes the records, drawn or not: a boss out
--     of sight leaves no pile, and what ended meanwhile is not shown when he comes back.
--   Where: KH2's bone word: b%03d = his body's bone, else the second part's (KH2Sora.BossBone); 0x4000 = his drawn place and
--     facing (KH2Sora.BossPlace); an unbound one = a point of boss space, whose origin is the ring's centre:
--     NetworkVars of his entity (core/ring.lua Ring.of). Without them those are not drawn and one line says so.
--     bind_other: on that entity: its bone, its place and facing (0x4000) or its middle, as long as this client sees
--     that entity, whether it sees him or not.
--     One tied at its start only, first drawn after a long frame: where he was at its start (Play.stood, a warp or snap between).
--   On the Sora he holds (plan 5 Task 6, D-BOSS-21): a player with NW2Int "kh2sora_cap" > 0 and a valid NW2Entity
--     "kh2sora_boss" plays that boss's capture motion (sv_boss.lua holdSend); the elements its frame triggers 1 name (DATA his
--     mset 252..256; gen/fxdrive.lua boss.<name>.cap = { [slot] = { { frame, id }, .. } }) start on that player, from the boss's own
--     table and pack (which effect file KH2 takes for a captured object is GUESS: his, as the ids and bones 44 / 67 fit). No net
--     message: each client reads them off the motion it draws, on that motion's clock (KH2Sora.BossHold, BossCmd.hold_frame:
--     the boss's drawn time, as all of him). Every held player has a state and a pool of their own. The hold's end (let go,
--     a win, out alive) = Sora's next motion starts: KH2's rule (Play.motion_start), then what is left plays out on his body; at
--     once only when the player left or died, the boss went or another one holds him. Element 69 (row flag 0x20000) hangs on the
--     camera (EXE, heldBone): drawn on the held player's own screen only (ours: KH2 has one player and one camera), and
--     not into other views of that frame (otherView: water, camera entities, an addon's small view).
--   Order (EXE): the layers his sky asks for (boss.<name>.layer: the clouds 37 behind the white 36 / 43, both behind all
--     else), then far to near (Play.draw_key). A draw KH2 makes without a depth test: over everything (inSight below).
--   His Keyblades' ribbons (19 light, 20 dark): no recording can hold them (the recorder has no bones: one point, alpha 0), so
--     they are made from his live bones each drawn frame (core/bossribbon.lua, D-BOSS-29) out of gen/fxdrive.lua
--     boss.<name>.ribbon[id]. Not drawn while his Keyblades are hidden; one starts again after a warp, a facing snap, a time
--     out of sight or a frame he was not drawn in, so none is drawn across a jump.
--   His burning floor (Data Axel plan Task 10; core/bossgen.lua FLOOR): an effect's start is sent once, so who joins later, or gets him into sight later,
--     has none. NetworkVar FloorT0 on him says since when it burns: a loop of it that is not there is started here, as old as it is; its own start, should it
--     still come, takes that one's place. FloorT0 0: what is left of the fire goes out as his script puts it out;
--     in his end scene at once: it stands still for its first 104 GFR, and nobody can be beaten on fire in KH2 (ours).
--   His fire columns at the wall come for every fighter (core/bossgen.lua FEW): each viewer has the nearest three of a round drawn, by where he himself
--     stands (a watcher: whom he watches). The server hits with all. They have no sound of their own. D-BOSS-180.
--   A fighter his fire hits burns (EXE; gen/fxdrive.lua boss.<name>.hit_body = { [EffectOnHit] = element }): on his middle, for as long
--     as the element is, one fire a fighter: the next hit starts it anew. In KH2 also for a hit his invulnerable frames refuse. It goes on when the boss is gone.
--   A boss with a floor has flat pictures as wide as his ring: all of his lie along the ground (E.lie, core/fxplay.lua).
--   Decoding (core/bossfxload.lua): from the moment he is seen, in slices under the frame budget all effect decoders share
--     (KH2Sora.FX.budget), or, while he still lacks what he needs, under his own (FX.boss_budget). The small ones whole, the first frames of the large ones, then more as far as its byte limit goes; what
--     plays is decoded ahead of its frame, what his motion's frame triggers (gen motions ft, type 1) say is coming before that,
--     and his death burst whole once he is low (BURST_HP). One not ready holds its newest frame and joins at its right one.
--     Its limit and memory are its own: Sora's effects (cl_fx.lua, cl_magic.lua) lose nothing to it. Forgotten GRACE s after
--     the last boss is gone. kh2sora_debug_fx 1: "FX boss memory MB=%.1f" every 5 s.
--   Every boss entity has its own state; KH2Sora.BossFxDrop(ent) (cl_boss.lua BossDrawGone) drops it with its effects.
-- Lines, once per boss name and map: "FX boss skip why=standin boss=<name>" (he is drawn as a stand-in: no effects), "FX boss
--   no table boss=.." (a build older than his effects), "FX boss no pack boss=.."; "FX boss no element boss=.. ids=.." (what his
--   motions and script name, gen fx.ids, but the pack has no picture of; any other id when it is first started. A PS2-disc build's
--   is the same line: what builder/gmod/ppp.py cannot play and he uses, today nothing); one per element
--   "FX boss decode failed <name> err=.."; once per map "FX boss no ring .." and "FX boss full ..".
-- kh2sora_debug_fx 1: "FX boss spawn ent=%d h=%d id=%d bone=%s t=%.3f", "FX boss cut ent=%d h=%d id=%d op=%s", "FX boss kill
--   ent=%d h=%d id=%d why=%s" (kill, fade 0, reused = a start on its live handle, full = over BOSS_CAP), "FX boss drop ent=%d n=%d",
--   "FX boss cap ent=%d boss=%d slot=%d t=%.3f" / "FX boss cap free ent=%d" / "FX boss cap end ent=%d" (played out) / "FX boss cap drop ent=%d n=%d" (ent = the held player; their effects' spawn / cut /
--   kill lines have it too),
--   "FX boss lost ent=%d h=%d id=%d why=unseen" (it takes his place at its start only, and he, or the one it hangs on, was out of sight then: not drawn),
--   "FX boss view rt=%s" (element 69 met a view with this render target, none = the screen itself; once per target).
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local FX = need("kh2sora/core/fxplay.lua")
local FxPack = need("kh2sora/core/fxpack.lua")
local FxDrive = need("kh2sora/core/fxdrive.lua")
local FxBind = need("kh2sora/core/fxbind.lua")
local Units = need("kh2sora/core/units.lua")
local Play = need("kh2sora/core/bossfxplay.lua")
local BossRibbon = need("kh2sora/core/bossribbon.lua")
local Ring = need("kh2sora/core/ring.lua")
local Load = need("kh2sora/core/bossfxload.lua")
local BossFxNet = need("kh2sora/core/bossfxnet.lua")
local SndTrig = need("kh2sora/core/sndtrig.lua")
local BossCmd = need("kh2sora/core/bosscmd.lua")
local BossGen = need("kh2sora/core/bossgen.lua")
local Params = need("kh2sora/core/params.lua")

local cvBosses, cvEnemies = GetConVar("kh2sora_feature_bosses"), GetConVar("kh2sora_feature_enemies")
local cvFx = GetConVar("kh2sora_feature_fx")
local cvDebug = GetConVar("kh2sora_debug_fx")

local BOSS_CAP = Play.CAP -- live instances per boss (ours)
-- decode time per frame at most (as cl_fx.lua) for more than he keeps at rest. While an effect is due or that is not loaded yet: FX.boss_budget
local AHEAD_MS = 1
local GRACE = 60 -- s without a boss before the decoded elements go (as cl_magic.lua)
local NO_PACK = "no pack"
local NONE = {}
local EPS = 1e-4 -- frames: FX.frames floors the time

local function debug() return cvDebug ~= nil and cvDebug:GetBool() end
local function his(ent) return ent.kh2sora_boss or ent.kh2sora_ally end -- a boss, or a weapon of one
local function on()
	return (cvBosses ~= nil and cvBosses:GetBool() or cvEnemies ~= nil and cvEnemies:GetBool()) and cvFx ~= nil and cvFx:GetBool() and KH2Sora.FX ~= nil
		and KH2Sora.FX.draw ~= nil and KH2Sora.BossDrawn ~= nil
end
local said = {}
local function once(key, fmt, ...)
	if said[key] then return end
	said[key] = true
	KH2Sora.Log(fmt, ...)
end

-- ---------------------------------------------------------------- this PC's elements
local fxp = FX.new(nil)
local store, idle = Load.new({ limit = Load.limit_for(jit and jit.arch) }), FxDrive.idle()
local BURST, BURST_HP = 0, 1 / 3 -- his death burst's element (EXE); from this part of his HP it is decoded whole (ours)
local NOTICE = 60 -- GFR: an element only his motions start, never earlier than this in one, needs nothing kept (ours)
local EFFECT = 1 -- a motion's frame trigger that starts an element (DATA mset)
local idx -- gen/fxdrive.lua | false
local packs = {} -- pack -> { file reader, idx } | false (unreadable)
local packOf = {} -- element -> pack
local per = {} -- boss entity -> { q, el, names, tails, ribbons, name, index, cut } | false (this one has no effects here)

local function index()
	if idx == nil then
		local t = KH2Sora.GenLoad:read("kh2sora/gen/fxdrive.lua", { mine = true, once = true })
		idx = type(t) == "table" and t or false
		local more = {}
		for name, d in pairs(idx and type(idx.boss) == "table" and idx.boss or {}) do -- his weapons as objects of their own (D-BOSS-55): sets like his
			for hand, el in pairs(type(d.kb) == "table" and d.kb or {}) do
				local function of(k) return type(d[k]) == "table" and d[k][hand] or nil end
				more[name .. "_" .. hand] = { pack = d.pack, el = el, tail = of("kbtail"), ribbon = of("kbribbon"), hit = of("kbhit") }
			end
		end
		for name, d in pairs(idx and type(idx.boss) == "table" and idx.boss or {}) do -- what his script makes: a set like his, in his pack
			for k, set in pairs(type(d.kin) == "table" and d.kin or {}) do
				local own = { pack = d.pack }
				for key, v in pairs(set) do own[key] = v end
				more[name .. "_" .. k] = own
			end
		end
		for n, d in pairs(more) do idx.boss[n] = d end
	end
	return idx or nil
end

-- kh2sora_debug_fx_cost 1 (cl_fx.lua): "FX boss decode ms/s=%.1f longest slice=%.2f ms frames=%d share=%.1f ms" once a second he
-- decodes in: the CPU time, the longest piece between two pauses (it cannot be cut), the frames, the largest share he had
local cost, cvCost = { at = 0, ms = 0, slice = 0, from = 0, n = 0, share = 0 }, nil
local function costLine(ms, share)
	cost.ms, cost.n, cost.share = cost.ms + ms, cost.n + 1, math.max(cost.share, share)
	local now = CurTime()
	if now - cost.at < 1 then return end
	cvCost = cvCost or GetConVar("kh2sora_debug_fx_cost")
	if cvCost and cvCost:GetBool() then
		KH2Sora.Log("FX boss decode ms/s=%.1f longest slice=%.2f ms frames=%d share=%.1f ms", cost.ms / math.min(now - cost.at, 2),
			cost.slice * 1000, cost.n, cost.share)
	end
	cost.at, cost.ms, cost.slice, cost.n, cost.share = now, 0, 0, 0, 0
end

local function packOpen(name)
	local pk = packOf[name]
	local P = packs[pk]
	if P == nil then
		P = false
		local f, i, err = KH2Sora.FX.pack_file(idx.packs[pk].file), nil, nil
		local n = 4096
		while f do
			i, err = FxPack.index(f.read(0, math.min(n, f.size)) or "", f.size)
			if err ~= "more" then break end
			n = n * 4
		end
		if i then
			P = { f = f, idx = i }
		else
			if f then f.close() end
			once("pack " .. pk, "FX boss no pack %s (%s)", idx.packs[pk].file, tostring(err or "not readable"))
		end
		packs[pk] = P
	end
	return P
end
local function loadElem(name, pause) -- pause: the sliced decode (core/fxpack.lua)
	local P = packOpen(name)
	if not P then return nil, NO_PACK end
	local E, err = FxPack.element(P.f.read, name, util.Decompress, P.idx, function(E)
		cost.slice = math.max(cost.slice, SysTime() - cost.from)
		pause(E)
		cost.from = SysTime()
	end)
	if E then E.store = name end
	return E, err
end

local function rawSize(name)
	local P = packOpen(name)
	local e = P and P.idx.entries[name]
	return e and e.raw or nil
end

local function closePacks()
	for _, P in pairs(packs) do
		if P then P.f.close() end -- opened again by the next read
	end
end
local forgot -- below
local function forget()
	Load.clear(store)
	closePacks()
	packs, packOf = {}, {}
	forgot()
end

-- ---------------------------------------------------------------- one boss
-- all a boss's effects are to be decoded
local function packs_of(n, set) return type(idx.pack_of) == "table" and idx.pack_of[n] or set.pack end -- (D-BOSS-604: the cubes of the four are one element, in a pack of its own)
local function wanted(fx, gen, set)
	local ids, tails = {}, {}
	for id, n in pairs(set.el) do
		packOf[n] = packs_of(n, set)
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for id, n in pairs(set.tail or {}) do
		packOf[n] = packs_of(n, set)
		tails[id] = { name = n, at = tonumber(string.match(n, "~(%d+)$")) or 0 }
	end
	-- the ones only his motions start: how early in one (GFR)
	local from = {}
	local function rows(ms)
		for _, m in pairs(ms or {}) do
			for _, r in ipairs(m.ft or {}) do
				if r[1] == EFFECT then from[r[3][1]] = math.min(from[r[3][1]] or r[2], r[2]) end
			end
		end
	end
	rows(gen.motions)
	for _, ms in pairs(gen.motion_sets or {}) do rows(ms) end
	for _, id in ipairs(type(fx.script) == "table" and fx.script or {}) do from[id] = nil end
	for _, id in ipairs(ids) do
		Load.add(store, set.el[id], 0, (from[id] or 0) >= NOTICE)
		local tl = tails[id]
		if tl then Load.add(store, tl.name, tl.at) end
		local bn = (set.born or {})[id]
		if bn then
			packOf[bn[1]] = set.pack
			Load.add(store, bn[1], 0)
		end
	end
end
-- .. before he is there: the one this player has fought last (cl_fxready.lua boss), once until they are forgotten
local aheadOf, noneTill
function forgot() aheadOf = nil end
local function ahead(name)
	if aheadOf == name then return true end
	if noneTill and CurTime() < noneTill then return false end
	noneTill = CurTime() + 10 -- (not looked for in every frame)
	local fx, gen = KH2Sora.BossFxTable(name)
	local ix = index()
	local set = ix and type(ix.boss) == "table" and ix.boss[name]
	local pack = set and type(ix.packs) == "table" and ix.packs[set.pack]
	if type(fx) ~= "table" or type(fx.el) ~= "table" or not (pack and type(set.el) == "table" and file.Exists(pack.file, "GAME")) then return false end -- (what is missing is said when he comes)
	wanted(fx, gen, set)
	aheadOf, noneTill = name, nil
	return true
end

local function setup(ent)
	local S = per[ent]
	if S ~= nil then return S or nil end
	local own, why = KH2Sora.BossDrawn(ent)
	if why == "wait" then return nil end -- asked again: his name or model is not here yet
	per[ent] = false
	local name = ent:GetBossName()
	if not own then
		if why == "standin" then once("standin " .. name, "FX boss skip why=standin boss=%s", name) end
		return nil
	end
	local fx, gen = KH2Sora.BossFxTable(name)
	if type(fx) ~= "table" or type(fx.el) ~= "table" then
		once("table " .. name, "FX boss no table boss=%s (run Setup)", name)
		return nil
	end
	local ix = index()
	local set = ix and type(ix.boss) == "table" and ix.boss[name]
	local pack = set and type(ix.packs) == "table" and ix.packs[set.pack]
	if not (pack and type(set.el) == "table" and file.Exists(pack.file, "GAME")) then
		once("pack " .. name, "FX boss no pack boss=%s (run Setup)", name)
		return nil
	end
	S = { q = Play.new(BOSS_CAP, BossGen.FEW[name], BossGen.lasting(name)), el = fx.el, names = set.el, tails = {}, ribbons = type(set.ribbon) == "table" and set.ribbon or {}, name = name, pre = tostring(set.pack) .. ".", index = ent:EntIndex(), cut = 0,
		cap = type(set.cap) == "table" and set.cap or {}, layer = type(set.layer) == "table" and set.layer or nil }
	S.motions, S.sets, S.leaves = gen.motions, gen.motion_sets, gen.leave ~= nil
	S.floor = BossGen.FLOOR[name] and BossGen.FLOOR[name].loops
	local ids = {}
	for id, n in pairs(set.el) do
		packOf[n] = packs_of(n, set)
		ids[#ids + 1] = id
	end
	table.sort(ids)
	local none = {}
	for _, id in ipairs(set.screen or {}) do said["element " .. name .. id] = true end -- only bend the screen (D-FX-12)
	for _, id in ipairs(type(fx.ids) == "table" and fx.ids or {}) do
		if not set.el[id] and not S.ribbons[id] and not said["element " .. name .. id] then
			none[#none + 1] = id
			said["element " .. name .. id] = true
		end
	end
	if #none > 0 then once("elements " .. name, "FX boss no element boss=%s ids=%s", name, table.concat(none, ",")) end
	for id, n in pairs(set.tail or {}) do
		packOf[n] = packs_of(n, set)
		S.tails[id] = { name = n, at = tonumber(string.match(n, "~(%d+)$")) or 0 }
	end
	S.born, S.turn = {}, type(set.turn) == "table" and set.turn or {}
	for id, bn in pairs(set.born or {}) do -- (ended in the frame they start in)
		packOf[bn[1]] = set.pack
		S.born[id], S.q.born = { name = bn[1], at = 0 }, S.q.born or {}
		S.q.born[id] = bn[2]
	end
	wanted(fx, gen, set)
	per[ent] = S
	if KH2Sora.BossFxAsk then KH2Sora.BossFxAsk(ent) end
	-- (his Keyblades' elements, set.kb, are in the same index)
	return S
end

local function word(row)
	if row.bound ~= true then return "-" end
	return FxDrive.bone_name(row.bone) or "root"
end
local function killed(ent, inst, why)
	if debug() then KH2Sora.Log("FX boss kill ent=%d h=%d id=%d why=%s", ent:EntIndex(), inst.handle, inst.id, why) end
end

-- the camera and its axes as a free element's recording has them (x = to the left, y up, z ahead) | nil: it is not in his ring
local function eyeIn(ent)
	local x, y, _, r = Ring.of(ent)
	local e, ang = EyePos(), EyeAngles()
	if not x or (e.x - x) ^ 2 + (e.y - y) ^ 2 > r * r then return nil end
	local right = ang:Right()
	return e, { x = { x = -right.x, y = -right.y, z = -right.z }, y = ang:Up(), z = ang:Forward() }
end
local function gone(ent, S, old)
	for _, o in ipairs(old) do
		killed(ent, o, o.why)
		if o.why == "full" then once("full", "FX boss full boss=%s: more than %d effects at once, the oldest go", S.name, BOSS_CAP) end
	end
end

local deaths = {} -- the enemies' death effects, the oldest first. The server's own fade (core/bdxcall/mob.lua effect_add_dead_block) reaches only an enemy that is still there
local function death(q, inst, t)
	deaths[#deaths + 1] = { q = q, inst = inst }
	if #deaths <= Play.DEAD then return end
	local o = table.remove(deaths, 1)
	if o.inst.over or o.inst.fade then return end
	Play.step(o.inst.left or o.q, { op = BossFxNet.OP.fade, handle = o.inst.handle, n = Play.DEAD_FADE, t = t })
end
local heldBone, boneOf, ringOf -- below
local ringNow = {} -- used again
local function apply(ent, S, rec)
	-- (se / voice records, and the elements' own sounds: cl_bosssnd.lua, which keeps its own list)
	local inst, what, old = Play.step(S.q, rec, S.el)
	if not inst then return end
	if what == "start" then
		if inst.on then -- a hit: on the struck one as he is drawn now
			local who = Entity(inst.on)
			if IsValid(who) and not who:IsDormant() then
				local FXP = KH2Sora.FX
				local at = not who.kh2sora_boss and FXP.struck and who:IsPlayer() and KH2Sora.IsSora(who) and FXP.struck(who, { x = inst.way[1], y = inst.way[2], z = inst.way[3] })
				if at then inst.origin = { x = at.x, y = at.y, z = at.z } else Play.hit_at(inst, who.kh2sora_boss and KH2Sora.BossPlace(who) or FXP.place(who)) end
			else inst.nobody = true end
		end
		gone(ent, S, old)
		if ent.kh2sora_mob and inst.id == Play.DEATH and inst.tied then death(S.q, inst, rec.t) end
		if KH2Sora.Smear and not S.who and (ent == LocalPlayer() or not ent:IsPlayer()) then -- his own passes over the picture, or those on the Sora he holds: his screen only
			local free = Play.on_view(inst.row) and not inst.tied -- the heat over his burning floor: before the camera, for who is in the ring
			inst.glass = KH2Sora.Smear(S.pre .. inst.id, UnPredictedCurTime() - (KH2Sora.BossDrawnTime() - inst.t0), function()
				if not IsValid(ent) or ent:IsDormant() then return nil end
				if free then return eyeIn(ent) end
				for _, l in ipairs(S.q.live) do
					if l == inst then
						local t = KH2Sora.BossDrawnTime()
						if free or not (inst.glass and inst.glass.e.m) then return (S.bone_of or boneOf)(ent, inst, t) end
						-- pieces of glass: where the element's own light stands, its offset too, not where the bone has gone since (D-BOSS-566)
						if Play.wants_bone(inst, t, S.q.scene) then
							local pos, basis = (S.bone_of or boneOf)(ent, inst, t)
							if pos then Play.stand(inst, pos, basis) end
						end
						local x, y, z = Ring.of(ent)
						ringNow.x, ringNow.y, ringNow.z = x, y, z
						local pos, basis = Play.place(inst, x and ringNow or nil)
						return pos, basis
					end
				end
			end, free and inst.row.loop and function() return IsValid(ent) and not inst.over end or nil)
			if inst.glass then inst.glass.hosted, inst.glass.born = true, inst.t0 end -- its glass is drawn among its own pictures
		end
		local n = S.names[inst.id]
		if not n and not S.ribbons[inst.id] then once("element " .. S.name .. inst.id, "FX boss no element boss=%s ids=%d", S.name, inst.id) end
		if n and not inst.nobody then Load.use(store, n, 0, CurTime()) end
		if debug() then
			KH2Sora.Log("FX boss spawn ent=%d h=%d id=%d bone=%s t=%.3f", ent:EntIndex(), inst.handle, inst.id, word(inst.row), rec.t)
		end
	elseif what == "kill" then
		killed(ent, inst, BossFxNet.NAME[rec.op])
	elseif what == "cut" and debug() then
		KH2Sora.Log("FX boss cut ent=%d h=%d id=%d op=%s", ent:EntIndex(), inst.handle, inst.id, BossFxNet.NAME[rec.op])
	end
end

-- is the one it hangs on out of this client's sight? (bind_other: the other one, wherever the boss is)
local function hidden(ent, inst)
	local who = ent
	if inst.other then who = Entity(inst.other) end
	return not IsValid(who) or who:IsDormant()
end
-- his burning floor (header). S.fire = { t0, seen = { [element] = it has been here }, off = it is out since (this client's time) }
local FIRE_H = 0x100000 -- + the element: handles of ours, over the server's (16 bits)
local FIRE_NEAR = 0.5 / 60 -- s: the same KH2 frame
local function fireOut(ent, S, F, now)
	for i, id in ipairs(S.floor) do
		for k = #S.q.live, 1, -1 do
			local inst = S.q.live[k]
			if inst.id == id and math.abs(inst.t0 - F.t0) < FIRE_NEAR and not (inst.ended or inst.fade) then -- DATA his script: the disc fades over 1 GFR, 12 plays its end
				apply(ent, S, { op = now and BossFxNet.OP.kill or i == 1 and BossFxNet.OP.fade or BossFxNet.OP.loop_end, handle = inst.handle, t = now or F.off, n = 1 })
			end
		end
	end
end
local function floorFx(ent, S, t)
	if not (S.floor and ent.GetFloorT0) then return end
	local t0, F = ent:GetFloorT0() or 0, S.fire
	if type(S.q.scene) == "number" then -- (core/bossfxplay.lua q.scene)
		if F then fireOut(ent, S, F, t) end
		S.fire = nil
		return
	end
	if F and F.t0 ~= t0 then
		F.off = F.off or CurTime() -- (he is drawn a little behind: his own records for it come first)
		if t < F.off then return end
		fireOut(ent, S, F)
		S.fire, F = nil, nil
	end
	if t0 <= 0 or t < t0 then return end
	if not F then F = { t0 = t0, seen = {} }; S.fire = F end
	for _, id in ipairs(S.floor) do
		local sent, ours
		for _, inst in ipairs(S.q.live) do
			if inst.id == id and math.abs(inst.t0 - t0) < FIRE_NEAR then if inst.handle == FIRE_H + id then ours = true else sent = true end end
		end
		if sent and ours then apply(ent, S, { op = BossFxNet.OP.kill, handle = FIRE_H + id, t = t })
		elseif not (sent or F.seen[id]) then apply(ent, S, { op = BossFxNet.OP.start, handle = FIRE_H + id, id = id, t = t0 }) end
		F.seen[id] = true
	end
end
-- black feathers as he appears and as he is beaten: the player's own extra (cl_bossmood.lua), on this screen only and without a sound
local FEATHERS = 0x200000 -- its handle: over the server's and the fire's
local function feathers(ent, S, t)
	if not (ent.kh2sora_boss and KH2Sora.BossMoodFeathers) then return end
	local id, t0 = KH2Sora.BossMoodFeathers(ent, t, S.q.scene)
	if id then apply(ent, S, { op = BossFxNet.OP.bind, handle = FEATHERS, id = id, t = t0 }) end
end
local FAREWELL = need("kh2sora/core/bossfinish.lua").END / 60 -- s after the last blow: his farewell begins (D-BOSS-604)
local function advance(ent, S, t)
	if ent.kh2sora_mob then -- it stands still for a Samurai's duel (sv_mobrc.lua): so do its effects
		local dt = t - (S.lastT or t)
		S.lastT = t
		S.still = ent.GetNW2Bool and ent:GetNW2Bool("kh2sora_still", false) or false
		if dt > 0 and S.still then
			for _, inst in ipairs(S.q.live) do inst.t0 = inst.t0 + dt end
		end
	end
	local slow = ent.GetSlow and ent:GetSlow() or 0 -- D-BOSS-83: he has beaten the last one
	if slow > 0 then Play.slow(S.q, slow) end
	-- a weapon of his in his end scene (sv_bossally.lua), or the player he held
	local fin = ent.GetFinish and ent:GetFinish() or not ent.kh2sora_boss and ent.GetNW2Float and ent:GetNW2Float("kh2sora_finish", 0) or 0
	if fin > 0 then S.q.scene = S.q.scene or fin end
	for _, rec in ipairs(Play.due(S.q, t)) do apply(ent, S, rec) end
	if S.q.fresh > 0 then -- his columns
		local me, x, y = LocalPlayer(), Ring.of(ent)
		local p = x and IsValid(me) and me:GetPos()
		gone(ent, S, Play.few(S.q, p and (y - p.y) * Units.KHCM_PER_UNIT or 0, p and (p.x - x) * Units.KHCM_PER_UNIT or 0))
	end
	if S.leaves and type(S.q.scene) == "number" and t >= S.q.scene + FAREWELL then Play.anew(S.q, S.q.scene + FAREWELL) end -- (D-BOSS-651)
	floorFx(ent, S, t)
	feathers(ent, S, t)
	Play.sweep(S.q, t)
	for _, inst in ipairs(Play.unseen(S.q, hidden, ent)) do
		if debug() then KH2Sora.Log("FX boss lost ent=%d h=%d id=%d why=unseen", ent:EntIndex(), inst.handle, inst.id) end
	end
end

-- ---------------------------------------------------------------- the Sora he holds (header)
local caps = {} -- player -> { boss, q, index, bone_of, trig, n; while held: key, t0, len, slot, mdata }, the rest from the boss's state (per)
local ONE_SHOT = 1e9 -- a capture motion never wraps: a step back is a correction (core/sndtrig.lua len)

local function capDrop(ply)
	local C = caps[ply]
	if not C then return end
	caps[ply] = nil
	local n = Play.drop_all(C.q)
	FX.clear(fxp, function(inst) return inst.owner == ply end)
	if debug() then KH2Sora.Log("FX boss cap drop ent=%d n=%d", C.index, n) end
end

-- the hold ply is drawn in now (KH2Sora.BossHold) -> boss, its state, the hold | nil: free, or none of a boss with effects here
local function holdOf(ply)
	local h = KH2Sora.BossHold(ply)
	local S = h and h.boss and IsValid(h.boss) and h.boss.kh2sora_boss and setup(h.boss) or nil
	if not S then return nil, nil, h end
	if h.seq == BossCmd.hold_seq(S.name, h.slot) then return h.boss, S, h end
	for ent, o in pairs(per) do -- another body of his holds him, in that one's motions
		if o and IsValid(ent) and ent.GetBodyNo and ent:GetBodyNo() > 0 and h.seq == BossCmd.hold_seq(o.name, h.slot) then return ent, o, h end
	end
	return nil, nil, h
end

-- his next motion starts at t: the effects tied to the last one end as KH2 ends them
local function capMotion(ply, C, t)
	for _, rec in ipairs(Play.motion_start(C.q, t)) do apply(ply, C, rec) end
	SndTrig.reset(C.trig)
end

local function capAdvance(ply, now)
	local alive = ply:Alive()
	local C = caps[ply]
	if C and not (alive and IsValid(C.boss)) then
		capDrop(ply)
		C = nil
	end
	if not alive then return end
	local ent, S, h = holdOf(ply)
	if h then
		local slot, t0, len = h.slot, h.t0, h.len
		if ent and C and C.boss ~= ent then
			capDrop(ply)
			C = nil
		end
		if ent and not C then
			C = setmetatable({ boss = ent, q = Play.new(BOSS_CAP), index = ply:EntIndex(), bone_of = heldBone, trig = SndTrig.new(), n = 0,
				ribbons = {} }, -- (his Keyblades' ribbons are the boss's)
				{ __index = S })
			caps[ply] = C
		end
		local key = ent and slot .. ":" .. t0
		if key and key ~= C.key then
			capMotion(ply, C, t0)
			C.key, C.t0, C.len, C.slot, C.mdata = key, t0, len, slot, { len = ONE_SHOT, trig = {} }
			for i, r in ipairs(S.cap[slot] or {}) do C.mdata.trig[i] = { f = r[1], id = r[2] } end
			if debug() then KH2Sora.Log("FX boss cap ent=%d boss=%d slot=%d t=%.3f", C.index, S.index, slot, t0) end
		end
	elseif C and C.key then
		C.key = nil
		capMotion(ply, C, now)
		if debug() then KH2Sora.Log("FX boss cap free ent=%d", C.index) end
	end
	if not C then return end
	if C.key then
		local frame = BossCmd.hold_frame(C.len, C.t0, now)
		-- (no clock for SndTrig: its gap rule would lose what a long frame crossed; each start has its own time, so it joins at its frame)
		for _, r in ipairs(SndTrig.advance(C.trig, C.slot, C.key, frame, C.mdata)) do
			C.n = C.n + 1
			apply(ply, C, { op = BossFxNet.OP.motion, handle = C.n, id = r.id, t = C.t0 + r.f / 60 })
		end
	end
	advance(ply, C, now)
	if not C.key and #C.q.live == 0 then
		caps[ply] = nil
		if debug() then KH2Sora.Log("FX boss cap end ent=%d", C.index) end
	end
end

local function capAll()
	if next(per) == nil and next(caps) == nil then return end
	for ply in pairs(caps) do
		if not IsValid(ply) then capDrop(ply) end
	end
	local now = KH2Sora.BossDrawnTime()
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) then capAdvance(ply, now) end
	end
end

-- the records of one message; also before his first draw (the queue waits for the drawn time)
-- D-BOSS-46: his hits. The server names the row's EffectOnHit; which element that is says this PC's own build (gen/fxdrive.lua
-- boss.<name>.hit, EXE; a build from before has none: nothing shows). Each gets a handle of its own, below the server's
-- .. and what burns on the struck one's body (header): one handle a fighter
local hitN = 0
local parries = {} -- the blows a held one's own Keyblade stops (BossFxNet.PARRY), until the moment they are drawn: { t, ent, x, y, z }
local function parryDue(t)
	for i = #parries, 1, -1 do
		local r = parries[i]
		if r.t <= t then
			table.remove(parries, i)
			local ply = Entity(r.ent)
			if IsValid(ply) and not ply:IsDormant() and t - r.t < 1 then
				local at = KH2Sora.FX.place(ply)
				KH2Sora.FX.deflect(ply, Vector(at.x + r.x, at.y + r.y, at.z + r.z))
			end
		end
	end
end
local BODY = 0x20000
local TURN = 2 * math.pi / 256
local function hitElements(ent, recs)
	local map, out = nil, nil
	for i, rec in ipairs(recs) do
		if rec.op == BossFxNet.OP.hit_bg then -- (D-BOSS-567) his shot met the map: what his file has for a floor or a wall, at that place
			local ix = index()
			local set = ix and type(ix.boss) == "table" and ix.boss[ent:GetBossName()]
			local ids = set and (rec.floor and set.hit_floor or not rec.floor and set.hit_wall)
			local id = type(ids) == "table" and ids[rec.id]
			if not out then
				out = {}
				for k = 1, i - 1 do out[k] = recs[k] end
			end
			if id then
				hitN = hitN % 65536 + 1
				out[#out + 1] = { op = BossFxNet.OP.start_pos, handle = -hitN, id = id, x = rec.x, y = rec.y, z = rec.z, rx = rec.rx * TURN, ry = rec.ry * TURN, t = rec.t }
			end
		elseif rec.op == BossFxNet.OP.hit then
			if map == nil then
				local ix = index()
				local set = ix and type(ix.boss) == "table" and ix.boss[ent:GetBossName()]
				map = set and { body = type(set.hit_body) == "table" and set.hit_body or NONE, [false] = type(set.hit) == "table" and set.hit or NONE, [true] = type(set.hit_off) == "table" and set.hit_off or NONE,
					met = type(set.hit_guard) == "table" and set.hit_guard or NONE } or false
			end
			local id = map and map[rec.off == true][rec.id]
			if rec.id >= BossFxNet.MET and rec.id ~= BossFxNet.PARRY then id = map and map.met[rec.id - BossFxNet.MET] end -- (his guard stopped a swing)
			if rec.id == BossFxNet.PARRY then parries[#parries + 1], id = rec, nil end
			if not out then -- (from the first one on: a list without those that show nothing)
				out = {}
				for k = 1, i - 1 do out[k] = recs[k] end
			end
			local fire = map and map.body[rec.id]
			if fire then out[#out + 1] = { op = BossFxNet.OP.bind_other, handle = -(BODY + rec.ent), id = fire, ent = rec.ent, t = rec.t, burn = true } end
			if id then
				hitN = hitN % 65536 + 1
				rec.id, rec.handle = id, -hitN
				out[#out + 1] = rec
			end
		elseif out then
			out[#out + 1] = rec
		end
	end
	return out or recs
end
function KH2Sora.BossFxEvents(ent, recs, late) -- late: what ran already when this client asked: only what it does not have
	if IsValid(ent) and his(ent) then recs = hitElements(ent, recs) end
	if KH2Sora.BossSndEvents and IsValid(ent) and his(ent) then KH2Sora.BossSndEvents(ent, recs, late) end -- Task 7: his sounds, also without effects here
	if not on() or not IsValid(ent) or not his(ent) then return end
	local S = setup(ent)
	if not S then return end
	for _, rec in ipairs(late and BossFxNet.unknown(S.q, recs) or recs) do Play.push(S.q, rec) end
end

-- where the effect of that handle (core/bossfxnet.lua's count) is drawn now, one that stands at a place of its own | nil
function KH2Sora.BossFxAt(ent, handle)
	local S = handle ~= 0 and IsValid(ent) and per[ent] or nil
	local x, y, z = nil, nil, nil
	if S then x, y, z = Ring.of(ent) end
	if not x then return nil end
	for _, inst in ipairs(S.q.live) do
		if inst.handle == handle and inst.at then return Vector(Ring.to_gmod({ x = x, y = y, z = z }, inst.at[1], inst.at[2], inst.at[3])) end
	end
	return nil
end

local left = {} -- what the hits of those who are gone still show (Play.hits_left)
function KH2Sora.BossFxDrop(ent)
	for ply, C in pairs(caps) do
		if C.boss == ent then capDrop(ply) end
	end
	local S = per[ent]
	per[ent] = nil
	if not S then return end
	local q = Play.hits_left(S.q, ent.kh2sora_mob)
	for _, inst in ipairs(q and q.live or {}) do inst.left = q end
	local n = Play.drop_all(S.q)
	FX.clear(fxp, function(inst) return inst.owner == ent end)
	if q then -- the blow that ended the fight
		local index = S.index
		left[#left + 1] = { q = q, el = S.el, names = S.names, tails = S.tails, ribbons = {}, layer = S.layer, name = S.name, index = index, mob = ent.kh2sora_mob,
			-- (in his place: he is no entity any more)
			who = { EntIndex = function() return index end, IsPlayer = function() return false end, IsDormant = function() return true end } }
	end
	if n > 0 and debug() then KH2Sora.Log("FX boss drop ent=%d n=%d", S.index, n) end
end

-- ---------------------------------------------------------------- every frame
-- what is about to start: his motion's frame triggers still to come (the newest motion the server sent, a little before it is
-- drawn), and his death burst when he is low
local function coming(ent, S, t, now)
	local slot, set = ent:GetMSlot(), ent:GetMSet()
	local ms = S.motions
	if set ~= 1 then ms = S.sets and S.sets[set] end
	local m = ms and ms[slot]
	local g = (t - ent:GetMStart()) * 60 * ent:GetMSpeed() + ent:GetMF0()
	for _, r in ipairs(m and m.ft or NONE) do
		if r[1] == EFFECT and r[2] >= g then
			local n = S.names[r[3][1]]
			if n then Load.hint(store, n, now, r[2] - g) end
		end
	end
	local hp, max = ent.GetBossHp and ent:GetBossHp() or 0, ent.GetBossHpMax and ent:GetBossHpMax() or 0
	if max > 0 and hp <= max * BURST_HP and S.names[BURST] then Load.hint(store, S.names[BURST], now, 0, true) end
end
local function waits(_) return Load.urgent(store) end
local memAt = 0
local screenW, screenH = 0, 0 -- the screen's size, asked outside any view

local was = false
hook.Add("Think", "kh2sora_bossfx", function()
	if not on() then
		if was then
			was = false
			for ent in pairs(per) do KH2Sora.BossFxDrop(ent) end
			per, left = {}, {}
			forget()
		end
		return
	end
	was = true
	screenW, screenH = ScrW(), ScrH()
	for _, ent in ipairs(KH2Sora.BossAll()) do
		if IsValid(ent) and ent.kh2sora_boss and per[ent] == nil then setup(ent) end
	end
	for _, ent in ipairs(KH2Sora.BossList(true)) do
		if IsValid(ent) and per[ent] == nil then setup(ent) end
	end
	local t, busy, urgent = KH2Sora.BossDrawnTime(), false, false
	if parries[1] then parryDue(t) end
	for ent, S in pairs(per) do
		if not IsValid(ent) then
			KH2Sora.BossFxDrop(ent)
		elseif S then
			busy = true
			advance(ent, S, t)
			coming(ent, S, t, CurTime())
			urgent = urgent or waits(S)
		end
	end
	local soon = not busy and KH2Sora.FxReady and KH2Sora.FxReady.boss()
	if soon and ahead(soon) then busy = true end -- (only in time that is left: small, below)
	for i = #left, 1, -1 do
		local S = left[i]
		advance(S.who, S, t)
		busy, urgent = true, urgent or waits(S)
		if not (S.q.recs[1] or S.q.live[1]) then table.remove(left, i) end
	end
	capAll()
	for _, C in pairs(caps) do urgent = urgent or waits(C) end
	if Load.busy(store) then
		local FXP = KH2Sora.FX
		local own = urgent or Load.due(store)
		local left = own and FXP.boss_budget() or FXP.holds and FXP.holds() and FXP.small() or FXP.budget(AHEAD_MS) -- (in this player's fight: only time that is left)
		if left > 0 then
			local t0 = SysTime()
			cost.from = t0
			local done = Load.pump(store, loadElem, rawSize, function() return SysTime() * 1000 end, left)
			local ms = (SysTime() - t0) * 1000
			if not own then FXP.spent(ms) end -- (his own share is not taken from Sora's)
			costLine(ms, left)
			for _, name in ipairs(done) do
				local e, err = Load.get(store, name), Load.err(store, name)
				if e then
					FXP.flow_ahead(e, true)
				elseif err ~= NO_PACK then -- (a pack that cannot be read has its own line)
					once("decode " .. name, "FX boss decode failed %s err=%s", name, err)
				end
			end
			if not Load.busy(store) then closePacks() end
		end
	end
	Load.trim(store, CurTime())
	if busy and debug() and CurTime() >= memAt then
		memAt = CurTime() + 5
		KH2Sora.Log("FX boss memory MB=%.1f", Load.bytes(store) / 1048576)
	end
	if FxDrive.idle_step(idle, busy, CurTime(), GRACE) then forget() end
end)

local function rootOf(who) -- place, axes of a player or another object as drawn
	local sora = who:IsPlayer() and KH2Sora.IsSora(who) and KH2Sora.DrawYaw
	return KH2Sora.FX.place(who), FxBind.root(sora and sora(who) or who:GetAngles().y)
end
local function viewBasis(row)
	local ang = EyeAngles()
	return Play.view_axes(row, ang:Right(), ang:Up(), ang:Forward())
end
function heldBone(ply, inst) -- a bone of the body drawn (cl_fx.lua: a Drive form's too), else his place
	if Play.on_view(inst.row) then return EyePos(), viewBasis(inst.row) end
	local b = FxDrive.bone_name(inst.row.bone)
	local p, basis
	if b then p, basis = KH2Sora.FX.bone_at(ply, b, true) end
	if p and basis then return p, basis end
	local at, root = rootOf(ply)
	return p or at, root
end

-- a struck one's middle by the bone word, the turn is his place's (EXE): DATA P_EX100.mdlx collision rows of type 1 and 9, 85 and 105 over his root
local BODY_UP = { [0x4001] = Units.khcm_to_u(Params.cureRingUp.value), [0x4009] = Units.khcm_to_u(Params.soraMiddleUp.value) }
-- KH2's bone of an instance as drawn this frame -> place, the recording's axes there (cl_fx.lua bone_basis) | nil
local function scoped(ent) return KH2Sora.XigbarOnView ~= nil and KH2Sora.XigbarOnView(ent) end -- (this screen is the one through his scope: what hangs on the camera there hangs on this one)
-- .. or the one of whom he holds, for what is tied to one of his bodies (DATA: only Larxene's rays at the end of Merge, 55; all bodies of a fight have the same ring)
local function onMine(ent, inst)
	if scoped(ent) then return true end
	local me = LocalPlayer()
	local h = inst.row.bound and not ent:IsPlayer() and IsValid(me) and KH2Sora.BossHold and KH2Sora.BossHold(me) or nil
	local b = h and h.boss
	if not IsValid(b) then return false end
	if b == ent then return true end
	local x, y, z = Ring.of(b)
	local x2, y2, z2 = Ring.of(ent)
	return x ~= nil and x == x2 and y == y2 and z == z2
end
function boneOf(ent, inst, t, into) -- into: { x, y, z } to be filled again, no Vector (his effects stand anew every drawn frame; core/bossfxplay.lua stand copies it)
	if Play.on_view(inst.row) and onMine(ent, inst) then return EyePos(), viewBasis(inst.row) end
	local who = ent
	if inst.other then who = Entity(inst.other) end
	if who ~= ent then
		if not IsValid(who) then return nil end
		-- on another object: its own bone (EXE asks the owner's body; DATA Sephiroth's 20 to 22: Sora's chest and head), its place (0x4000:
		-- element 70 of Roxas) or its middle. A body that has no such bone (no Sora): the middle too (ours)
		local at, root = rootOf(who)
		local b = FxDrive.bone_name(inst.row.bone)
		b = b and b:sub(1, 1) == "b" and b or nil
		if b and who:IsPlayer() and KH2Sora.IsSora(who) then
			local p, basis = KH2Sora.FX.bone_at(who, b, true)
			if p then return p, basis or root end
		end
		local up = BODY_UP[inst.row.bone] or b and BODY_UP[0x4001]
		if up then at = Vector(at.x, at.y, at.z + up) end
		return at, root
	end
	local b = FxDrive.bone_name(inst.row.bone)
	local m = b and b:sub(1, 1) == "b" and KH2Sora.BossBone(ent, b)
	if m then
		inst.axes = inst.axes or { x = {}, y = {}, z = {} }
		if into then into.x, into.y, into.z = m:GetField(1, 4), m:GetField(2, 4), m:GetField(3, 4) end
		return into or m:GetTranslation(), KH2Sora.FX.bone_basis(m, nil, inst.axes)
	end
	if b and debug() then once("bone " .. b, "FX boss no bone %s: at his origin", b) end
	local pos, yaw = KH2Sora.BossPlace(ent, Play.stood(inst, t)) -- (a real bone's old place is not known; DATA: his start-only ones are all on 0x4000)
	return pos, FxBind.root(yaw)
end

function ringOf(ent)
	local x, y, z = Ring.of(ent)
	return x and Vector(x, y, z) or nil
end

local bands, nBands = {}, 0 -- this frame's ribbons: { row, v }, used again
local function bladePoint(ent, p)
	local m = KH2Sora.BossBlade(ent, FxDrive.bone_name(p.bone) or "")
	return m and BossRibbon.point(p, m:GetTranslation(), KH2Sora.FX.bone_basis(m, false)) or nil
end
local function ribbon(ent, S, inst, t, seen, row)
	local color, alpha = Play.ribbon_look(inst, t, S.q.scene, row)
	-- it stands still for a duel: its trail is drawn as it was and takes no step (EXE sets the effect's bit 22 while its owner is stopped,
	-- DATA stop 5; EXE draws it on). So it must outlive a picture he was not in: standing still it could not grow again
	local stays = S.still and color and inst.band and inst.band.age
	local a = color and seen and bladePoint(ent, row.a)
	local b = a and bladePoint(ent, row.b)
	if stays and not b then return end
	if inst.tied then inst.ends = b and { a, b } or nil end -- unbound: the points stay where they were
	if not color or not seen or not inst.ends then
		inst.band = nil -- it grows again from where he is next seen
		return
	end
	inst.band = inst.band or BossRibbon.new(row)
	if not stays then BossRibbon.step(inst.band, Play.age(inst, t, S.q.scene), inst.ends[1], inst.ends[2], S.cut) end
	nBands = nBands + 1
	local d = bands[nBands]
	if not d then
		d = {}
		bands[nBands] = d
	end
	d.row, d.v, d.at = row, BossRibbon.quads(inst.band, color, alpha), inst.ends[1]
end

-- a view that is not the screen's own: what hangs on the camera is not in it. Only targets known for that (as cl_parts.lua waterPass)
-- or smaller than the screen: whether the main view has a target of its own is not known for every setup, and it must keep them
local OTHER_VIEW = { "_rt_water", "_rt_camera" }
-- the water's reflection and refraction: up to two more pictures of all of it for every frame, two thirds of the time his effects took
-- (measured in the fight). So water, and reflective glass (func_reflective_glass: the same target), does not mirror his effects (ours,
-- D-BOSS-45: KH2's arena has none); himself it does. The refraction is how you see through the surface: it has them while he, one of
-- them or the camera is in water or near it. Asked at most once a frame, and only in one that has such a pass
local REFLECTION, REFRACTION = "_rt_waterreflection", "_rt_waterrefraction"
local REACH = 900 / Units.KHCM_PER_UNIT -- u: how far an effect goes from its place (his dash's light: 9 m)
local EYE_NEAR = 32 -- u (ours)
local wet = {} -- who asks -> { frame, is }
local cvWet = CreateClientConVar("kh2sora_test_fxwet", "0", false, false, "TEST ONLY: 1 = in a boss fight Sora's effects are drawn in the water's pictures too, as outside of one")
local function waterIn(x1, y1, z1, x2, y2, z2)
	local at = Vector((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2)
	local x, y, z = (x2 - x1) / 2, (y2 - y1) / 2, (z2 - z1) / 2
	local tr = util.TraceHull({ start = at, endpos = at, mins = Vector(-x, -y, -z), maxs = Vector(x, y, z), mask = MASK_WATER })
	return tr.Hit or tr.StartSolid
end
local function nearWater(places) -- places(add): the things asked about
	local e = EyePos()
	if waterIn(e.x - EYE_NEAR, e.y - EYE_NEAR, e.z - EYE_NEAR, e.x + EYE_NEAR, e.y + EYE_NEAR, e.z + EYE_NEAR) then return true end
	local x1, y1, z1, x2, y2, z2 = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
	local function add(p)
		x1, y1, z1 = math.min(x1, p.x), math.min(y1, p.y), math.min(z1, p.z)
		x2, y2, z2 = math.max(x2, p.x), math.max(y2, p.y), math.max(z2, p.z)
	end
	places(add)
	return x1 <= x2 and waterIn(x1 - REACH, y1 - REACH, z1 - REACH, x2 + REACH, y2 + REACH, z2 + REACH)
end
local function hisPlaces(add)
	local function all(S) -- where they were last drawn; his sky (a layer) is no thing near the ground
		for _, inst in ipairs(S.q.live) do
			if inst.drawn and not (S.layer and S.layer[inst.id]) and not Play.on_view(inst.row) then add(inst.origin or inst.drawn.pos) end
		end
	end
	for ent, S in pairs(per) do
		if S and IsValid(ent) and #S.q.live > 0 then
			add((KH2Sora.BossPlace(ent)))
			all(S)
		end
	end
	for _, C in pairs(caps) do all(C) end
	for _, S in ipairs(left) do all(S) end
end
local function notInWater(who, places) -- a pass of the water's that does without his effects (who, places: or those)
	local rt = render.GetRenderTarget()
	local n = rt and string.lower(rt:GetName() or "")
	if n == REFLECTION then return true end
	if n ~= REFRACTION then return false end
	local f = FrameNumber()
	local w = wet[who]
	if not w then
		w = {}
		wet[who] = w
	end
	if w.frame ~= f then w.frame, w.is = f, nearWater(places) end
	return not w.is
end
-- the same rule for Sora's sparks, forms, moves and spells, but only for a player who is in a boss fight (D-BOSS-45); outside of one every
-- picture of the water's has them. live = the effects (core/fxplay.lua): their places, and where the Soras in his fight stand
function KH2Sora.BossDry(who, live)
	if not render.GetRenderTarget() or cvWet:GetBool() or not on() then return false end
	local me = LocalPlayer()
	local b = IsValid(me) and me.GetNW2Entity and me:GetNW2Entity("kh2sora_boss") or nil
	if not IsValid(b) then return false end
	return notInWater(who, function(add)
		for _, p in ipairs(player.GetAll()) do
			if p == me or IsValid(p) and p:GetNW2Entity("kh2sora_boss") == b then add(p:GetPos()) end
		end
		for _, inst in ipairs(live) do if inst.pos then add(inst.pos) end end
	end)
end
local function otherView()
	local rt = render.GetRenderTarget()
	local n = rt and string.lower(rt:GetName() or "") or "none"
	if debug() then once("view " .. n, "FX boss view rt=%s", rt and string.format("%s %dx%d", n, rt:Width(), rt:Height()) or n) end
	if not rt then return false end
	for _, s in ipairs(OTHER_VIEW) do if n:sub(1, #s) == s then return true end end
	return rt:Width() < screenW or rt:Height() < screenH
end

-- The light of his dashes (5) and of his spin (59), and 69, are drawn over everything (KH2's depth test is off: DATA its recorded state, flag
-- 16 of a batch). KH2 has no walls between him and the camera; here a wall of the map before the effect's place turns the test on again
local eye, ahead -- this pass's view: its place, where it looks
local OVER_UP = 16 -- u: his place at his feet lies on the floor (ours)
local function inSight(at)
	return not KH2Sora.MapLine({ start = eye, endpos = Vector(at.x, at.y, at.z + OVER_UP) }).Hit
end

-- t = the drawn time
local BONE = {}
local function show(ent, S, inst, t, seen, ring)
	local row = S.ribbons[inst.id]
	if row then ribbon(ent, S, inst, t, seen, row) end
	local name = S.names[inst.id] -- (an effect of more than its ribbon has a recording too: the Dancer's 4, 5, 6)
	local scene = S.q.scene
	if not name then return end -- (no name: the recording has no picture of it)
	if Play.on_view(inst.row) and (ent ~= LocalPlayer() and not onMine(ent, inst) or otherView()) then return end -- the held player's camera is not this one
	if inst.other then seen = not hidden(ent, inst) end
	if Play.wants_bone(inst, t, scene) then
		if not seen then return end
		local pos, basis = (S.bone_of or boneOf)(ent, inst, t, BONE)
		if pos then Play.stand(inst, pos, basis) end
	end
	-- how long its recordings are; what there is of them may be less yet (core/bossfxload.lua)
	local now, tl, n = CurTime(), inst.born and S.born and S.born[inst.id] or S.tails[inst.id], Load.count(store, name)
	if inst.ended and tl and Load.get(store, tl.name) ~= false then
		tl.frames = Load.count(store, tl.name)
		if not tl.frames then Load.use(store, tl.name, tl.at, now) end
	else
		tl = nil
		if not n then Load.use(store, name, 0, now) end
	end
	local which, frame, alpha = Play.picture(inst, t, scene, n or 0, tl and tl.frames and tl or nil, S.turn and S.turn[inst.id])
	if not which then return end
	if which == "tail" then name = tl.name end
	Load.use(store, name, frame, now)
	local E = Load.get(store, name)
	local have = E and #E.frames or 0
	if have == 0 then return end
	if frame >= have then frame = have - 1 end -- not decoded that far: the newest there is
	if S.floor then E.lie = true end
	local share = BossGen.SHARE[S.name]
	if share and share[inst.id] then E.shared = true end -- (many at once: core/fxshare.lua)
	if not E.flow and not FxDrive.visible(E) then return end
	if inst.at and not ring then
		return once("ring", "FX boss no ring from the server: effects at a point are not drawn")
	end
	local pos, basis, scale = Play.place(inst, ring)
	if not pos then return end
	local view, at = Play.on_view(inst.row), inst.origin or pos
	local d = inst.drawn
	if d then
		fxp.live[#fxp.live + 1] = d
	else
		if not FX.spawn(fxp, name, pos, FxBind.WORLD_YAW, t, nil, { e = E, owner = ent, cap = BOSS_CAP }) then return end
		d = fxp.live[#fxp.live]
		inst.drawn = d
	end
	d.e, d.pos, d.basis, d.scale, d.color = E, pos, basis, scale, inst.color
	d.t0 = t - (frame + EPS) / 60 -- FX.frames shows this frame of E
	d.fade0, d.fadeLen = alpha < 1 and t - (1 - alpha) or nil, 1
	local f = ahead
	d.scene = S.layer and S.layer[inst.id] and true or nil -- his sky: not the player's brightness (cl_fx.lua)
	d.key = Play.draw_key(S.layer and S.layer[inst.id], view, (at.x - eye.x) * f.x + (at.y - eye.y) * f.y + (at.z - eye.z) * f.z)
	d.over = E.over and (view or inSight(at)) or nil
	d.glass, d.born = inst.glass, inst.t0
	d.ord = #fxp.live
end
local function before(a, b) -- KH2's order; the same key: as they started
	if a.key ~= b.key then return a.key > b.key end
	return a.ord < b.ord
end

-- One list for all who are there (BossGen.ONE_LIST): two lists, one after the other, laid the light of a blow behind Xaldin's ball of glass over it, and the glass
-- showed it again in the next step, brighter. The hooks of those lists come in no order, so whoever is first of them draws this one (BossFxFirst)
local done, early = nil, false -- the picture in which his were drawn ; .. by another's hook, ours has still to come
local all, mine = {}, {}
local function oneList()
	if render.GetRenderTarget() then return false end
	for ent, S in pairs(per) do
		if S and BossGen.ONE_LIST[S.name] and #S.q.live > 0 and IsValid(ent) then return true end
	end
	return false
end
local function nearer(a, b)
	local i, k = a.inst, b.inst
	if i.key ~= k.key then return i.key > k.key end
	return a.ord < b.ord
end
local function together(rows) -- his rows, farthest first, with the others' among them
	local n = 0
	for _, who in ipairs({ "fx", "magic", "orbs" }) do
		local give = KH2Sora.FxGives and KH2Sora.FxGives[who]
		local ok, theirs = true, nil
		if give then ok, theirs = pcall(give) end
		if not ok then once("gives " .. who, "FX boss: the effects of %s could not be had: %s", who, tostring(theirs)) end
		for _, f in ipairs(ok and theirs or {}) do
			local p = f.pos
			n = n + 1
			f.inst.key = Play.draw_key(nil, f.inst.view, (p.x - eye.x) * ahead.x + (p.y - eye.y) * ahead.y + (p.z - eye.z) * ahead.z)
			f.ord, mine[n] = n, f
		end
	end
	for i = 1, nBands do -- his ribbons: effects as the others (D-BOSS-29)
		local d = bands[i]
		if #d.v > 0 then
			local f = d.f or { elem = "ribbon", inst = {}, band = d }
			n, d.f, f.pos = n + 1, f, d.at
			f.inst.key = Play.draw_key(nil, nil, (d.at.x - eye.x) * ahead.x + (d.at.y - eye.y) * ahead.y + (d.at.z - eye.z) * ahead.z)
			f.ord, mine[n] = n, f
		end
	end
	nBands = 0
	if n == 0 then return rows end
	for i = #mine, n + 1, -1 do mine[i] = nil end
	if n > 1 then table.sort(mine, nearer) end
	local i, k = 1, 1
	for o = 1, #rows + n do
		local a, b = rows[i], mine[k]
		local his = a and (not b or (a.inst.key or 0) >= b.inst.key) -- (the same: his first, ours)
		if his then i = i + 1 else k = k + 1 end
		all[o] = his and a or b
	end
	for o = #all, #rows + n + 1, -1 do all[o] = nil end
	return all
end

local function away(e) return KH2Sora.TownArenaHides ~= nil and KH2Sora.TownArenaHides(e) end -- (he fights in Twilight Town's hidden arena, and I am not there; or the other way round)
local function offGlass(mob) return mob and KH2Sora.ArenaSkip ~= nil end -- (a Heartless while this screen shows KH2's arena of a boss: it is on the map outside)
local function picture()
	if not was or not on() or notInWater("boss", hisPlaces) then return end
	local t = KH2Sora.BossDrawnTime()
	eye, ahead = EyePos(), EyeAngles():Forward()
	for i = #fxp.live, 1, -1 do fxp.live[i] = nil end -- what is drawn is built again from the instances
	for ent, S in pairs(per) do
		if S and IsValid(ent) then
			advance(ent, S, t)
			if #S.q.live > 0 and not away(ent) and not offGlass(ent.kh2sora_mob) and not (ent.kh2sora_mob and KH2Sora.MobShows and not KH2Sora.MobShows(ent)) then
				local seen, ring = not ent:IsDormant(), ringOf(ent)
				S.cut = math.max(S.cut, KH2Sora.BossCut(ent))
				for _, inst in ipairs(S.q.live) do show(ent, S, inst, t, seen, ring) end
			end
		end
	end
	for _, S in ipairs(left) do
		advance(S.who, S, t)
		for _, inst in ipairs(offGlass(S.mob) and {} or S.q.live) do show(S.who, S, inst, t, true, nil) end
	end
	capAll() -- (the hold's NW2 vars may have changed since the Think)
	for ply, C in pairs(caps) do
		for _, inst in ipairs((away(ply) or KH2Sora.BossAlone and KH2Sora.BossAlone(ply)) and {} or C.q.live) do show(ply, C, inst, t, not ply:IsDormant(), nil) end
	end
	if #fxp.live > 1 then table.sort(fxp.live, before) end
	local rows = #fxp.live > 0 and FX.frames(fxp, t) or {}
	if KH2Sora.GlassRows then KH2Sora.GlassRows(rows) end
	if (#rows > 0 or nBands > 0) and oneList() then rows = together(rows) end
	if #rows > 0 then KH2Sora.FX.draw(rows) end
	local n = nBands
	nBands = 0
	for i = 1, n do
		local d = bands[i]
		if #d.v > 0 then KH2Sora.FX.draw_quads(d.row, d.v) end
	end
end
function KH2Sora.BossFxFirst() -- before Sora's own are drawn (cl_fx.lua, cl_magic.lua)
	if done == FrameNumber() or not was or not oneList() then return end
	done, early = FrameNumber(), true
	picture()
end
hook.Add("PostDrawTranslucentRenderables", "kh2sora_bossfx", function(depth, sky, sky3d)
	if KH2Sora.TownOrder then KH2Sora.TownOrder.first(depth, sky, sky3d) end -- what Twilight Town still owes (cl_townorder.lua)
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(depth, sky, sky3d) end -- then the glass platform, over all of the map (cl_arena.lua)
	if depth or sky or sky3d then return end
	local drawn = early and done == FrameNumber() and not render.GetRenderTarget()
	if not render.GetRenderTarget() then done, early = FrameNumber(), false end
	if not drawn then picture() end
	if KH2Sora.BossWallNear then KH2Sora.BossWallNear() end -- who looks from outside: the wall's near side is before all of this (cl_bosswall.lua)
end)
