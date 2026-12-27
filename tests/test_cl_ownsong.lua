-- cl_ownsong.lua with cl_music.lua under small GMod stubs (no game): his own song in Sephiroth's fight from start to end, everything that can go wrong with the
-- file, the switch in the fight, the test play, and that nothing happens at all while the setting is KH2's own.
local check = require("lib.check")
local ROOT = "addon/kh2sora/lua/kh2sora/"
local hooks, cvars, wait, chans, logs, files, said, now, me, gen, disk, cmds, touched, made, fails
local SEPH = { GetBossName = function() return "sephiroth" end }
local DIR = "kh2sora/music/"

local function boot(o)
	o = o or {}
	hooks, wait, chans, logs, files, said, now, disk, cmds, touched, made, fails = {}, {}, {}, {}, {}, {}, 0, {}, {}, 0, {}, {}
	cvars = { kh2sora_feature_music = "1", kh2sora_music = o.music or "-1", kh2sora_town_music = "1", kh2sora_music_volume = "1", kh2sora_music_set = "", kh2sora_music_field = "", kh2sora_music_battle = "" }
	me = { sora = true, alive = true, GetNW2Int = function(_, _, d) return d end, GetKS_bmode = function() return 0 end, Alive = function(s) return s.alive end,
		GetNW2Entity = function(s) return s.boss end, GetNW2Float = function(_, _, d) return d end }
	gen = { v = 1, sets = { { id = "tt", name = "Twilight Town", field = "052", battle = "052" } }, tracks = {} }
	for _, n in ipairs({ "052", not o.no188 and "188" or nil }) do gen.tracks[n] = { intro = "sound/kh2sora_music/" .. n .. "_i.ogg", loop = "sound/kh2sora_music/" .. n .. "_l.ogg", rate = 48000, loop_start = 480000, loop_len = 2880000 } end
	gen.level = o.level
	_G.CLIENT, _G.SERVER = true, false
	_G.GetConVar = function(n)
		if cvars[n] == nil then return nil end
		return { GetBool = function() return tonumber(cvars[n]) ~= 0 end, GetFloat = function() return tonumber(cvars[n]) end, GetString = function() return cvars[n] end }
	end
	_G.CreateClientConVar = function(n, d, keep, sent) made[n] = { d, keep, sent }; cvars[n] = cvars[n] or d; return GetConVar(n) end
	_G.hook = { Add = function(ev, id, fn) hooks[ev] = hooks[ev] or {}; hooks[ev][id] = fn end, Remove = function(ev, id) if hooks[ev] then hooks[ev][id] = nil end end }
	_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
	_G.gui = {}
	_G.system = { IsLinux = function() return o.linux or false end }
	_G.IsValid = function(e) return type(e) == "table" and not e.gone end
	_G.LocalPlayer = function() return me end
	_G.SysTime = function() return now end
	_G.RealTime = _G.SysTime
	_G.CurTime = _G.SysTime
	local function t(p, d) check.eq(d, "DATA"); if p:find(DIR, 1, true) then touched = touched + 1 end; return disk[p] end
	_G.file = { Exists = function(p, d) return t(p, d) ~= nil end, Size = function(p, d) local f = t(p, d); return type(f) == "table" and f.size or f and #f or 0 end,
		Read = function(p, d) local f = t(p, d); return type(f) == "string" and f or nil end, CreateDir = function(p) disk[p] = disk[p] or "dir" end, Write = function(p, s) disk[p] = s end,
		Find = function(p, d) touched = touched + 1; local l = {}; for k in pairs(disk) do if k:find(DIR, 1, true) then l[#l + 1] = k:sub(#DIR + 1) end end; return l, {} end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.sound = { PlayFile = function(path, flags, cb)
		files[#files + 1] = path; check.eq(flags, "noplay noblock")
		wait[#wait + 1] = function()
			local d = disk[(path:gsub("^data/", ""))]
			if path:find("^data/") and (not d or d.broken) then return cb(nil, 41, "BASS_ERROR_FILEFORM") end
			local c = { st = 0, pos = 0, vol = 1, path = path, len = d and d.len or 1000 }
			function c:IsValid() return not self.gone end
			function c:Play() self.st = 1 end
			function c:Pause() if self.st == 1 then self.st = 2 end end
			function c:Stop() self.gone = true; self.st = 0 end
			function c:GetState() return self.st end
			function c:GetTime() return self.pos end
			function c:GetLength() return self.len end
			function c:SetTime(x) self.pos = x end
			function c:SetVolume(v) self.vol = v end
			function c:SetPlaybackRate() end
			function c:EnableLooping(on) self.loops = on end
			chans[#chans + 1] = c
			cb(c)
		end
	end }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, OwnLine = function(s) said[#said + 1] = s end, IsSora = function(p) return p.sora end,
		GenLoad = { when = function(_, _, _, fn) fn(not o.nogen and gen or nil) end } }
	if not o.without then dofile(ROOT .. "cl_ownsong.lua") end
	dofile(ROOT .. "cl_music.lua")
	if o.song then cvars.kh2sora_song_sephiroth = o.song end
	disk[DIR .. "my song.mp3"] = { size = 5e6, len = 100 }
end
local function frames(n, menu) -- menu: the pause menu holds the game (no Think)
	for _ = 1, n do
		now = now + 1 / 60
		for _, c in ipairs(chans) do if c.st == 1 then c.pos = c.pos + 1 / 60; if c.pos >= c.len then if c.loops then c.pos = c.pos % c.len else c.pos, c.st = c.len, 0 end end end end
		for _, ev in ipairs({ not menu and "Think" or "-", "DrawOverlay" }) do local l = {}; for _, f in pairs(hooks[ev] or {}) do l[#l + 1] = f end; for _, f in ipairs(l) do f() end end
	end
end
local function loaded() for _ = 1, 3 do local w = wait; wait = {}; for _, f in ipairs(w) do f() end end end
local function chan(name) for _, c in ipairs(chans) do if c.path:find(name, 1, true) and not c.gone then return c end end end
local function alive() local n = 0; for _, c in ipairs(chans) do if not c.gone then n = n + 1 end end return n end
local function fight() me.boss = SEPH; frames(1); loaded(); frames(5) end

check.run("KH2's own (the default): the same files, lines and levels as without this at all, and the folder is never asked for", function()
	local function play(o)
		boot(o); local vols = {}
		local function go(n) for _ = 1, n do frames(1); for _, c in ipairs(chans) do vols[#vols + 1] = ("%s %.17g %d %.17g"):format(c.path, c.vol, c.st, c.pos) end end end
		go(30); loaded(); go(30); me.boss = SEPH; go(1); loaded(); go(200); me.alive = false; go(300); me.alive = true; go(100); me.boss = nil; go(1); loaded(); go(100)
		return table.concat(files, "|") .. table.concat(logs, "|") .. table.concat(vols, "|") .. #said
	end
	for _, m in ipairs({ "-1", "1" }) do
		local a = play({ music = m, without = true }); local b = play({ music = m }); check.eq(a == b, true); check.eq(touched, 0); check.eq(a:find("188_i", 1, true) ~= nil, true)
	end
	check.eq(table.concat({ made.kh2sora_song_sephiroth[1], tostring(made.kh2sora_song_sephiroth[2]), tostring(made.kh2sora_song_sephiroth[3]) }, ","), ",true,false", "saved, never sent to the server")
end)

check.run("his song from the fight's first frame to its last: level, pause menu, defeat, finish scene, the next fight", function()
	for _, level in ipairs({ false, 0.75 }) do
		boot({ song = "my song.mp3", level = level or nil }); cvars.kh2sora_music_volume = "0.5"
		frames(30); check.eq(#files, 0); me.boss = SEPH; frames(1); check.eq(files[1], "data/kh2sora/music/my song.mp3", "at once"); loaded(); frames(6)
		check.eq(#files, 1, "KH2's is not loaded"); local c = chan("my song"); check.eq(c.loops, true); check.near(c.pos, 0.1, 0.03, "from its start"); check.near(c.vol, 0.375, 1e-9, "his volume, a PS2 build too")
		check.eq(KH2Sora.MusicStatus(), "Playing: my song.mp3")
		frames(60, true); check.near(c.pos, 1.1, 0.05, "the pause menu changes nothing"); cvars.kh2sora_music_volume = "1"; frames(1, true); check.near(c.vol, 0.75, 1e-9)
		me.alive = false; frames(120); check.near(c.vol, 0.375, 0.01, "a defeat: out in 4 s"); frames(150); check.eq(c.st, 2); me.alive = true; frames(6); check.near(c.pos, 0.1, 0.03, "Continue: from the start"); check.near(c.vol, 0.75, 1e-9)
		me.boss = nil; local held = true; KH2Sora.BossFinishSong = function() return held and "188" or nil end; frames(60); check.near(c.vol, 0.75, 1e-9, "through the finish scene"); held = false
		frames(30); check.near(c.vol, 0.375, 0.03, "out in 1 s"); frames(40); check.eq(alive(), 0); check.eq(#said, 0)
		fight(); check.eq(#files, 2); check.near(chan("my song").pos, 0.1, 0.05, "a new fight: from the start")
	end
end)

check.run("other bosses, no fight, music off, not Sora: his file is not touched", function()
	boot({ song = "my song.mp3" }); gen.tracks["066"] = gen.tracks["188"]; me.boss = { GetBossName = function() return "roxas" end }; frames(5); check.eq(files[1]:find("188_i", 1, true) ~= nil, true); check.eq(touched, 0)
	for _, k in ipairs({ "kh2sora_music", "kh2sora_feature_music" }) do boot({ song = "my song.mp3" }); cvars[k] = "0"; me.boss = SEPH; frames(30); check.eq(#files, 0) end
	boot({ song = "my song.mp3" }); me.sora = false; me.boss = SEPH; frames(30); check.eq(#files, 0)
end)

check.run("what can be wrong with the file: one plain message, KH2's song in the same fight, a new try in the next one", function()
	local bad = { ["gone.mp3"] = { nil, "not in the folder" }, ["broken.ogg"] = { { broken = true }, "cannot play it" }, ["long.wav"] = { { len = 5000 }, "longer than 30 minutes" }, ["short.wav"] = { { len = 1 }, "shorter than 5" },
		["huge.wav"] = { { size = 9e8, len = 100 }, "bigger than" }, ["\195\169.mp3"] = { { len = 100 }, "rename it" }, ["../../x.mp3"] = { { len = 100 }, "rename it" }, ["a|b.mp3"] = { { len = 100 }, "rename it" }, ["x.exe"] = { { len = 100 }, "not an .mp3" } }
	for name, b in pairs(bad) do
		boot({ song = name }); disk[DIR .. name] = b[1]
		fight(); frames(3); loaded(); frames(100)
		check.eq(#said, 1, name); check.eq(said[1]:find(b[2], 1, true) ~= nil, true, said[1]); check.eq(said[1]:find("You hear Kingdom Hearts II's song.", 1, true) ~= nil, true)
		check.near(chan("188_i").vol, 0.75, 1e-9, name); check.eq(alive(), 2, name); check.eq(table.concat(logs, "|"):find("MUSIC ERROR", 1, true), nil)
		me.boss = nil; frames(80); check.eq(alive(), 0); disk[DIR .. name] = { len = 100 }
		fight(); frames(3); loaded(); frames(5); check.eq(#said, ({ ["gone.mp3"] = 1, ["broken.ogg"] = 1, ["long.wav"] = 1, ["short.wav"] = 1, ["huge.wav"] = 1 })[name] or 2, name .. ": the next fight tries again")
	end
	boot({ song = "Big.mp3", linux = true }); disk[DIR .. "Big.mp3"] = { broken = true }; fight(); check.eq(said[1]:find("small letters", 1, true) ~= nil, true)
end)

check.run("mended in the fight and picked again: it is tried again (review m2); readme.txt is nobody's loop file (m3)", function()
	boot({ song = "my song.mp3" }); disk[DIR .. "my song.mp3"] = { broken = true }; fight(); frames(3); loaded(); frames(80); check.eq(#said, 1); check.eq(chan("my song"), nil)
	disk[DIR .. "my song.mp3"] = { len = 100 }; frames(30); check.eq(chan("my song"), nil, "not by itself: no endless tries")
	cvars.kh2sora_song_sephiroth = ""; frames(2); loaded(); cvars.kh2sora_song_sephiroth = "my song.mp3"; frames(2); loaded(); frames(80); check.near(chan("my song").vol, 0.75, 1e-9); check.eq(#said, 1); check.eq(alive(), 1)
	boot({ song = "Readme.mp3" }); disk[DIR .. "Readme.mp3"] = { len = 100 }; cmds.kh2sora_song_folder(); disk[DIR .. "Readme.txt"] = disk[DIR .. "readme.txt"]; fight(); check.eq(#files, 1); check.eq(chan("Readme").loops, true)
end)

check.run("it dies in the middle of the fight (deleted, the disk is gone): KH2's song goes on in its place", function()
	boot({ song = "my song.mp3" }); fight(); disk[DIR .. "my song.mp3"] = nil; frames(60); check.eq(#said, 0, "an open file plays on")
	chan("my song").gone = true; frames(3); loaded(); frames(100); check.eq(#said, 1); check.near(chan("188_i").vol, 0.75, 1e-9); check.eq(alive(), 2)
end)

check.run("a channel of KH2's own song dies in the fight: it starts again, once; the next fight has its own try", function()
	for _, k in ipairs({ 1, 2 }) do
		boot(); if k == 2 then me.boss = SEPH; frames(1); loaded(); frames(5); chan("188_l").gone = true; frames(3); loaded(); frames(5); chan("188_i").gone = true; frames(60); me.boss = nil; frames(80) end
		fight(); frames(60); local n = #files; chan("188_i").gone = true; frames(3); loaded(); frames(60)
		check.eq(#files, n + 2); check.near(chan("188_i").vol, 0.75, 1e-9); check.eq(alive(), 2, "the other half of the old one is stopped"); check.eq(#said, 0)
		check.eq(table.concat(logs, "|"):find("MUSIC boss song: a channel died, again from its start", 1, true) ~= nil, true)
		chan("188_l").gone = true; frames(300); loaded(); frames(60); check.eq(#files, n + 2, "no endless tries"); check.eq(alive(), 0); check.eq(KH2Sora.MusicStatus(), "Error, see the console")
	end
end)

check.run("changed in the fight: KH2's comes in from its start while his goes out in 1 s, and back", function()
	boot({ song = "my song.mp3" }); fight(); frames(60); cvars.kh2sora_song_sephiroth = ""; frames(1); loaded(); frames(30)
	check.near(chan("my song").vol, 0.375, 0.03); check.near(chan("188_i").vol, 0.75, 1e-9); frames(40); check.eq(chan("my song"), nil)
	cvars.kh2sora_song_sephiroth = "my song.mp3"; frames(1); loaded(); frames(70); check.near(chan("my song").vol, 0.75, 1e-9); check.eq(alive(), 1); check.eq(#said, 0)
	cvars.kh2sora_music = "0"; frames(1); check.eq(alive(), 0, "music off")
end)

check.run("a build without this song, or without any music: his own plays; it fails: silence, and the message says so", function()
	for _, o in ipairs({ { nogen = true }, { nogen = true, music = "1" }, { no188 = true } }) do
		o.song = "my song.mp3"; boot(o); frames(20); loaded(); frames(20); local before = #files
		fight(); check.near(chan("my song").vol, 0.75, 1e-9); check.eq(#files, before + 1); me.boss = nil; frames(80); check.eq(chan("my song"), nil)
		if o.nogen then check.eq(KH2Sora.MusicStatus(), "Not in your build"); check.eq(#KH2Sora.MusicSongs(), 0); check.eq(alive(), 0) end
		o.song = "gone.mp3"; boot(o); fight(); frames(60); check.eq(#said, 1); check.eq(said[1]:find("This fight has no music.", 1, true) ~= nil, true); check.eq(alive(), 0)
		check.eq(table.concat(logs, "|"):find("MUSIC ERROR", 1, true), nil)
	end
end)

check.run("a text file with loop points: two channels on the file; a wrong one: the whole song repeats, and it is said", function()
	boot({ song = "my song.mp3" }); disk[DIR .. "my song.txt"] = "start 10\nend 40"; fight(); check.eq(#files, 2); check.eq(files[1], files[2]); check.eq(chan("my song").loops, nil)
	frames(60 * 45); check.eq(#said, 0); local a = {}; for _, c in ipairs(chans) do if c.vol > 0 then a[#a + 1] = c end end; check.eq(#a, 1); check.near(a[1].pos, 15.1, 0.3); me.boss = nil; frames(80); check.eq(alive(), 0)
	boot({ song = "my song.mp3" }); disk[DIR .. "my song.txt"] = "start 10\nend 400"; fight(); check.eq(#files, 1); check.eq(chan("my song").loops, true); check.eq(#said, 1); check.eq(said[1]:find("^my song.txt: ") ~= nil, true); check.near(chan("my song").vol, 0.75, 1e-9)
end)

check.run("left while it still loads: nothing stays behind", function()
	boot({ song = "my song.mp3" }); disk[DIR .. "my song.txt"] = "start 10\nend 40"; me.boss = SEPH; frames(1); cvars.kh2sora_music = "0"; frames(1); loaded(); check.eq(alive(), 0); check.eq(#said, 0)
end)

check.run("the folder: made and named by the button; the list shows songs only", function()
	boot(); disk[DIR .. "B.ogg"], disk[DIR .. "\195\169.mp3"], disk[DIR .. "notes.doc"] = { size = 1 }, { size = 1 }, "x"
	cmds.kh2sora_song_folder(); check.eq(disk["kh2sora/music"], "dir"); check.eq(disk[DIR .. "readme.txt"]:find("own", 1, true) ~= nil, true); check.eq(said[1]:find("garrysmod > data > kh2sora > music", 1, true) ~= nil, true)
	local l = KH2Sora.OwnSongList(); check.eq(#l, 3); check.eq(l[1][1], "B.ogg"); check.eq(l[2][1], "my song.mp3"); check.eq(l[2][2], nil); check.eq(type(l[3][2]), "string")
	local n = touched; for _ = 1, 100 do KH2Sora.OwnSongList() end; check.eq(touched, n, "not every frame"); now = now + 3; disk[DIR .. "new.mp3"] = { size = 1 }; check.eq(#KH2Sora.OwnSongList(), 4)
end)

check.run("the test play: 15 s, his volume, the other music silent; stops by the button, with the page, by a fight", function()
	boot({ music = "1" }); frames(2); loaded(); frames(5); cmds.kh2sora_song_test(nil, nil, { "sephiroth" }); check.eq(said[1], "Pick one of your own songs first.")
	cvars.kh2sora_song_sephiroth = "my song.mp3"
	local function try() cmds.kh2sora_song_test(nil, nil, { "sephiroth" }); loaded(); frames(6) end
	try(); check.eq(KH2Sora.OwnSongTesting(), "sephiroth"); check.near(chan("my song").vol, 0.75, 1e-9); check.eq(chan("052_i").vol, 0); check.eq(chan("052_i").st, 1)
	frames(60 * 16, true); check.eq(chan("my song"), nil); check.eq(KH2Sora.OwnSongTesting(), nil); frames(2); check.near(chan("052_i").vol + chan("052_l").vol, 0.75, 1e-6)
	try(); cmds.kh2sora_song_test(nil, nil, {}); check.eq(chan("my song"), nil)
	local open = true; KH2Sora.SetMenuOpen = function() return open end; try(); open = false; frames(1); check.eq(chan("my song"), nil)
	try(); me.boss = SEPH; frames(1); check.eq(KH2Sora.OwnSongTesting(), nil); loaded(); frames(5); check.near(chan("my song").vol, 0.75, 1e-9, "the fight's own")
	local n = #said; cmds.kh2sora_song_test(nil, nil, {}); check.eq(said[n + 1], "Not during a boss fight.")
	boot({ song = "gone.mp3" }); cmds.kh2sora_song_test(nil, nil, {}); check.eq(said[1], 'Your song "gone.mp3" cannot be used: the file is not in the folder.'); check.eq(KH2Sora.OwnSongTesting(), nil)
	boot({ song = "my song.mp3" }); disk[DIR .. "my song.txt"] = "start 10\nend 40"; cmds.kh2sora_song_test(nil, nil, {}); loaded(); check.near(chan("my song").pos, 33, 1e-9, "with loop points: the join is heard"); frames(60 * 9); check.eq(KH2Sora.OwnSongTesting(), "sephiroth")
end)

check.run("Sephiroth's last moments (cl_bossmood.lua): his own song follows it as KH2's does", function()
	local f = assert(io.open(ROOT .. "cl_music.lua", "rb")); local there = f:read("*a"):find("BossMoodSong", 1, true); f:close()
	if not there then return end -- (that branch is not merged here yet)
	boot({ song = "my song.mp3" }); local x = 0.8; KH2Sora.BossMoodSong = function() return x end
	fight(); check.near(chan("my song").vol, 0.6, 1e-9); x = 1; frames(1); check.near(chan("my song").vol, 0.75, 1e-9)
end)
