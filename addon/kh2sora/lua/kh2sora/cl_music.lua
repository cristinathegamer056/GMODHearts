-- KH2's field and battle music (music plan task 4). Client only: every player hears his own build's files and follows his own
-- battle mode (KS_bmode, core/bstance.lua); with another distance than KH2's (kh2sora_music_range) the server tells him in NW2Int
-- kh2sora_music_fight (sh_move.lua musicStep; -1 = KS_bmode counts). Rules and the loop: core/music.lua.
--
-- Plays with kh2sora_feature_music 1 (the host) AND this player's own kh2sora_music (GMODHearts menu) while this player is Sora: 1 = always, -1 (the
-- default: user 2026-12-23) = a boss's song in his fight and nothing else, not even loaded, 0 = off. Music in a video can be claimed. Files: gen/music.lua + sound/kh2sora_music/ from Convert-Sora.
-- Volume = KH2's 75 % x kh2sora_music_volume; GMod's main volume applies to every channel by itself. GMod's music slider
-- (snd_musicvolume) does not count: it made 100 % here play at 24 % for the user (s13).
-- A PS2 build's files have the 75 % in them already (gen.level): it counts once.
--   KH2Sora.MusicSongs() -> {{id, name}, ...}, every song of this build
--   KH2Sora.MusicStatus() -> text for the menu          KH2Sora.MusicSets() -> {{id, name}, ...} of this build ({} with the feature at 0)
-- Tests (kh2sora_debug_tools 1 on this client; tests/live/music.live): kh2sora_dbg_music menu <s> opens the pause menu for that
-- long; kh2sora_dbg_music freeze <ms> <at> stops the game that long once the field track's intro file is at <at> s.
-- Boss fights (plan 3 Task 6, spec rule 11): a fighter (NW2Entity kh2sora_boss, sv_boss.lua; to the end of the finish scene:
-- KH2Sora.BossFinishSong, cl_boss.lua) hears the boss's song (core/bossgen.lua BossGen.SONGS) for field and battle; the music
-- before it goes out in BOSS_FADE and stops, the song starts from 0 s; after the fight the same back to the world's set (from
-- 0 s). A watcher hears the world's music. A song this build lacks: the world's music, one line. With -1 there is no world's music: silence.
-- A saved 0 may be a choice or just what an older version saved (D-BOSS-141): such a player is told once, in his first boss fight after the start scene, where
-- the song is switched on (decided, 2026-12-23). Remembered in data/kh2sora/boss_song_told.txt on his own PC. His setting is not touched.
-- Who switches the music off while this runs has seen the setting: remembered as told, no line.
-- The Twilight Town map (town plan Task 11, D-TOWN-7): while its area stands (KH2Sora.TownArea, sh_town.lua) and kh2sora_town_music is 1, -1 plays the
-- town's own pair too (Music.mode); he is told so once on this PC when it has begun (data/kh2sora/town_music_told.txt).
-- An area with a pair of its own (`music` in its row of Town.AREAS, KH2Sora.TownMusic: the Mysterious Tower's "mt") plays that while this screen shows it, with the same
-- fade as round a boss's song. A build without that pair, or it failed: the town's in its place.
-- The town's set failed: only boss songs until a setting changes; a boss's song failed: the town's music after the fight, his song again in the next.
-- His own song in a boss's fight (cl_ownsong.lua, core/ownsong.lua; user 2026-12-26): in place of the number a key "own:<file>", everything else as with KH2's: when
-- it starts, fades and ends. It fails, at the start or later: KH2's song for the rest of this fight, and one message. A build without music plays it too (EMPTY).
-- Logs: MUSIC told | town told | town: tt is not in this build ... | town: its music failed ... | town: <id> failed ... | area <id> | none ... | load <id> | field start | battle | battle back | field | dead | leave | join <n> off=<ms> | stop <why> |
-- boss <song> | boss end | boss song <n> is not in this build ... | ERROR ...
if not CLIENT then return end

local Music = include("kh2sora/core/music.lua")
local Params = include("kh2sora/core/params.lua")
local BossGen = include("kh2sora/core/bossgen.lua")
local BossIntro = include("kh2sora/core/bossintro.lua")
local OwnSong = include("kh2sora/core/ownsong.lua")
-- s: the music before / after a boss's song goes out (KH2's area change fades 4.0 or 1.0 s, EXE; which one his
-- room uses is not read: GUESS 1.0, D-BOSS-24); a director told "other" fades both its tracks out in 1 s (core/music.lua)
local BOSS_FADE = 1
local GEN = "kh2sora/gen/music.lua"

