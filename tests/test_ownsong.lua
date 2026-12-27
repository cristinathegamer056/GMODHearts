-- core/ownsong.lua: names, limits, the loop's text file, the list, and the track on simulated channels (they behave as measured in game: test_music.lua)
local check = require("lib.check")
local Own = require("kh2sora.core.ownsong")
local Music = require("kh2sora.core.music")

local all, delays, di = {}, { 0.0579, 0.0413, 0.0500, 0.0434 }, 0
local function channel(len, loops)
	local c = { pos = 0, len = len, loops = loops, st = 0, wait = 0, vol = 1, rate = 1 }
	function c:IsValid() return not self.gone end
	function c:Play() if self.st ~= 1 then di = di % #delays + 1; self.wait = delays[di]; self.st = 1 end end
	function c:Pause() if self.st == 1 then self.st = 2 end end
	function c:Stop() self.st = 0; self.gone = true end
	function c:GetState() return self.st end
	function c:GetTime() return self.pos end
	function c:SetTime(t) self.pos = t end
	function c:SetVolume(v) self.vol = v end
	function c:SetPlaybackRate(r) self.rate = r end
	function c:run(dt)
		if self.st ~= 1 or self.gone then return end
		local w = math.min(self.wait, dt)
		self.wait = self.wait - w
		self.pos = self.pos + (dt - w) * self.rate
		if self.pos >= self.len then if self.loops then self.pos = self.pos % self.len else self.pos, self.st = self.len, 0 end end
	end
	all[#all + 1] = c
	return c
end
local function run(dt) for _, c in ipairs(all) do c:run(dt) end end
local function heard(c) return c.st == 1 and c.wait == 0 and c.vol or 0 end

check.run("names: what can be picked, and what to do about the rest", function()
	for _, n in ipairs({ "song.mp3", "My Song (2).OGG", "a_b-c'd & e!.wav", "01. x.mp3" }) do check.eq(Own.bad_name(n), nil, n) end
	for _, n in ipairs({ "l\195\169.mp3", "a\"b.ogg", "../x.mp3", "a\\b.mp3", "a|b.mp3", "a;b.mp3", "..mp3", " a.mp3", ("a"):rep(200) .. ".mp3" }) do check.eq(Own.bad_name(n), "rename it with plain letters and numbers", n) end
	for _, n in ipairs({ "readme.txt", "x.flac", "mp3", "" }) do check.eq(Own.is_song(n), false, n); check.eq(type(Own.bad_name(n)), "string") end
	check.eq(Own.file(Own.key("a b.mp3")), "a b.mp3"); check.eq(Own.file("188"), nil); check.eq(Own.file(""), nil); check.eq(Own.file(nil), nil)
	check.eq(Own.loop_file("a.b.ogg"), "a.b.txt")
end)

check.run("limits", function()
	check.eq(Own.too_big(1e6), nil); check.eq(Own.too_big(1e8), nil); check.eq(Own.too_big(1.1e8):find("bigger than 100 MB", 1, true) ~= nil, true)
	check.eq(Own.bad_length(200), nil); for _, s in ipairs({ 0, -1, 0 / 0, 2, 1801 }) do check.eq(type(Own.bad_length(s)), "string", tostring(s)) end
	check.eq(type(Own.bad_length(nil)), "string")
end)

check.run("the loop's text file: as a player may write it; what does not work is said", function()
	for _, t in ipairs({ "start 12.5\r\nend 95.25", "START = 12,5\nEnd: 1:35.25", "\239\187\191start:12.5s\n\nend 95.25 s\n" }) do
		local l = Own.loop(t, 120); check.near(l.from, 12.5, 1e-9, t); check.near(l.to, 95.25, 1e-9, t)
	end
	check.near(Own.loop("start 0\nend 120.4", 120).to, 120, 1e-9, "a rounded end")
	for t, w in pairs({ [""] = "two lines", ["start 5"] = "two lines", ["start x\nend 9"] = "two lines", ["start 5\nend 200"] = "after the end", ["start 50\nend 52"] = "at least", ["start 60\nend 10"] = "at least" }) do
		local l, why = Own.loop(t, 120); check.eq(l, nil, t); check.eq(why:find(w, 1, true) ~= nil, true, why)
	end
	check.near(Own.loop("start 180\nend 600", 700).from, 180, 1e-9); local l, why = Own.loop("start 181\nend 600", 700); check.eq(l, nil); check.eq(why:find("first 3 minutes", 1, true) ~= nil, true, "a far start point stops the game at every round")
	for l in Own.README:gmatch("[^\r\n]+") do check.eq(#l <= 100, true, l) end
	check.near(Own.loop(Own.README, 120).to, 95.25, 1e-9, "the readme's own example works as it stands")
end)

check.run("the list: KH2's first, a name that cannot play is grey, the chosen one stays when its file is gone", function()
	local o = Own.options({ { "a.mp3" }, { "\195\169.mp3", "rename it" } }, "")
	check.eq(#o, 3); check.eq(o[1][1], ""); check.eq(o[2].grey, nil); check.eq(o[3].grey, "rename it")
	o = Own.options({ { "a.mp3" } }, "gone.ogg"); check.eq(o[3][1], "gone.ogg"); check.eq(o[3].grey, "not in the folder")
	check.eq(#Own.options({ { "a.mp3" } }, "a.mp3"), 2)
end)

check.run("the whole file: from 0 s, repeats by itself, its own volume factor; restart after a defeat", function()
	local c = channel(20, true)
	local t = Own.track(c, nil, nil, 0.75, "x")
	t:restart(); check.eq(c.vol, 0); check.eq(c.st, 0); t:resume()
	for _ = 1, 60 * 45 do run(1 / 60); check.eq(t:tick(0.8), nil) end
	check.near(c.vol, 0.6, 1e-9); check.near(c.pos, 45 % 20, 0.1); check.eq(t:valid(), true)
	t:pause(); check.eq(c.st, 2); t:restart(); check.eq(c.pos, 0); t:stop(); check.eq(c.gone, true)
end)

check.run("a file that keeps ending at once is broken: no endless tries", function()
	for _, two in ipairs({ false, true }) do
		local a, b = channel(0.001), two and channel(0.001) or nil
		local t = Own.track(a, b, two and { from = 10, to = 60 } or nil)
		t:restart(); t:resume()
		for _ = 1, 100 do run(1 / 60); t:tick(1) end
		check.eq(t:valid(), false, tostring(two))
	end
end)

for _, fps in ipairs({ 30, 60, 144 }) do
	check.run("loop points at " .. fps .. " fps: three rounds, each join within 0.1 ms, never silent, never past the end", function()
		local a, b = channel(200), channel(200)
		local t = Own.track(a, b, { from = 12.5, to = 40 })
		t:restart(); t:resume()
		local joins, now = 0, 0
		while joins < 3 and now < 200 do
			run(1 / fps); now = now + 1 / fps
			local off = t:tick(1)
			if off then joins = joins + 1; check.near(off, 0, 0.0001, "join " .. joins); check.near(now, 40 + (joins - 1) * 27.5, 0.2, "in time") end
			if now > 0.1 then check.near(heard(a) + heard(b), 1, 1e-6, "one song's level at " .. now) end
			for _, c in ipairs({ a, b }) do if heard(c) > 0.01 then check.eq(c.pos <= 40 + 2 / fps + 0.01, true, c.pos) end end
		end
		check.eq(joins, 3)
	end)
end

check.run("loop points at the file's ends and near its start: goes on without a hole that lasts", function()
	for _, l in ipairs({ { 0, 30 }, { 0.02, 30 }, { 0.4, 29.9 }, { 2, 30 } }) do
		local a, b = channel(30), channel(30)
		local t = Own.track(a, b, { from = l[1], to = l[2] })
		t:restart(); t:resume()
		local hole, worst, joins = 0, 0, 0
		for k = 1, 60 * 100 do
			run(1 / 60)
			if t:tick(1) then joins = joins + 1 end
			hole = k > 6 and heard(a) + heard(b) < 0.5 and hole + 1 / 60 or 0
			worst = math.max(worst, hole)
		end
		check.eq(joins, 3, l[1]); check.eq(worst <= 0.07, true, l[1] .. ": " .. worst); check.eq(t:valid(), true)
	end
end)

check.run("a freeze of the game over the join, and a pause in the middle of it", function()
	for _, f in ipairs({ 0.5, 2.9, 4, 12 }) do
		local a, b = channel(45), channel(45)
		local t = Own.track(a, b, { from = 12.5, to = 40 })
		t:restart(); t:resume()
		local now = 0
		while now < 36.5 do run(1 / 60); now = now + 1 / 60; t:tick(1) end
		run(f)
		local n = t:tick(1) and 1 or 0
		for _ = 1, 60 * 8 do run(1 / 60); if t:tick(1) then n = n + 1 end end
		check.eq(n, 1, f); check.eq(t.a.pos < 40, true, f); check.near(heard(a) + heard(b), 1, 1e-6, "sounds again after " .. f)
	end
	local a, b = channel(200), channel(200)
	local t = Own.track(a, b, { from = 12.5, to = 40 })
	t:restart(33); t:resume()
	for _ = 1, 60 * 5 do run(1 / 60); t:tick(1) end
	t:pause(); for _ = 1, 60 do run(1 / 60); t:tick(1) end
	check.eq(heard(a) + heard(b), 0); t:resume()
	local off
	for _ = 1, 60 * 4 do run(1 / 60); off = t:tick(1) or off end
	check.near(off, 0, 0.0001)
end)

check.run("under KH2's director: starts at full level, defeat 4 s out and from 0 s again, leaving 1 s", function()
	local c = channel(100, true)
	local d = Music.director(Own.track(c, nil, nil, 1, "x"), nil)
	local function go(s, who) for _ = 1, s * 60 do run(1 / 60); d:tick(1 / 60, who, true, 0.75) end end
	go(5, "sora"); check.near(c.vol, 0.75, 1e-6); check.near(c.pos, 5, 0.1)
	go(2, "dead"); check.near(c.vol, 0.375, 0.02); go(3, "dead"); check.eq(c.st, 2)
	go(1, "sora"); check.near(c.vol, 0.75, 1e-6); check.near(c.pos, 1, 0.1)
	d.hush = true; go(1, "sora"); check.eq(c.vol, 0); d.hush = false; go(1, "sora"); check.near(c.vol, 0.75, 1e-6)
	go(1.1, "other"); check.eq(c.st, 2); check.eq(d:ok(), true); d:stop(); check.eq(d:ok(), false)
end)
