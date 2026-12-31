-- A boss's own sounds and voice on every client (plan 5 Task 7, D-BOSS-30), from this PC's clips (gen/sounds.lua boss.<name>,
-- builder/gmod/sounddata.py boss_section). Off with kh2sora_feature_bosses 0 or kh2sora_feature_sound 0; kh2sora_feature_fx does not
-- matter, so this file keeps its own list of his effects. Rules: core/bosssnd.lua, core/bossfxplay.lua.
--   His motion: every client plays the sound / voice triggers of the motion it draws, by itself (no net): NetworkVars MSlot .. on the
--     drawn time of his pose. A sound id that still sounds is not started again (EXE); the next motion fades what is
--     left of the last one's (EXE). Voices: one at a time by priority (EXE); a cue without audio ends the other one.
--   The server's records (net kh2sora_boss_fx, handed on by cl_bossfx.lua): se = at its place, voice = his line, a hit's sound (sv_boss.lua)
--     comes as an se too. An effect's own sound (its row's se) starts with its first picture: at its start + delay (EXE), once;
--     when the effect is over it fades in half a second (EXE). It moves with the one it is tied to; an effect that stands at a point sounds
--     from there and rings out (ours: sound.Play cannot be stopped).
--   A fighter held in his capture: Sora's half's sounds at that fighter, on every client that sees the fighter, and the sounds of the
--     effects that motion starts (its frame triggers 1; no net record, as cl_bossfx.lua): trigger frame + delay. They end as effects do
--     (Play.motion_start, 0.5 s), not with the motion's sounds. Element 69 hangs on the held player's camera: heard by him only, as drawn.
--   Nothing old is played: a motion / hold seen first in its middle starts from there, a record more than BossSnd.LATE s old is dropped. Only a looped
--     cue of an effect that ran already when this client got him is heard from then on (core/bossfxnet.lua).
--   What is out of sight (dormant) has no place here: only sounds with a place of their own play then.
-- Lines: "SOUND boss <name> se=%d voice=%d motions=%d" / "SOUND boss <name>: none in this build (run Setup)" once per name and map;
--   kh2sora_debug_sound 1: "SND boss ent=%d src=motion|script|fx|held id=%s key=%s" (key none: no clip, as KH2 for some ids).
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local BossSnd = need("kh2sora/core/bosssnd.lua")
local Play = need("kh2sora/core/bossfxplay.lua")
local BossFxNet = need("kh2sora/core/bossfxnet.lua")
local BossGen = need("kh2sora/core/bossgen.lua")
local BossCmd = need("kh2sora/core/bosscmd.lua")
local FxBind = need("kh2sora/core/fxbind.lua")
local Ring = need("kh2sora/core/ring.lua")
local Params = need("kh2sora/core/params.lua")

local cvBosses, cvEnemies = GetConVar("kh2sora_feature_bosses"), GetConVar("kh2sora_feature_enemies")
local cvSound = GetConVar("kh2sora_feature_sound")
local cvDebug = GetConVar("kh2sora_debug_sound")
local cvVoice = GetConVar("kh2sora_snd_voice")

local OP = BossFxNet.OP
local OBJECT = 0x4000 -- KH2's bone word for the object itself

local function on()
	return (cvBosses ~= nil and cvBosses:GetBool() or cvEnemies ~= nil and cvEnemies:GetBool()) and cvSound ~= nil and cvSound:GetBool() and KH2Sora.Sound ~= nil
		and KH2Sora.Sound.boss ~= nil and KH2Sora.BossDrawn ~= nil
end
local function dbg(ent, src, id, key)
	if cvDebug and cvDebug:GetBool() then
		KH2Sora.Log("SND boss ent=%d src=%s id=%s key=%s", IsValid(ent) and ent:EntIndex() or 0, src, tostring(id), key or "none")
	end
end

