-- core/music.lua: the fade, the intro -> loop join and the field / battle director, on simulated audio channels.
-- The channels behave as measured in game (our notes 7): Play() starts 40-58 ms late,
-- GetTime() is the true position, a paused channel keeps its place, EnableLooping is the glue's job (here: the loop file wraps).
local check = require("lib.check")
local Music = require("kh2sora.core.music")

local RATE = 48000
local ROW = { rate = RATE, loop_start = 10 * RATE, loop_len = 60 * RATE } -- intro file 0..16 s, loop file 60 s
local all = {}
local delays, di = { 0.0579, 0.0413, 0.0500, 0.0434 }, 0
local function channel(len, loops)
	local c = { pos = 0, len = len, loops = loops, st = 0, wait = 0, vol = 1, rate = 1, plays = 0, seeks = 0 }
	function c:IsValid() return not self.gone end
	function c:Play() if self.st ~= 1 then di = di % #delays + 1; self.wait = delays[di]; self.st = 1; self.plays = self.plays + 1 end end
	function c:Pause() if self.st == 1 then self.st = 2 end end
	function c:Stop() self.st = 0; self.gone = true end
	function c:GetState() return self.st end
	function c:GetTime() return self.pos end
	function c:SetTime(t) self.pos = t; self.seeks = self.seeks + 1 end
	function c:SetVolume(v) self.vol = v end
	function c:SetPlaybackRate(r) self.rate = r end
	function c:run(dt)
		if self.st ~= 1 or self.gone then return end
		local w = math.min(self.wait, dt)
		self.wait = self.wait - w
		self.pos = self.pos + (dt - w) * self.rate
		if self.pos >= self.len then
			if self.loops then self.pos = self.pos % self.len else self.pos = self.len; self.st = 0 end
		end
	end
	all[#all + 1] = c
	return c
end
local function run(dt) for _, c in ipairs(all) do c:run(dt) end end
local function heard(c) return c.st == 1 and c.wait == 0 and c.vol or 0 end
local function newTrack() return Music.track(ROW, channel(16), channel(60, true), "t") end

-- plays a track on its own; hitches = {[frame] = seconds}; returns what it logged at the join
local function playTrack(t, seconds, dt, hitches)
	local now, n, gap = 0, 0, 0
	while now < seconds do
		n = n + 1
		local d = hitches and hitches[n] or dt
		run(d)
		now = now + d
		t:tick(1)
		if now > 0.1 and heard(t.a) + heard(t.lp) < 0.5 then gap = math.max(gap, d) end
	end
	return gap
end

check.run("fade: a straight line; a new fade starts from where the old one was", function()
	local f = Music.fade(0)
	f:to(1, 2)
	f:step(0.5)
	check.near(f.v, 0.25, 1e-9)
	f:to(0, 3)
	check.near(f.v, 0.25, 1e-9)
	check.eq(f:step(1.5), false)
	check.near(f.v, 0.125, 1e-9)
	check.eq(f:step(9), true, "done once")
	check.eq(f.v, 0)
	check.eq(f:step(1), false)
	f:to(1, 0)
	check.eq(f.v, 1, "time 0 = at once")
end)

for _, fps in ipairs({ 30, 60, 144 }) do
	check.run("join at " .. fps .. " fps: aligned within 0.1 ms, no gap, then the loop file alone", function()
		local t = newTrack()
		t:restart()
		t:resume()
		check.eq(playTrack(t, 20, 1 / fps), 0)
		check.eq(t.st, "loop")
		check.near(t.off, 0, 0.0001)
		check.near(t.lp.pos, 20 - 10 - 0.05, 0.05, "no time lost but the first start delay")
		check.eq(t.a.st, 2, "the intro channel rests")
		check.eq(t.lp.rate, 1)
		check.eq(t.lp.vol, 1)
	end)
end

check.run("join: hitches while it aligns", function()
	for at = 720, 840, 20 do
		local t = newTrack()
		t:restart()
		t:resume()
		playTrack(t, 20, 1 / 60, { [at] = 0.35, [at + 12] = 0.2 })
		check.eq(t.st, "loop")
		check.near(t.off, 0, 0.0001, "hitch at frame " .. at)
	end
end)

check.run("join: a freeze longer than the overlap ends in the loop file, not in silence", function()
	local t = newTrack()
	t:restart()
	t:resume()
	playTrack(t, 30, 1 / 60, { [600] = 9 })
	check.eq(t.st, "loop")
	check.eq(heard(t.lp), 1)
end)

-- frames[n] = how long frame n takes; returns the largest jump of the music between two frames with sound (s, beyond the
-- time that passed) and the longest silence after the join began
local function freeze(at, len, want)
	local t = newTrack()
	t:restart()
	t:resume()
	local function place() -- where in the track the ear is; nil = silence
		if heard(t.a) >= 0.5 then return t.a.pos end
		if heard(t.lp) >= 0.5 then return 10 + t.lp.pos end
	end
	playTrack(t, at, 1 / 60)
	local from = place()
	run(len); t:tick(1)
	local now, jump, quiet, since = len, 0, 0, 0
	for _ = 1, 1200 do
		run(1 / 60); now = now + 1 / 60; t:tick(1)
		local p = place()
		if p then
			local sound = math.min(p - from, 99)
			jump = math.max(jump, math.abs(sound - math.min(now, want or 99)))
			from, now, since, want = p, 0, 0, nil
		else
			since = since + 1 / 60
			quiet = math.max(quiet, since)
		end
	end
	check.eq(t.st, "loop")
	check.eq(heard(t.lp), 1)
	return jump, quiet, t
end

check.run("join: a freeze that ends just before the intro file does: the loop file is moved to the same place first", function()
	for len = 3.40, 3.94, 0.02 do
		local jump, quiet, t = freeze(12.03, len)
		check.eq(jump < 0.03, true, ("freeze %.2f s: jumps %.3f s"):format(len, jump))
		check.eq(quiet < 0.04, true, ("freeze %.2f s: silent for %.3f s"):format(len, quiet))
		check.eq(math.abs(t.off) < 0.03, true, "and the log has the real gap: " .. t.off)
	end
end)

check.run("join: a freeze past the end of the intro file: the loop file goes on where the intro ended", function()
	for _, len in ipairs({ 4.1, 5, 9 }) do
		local jump, _, t = freeze(12.03, len, 16 - 12.03 + 0.05) -- it played on to 16 s, then nothing
		check.eq(jump < 0.15, true, ("freeze %.2f s: jumps %.3f s"):format(len, jump))
		check.eq(t.off, 0)
	end
end)

check.run("join: the same freeze while the loop file already runs: it is left where it is", function()
	local t = newTrack()
	t:restart()
	t:resume()
	playTrack(t, 13, 1 / 60)
	local seeks = t.lp.seeks
	run(9); t:tick(1)
	check.eq(t.lp.seeks, seeks)
	check.near(t.lp.pos, 12, 0.1)
	check.eq(t.st, "loop")
end)

check.run("join: paused at any moment, it still joins aligned and nothing sounds while paused", function()
	for _, at in ipairs({ 5, 11.9, 12.02, 12.3, 13.9, 14.03, 14.1, 18 }) do
		local t = newTrack()
		t:restart()
		t:resume()
		playTrack(t, at, 1 / 60)
		t:pause()
		local a, b = t.a.pos, t.lp.pos
		run(5)
		t:tick(1)
		check.eq(heard(t.a) + heard(t.lp), 0)
		check.eq(t.a.pos == a and t.lp.pos == b, true, "kept its place at " .. at)
		t:resume()
		playTrack(t, 20, 1 / 60)
		check.eq(t.st, "loop")
		check.near(t.off, 0, 0.0001, "paused at " .. at)
	end
end)

check.run("restart after the join: from 0 s, silent until told, joins again", function()
	local t = newTrack()
	t:restart()
	t:resume()
	playTrack(t, 20, 1 / 60)
	t:restart()
	check.eq(t.a.pos, 0)
	check.eq(heard(t.lp), 0)
	t:resume()
	playTrack(t, 20, 1 / 60)
	check.eq(t.st, "loop")
	check.near(t.off, 0, 0.0001)
end)

-- the director
local function world(same)
	all = {}
	local w = { logs = {}, now = 0 }
	local f, b = newTrack(), not same and newTrack() or nil
	w.f, w.b = f, b
	w.d = Music.director(f, b, function(s) w.logs[#w.logs + 1] = s end)
	function w:go(sec, want, battle, vol) -- want: true = Sora, false = not Sora, "dead"
		want = want == true and "sora" or want or "other"
		local n = math.max(1, math.floor(sec * 60 + 0.5))
		for _ = 1, n do
			run(1 / 60)
			self.d:tick(1 / 60, want, battle, vol or 1)
		end
	end
	return w
end
local function level(t) return t.a.st == 1 and t.a.vol or t.lp.st == 1 and t.lp.vol or 0 end

check.run("director: the field track starts at full volume at once (KH2's 75 % is in the volume it is given)", function()
	local w = world()
	w:go(1, false, false)
	check.eq(w.f.a.plays, 0, "not Sora: nothing plays")
	w:go(1 / 60, true, false)
	check.eq(level(w.f), 1)
	w:go(1, true, false, 0.5)
	check.eq(level(w.f), 0.5, "the volume setting acts at once")
	check.eq(w.b.a.plays, 0)
end)

check.run("director: a fight: field 2 s down and paused, battle from 0 s up in 1 s; and back 3 s / 2 s", function()
	local w = world()
	w:go(5, true, false)
	w:go(0.5, true, true)
	check.near(level(w.f), 0.75, 0.02)
	check.near(level(w.b), 0.5, 0.02)
	w:go(0.5, true, true)
	check.near(level(w.b), 1, 0.02)
	w:go(1.1, true, true)
	check.eq(w.f.a.st, 2, "field paused")
	local kept = w.f.a.pos
	check.near(kept, 7, 0.1)
	w:go(3, true, true)
	check.eq(w.f.a.pos, kept)
	w:go(1, true, false)
	check.near(level(w.b), 2 / 3, 0.02)
	check.near(level(w.f), 0.5, 0.02)
	check.near(w.f.a.pos, kept + 1, 0.1, "goes on from its pause")
	w:go(2.1, true, false)
	check.eq(level(w.b), 0)
	check.eq(level(w.f), 1)
end)

check.run("director: a new fight inside the fades: battle starts over, the field turns round where it is", function()
	local w = world()
	w:go(5, true, false)
	w:go(1, true, true)    -- field at 0.5
	w:go(0.5, true, false) -- up again from 0.5 over the full 2 s
	check.near(level(w.f), 0.625, 0.02)
	check.eq(w.f.a.plays, 1, "never stopped")
	check.near(w.b.a.pos, 1.45, 0.1)
	w:go(1 / 60, true, true)
	check.near(w.b.a.pos, 0, 0.02, "from 0 s")
	check.near(level(w.b), 0, 0.02)
	w:go(3, true, true)
	check.eq(level(w.b), 1)
	check.eq(level(w.f), 0)
end)

check.run("director: a one-tick correction of the battle mode at a fight's end does not start battle over", function()
	local w = world()
	w:go(5, true, false)
	w:go(8, true, true)
	local pos = w.b.a.pos
	w:go(1 / 60, true, false)
	w:go(1 / 60, true, true)
	check.near(w.b.a.pos, pos + 2 / 60, 0.001, "goes on")
	w:go(1 / 60, true, false)
	w:go(1, true, false)
	check.near(w.b.a.pos, pos + 1 + 3 / 60, 0.001)
	check.near(level(w.b), 2 / 3, 0.02, "and goes out in KH2's 3 s")
	check.eq(w.b.a.plays, 1)
	w:go(5, true, false)
	w:go(1 / 60, true, true)
	check.near(w.b.a.pos, 0, 0.02, "a real new fight starts it from 0 s")
end)

check.run("director: a one-tick end in the middle of a fight: battle keeps its place and its level", function()
	local w = world()
	w:go(5, true, false)
	w:go(8, true, true)
	local pos = w.b.a.pos
	w:go(1 / 60, true, false)
	w:go(0.5, true, true)
	check.near(w.b.a.pos, pos + 0.5 + 1 / 60, 0.001)
	check.near(level(w.b), 1, 0.02)
	check.eq(level(w.f) < 0.02, true)
end)

check.run("director: the same track for both: a fight changes nothing", function()
	local w = world(true)
	w:go(2, true, false)
	w:go(4, true, true)
	check.eq(level(w.f), 1)
	check.eq(w.f.a.plays, 1)
end)

check.run("director: death in a fight: both out in 4 s; back = the field from 0 s, 20/240 s (KH2's Continue)", function()
	local w = world()
	w:go(5, true, false)
	w:go(1, true, true)
	w:go(1, "dead", true)
	check.near(level(w.b), 0.75, 0.02)
	check.near(level(w.f), 0.375, 0.02)
	w:go(3.1, "dead", true)
	check.eq(level(w.b) + level(w.f), 0)
	check.eq(w.f.a.st == 2 and w.b.a.st == 2, true, "both paused")
	w:go(1 / 60, true, false)
	check.near(w.f.a.pos, 0, 0.001, "from the start")
	w:go(0.1, true, false)
	check.eq(level(w.f), 1)
	check.eq(level(w.b), 0)
	check.eq(w.logs[3], "dead")
	check.eq(w.logs[4], "field start")
end)

check.run("director: back before the 4 s are over: the same, and the battle track still goes out", function()
	local w = world()
	w:go(5, true, false)
	w:go(1.5, true, true)
	w:go(1, "dead", true)
	w:go(0.5, true, false)
	check.near(w.f.a.pos, 0.45, 0.06)
	check.eq(level(w.f), 1)
	check.near(level(w.b), 0.375, 0.03)
	w:go(0.6, true, false)
	check.eq(level(w.b), 0)
end)

check.run("director: dead, then no longer Sora, then Sora again: from 0 s", function()
	local w = world()
	w:go(5, true, false)
	w:go(1, "dead", false)
	w:go(9, false, false)
	w:go(0.2, true, false)
	check.near(w.f.a.pos, 0.15, 0.06)
	check.eq(level(w.f), 1)
end)

check.run("director: not Sora any more: both out in 1 s and paused; back = the field goes on, 20/240 s", function()
	local w = world()
	w:go(5, true, false)
	w:go(0.5, true, true)
	w:go(0.5, false, true)
	check.near(level(w.b), 0.25, 0.02)
	w:go(0.6, false, true)
	check.eq(level(w.b) + level(w.f), 0)
	check.eq(w.f.a.st == 2 and w.b.a.st == 2, true, "both paused")
	local kept = w.f.a.pos
	w:go(10, false, true)
	check.eq(w.f.a.pos, kept)
	w:go(0.1, true, false)
	check.eq(level(w.f), 1)
	check.near(w.f.a.pos, kept + 0.05, 0.06)
	check.eq(level(w.b), 0)
end)

check.run("director: stop releases all four channels; a channel that died is reported once", function()
	local w = world()
	w:go(1, true, true)
	w.d:stop()
	for _, c in ipairs(all) do check.eq(c.gone, true) end
	w = world()
	w:go(1, true, false)
	check.eq(w.d:ok(), true)
	w.b.lp.gone = true
	check.eq(w.d:ok(), false)
end)

check.run("director: logs the switches and the join", function()
	local w = world()
	w:go(20, true, false)
	w:go(1, true, true)
	w:go(1, true, false)
	w:go(2, false, false)
	check.eq(w.logs[1], "field start")
	check.eq(w.logs[2]:match("^join t off=%-?0%.0%d+ms$") ~= nil, true, w.logs[2])
	check.eq(w.logs[3], "battle")
	check.eq(w.logs[4], "field")
	check.eq(w.logs[5], "leave")
end)

check.run("songs: every one, those the list is for first", function()
	local t = { sets = { { id = "tt", name = "Twilight Town", field = "052", battle = "053" } }, tracks = { ["052"] = {}, ["053"] = {}, ["188"] = {}, ["146"] = {}, ["999"] = {} } }
	local function names(first) local o = {}; for _, s in ipairs(Music.songs(t, first)) do o[#o + 1] = s.name end; return table.concat(o, "|") end
	check.eq(names(), "The Afternoon Streets (Twilight Town)|Working Together (Twilight Town)|One-Winged Angel (boss)|Roxas (story)|Song 999 (other)")
	check.eq(names({ "boss", "battle" }), "One-Winged Angel (boss)|Working Together (Twilight Town)|The Afternoon Streets (Twilight Town)|Roxas (story)|Song 999 (other)")
	t.sets[2] = { id = "mt", name = "Mysterious Tower", field = "146", battle = "053" }
	check.eq(names(), "The Afternoon Streets (Twilight Town)|Working Together (Twilight Town)|One-Winged Angel (boss)|Roxas (Mysterious Tower)|Song 999 (other)", "a song of two pairs has the first one's name")
	check.eq(#Music.songs(nil), 0); check.eq(#Music.songs({}), 0)
end)

check.run("pick: the chosen set, else the first; nil when a track is missing", function()
	local t = { sets = { { id = "tt", field = "052", battle = "053" }, { id = "hb", field = "152", battle = "153" } },
		tracks = { ["052"] = {}, ["053"] = {}, ["152"] = {} } }
	check.eq(Music.pick(t, "tt").id, "tt")
	check.eq(Music.pick(t, "").id, "tt")
	check.eq(Music.pick(t, "zz").id, "tt")
	check.eq(Music.pick(t, "hb"), nil)
	check.eq(Music.pick({}, "tt"), nil)
	check.eq(Music.pick(nil, "tt"), nil)
end)

-- the Twilight Town map (town plan Task 11): what kh2sora_music and kh2sora_town_music mean there
check.run("Music.mode: his setting, the town, the town's music", function()
	for _, r in ipairs({
		-- setting, in the town: music 1, music 0, elsewhere
		{ 0, "off", "off", "off" },
		{ -1, "all tt", "boss", "boss" },
		{ 1, "all", "all", "all" },
	}) do
		local function m(...) local mode, set = Music.mode(...); return set and mode .. " " .. set or mode end
		check.eq(m(r[1], true, true), r[2], r[1] .. " town, its music")
		check.eq(m(r[1], true, false), r[3], r[1] .. " town, without")
		check.eq(m(r[1], false, true), r[4], r[1] .. " elsewhere"); check.eq(m(r[1], false, false), r[4], r[1] .. " elsewhere, without")
	end
end)

check.run("Music.world: exactly that world's own pair, never another one in its place", function()
	local gen = { sets = { { id = "hb", field = "001", battle = "002" }, { id = "tt", field = "003", battle = "004" } }, tracks = { ["001"] = {}, ["002"] = {}, ["003"] = {}, ["004"] = {} } }
	check.eq(Music.world(gen, "tt").field, "003")
	check.eq(Music.world(gen, "xx"), nil, "pick would give the first one")
	gen.tracks["004"] = nil; check.eq(Music.world(gen, "tt"), nil, "a song is missing")
	check.eq(Music.world(nil, "tt"), nil); check.eq(Music.world({}, "tt"), nil)
end)
