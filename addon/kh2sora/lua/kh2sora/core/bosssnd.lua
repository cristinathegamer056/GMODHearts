-- A boss's own sounds as one client plays them (plan 5 Task 7, D-BOSS-30): which triggers of the drawn motion a frame passed,
-- which voice may speak, and the same sound twice. Pure: no GMod globals. cl_bosssnd.lua is the glue. Under GMod:
-- include("kh2sora/core/bosssnd.lua"); LuaJIT: require("kh2sora.core.bosssnd").
--
-- Data: gen/sounds.lua boss.<name> (builder/gmod/sounddata.py boss_section): trig = {[motion name] = {{GFR, kind, id}, ..}},
--   len = {[motion name] = {len, loop_top}}. Motion names: <boss>_<slot>, <boss>_<slot>_<set> for a hooked set's own slot,
--   <boss>_cap<slot> for a fighter held in his capture (the sequence's name).
-- Times are server seconds (his: the drawn time, cl_boss.lua), frames GFR.
--
--   BossSnd.motions(sec, boss, captures) -> M   the table above as core/sndtrig.lua reads it: {[name] = {len, loop_from, trig = {{f, kind, id,
--       prio}}}}. captures (gen/boss_<name>.lua, optional): their frame triggers 1 [element] come too, kind "fx" (his own motions' come
--       over the net)
--   BossSnd.track() -> st       one per boss / held fighter: nothing seen yet
--   BossSnd.motion(st, boss, rec, t, M) -> { event, .. }   rec = the motion record of now {slot, set, start, f0, speed, blend} (NetworkVars;
--       it can be ahead of t: it applies from its start), called every frame. An event is a trigger row {f, kind, id}, or
--       BossSnd.CUT: a motion begins, what the last one's sound triggers still play ends (EXE).
--       The list's `at`[i] = when event i was due (server s), a CUT's = its motion's beginning
--   BossSnd.held(st, name, frame, t0, now, M) -> { event, .. }   the same for a held fighter: name = his capture's (nil: not held),
--       t0 = its start (another t0 = another hold)
--   BossSnd.away(st)            not seen now (dormant): what passes meanwhile is not played later. A hold is remembered: CUT when it is
--       another one, or none, afterwards
--   BossSnd.voice(v, now, prio, dur[, inst, f, at, begun]) -> bool   may it speak? (then it does: v keeps it) EXE: nobody speaks, or the one who
--       does has the same or a lower priority. dur 0 = a cue with no audio: it still ends the other one (EXE).
--       inst, f = which start of his motion and the trigger's GFR in it (nil: the script's own line). A second line of the SAME motion with
--       the same priority is lost while the first one's clip runs, and VOICE_GAP after it. FOOTAGE (his long combo, 40 times in five KH2
--       fights: 17, 11, 14, 16 are heard, 10 and 12 are not; his stagger's 0 does cut 16). The EXE's own test lets an equal one in, so
--       the line is lost further down; where was not found (GUESS: each start of an enemy's line drops his voice file and enters it again,
--       EXE). Told by the motion's frames, so a slow PC says the same lines.
--       at = when the line was due, begun = when his motion began (server s): a line of the script said since then counts as one of that motion's.
--       FOOTAGE (Data Axel's storm, 7 of 7 in three fights): his script's 23 runs while 205 says its first 17, and that one is lost, the next is heard
--   BossSnd.heard(list, id, pos, t) -> bool   that sound began at that place within SAME s already
--
-- A start with a blend (> 2) holds its start frame (a record of speed 0): its first sounds come when the blend is over (EXE
-- fires the start frame's triggers for a cut only, EXE at the blend's end). The finish's freeze is speed 0 too, without a new start.
-- When a trigger fires: core/sndtrig.lua (as Sora's), but after a long frame (a hitch) too: only what should have played more than LATE ago
-- is left out (its gap rule would lose all of it). Seen first in the middle of a motion: only what comes after. A record of
-- the motion that is on already is the server's correction (core/bossdraw.lua anchor), unless it goes back to the start.
local SndTrig, Clock, BossDraw
if include then
	BossDraw = include("kh2sora/core/bossdraw.lua")
	SndTrig = include("kh2sora/core/sndtrig.lua")
	Clock = include("kh2sora/core/actorclock.lua")
else
	BossDraw = require("kh2sora.core.bossdraw")
	SndTrig = require("kh2sora.core.sndtrig")
	Clock = require("kh2sora.core.actorclock")
end

local BossSnd = {}

BossSnd.CUT = { kind = "cut" }
BossSnd.LATE = 0.5 -- s (ours, as SndTrig.RESUME_GAP): a sound event found later than this is not played any more
BossSnd.SAME = 2 / 60 -- s (ours)
BossSnd.NEAR = 64 -- u (ours): the same place
BossSnd.CUT_FADE = 10 / 240 -- s: EXE stops with 10, EXE: n / 240 s
BossSnd.FX_FADE = 120 / 240 -- s: an ended effect's sound (EXE: 0x78)
-- the sounds KH2 plays as loud from everywhere: bit 4 of an SCD entry's attributes (its name "fixed volume" PUBLIC; the menu's sounds in se000 have it too). DATA se363,
-- voice sephiroth. FOOTAGE: his fire wall's sound (19) stays within 1 dB in six acts of the PS2's at different distances. Roxas' and Axel's banks have such ones
-- as well (se393: 34, 35, 36, 38, 56 to 59, 74, 81 to 84; Axel's line 28): left as they were heard and tried
local function set(l) local s = {} for _, n in ipairs(l) do s[n] = true end return s end
local SE, VOICE = "se/se363.win32.scd", "voice/us/battle/sephiroth.win32.scd"
BossSnd.FIXED = { [SE] = set({ 19, 60 }), [VOICE] = set({ 11, 13, 15, 16, 18, 19, 20, 24, 27, 28, 29, 32 }) }
function BossSnd.fixed(key)
	local bank, n = string.match(key or "", "^(.-)#(%d+)$")
	return bank ~= nil and BossSnd.FIXED[bank] ~= nil and BossSnd.FIXED[bank][tonumber(n)] == true
end
-- how loud his effects are against his lines. FOOTAGE (PS3's Final Mix, the loudness of 12 lines and 4 effects over the volume in their SCD entries): lines 0.69, effects 1.16.
-- Source plays a sound without a distance at 0.45 of full and one close by at 0.70 (measured), so the fixed effects alone need the 1.68 (user on the fire: "Yes, like KH2"); all others keep
-- their own volume, with KH2's differences between them. LEVEL: in KH2 a line is never under 0.7 of its loudest in the whole fight (at Source's 75 dB: a quarter); KH2's own rule
-- for the distance was not read: 85 and 95 dB are GUESS, fitted to that. All of it only for who is in it: elsewhere on the map his sounds go down with the distance as any
BossSnd.GAIN = { [SE] = 1.68 }
BossSnd.LEVEL = { [SE] = 95, [VOICE] = 85 }
-- a clip of his: its level (dB, 0: as loud from everywhere) and its volume. vol = with the player's own kh2sora_snd_gain in it, gain = that; near: he fights, or stands at the ring
function BossSnd.mix(key, level, vol, gain, near)
	local bank = string.match(key or "", "^(.-)#") or ""
	if not near then return level, vol end
	if not BossSnd.fixed(key) then return BossSnd.LEVEL[bank] or level, vol end
	return 0, math.min(gain, vol * (BossSnd.GAIN[bank] or 1)) -- (at most full, and of that the player's share)
end
BossSnd.AROUND, BossSnd.OVER = 1.25, 400 -- so many times the ring's radius, u over or under its floor, is at the ring (ours)
function BossSnd.near(x, y, z, rx, ry, rz, r)
	return (x - rx) ^ 2 + (y - ry) ^ 2 <= (r * BossSnd.AROUND) ^ 2 and math.abs(z - rz) <= BossSnd.OVER
end
-- An ordinary enemy's clip (a boss's stay as the user heard and approved them). KH2 plays Sora's and an enemy's sounds by one rule: full up to 560 KH cm from the listener, nothing
-- from 3550 on, straight between (EXE with 560 and 10 * 142 * 2.5, EXE; the curve EXE; its entries' own 0 and 30 are written over). The
-- listener is taken to be the camera (GUESS). In Source the player's own sounds have no place and come full from both sides, a sound with a place is halved on each (snd_dma.cpp, PUBLIC;
-- measured: 7 dB less at 2 m), so an enemy was 7 dB too low and lay under the song. Here: the volume that makes up for both. What a full
-- one with a place still lacks comes flat, as the player's own (measured: the two add up
-- exactly; the first time a clip is played at all their starts fall 10 to 20 ms apart, 3 dB less. Neither util.PrecacheSound nor playing it unheard before changes that).
BossSnd.FULL, BossSnd.SILENT, BossSnd.PLACED = 560, 3550, 0.5
BossSnd.ENEMY_LEVEL = 80 -- dB (ours): Source's curve nearest to that line, for who moves while it sounds
local CM = 2.54
function BossSnd.reach(cm) return math.max(0, math.min(1, 1 - (cm - BossSnd.FULL) / (BossSnd.SILENT - BossSnd.FULL))) end
-- how much of a clip with a place Source leaves at d units, straight ahead (snd_refdb 60, snd_refdist 36, over 0.5 bent towards 1)
function BossSnd.source(level, d)
	local g = 1 / math.max(0.1, d * 10 ^ ((60 - level) / 20) / 36)
	if g > 0.5 then g = 1 - 0.5 * (0.5 / g) ^ 2.2 end
	return g * BossSnd.PLACED
end
-- vol: its own, kh2sora_snd_gain in it; d: units from the listener; stays: it goes on and he may come nearer -> level, its volume at its place, the volume of the flat one beside it (0, 0: not heard)
function BossSnd.enemy(vol, d, stays)
	local k = BossSnd.reach(d * CM)
	if stays then k = math.max(k, 0.05) end
	local want, most = vol * k, BossSnd.source(BossSnd.ENEMY_LEVEL, d)
	return BossSnd.ENEMY_LEVEL, math.min(1, want / most), math.max(0, want - most)
end
-- The same rule for the four bosses of the four-boss update, their lines too: KH2 has only the one (EXE is called for effects by EXE, for lines by EXE). FOOTAGE:
-- with Source's own 75 dB their lines were 6 to 7 dB lower against the song than in KH2, that is PLACED; what sounds on Sora himself (no place) was right. Not Roxas, Axel, Sephiroth: approved as they are.
-- ALWAYS: bit 4 of the entry's attributes, as FIXED (DATA se322, se266, se320, se392, n_sniper; the other lines' banks have none, n_berserker 59)
BossSnd.KH2 = { saix = true, xaldin = true, xigbar = true, larxene = true }
BossSnd.ALWAYS = {
	["se/se322.win32.scd"] = set({ 24, 29 }), ["se/se266.win32.scd"] = set({ 22, 23, 54, 63 }),
	["se/se320.win32.scd"] = set({ 39, 40, 42, 50, 51, 52, 56, 57, 58, 59 }), ["se/se392.win32.scd"] = set({ 44, 45, 50, 51, 52, 54 }),
	["voice/us/battle/n_berserker.win32.scd"] = set({ 59 }), ["voice/us/battle/n_sniper.win32.scd"] = set({ 36, 39, 40, 41 }),
}
function BossSnd.ruled(name) return BossSnd.KH2[name] == true or BossSnd.KH2[string.match(name or "", "^(.+)_%a+$") or ""] == true end -- (his weapons: by his name)
-- which take of a sound of theirs: from its key and the time it was due (both the same on every client), so all players hear one pitch, as they
-- would hear one game. t in s, to the sixtieth -> dice(n) = 1..n
function BossSnd.dice(key, t)
	return function(n)
		local M = 2147483647
		local v = (math.floor(t * 60 + 0.5) * 7919 + (tonumber(string.match(key or "", "#(%d+)$")) or 0) * 104729) % M
		v = ((v % 65521) ^ 2 + math.floor(v / 65521)) * 48271 % M
		return math.floor(v / M * n) + 1
	end