-- ---------------------------------------------------------------- his section
local sets = {} -- boss name -> { sec, M } | false
local function captures(name)
	local _, gen = KH2Sora.BossFxTable(name)
	return type(gen) == "table" and gen.captures or nil
end
local setOf
function setOf(name)
	local s = sets[name]
	if s == nil then
		local base = name:match("^(.+)_%a+$") -- a weapon of his (D-BOSS-55): his cues; what its motions name comes from the server
		if base and setOf(base) then
			local _, g = KH2Sora.BossFxTable(base)
			local kin = type(g) == "table" and g.kin and g.kin[name:sub(#base + 2)] -- what his script makes (sv_bosskin.lua): it has motions and holds of its own
			sets[name] = { sec = setOf(base).sec, M = kin and BossSnd.motions(setOf(base).sec, name, captures(name)) or {} }
			return sets[name]
		end
		local sec, why = KH2Sora.Sound.boss(name)
		if why == "wait" then return nil end
		s = sec and { sec = sec, M = BossSnd.motions(sec, name, captures(name)) } or false
		sets[name] = s
		if s then
			KH2Sora.Log("SOUND boss %s se=%d voice=%d motions=%d", name, table.Count(sec.se), table.Count(sec.voice), table.Count(sec.trig))
		elseif why == "none" then
			KH2Sora.Log("SOUND boss %s: none in this build (run Setup)", name)
		end
	end
	return s
end

-- ---------------------------------------------------------------- playing
-- One sound on an entity, which can be faded: { p = CSoundPatch, ends, .. }. Kept here until it is over: a patch nobody holds is collected and stops
local playing = {}
local cvGain = GetConVar("kh2sora_snd_gain")
local foe = false -- the one whose turn it is is an ordinary enemy, or one of BossSnd.KH2: as loud as BossSnd.foe says
local ruled = false -- it is one of BossSnd.KH2: which take of a sound is BossSnd.dice's, one from its start to its end (D-BOSS-542)
local inside, hidden = false, false -- of the boss whose turn it is: am I in his fight or at his ring; does he fight where I am not (Twilight Town's hidden arena)
local function mix(n, key, vol) return BossSnd.mix(key, Params[n].value, vol, cvGain and cvGain:GetFloat() or 1, inside) end -- -> level (0: Source's SNDLVL_NONE), volume
local function whereIAm(ent)
	local me = LocalPlayer()
	ruled = BossSnd.ruled(ent:GetBossName())
	foe = ent.kh2sora_mob == true or ruled
	inside, hidden = false, KH2Sora.TownArenaHides ~= nil and KH2Sora.TownArenaHides(ent)
	if not IsValid(me) then return end
	inside = me:GetNW2Entity("kh2sora_boss") == ent or KH2Sora.BossBody ~= nil and KH2Sora.BossBody(me, ent) or KH2Sora.BossScene ~= nil and KH2Sora.BossScene(me) ~= nil
	if inside then return end
	local x, y, z, r = Ring.of(ent)
	local at = x and me:GetPos()
	inside = at ~= nil and BossSnd.near(at.x, at.y, at.z, x, y, z, r)
end
-- -> level, volume, the flat one's beside it
local function loudness(n, key, vol, at, stays)
	if foe then return BossSnd.foe(key, vol, at:Distance(EyePos()), stays, inside) end
	local lev, v = mix(n, key, vol)
	return lev, v, 0
end
local FLAT = Params.snd_level_swing.value -- (as Sora's own: no distance on oneself)
local Two = {} -- a patch and the flat one on the player himself, as one
Two.__index = Two
for _, f in ipairs({ "FadeOut", "Stop" }) do Two[f] = function(s, ...) s[1][f](s[1], ...); s[2][f](s[2], ...) end end
function Two:SetSoundLevel(l) self[1]:SetSoundLevel(l); self[2]:SetSoundLevel(FLAT) end
function Two:PlayEx(v, pitch) self[1]:PlayEx(v, pitch); self[2]:PlayEx(self.flat, pitch) end
local function put(path, pos, lev, v, flat)
	if v > 0 then sound.Play(path, pos, lev, 100, v) end
	local me = LocalPlayer()
	if flat > 0 and IsValid(me) then me:EmitSound(path, FLAT, 100, flat, CHAN_AUTO) end
end
local function dice(key, t) return ruled and t and BossSnd.dice(key, t) or nil end -- t: when it was due
local function patch(ent, key, kind, t)
	kind = kind or "snd_level_swing"
	if hidden then return nil end
	local path, vol, dur, loop = KH2Sora.Sound.clip(key, dice(key, t))
	if not path then return nil end
	local lev, flat = nil, 0
	if ent == LocalPlayer() then lev, vol = mix(kind, key, vol) -- (on himself: no place, no distance)
	else lev, vol, flat = loudness(kind, key, vol, ent:GetPos(), true) end
	local p = CreateSound(ent, path)
	if not p then return nil end
	if flat > 0 and IsValid(LocalPlayer()) then
		local q = CreateSound(LocalPlayer(), path)
		if q then p = setmetatable({ p, q, flat = flat }, Two) end
	end
	p:SetSoundLevel(lev)
	p:PlayEx(vol, 100)
	local h = { p = p, vol = vol, dur = dur, loop = loop, ends = CurTime() + dur }
	playing[#playing + 1] = h
	return h
end
local function point(pos, key, t)
	if hidden then return nil end
	local path, vol, dur, loop = KH2Sora.Sound.clip(key, dice(key, t))
	if not path then return nil end
	local lev, v, flat = loudness("snd_level_swing", key, vol, pos, loop)
	put(path, pos, lev, v, flat)
	if not loop then return nil end
	local h = { at = pos, key = key, dice = dice(key, t), foe = foe, dur = dur, loop = true, ends = CurTime() + dur }
	playing[#playing + 1] = h
	return h
end
local function fade(h, s)
	h.loop = nil
	if h.p and CurTime() < h.ends then
		h.p:FadeOut(s)
		h.ends = math.min(h.ends, CurTime() + s + 0.1)
	end
end
local function sweep()
	local now = CurTime()
	for i = #playing, 1, -1 do
		local h = playing[i]
		if now >= h.ends then
			if not h.loop or h.dur <= 0 then
				table.remove(playing, i)
			else -- a looping cue: the clip again
				h.ends = now + h.dur
				if h.p then
					h.p:Stop()
					h.p:PlayEx(h.vol, 100)
				else
					local path, vol = KH2Sora.Sound.clip(h.key, h.dice)
					if path then
						foe = h.foe
						local lev, v, flat = loudness("snd_level_swing", h.key, vol, h.at, true)
						put(path, h.at, lev, v, flat)
					end
				end
			end
		end
	end
end
local function silence()
	for _, h in ipairs(playing) do if h.p then h.p:Stop() end end
	playing = {}
end
local function hush(ent, S) -- his voice
	if S.voicePath and IsValid(ent) then ent:StopSound(S.voicePath) end
	S.voicePath = nil
	if S.line then S.line.p:Stop(); S.line.ends = 0 end -- (one of the four's: both halves)
	S.line = nil
end

-- a motion's sounds: mot = { [id] = handle }
local function cut(mot)
	for id, h in pairs(mot) do
		fade(h, BossSnd.CUT_FADE)
		mot[id] = nil
	end
end
local function motionSe(ent, mot, id, key, src, t)
	local h = mot[id]
	if h and CurTime() < h.ends then return end
	h = key and patch(ent, key, nil, t) or nil
	mot[id] = h
	dbg(ent, src, id, h and key)
end

-- ---------------------------------------------------------------- one boss
local per = {} -- entity -> { q, st, mot, fx, voice, heard, name, ok }
local function stateOf(ent)
	local S = per[ent]
	if not S then
		S = { q = Play.new(), st = BossSnd.track(), mot = {}, fx = {}, voice = {}, heard = {} }
		per[ent] = S
	end
	if S.ok == nil then
		local own, why = KH2Sora.BossDrawn(ent)
		if why == "wait" then return S end
		if not own then S.ok = false return S end -- a stand-in makes no sound (as cl_sound.lua for Sora's), nor does the test boss
		S.name = ent:GetBossName()
		local set = setOf(S.name)
		if set == nil then return S end
		S.ok, S.set = set ~= false, set
		if S.ok and KH2Sora.BossFxAsk then KH2Sora.BossFxAsk(ent) end
		S.q.many, S.q.keep = BossGen.FEW[S.name], BossGen.lasting(S.name) -- (over the cap: as cl_bossfx.lua's list)
	end
	return S
end

local function seKey(S, id)
	return S.set.sec.se[id] or KH2Sora.Sound.weapon_key(id)
end

local function speak(ent, S, cue, prio, src, at, f) -- at: when it was due; f: the trigger's GFR in his motion
	if cvVoice and not cvVoice:GetBool() then return end
	local key = S.set.sec.voice[cue]
	local path, vol, dur = nil, nil, 0
	if key and not hidden then path, vol, dur = KH2Sora.Sound.clip(key) end
	local nth = f and not S.set.sec.cuts and S.nth or nil -- (cuts: the PS2's own, D-BOSS-300: only the priority counts)
	if not BossSnd.voice(S.voice, CurTime(), prio, path and dur or 0, nth, f, at, S.begun) then return end
	hush(ent, S)
	if path and foe then
		S.line = patch(ent, key, "snd_level_voice")
	elseif path then
		S.voicePath = path
		local lev, v = mix("snd_level_voice", key, vol)
		ent:EmitSound(path, lev, 100, v, CHAN_VOICE)
	end
	dbg(ent, src, "v" .. cue, path and key)
end

local function ringPos(ent, x, y, z)
	local rx, ry, rz = Ring.of(ent)
	if not rx then return nil end
	return Vector(Ring.to_gmod({ x = rx, y = ry, z = rz }, x, y, z))
end

-- where an effect sounds: a point | nil, the entity it moves with | nil
local function placeOf(ent, inst, now)
	if inst.nobody or Play.on_view(inst.row) and ent ~= LocalPlayer() then return nil end
	if inst.on then -- a hit: at the struck fighter
		local e = Entity(inst.on)
		if not IsValid(e) or e:IsDormant() then return nil end
		Play.hit_at(inst, e.kh2sora_boss and KH2Sora.BossPlace(e) or e:GetPos())
		return Vector(inst.origin.x, inst.origin.y, inst.origin.z)
	end
	if inst.other then
		local e = Entity(inst.other)
		return nil, IsValid(e) and e or nil
	end
	if inst.at then
		local p = ringPos(ent, inst.at[1], inst.at[2], inst.at[3])
		if p then return p end
	elseif not ent:IsDormant() and inst.row.bone == OBJECT and math.floor((inst.row.flags or 0) / 2) % 2 == 1 then
		local pos, yaw -- tied at its start only
		if ent:IsPlayer() then pos, yaw = ent:GetPos(), KH2Sora.DrawYaw(ent) else pos, yaw = KH2Sora.BossPlace(ent, Play.stood(inst, now)) end
		Play.stand(inst, pos, FxBind.root(yaw))
		return Vector(inst.origin.x, inst.origin.y, inst.origin.z)
	end
	return nil, ent
end

-- where an entity is heard: the boss where he is drawn, as everything of him
local function placeNow(e)
	if e.kh2sora_boss or e.kh2sora_ally then return (KH2Sora.BossPlace(e)) end
	return e:GetPos()
end
local function rounds(S, id) -- a looped cue: who came later hears it from now on
	local key = seKey(S, id)
	return key ~= nil and select(4, KH2Sora.Sound.clip(key)) and true or false
end
local function sounds(ent, S, t) -- the effects whose first picture is due at t
	for _, inst in ipairs(S.q.live) do
		local delay = inst.row.delay or 0
		local first = inst.t0 + delay / 60
		if not inst.sounded and Play.age(inst, t, S.q.scene) >= delay - 1e-4 then -- (q.scene: the finish scene's time, core/bossfxplay.lua)
			inst.sounded = true
			local id = inst.row.se or -1
			local pos, on_ = nil, nil
			local new = Play.age(inst, S.now, S.q.scene) - delay <= BossSnd.LATE * 60
			if id > 0 and (new or inst.late and rounds(S, id)) then pos, on_ = placeOf(ent, inst, S.now) end
			if on_ and on_:IsDormant() then on_ = nil end
			if (pos or on_) and not BossSnd.heard(S.heard, id, pos or placeNow(on_), first) then
				local key = seKey(S, id)
				local h
				if key then
					if pos then h = point(pos, key, first) else h = patch(on_, key, nil, first) end
				end
				if h then S.fx[inst] = h end
				dbg(on_ or ent, "fx", id, key)
			end
		end
	end
end
local function ended(S)
	for inst, h in pairs(S.fx) do
		if inst.over then
			fade(h, BossSnd.FX_FADE)
			S.fx[inst] = nil
		end
	end
end

local function script(ent, S, rec)
	if S.now - rec.t > BossSnd.LATE then return end
	if rec.op == OP.voice then
		if not ent:IsDormant() then speak(ent, S, rec.cue, rec.prio or 0, "script", rec.t) end
		return
	end
	local key = seKey(S, rec.id)
	local pos = ringPos(ent, rec.x, rec.y, rec.z)
	if not pos and not ent:IsDormant() then pos = KH2Sora.BossPlace(ent) end
	if not pos or BossSnd.heard(S.heard, rec.id, pos, rec.t) then return end
	if key then point(pos, key, rec.t) end
	dbg(ent, "script", rec.id, key)
end

-- the start of one of the many that come for every fighter (BossGen.FEW), without a sound of its own: it takes no place in the list
local function mute(S, rec, el)
	local row = rec.op == OP.start and S.q.many and S.q.many[rec.id] and el and el[rec.id]
	return row and (row.se or -1) <= 0
end

local function bossTick(ent, S, t)
	if ent.kh2sora_mob then -- it stands still for a Samurai's duel (as cl_bossfx.lua): what its effects have still to sound waits with them
		local dt = t - (S.now or t)
		if dt > 0 and ent.GetNW2Bool and ent:GetNW2Bool("kh2sora_still", false) then
			for _, inst in ipairs(S.q.live) do inst.t0 = inst.t0 + dt end
		end
	end
	S.now = t
	whereIAm(ent)
	S.inside, S.hidden, S.foe, S.ruled = inside, hidden, foe, ruled
	local fx = KH2Sora.BossFxTable(S.name)
	local el = type(fx) == "table" and fx.el or nil
	for _, rec in ipairs(Play.due(S.q, t)) do
		sounds(ent, S, rec.t) -- (what began before this record, in a long frame too)
		if rec.op == OP.se or rec.op == OP.voice then
			script(ent, S, rec)
		elseif not mute(S, rec, el) then
			Play.sweep(S.q, rec.t)
			Play.step(S.q, rec, el)
		end
	end
	sounds(ent, S, t)
	Play.sweep(S.q, t)
	ended(S)
	if ent:IsDormant() then return BossSnd.away(S.st) end
	local rec = { slot = ent:GetMSlot(), set = ent:GetMSet(), start = ent:GetMStart(), f0 = ent:GetMF0(), speed = ent:GetMSpeed(),
		blend = ent.GetMBlend and ent:GetMBlend() or 0 }
	local evs = BossSnd.motion(S.st, S.name, rec, t, S.set.M)
	for i, e in ipairs(evs) do
		if e == BossSnd.CUT then
			cut(S.mot)
			S.nth, S.begun = (S.nth or 0) + 1, evs.at[i] -- which start of a motion this is, and when
		elseif e.kind == "se" then
			if S.mot[e.id] or not BossSnd.heard(S.heard, e.id, (KH2Sora.BossPlace(ent)), t) then motionSe(ent, S.mot, e.id, seKey(S, e.id), "motion", evs.at[i]) end
		elseif e.kind == "voice" then
			speak(ent, S, e.id, e.prio or 0, "motion", evs.at[i], e.f)
		end
	end
end

local left = {} -- the hits of those who are gone, still to be heard (Play.hits_left)
local function leftTick(t)
	for i = #left, 1, -1 do
		local S = left[i]
		S.now, inside, hidden, foe, ruled = t, S.inside == true, S.hidden == true, S.foe == true, S.ruled == true -- (where I was when he went)
		for _, rec in ipairs(Play.due(S.q, t)) do Play.step(S.q, rec, S.el) end
		sounds(nil, S, t)
		Play.sweep(S.q, t)
		ended(S)
		if not (S.q.recs[1] or S.q.live[1]) then table.remove(left, i) end
	end
end
local function drop(ent, S)
	local q = S.ok and Play.hits_left(S.q, ent.kh2sora_mob)
	if q then
		local fx = KH2Sora.BossFxTable(S.name)
		local N = { q = q, el = type(fx) == "table" and fx.el or nil, fx = {}, heard = S.heard, set = S.set, inside = S.inside, hidden = S.hidden, foe = S.foe, ruled = S.ruled }
		for _, inst in ipairs(q.live) do
			N.fx[inst], S.fx[inst] = S.fx[inst], nil
			if inst.owned then inst.sounded = true end -- (its bone is gone: what has not begun does not begin)
		end
		left[#left + 1] = N
	end
	for _, h in pairs(S.fx) do fade(h, BossSnd.FX_FADE) end
	cut(S.mot)
	hush(ent, S)
	per[ent] = nil
end
function KH2Sora.BossSndDrop(ent) -- cl_boss.lua BossDrawGone: while his entity can still be told to be quiet
	if per[ent] then drop(ent, per[ent]) end
end

-- cl_bossfx.lua hands every message on, whatever kh2sora_feature_fx is
function KH2Sora.BossSndEvents(ent, recs, late)
	if KH2Sora.BossDimEvents then KH2Sora.BossDimEvents(ent, recs) end -- how dark the map is (cl_bossdim.lua), also without sounds here
	if not on() then return end
	local S = stateOf(ent)
	if S.ok == false then return end
	for _, rec in ipairs(late and BossFxNet.unknown(S.q, recs) or recs) do Play.push(S.q, rec) end
end

-- D-BOSS-607: the sound of a boss's arrival or farewell (cl_boss.lua endingStep). It is the scene's, not his: no place, heard by who is in the scene.
-- KH2Sora.BossSceneSound(ent, id) -> true: seen to (also: this build has none) | false: he is not known here yet, ask again; KH2Sora.BossSceneSound(): it goes out
local scene
function KH2Sora.BossSceneSound(ent, id)
	if scene then fade(scene, BossSnd.FX_FADE); scene = nil end
	if not id or not on() then return true end
	local S = stateOf(ent)
	if S.ok == nil then return false end
	local key = S.ok and S.set.sec.se[id]
	if key then
		whereIAm(ent)
		scene = patch(LocalPlayer(), key, nil, KH2Sora.BossDrawnTime())
	end
	dbg(ent, "scene", id, key)
	return true
end

-- ---------------------------------------------------------------- the fighters he holds
local held = {} -- player -> { st, mot; his capture effects: q, fx, heard, n, el, set, boss, now }
local function heldGone(ply, H) -- at once: he left or died, or the boss went
	cut(H.mot)
	Play.drop_all(H.q)
	ended(H)
	held[ply] = nil
end
local function heldTick(ply)
	local H = held[ply]
	if H and (not ply:Alive() or H.boss and not IsValid(H.boss)) then
		heldGone(ply, H)
		H = nil
	end
	if not ply:Alive() then return end
	local h = KH2Sora.BossHold(ply) -- the capture motion he is drawn in now
	local name, t0, len
	if h then name, t0, len = h.seq, h.t0, h.len end
	if not H then
		H = { st = BossSnd.track(), mot = {}, q = Play.new(), fx = {}, heard = {}, n = 0 }
		held[ply] = H
	end
	local seen, now = not ply:IsDormant(), KH2Sora.BossDrawnTime()
	local boss = name and name:match("^(.+)_cap%d+$")
	local set = boss and setOf(boss) or nil
	if set then
		local fx, b = KH2Sora.BossFxTable(boss), KH2Sora.BossHolder(ply)
		H.set, H.el, H.boss = set, type(fx) == "table" and fx.el or nil, b
	end
	H.now = now
	inside, hidden, foe, ruled = false, false, false, false
	if H.boss and IsValid(H.boss) then whereIAm(H.boss) end
	local frame = name and BossCmd.hold_frame(len, t0, now) or 0
	for _, e in ipairs(BossSnd.held(H.st, name or nil, frame, t0, now, seen and set and set.M or {})) do
		if e == BossSnd.CUT then
			cut(H.mot)
			for _, rec in ipairs(Play.motion_start(H.q, name and t0 or now)) do Play.step(H.q, rec, H.el) end
		elseif e.kind == "fx" then
			H.n = H.n + 1
			Play.step(H.q, { op = OP.motion, handle = H.n, id = e.id, t = t0 + e.f / 60 }, H.el)
		elseif e.kind == "se" then
			motionSe(ply, H.mot, e.id, seKey(H, e.id), "held", (t0 or now) + e.f / 60)
		elseif KH2Sora.IsSora(ply) and not (KH2Sora.StandIn and KH2Sora.StandIn(ply)) then -- Sora's own voice and feet
			local key
			if e.kind == "row" then key = KH2Sora.Sound.play_voice(ply, e.id) elseif e.kind == "step" then key = KH2Sora.Sound.play_step(ply, e.id)
			elseif e.kind == "swing" then -- his Keyblade's, by its own bank (EXE)
				key = "se/se500.win32.scd#" .. e.id
				if not KH2Sora.Sound.play_key(ply, key, "swing", ply) then key = nil end
			end
			dbg(ply, "held", e.kind .. e.id, key)
		end
	end
	if not seen then BossSnd.away(H.st) end -- (the hold's end is told above all the same)
	sounds(ply, H, now)
	Play.sweep(H.q, now)
	ended(H)
end

-- ---------------------------------------------------------------- every frame
local was = false
hook.Add("Think", "kh2sora_bosssnd", function()
	if not on() then
		if was then
			silence()
			for ent, S in pairs(per) do hush(ent, S) end
			was, per, held, sets, left = false, {}, {}, {}, {}
		end
		return
	end
	was = true
	local t = KH2Sora.BossDrawnTime()
	local bosses = KH2Sora.BossAll()
	for _, ent in ipairs(bosses) do
		if IsValid(ent) and ent.kh2sora_boss then
			local S = stateOf(ent)
			if S.ok then bossTick(ent, S, t) end
		end
	end
	for _, ent in ipairs(KH2Sora.BossList(true)) do
		local S = stateOf(ent)
		if S.ok then bossTick(ent, S, t) end
	end
	for ent, S in pairs(per) do
		if not IsValid(ent) then drop(ent, S) end
	end
	leftTick(t)
	local any = #bosses > 0 -- (no boss here: nobody is held, and what is left ends as when his boss goes)
	if any then
		for _, ply in ipairs(player.GetAll()) do
			if IsValid(ply) then heldTick(ply) end
		end
	end
	for ply, H in pairs(held) do
		if not any or not IsValid(ply) then heldGone(ply, H) end
	end
	sweep()
end)
