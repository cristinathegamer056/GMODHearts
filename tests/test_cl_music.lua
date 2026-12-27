-- cl_music.lua under small GMod stubs (no game): when it loads, what it does when a switch goes off while it loads, the pause menu
-- (drawn frames without Think: the music and its fades go on), no music in the build, a file that fails, the end of the map, 3 players (only the local one counts).
local check = require("lib.check")

local dbg, ui
local hooks, cvars, wait, chans, logs, files, now, me, gen, pending
local function boot(opts)
	opts = opts or {}
	hooks, wait, chans, logs, files, now = {}, {}, {}, {}, {}, 0
	cvars = { kh2sora_feature_music = 1, kh2sora_music = 1, kh2sora_town_music = 1, kh2sora_music_volume = 1, kh2sora_music_set = "", kh2sora_music_field = "", kh2sora_music_battle = "", snd_musicvolume = 1 }
	me = { sora = true, alive = true, bmode = 0, fight = nil, GetNW2Int = function(s, k, d) check.eq(k, "kh2sora_music_fight"); return s.fight or d end, GetKS_bmode = function(s) return s.bmode end, Alive = function(s) return s.alive end }
	gen = { v = 1, sets = { { id = "tt", name = "Twilight Town", field = "052", battle = "053" }, { id = "hb", name = "HB", field = "052", battle = "152" } }, tracks = {} }
	for _, n in ipairs({ "052", "053", "152" }) do
		gen.tracks[n] = { intro = "sound/kh2sora_music/" .. n .. "_i.ogg", loop = "sound/kh2sora_music/" .. n .. "_l.ogg", rate = 48000, loop_start = 480000, loop_len = 2880000 }
	end
	if opts.nogen then gen = nil end
	pending = opts.pending
	_G.CLIENT, _G.SERVER = true, false
	_G.GetConVar = function(n)
		if cvars[n] == nil then return nil end
		return { GetBool = function() return tonumber(cvars[n]) ~= 0 end, GetFloat = function() return tonumber(cvars[n]) end,
			GetString = function() return tostring(cvars[n]) end }
	end
	_G.hook = { Add = function(ev, _, fn) hooks[ev] = fn end }
	dbg, ui = nil, {}
	_G.concommand = { Add = function(n, fn) if n == "kh2sora_dbg_music" then dbg = fn end end }
	_G.gui = { ActivateGameUI = function() ui[#ui + 1] = "open" end, HideGameUI = function() ui[#ui + 1] = "shut" end }
	_G.IsValid = function(e) return type(e) == "table" and not e.gone end
	_G.LocalPlayer = function() return me end
	_G.SysTime = function() return now end
	_G.file = { Read = function() end, CreateDir = function() end, Write = function() end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.sound = { PlayFile = function(path, flags, cb)
		files[#files + 1] = path .. " " .. flags
		wait[#wait + 1] = function()
			if opts.fail and path:find(opts.fail, 1, true) then return cb(nil, 2, "BASS_ERROR_FILEOPEN") end
			local c = { st = 0, pos = 0, vol = 1, path = path }
			function c:IsValid() return not self.gone end
			function c:Play() self.st = 1 end
			function c:Pause() if self.st == 1 then self.st = 2 end end
			function c:Stop() self.gone = true; self.st = 0 end
			function c:GetState() return self.st end
			function c:GetTime() return self.pos end
			function c:SetTime(t) self.pos = t end
			function c:SetVolume(v) self.vol = v end
			function c:SetPlaybackRate() end
			function c:EnableLooping(on) self.loops = on end
			chans[#chans + 1] = c
			cb(c)
		end
	end }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, IsSora = function(p) return p.sora end,
		GenLoad = { when = function(_, rel, o, fn)
			check.eq(rel .. tostring(o.ownfirst), "kh2sora/gen/music.luatrue")
			if pending then pending = fn else fn(gen, gen and "own" or "missing") end
		end } }
	dofile("addon/kh2sora/lua/kh2sora/cl_music.lua")
end
local function frames(n, nothink)
	for _ = 1, n do
		now = now + 1 / 60
		for _, c in ipairs(chans) do if c.st == 1 then c.pos = c.pos + 1 / 60 end end
		if not nothink then hooks.Think() end
		hooks.DrawOverlay()
	end
end
local function loaded() local w = wait; wait = {}; for _, f in ipairs(w) do f() end end
local function chan(name) for _, c in ipairs(chans) do if c.path:find(name, 1, true) and not c.gone then return c end end end
local function alive() local n = 0; for _, c in ipairs(chans) do if not c.gone then n = n + 1 end end return n end
local function said(p) local n = 0; for _, l in ipairs(logs) do if l:find(p) then n = n + 1 end end return n end

check.run("off (either switch) or not Sora: no file is opened", function()
	for _, k in ipairs({ "kh2sora_feature_music", "kh2sora_music", "sora" }) do
		boot()
		if k == "sora" then me.sora = false else cvars[k] = 0 end
		frames(30)
		check.eq(#files, 0, k)
		check.eq(#logs, 0, k)
	end
end)

check.run("feature 0: the menu's questions do not read the build's table either", function()
	boot()
	cvars.kh2sora_feature_music = 0
	local asked = 0
	KH2Sora.GenLoad.when = function() asked = asked + 1 end
	frames(5)
	check.eq(KH2Sora.MusicStatus(), "Turned off by the host (kh2sora_feature_music 0)")
	check.eq(#KH2Sora.MusicSets(), 0)
	check.eq(asked, 0)
	cvars.kh2sora_feature_music = 1
	KH2Sora.MusicSets()
	check.eq(asked, 1)
end)

check.run("on: four files of the first set, loop files repeat, field at 75 % x volume, whatever GMod's music slider says (user s13)", function()
	boot()
	cvars.kh2sora_music_volume, cvars.snd_musicvolume = 0.5, 0.5
	frames(3)
	check.eq(table.concat(files, "|"), "sound/kh2sora_music/052_i.ogg noplay noblock|sound/kh2sora_music/052_l.ogg noplay noblock|"
		.. "sound/kh2sora_music/053_i.ogg noplay noblock|sound/kh2sora_music/053_l.ogg noplay noblock")
	check.eq(KH2Sora.MusicStatus(), "Loading")
	loaded()
	frames(2)
	check.eq(chan("052_l").loops, true)
	check.eq(chan("053_l").loops, true)
	check.eq(chan("052_i").loops, nil)
	check.near(chan("052_i").vol, 0.375, 1e-6)
	check.eq(KH2Sora.MusicStatus(), "Playing: The Afternoon Streets, in a fight Working Together")
	me.bmode = 1
	frames(70)
	check.near(chan("053_i").vol, 0.375, 1e-6)
	check.eq(#files, 4, "loaded once")
end)

check.run("a PS2 build's songs carry KH2's 75 % already (gen.level): it counts once", function()
	boot()
	gen.level = 0.75
	frames(3); loaded(); frames(2)
	check.near(chan("052_i").vol, 1, 1e-6)
end)

check.run("3 players: only his own battle mode counts", function()
	boot()
	local other = { sora = true, alive = true, bmode = 1, GetKS_bmode = function() error("asked for another player") end }
	_G.player = { GetAll = function() return { me, other } end }
	frames(2); loaded(); frames(90)
	check.eq(chan("053_i").st, 0)
	check.eq(chan("052_i").st, 1)
end)

check.run("his own battle music distance: the server's answer counts, -1 = KH2's battle mode", function()
	boot()
	frames(2); loaded(); frames(5)
	me.fight = 1; frames(70)
	check.eq(said("^MUSIC battle$"), 1); check.eq(chan("053_i").st, 1)
	me.fight, me.bmode = 0, 1; frames(70)
	check.eq(said("^MUSIC field$"), 1, "nearer than KH2's: no battle music yet")
	me.fight = -1; frames(70)
	check.eq(said("^MUSIC battle$"), 2)
end)

check.run("off while it loads, and off in a fight: every channel is stopped", function()
	boot()
	frames(2)
	cvars.kh2sora_music = 0
	frames(1)
	loaded()
	check.eq(#chans, 4)
	check.eq(alive(), 0, "late files are stopped too")
	cvars.kh2sora_music = 1
	frames(2); loaded(); frames(5)
	check.eq(alive(), 4)
	me.bmode = 1
	frames(20)
	cvars.kh2sora_feature_music = 0
	frames(1)
	check.eq(alive(), 0)
end)

check.run("off and on again before the first files arrive: only the second load plays", function()
	boot()
	frames(1)
	local old = wait
	wait = {}
	cvars.kh2sora_music = 0
	frames(1)
	cvars.kh2sora_music = 1
	frames(1)
	for _, f in ipairs(old) do f() end
	check.eq(alive(), 0)
	loaded(); frames(2)
	check.eq(alive(), 4)
end)

check.run("no music in the build: one line, asked once; the menu can say so", function()
	boot({ nogen = true })
	frames(100)
	check.eq(#files, 0)
	check.eq(#logs, 1)
	check.eq(said("^MUSIC none"), 1)
	check.eq(KH2Sora.MusicStatus(), "Not in your build")
end)

check.run("the server's mode is not known yet: waits without a line", function()
	boot({ pending = true })
	frames(10)
	check.eq(#logs + #files, 0)
	cvars.kh2sora_music = "-1"; check.eq(KH2Sora.MusicStatus(), "Plays in boss fights", "no word about the build before it is read"); cvars.kh2sora_music = 1
	pending(gen, "own")
	frames(2)
	check.eq(#files, 4)
end)

check.run("a file that fails: one error line, the rest stopped, no new try until the switch is used", function()
	boot({ fail = "053_l" })
	frames(2); loaded(); frames(60)
	check.eq(said("ERROR"), 1)
	check.eq(alive(), 0)
	check.eq(#files, 4)
	check.eq(KH2Sora.MusicStatus(), "Error, see the console")
	cvars.kh2sora_music = 0; frames(1)
	cvars.kh2sora_music = 1; frames(1)
	check.eq(#files, 8)
end)

check.run("a channel that died while playing: one error line", function()
	boot()
	frames(2); loaded(); frames(5)
	chan("053_i").gone = true
	frames(60)
	check.eq(said("ERROR"), 1)
	check.eq(alive(), 0)
end)

check.run("pause menu: drawn frames without Think: the music, its fades and the volume go on (KH2)", function()
	boot()
	frames(2); loaded(); frames(10)
	me.bmode = 1
	frames(30)
	frames(150, true)
	check.near(chan("053_i").vol, 0.75, 1e-6)
	check.eq(chan("052_i").st, 2, "the field fade ended in the menu")
	cvars.kh2sora_music_volume = 0.5
	frames(1, true)
	check.near(chan("053_i").vol, 0.375, 1e-6)
	cvars.kh2sora_music = 0
	frames(1, true)
	check.eq(alive(), 0, "and the switch works there")
end)

check.run("kh2sora_dbg_music: refused without the debug tools; the menu closes itself; the freeze waits for its place", function()
	boot()
	frames(2); loaded(); frames(10)
	dbg(nil, nil, { "menu", "1" })
	check.eq(said("refused") * 10 + #ui, 10)
	cvars.kh2sora_debug_tools = 1
	dbg(nil, nil, { "menu", "1" })
	frames(30, true)
	check.eq(table.concat(ui, " "), "open")
	frames(40, true)
	check.eq(table.concat(ui, " "), "open shut")
	dbg(nil, nil, { "freeze", "3600", "5" })
	_G.SysTime = function() now = now + 0.001; return now end -- the clock runs on by itself while the game stands still
	local before = now
	while chan("052_i").pos < 4.9 do frames(1) end
	check.eq(said("freeze"), 0)
	before = now
	while said("freeze") == 0 do frames(1) end
	check.eq(now - before >= 3.6, true)
	frames(30)
	check.eq(said("freeze"), 1, "once")
	dbg(nil, nil, { "dance" })
	check.eq(said("usage"), 1)
end)

check.run("the drawn frame after a Think does nothing twice", function()
	boot()
	frames(2); loaded(); frames(10)
	local c, n = chan("052_i"), 0
	local f = c.SetVolume
	c.SetVolume = function(...) n = n + 1; return f(...) end
	frames(10)
	check.eq(n, 10)
end)

check.run("a long hitch pauses nothing", function()
	boot()
	frames(2); loaded(); frames(10)
	local c = chan("052_i")
	c.Pause = function() error("paused") end
	now = now + 2
	frames(3)
	check.eq(c.st, 1)
end)

check.run("another set: the old one is stopped and the new one loaded", function()
	boot()
	frames(2); loaded(); frames(5)
	cvars.kh2sora_music_set = "hb"
	frames(1)
	check.eq(alive(), 0)
	frames(1); loaded()
	check.eq(files[7]:match("(%d+_%a)"), "152_i")
	check.eq(alive(), 4)
end)

check.run("his own songs: each in its place, one this build lacks = the world's, at once when changed", function()
	boot()
	cvars.kh2sora_music_battle, cvars.kh2sora_music_field = "152", "999"
	frames(2)
	check.eq(files[1]:match("(%d+_%a)") .. files[3]:match("(%d+_%a)"), "052_i152_i")
	loaded(); frames(5)
	check.eq(KH2Sora.MusicStatus(), "Playing: The Afternoon Streets, in a fight Reviving Hollow Bastion")
	cvars.kh2sora_music_field = "053"; frames(2); loaded(); frames(5)
	check.eq(alive(), 4); check.eq(chan("053_i").st, 1)
	check.eq(#KH2Sora.MusicSongs(), 3); check.eq(KH2Sora.MusicSongs({ "battle" })[1].name, "Working Together (Twilight Town)")
end)

check.run("his own songs after a restart: GMod saves 053 as 53", function()
	boot()
	cvars.kh2sora_music_battle, cvars.kh2sora_music_field = "52", "53"
	frames(2)
	check.eq(files[1]:match("(%d+_%a)") .. files[3]:match("(%d+_%a)"), "053_i052_i")
end)

check.run("the same song for both: loaded once, a fight changes nothing", function()
	boot()
	cvars.kh2sora_music_battle, cvars.kh2sora_music_field = "152", "152"
	frames(2); check.eq(#files, 2); loaded(); frames(30)
	local p = chan("152_i").pos
	me.bmode = 1; frames(60)
	check.eq(chan("152_i").st, 1); check.near(chan("152_i").pos, p + 1, 0.05); check.near(chan("152_i").vol, 0.75, 0.01)
	check.eq(KH2Sora.MusicStatus(), "Playing: Reviving Hollow Bastion")
end)

check.run("no player yet, death, end of the map", function()
	boot()
	local p = me
	me = nil
	frames(5)
	check.eq(#files, 0)
	me = p
	frames(2); loaded(); frames(10)
	me.alive = false
	frames(250)
	check.eq(chan("052_i").st, 2)
	me.alive = true
	frames(10)
	check.eq(chan("052_i").st, 1)
	check.near(chan("052_i").pos, 10 / 60, 0.05, "from the start, as KH2's Continue")
	hooks.ShutDown()
	check.eq(alive(), 0)
end)

-- plan 3 Task 6 (spec rule 11): a boss fighter hears the boss's song (core/bossgen.lua BossGen.SONGS: Roxas 066, DATA
-- eh21.ard "Bgm 66 66"), field and battle the same; the music before it goes out in 1 s (KH2's area change fade, GUESS
-- which of its 4.0 / 1.0 s); after the fight (and the finish scene: KH2Sora.BossFinishSong) the world's music again.
local function bossBoot()
	boot()
	gen.tracks["066"] = { intro = "sound/kh2sora_music/066_i.ogg", loop = "sound/kh2sora_music/066_l.ogg", rate = 48000, loop_start = 480000, loop_len = 2880000 }
	me.GetNW2Entity = function(s, k) check.eq(k, "kh2sora_boss"); return s.boss end
	me.GetNW2Float = function(_, _, d) return d end
	KH2Sora.BossFinishSong = nil
end
local ROXAS = { GetBossName = function() return "roxas" end }

check.run("Task 6: song back to field music after the fight", function()
	bossBoot()
	frames(2); loaded(); frames(5)
	check.eq(chan("052_i").st, 1)
	me.boss = ROXAS -- the server made him a fighter (NW2 kh2sora_boss)
	frames(1)
	check.eq(files[#files - 1]:match("(%d+_%a)") .. files[#files]:match("(%d+_%a)"), "066_i066_l", "his song only (the same for both)")
	loaded(); frames(2)
	check.eq(chan("066_i").st, 1, "his song from the start")
	check.eq(chan("052_i") ~= nil and chan("052_i").st == 1, true, "the field still going out")
	frames(70)
	check.eq(chan("052_i"), nil, "the field gone after its 1 s")
	check.eq(KH2Sora.MusicStatus(), "Playing: The Other Promise")
	me.bmode = 1; frames(60)
	check.eq(chan("066_i").st, 1, "a fight changes nothing"); check.eq(chan("053_i"), nil)
	me.bmode = 0
	-- he is beaten: the NW2 goes at once, the finish scene holds the song
	me.boss = nil
	local held = true
	KH2Sora.BossFinishSong = function() return held and "066" or nil end
	frames(30)
	check.eq(chan("066_i").st, 1, "held through the finish scene")
	held = false
	frames(1)
	check.eq(files[#files - 3]:match("(%d+_%a)"), "052_i", "the world's set again")
	loaded(); frames(2)
	check.eq(chan("052_i").st, 1)
	check.near(chan("052_i").pos, 2 / 60, 0.05, "the field from the start")
	frames(70)
	check.eq(chan("066_i"), nil, "his song gone after its 1 s")
	check.eq(said("^MUSIC boss 066$"), 1); check.eq(said("^MUSIC boss end$"), 1)
end)

local AXEL = { GetBossName = function() return "axel" end }
local function with(n) gen.tracks[n] = { intro = "sound/kh2sora_music/" .. n .. "_i.ogg", loop = "sound/kh2sora_music/" .. n .. "_l.ogg", rate = 48000, loop_start = 480000, loop_len = 2880000 } end

-- kh2sora_init.lua's own lines about the music, with what a player's game has saved (cfg/client.vdf keeps every archived ConVar, also one at its default) in place
-- of the ConVars -> what cl_music.lua reads. 1.2.0 made kh2sora_music with "0", 0 .. 1
local function settings(saved)
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"):gsub("\r", ""); f:close()
	local n = 0
	for line in init:gmatch("[^\n]*CreateClientConVar%(\"kh2sora_music[^\n]*") do
		n = n + 1
		local env = { CreateClientConVar = function(name, default, keep, _, _, lo, hi)
			local v = keep and saved[name] or default
			if lo and tonumber(v) then v = tostring(math.max(lo, math.min(hi, tonumber(v)))) end
			cvars[name] = v
		end }
		setfenv(assert(loadstring(line)), env)()
	end
	check.eq(n, 6)
end

check.run("a new player: his song in a boss fight without a setting touched, Roxas and Axel; no world or battle music, before, after, or in any other fight", function()
	for _, b in ipairs({ { ROXAS, "066" }, { AXEL, "151" } }) do
		bossBoot(); with("151"); settings({})
		frames(60); me.bmode = 1; frames(60); me.bmode = 0
		check.eq(#files, 0, "nothing is loaded for the world"); check.eq(KH2Sora.MusicStatus(), "Plays in boss fights")
		me.boss = b[1]; frames(1)
		check.eq(#files, 2, "at once, his song only"); check.eq(files[1]:match("(%d+_%a)"), b[2] .. "_i"); loaded(); frames(2)
		check.eq(chan(b[2] .. "_i").st, 1); check.near(chan(b[2] .. "_i").vol, 0.75, 1e-6, "KH2's level")
		me.bmode = 1; frames(600); check.eq(chan(b[2] .. "_i").st, 1); me.bmode = 0
		me.boss = nil; local held = true
		KH2Sora.BossFinishSong = function() return held and b[2] or nil end
		frames(30); check.near(chan(b[2] .. "_i").vol, 0.75, 1e-6, "through the finish scene"); held = false
		frames(70); check.eq(alive(), 0, "out in 1 s"); frames(300)
		check.eq(#files, 2, "and then nothing"); check.eq(KH2Sora.MusicStatus(), "Plays in boss fights"); check.eq(said("ERROR"), 0)
		me.boss = b[1]; frames(1); loaded(); frames(2); check.near(chan(b[2] .. "_i").pos, 2 / 60, 0.05, "the next fight: from its start")
	end
end)

check.run("the update keeps what 1.2.0 saved: off stays off in a boss fight too, on stays on everywhere", function()
	bossBoot(); settings({ kh2sora_music = "0", kh2sora_music_volume = "1" })
	me.boss = ROXAS; frames(120); check.eq(#files + #logs, 0); check.eq(KH2Sora.MusicStatus(), "Off")
	for _, v in ipairs({ "1", "1.000000" }) do
		bossBoot(); settings({ kh2sora_music = v, kh2sora_music_battle = "152" })
		frames(2); loaded(); frames(2); check.eq(files[1]:match("(%d+_%a)") .. files[3]:match("(%d+_%a)"), "052_i152_i", v)
		me.boss = ROXAS; frames(1); loaded(); frames(70); check.eq(KH2Sora.MusicStatus(), "Playing: The Other Promise")
	end
end)

check.run("switched by hand, in and out of a fight: off = silent at once; only boss fights = the world's music stops, his goes on", function()
	bossBoot(); settings({}); me.boss = ROXAS; frames(1); loaded(); frames(5)
	cvars.kh2sora_music = "0"; frames(1); check.eq(alive(), 0); frames(100); check.eq(#files, 2)
	cvars.kh2sora_music = "-1"; frames(1); loaded(); frames(5); check.eq(alive(), 2)
	cvars.kh2sora_music = "1"; frames(5); check.eq(#files, 4, "his song: nothing to change"); me.boss = nil; frames(1); loaded(); frames(70)
	check.eq(chan("052_i").st, 1); check.eq(alive(), 4)
	cvars.kh2sora_music = "-1"; frames(1); check.eq(alive(), 0, "the world's"); frames(60); check.eq(alive(), 0)
	cvars.kh2sora_music = "1"; frames(1); cvars.kh2sora_music = "-1"; frames(1); loaded(); frames(2); check.eq(alive(), 0, "also while it still loads")
end)

-- the line for those whose saved 0 may be no choice (decided, 2026-12-23)
local TOLD = "kh2sora/boss_song_told.txt"
local function tellBoot(disk, value)
	local said_ = {}
	bossBoot(); with("151"); KH2Sora.OwnLine = function(l) said_[#said_ + 1] = l end; settings({ kh2sora_music = value or "0" })
	_G.file = { Read = function(p, where) check.eq(p .. where, TOLD .. "DATA"); return disk[p] end, CreateDir = function(d) check.eq(d, "kh2sora") end, Write = function(p, t) if not disk.full then disk[p] = t end end }
	_G.CurTime = function() return now end
	me.GetNW2Float = function(s, k) check.eq(k, "kh2sora_introt"); return s.boss and s.introt or 0 end
	me.GetNW2String = function(s, k, d) check.eq(k, "kh2sora_intro"); return s.intro or d end
	now = 100
	function me.fightNow(b) me.boss, me.introt = b, now end
	return said_
end

check.run("music saved as off: one line in the first boss fight, after the start scene, and never again; the setting stays", function()
	for _, b in ipairs({ ROXAS, AXEL }) do
		local disk = {}
		local lines = tellBoot(disk)
		me.bmode = 1; frames(600); check.eq(#lines, 0, "no boss, no line"); me.bmode = 0
		me.fightNow(b); frames(230); check.eq(#lines, 0, "not in the start scene (230 GFR)")
		frames(70); check.eq(#lines, 1); frames(600); check.eq(#lines, 1)
		for _, w in ipairs({ "song", "Utilities", "GMODHearts", "KH2 music", "Only in boss fights" }) do check.eq(lines[1]:find(w, 1, true) ~= nil, true, w) end
		check.eq(lines[1]:find("kh2sora_", 1, true), nil, "plain words")
		check.eq(cvars.kh2sora_music, "0"); check.eq(#files, 0, "still silent")
		me.boss = nil; frames(60); me.fightNow(b); frames(400); check.eq(#lines, 1, "the next fight")
		lines = tellBoot(disk); me.fightNow(b == ROXAS and AXEL or ROXAS); frames(400); check.eq(#lines, 0, "the next game, another server, the other boss")
	end
end)

check.run("that line comes after KH2's own start scene too (300 GFR; Data Axel plan Task 20)", function()
	local lines = tellBoot({})
	me.intro = require("kh2sora.core.bossintro").text(now, 5)
	me.fightNow(AXEL); frames(320); check.eq(#lines, 0); frames(20); check.eq(#lines, 1); me.intro = nil
end)

check.run("that line: not for -1 or 1, a watcher, a build without the song or without music, the host's music off; they can still get it later", function()
	for _, v in ipairs({ "-1", "1" }) do
		local disk = {}; local lines = tellBoot(disk, v); me.fightNow(ROXAS); frames(400); check.eq(#lines, 0, v); check.eq(disk[TOLD], nil)
	end
	local disk = {}
	local lines = tellBoot(disk); frames(400); check.eq(#lines, 0, "a watcher")
	lines = tellBoot(disk); gen.tracks["151"] = nil; me.fightNow(AXEL); frames(400); check.eq(#lines, 0, "no 151 here")
	me.fightNow(ROXAS); frames(400); check.eq(#lines, 1, "but his is"); disk[TOLD] = nil
	lines = tellBoot(disk); gen = nil; me.fightNow(ROXAS); frames(400); check.eq(#lines, 0, "no music in the build")
	lines = tellBoot(disk); cvars.kh2sora_feature_music = 0; me.fightNow(ROXAS); frames(400); check.eq(#lines, 0, "the host's switch")
	lines = tellBoot(disk); me.fightNow(ROXAS); frames(200); me.boss = nil; frames(400); check.eq(#lines, 0, "out before the scene was over")
	check.eq(disk[TOLD], nil, "nothing is remembered without a line")
end)

check.run("that line: never for who switched the music off himself in this version, in a fight or not, in the pause menu too; a new game with the saved 0 included", function()
	for _, v in ipairs({ "-1", "1" }) do
		for _, how in ipairs({ "outside", "in a fight", "paused" }) do
			local disk = {}
			local lines = tellBoot(disk, v); frames(5)
			if how == "in a fight" then me.fightNow(ROXAS); frames(400) end
			cvars.kh2sora_music = "0"; frames(1, how == "paused"); check.eq(disk[TOLD] ~= nil, true, v .. " " .. how)
			frames(5); me.fightNow(AXEL); frames(400); check.eq(#lines, 0, v .. " " .. how)
			lines = tellBoot(disk); me.fightNow(ROXAS); frames(400); check.eq(#lines, 0, "the next game")
		end
	end
	local disk = {}; local lines = tellBoot(disk); frames(5); cvars.kh2sora_music = "-1"; frames(5); check.eq(disk[TOLD], nil, "switched on: nothing to remember yet")
	cvars.kh2sora_music = "0"; frames(1); check.eq(disk[TOLD] ~= nil, true); me.fightNow(ROXAS); frames(400); check.eq(#lines, 0)
end)

check.run("that line: it waits while the boss holds him; a disk that cannot be written gives it once a game, not every frame", function()
	local lines = tellBoot({ full = true }); local held = true
	KH2Sora.BossHold = function(p) check.eq(p, me); return held and {} or nil end
	me.fightNow(ROXAS); frames(500); check.eq(#lines, 0); held = false; frames(2); check.eq(#lines, 1); frames(600); check.eq(#lines, 1)
end)

check.run("only boss fights: the fight ends while his song loads, a build without it, a file that fails, a watcher, not Sora", function()
	bossBoot(); settings({}); me.boss = ROXAS; frames(1); me.boss = nil; frames(5); loaded(); frames(70); check.eq(alive(), 0)
	bossBoot(); settings({}); gen.tracks["066"] = nil; me.boss = ROXAS; frames(60)
	check.eq(#files, 0); check.eq(said("^MUSIC boss song 066 is not in this build: no music$"), 1)
	check.eq(KH2Sora.MusicStatus(), "This boss's song is not in your build"); me.boss = nil; frames(2); check.eq(KH2Sora.MusicStatus(), "No boss's song is in your build")
	with("151"); check.eq(KH2Sora.MusicStatus(), "Plays in boss fights", "one of them is"); me.boss = ROXAS; frames(2); check.eq(KH2Sora.MusicStatus(), "This boss's song is not in your build")
	me.boss = AXEL; frames(1); loaded(); frames(2); check.eq(KH2Sora.MusicStatus(), "Playing: The 13th Struggle"); cvars.kh2sora_music = "0"; frames(1); check.eq(KH2Sora.MusicStatus(), "Off")
	boot({ nogen = true }); settings({}); me.GetNW2Entity = function(s) return s.boss end
	frames(60); check.eq(#logs, 0, "no line before a fight"); me.boss = ROXAS; frames(60); check.eq(said("^MUSIC none"), 1); check.eq(said("not in this build:"), 0)
	boot({ fail = "066_l" }); with("066"); settings({}); me.GetNW2Entity = function(s) return s.boss end
	me.boss = ROXAS; frames(1); loaded(); frames(60); check.eq(said("ERROR"), 1); check.eq(#files, 2)
	me.boss = nil; frames(5); me.boss = ROXAS; frames(1); check.eq(#files, 4, "the next fight tries again")
	bossBoot(); settings({}); frames(60); check.eq(#files, 0, "a watcher")
	me.sora, me.boss = false, ROXAS; frames(60); check.eq(#files, 0)
end)

check.run("Task 6: not a fighter (a watcher), or his song not in this build: the world's music, one line", function()
	bossBoot()
	frames(2); loaded(); frames(5)
	frames(30)
	check.eq(#files, 4, "a watcher: nothing new")
	gen.tracks["066"] = nil
	me.boss = ROXAS
	frames(30)
	check.eq(#files, 4, "no 066 here: the world's music goes on")
	check.eq(chan("052_i").st, 1)
	check.eq(said("^MUSIC boss song 066 is not in this build"), 1)
end)

-- the Twilight Town map (town plan Task 11). KH2Sora.TownArea (sh_town.lua) is a stub here
local TOWN_TOLD = "kh2sora/town_music_told.txt"
local function townBoot(value, disk)
	local lines = tellBoot(disk or {}, value or "-1")
	_G.file.Read = function(p) return (disk or {})[p] end
	KH2Sora.TownArea = function() if me and me.away then return nil end return { id = "sandlot" }, "tt04" end
	return lines
end

check.run("the town, nothing touched: its own pair by itself, whatever world and songs he chose for Always; battle in a fight", function()
	townBoot(); cvars.kh2sora_music_set, cvars.kh2sora_music_battle = "hb", "152"
	frames(2); check.eq(#files, 4); check.eq(files[1]:match("(%d+_%a)") .. files[3]:match("(%d+_%a)"), "052_i053_i"); loaded(); frames(5)
	check.eq(KH2Sora.MusicStatus(), "Playing: The Afternoon Streets, in a fight Working Together")
	me.bmode = 1; frames(70); check.eq(chan("053_i").st, 1); me.bmode = 0; frames(240); check.eq(chan("052_i").st, 1)
	check.eq(#files, 4, "loaded once")
end)

check.run("the town: another map, the area gone, its music off, KH2 music off = as before; Always = his own choice", function()
	townBoot(); me.away = true; frames(60); check.eq(#files, 0); check.eq(KH2Sora.MusicStatus(), "Plays in boss fights")
	me.away = nil; frames(2); loaded(); frames(5); check.eq(alive(), 4); me.away = true; frames(2); check.eq(alive(), 0); check.eq(KH2Sora.MusicStatus(), "Plays in boss fights")
	townBoot(); cvars.kh2sora_town_music = "0"; frames(60); check.eq(#files, 0)
	cvars.kh2sora_town_music = "1"; frames(2); loaded(); frames(5); check.eq(alive(), 4); cvars.kh2sora_town_music = "0"; frames(2); check.eq(alive(), 0, "at once")
	townBoot("0"); frames(60); check.eq(#files + #logs, 0); check.eq(KH2Sora.MusicStatus(), "Off")
	townBoot("1"); cvars.kh2sora_music_set = "hb"; frames(2); check.eq(files[3]:match("(%d+_%a)"), "152_i"); loaded(); frames(5)
	cvars.kh2sora_town_music = "0"; frames(5); check.eq(alive(), 4); check.eq(#files, 4, "his own choice goes on")
	townBoot(); me.sora = false; frames(60); check.eq(#files, 0, "only while he is Sora")
end)

check.run("the town: a boss's song comes and goes, then the town's again; without the town's music silence again", function()
	for _, on in ipairs({ "1", "0" }) do
		townBoot(); cvars.kh2sora_town_music = on; frames(2); loaded(); frames(5); local n = #files
		me.boss = ROXAS; frames(1); check.eq(#files, n + 2); loaded(); frames(70); check.eq(alive(), 2); check.eq(chan("066_i").st, 1)
		me.boss = nil; frames(1); loaded(); frames(70)
		check.eq(#files, on == "1" and n + 6 or n + 2, on); check.eq(alive(), on == "1" and 4 or 0, on)
		if on == "1" then check.eq(chan("052_i").st, 1) end
	end
end)

check.run("the town, a build without its pair: boss songs only, one line, no other world in its place", function()
	local lines = townBoot(); table.remove(gen.sets, 1)
	frames(300); check.eq(#files, 0); check.eq(said("^MUSIC town: tt is not in this build: only boss songs$"), 1); check.eq(#lines, 0, "no chat line about music he does not hear")
	check.eq(KH2Sora.MusicStatus(), "Plays in boss fights")
	me.boss = ROXAS; frames(1); loaded(); frames(5); check.eq(chan("066_i").st, 1); me.boss = nil; frames(80); check.eq(alive(), 0); check.eq(said("^MUSIC town:"), 1)
	townBoot(); gen = nil; frames(300); check.eq(#files, 0); check.eq(#logs, 1, "no music at all: the line of today")
end)

-- half a build: the table names a file that does not open. Later files open again when `bad` is emptied
local function failing(bad)
	local real = _G.sound.PlayFile
	_G.sound.PlayFile = function(path, flags, cb)
		if not (bad[1] and path:find(bad[1], 1, true)) then return real(path, flags, cb) end
		files[#files + 1] = path .. " " .. flags
		wait[#wait + 1] = function() cb(nil, 2, "BASS_ERROR_FILEOPEN") end
	end
	return bad
end
local function fight(boss) me.boss = boss; frames(2); loaded(); frames(70) end

-- an area of the town with a pair of its own (Town.AREAS `music`; KH2Sora.TownMusic, cl_townload.lua): the Mysterious Tower
local function towerBoot(value, disk)
	local lines = townBoot(value, disk)
	table.insert(gen.sets, 2, { id = "mt", name = "Mysterious Tower", field = "133", battle = "053" })
	gen.tracks["133"] = { intro = "sound/kh2sora_music/133_i.ogg", loop = "sound/kh2sora_music/133_l.ogg", rate = 48000, loop_start = 480000, loop_len = 2880000 }
	KH2Sora.TownMusic = function() return me.area end
	return lines
end
local function go(area) me.area = area; frames(2); loaded() end
local function plays() local o = {} for _, c in ipairs(chans) do if not c.gone and c.st == 1 then o[#o + 1] = c.path:match("(%d+)_%a") end end return table.concat(o, " ") end

check.run("the Tower: its own song when he arrives, the town's when he comes back, each softly; the chat line once for both", function()
	local lines = towerBoot(nil, {}); frames(2); loaded(); frames(60); check.eq(plays(), "052"); check.eq(#lines, 1)
	local town = chan("052_i"); go("mt"); check.eq(said("^MUSIC area mt$"), 1); frames(20)
	check.eq(town.gone, nil); check.eq(town.vol > 0 and town.vol < 1, true, "it goes out"); check.eq(chan("133_i").st, 1, "while the other one comes")
	frames(60); check.eq(town.gone, true); check.eq(plays(), "133"); check.eq(alive(), 4); check.eq(KH2Sora.MusicStatus(), "Playing: Magical Mystery, in a fight Working Together")
	me.bmode = 1; frames(140); check.eq(plays(), "053", "its battle song"); me.bmode = 0; frames(240); check.eq(plays(), "133")
	local n = #files frames(200); check.eq(#files, n, "from room to room: it plays on")
	go(nil); frames(80); check.eq(plays(), "052"); check.eq(alive(), 4); check.eq(#lines, 1, "not told twice")
end)

check.run("the Tower: his settings count as in the town: his own choice, off, the town's switch; a guest who is not Sora", function()
	towerBoot("1"); cvars.kh2sora_music_set = "hb"; frames(2); loaded(); frames(5); local n = #files; go("mt"); frames(60); check.eq(#files, n, "Always: his own world goes on")
	for _, how in ipairs({ "off", "town off", "not Sora" }) do
		towerBoot(how == "off" and "0" or nil); me.area = "mt"
		if how == "town off" then cvars.kh2sora_town_music = "0" elseif how == "not Sora" then me.sora = false end
		frames(60); check.eq(#files, 0, how); check.eq(said("ERROR"), 0)
	end
	towerBoot(); go("mt"); frames(60); cvars.kh2sora_town_music = "0"; frames(2); check.eq(alive(), 0, "at once")
end)

check.run("the Tower: a boss's song comes and goes, then the Tower's again; arriving in his fight changes nothing", function()
	towerBoot(); go("mt"); frames(60); fight(ROXAS); check.eq(plays(), "066"); fight(nil); check.eq(plays(), "133")
	towerBoot(); frames(2); loaded(); frames(5); fight(ROXAS); local n = #files; go("mt"); frames(60); check.eq(#files, n); check.eq(plays(), "066"); fight(nil); check.eq(plays(), "133")
end)

check.run("the Tower, a build without its pair: the town's song plays on, one line, no error", function()
	for _, how in ipairs({ "set", "song" }) do
		towerBoot(); if how == "set" then table.remove(gen.sets, 2) else gen.tracks["133"] = nil end
		frames(2); loaded(); frames(60); local n, town = #files, chan("052_i")
		go("mt"); frames(200); check.eq(#files, n, "not even loaded anew"); check.eq(town.st, 1); check.eq(plays(), "052")
		go(nil); go("mt"); frames(5); check.eq(said("^MUSIC town: mt is not in this build: the town's music$"), 1); check.eq(said("ERROR"), 0)
		table.remove(gen.sets, 1); go("mt"); frames(80); check.eq(alive(), 0, "neither of them: boss songs only")
	end
end)

check.run("the Tower, its song does not open or dies: one line, the town's music in its place until a setting is changed", function()
	for _, how in ipairs({ "open", "die" }) do
		towerBoot(); local bad = failing({ how == "open" and "133_l" or nil }); frames(2); loaded(); frames(60)
		go("mt"); frames(5); if how == "die" then chan("133_i").gone = true; frames(2) end
		frames(2); loaded(); frames(80); check.eq(plays(), "052", how); check.eq(said("ERROR"), 1); check.eq(said("^MUSIC town: mt failed: the town's music until a setting is changed$"), 1)
		local n = #files go(nil); go("mt"); frames(80); check.eq(#files, n, "no second try"); check.eq(alive(), 4)
		bad[1] = nil; cvars.kh2sora_town_music = "0"; frames(2); cvars.kh2sora_town_music = "1"; frames(2); loaded(); frames(5); check.eq(plays(), "133")
	end
end)

check.run("the town, a file of its pair does not open: boss songs only, one try and one line, until a setting is changed", function()
	townBoot(); local bad = failing({ "053_l" })
	frames(2); loaded(); frames(300)
	check.eq(#files, 4, "not again every frame"); check.eq(alive(), 0); check.eq(said("ERROR"), 1); check.eq(said("^MUSIC town: its music failed"), 1)
	check.eq(KH2Sora.MusicStatus(), "Plays in boss fights")
	for i = 1, 2 do
		fight(ROXAS); check.eq(chan("066_i") and chan("066_i").st, 1, "fight " .. i)
		fight(nil); check.eq(alive(), 0); check.eq(#files, 4 + 2 * i, "his song only")
	end
	check.eq(said("ERROR"), 1)
	bad[1] = nil
	for i, name in ipairs({ "kh2sora_town_music", "kh2sora_music" }) do
		if i == 2 then chan("053_i").gone = true; frames(2); check.eq(alive(), 0) end
		local v = cvars[name]; cvars[name] = "0"; frames(2); cvars[name] = v; frames(2); loaded(); frames(5); check.eq(alive(), 4, name)
	end
end)

check.run("the town, its pair fails while his fight has begun: his song plays", function()
	townBoot(); failing({ "053_l" }); frames(2); me.boss = ROXAS; frames(1); loaded(); frames(2); loaded(); frames(5)
	check.eq(chan("066_i") and chan("066_i").st, 1); check.eq(said("ERROR"), 1)
end)

check.run("the town, a channel of its pair dies: boss songs go on", function()
	townBoot(); frames(2); loaded(); frames(5); chan("053_i").gone = true; frames(60)
	check.eq(said("ERROR"), 1); check.eq(alive(), 0); check.eq(#files, 4)
	fight(ROXAS); check.eq(chan("066_i") and chan("066_i").st, 1)
end)

check.run("the town, a boss's song fails (does not open, or dies again after it was started again): no more tries in that fight, then the town's music again, the next fight plays it", function()
	for _, how in ipairs({ "open", "dies" }) do
		townBoot(); local bad = failing({ how == "open" and "066_l" or nil }); frames(2); loaded(); frames(5)
		fight(ROXAS)
		if how == "dies" then
			chan("066_i").gone = true; frames(3); loaded(); frames(5); check.eq(chan("066_i") and chan("066_i").st, 1, "once more"); check.eq(said("ERROR"), 0)
			chan("066_i").gone = true
		end
		frames(120); check.eq(#files, how == "dies" and 8 or 6, how); check.eq(said("ERROR"), 1, how); check.eq(KH2Sora.MusicStatus(), "Error, see the console", how)
		bad[1] = nil
		fight(nil); check.eq(chan("052_i") and chan("052_i").st, 1, how); check.eq(alive(), 4, how)
		fight(ROXAS); check.eq(chan("066_i") and chan("066_i").st, 1, how); check.eq(alive(), 2, how)
	end
end)

check.run("the town, an error of the songs for Always does not stay when he goes back to -1", function()
	townBoot("1"); cvars.kh2sora_music_battle = "152"; failing({ "152_l" }); frames(2); loaded(); frames(60)
	check.eq(said("ERROR"), 1); check.eq(#files, 4, "Always: no new try, as before")
	cvars.kh2sora_music = "-1"; frames(2); loaded(); frames(5); check.eq(chan("052_i") and chan("052_i").st, 1)
end)

check.run("the town: his own choice for Always is the same world: an error of that one is not the town's", function()
	townBoot("1"); cvars.kh2sora_music_set, cvars.kh2sora_music_field, cvars.kh2sora_music_battle = "tt", "", ""; failing({ "053_l" }); frames(2); loaded(); frames(60)
	check.eq(files[1]:match("(%d+_%a)") .. files[3]:match("(%d+_%a)"), "052_i053_i"); check.eq(said("ERROR"), 1); check.eq(said("^MUSIC town:"), 0)
end)

check.run("the town: its switch, Always or the area gone for a moment in a fight leave the boss's song alone", function()
	townBoot(); frames(2); loaded(); frames(5); fight(ROXAS)
	local song, n = chan("066_i"), #files
	local function same(why) local p = song.pos; frames(30); check.eq(song.gone, nil, why); check.near(song.pos, p + 0.5, 0.05, why); check.eq(#files, n, why) end
	cvars.kh2sora_town_music = "0"; same("switch off"); cvars.kh2sora_town_music = "1"; same("switch on")
	cvars.kh2sora_music = "1"; same("Always"); cvars.kh2sora_music = "-1"; same("back")
	me.away = true; same("area gone"); me.away = nil; same("area back")
	fight(nil); check.eq(chan("052_i") and chan("052_i").st, 1); check.eq(chan("066_i"), nil)
end)

check.run("the town's message: once on this PC, when its music has begun; not at Always, off, or elsewhere", function()
	local want = "Twilight Town plays its own music. You can switch it off in the GMODHearts menu, page Music and sound. Videos with it can be claimed."
	local disk = {}
	local lines = townBoot(nil, disk); frames(5); check.eq(#lines, 0, "it still loads"); loaded(); frames(5)
	check.eq(#lines, 1); check.eq(lines[1], want); check.eq(disk[TOWN_TOLD] ~= nil, true); frames(600); check.eq(#lines, 1)
	lines = townBoot(nil, disk); frames(2); loaded(); frames(60); check.eq(#lines, 0, "the next game")
	for _, how in ipairs({ "0", "1", "off", "away", "boss" }) do
		disk = {}; lines = townBoot(tonumber(how) and how, disk)
		if how == "off" then cvars.kh2sora_town_music = "0" elseif how == "away" then me.away = true elseif how == "boss" then me.boss = ROXAS end
		frames(2); loaded(); frames(60); check.eq(#lines, 0, how); check.eq(disk[TOWN_TOLD], nil, how)
	end
	lines = townBoot(nil, { full = true }); frames(2); loaded(); frames(600); check.eq(#lines, 1, "a disk that cannot be written: once a game")
end)

check.run("8 players in the town, each his own setting: only this one's counts", function()
	townBoot("0")
	local all = { me }
	for i = 2, 8 do all[i] = { sora = true, GetKS_bmode = function() error("asked for another player") end } end
	_G.player = { GetAll = function() return all end }
	frames(60); check.eq(#files, 0); cvars.kh2sora_music = "-1"; frames(2); loaded(); frames(5); check.eq(alive(), 4)
end)

check.run("an init line makes the setting: on at the start, saved, 0 or 1", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local s = f:read("*a"); f:close()
	check.eq(s:find('CreateClientConVar("kh2sora_town_music", "1", true, false,', 1, true) ~= nil, true)
end)

-- Sephiroth plan Task 19: his song a little louder near his end (cl_bossmood.lua)
check.run("the feeling's part of the volume: on a boss's song only, on top of the slider; it goes out from where it was", function()
	bossBoot(); cvars.kh2sora_music_volume = 0.6
	local x = 0.9
	KH2Sora.BossMoodSong = function() return x end
	frames(2); loaded(); frames(5); check.near(chan("052_i").vol, 0.45, 1e-6, "the world's music: as it is")
	me.boss = ROXAS; frames(1); loaded(); frames(2); check.near(chan("066_i").vol, 0.45 * 0.9, 1e-6)
	x = 1; frames(1); check.near(chan("066_i").vol, 0.45, 1e-6, "his slider, no more")
	x = 0.9; frames(1); me.boss, x = nil, 1; frames(3)
	local v = chan("066_i").vol; check.eq(v <= 0.45 * 0.9, true, "the fight is lost: no step up in what fades out"); check.eq(v > 0.3, true)
end)