end
-- as BossSnd.enemy, for a clip of theirs. near: he fights, or stands at the ring
function BossSnd.foe(key, vol, d, stays, near)
	local bank, n = string.match(key or "", "^(.-)#(%d+)$")
	if near and bank and BossSnd.ALWAYS[bank] and BossSnd.ALWAYS[bank][tonumber(n)] then return BossSnd.ENEMY_LEVEL, 0, vol end
	return BossSnd.enemy(vol, d, stays)
end
BossSnd.VOICE_GAP = 3 -- GFR (FOOTAGE: 10 comes 1.5 after 17's clip and is lost, twice 2.3 to 2.9 after it on a slow PC and is heard)
local START = SndTrig.RESUME_START -- GFR: a start is seen this late at most when the frame says so
local RECS = 8 -- as cl_boss.lua
local NONE = {}
local EPS = 1e-3 -- GFR
local JOIN = 1 / 60 -- s (ours): said in the KH2 frame that started the motion = said in it

local EFFECT = 1 -- frame trigger 1 [element] (EXE)
function BossSnd.motions(sec, boss, captures)
	-- a loop's seam fires only what comes after the loop's start (EXE: from < F <= to). Only a motion with a sound on that very frame can tell: Xigbar's 231,
	-- Xaldin's 18 and 21, Axel's 208
	local M = {}
	for name, rows in pairs(sec.trig or NONE) do
		local l = (sec.len or NONE)[name]
		if l then
			local m = { len = l[1], loop_from = l[2] < l[1] and l[2] or nil, trig = {}, after = true }
			for i, r in ipairs(rows) do m.trig[i] = { f = r[1], kind = r[2], id = r[3], prio = r[4] } end
			M[name] = m
		end
	end
	for slot, c in pairs(captures or NONE) do
		local name = boss .. "_cap" .. slot
		for _, r in ipairs(c.ft or NONE) do
			if r[1] == EFFECT and r[3][1] then
				M[name] = M[name] or { len = c.len, loop_from = c.loop_top < c.len and c.loop_top or nil, trig = {} }
				table.insert(M[name].trig, { f = r[2], kind = "fx", id = r[3][1] })
			end
		end
	end
	return M
end

function BossSnd.track()
	local st = { recs = {}, trig = SndTrig.new(), inst = 0 }
	BossSnd.away(st)
	st.born = true
	return st
end

function BossSnd.away(st)
	if st.away then return end
	st.away, st.recs, st.cur, st.since, st.blending = true, {}, nil, nil, nil
	SndTrig.pause(st.trig)
end

local function name_of(boss, r)
	if r.set == 1 then return boss .. "_" .. r.slot end
	return boss .. "_" .. r.slot .. "_" .. r.set
end

-- does record r start the motion again, or is it a correction of c?
local function starts(c, r, m)
	if not c or c.slot ~= r.slot or c.set ~= r.set then return true end
	if r.f0 > START or not m then return false end -- (no triggers: nobody asks)
	local old = Clock.frame(r.start, c.start, m.len, m.loop_from, c.speed, c.f0)
	if old <= r.f0 + START then return false end
	return not (m.loop_from and math.max(0, r.f0 - m.loop_from) + m.len - old <= START + 1) -- (across the loop's seam)
end

-- how long before `now` the motion last passed e, seconds (t = the time run() stands at)
local function ago(e, r, m, t, now)
	if r.speed <= 0 then return now - r.start end
	local g = r.f0 + (t - r.start) * 60 * r.speed - e.f
	if m.loop_from and (e.f > m.loop_from or e.f == m.loop_from and not m.after) then g = (g + EPS) % (m.len - m.loop_from) end -- its newest round
	return math.max(0, g) / (60 * r.speed) + now - t
end

-- how often r's motion has passed its end by t (Clock.frame's own test, KH2's: EXE); nil: it has no loop
local function passed(r, m, t)
	if not m or not m.loop_from then return nil end
	local g = r.f0 + math.max(0, t - r.start) * 60 * r.speed
	return g < m.len and 0 or 1 + math.floor((g - m.len) / (m.len - m.loop_from))
end
-- a record that corrects c counts from its own start: the rounds before it. In the loop a correction may lie over the seam: the shorter way, as BossDraw.anchor measures it
local function rounds(st, c, r, m)
	local n = passed(c, m, r.start)
	if not n then return 0 end
	n = n + (st.rounds or 0)
	local old = Clock.frame(r.start, c.start, m.len, m.loop_from, c.speed, c.f0)
	if old < m.loop_from or r.f0 < m.loop_from then return n end
	local d, span = r.f0 - old, m.len - m.loop_from
	return d > span / 2 and math.max(0, n - 1) or d < -span / 2 and n + 1 or n
end

local function put(out, e, at)
	out[#out + 1] = e
	out.at[#out] = at
end

local function run(st, boss, r, t, now, M, out)
	local name = name_of(boss, r)
	local m = M[name]
	local new = false
	if r ~= st.cur then
		new = starts(st.cur, r, m)
		st.rounds = not new and st.cur and rounds(st, st.cur, r, m) or 0
		st.cur = r
		if new then
			put(out, BossSnd.CUT, r.start)
			st.blending = r.speed == 0 and (r.blend or 0) > BossDraw.BLEND_MIN
		elseif st.blending and r.speed ~= 0 then -- the blend is over: the motion's own start
			st.blending, new = false, true
		end
		if new and not st.blending then
			st.inst = st.inst + 1
			-- it began before our eyes. His very first one too when it is young: a new body is drawn some frames late (3 to 7 GFR in our recordings), KH2's from the first. The four new
			-- bosses alone: no other's first motion has a sound that early, so the rest would only make up for sounds that were over when they came into sight (D-BOSS-497)
			if r.start >= st.since or st.born and BossSnd.ruled(boss) and t - r.start <= BossSnd.LATE then SndTrig.reset(st.trig) end
		end
	end
	if st.blending then return end
	local frame = m and Clock.frame(t, r.start, m.len, m.loop_from, r.speed, r.f0) or 0
	local last = st.trig.t -- (nil: a new start, or not seen before)
	local fired = SndTrig.advance(st.trig, name, st.inst, frame, m, t, m and m.loop_from and passed(r, m, t) + st.rounds or nil)
	-- a hitch in the running motion: SndTrig fires nothing and goes on from here. What is young enough was passed in the hitch, as that is
	-- longer than LATE
	if not new and m and last and t - last > SndTrig.RESUME_GAP and r.speed > 0 then
		fired = {}
		local g = r.f0 + (t - r.start) * 60 * r.speed
		for _, e in ipairs(m.trig) do if e.f <= g then fired[#fired + 1] = e end end
	end
	for _, e in ipairs(fired) do
		local late = ago(e, r, m, t, now)
		if late <= BossSnd.LATE and (not new or r.f0 <= START or e.f >= math.floor(r.f0)) then put(out, e, now - late) end
	end
end

function BossSnd.motion(st, boss, rec, t, M)
	if not rec or not rec.start or rec.start == 0 then return NONE end
	if st.away then st.away, st.since = false, t end
	local q = st.recs
	local l = q[#q]
	if not l or l.slot ~= rec.slot or l.set ~= rec.set or l.start ~= rec.start or l.f0 ~= rec.f0 or l.speed ~= rec.speed or l.blend ~= rec.blend then
		q[#q + 1] = rec
		if #q > RECS then table.remove(q, 1) end
	end
	if q[1].start > t then return NONE end
	local out = { at = {} }
	while q[2] and q[2].start <= t do -- each one up to the start of the next
		run(st, boss, q[1], q[2].start, t, M, out)
		table.remove(q, 1)
	end
	run(st, boss, q[1], t, t, M, out)
	st.born = nil
	return out
end

function BossSnd.held(st, name, frame, t0, now, M)
	if not name then
		local was = st.name
		if st.away or was then SndTrig.reset(st.trig) end -- seen free: the next hold begins before our eyes
		st.away, st.name = false, nil
		return was and { BossSnd.CUT } or NONE
	end
	st.away = false
	local out = {}
	if st.name ~= name or st.t0 ~= t0 then
		st.name, st.t0, st.inst = name, t0, st.inst + 1
		out[1] = BossSnd.CUT
	end
	-- (no clock for SndTrig, as cl_bossfx.lua: its gap rule would lose what a hitch crossed. Out of sight is away()'s)
	for _, e in ipairs(SndTrig.advance(st.trig, name, st.inst, frame, M[name])) do
		if now - (t0 + e.f / 60) <= BossSnd.LATE then out[#out + 1] = e end
	end
	return out
end

function BossSnd.voice(v, now, prio, dur, inst, f, at, begun)
	if inst and v.said and v.prio == prio and v.said >= begun - JOIN and at < v.said + v.dur + BossSnd.VOICE_GAP / 60 then return false end
	if inst and v.inst == inst and v.prio == prio and f >= v.f and f < v.f + v.dur * 60 + BossSnd.VOICE_GAP then return false end
	if v.ends and now < v.ends and v.prio > prio then return false end
	v.ends, v.prio = now + (dur or 0), prio
	v.inst, v.f, v.dur, v.said = inst, f, dur or 0, not inst and at or nil
	return true
end

function BossSnd.heard(list, id, pos, t)
	for i = #list, 1, -1 do
		if math.abs(t - list[i].t) > BossSnd.SAME then table.remove(list, i) end
	end
	for _, h in ipairs(list) do
		local dx, dy, dz = h.x - pos.x, h.y - pos.y, h.z - pos.z
		if h.id == id and dx * dx + dy * dy + dz * dz < BossSnd.NEAR ^ 2 then return true end
	end
	list[#list + 1] = { id = id, x = pos.x, y = pos.y, z = pos.z, t = t }
	return false
end

return BossSnd
