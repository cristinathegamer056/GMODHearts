-- KH2's field and battle music (music plan task 4). Client only: every player hears his own build's files and follows his own
-- battle mode (KS_bmode, core/bstance.lua); with another distance than KH2's (kh2sora_music_range) the server tells him in NW2Int
-- kh2sora_music_fight (sh_move.lua musicStep; -1 = KS_bmode counts). Rules and the loop: core/music.lua.
--
-- Plays with kh2sora_feature_music 1 (the host) AND kh2sora_music 1 (this player's own switch, GMODHearts menu, default 0: music
-- in a video can be claimed) while this player is Sora. Files: gen/music.lua + sound/kh2sora_music/ from Convert-Sora.
-- Volume = KH2's 75 % x kh2sora_music_volume; GMod's main volume applies to every channel by itself. GMod's music slider
-- (snd_musicvolume) does not count: it made 100 % here play at 24 % for the user (s13).
-- A PS2 build's files have the 75 % in them already (gen.level): it counts once.
--   KH2Sora.MusicSongs() -> {{id, name}, ...}, every song of this build
--   KH2Sora.MusicStatus() -> text for the menu          KH2Sora.MusicSets() -> {{id, name}, ...} of this build ({} with the feature at 0)
-- Tests (kh2sora_debug_tools 1 on this client; tests/live/music.live): kh2sora_dbg_music menu <s> opens the pause menu for that
-- long; kh2sora_dbg_music freeze <ms> <at> stops the game that long once the field track's intro file is at <at> s.
-- Logs: MUSIC none ... | load <id> | field start | battle | battle back | field | dead | leave | join <n> off=<ms> | stop <why> | ERROR ...
if not CLIENT then return end

local Music = include("kh2sora/core/music.lua")
local Params = include("kh2sora/core/params.lua")
local GEN = "kh2sora/gen/music.lua"

local cvFeature, cvOn = GetConVar("kh2sora_feature_music"), GetConVar("kh2sora_music")
local cvVol, cvSet = GetConVar("kh2sora_music_volume"), GetConVar("kh2sora_music_set")
local cvField, cvBattle = GetConVar("kh2sora_music_field"), GetConVar("kh2sora_music_battle") -- his own songs (decided s9)
local function choice() return cvSet:GetString() .. "|" .. cvField:GetString() .. "|" .. cvBattle:GetString() end

-- after a live file ran this again: the old channels must not play on
if KH2Sora.MusicStop then KH2Sora.MusicStop("reload") end

local gen, asked          -- gen/music.lua; false = none in this build
local director, status    -- status: nil (idle) | "Loading" | "Playing: ..." | "Error, ..."
local loading, setId      -- the load that counts ({} per load; a file that comes for another one is stopped), its choice()
local last, thought = nil, false
local menuEnd, freeze     -- kh2sora_dbg_music

local function featureOn() return cvFeature ~= nil and cvFeature:GetBool() end
local function log(fmt, ...) KH2Sora.Log("MUSIC " .. fmt, ...) end

local function stop(why)
	if director or loading then log("stop %s", why) end
	if loading then for _, c in pairs(loading) do if c:IsValid() then c:Stop() end end end
	if director then director:stop() end -- Stop() first: a channel without a Lua reference plays on
	director, loading, status, last = nil, nil, nil, nil
end
KH2Sora.MusicStop = stop

local function fail(fmt, ...)
	log("ERROR " .. fmt, ...)
	stop("error")
	status = "Error, see the console"
end

local function start(set)
	local chans, n = {}, 0
	loading, setId, status = chans, choice(), "Loading"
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

local function update()
	if not (featureOn() and cvOn and cvOn:GetBool()) then
		if status then stop("off") end
		return
	end
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local sora = KH2Sora.IsSora(ply)
	if not director then
		if not sora or status then return end -- loading, or an error: the switch tries again
		readGen()
		if not gen then return end
		local set = Music.choose(gen, cvSet:GetString(), cvField:GetString(), cvBattle:GetString())
		if not set then return fail("set %s: a track is missing", cvSet:GetString()) end
		return start(set)
	end
	if choice() ~= setId then return stop("set") end
	if not director:ok() then return fail("a channel died") end
	local t = SysTime()
	local vol = Params.musVol.value / (gen.level or 1) * cvVol:GetFloat()
	director:tick(last and t - last or 0, not sora and "other" or ply:Alive() and "sora" or "dead", inFight(ply), vol)
	last = t
	if freeze and director.f.on and director.f.st ~= "loop" and director.f.a:GetTime() >= freeze.at then
		log("freeze %d ms at %.3f", freeze.ms, director.f.a:GetTime())
		local e = SysTime() + freeze.ms / 1000
		freeze = nil
		while SysTime() < e do end
	end
end

hook.Add("Think", "kh2sora_music", function()
	thought = true
	update()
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
	if gen == false then return "Not in your build" end
	return status or (cvOn and cvOn:GetBool() and "Plays while you are Sora" or "Off")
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