local cvFeature, cvOn = GetConVar("kh2sora_feature_music"), GetConVar("kh2sora_music")
local cvVol, cvSet = GetConVar("kh2sora_music_volume"), GetConVar("kh2sora_music_set")
local cvField, cvBattle = GetConVar("kh2sora_music_field"), GetConVar("kh2sora_music_battle") -- his own songs (decided s9)
local cvTown = GetConVar("kh2sora_town_music")
local function choice(song, set) -- set: the town's (Music.mode); it does not count while a boss's song plays
	if set and not song then return "town:" .. set .. "|||" end -- (his own choice may be the same world: another key)
	return cvSet:GetString() .. "|" .. cvField:GetString() .. "|" .. cvBattle:GetString() .. "|" .. (song or "")
end
local function towns(id) return id ~= nil and id:find("^town:") ~= nil end
local function songOf(id) return id and id:match("|([^|]*)$") or "" end

-- after a live file ran this again: the old channels must not play on
if KH2Sora.MusicStop then KH2Sora.MusicStop("reload") end

local gen, asked          -- gen/music.lua; false = none in this build
local director, status    -- status: nil (idle) | "Loading" | "Playing: ..." | "Error, ..."
local loading, setId      -- the load that counts ({} per load; a file that comes for another one is stopped), its choice()
local last, thought = nil, false
local menuEnd, freeze     -- kh2sora_dbg_music
local fading = {}         -- directors going out after a boss's song came or went: { d, last, left, k }
local mood = 1            -- what the player's own extra leaves of his volume on a boss's song (cl_bossmood.lua: never more than 1)
local lacks = {}          -- boss songs this build lacks, and the town's set (their line was written)
local broken = {}         -- [a set of the town] = true: it failed (a file, a dead channel): as if the build lacked it, until a setting changes or the town is gone

local function featureOn() return cvFeature ~= nil and cvFeature:GetBool() end
local function wanted() -- > 0 always, < 0 only a boss's song, 0 off
	return cvOn and cvOn:GetFloat() or 0
end
local EMPTY = { sets = {}, tracks = {} } -- gen while an own song plays in a build without music
local function log(fmt, ...) KH2Sora.Log("MUSIC " .. fmt, ...) end
local function instead(id) return id == Music.TOWN and "only boss songs" or "the town's music" end
local function playable(id) -- a set of the town
	if broken[id] then return false end
	if not gen or Music.world(gen, id) then return true end
	if not lacks[id] then lacks[id] = true; log("town: %s is not in this build: %s", id, instead(id)) end
	return false
end
local function plays() -- -> true = only a boss's song, the set that plays whatever he chose | nil (not asked while the music is off)
	local mode, set = Music.mode(wanted(), KH2Sora.TownArea ~= nil and KH2Sora.TownArea() ~= nil, cvTown ~= nil and cvTown:GetBool(), KH2Sora.TownMusic and KH2Sora.TownMusic())
	if not set then
		if next(broken) then broken = {} end
		return mode == "boss"
	end
	set = Music.town(set, playable)
	return set == nil, set
end

local function stop(why)
	if director or loading then log("stop %s", why) end
	if loading then for _, c in pairs(loading) do if c:IsValid() then c:Stop() end end end
	if director then director:stop() end -- Stop() first: a channel without a Lua reference plays on
	for _, f in ipairs(fading) do f.d:stop() end
	director, loading, status, last, fading = nil, nil, nil, nil, {}
end
KH2Sora.MusicStop = stop

