-- KH2 motion sound triggers per Sora (sound plan Task 3): which trigger rows of the drawn motion a frame crossed, and
-- KH2's shared footstep counter. Pure: no GMod globals.
-- Under GMod: local SndTrig = include("kh2sora/core/sndtrig.lua").
-- Under LuaJIT tests: require("kh2sora.core.sndtrig").
--
-- Firing (our notes R§2.2; Kairi sora_sfx.c:414-437 + Dusklight core/motionse.hpp: GUESS-light, their
-- rule, not an exe read). Frames are GFR from the motion start (KH2Sora.Anim pick.frame).
--   - a trigger at f fires when prev < f <= now;
--   - a new motion or a new instance fires (-1, now], so frame-0 triggers fire (a300 -> a300 re-fires its voice);
--   - a loop wrap fires (prev, len] then [loop_from, now] (the loop's first frame fires again on each pass);
--   - walk <-> run keeps the phase (core/animpick.lua, KH2 EXE): the switch fires nothing, also when the glue
--     hands a new instance key with it (animpick carries the phase on every walk <-> run switch);
--   - a frame going back with no wrap (a prediction correction) fires nothing, and a trigger fired once in a pass never
--     fires again in that pass (fired set per instance + pass, keyed by the trigger row);
--   - a call more than RESUME_GAP after the previous one (dormant, out of the PVS) takes now as prev and fires nothing.
--   - a carry or a gap resume marks the triggers it skipped (f <= now) fired, so a correction right after them is silent.
--   - after pause() (the glue saw no motion: respawn, the anim toggled off / on) the next call is a resume too, unless the
--     motion has only just started (frame <= RESUME_START): then it is a new start and its frame-0 triggers fire.
-- Loop versus correction: KH2 has no corrections; a motion loops when its time passes its end (EXE: [+0x44] >= [+0x40], then - length + the loop's top), however short the
-- loop. Who knows the motion's own time (the bosses and enemies: core/bosssnd.lua) says how often it passed the end (`round`), and that alone decides; a frame behind the furthest one in
-- (round, frame) is a correction (D-BOSS-498). Without `round` (Sora's, from predicted frames; no sound of his lies in such a short loop but Wisdom's jump's on its very top, once in KH2 too):
-- a backward move of more than len / 2 is a wrap, anything smaller a correction (GUESS).
-- loop_from nil counts as a loop from 0 for that rule: the builder's loop table only holds 0 < from < 1 (recipe
-- mine_actors.py), so walk / run / idle come with no loop_from although they loop whole. A one-shot never goes back
-- by len / 2 within one instance (it holds its end; each swing / mode start is a new instance), so it is unaffected.
-- Known limit: a correction that crosses the loop seam forward (2 -> 62 on walk) is taken as a frame skip and fires.
--
-- Footsteps: EXE (HELPER_kh2steps.md:27-29, R§2.2). sound = bank*1000 + kind' + material*16;
-- kind' = kind + (counter & 3) for kinds 0 (run, #16..19) and 4 (walk, #20..23), 13 + (counter & 1) for kind 13, else
-- kind; the counter is one byte per actor (+0x9bc) shared by every kind that uses it, +1 per use (stop / jump / land do
-- not move it). We have one floor set, material 1 (R§2.2 GUESS): a gen `step` index is #16..#31 = kind + 16.
--
-- API
--   SndTrig.RESUME_GAP                       seconds (GUESS)
--   SndTrig.new() -> state
--   SndTrig.advance(state, motion_name, instance, frame, mdata[, now[, round]]) -> fired
--     round = how often this instance passed its end so far (0, 1, ..), see above; mdata = sounds.motions[motion_name] ({ len, loop_from?, trig = { {f, kind, ...}, ... } }) or nil (fires nothing); .after = a wrap fires only what comes after loop_from;
--     instance = any value that changes when the motion restarts; now = a clock in seconds (optional: no gap rule
--     without it); fired = the trigger rows of mdata.trig, in firing order.
--   SndTrig.step_index(state, base, cycle) -> se705 index to play (advances the shared counter for kinds 0 / 4 / 13).
--     cycle (the row's flag) is not used: the exe picks by kind.
--   SndTrig.reset(state)                     forget the motion (the next advance is a new start); the counter stays
--   SndTrig.pause(state)                     forget the motion; the next advance is a resume (fires nothing for the
--                                            frames already played) unless its frame <= RESUME_START (final review M4)
--   SndTrig.RESUME_START                     GFR (GUESS)
local SndTrig = {}

SndTrig.RESUME_GAP = 0.5 -- GUESS: longer than any frame hitch, shorter than a step
-- GUESS: a motion seen at GFR <= 2 on the first pick after a pause started within the last client frame (60 GFR/s, a
-- 30 fps client sees 2 GFR per frame), so it is a fresh start, not a resume
SndTrig.RESUME_START = 2

local STEP_BANK0 = 16 -- se705 #16 = kind 0 on material 1 (EXE: kind + material * 16)
local KIND13 = 13

-- walk <-> run carry the phase (core/animpick.lua: KH2 EXE)
local CARRY = { walk = "run", run = "walk" }

-- trigger indexes of mdata.trig in frame order (the builder sorts them; kept stable here for any other table)
local orders = setmetatable({}, { __mode = "k" })
local function order_of(trig)
	local o = orders[trig]
	if o then return o end
	o = {}
	for i = 1, #trig do o[i] = i end
	table.sort(o, function(a, b)
		local fa, fb = trig[a].f, trig[b].f
		if fa ~= fb then return fa < fb end
		return a < b
	end)
	orders[trig] = o
	return o
end

function SndTrig.new()
	return { counter = 0, fired = {} }
end

function SndTrig.reset(state)
	state.motion, state.instance, state.prev, state.t = nil, nil, nil, nil
	state.round = nil
	state.fired = {}
	state.resume = nil
end

function SndTrig.pause(state)
	SndTrig.reset(state)
	state.resume = true
end

-- triggers with lo < f <= hi (lo_incl: lo <= f), not fired yet in this pass, appended to out
local function collect(state, mdata, lo, hi, lo_incl, out)
	local trig = mdata.trig
	if not trig then return end
	local fired = state.fired
	for _, i in ipairs(order_of(trig)) do
		local t = trig[i]
		local f = t.f
		if (f > lo or (lo_incl and f == lo)) and f <= hi and not fired[i] then
			fired[i] = true
			out[#out + 1] = t
		end
	end
end

function SndTrig.advance(state, motion_name, instance, frame, mdata, now, round)
	local out = {}
	local last_t = state.t
	state.t = now
	local gap = now ~= nil and last_t ~= nil and now - last_t > SndTrig.RESUME_GAP
	if state.resume then -- the first call after pause(): a resume unless the motion just started
		state.resume = nil
		if frame > SndTrig.RESUME_START then gap = true end
	end
	local prev, pmotion = state.prev, state.motion
	local same = pmotion ~= nil and pmotion == motion_name
	local carry = pmotion ~= nil and CARRY[pmotion] == motion_name
	local new = not carry and (not same or instance ~= state.instance)
	local was = not new and state.round or nil
	state.motion, state.instance, state.prev, state.round = motion_name, instance, frame, round
	if new or carry or gap then
		state.fired = {}
	end
	if mdata == nil then
		return out
	end
	if gap or carry then
		-- the skipped triggers (f <= frame) count as fired in this pass, so a prediction correction right after the
		-- carry / resume (frame back, then forward over them again) cannot fire them (Task 3 review, fixed in Task 5)
		local trig = mdata.trig
		if trig then
			for i = 1, #trig do
				if trig[i].f <= frame then state.fired[i] = true end
			end
		end
		return out
	end
	if new then
		collect(state, mdata, -1, frame, false, out)
		return out
	end
	if round and was and round ~= was then
		if round < was then -- a correction back over the seam: the furthest place stays
			state.prev, state.round = prev, was
			return out
		end
		collect(state, mdata, prev, mdata.len, false, out)
		state.fired = {}
		if round - was > 1 then -- a long frame over a whole round: what lies in it sounded, once is enough
			collect(state, mdata, mdata.loop_from or 0, mdata.len, not mdata.after, out)
			for i, r in ipairs(mdata.trig or {}) do state.fired[i] = r.f <= frame or nil end
		else
			collect(state, mdata, mdata.loop_from or 0, frame, not mdata.after, out)
		end
	elseif frame > prev then
		collect(state, mdata, prev, frame, false, out)
	elseif frame < prev and not (round and was) then
		local len = mdata.len or 0
		if prev - frame > len / 2 then -- a wrap (GUESS: more than half the motion back); a smaller step back = a correction
			collect(state, mdata, prev, len, false, out)
			state.fired = {}
			collect(state, mdata, mdata.loop_from or 0, frame, not mdata.after, out)
		end
	end
	return out
end

function SndTrig.step_index(state, base, cycle) -- cycle unused: the exe decides by kind
	local kind = base - STEP_BANK0
	if kind < 0 or kind > 15 then return base end
	local c = state.counter or 0
	local k
	if kind == 0 or kind == 4 then
		k = kind + c % 4
	elseif kind == KIND13 then
		k = KIND13 + c % 2
	else
		return base
	end
	state.counter = (c + 1) % 256
	return STEP_BANK0 + k
end

return SndTrig
