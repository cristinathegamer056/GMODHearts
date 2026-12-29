-- Client: drawing an Organization XIII boss (plan 3 Task 3). entities/kh2sora_boss.lua's Draw calls KH2Sora.BossDraw.
-- The drawn time (KH2Sora.BossDrawnTime, core/bossclock.lua, D-BOSS-25): ONE clock for all of him, near the newest frame the server sent:
--   the host and singleplayer one tick behind (as Sora himself is drawn), another client two snapshots, more on a bad line. On it run his
--   place and facing (BossPlace), pose, parts, blends, effects and ribbons (cl_bossfx.lua), sounds (cl_bosssnd.lua), HP bar (BossHpDrawn), the
--   lock camera and mark (BossCenter), the fighter he holds with the white and the camera (BossHold), the intro camera and the finish. Source's
--   own interpolation (CurTime() - 8 ticks) is not used for him: a hit was seen 134 ms late. Debug (kh2sora_debug_boss 1), once a second:
--   "kh2sora: BOSS clock delay=<ms> base=<ms> set=<ms> late=<n> past=<n>" (base = what it needs on a good line, as measured; set = what the
--   settings alone say; late = frames that came later than base in the last seconds; past = drawn frames that had to wait at the newest one
--   since the last line). Singleplayer and the host: 15.0 / 15.0 / 15.0 at 66 tick, late 0, past 0.
--   Place and facing: his frames (NetworkVars PN / PT / PP<i> / PA<i>) kept for a second; straight between two, at once across a warp / snap.
--   For the frame's drawing the entity itself stands there too (PreRender .. PostRender, as sh_anim.lua does for Sora): bones, shadow, culling
--   and whatever asks the entity then agree. Outside of it his GetPos is still the engine's late one: ask BossPlace, or in a predicted move Actor.place_now.
--   The pose: the entity's motion record (NetworkVars MSlot / MSet / MStart / MF0 / MSpeed, sv_boss.lua sends one when
--   the motion changes) on the actor clock (core/actorclock.lua) at the drawn time; a new record applies only once the drawn time reaches its start (Clock.pick_list over the
--   records not yet passed: two records one frame apart keep the old motion until the first one's start). Sequence
--   p<slot> / p<slot>_<set> (core/bossdraw.lua), playback rate 0, cycle = frame / len (the sequence has len + 1 frames,
--   tools/actor_check.py). Motion lengths and loops come from THIS PC's own build: gen/boss_<name>.lua read with
--   GenLoad's `mine` (a PS2 build draws from its own; the server sends no gen table).
--   His second model (scaleparts.models[2], boss/<name>_2) is a ClientsideModel bonemerged on him (EF_BONEMERGE), with the
--   same sequence and cycle, drawn right after him.
--   Parts KH2 scales to zero: scaleparts.events -> SetBodygroup(bodygroup, on and 0 or 1) on the model that has the group.
--   Soft bone scale (Task 2 review, D-T7-1 as Sora's cl_parts.lua): scaleparts.soft[slot][b<bone>].f per frame ->
--   ManipulateBoneScale on the model that has the bone (his body first, else the second part); 1 outside the keys.
--   Render bounds: wide (BOUNDS), so a motion that carries his root far (p242: 27 m, Task 2) is not culled.
-- Stand-in (Review Focus 2): his model is not on this PC (no build, another build without the boss), or his gen table is
--   not (no motions to pose him): a stock model (core/standin.lua, kh2sora_standin_model) at his place and facing, idle /
--   walk / run by his speed; never his (ERROR) model nor its shadow. One line per boss name and map:
--   "kh2sora: BOSS no model <model> on this PC: stand-in <stock>" ("BOSS no model data (gen/boss_<name>.lua, his
--   motions) on this PC: ..." when the gen table is the missing piece).
--   A boss with a stock model (the test boss) is drawn as it is.
-- Sync probe (plan 3 Task 7, kh2sora_debug_boss 1): "kh2sora: ACTOR side=cl ent= owner=0 slot= frame= pos= t= span=" every half
--   second of server time (the drawn time passing a mark), scored against the server's lines by tools/actor_sync.py.
-- Debug (kh2sora_debug_boss 1), once a second per boss: "kh2sora: BOSS draw ent=<i> seq=<name> frame=<f> parts=<id:on,..>
--   soft=<n>"; a sequence his model lacks: "kh2sora: BOSS no sequence <name> on <model>" once.
-- Blends (plan 4 Task 3, D-BOSS-17): the record's blend (MBlend, the motion start's KH2 blend) picks the fade-in variant
--   p<slot>[_<set>]_b8 / _b16 (core/bossdraw.lua BossDraw.seq) on his body and the second part, for the whole motion (the
--   continuation record of the same start keeps it, so the fade runs on). Source cross-fades from the old sequence frozen
--   at its last cycle (rate 0) to the new start frame, as KH2 (EXE). A model built before the
--   variants (an old build): the plain sequence, and once per model "kh2sora: BOSS no blend sequences on <model> (<name>):
--   plain <plain>, no cross-fade" (one line per boss model: the second part is the same build). A blend other than 8 / 16
--   draws the nearer variant: "kh2sora: BOSS blend <b> drawn as <name> (the nearer baked fade)" once per value.
--   Anim fix 6: so too when the start comes with a warp (his 206 / 212): only the place jumps (KH2 blends the bones inside his
--   own matrix).
-- Debug: "kh2sora: BOSS drawstep d=<u> t=<drawn time>" for a drawn step over STEP_LOG u, "kh2sora: BOSS drawturn d=<deg> t=.." for a drawn
--   facing step over 24 deg.
-- Finish A (plan 3 Task 6, spec rule 10; core/bossfinish.lua, D-BOSS-23): sv_boss.lua's "kh2sora_boss_finish" (his
--   entity index, the fighters still in at the finish). His body is the entity, drawn as always from the records the
--   server sets (frozen, normal, a tenth): every client sees it. On a fighter's screen only: the finish sound at once
--   (KH2Sora.Sound.play_ui "boss_finish" = se000 #23: nothing when the build lacks it), a flash from white over one
--   event frame, the blur trail from 144 GFR on (DrawMotionBlur, strength GUESS), KH2's cameras (finView below, D-BOSS-70), the fade to
--   white and back (cl_white.lua, D-BOSS-73), and his song held to the end of the scene (KH2Sora.BossFinishSong() -> track | nil, read by cl_music.lua). His death burst (element 0 of his
--   file, EXE) comes with his other effects (cl_bossfx.lua; every client). Log: "kh2sora: BOSS finish screen
--   sound=<key|none> burst=<0 | none: this PC's build has no such element> cams=<2 | none>". The server frees him early (dead, a cleanup ..:
--   NW2Float kh2sora_finish back to 0) = the camera ends at once, a white goes back from where it was.
-- For his effects (plan 5 Task 5, cl_bossfx.lua): KH2Sora.BossDrawn(ent) -> true | false, "standin" | "stock" | "wait" (what
--   BossDraw draws him as; "wait" = his name or model is not here yet); KH2Sora.BossDrawnTime() -> the drawn time;
--   KH2Sora.BossPlace(ent[, at]) -> pos, yaw   where and how turned he is drawn now; at = an earlier time (at most a second): where he
--   was then (what began in a long frame); KH2Sora.BossBone(ent, "b120") -> matrix | nil
--   KH2Sora.BossContact(ent, rel, ball) -> Vector | nil   the place of a hit's spark on his drawn body (net message of cl_sound.lua), on that ball
--   (his body's bone, else the second part's, as last drawn); KH2Sora.BossBlade(ent, "b096") -> the same, but nil when he is
--   not drawn in this frame (its place is old then) or that bone's part is hidden (scale 0: his Keyblades put away);
--   KH2Sora.BossCut(ent) -> the time of the newest warp / facing snap the drawn time has reached, 0 = none; KH2Sora.BossFxTable(name) -> gen/boss_<name>.lua's fx, { motions =, motion_sets = } | nil.
--   KH2Sora.BossHpDrawn(ent) -> his HP at the drawn time
--   KH2Sora.BossHold(ply) -> hold | nil[, waits]   the capture motion ply is drawn in now: { slot, seq, len, t0 (its frame 0's time), at (where
--   he stands), yaw (the facing told for the hold, not his live one: the root is turned by it), boss, root (where the motion itself takes him from there: gen captures[slot].root | nil; sh_anim.lua draws it) }. waits = one has begun on the server, but the boss is not drawn there yet: ply stays as he was drawn last (sh_anim.lua)
--   KH2Sora.BossAll() -> the bosses, then the ordinary enemies (entities/kh2sora_mob.lua): for who draws, sounds and places a body
--   KH2Sora.BossList([allies]) -> { ent, .. }   the bosses (or their weapons: entities/kh2sora_bossally.lua) this client has (his entity's Initialize adds itself: KH2Sora.BossAdd), so that nobody
--   searches all entities every frame. One that is gone falls out here, not in OnRemove: that also runs in a full update, after
--   which the same entity can go on (one made anew adds itself again).
KH2Sora = KH2Sora or {}
KH2Sora.Bosses = KH2Sora.Bosses or {} -- (kept when this file is loaded again)
KH2Sora.BossAllies = KH2Sora.BossAllies or {} -- their weapons that fight for a player (D-BOSS-55), drawn by the same code
KH2Sora.MobEnts = KH2Sora.MobEnts or {} -- Heartless and Nobodies: drawn by this code too, but no fight, ring or song is theirs
local function live(l)
	for i = #l, 1, -1 do if not IsValid(l[i]) then table.remove(l, i) end end
	return l
end
function KH2Sora.BossList(allies) return live(allies and KH2Sora.BossAllies or KH2Sora.Bosses) end
function KH2Sora.BossAll()
	local l, m = KH2Sora.BossList(), live(KH2Sora.MobEnts)
	if not m[1] then return l end
	local out = {}
	for _, e in ipairs(l) do out[#out + 1] = e end
	for _, e in ipairs(m) do out[#out + 1] = e end
	return out
end
function KH2Sora.BossAdd(ent)
	local l = ent.kh2sora_ally and KH2Sora.BossAllies or ent.kh2sora_mob and KH2Sora.MobEnts or KH2Sora.Bosses
	for _, e in ipairs(l) do if e == ent then return end end
	table.insert(l, ent)
	if l == KH2Sora.Bosses and KH2Sora.ArenaWake then KH2Sora.ArenaWake() end -- the glass platform (cl_arena.lua)
end

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
-- his effects and sounds are ready to be shown here: what runs already is asked for (core/bossfxnet.lua). Once a frame for both files
local asked = setmetatable({}, { __mode = "k" })
function KH2Sora.BossFxAsk(ent)
	if asked[ent] == FrameNumber() then return end
	asked[ent] = FrameNumber()
	net.Start("kh2sora_boss_fxask")
	net.WriteUInt(ent:EntIndex(), 16)
	NetEnd.server()
end
local BossDraw = include("kh2sora/core/bossdraw.lua")
local BossClock = include("kh2sora/core/bossclock.lua")
local BossFinish = include("kh2sora/core/bossfinish.lua")
local BossGen = include("kh2sora/core/bossgen.lua")
local Clock = include("kh2sora/core/actorclock.lua")
local StandIn = include("kh2sora/core/standin.lua")
local BossCmd = include("kh2sora/core/bosscmd.lua") -- plan 4 Task 7b: the held fighter's view and white
local Actor = include("kh2sora/core/actor.lua")
local Units, Blade, BossRibbon = include("kh2sora/core/units.lua"), include("kh2sora/core/blade.lua"), include("kh2sora/core/bossribbon.lua") -- BossContact

local cvDebug = GetConVar("kh2sora_debug_boss")
-- plan 3 Task 7 (look list: does GMod pass ManipulateBoneScale on to child bones?): kh2sora_debug_boss_bones "b212,b213"
-- logs, 4 times a second while set, each listed bone and its child bones on his models: the drawn bone matrix's scale
-- and the bone's own scale manipulation ("kh2sora: BOSS bone <model> <bone> [child of <bone>] seq= frame= mat=x,y,z
-- manip=x,y,z")
local cvBones = CreateClientConVar("kh2sora_debug_boss_bones", "", false, false, "boss bones to log (debug), e.g. b212,b213")
local cvRate = GetConVar("cl_updaterate")
local cvStand = GetConVar("kh2sora_standin_model")

local BOUNDS = 1200 -- u each way (ours: p242's 27 m root = ~1063 u)
local ONE = Vector(1, 1, 1)
local boneMoved = KH2Sora.BoneMoved or function() end -- cl_bonemover.lua
local RECS = 8 -- motion records kept per boss (ours: the drawn time is at most BossClock.MAX behind)
local PROBE_STEP = 0.5 -- s between two ACTOR lines (plan 3 Task 7, the summon spike's)
local STEP_LOG = 24 -- u: a drawn step longer than this logs "BOSS drawstep" (debug; fix round 1, ours: his lunge is ~10 u a frame at 60 fps)

local function debug() return cvDebug ~= nil and cvDebug:GetBool() end

-- ------------------------------------------------------------------ the drawn clock and his places (header; core/bossclock.lua)
local state = setmetatable({}, { __mode = "k" }) -- entity -> its draw state
local function stateOf(ent)
	local st = state[ent]
	if not st then st = { h = BossClock.history() }; state[ent] = st end
	return st
end
local PP, PA = {}, {}
for i = 0, BossClock.KEEP - 1 do PP[i], PA[i] = "GetPP" .. i, "GetPA" .. i end
local reading -- (the one whose ring is read now)
local function readPlace(i)
	local p = reading[PP[i]](reading)
	return p.x, p.y, p.z, reading[PA[i]](reading)
end
-- his frames, the new ones taken in
local function history(ent)
	local st = stateOf(ent)
	local h, n = st.h, ent.GetPN and ent:GetPN() or 0
	if n > 0 then
		if n ~= h.n then
			local ps = ent.GetPStep and ent:GetPStep() or 0
			st.lag = BossClock.lag(ps % 8)
			reading = ent
			BossClock.take(h, n, ent:GetPT(), readPlace, ps % 8, math.floor(ps / 8))
			reading = nil
		end
		h[#h].hp = ent.GetBossHp and ent:GetBossHp() or nil -- (his HP as of the newest frame)
	end
	return h, st
end

local clk = { c = BossClock.clock(), past = 0 }
local TELL = 0.25 -- s between two reports of the delay to the server (ours)
local function now() return UnPredictedCurTime and UnPredictedCurTime() or CurTime() end
local function isHost()
	if game and game.SinglePlayer() then return true end
	local me = LocalPlayer and LocalPlayer()
	return IsValid(me) and me.IsListenServerHost ~= nil and me:IsListenServerHost()
end
local function drawnTime() -- worked out once a frame
	local t, fr = now(), FrameNumber and FrameNumber() or 0
	if t == clk.t and fr == clk.fr then return clk.r end
	local newest
	for _, ent in ipairs(KH2Sora.BossAll()) do
		if not (ent.IsDormant and ent:IsDormant()) then
			local h = history(ent)
			if h[1] then newest = math.max(newest or 0, h[#h].t) end
		end
	end
	local tick, host = engine.TickInterval(), isHost()
	local base = BossClock.base(tick, BossClock.rate(cvRate and cvRate:GetFloat() or 0, GetConVar("sv_maxupdaterate"), GetConVar("sv_minupdaterate")), host)
	clk.t, clk.fr, clk.r = t, fr, BossClock.step(clk.c, t, newest, base, not host and tick or nil)
	if newest and clk.r > newest + 1e-4 then clk.past = clk.past + 1 end
	if newest and debug() and RealTime() >= (clk.logAt or 0) then
		clk.logAt = RealTime() + 1
		KH2Sora.Log("BOSS clock delay=%.1f base=%.1f set=%.1f late=%d past=%d", clk.c.delay * 1000, clk.c.base * 1000, base * 1000, #clk.c.late, clk.past)
		clk.past = 0
	end
	-- the server tests his hits where this client draws him: it is told how far behind that is, when it changed (sv_boss.lua BossSeen)
	local ms = math.floor(clk.c.delay * 1000 + 0.5)
	if newest and not host and net and ms ~= clk.told and RealTime() >= (clk.tellAt or 0) then
		clk.told, clk.tellAt = ms, RealTime() + TELL
		net.Start("kh2sora_boss_lag"); net.WriteUInt(ms, 8); NetEnd.server()
	end
	return clk.r
end

-- where he is drawn at time t -> pos, yaw (deg); nothing sent yet: the engine's. The same Vector as long as it is the same place (asked many times a
-- frame): not to be changed by who gets it
local placed = setmetatable({}, { __mode = "k" })
local late = {} -- { alpha, model, its second part } to be drawn after the wall of fire (BossFaded)
local function placeAt(ent, t)
	local h, st = history(ent)
	local x, y, z, yaw, e, pitch = BossClock.at(h, t - (st.lag or 0))
	if not x then return ent:GetPos(), ent:GetAngles().y, 0 end
	if e.with then -- a weapon that stands with its player: where he is drawn, so it never trails behind him
		local p = ent:GetAllyOf()
		if IsValid(p) and not (p.IsDormant and p:IsDormant()) then -- (dormant: this client does not know where he is; the weapon it always does)
			return KH2Sora.FX and KH2Sora.FX.place and KH2Sora.FX.place(p) or p:GetPos(), yaw, pitch
		end
		return ent:GetPos(), yaw, pitch
	end
	local v = placed[ent]
	if not v or v.x ~= x or v.y ~= y or v.z ~= z then
		v = Vector(x, y, z)
		placed[ent] = v
	end
	return v, yaw, pitch or 0
end

-- how much of him is seen now, 0 .. 1 (core/bossdraw.lua BossDraw.alpha): body, chakrams, face and shadow; his effects and marks stay
function KH2Sora.BossAlpha(ent)
	if not ent.GetFade then return 1 end
	local st, h = stateOf(ent), history(ent)
	st.fades = BossDraw.fades(st.fades or {}, ent:GetFadeT(), ent:GetFade(), function(t) return BossClock.snap(h, t) end)
	return BossDraw.alpha(st.fades, drawnTime())
end
-- GMod's own shadow on the normal map knows only there or not there
local function engineShadow(ent)
	local st, on = stateOf(ent), KH2Sora.BossAlpha(ent) >= 0.5
	if (st.noShadow or false) == not on then return end
	st.noShadow = not on
	ent:DrawShadow(on)
end

-- the entity itself stands there for the frame's drawing (header); before the next frame's interpolation the engine has its own again. One
-- from a frame whose PostRender never ran is stale: the engine set his place again since (as sh_anim.lua restoreEngPos)
local moved = {} -- entity -> { pos, ang, frame }
local faces = setmetatable({}, { __mode = "k" }) -- entity -> its Angle here, used again (the engine copies it)
local function stand(ent)
	local fr = FrameNumber and FrameNumber() or 0
	local p, yaw, pitch = placeAt(ent, drawnTime())
	local m = moved[ent]
	if not m or m.frame ~= fr then moved[ent] = { pos = ent:GetPos(), ang = ent:GetAngles(), frame = fr } end
	local a = faces[ent]
	if a then a.p, a.y, a.r = pitch or 0, yaw, 0 else
		a = Angle(pitch or 0, yaw, 0)
		faces[ent] = a
	end
	ent:SetRenderOrigin(p); ent:SetRenderAngles(a)
	ent:SetPos(p); ent:SetAngles(a)
	return p, yaw
end
hook.Add("PreRender", "kh2sora_boss_place", function()
	for _, ent in ipairs(KH2Sora.BossAll()) do
		if not (ent.IsDormant and ent:IsDormant()) then
			stand(ent)
			engineShadow(ent)
		end
	end
	for i = #late, 1, -1 do late[i] = nil end
	for _, ent in ipairs(KH2Sora.BossList(true)) do
		if not (ent.IsDormant and ent:IsDormant()) and ent:GetMHide() ~= 1 then stand(ent) end
	end
end)
hook.Add("PostRender", "kh2sora_boss_place", function()
	local fr = FrameNumber and FrameNumber() or 0
	for ent, m in pairs(moved) do
		if IsValid(ent) and m.frame == fr then ent:SetPos(m.pos); ent:SetAngles(m.ang) end
		moved[ent] = nil
	end
end)

local haveCache = {}
local function have(m)
	local v = haveCache[m]
	if v == nil then
		v = type(m) == "string" and m ~= "" and file.Exists(m, "GAME") or false
		haveCache[m] = v
	end
	return v
end

local gens = {} -- boss name -> { motions, motion_sets, scaleparts } | false (read once per map)
local genOf
function genOf(name)
	local g = gens[name]
	if g == nil then
		g = false
		if type(name) == "string" and name:match("^[%w_]+$") and KH2Sora.GenLoad then
			local base, hand = name:match("^(.+)_(%a+)$")
			local b = base and genOf(base) -- a weapon of his: in his table
			local t = b and b.ally and b.ally[hand] and {} or KH2Sora.GenLoad:read("kh2sora/gen/boss_" .. name .. ".lua", { mine = true, once = true })
			if b and b.ally and b.ally[hand] then
				local r, all = b.ally[hand], {}
				for id in pairs(r.el or {}) do all[#all + 1] = id end
				g = { motions = r.motions, motion_sets = {}, fx = { el = r.el or {}, script = all }, scaleparts = { models = { "boss/" .. name }, groups = {}, events = {} } }
			elseif type(t) == "table" and type(t.motions) == "table" then
				g = { motions = t.motions, motion_sets = t.motion_sets or {}, scaleparts = t.scaleparts, fx = t.fx, captures = t.captures, cmd = t.cmd, cams = t.cams, ally = t.ally, finish = t.finish, gameover = t.gameover, start = t.start }
			end
		end
		gens[name] = g
	end
	return g or nil
end

-- what his first spawn would read, before it (sh_bosswarm.lua): the bosses the server has (Global2 "kh2sora_boss_list"; none yet: nil), their tables and
-- models in this PC's build. A table that is not there is asked for again later (a build made meanwhile)
function KH2Sora.BossWarmSteps()
	local out = nil
	for name in GetGlobal2String("kh2sora_boss_list", ""):gmatch("([%w_]+)=") do
		out = out or {}
		out[#out + 1] = { "gen " .. name, function()
			local g = genOf(name)
			if not g then gens[name] = nil return end
			local l = { "models/kh2sora/boss/" .. name .. ".mdl" }
			for _, rel in ipairs(g.scaleparts and g.scaleparts.models or {}) do l[#l + 1] = "models/kh2sora/" .. rel .. ".mdl" end
			for hand in pairs(g.ally or {}) do l[#l + 1] = "models/kh2sora/boss/" .. name .. "_" .. tostring(hand) .. ".mdl" end
			local seen = {}
			for _, m in ipairs(l) do
				if not seen[m] and file.Exists(m, "GAME") then
					seen[m] = true
					out[#out + 1] = { m, function() util.PrecacheModel(m) end }
				end
			end
		end }
	end
	return out
end

local said = {} -- boss name -> true: its "BOSS no model" line was written (once per map)
local seqMiss = {}

local function seqOf(ent, name)
	local id = ent:LookupSequence(name)
	if id == nil or id < 0 then
		local k = tostring(ent:GetModel()) .. "|" .. name
		if not seqMiss[k] then seqMiss[k] = true; KH2Sora.Log("BOSS no sequence %s on %s", name, tostring(ent:GetModel())) end
		return nil
	end
	return id
end

-- plan 4 Task 3: the blend variant, else the plain sequence (an old build without the variants), said once per boss
-- model (key: his body's model; the second part is the same build)
local blendMiss = {}
local blendOdd = {} -- a blend with no baked fade of its own (not 8 / 16): said once per blend value
local function blendSeqOf(ent, r, key)
	local name = BossDraw.seq(r.slot, r.set, r.blend)
	local plain = BossDraw.seq(r.slot, r.set)
	if name ~= plain then
		local id = ent:LookupSequence(name)
		if id ~= nil and id >= 0 then
			if not BossDraw.exact(r.blend) and not blendOdd[r.blend] then
				blendOdd[r.blend] = true
				KH2Sora.Log("BOSS blend %s drawn as %s (the nearer baked fade)", tostring(r.blend), name)
			end
			return id, name
		end
		local k = key or tostring(ent:GetModel())
		if not blendMiss[k] then
			blendMiss[k] = true
			KH2Sora.Log("BOSS no blend sequences on %s (%s): plain %s, no cross-fade", tostring(ent:GetModel()), name, plain)
		end
	end
	return seqOf(ent, plain), plain
end

-- ------------------------------------------------------------------ see-through
-- KH2 multiplies the fade into the alpha of all he is drawn with, and into his shadow's (EXE: obj+0x8B3, obj+0x8E8). His nearest side alone first
-- (depth), then that with its alpha: nothing inside him shows through. a >= 1: as ever; 0: nothing. open = what comes after him goes over him, wherever it
-- is (no depth of his is left; what is inside him may show)
local function shape(a, one, two, open)
	if a <= 0 then return end
	if a < 1 then
		if open then render.OverrideDepthEnable(true, false) else
			render.OverrideColorWriteEnable(true, false)
			one:DrawModel()
			if two then two:DrawModel() end
			render.OverrideColorWriteEnable(false, false)
		end
		render.SetBlend(a)
	end
	one:DrawModel()
	if two then two:DrawModel() end
	if a < 1 then
		render.SetBlend(1)
		if open then render.OverrideDepthEnable(false, false) end
	end
end
-- half seen in front of the wall of fire he comes after it, or his depth would cut the flames behind him out: cl_bosswall.lua asks once the walls are drawn
function KH2Sora.BossFaded()
	for i = #late, 1, -1 do
		local l = late[i]
		late[i] = nil
		if IsValid(l[2]) and (not l[3] or IsValid(l[3])) then shape(l[1], l[2], l[3]) end
	end
end
local function shapeAt(ent, whole, one, two)
	local a = whole and 1 or KH2Sora.BossAlpha(ent)
	local wall = a > 0 and a < 1 and KH2Sora.BossWallBehind and KH2Sora.BossWallBehind(ent, (KH2Sora.BossPlace(ent)))
	if wall then late[#late + 1] = { a, one, two or nil }
	else shape(a, one, two, wall == false) end -- (past it: its outer flames stand behind him, seen live: his depth cut them out)
end

-- ------------------------------------------------------------------ stand-in
local function drawStandIn(ent, st, what, whole)
	local stock = StandIn.pick(cvStand and cvStand:GetString() or "", have)
	local name = ent:GetBossName() or "?"
	if not said[name] then
		said[name] = true
		KH2Sora.Log("BOSS no model %s on this PC: stand-in %s", what or tostring(ent:GetModel()), stock)
	end
	ent:DrawShadow(false)
	local c = st.stand
	if not (IsValid(c) and st.standModel == stock) then
		if IsValid(c) then c:Remove() end
		c = ClientsideModel(stock, RENDERGROUP_OPAQUE)
		if not IsValid(c) then return end
		c:SetNoDraw(true)
		st.stand, st.standModel, st.standSeq = c, stock, nil
	end
	-- his speed from his drawn place (the entity has no velocity of its own: the server sets its place)
	local t = now()
	local pos, yaw = stand(ent)
	local v = 0
	if st.lastPos and t > st.lastT then
		local d = pos - st.lastPos
		v = math.sqrt(d.x * d.x + d.y * d.y) / (t - st.lastT)
	end
	if not st.lastT or t > st.lastT then st.lastPos, st.lastT = pos, t end
	local seq, rate = StandIn.seq({ speed_u = v, on_ground = true })
	seq, rate = seq or StandIn.IDLE, rate or 1
	if st.standSeq ~= seq then
		local id = c:LookupSequence(seq)
		if id == nil or id < 0 then id = c:LookupSequence(StandIn.IDLE) end
		st.standSeq, st.standId, st.standT0 = seq, id or 0, t
		c:ResetSequence(st.standId)
	end
	local dur = c:SequenceDuration(st.standId)
	if dur and dur > 0 then c:SetCycle(((t - st.standT0) * rate / dur) % 1) end
	c:SetPos(pos)
	c:SetAngles(Angle(0, yaw, 0))
	c:SetupBones()
	shapeAt(ent, whole, c)
end

-- ------------------------------------------------------------------ his own model
local function second(ent, st, sp)
	local rel = sp and sp.models and sp.models[2]
	if not rel then return nil end
	local path = "models/kh2sora/" .. rel .. ".mdl"
	if not have(path) then return nil end
	local c = st.second
	if IsValid(c) and c.kh2sora_boss_parent == ent then return c end
	c = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(c) then return nil end
	c:SetNoDraw(true)
	c:SetParent(ent)
	c:AddEffects(EF_BONEMERGE)
	c.kh2sora_boss_parent = ent
	st.second = c
	return c
end

-- bone name -> { model, bone id } (his body first, else the second part), made when the second part is
local function target(st, ent, c, b)
	st.bones = st.bones or {}
	local t = st.bones[b]
	if t == nil then
		t = false
		local id = ent:LookupBone(b)
		if id and id >= 0 then t = { ent, id }
		elseif c then
			id = c:LookupBone(b)
			if id and id >= 0 then t = { c, id } end
		end
		st.bones[b] = t
	end
	return t or nil
end

local function pose(ent, st, g)
	local slot, set, start, f0, speed = ent:GetMSlot(), ent:GetMSet(), ent:GetMStart(), ent:GetMF0(), ent:GetMSpeed()
	local blend, hide = ent.GetMBlend and ent:GetMBlend() or 0, ent.GetMHide and ent:GetMHide() or 0 -- plan 4 Task 3: MBlend
	if not start or start == 0 then return nil end -- no record yet
	-- the records seen, oldest first (at most RECS): several can arrive before the drawn time reaches the first one's
	-- start (fix round 1), so each one applies from its own start
	st.recs = st.recs or {}
	local q = st.recs
	local cur = q[#q]
	if not cur or cur.slot ~= slot or cur.set ~= set or cur.start ~= start or cur.f0 ~= f0 or cur.speed ~= speed or cur.blend ~= blend or cur.hide ~= hide then
		q[#q + 1] = { slot = slot, set = set, start = start, f0 = f0, speed = speed, blend = blend, hide = hide,
			from = BossClock.snap(st.h, start) } -- on his places' own time (the float of the net is up to 2 ms off)
		if #q > RECS then table.remove(q, 1) end
	end
	local t = drawnTime()
	local p, yaw = stand(ent)
	if debug() then -- plan 3 Task 7: the sync probe (tools/actor_sync.py; the server's side: sv_boss.lua)
		local last = st.probe
		if last then
			local mk = Clock.mark(last.t, t, PROBE_STEP)
			if mk then
				local at = placeAt(ent, mk) -- (his place at the mark itself, as the server's line)
				local line = BossDraw.probe("cl", ent:EntIndex(), g, Clock.pick_list(q, mk), mk, at.x, at.y, at.z)
				if line then KH2Sora.Log("%s", line) end
			end
		end
		st.probe = { t = t, x = p.x, y = p.y, z = p.z }
		-- fix round 1: a drawn step over STEP_LOG u (one line of the whole warp = a snap; several = a slide)
		local d = last and math.sqrt((p.x - last.x) ^ 2 + (p.y - last.y) ^ 2 + (p.z - last.z) ^ 2) or 0
		if d > STEP_LOG then KH2Sora.Log("BOSS drawstep d=%d t=%.3f", math.floor(d + 0.5), t) end
		-- plan 4 Task 8: a drawn facing step over BossDraw.YAW_SNAP (one line of the whole snap = a snap; several = a spin)
		local dy = st.lastYaw and math.abs(BossDraw.yaw_delta(st.lastYaw, yaw)) or 0
		if dy > BossDraw.YAW_SNAP then KH2Sora.Log("BOSS drawturn d=%d t=%.3f", math.floor(dy + 0.5), t) end
		st.lastYaw = yaw
	end
	while #q > 1 and q[2].from <= t do table.remove(q, 1) end -- the ones the drawn time has passed
	local r = q[1]
	local frame, m = BossDraw.frame(g, r, t)
	if not frame then return nil end
	return r, frame, m
end

local function drawModel(ent, st, g, whole)
	local sp = g.scaleparts
	if not st.bounded then
		st.bounded = true
		ent:SetRenderBounds(Vector(-BOUNDS, -BOUNDS, -BOUNDS), Vector(BOUNDS, BOUNDS, BOUNDS))
	end
	local c = second(ent, st, sp)
	local r, frame, m = pose(ent, st, g)
	if ent.kh2sora_ally and not (r and r.hide == 0) then return end -- (hidden, or nothing known yet)
	if r then
		local id, name = blendSeqOf(ent, r) -- plan 4 Task 3: the fade-in variant of a blended start (D-BOSS-17)
		if id then
			local cyc = m.len > 0 and frame / m.len or 0
			if ent:GetSequence() ~= id then ent:SetSequence(id) end
			ent:SetPlaybackRate(0)
			ent:SetCycle(cyc)
			if c then
				local id2 = blendSeqOf(c, r, tostring(ent:GetModel()))
				if id2 then
					if c:GetSequence() ~= id2 then c:SetSequence(id2) end
					c:SetPlaybackRate(0)
					c:SetCycle(cyc)
				end
			end
			-- parts KH2 scales to zero
			local parts = BossDraw.parts(sp, r.slot, r.set, frame, r.hide, st.parts)
			st.parts, st.groups = parts, sp and sp.groups -- plan 5 Task 5: BossBlade
			local main = sp and sp.models and sp.models[1]
			for gid, on in pairs(parts) do
				local grp = sp.groups[gid]
				local who = grp and (grp.model == main and ent or c) or nil
				if who then who:SetBodygroup(grp.bodygroup, on and 0 or 1) end
			end
			-- soft bone scale: this frame's factors; the bones scaled before and not now go back to 1
			st.scales, st.soft = st.scales or {}, st.soft or {}
			local soft = BossDraw.soft(sp, r.slot, r.set, frame, st.soft)
			local was, now = st.scaled or {}, st.scaledOld or {} -- (two tables in turn)
			for b in pairs(now) do now[b] = nil end
			for b, f in pairs(soft) do
				local tg = target(st, ent, c, b)
				if tg then
					local v = st.scales[b] -- (one Vector a bone, used again: the engine copies it)
					if v then v.x, v.y, v.z = f[1], f[2], f[3] else
						v = Vector(f[1], f[2], f[3])
						st.scales[b] = v
					end
					tg[1]:ManipulateBoneScale(tg[2], v)
					boneMoved(tg[1])
					now[b] = tg
				end
			end
			for b, tg in pairs(was) do
				if not now[b] and IsValid(tg[1]) then tg[1]:ManipulateBoneScale(tg[2], ONE) end
			end
			st.scaled, st.scaledOld = now, was
			if debug() and RealTime() >= (st.logAt or 0) then
				st.logAt = RealTime() + 1
				local ps = {}
				for gid, on in pairs(parts) do ps[#ps + 1] = gid .. ":" .. (on and 1 or 0) end
				local n = 0
				for _ in pairs(now) do n = n + 1 end
				KH2Sora.Log("BOSS draw ent=%d seq=%s frame=%.1f parts=%s soft=%d", ent.EntIndex and ent:EntIndex() or 0, name,
					frame, table.concat(ps, ","), n)
			end
		end
	end
	-- the bones may be set up already (a shadow, another view) with the last frame's pose: again, both parts
	ent:InvalidateBoneCache()
	ent:SetupBones() -- (unseen too: his effects hang on them)
	if c then c:InvalidateBoneCache() end
	shapeAt(ent, whole, ent, c)
	st.drawnAt = FrameNumber and FrameNumber() or nil -- plan 5 Task 5: BossBlade
	st.drawnPlace = KH2Sora.BossPlace(ent) -- where these bones stand (BossContact)
	local bl = cvBones:GetString()
	if bl ~= "" and r and RealTime() >= (st.boneAt or 0) then
		st.boneAt = RealTime() + 0.25
		local function one(m, id, tag)
			local mx = m:GetBoneMatrix(id)
			local sc = mx and mx:GetScale() or Vector(0, 0, 0)
			local mp = m:GetManipulateBoneScale(id)
			KH2Sora.Log("BOSS bone %s %s%s seq=%s frame=%.1f mat=%.4f,%.4f,%.4f manip=%.4f,%.4f,%.4f", tostring(m:GetModel()),
				tostring(m:GetBoneName(id)), tag, BossDraw.seq(r.slot, r.set, r.blend), frame or -1, sc.x, sc.y, sc.z, mp.x, mp.y, mp.z)
		end
		for name in bl:gmatch("[^,%s]+") do
			for _, m in ipairs({ ent, c }) do
				local id = IsValid(m) and m:LookupBone(name)
				if id then
					one(m, id, "")
					for _, k in ipairs(m:GetChildBones(id) or {}) do one(m, k, " child of " .. name) end
				end
			end
		end
	end
end

-- ------------------------------------------------------------------ API
-- what he is drawn as: "own", his gen table | "stock" (the test boss) | "standin", what is missing (nil = the model)
local function look(ent)
	local mdl = ent:GetModel()
	if not have(mdl) then return "standin" end
	if mdl:sub(1, 15) ~= "models/kh2sora/" then return "stock" end
	local name = ent:GetBossName()
	local g = genOf(name)
	if not g then return "standin", "data (gen/boss_" .. tostring(name) .. ".lua, his motions)" end
	return "own", g
end

-- the kill feed writes "#" and the attacker's class: that word is his name while he is here (one fight per server); the names are the server's list
local fed, fedBare
local function feedName(name)
	if fed == name or name == "" or not language then return end
	local label = (";" .. GetGlobal2String("kh2sora_boss_list", "")):match(";" .. name .. "=([^;]*)")
	if label then fed = name elseif fedBare == name then return end -- (the server's list is not here yet: his bare name once, and asked again)
	fedBare = name
	language.Add("kh2sora_boss", label or name)
end

function KH2Sora.BossDraw(ent, whole) -- whole: his full shape whatever his fade (cl_arena.lua: for his shadow)
	local st = stateOf(ent)
	st.seen = true
	if not (ent.kh2sora_ally or ent.kh2sora_mob) then feedName(ent:GetBossName()) end
	local as, x = look(ent)
	if as == "stock" then
		stand(ent)
		return shapeAt(ent, whole, ent)
	end
	if ent.kh2sora_ally and as ~= "own" then return end -- a build without them: nothing there
	if as == "standin" then return drawStandIn(ent, st, x, whole) end
	return drawModel(ent, st, x, whole)
end

-- plan 5 Task 5 (header)
function KH2Sora.BossDrawn(ent)
	if (ent:GetBossName() or "") == "" or (ent:GetModel() or "") == "" then return false, "wait" end
	local as = look(ent)
	if as == "own" then return true end
	return false, as
end
KH2Sora.BossDrawnTime = drawnTime
function KH2Sora.BossFxTable(name)
	local g = genOf(name)
	if g then return g.fx, g end
end
function KH2Sora.BossPlace(ent, at)
	local t = drawnTime()
	if at and at < t then t = math.min(t, BossClock.snap(history(ent), at)) end
	return placeAt(ent, t)
end
function KH2Sora.BossHpDrawn(ent)
	local h, t = history(ent), drawnTime()
	for i = #h, 1, -1 do
		if h[i].hp and (h[i].t <= t or i == 1) then return h[i].hp end
	end
	return ent:GetBossHp()
end
-- his lock-on part (core/actor.lua) where he is drawn now, for what aims at it on the screen (the lock camera, the target mark, a gun's pose
-- and aim, homing shots and spells). nil: not a boss drawn here (they take the entity's)
function KH2Sora.BossCenter(ent)
	if ent.kh2sora_orb then -- one of his Shadow Flare orbs: where its light is drawn (cl_bossfx.lua)
		return KH2Sora.BossFxAt and KH2Sora.BossFxAt(ent:GetBoss(), ent:GetFx()) or ent:GetNetworkOrigin()
	end
	if not (state[ent] and state[ent].seen) then return nil end
	return Actor.point_at(ent, (KH2Sora.BossPlace(ent)))
end
function KH2Sora.BossBone(ent, name)
	local st = state[ent]
	if not st then return nil end
	local c = IsValid(st.second) and st.second or nil
	if st.boneOf ~= c then st.boneOf, st.bones = c, nil end -- another second part than at the last lookup: all again
	local t = target(st, ent, c, name)
	return t and t[1]:GetBoneMatrix(t[2]) or nil
end

-- his lock-on part on its own bone as he is drawn (DATA row 2), else BossCenter: the prompt of a reaction command (cl_bosshud.lua)
function KH2Sora.BossMarkPos(ent)
	local t, m = Actor.target(ent), nil
	if t.bone and KH2Sora.FX and KH2Sora.FX.bone_basis then m = KH2Sora.BossBone(ent, t.bone) end
	if not m then return KH2Sora.BossCenter(ent) end
	local p = BossRibbon.point({ x = t.x, y = 0, z = 0 }, m:GetTranslation(), KH2Sora.FX.bone_basis(m, false))
	return Vector(p.x, p.y, p.z)
end

-- the balls he is hit on as drawn last, for a target of core/shots.lua hits (sv_boss.lua has the server's own, which decide): t.balls | none. -> t
function KH2Sora.BossTarget(t, kh)
	local st, rows, l = state[t.ent], Actor.hurt(t.ent), {}
	if not (rows and st and st.drawnAt and FrameNumber() - st.drawnAt <= 2 and KH2Sora.FX and KH2Sora.FX.bone_basis) then return t end
	for _, b in ipairs(rows) do
		local m = KH2Sora.BossBone(t.ent, b.bone)
		if m then
			l[#l + 1] = { pos = kh(BossRibbon.point({ x = b.x, y = b.y or 0, z = 0 }, m:GetTranslation(), KH2Sora.FX.bone_basis(m, false))), r = b.r or rows.r }
		end
	end
	if l[1] then t.balls = l end
	return t
end

function KH2Sora.BossCmdRow(ent, cmd) -- his command's row in this PC's build (gen cmd: DATA 03system) | nil
	local g = ent and ent.GetBossName and genOf(ent:GetBossName())
	return g and g.cmd and g.cmd[cmd] or nil
end
function KH2Sora.BossGameover(name) -- cl_soradown.lua: the camera of a beaten Sora in this PC's build | nil
	local g = genOf(name)
	return g and g.gameover and g.gameover.shots and g.gameover or nil
end

-- where a hit's spark goes (EXE): on the ball of his body that was hit, on the blade's side, no higher and no lower than the ball. rel =
-- the blade's ball from his place then (sv_combat.lua). ball = which one, the server says (D-BOSS-44). nil = not drawn
-- here just now, or no rows for him
function KH2Sora.BossContact(ent, rel, ball)
	local st, rows = state[ent], Actor.hurt(ent)
	if not (rows and st and st.drawnAt and FrameNumber() - st.drawnAt <= 2 and KH2Sora.FX and KH2Sora.FX.bone_basis) then return nil end
	local at = st.drawnPlace -- (the place of the bones asked below, not his newest: he may have slid or warped on since)
	local c, best, bd, wide = Vector(at.x + rel.x, at.y + rel.y, at.z + rel.z), nil, nil, nil
	-- the ball the server says; the nearest when it does not know (an old build there) or that bone is not here
	local one = rows[ball or 0] and KH2Sora.BossBone(ent, rows[ball].bone) and rows[ball]
	for _, b in ipairs(one and { one } or rows) do
		local m = KH2Sora.BossBone(ent, b.bone)
		if m then
			local p = BossRibbon.point({ x = b.x, y = b.y or 0, z = 0 }, m:GetTranslation(), KH2Sora.FX.bone_basis(m, false))
			local d = (p.x - c.x) ^ 2 + (p.y - c.y) ^ 2 + (p.z - c.z) ^ 2
			if not bd or d < bd then best, bd, wide = p, d, b.r or rows.r end
		end
	end
	if not best then return nil end
	local r = Units.khcm_to_u(wide)
	local q = Blade.contact(c, { x = best.x - r, y = best.y - r, z = best.z - r }, { x = best.x + r, y = best.y + r, z = best.z + r }, at)
	return Vector(q.x, q.y, q.z)
end

function KH2Sora.BossBlade(ent, name)
	local st = state[ent]
	if not st or st.drawnAt ~= FrameNumber() then return nil end
	local n = tonumber(name:sub(2))
	for gid, on in pairs(st.parts or {}) do
		if not on then
			for _, b in ipairs(st.groups[gid].bones or {}) do if b == n then return nil end end
		end
	end
	return KH2Sora.BossBone(ent, name)
end
function KH2Sora.BossCut(ent) return BossClock.cut(history(ent), drawnTime()) end

function KH2Sora.BossDrawGone(ent)
	if KH2Sora.BossSndDrop then KH2Sora.BossSndDrop(ent) end -- plan 5 Task 7: his voice and sounds
	if KH2Sora.BossFxDrop then KH2Sora.BossFxDrop(ent) end -- plan 5 Task 5: his effects go with him
	local st = state[ent]
	if not st then return end
	if IsValid(st.second) then st.second:Remove() end
	if IsValid(st.stand) then st.stand:Remove() end
	state[ent], moved[ent] = nil, nil
end

-- ------------------------------------------------------------------ the fighter he holds, on his clock
-- sv_boss.lua puts the fighter in his place in the tick of the capture's KH2 frame, but the boss is drawn there a little later (the drawn
-- time). So every client shows the hold from that frame's drawn time on, and its end the same way (header, BossHold)
local held = setmetatable({}, { __mode = "k" }) -- player -> { { on, key, slot, seq, len, t0, boss, root, at, yaw, atv, yawv, watch } | { on, key = "" } .. } oldest first
local function newestOf(b)
	local h = IsValid(b) and history(b)
	return h and h[1] and h[#h].t or now()
end
-- u/s, s (ours). A held one's fastest way: Axel's script asks for 12 cm a GFR, Roxas' Reversal for 41.5 in its first (50 x 0.83), so 60 is no way any more. The 75 cm by which
-- Reversal begins (KH2's push of two bodies on one spot) are one 60 Hz picture in KH2, in the very frame its hold begins: a cut here too, as between any two holds. A tick is
-- one or a few KH2 frames
local HOLD_SPEED, HOLD_GAP = Units.khcm_to_u(60) * 60, 5 / 60
local FLY_SPEED = Units.khcm_to_u(120) * 60 -- (Rising Sun: its script asks for 80 cm a GFR in the last dive, DATA M_EX760.bdx, and a tick is not always the same length)
-- who holds this player, or fights him: his boss (NW2Entity kh2sora_boss), else the ordinary enemy whose hold he is in (kh2sora_mob; sv_mobrc.lua) | nil
function KH2Sora.BossHolder(ply)
	local b = ply:GetNW2Entity("kh2sora_boss")
	if not IsValid(b) then b = ply:GetNW2Entity("kh2sora_mob") end
	return IsValid(b) and b or nil
end
function KH2Sora.BossHold(ply)
	local slot, q = ply:GetNW2Int("kh2sora_cap", 0), held[ply]
	if not q and slot <= 0 then return nil end
	if not ply:Alive() then held[ply] = nil; return nil end
	if not q then q = {}; held[ply] = q end
	local last, t = q[#q], drawnTime()
	local on = ply:GetNW2Float("kh2sora_capon", 0)
	if slot > 0 then
		local seq, t0, len = ply:GetNW2String("kh2sora_capseq", ""), ply:GetNW2Float("kh2sora_capt", 0), ply:GetNW2Int("kh2sora_caplen", 0)
		local key = slot .. ":" .. t0
		-- (the server sets the values one after the other: a new one only when they fit together)
		if (not last or last.key ~= key) and t0 > 0 and len > 0 and seq:match("_cap(%d+)$") == tostring(slot) then
			local b = KH2Sora.BossHolder(ply)
			last = { on = IsValid(b) and BossClock.snap(history(b), on) or on, key = key, slot = slot, seq = seq, len = len, t0 = t0 }
			q[#q + 1] = last
		end
		if last and last.key == key and not last.boss then -- (also later: the boss himself may come after the hold's values)
			local b = KH2Sora.BossHolder(ply)
			local g = b and b.GetBossName and genOf(b:GetBossName())
			local cap = g and g.captures and g.captures[slot]
			last.boss, last.root = b, cap and cap.root or nil
		end
		local at, yaw = ply:GetNW2Vector("kh2sora_capat", nil), ply:GetNW2Float("kh2sora_capyaw", nil)
		if at and at.z < -5e5 then at = nil end -- (cleared at the end of a hold: the new one's is not here yet)
		if last and last.key == key and at and (last.atv ~= at or last.yawv ~= yaw) then -- moved or turned while held: from the newest frame on
			last.moves = last.moves or {}
			last.moves[#last.moves + 1] = { t = last.atv and newestOf(last.boss) or last.on, at = at, yaw = yaw }
			last.atv, last.yawv = at, yaw
		end
		-- his script's camera_watch belongs to the hold (BossWatch): kept with it, as the server takes the value back before the end is drawn
		local w = ply:GetNW2Float("kh2sora_watch", 0)
		if last and last.key == key and w > 0 and w >= on then last.watch = w end -- (older: the last hold's)
	elseif last and last.key ~= "" then
		q[#q + 1] = { on = on, key = "" }
	end
	while q[2] and q[2].on <= t do table.remove(q, 1) end
	local h = q[1]
	if not h then return nil end
	if h.key == "" then held[ply] = nil; return nil end
	if h.on > t and h.on < t + 1 then return nil, true end -- (a time far ahead is no time of his)
	while h.moves and h.moves[1] and h.moves[1].t <= t do local m = table.remove(h.moves, 1); h.at, h.stood, h.stoodt, h.yaw, h.faced = m.at, m.at, m.t, m.yaw, m.yaw end
	-- the script makes him go (Data Axel plan Task 7b): the way between two ticks' places; only when the server says that he walks, and not farther than a held one goes in that time: else he was put there, a cut
	local a, m = h.stood, h.moves and h.moves[1]
	local goes = ply:GetNW2Int("kh2sora_capwalk", 0)
	if a and m and goes > 0 then
		local dt = m.t - h.stoodt
		if dt > 0 and dt < HOLD_GAP and a:DistToSqr(m.at) <= ((goes == 2 and FLY_SPEED or HOLD_SPEED) * dt) ^ 2 then
			local k = (t - h.stoodt) / dt
			h.at = a + (m.at - a) * k
			if h.faced and m.yaw then h.yaw = h.faced + BossDraw.yaw_delta(h.faced, m.yaw) * k end
		end
	end
	return h
end

-- ------------------------------------------------------------------ finish A (plan 3 Task 6)
local BLUR_ADD, BLUR_DRAW, BLUR_DELAY = 0.25, 0.9, 0 -- DrawMotionBlur (GUESS: KH2's trail strength not read)
local WhiteFade = include("kh2sora/core/whitefade.lua")
local fin -- { t0 (the scene's start, server time), song, name, boss, ent, seen (the server holds him), off = { g, a } (broken off) } while this fighter's finish scene runs, on his body's drawn time
local function finGfr() return (drawnTime() - fin.t0) * 60 + 1e-3 end
local function finState()
	if not fin or finGfr() < 0 then return nil end
	if fin.name then -- the scene begins on this screen
		local key = KH2Sora.Sound and KH2Sora.Sound.play_ui and KH2Sora.Sound.play_ui(BossFinish.SOUND) or nil
		local fx = KH2Sora.BossFxTable(fin.name)
		local g = genOf(fin.name)
		KH2Sora.Log("BOSS finish screen sound=%s burst=%s cams=%s", tostring(key or "none"), fx and fx.el and fx.el[0] and "0" or "none",
			g and g.finish and g.finish[2] and "2" or "none")
		fin.name = nil
	end
	local g = finGfr()
	local s = BossFinish.screen(g)
	local me = LocalPlayer()
	local held = IsValid(me) and me:GetNW2Float("kh2sora_finish", 0) ~= 0
	if held then fin.seen = true
	elseif fin.seen and not fin.off and g < BossFinish.END then fin.off = { g = g, a = s.white } end
	if fin.off then
		s = { flash = 0, blur = false, off = true, white = WhiteFade.cut(fin.off.a, g - fin.off.g, BossFinish.BACK) }
		s.done = s.white == nil
	end
	if s.done then fin = nil; return nil end
	return s, g
end
if net and net.Receive then
	net.Receive("kh2sora_boss_finish", function()
		local idx, t0 = net.ReadUInt(16), net.ReadFloat()
		local n = net.ReadUInt(8)
		local me = LocalPlayer()
		local mine = IsValid(me) and me:UserID() or nil
		local fighter = false
		for _ = 1, n do if net.ReadUInt(32) == mine then fighter = true end end
		if not fighter then return end -- a watcher: his body only (the entity)
		local ent = Entity and Entity(idx)
		local name = IsValid(ent) and ent.GetBossName and ent:GetBossName() or ""
		fin = { t0 = t0, song = BossGen.SONGS[name], name = name, boss = name, ent = ent }
	end)
end
function KH2Sora.BossFinishWaits() return fin ~= nil and finGfr() < 0 end -- the last blow is not drawn yet
function KH2Sora.BossFinishSong()
	if finState() or fin then return fin.song end -- (also in the moment before the scene is drawn)
end
hook.Add("RenderScreenspaceEffects", "kh2sora_bossfinish", function()
	local s = finState()
	if s and s.blur and DrawMotionBlur then DrawMotionBlur(BLUR_ADD, BLUR_DRAW, BLUR_DELAY) end
end)
-- D-BOSS-74: KH2 stops and slows every effect with the scene (EXE). His: core/bossfxplay.lua. Sora's (cl_fx.lua): on the
-- screen of a fighter who is in it all of them, on any other only those of the players in it
local fxAt, inScene = nil, {}
hook.Add("Think", "kh2sora_bossfinish", function()
	local t = CurTime()
	local dt = t - (fxAt or t)
	fxAt = t
	if dt <= 0 or not (KH2Sora.FxHold and KH2Sora.BossScene) then return end
	local lag, me = nil, LocalPlayer()
	for _, p in ipairs(player.GetAll()) do
		local g = KH2Sora.BossScene(p)
		inScene[p] = g and true or nil
		if g then lag = BossFinish.lag(g, dt) end
	end
	if not lag or lag <= 0 then return end
	KH2Sora.FxHold(function(i)
		return inScene[me] or i.owner ~= nil and inScene[i.owner] or i.follow ~= nil and inScene[i.follow] or false
	end, lag)
end)
if KH2Sora.WhiteAdd then
	KH2Sora.WhiteAdd("bossfinish", function()
		local s = finState()
		return s and math.max(s.flash, s.white) or nil
	end)
end

-- Live-test camera (plan 3 Task 7; debug only, client, default 0; needs the host's kh2sora_debug_tools 1, fix wave B7):
-- kh2sora_debug_boss_view 1 = a view on the nearest
-- boss: kh2sora_debug_boss_view_dist u from his feet at kh2sora_debug_boss_view_yaw deg from his facing (0 = in front),
-- kh2sora_debug_boss_view_up u up, looking at his centre (50 u up, ours). The KH2 camera steps aside (cl_camera.lua asks
-- KH2Sora.BossViewOn), so screenshots show him whatever the local Sora does.
-- plan 4 Task 8 (blend-turn.md Fix 3a): kh2sora_debug_boss_view_fixed 1 = the camera's yaw fixed in the world
-- (kh2sora_debug_boss_view_yaw is then a world yaw), so his turns show as turns (with 0 the world swings round him);
-- 2 = kh2sora_debug_boss_view_dist u behind the local Sora (on the line from him through Sora), looking at him.
local cvBView = CreateClientConVar("kh2sora_debug_boss_view", "0", false, false, "1 = test camera on the nearest boss", 0, 1)
local cvBDist = CreateClientConVar("kh2sora_debug_boss_view_dist", "300", false, false, "boss test camera distance (u)")
local cvBYaw = CreateClientConVar("kh2sora_debug_boss_view_yaw", "0", false, false, "boss test camera yaw from his facing")
local cvBUp = CreateClientConVar("kh2sora_debug_boss_view_up", "40", false, false, "boss test camera height (u)")
local cvBFixed = CreateClientConVar("kh2sora_debug_boss_view_fixed", "0", false, false,
	"boss test camera: 0 = yaw from his facing, 1 = yaw fixed in the world, 2 = behind the local Sora", 0, 2)
local VIEW_CENTRE = 50 -- u above his feet (ours)
local function viewBoss()
	if not cvBView:GetBool() then return nil end
	local tools = GetConVar("kh2sora_debug_tools") -- boss fix wave B7: test only, gated like the dbg commands (cl_gunpose.lua)
	if not (tools and tools:GetBool()) then return nil end
	local me, best, bd = LocalPlayer(), nil, math.huge
	local at = IsValid(me) and me:GetPos() or Vector(0, 0, 0)
	for _, e in ipairs(ents.FindByClass("kh2sora_boss")) do
		if IsValid(e) then
			local d = KH2Sora.BossPlace(e):DistToSqr(at)
			if d < bd then best, bd = e, d end
		end
	end
	return best
end
-- plan 4 Task 7b (D-BOSS-21): held in his capture (KH2Sora.BossHold: from the frame both are drawn there) = KH2's
-- clash / take-back / The End camera (obj_camera_start "00" / "80" / "10": a camera motion in his files, EXE:
-- bossodd work, below). A build made before them, GUESS framing: BossCmd.hold_view (from the held fighter's side of the pair, looking at their
-- middle), pulled in front of a wall; the KH2 camera steps aside (KH2Sora.BossViewOn). Ends with the hold.
-- One line per hold: "kh2sora: BOSS holdview cam=<name|none> (GUESS framing)".
-- bossodd work: a build with his camera motions (gen cams, core/evcam.lua) plays those: from the KH2 frame the script started one on this
-- player (sv_boss.lua NW2 kh2sora_cam), on the drawn time, to its own end or the script's cancel, also after he is let go (with the KH2 camera
-- off, first person: only while he is held, D-BOSS-39). Then
-- KH2Sora.BossCamLast() -> { eye, look, roll, fov, ease } once: cl_camera.lua goes on from there. In front of a wall: along the line
-- from his chest there. No room (his chest is in something): the KH2 camera. "BOSS camera <name> play|end|cancel".
local EvCam = include("kh2sora/core/evcam.lua")
assert(EvCam, "kh2sora: core/evcam.lua did not load")
-- D-BOSS-111: a scene's own camera is held by the wall for the camera in his room too, on the way from what it looks at (EXE), when
-- its file has record 0x46 (EXE, read before the scene's first frame: EXE). DATA: both files of his defeat, the fight's start, a
-- beaten Sora. KH2Sora.BossRoomEye(boss, look, eye) -> eye    boss = his entity | his name (the one here); a room without such a wall: eye
local Ring = include("kh2sora/core/ring.lua")
function KH2Sora.BossRoomEye(boss, look, eye)
	if type(boss) == "string" then
		local name = boss
		boss = nil
		for _, e in ipairs(KH2Sora.BossList()) do if e:GetBossName() == name then boss = e end end
	end
	local cm = IsValid(boss) and boss.GetBossName and BossGen.CAMERA[boss:GetBossName() or ""]
	if not cm then return eye end
	local x, y = Ring.of(boss)
	if not x then return eye end
	local ring = Ring.wear({ x = x, y = y, ent = boss }) -- (Sephiroth's room is not round: its line for the camera comes with his edge)
	local ex, ey, ez
	if ring.cams then ex, ey, ez = Ring.eye_in(ring, ring.cams, 1, look.x, look.y, look.z, eye.x, eye.y, eye.z)
	else ex, ey, ez = Ring.eye(ring, Units.khcm_to_u(cm), look.x, look.y, look.z, eye.x, eye.y, eye.z) end
	return ex and Vector(ex, ey, ez) or eye
end
local CHEST = Units.khcm_to_u(85) -- up (EXE case 0x4001: a player's middle, DATA P_EX100 row 1)
local WALL_GAP = 4 -- u (ours)
local ec = { t0 = 0 } -- { t0, name, def, at, yaw, held, last, done }
local function camTold(me) return BossCmd.cam_read(me:GetNW2String("kh2sora_cam", "")) end
local function camOf()
	local me = LocalPlayer()
	if not IsValid(me) or not me:Alive() then return nil end
	local b = KH2Sora.BossHolder(me)
	if not (b and b.GetBossName) then ec.done, ec.last = true, nil; return nil end
	local g, t = genOf(b:GetBossName()), drawnTime()
	local cams = g and g.cams
	if not cams then return nil end
	local c = camTold(me)
	local t0 = c and c.t or 0
	if t0 > ec.t0 and t0 <= t then -- (one that waits for its drawn moment leaves the one before on)
		ec = { t0 = t0, name = c.name, def = cams[c.name], at = Vector(c.x, c.y, c.z), yaw = c.yaw }
		if ec.def and not EvCam.over(ec.def, (t - t0) * 60) then KH2Sora.Log("BOSS camera %s play", ec.name) else ec.done = true end
	end
	return cams, c
end
local function camView()
	local cams, c = camOf()
	if not cams or ec.done then return nil end
	local t = drawnTime()
	local me, g = LocalPlayer(), (t - ec.t0) * 60
	local cancel = c ~= nil and c.t == ec.t0 and c.cancel > ec.t0 and c.cancel <= t
	if cancel or EvCam.over(ec.def, g) then
		ec.done = true
		KH2Sora.Log("BOSS camera %s %s", ec.name, cancel and "cancel" or "end")
		if ec.last and cancel then ec.last.ease = c.ease end
		return nil
	end
	if KH2Sora.BossHold(me) then ec.held = true
	elseif not (KH2Sora.CameraOn and KH2Sora.CameraOn(me)) then -- first person (ours): with control his own view is back
		if ec.held then
			ec.done, ec.last = true, nil
			KH2Sora.Log("BOSS camera %s end (free, no KH2 camera)", ec.name)
		end
		return nil
	end
	local v = EvCam.view(ec.def, g, ec.at, ec.yaw, true)
	local eye, look = Vector(v.eye.x, v.eye.y, v.eye.z), Vector(v.look.x, v.look.y, v.look.z)
	local ang = (look - eye):Angle()
	local from = Vector(ec.at.x, ec.at.y, ec.at.z + CHEST)
	local tr = util.TraceLine({ start = from, endpos = eye, mask = MASK_SOLID, filter = function(e) return not Actor.is(e) end })
	if tr.StartSolid then return nil end
	if tr.Hit then eye = tr.HitPos + tr.HitNormal * WALL_GAP end
	ang.r = v.roll
	ec.last = { eye = eye, look = look, roll = v.roll, fov = v.fov, ease = ec.def.ease }
	return { origin = eye, angles = ang, fov = v.fov, drawviewer = true }
end
function KH2Sora.BossCamLast()
	local l = ec.done and ec.last or nil
	ec.last = not ec.done and ec.last or nil
	return l
end
-- D-BOSS-70, the cameras of his defeat on this fighter's screen (gen finish = KH2's two events, core/bossfinish.lua cam / on): each shot goes with
-- the player (his feet; EXE kind 3) or with the boss (his death burst: bone 120, kind 4), turned as that one was turned when the
-- shot began. KH2 holds them in his room (BossRoomEye). The map's walls are ours: in front of one, along the line from the player's chest / the burst, decided when a shot
-- begins: less than SHOT_MIN of room or that point in something = the KH2 camera for the whole shot. First person: none.
local SHOT_MIN = 40 -- u (ours)
local SHOT_HULL = Vector(4, 4, 4)
local BURST_BONE, BURST_UP = "b120", Units.khcm_to_u(95) -- up: where that bone is about, for a frame he is not drawn in
local function through(e) -- (nobody living is a wall)
	if Actor.is(e) or e.IsPlayer and e:IsPlayer() then return false end
	return not (e.IsNPC and e:IsNPC())
end
local function finView()
	local s, g = finState()
	if not s or s.off then return nil end
	local me, gen = LocalPlayer(), genOf(fin.boss)
	local evs = gen and gen.finish
	local i, clock = BossFinish.cam(g)
	if not (i and evs and evs[1] and evs[2] and KH2Sora.CameraOn and KH2Sora.CameraOn(me)) then return nil end
	local who, since = BossFinish.on(evs[i].on, clock)
	if not who then return nil end
	local at, yaw, from
	if who == 1 then
		at, yaw = KH2Sora.DrawOrigin(me), KH2Sora.DrawYaw(me)
		from = at + Vector(0, 0, CHEST)
	else
		if not IsValid(fin.ent) then return nil end
		local m = KH2Sora.BossBone(fin.ent, BURST_BONE)
		at, yaw = KH2Sora.BossPlace(fin.ent)
		at = m and m:GetTranslation() or at + Vector(0, 0, BURST_UP)
		from = at
	end
	local key, first = i .. ":" .. since, false
	if fin.shot ~= key then fin.shot, fin.yaw, fin.none, first = key, yaw, false, true end
	if fin.none then return nil end
	local v = EvCam.view(evs[i], clock, at, fin.yaw)
	local eye, look = Vector(v.eye.x, v.eye.y, v.eye.z), Vector(v.look.x, v.look.y, v.look.z)
	local tr = util.TraceHull({ start = from, endpos = eye, mins = SHOT_HULL * -1, maxs = SHOT_HULL, mask = MASK_SOLID, filter = through })
	local open = not tr.StartSolid
	local room = open and (eye - from):Length() * (tr.Hit and tr.Fraction or 1) or 0
	if first and room < SHOT_MIN then
		fin.none = true
		KH2Sora.Log("BOSS finish camera %s: no room (%.0f u)", key, room)
	end
	if fin.none or not open then return nil end
	if tr.Hit then eye = tr.HitPos end
	eye = KH2Sora.BossRoomEye(fin.ent, look, eye)
	local ang = (look - eye):Angle()
	ang.r = v.roll
	return { origin = eye, angles = ang, fov = v.fov, drawviewer = true }
end
-- Data Axel plan Task 7: his script's camera_watch (EXE) and camera_reset (EXE) for this player (sv_boss.lua
-- NW2Float kh2sora_watch, kh2sora_camreset: server times). They have no picture of their own, the KH2 camera does them (cl_camera.lua).
-- KH2Sora.BossWatch() -> where it looks: his lock-on part as he is drawn (EXE), from the watch's drawn moment to the hold's or a later reset's | nil
function KH2Sora.BossWatch()
	local me = LocalPlayer()
	local h = IsValid(me) and KH2Sora.BossHold(me) or nil
	if not (h and h.watch and IsValid(h.boss)) then return nil end
	local t, reset = drawnTime(), me:GetNW2Float("kh2sora_camreset", 0)
	if t < h.watch or reset > h.watch and t >= reset then return nil end
	return Actor.point_drawn(h.boss)
end
-- KH2Sora.BossCamReset() -> true once for each. Asked only while the KH2 camera has the screen; it starts behind Sora anyway after any other
-- view, so one older than RESET_LATE is dropped
local RESET_LATE = 1 -- s (ours)
local resetDone = 0
function KH2Sora.BossCamReset()
	local me = LocalPlayer()
	local t = IsValid(me) and me:GetNW2Float("kh2sora_camreset", 0) or 0
	if t <= 0 or t == resetDone or drawnTime() < t then return false end
	resetDone = t
	return drawnTime() - t < RESET_LATE
end
-- the trail windows of the Keyblade in that hold's motion ("<boss>_cap<slot>"; gen captures[slot].key.trail) | nil
function KH2Sora.BossHoldTrail(seq)
	local name, slot = string.match(seq or "", "^(.+)_cap(%d+)$")
	local g = name and genOf(name)
	local c = g and g.captures and g.captures[tonumber(slot)]
	local l = c and c.key and c.key.trail
	return l and l[1] and l or nil
end
local holdLogged = 0
local function heldBoss()
	local me = LocalPlayer()
	local h = IsValid(me) and KH2Sora.BossHold(me) or nil
	if not h then holdLogged = 0; return nil end
	if not IsValid(h.boss) then return nil end
	return me, h.boss, h
end
local function heldView(fov)
	local v = KH2Sora.DownView and KH2Sora.DownView() or finView() or camView() -- (D-BOSS-81: he is beaten)
	if v then return v end
	local me, b, h = heldBoss()
	if not me then return nil end
	-- a hold with a watch in it is the KH2 camera's to its end, after a camera_reset too: the side view for a moment would make it start anew
	if h.watch and KH2Sora.CameraOn and KH2Sora.CameraOn(me) then return nil end
	local cams, c = camOf()
	if cams and c and cams[c.name] then return nil end -- his own camera is over (or has no room): the KH2 camera
	if cams and next(cams) == nil and KH2Sora.CameraOn and KH2Sora.CameraOn(me) then return nil end -- his file has no camera motion (Sephiroth's Block): the KH2 camera stays (FOOTAGE)
	local mp, bp = h.at or me:GetPos(), KH2Sora.BossPlace(b)
	local eye, look = BossCmd.hold_view({ x = mp.x, y = mp.y, z = mp.z }, { x = bp.x, y = bp.y, z = bp.z },
		me.GetYaw and me:GetYaw() or me:EyeAngles().y)
	local lv, ev = Vector(look.x, look.y, look.z), Vector(eye.x, eye.y, eye.z)
	local tr = KH2Sora.MapLine({ start = lv, endpos = ev })
	if tr.Hit then ev = tr.HitPos + tr.HitNormal * 4 end
	if holdLogged ~= h.t0 then
		holdLogged = h.t0
		local cam = me:GetNW2String("kh2sora_capcam", "")
		KH2Sora.Log("BOSS holdview cam=%s (GUESS framing)", cam ~= "" and cam or "none")
	end
	return { origin = ev, angles = (lv - ev):Angle(), fov = fov, drawviewer = true }
end
-- the white (sv_boss.lua NW2 kh2sora_capwo / _capwi, his KH2 frames' times: on the drawn time): drawn while the server has it on him (fix round 1: also after the
-- hold, The End's whitein comes ~20 frames after the release; the server clears an open one: out, the fight's end, or
-- WHITE_OPEN_MAX s after it once free)
local whiteSeen = {}
KH2Sora.BossWhite = 0 -- how white it is now, 0 .. 1 (cl_ownlines.lua)
hook.Add("HUDPaint", "kh2sora_boss_hold_white", function()
	KH2Sora.BossWhite = 0
	local me = LocalPlayer()
	if not IsValid(me) or not me.GetNW2Float then return end
	local wo, wi = me:GetNW2Float("kh2sora_capwo", 0), me:GetNW2Float("kh2sora_capwi", 0)
	if wo <= 0 and wi <= 0 then return end
	local t = drawnTime()
	wo, wi = BossCmd.white_seen(whiteSeen, t, wo, wi)
	local a = BossCmd.hold_white(t, wo, me:GetNW2Int("kh2sora_capwon", 0), wi, me:GetNW2Int("kh2sora_capwin", 0))
	KH2Sora.BossWhite = a
	local b = me:GetNW2Entity("kh2sora_boss")
	local over = IsValid(b) and b.GetBossName and BossGen.WHITE_OVER[b:GetBossName()] and KH2Sora.WhiteAdd
	if over then KH2Sora.WhiteAdd("bosshold", a > 0 and function() return KH2Sora.BossWhite end or nil) end -- over the HUD too
	if a > 0 and not over then
		surface.SetDrawColor(255, 255, 255, math.floor(a * 255 + 0.5))
		surface.DrawRect(0, 0, ScrW(), ScrH())
	end
end)
-- the fight's start (D-BOSS-32, core/bossintro.lua): on a fighter's own screen while the boss waits at the start.
-- cl_camera.lua's CalcView hands its own finished view to KH2Sora.BossIntroView and shows what comes back, so the KH2 camera
-- keeps running underneath and there is no second camera hook. KH2's own start scene (gen `start`, core/evcam.lua) when this client's build has it and
-- the server has put him on KH2's place for it (NW2String "kh2sora_intro"); else one shot of ours.
-- Start = NW2Float "kh2sora_introt" (sv_boss.lua: fighters only, one server time). kh2sora_boss_intro 0 = never.
-- One line per run: "kh2sora: BOSS intro on[ kh2]|end|noroom"; per shot of KH2's that has none: "kh2sora: BOSS intro shot <key>: no room (<part> of its way)".
local BossIntro = include("kh2sora/core/bossintro.lua")
assert(BossIntro, "kh2sora: core/bossintro.lua did not load")
local SCam = include("kh2sora/core/shouldercam.lua") -- its mix: the short way round
local cvIntro = CreateClientConVar("kh2sora_boss_intro", "1", true, false,
	"1 = KH2's camera shots at the start of a boss fight, 0 = your own camera all the time", 0, 1)
-- start, g: KH2's scene that has the screen now and the KH2 frame it is in (nil: none); part, none: its shot, and that it has no room; trail: when it began and its `start`
local IN = { st = BossIntro.new(), w = 0, seen = -1, form = 0, cut = false, tap = false }
-- an action the camera's own look at IN_ATTACK / IN_JUMP cannot see (the command menu keeps its presses, a spell, a roll,
-- the lock ..): cl_input.lua, cl_cmenu.lua and cl_magic.lua say so. Only the shot ends, the action is theirs
function KH2Sora.BossIntroPress() IN.tap = true end
local function introTime(ply) return ply:GetNW2Float("kh2sora_introt", 0) or 0 end
-- KH2Sora.BossIntroHolds() -> bool   KH2's scene has this player's screen and he has not skipped it: he has no control, as KH2's Sora (cl_input.lua sends empty
-- commands, cl_camera.lua takes no mouse or stick). Decided on his own client, so he is free with the very command that skips. Asked again each time: free at
-- once when he skips, dies, is out, the fight goes, a menu or the chat opens, the KH2 camera goes. One that was open as the scene began: held, before a black
-- screen, until it closes. Never with our own shot, or with kh2sora_boss_intro 0
function KH2Sora.BossIntroHolds()
	if not IN.start or not IN.st.dark and (IN.st.state ~= "run" or IN.st.skip or IN.tap) or CurTime() - IN.seen >= 0.25 then return false end
	local me = LocalPlayer()
	return IsValid(me) and me:Alive() and introTime(me) > 0
end
-- also true once more after the start time went (the fight's end, out) while the shot ran: that step ends and logs it
function KH2Sora.BossIntroOn(ply) return introTime(ply) > 0 or IN.st.state == "run" end
-- .. and whether that scene still wants the screen: from the start time on (it begins only when asked) until it is over. The start time itself stays all
-- the fight, so BossIntroOn does too (cl_camera.lua otherView: a Camera tool's view waits for the scene, not for the fight)
function KH2Sora.BossIntroWants(ply)
	local t0 = introTime(ply)
	return IN.st.state == "run" or t0 > 0 and cvIntro:GetBool() and (IN.st.state ~= "done" or IN.st.t0 ~= t0)
end
local INTRO_HULL = Vector(4, 4, 4)
local function introStep(ply, now)
	local b = ply:GetNW2Entity("kh2sora_boss")
	local there = IsValid(b)
	local form = ply.GetKS_form and ply:GetKS_form() or 0
	if IN.st.state ~= "run" then IN.form, IN.cut = form, false end
	local was, t0 = IN.st.state, introTime(ply)
	local s = BossIntro.read(ply:GetNW2String("kh2sora_intro", ""), t0)
	local name = there and b.GetBossName and b:GetBossName() or ""
	-- his entity can be here a picture before its functions and its name: which scene it is is not known yet, so black
	local early = s.at ~= nil and there and name == ""
	local g = s.at and name ~= "" and genOf(name) or nil
	IN.scene, IN.start, IN.early = s, g and g.start or nil, early
	local w = BossIntro.step(IN.st, {
		now = now, t0 = t0, len = s.len, cut = early or IN.start ~= nil, want = cvIntro:GetBool(), ok = ply:Alive(), boss = there,
		loads = KH2Sora.ArenaLoads ~= nil and KH2Sora.ArenaLoads() or KH2Sora.BossWallLoads ~= nil and KH2Sora.BossWallLoads(),
		busy = early or form ~= IN.form or ply:GetNW2Int("kh2sora_cap", 0) > 0 or vgui.CursorVisible() or gui.IsGameUIVisible()
			or (KH2Sora.AbilMenuOpen ~= nil and KH2Sora.AbilMenuOpen()),
		press = ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_JUMP) or ply:KeyDown(IN_BULLRUSH), -- IN_BULLRUSH: a combo weapon's attack
		tap = IN.tap, frame = FrameNumber(),
		hp = ply:Health(), bosshp = there and b.GetBossHp and b:GetBossHp() or 0,
	})
	IN.tap, IN.st.now = false, now
	if w > 0.5 then IN.hides = BossGen.HUD_ANEW[name] elseif IN.hides then -- the HUD is there again (HUDShouldDraw below)
		IN.hides = nil
		if KH2Sora.HudAnew then KH2Sora.HudAnew() end
	end
	if IN.st.state ~= was and (was == "run" or IN.st.state == "run") then
		KH2Sora.Log("BOSS intro %s", IN.st.state == "run" and (IN.start and "on kh2" or "on") or "end")
		IN.part = nil
		IN.trail = IN.st.state == "run" and IN.start and { t0, IN.start } or IN.trail
		if IN.st.state ~= "run" and now < t0 + s.len - 0.02 then IN.trail = nil end -- (broken off)
	end
	return w, b
end
-- KH2's picture of that moment. KH2 holds its camera in his room (BossRoomEye). The map's walls are ours: up to one, on the line from what the shot looks at, judged when a shot begins: with
-- less than ROOM of its way the KH2 camera's own view is shown for that one shot. At the end eye, look point, roll and angle go over to that view
-- one by one (EXE; its look point: as far ahead as KH2's field camera has it, DATA the event's last keys)
local ROOM = 0.5 -- (ours)
local AHEAD = Units.khcm_to_u(math.sqrt((251.2 - 170) ^ 2 + 420 ^ 2))
local function startView(b, base, g)
	local start, s = IN.start, IN.scene
	local clock = BossIntro.clock(start, g)
	local ours = KH2Sora.BossEntrance and KH2Sora.BossEntrance(b, g, start.len) -- the player's own choice (cl_bossmood.lua): another camera for the same scene
	local v = ours or EvCam.view(start, clock, { x = s.at[1], y = s.at[2], z = s.at[3] }, s.yaw)
	local ev, lv = Vector(v.eye.x, v.eye.y, v.eye.z), Vector(v.look.x, v.look.y, v.look.z)
	local tr = util.TraceHull({ start = lv, endpos = ev, mins = INTRO_HULL * -1, maxs = INTRO_HULL, mask = MASK_SOLID, filter = function(e) return e ~= b and not Actor.is(e) end })
	local part, room = ours and -1 or BossIntro.part(start, clock), tr.StartSolid and 0 or tr.Hit and tr.Fraction or 1
	if part ~= IN.part then
		IN.part, IN.none = part, room < ROOM
		if IN.none then KH2Sora.Log("BOSS intro shot %d: no room (%.2f of its way)", part, room) end
	end
	if IN.none or tr.StartSolid then return base end
	if tr.Hit then ev = tr.HitPos end
	ev = KH2Sora.BossRoomEye(b, lv, ev)
	local roll, fov, k = v.roll, v.fov, BossIntro.home(start, g)
	if k > 0 then
		local own = Vector(base.pos[1], base.pos[2], base.pos[3])
		local ahead = own + Angle(base.ang[1], base.ang[2], base.ang[3]):Forward() * AHEAD
		ev, lv, roll, fov = ev + (own - ev) * k, lv + (ahead - lv) * k, roll + (base.ang[3] - roll) * k, fov + (base.fov - fov) * k
	end
	local a = (lv - ev):Angle()
	return { pos = { ev.x, ev.y, ev.z }, ang = { a.p, a.y, roll }, fov = fov }
end
-- KH2's fades of the scene over the whole screen (EXE) -> how strong, black (else white) | nil
function KH2Sora.BossIntroFade()
	if not (IN.start or IN.early) or CurTime() - IN.seen >= 0.25 then return nil end
	local me = LocalPlayer()
	if not (IsValid(me) and me:Alive() and introTime(me) > 0) then return nil end
	local a, dark = BossIntro.black(IN.st, IN.st.now or 0), true
	if IN.g and IN.st.state == "run" and not IN.st.skip then
		local b, d = BossIntro.fade(IN.start, IN.g)
		if b > a then a, dark = b, d end
	end
	if a <= 0 then return nil end
	return a, dark
end
if KH2Sora.WhiteAdd then KH2Sora.WhiteAdd("bossintro", KH2Sora.BossIntroFade) end
-- its trail (an effect of the mission's own file: DATA `miss` 0; ours is GMod's motion blur, from the footage: D-BOSS-162), for who has the smeared picture on
hook.Add("RenderScreenspaceEffects", "kh2sora_bossintro", function()
	local r = IN.trail
	if not r then return end
	local g = (drawnTime() - r[1]) * 60
	local a = IN.st.skip and 0 or BossIntro.trail(r[2], g)
	if a <= 0 then
		if g > r[2].len then IN.trail = nil end
		return
	end
	local on = GetConVar("kh2sora_screen_smear")
	if DrawMotionBlur and not (on and not on:GetBool()) then DrawMotionBlur(1 - BossIntro.STAYS ^ (FrameTime() * 60), a, 0) end
end)
-- base = the KH2 camera's view { pos = {3}, ang = {p, y, r}, fov } -> the view to show, its weight (base itself at 0)
function KH2Sora.BossIntroView(ply, base)
	local t = drawnTime() -- (the shot ends when his first act is drawn)
	local w, b = introStep(ply, t)
	IN.w, IN.seen, IN.g = w, CurTime(), nil
	if w <= 0 then return base, 0 end
	if IN.start then
		IN.g = (t - IN.st.t0) * 60
		return SCam.mix(base, startView(b, base, IN.g), w), w
	end
	local bp, yaw = KH2Sora.BossPlace(b)
	local eye, look = BossIntro.shot((t - IN.st.t0) / IN.scene.len, { x = bp.x, y = bp.y, z = bp.z, yaw = yaw })
	local ev, lv = Vector(eye.x, eye.y, eye.z), Vector(look.x, look.y, look.z)
	local function solid(e) return e ~= b and not Actor.is(e) end -- as cl_camera.lua's
	local tr = util.TraceHull({ start = lv, endpos = ev, mins = INTRO_HULL * -1, maxs = INTRO_HULL, mask = MASK_SOLID, filter = solid })
	local d = ev - lv
	local len = math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z)
	local room = not tr.StartSolid and BossIntro.room(len, tr.Hit and tr.Fraction or nil) or nil
	if not room then
		IN.st.state, IN.w = "done", 0
		KH2Sora.Log("BOSS intro noroom")
		return base, 0
	end
	ev = lv + d * (room / len)
	-- a wall between the two cameras: a cut at the half instead of a flight through it (kept for the whole run)
	local own = Vector(base.pos[1], base.pos[2], base.pos[3])
	IN.cut = IN.cut or util.TraceLine({ start = own, endpos = ev, mask = MASK_SOLID, filter = solid }).Hit
	if IN.cut then w = w >= 0.5 and 1 or 0 end
	IN.w = w
	if w <= 0 then return base, 0 end
	local a = (lv - ev):Angle()
	return SCam.mix(base, { pos = { ev.x, ev.y, ev.z }, ang = { a.p, a.y, a.r }, fov = BossIntro.FOV }, w), w
end
-- the HUD goes with the shot (HUDPaint; chat, kill feed and menus stay); never left hidden when the camera stops asking
hook.Add("HUDShouldDraw", "kh2sora_boss_intro", function(name)
	if name ~= "CHudGMod" or IN.w <= 0.5 or CurTime() - IN.seen >= 0.25 then return end
	local me = LocalPlayer()
	if IsValid(me) and introTime(me) > 0 then return false end
end)
function KH2Sora.BossViewOn() return viewBoss() ~= nil or heldView(90) ~= nil end
function KH2Sora.BossHoldView() return heldView(90) ~= nil end -- (the KH2 camera starts anew after it: cl_camera.lua)
function KH2Sora.BossHoldAngles() local v = heldView(90); return v and v.angles or nil end
hook.Add("CalcView", "kh2sora_boss_view", function(ply, origin, angles, fov)
	local b = viewBoss()
	if not b then
		if ply == LocalPlayer() then return heldView(fov) end
		return
	end
	local bp, by = KH2Sora.BossPlace(b)
	local centre = bp + Vector(0, 0, VIEW_CENTRE)
	local mode = cvBFixed:GetFloat()
	local up = Vector(0, 0, cvBUp:GetFloat() + VIEW_CENTRE)
	local eye
	local me = mode == 2 and LocalPlayer() or nil
	if IsValid(me) then -- behind the local Sora, away from him (flat)
		local at = me:GetPos()
		local dx, dy = at.x - bp.x, at.y - bp.y
		local len = math.sqrt(dx * dx + dy * dy)
		if len < 1 then dx, dy, len = 1, 0, 1 end
		eye = Vector(at.x, at.y, bp.z) + Vector(dx / len, dy / len, 0) * cvBDist:GetFloat() + up
	else
		local yaw = cvBYaw:GetFloat() + (mode == 1 and 0 or by) -- 1: fixed in the world
		eye = bp + Angle(0, yaw, 0):Forward() * cvBDist:GetFloat() + up
	end
	return { origin = eye, angles = (centre - eye):Angle(), fov = fov, drawviewer = true }
end)