local fightSong -- KH2's number for the fight he is in
local again    -- its channel died and it was started again: once in a fight
local function ownBroke(f, why) -- status nil: the next frame begins KH2's
	local out = fading -- (the world's music goes on going out)
	fading = {}
	stop("own song")
	fading = out
	KH2Sora.OwnSongBroke(f, why, Music.boss(gen, fightSong) ~= nil)
end
local function fail(fmt, ...)
	local f = OwnSong.file(songOf(setId))
	if f then return ownBroke(f, "it stopped by itself") end
	log("ERROR " .. fmt, ...)
	stop("error")
	status = "Error, see the console"
	if towns(setId) then
		local id = setId:match("^town:([^|]*)")
		broken[id] = true
		log("town: %s: %s until a setting is changed", id == Music.TOWN and "its music failed" or id .. " failed", instead(id))
	end
end

local function start(set)
	local chans, n = {}, 0
	loading, status = chans, "Loading"
	log("load %s field=%s battle=%s", set.id, set.field, set.battle)
	local nums = set.field ~= set.battle and { set.field, set.battle } or { set.field } -- the same song twice: it plays on through a fight
	local function track(num) return Music.track(gen.tracks[num], chans[num .. "intro"], chans[num .. "loop"], num) end
	for _, num in ipairs(nums) do
		for _, part in ipairs({ "intro", "loop" }) do
			local path = gen.tracks[num][part]
			sound.PlayFile(path, "noplay noblock", function(c, err, name)
				local ok = c and c:IsValid()
				if loading ~= chans then
					if ok then c:Stop() end
					return
				end
				if not ok then return fail("%s: %s %s", path, tostring(err), tostring(name)) end
				if part == "loop" then c:EnableLooping(true) end
				chans[num .. part] = c
				n = n + 1
				if n < 2 * #nums then return end
				loading = nil
				director = Music.director(track(set.field), nums[2] and track(set.battle), log)
				status = "Playing: " .. Music.title(set.field) .. (nums[2] and ", in a fight " .. Music.title(set.battle) or "")
			end)
		end
	end
end

local function startOwn(f)
	local chans = {}
	loading, status = chans, "Loading"
	log("load own song %s", f)
	KH2Sora.OwnSongLoad(f, gen.level, chans, function() return loading == chans end, function(track, why)
		if not track then return ownBroke(f, why) end
		loading = nil
		director = Music.director(track, nil, log)
		status = "Playing: " .. f
	end)
end

local function readGen()
	if asked then return end
	asked = true
	KH2Sora.GenLoad:when(GEN, { ownfirst = true, once = true }, function(t)
		gen = t and Music.pick(t, "") and t or false
		if not gen then log("none: no KH2 music in this build (see PLAYER_GUIDE)") end
	end)
end

local function inFight(ply)
	if not ply.GetKS_bmode then return false end
	local own = ply:GetNW2Int("kh2sora_music_fight", -1)
	if own >= 0 then return own == 1 end
	return ply:GetKS_bmode() == 1
end

-- this player's boss song (a fighter, or his finish scene still on)
local function hisSong(ply)
	local song = KH2Sora.BossFinishSong and KH2Sora.BossFinishSong() or nil
	if not song and ply.GetNW2Entity then
		local e = ply:GetNW2Entity("kh2sora_boss")
		if IsValid(e) and e.GetBossName then song = BossGen.SONGS[e:GetBossName()] end
	end
	fightSong = song
	if not song then again = nil end
	return KH2Sora.OwnSongFor and KH2Sora.OwnSongFor(song) or song
end
local function bossSong(ply, only) -- when this build has it
	local song = hisSong(ply)
	if song and not OwnSong.file(song) and not Music.boss(gen, song) then
		if not lacks[song] then lacks[song] = true; log("boss song %s is not in this build: %s", song, only and "no music" or "the world's music") end
		return nil
	end
	return song
end

-- load his song's set, else the town's, else the chosen world set
local function begin(song, own)
	setId = choice(song, own)
	if OwnSong.file(song) then return startOwn(OwnSong.file(song)) end
	if gen == EMPTY then gen = false return end
	local set = song and Music.boss(gen, song) or own and Music.world(gen, own)
		or Music.choose(gen, cvSet:GetString(), cvField:GetString(), cvBattle:GetString())
	if not set then return fail("set %s: a track is missing", cvSet:GetString()) end
	return start(set)
end

local function fadeTick(vol)
	local t = SysTime()
	for i = #fading, 1, -1 do
		local f = fading[i]
		local dt = t - f.last
		f.last, f.left = t, f.left - dt
		f.d:tick(dt, "other", false, vol * f.k)
		if f.left <= 0 then f.d:stop(); table.remove(fading, i) end
	end
end

local TOLD = "kh2sora/boss_song_told.txt"
local told, before -- he knows where the setting is; its value at the last look
local function remember()
	told = true
	file.CreateDir("kh2sora")
	file.Write(TOLD, "1")
end

local function update()
	if before and before ~= 0 and wanted() == 0 and not told then remember() end -- he switched it off himself
	before = wanted()
	if not featureOn() or wanted() == 0 then
		if next(broken) then broken = {} end
		if status or #fading > 0 then stop("off") end
		return
	end
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local sora = KH2Sora.IsSora(ply)
	if #fading > 0 then fadeTick(Params.musVol.value / (gen and gen.level or 1) * cvVol:GetFloat()) end
	local only, own = plays()
	if not director then
		-- an error at -1: his song came or went (or the setting changed), so the music may try again
		if status and not loading and wanted() < 0 and choice(hisSong(ply), own) ~= setId then status = nil end
		if only and not loading and not hisSong(ply) then
			status = nil -- (an error: the next fight tries again)
			return
		end
		if not sora or status then return end -- loading, or an error: the switch tries again
		readGen()
		if not gen or gen == EMPTY then
			if gen == nil then return end -- (not known yet)
			gen = OwnSong.file(hisSong(ply)) and EMPTY or false
			if not gen then return end
		end
		only, own = plays() -- (now it knows the build)
		local song = bossSong(ply, only)
		if song or not only then begin(song, own) end
		return
	end
	director.hush = KH2Sora.OwnSongTesting ~= nil and KH2Sora.OwnSongTesting() ~= nil
	if only and songOf(setId) == "" then return stop("off") end -- the world's
	local song = bossSong(ply, only)
	if choice(song, own) ~= setId then
		local other = own and not song and towns(setId) -- another area of the town with a pair of its own: with the same fade
		if songOf(setId) == (song or "") and not other then return stop("set") end
		-- his song came or went: the music now goes out in BOSS_FADE, the other one loads at once
		log(other and "area %s" or song and "boss %s" or "boss end", song or own)
		fading[#fading + 1] = { d = director, last = SysTime(), left = BOSS_FADE, k = mood }
		director, status, last = nil, nil, nil
		if song or not only then begin(song, own) end
		return
	end
	if not director:ok() then
		if song and not again and not OwnSong.file(song) then
			again = true
			log("boss song: a channel died, again from its start")
			return stop("died") -- (status nil: the next frame loads it)
		end
		return fail("a channel died")
	end
	local t = SysTime()
	mood = song and KH2Sora.BossMoodSong and KH2Sora.BossMoodSong() or 1
	local vol = Params.musVol.value / (gen.level or 1) * cvVol:GetFloat() * mood
	director:tick(last and t - last or 0, not sora and "other" or ply:Alive() and not (KH2Sora.DownT0 and KH2Sora.DownT0(ply) > 0) and "sora" or "dead", inFight(ply), vol)
	last = t
	if freeze and director.f.on and director.f.st ~= "loop" and director.f.a:GetTime() >= freeze.at then
		log("freeze %d ms at %.3f", freeze.ms, director.f.a:GetTime())
		local e = SysTime() + freeze.ms / 1000
		freeze = nil
		while SysTime() < e do end
	end
end

-- the town's music plays without a setting touched, so he is told where it is switched off
local TOWN_TOLD = "kh2sora/town_music_told.txt"
local TOWN_LINE = "Twilight Town plays its own music. You can switch it off in the GMODHearts menu, page Music and sound. Videos with it can be claimed."
local townTold
local function tellTown()
	if townTold or not director or not towns(setId) or wanted() >= 0 then return end
	townTold = true
	if file.Read(TOWN_TOLD, "DATA") ~= nil then return end
	file.CreateDir("kh2sora")
	file.Write(TOWN_TOLD, "1")
	KH2Sora.OwnLine(TOWN_LINE)
	log("town told")
end

local AFTER = 0.5 -- s after the start scene (ours)
local function tell()
	if told or wanted() ~= 0 or not featureOn() then return end
	local ply = LocalPlayer()
	local e = IsValid(ply) and ply.GetNW2Entity and ply:GetNW2Entity("kh2sora_boss")
	local song = IsValid(e) and e.GetBossName and BossGen.SONGS[e:GetBossName()]
	if not song or not KH2Sora.IsSora(ply) then return end
	local begun = ply:GetNW2Float("kh2sora_introt", 0)
	if begun <= 0 or CurTime() < begun + BossIntro.read(ply:GetNW2String("kh2sora_intro", ""), begun).len + AFTER or KH2Sora.BossHold and KH2Sora.BossHold(ply) then return end
	if told == nil then
		told = file.Read(TOLD, "DATA") ~= nil
		if told then return end
	end
	readGen()
	if not Music.boss(gen, song) then return end -- (not read yet, or not in this build)
	remember()
	local line = "This boss has his own song, but your music is off. To hear it: hold Q, then Utilities, GMODHearts, KH2 music: \"Only in boss fights\". You are told this only once."
	KH2Sora.OwnLine(line)
	log("told")
end

hook.Add("Think", "kh2sora_music", function()
	thought = true
	update()
	tell() -- (after it: it sees that he has just switched it off)
	tellTown()
end)
-- Think stops in the single player pause menu (measured), this hook does not. KH2's pause menu leaves the music and its fades
-- alone (no pause code among the callers of EXE), so everything goes on from here
hook.Add("DrawOverlay", "kh2sora_music", function()
	if not thought then update() end
	thought = false
	if menuEnd and SysTime() > menuEnd then
		menuEnd = nil
		gui.HideGameUI()
		log("menu closed")
	end
end)

hook.Add("ShutDown", "kh2sora_music", function() stop("shutdown") end)

concommand.Add("kh2sora_dbg_music", function(_, _, a)
	local tools, op, x, at = GetConVar("kh2sora_debug_tools"), a[1], tonumber(a[2] or ""), tonumber(a[3] or "")
	if not (tools and tools:GetBool()) then return log("ERROR kh2sora_dbg_music refused: kh2sora_debug_tools is 0") end
	if op == "menu" and x and x > 0 and x <= 60 then
		menuEnd = SysTime() + x
		log("menu open")
		gui.ActivateGameUI()
	elseif op == "freeze" and x and x > 0 and x <= 10000 and at then
		freeze = { ms = x, at = at }
	else
		log("ERROR usage: kh2sora_dbg_music menu <1..60 s> | freeze <1..10000 ms> <at s>")
	end
end)

function KH2Sora.MusicStatus()
	if not featureOn() then return "Turned off by the host (kh2sora_feature_music 0)" end -- and the build's table stays unread
	if gen == nil then readGen() end
	if gen == false or gen == EMPTY and not status then return "Not in your build" end
	local w = wanted()
	if status then return status end
	if w == 0 then return "Off" end
	if not plays() then return "Plays while you are Sora" end
	if not gen then return "Plays in boss fights" end -- (not read yet)
	local ply = LocalPlayer()
	local song = IsValid(ply) and hisSong(ply)
	if song then return (OwnSong.file(song) or Music.boss(gen, song)) and "Plays in boss fights" or "This boss's song is not in your build" end
	for _, n in pairs(BossGen.SONGS) do
		if Music.boss(gen, n) then return "Plays in boss fights" end
	end
	return "No boss's song is in your build"
end

function KH2Sora.MusicSets()
	if not featureOn() then return {} end
	if gen == nil then readGen() end
	return gen and gen.sets or {}
end

function KH2Sora.MusicSongs(first)
	if not featureOn() then return {} end
	if gen == nil then readGen() end
	return gen and Music.songs(gen, first) or {}
end
