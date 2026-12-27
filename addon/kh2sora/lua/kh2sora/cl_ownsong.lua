KH2Sora = KH2Sora or {}
-- A player's own song in a boss's fight: garrysmod/data/kh2sora/music/*.mp3, .ogg, .wav, only on his own PC and only for his own ears (core/ownsong.lua: names,
-- limits, the loop's text file, the readme). cl_music.lua plays it where KH2's song would play; nothing here runs, and no file is asked for, while a boss's
-- setting is "" (KH2's own) and the settings page is shut.
--   KH2Sora.OwnSongFor(n) -> OwnSong.key(file) | nil     what he chose in place of KH2's song n (BossGen.SONGS); nil also when that file failed in this fight (and he has picked no other since).
--       OwnSongFor(nil) = he is in no fight: the next one tries again
--   KH2Sora.OwnSongLoad(file, gain, chans, still, done)  opens it; still() false = nobody waits any more; done(track) | done(nil, why). chans = where its channels go
--   KH2Sora.OwnSongBroke(file, why, kh2)                 not again in this fight, and one message; kh2 = KH2's song is there instead
--   KH2Sora.OwnSongList() -> { { file, why } .. }        the folder as it is (looked at every LOOK s at most)
--   KH2Sora.OwnSongTesting() -> boss | nil               the settings' test play is on (cl_music.lua is silent then)
-- Commands: kh2sora_song_folder (makes the folder, says where it is), kh2sora_song_test <boss> (test play on / off).
-- Logs: MUSIC own song <file> ... (core/ownsong.lua's words)
if not CLIENT then return end

local OwnSong = include("kh2sora/core/ownsong.lua")
local BossGen = include("kh2sora/core/bossgen.lua")
local Params = include("kh2sora/core/params.lua")
local LOOK = 2          -- s between two looks into the folder
local TEST, OUT = 15, 1 -- s of the test play, and how long it goes out (ours)
local BEFORE = 7        -- with a loop file it starts so long before the end point, so the join is heard

local cvs, boss_of = {}, {}
for _, b in ipairs(OwnSong.SHOWN) do
	cvs[b[1]] = CreateClientConVar(OwnSong.cvar(b[1]), "", true, false, "Your own song in " .. b[2] .. "'s fight: a file in data/kh2sora/music (empty = Kingdom Hearts II's own; this client only)")
	boss_of[BossGen.SONGS[b[1]] or ""] = b[1]
end
local function log(fmt, ...) KH2Sora.Log("MUSIC " .. fmt, ...) end
local function path(f) return OwnSong.DIR .. "/" .. f end

local broke, chosen = {}, nil -- [file] = true: not again in this fight, until he picks another one; what he had picked at the last look
function KH2Sora.OwnSongBroke(f, why, kh2)
	broke[f] = true
	log("own song %s: %s", f, why)
	KH2Sora.OwnLine(OwnSong.failed(f, why, kh2))
end
function KH2Sora.OwnSongFor(n)
	if not n then
		if next(broke) then broke = {} end
		return nil
	end
	local cv = cvs[boss_of[n] or ""]
	local f = cv and cv:GetString() or ""
	if f ~= chosen then
		chosen = f
		if next(broke) then broke = {} end
	end
	if f == "" or broke[f] then return nil end
	return OwnSong.key(f)
end

function KH2Sora.OwnSongLoad(f, gain, chans, still, done)
	local why = OwnSong.bad_name(f) or not file.Exists(path(f), "DATA") and "the file is not in the folder" or OwnSong.too_big(file.Size(path(f), "DATA") or 0)
	if why then return done(nil, why) end
	local function open(name, cb)
		sound.PlayFile("data/" .. path(f), "noplay noblock", function(c, err, text)
			local ok = c and c:IsValid()
			if not still() then
				if ok then c:Stop() end
				return
			end
			if not ok then
				log("own song %s: %s %s", f, tostring(err), tostring(text))
				return done(nil, "Garry's Mod cannot play it" .. (system.IsLinux() and f:find("%u") and ". Try a file name in small letters" or ""))
			end
			chans[name] = c
			return cb(c)
		end)
	end
	open("a", function(a)
		local len = a:GetLength()
		local bad = OwnSong.bad_length(len)
		if bad then return done(nil, bad) end
		local text, loop, wrong = OwnSong.loop_file(f), nil, nil
		if text:lower() ~= "readme.txt" and file.Exists(path(text), "DATA") then
			loop, wrong = OwnSong.loop((file.Read(path(text), "DATA") or ""):sub(1, 2000), len)
			if wrong then
				log("own song %s: %s", text, wrong)
				KH2Sora.OwnLine(OwnSong.loop_failed(f, wrong))
			end
		end
		if not loop then
			a:EnableLooping(true)
			return done(OwnSong.track(a, nil, nil, gain, f))
		end
		open("b", function(b) done(OwnSong.track(a, b, loop, gain, f)) end)
	end)
end

local function folder()
	file.CreateDir(OwnSong.DIR)
	if not file.Exists(OwnSong.DIR .. "/readme.txt", "DATA") then file.Write(OwnSong.DIR .. "/readme.txt", OwnSong.README) end
end
local names, looked = {}, nil
function KH2Sora.OwnSongList()
	if looked and RealTime() - looked < LOOK then return names end
	looked, names = RealTime(), {}
	for _, f in ipairs(file.Find(OwnSong.DIR .. "/*", "DATA") or {}) do
		if OwnSong.is_song(f) then names[#names + 1] = { f, OwnSong.bad_name(f) or OwnSong.too_big(file.Size(path(f), "DATA") or 0) } end
	end
	table.sort(names, function(a, b) return a[1]:lower() < b[1]:lower() end)
	return names
end
concommand.Add("kh2sora_song_folder", function()
	folder()
	looked = nil
	KH2Sora.OwnLine("Your own songs: " .. OwnSong.WHERE)
end, nil, "Makes the folder for your own songs and says where it is")

-- ---------------------------------------------------------------- the test play
local test -- { boss, file, chans, track, left, last, menu }
function KH2Sora.OwnSongTesting() return test and test.boss or nil end
local function stop()
	if not test then return end
	local t = test
	test = nil
	hook.Remove("DrawOverlay", "kh2sora_ownsong")
	if t.track then t.track:stop() end
	for _, c in pairs(t.chans) do if c:IsValid() then c:Stop() end end
end
KH2Sora.OwnSongStop = stop
local function fighting()
	local me = LocalPlayer()
	return KH2Sora.BossFinishSong and KH2Sora.BossFinishSong() ~= nil or IsValid(me) and me.GetNW2Entity ~= nil and IsValid(me:GetNW2Entity("kh2sora_boss"))
end
local function tick() -- (DrawOverlay: also while the pause menu holds the game)
	local t, now = test, SysTime()
	if fighting() or cvs[t.boss]:GetString() ~= t.file or t.menu and KH2Sora.SetMenuOpen and not KH2Sora.SetMenuOpen() then return stop() end
	if not t.track then return end
	t.left, t.last = t.left - (now - (t.last or now)), now
	if t.left <= 0 then return stop() end
	t.track:tick(Params.musVol.value * GetConVar("kh2sora_music_volume"):GetFloat() * math.min(1, t.left / OUT))
	if not t.track:valid() then
		stop()
		KH2Sora.OwnLine(OwnSong.test_failed(t.file, "it stopped by itself"))
	end
end
concommand.Add("kh2sora_song_test", function(_, _, a)
	local boss = a[1] or OwnSong.SHOWN[1][1]
	if test then return stop() end
	local f = cvs[boss] and cvs[boss]:GetString() or ""
	if f == "" then return KH2Sora.OwnLine("Pick one of your own songs first.") end
	if fighting() then return KH2Sora.OwnLine("Not during a boss fight.") end
	local t = { boss = boss, file = f, chans = {}, left = TEST, menu = KH2Sora.SetMenuOpen ~= nil and KH2Sora.SetMenuOpen() }
	test = t
	hook.Add("DrawOverlay", "kh2sora_ownsong", tick)
	KH2Sora.OwnSongLoad(f, 1, t.chans, function() return test == t end, function(track, why)
		if not track then
			stop()
			return KH2Sora.OwnLine(OwnSong.test_failed(f, why))
		end
		t.track = track
		track:restart(track.loop and math.max(0, track.loop.to - BEFORE) or 0)
		track:resume()
	end)
end, nil, "Plays your own song for a boss for 15 seconds, or stops it: kh2sora_song_test sephiroth")
hook.Add("ShutDown", "kh2sora_ownsong", stop)
