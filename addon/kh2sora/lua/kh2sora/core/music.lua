-- KH2's field and battle music (music plan task 3). Pure: works on objects with the methods of GMod's IGModAudioChannel, so
-- tests/test_music.lua runs it on simulated ones. Under GMod: local Music = include("kh2sora/core/music.lua").
--
-- KH2's switch (Params mus*, EXE): a fight fades the field track out (2 s) and pauses it,
-- the battle track starts from 0 s and comes up in 1 s; afterwards battle goes out in 3 s and the field goes on from its pause
-- (2 s). Every fade is a straight line from the volume reached so far. Death: both go out in 4 s (EXE);
-- Continue loads the area again, and the field track starts from 0 s in 20/240 s (EXE). The pause menu changes nothing.
-- A battle mode that is off for less than musFlip (a correction of GMod's prediction, one tick) was never off: battle goes on.
--
-- The loop (measured, our notes 7): GMod has no loop point, so a track is two files: the intro
-- file (start to LoopStart + 6 s) and the loop file, which the engine repeats to the sample. The loop file starts silently 2 s
-- after LoopStart, is brought onto the intro's position with a small playback rate, and takes over in a 50 ms crossfade once the
-- two are within 0.1 ms. Every step follows the positions, so a pause or a hitch at any moment is safe.
--
-- API
--   Music.fade(v) -> f             f.v; f:to(v, seconds); f:step(dt) -> true when it arrives
--   Music.track(row, intro, loop, name) -> t     row = gen/music.lua tracks[n] {rate, loop_start, loop_len}; the loop channel must
--                                  already repeat (EnableLooping). t:restart() (silent, at 0 s) t:resume() t:pause() t:tick(volume)
--   Music.director(field, battle | nil, log) -> d      battle nil = one track for both, a fight changes nothing
--     d:tick(dt, who, battle, volume)   who = "sora" | "dead" (a dead Sora) | "other"; battle = his battle mode; volume = full level
--     d:ok() false = a channel died; d:stop() releases every channel
--   Music.choose(gen, id, field, battle) -> the same set with his own songs in it    Music.songs(gen, first) -> {{id, name, kind}, ...}    Music.title(n)
--   Music.pick(gen, id) -> the set {id, name, field, battle} (the first one for an unknown id) | nil
--   Music.world(gen, id) -> exactly that world's set | nil (it or one of its songs is not in this build)
--   Music.mode(setting, in_town, town_music[, own]) -> "off" | "boss" (a boss's song only) | "all", set | nil      setting = kh2sora_music's number; set = the
--                                  world that plays whatever he chose (nil = his own choice); in_town = the Twilight Town map's area stands (KH2Sora.TownArea); own = the world of the area the camera is in, when it has one of its own
--   Music.town(set, has) -> set, or the town's own when has(set) is not true | nil: neither
--   Music.boss(gen, song) -> the set that plays a boss's song for both | nil (not in this build)
local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end

local abs, min, max = math.abs, math.min, math.max
local function P(n) return Params[n].value end

local Music = {}

-- s after LoopStart: the loop file starts, the crossfade may begin, it must begin (the intro file ends at 6); crossfade length
local GO, XAT, XLATE, XLEN = 2, 4, 5.5, 0.05
local IEND = 6                                -- the end of the intro file (builder/music/musicbake.py OVERLAP)
local NEAR, EXACT, FAR = 0.0001, 0.00003, 0.1 -- s apart: good enough to crossfade, leave alone, too far to nudge
local GAIN, NUDGE = 6, 0.1                    -- rate = 1 + gap * GAIN, at most NUDGE
local LATE = 0.05                             -- s a started / moved channel is behind (40-58 ms measured)
local STOPPED = 0                             -- GMOD_CHANNEL_STOPPED

local Fade = {}
Fade.__index = Fade
function Music.fade(v) return setmetatable({ v = v, goal = v, rate = 0 }, Fade) end
function Fade:to(v, sec)
	self.goal = v
	if sec <= 0 then self.v, self.rate = v, 0 else self.rate = abs(v - self.v) / sec end
	self.left = sec
end
function Fade:step(dt)
	if not self.left then return false end
	self.left = self.left - dt
	if self.left <= 1e-9 then
		self.v, self.left = self.goal, nil
		return true
	end
	self.v = self.v < self.goal and min(self.goal, self.v + self.rate * dt) or max(self.goal, self.v - self.rate * dt)
	return false
end

local Track = {}
Track.__index = Track
function Music.track(row, intro, loop, name)
	return setmetatable({ a = intro, lp = loop, ls = row.loop_start / row.rate, name = name or "?", on = false }, Track)
end

function Track:setRate(r)
	if r ~= self.rate then
		self.rate = r
		self.lp:SetPlaybackRate(r)
	end
end

function Track:restart()
	self.on = false
	self.a:Pause()
	self.lp:Pause()
	self.a:SetVolume(0)
	self.lp:SetVolume(0)
	self.st, self.xfrom, self.rate, self.moved = "intro", nil, nil, nil
	self:setRate(1)
	self.a:SetTime(0)
	self.lp:SetTime(GO + LATE)
end

function Track:resume()
	self.on = true
	if self.st ~= "loop" then self.a:Play() end
	if self.st ~= "intro" then self.lp:Play() end
end
function Track:pause()
	self.on = false
	self.a:Pause()
	self.lp:Pause()
end

-- -> the gap at the join in s, on the frame the loop file takes over for good
function Track:tick(vol)
	if not self.on then return end
	local w, joined = self.st == "loop" and 1 or 0, nil
	if self.st ~= "loop" then
		local ended = self.a:GetState() == STOPPED
		local now = ended and IEND or self.a:GetTime() - self.ls
		if self.st == "intro" and (now >= GO or ended) then
			self.st = "align"
			self.lp:Play()
		end
		if self.st == "align" then
			local d = now - self.lp:GetTime() -- s the loop file is behind
			-- a freeze at the start of the loop file: jump, then nudge. Intro over: go on where it ended, unless the loop file
			-- has played on past that
			local jump = ended and d > FAR or not ended and abs(d) > FAR
			if jump then
				self:setRate(1)
				self.lp:SetTime(max(0, ended and now or now + LATE))
				self.moved = now
				d = 0
			end
			self.off = d
			if ended or now >= XLATE then
				self:setRate(1)
				-- a channel moved just now needs LATE until it sounds
				self.st, self.xfrom = "cross", max(now, (self.moved or 0) + LATE)
				self.late = not ended
			elseif jump then -- next frame
			elseif abs(d) < NEAR and now >= XAT - 0.3 then
				self:setRate(1)
				if now >= XAT then self.st, self.xfrom = "cross", now end
			else
				self:setRate(abs(d) < EXACT and 1 or 1 + max(-NUDGE, min(NUDGE, d * GAIN)))
			end
		end
		if self.st == "cross" then
			if self.late and not ended then self.off = now - self.lp:GetTime() end -- forced: the gap as it turned out
			w = ended and 1 or max(0, min(1, (now - self.xfrom) / XLEN))
			if ended or now > self.xfrom + XLEN + 0.15 then
				self.st, joined, self.late = "loop", self.off, nil
				self.a:Pause()
			end
		end
	end
	self.a:SetVolume(vol * (1 - w))
	self.lp:SetVolume(vol * w)
	return joined
end

function Track:valid() return self.a:IsValid() and self.lp:IsValid() end
function Track:stop()
	self.on = false
	for _, c in ipairs({ self.a, self.lp }) do
		if c:IsValid() then c:Stop() end
	end
end

local Director = {}
Director.__index = Director
-- d.mode: nil = the field track has not started, "field", "battle", "dead", "other" (not Sora)
function Music.director(field, battle, log)
	local d = setmetatable({ f = field, b = battle, ff = Music.fade(0), bf = Music.fade(0), log = log or function() end }, Director)
	field:restart()
	if battle then battle:restart() end
	return d
end

function Director:switch(mode)
	local was = self.mode
	self.mode = mode
	if mode == "dead" or mode == "other" then
		self.log(mode == "dead" and "dead" or "leave")
		local sec = P(mode == "dead" and "musDeathOut" or "musLeave")
		self.ff:to(0, sec)
		self.bf:to(0, sec)
	elseif mode == "battle" then
		self.ff:to(0, P("musFieldOut"))
		if was == "field" and self.since and self.since < P("musFlip") then
			self.log("battle back")
		else
			self.log("battle")
			self.b:restart()
			self.bf = Music.fade(0)
		end
		self.bf:to(1, P("musBattleIn"))
		self.b:resume()
	else
		self.log((was == nil or was == "dead") and "field start" or "field")
		if was == "dead" then
			self.f:restart()
			self.ff = Music.fade(0)
		end
		self.since = was == "battle" and 0 or nil
		self.ff:to(1, was == nil and 0 or was == "battle" and P("musFieldIn") or P("musAreaFieldIn"))
		self.bf:to(0, was == "battle" and P("musBattleOut") or P("musAreaBattleOut"))
		self.f:resume()
	end
end

function Director:play(track, fade, vol)
	local off = track:tick(self.hush and 0 or vol * fade.v) -- hush: an own song's test play (cl_ownsong.lua)
	if off then self.log(("join %s off=%.3fms"):format(track.name, off * 1000)) end
end

function Director:tick(dt, who, battle, vol)
	if self.ff:step(dt) and self.ff.v == 0 then self.f:pause() end
	if self.b and self.bf:step(dt) and self.bf.v == 0 then self.b:pause() end
	if self.since then self.since = self.since + dt end
	local playing = self.mode == "field" or self.mode == "battle"
	if who ~= "sora" then
		if playing then self:switch(who) end
	elseif not playing then
		self:switch("field")
	elseif self.b and battle ~= (self.mode == "battle") then
		self:switch(battle and "battle" or "field")
	end
	self:play(self.f, self.ff, vol)
	if self.b then self:play(self.b, self.bf, vol) end
end

function Director:ok() return self.f:valid() and (not self.b or self.b:valid()) end
function Director:stop()
	self.f:stop()
	if self.b then self.b:stop() end
end

-- every song: its name and what KH2 uses it for (PUBLIC: the soundtrack's titles per file number, KH2 Randomizer's music list)
local SONGS = {
	["050"] = { "Dive into the Heart", "field" }, ["051"] = { "Fragments of Sorrow", "battle" }, ["052"] = { "The Afternoon Streets", "field" },
	["053"] = { "Working Together", "battle" }, ["054"] = { "Sacred Moon", "field" }, ["055"] = { "Deep Drive", "battle" },
	["059"] = { "A Fight to the Death", "boss" }, ["060"] = { "Darkness of the Unknown I", "boss" }, ["061"] = { "Darkness of the Unknown II", "boss" },
	["062"] = { "Darkness of the Unknown III", "boss" }, ["063"] = { "The 13th Reflection", "boss" }, ["064"] = { "What a Surprise?!", "field" },
	["065"] = { "Happy Holidays!", "battle" }, ["066"] = { "The Other Promise", "boss" }, ["067"] = { "Rage Awakened", "boss" },
	["068"] = { "Cavern of Remembrance", "field" }, ["069"] = { "Deep Anxiety", "battle" }, ["081"] = { "Beneath the Ground", "battle" },
	["082"] = { "The Escapade", "field" }, ["084"] = { "Arabian Daydream", "battle" }, ["085"] = { "Byte Striking", "battle" },
	["087"] = { "Disappeared", "boss" }, ["088"] = { "Sora", "story" }, ["089"] = { "Friends in My Heart", "story" }, ["090"] = { "Riku", "story" },
	["091"] = { "Kairi", "story" }, ["092"] = { "A Walk in Andante", "story" }, ["093"] = { "Villains of a Sort", "story" },
	["094"] = { "Organization XIII", "story" }, ["095"] = { "Apprehension", "story" }, ["096"] = { "Courage", "story" },
	["097"] = { "Laughter and Merriment", "story" }, ["098"] = { "Hesitation", "story" }, ["099"] = { "Missing You", "story" },
	["100"] = { "The Underworld", "field" }, ["101"] = { "Waltz of the Damned", "field" }, ["102"] = { "What Lies Beneath", "battle" },
	["103"] = { "Olympus Coliseum", "field" }, ["104"] = { "Dance of the Daring", "battle" }, ["106"] = { "Under the Sea (Japanese)", "Atlantica" },
	["107"] = { "Ursula's Revenge (Japanese)", "Atlantica" }, ["108"] = { "Part of Your World (Japanese)", "Atlantica" },
	["109"] = { "A New Day is Dawning (Japanese)", "Atlantica" }, ["110"] = { "The Encounter", "boss" }, ["111"] = { "Sinister Shadows", "boss" },
	["112"] = { "Fields of Honor", "battle" }, ["113"] = { "Swim This Way (Japanese)", "Atlantica" }, ["114"] = { "Tension Rising", "boss" },
	["115"] = { "The Corrupted", "boss" }, ["116"] = { "The Home of Dragons", "field" }, ["117"] = { "Rowdy Rumble", "boss" },
	["118"] = { "Lazy Afternoons", "field" }, ["119"] = { "Sinister Sundown", "battle" }, ["121"] = { "Desire for All That is Lost", "boss" },
	["122"] = { "Let's Sing and Dance! I", "field" }, ["123"] = { "Let's Sing and Dance! II", "field" }, ["127"] = { "A Day in Agrabah", "field" },
	["128"] = { "Arabian Dream", "battle" }, ["129"] = { "Isn't It Lovely", "field" }, ["130"] = { "Neverland Sky", "field" },
	["131"] = { "Dance to the Death", "boss" }, ["133"] = { "Magical Mystery", "field" }, ["135"] = { "Space Paranoids", "field" },
	["136"] = { "Byte Bashing", "battle" }, ["137"] = { "A Twinkle in the Sky", "field" }, ["138"] = { "Shipmeister's Shanty", "battle" },
	["139"] = { "Gearing Up", "field" }, ["141"] = { "Winnie the Pooh", "field" }, ["142"] = { "Crossing the Finish Line", "field" },
	["143"] = { "Mickey Mouse Club March", "field" }, ["144"] = { "This is Halloween", "field" }, ["145"] = { "Vim and Vigor", "boss" },
	["146"] = { "Roxas", "story" }, ["148"] = { "Blast Off!", "field" }, ["149"] = { "Spooks of Halloween Town", "battle" },
	["151"] = { "The 13th Struggle", "boss" }, ["152"] = { "Reviving Hollow Bastion", "field" }, ["153"] = { "Scherzo Di Notte", "battle" },
	["154"] = { "Nights of the Cursed", "field" }, ["155"] = { "He's a Pirate", "battle" }, ["158"] = { "Bounce-O-Rama", "field" },
	["159"] = { "Bounce-O-Rama (Speed Up Ver.)", "battle" }, ["164"] = { "Road to a Hero", "battle" }, ["185"] = { "The 13th Dilemma", "boss" },
	["186"] = { "Adventures in the Savannah", "field" }, ["187"] = { "Savannah Pride", "battle" }, ["188"] = { "One-Winged Angel", "boss" },
	["189"] = { "Monochrome Dreams", "field" }, ["190"] = { "Old Friends, Old Rivals", "battle" }, ["506"] = { "Under the Sea (English)", "Atlantica" },
	["507"] = { "Ursula's Revenge (English)", "Atlantica" }, ["508"] = { "Part of Your World (English)", "Atlantica" },
	["509"] = { "A New Day is Dawning (English)", "Atlantica" }, ["513"] = { "Swim This Way (English)", "Atlantica" },
	["517"] = { "Rowdy Rumble (Timeless River)", "boss" }, ["521"] = { "Desire for All That is Lost (Timeless River)", "boss" },
	["530"] = { "He's a Pirate (long intro)", "battle" },
}
function Music.title(num) return SONGS[num] and SONGS[num][1] or "Song " .. tostring(num) end

-- every song of this build: { { id = "052", name = "The Afternoon Streets (Twilight Town)" }, ... }. Those of the kinds in `first` come first
-- ("field" or "battle" and "boss": what the list is for), then the rest; by name inside a kind
local ORDER = { "field", "battle", "boss", "story", "Atlantica", "other" }
function Music.songs(gen, first)
	local tracks = type(gen) == "table" and type(gen.tracks) == "table" and gen.tracks or {}
	local world, rank, out = {}, {}, {}
	for _, s in ipairs(type(gen) == "table" and type(gen.sets) == "table" and gen.sets or {}) do
		world[s.field], world[s.battle] = world[s.field] or s.name, world[s.battle] or s.name -- (the Mysterious Tower fights to the town's song)
	end
	for i, k in ipairs(first or {}) do rank[k] = i end
	for i, k in ipairs(ORDER) do rank[k] = rank[k] or 10 + i end
	for n in pairs(tracks) do
		local kind = SONGS[n] and SONGS[n][2] or "other"
		out[#out + 1] = { id = n, name = Music.title(n) .. " (" .. (world[n] or kind) .. ")", kind = kind }
	end
	table.sort(out, function(a, b)
		if a.kind ~= b.kind then return rank[a.kind] < rank[b.kind] end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	return out
end

-- his own field / battle song (a track number) in place of the world's; "" or one this build lacks = the world's
function Music.choose(gen, id, field, battle)
	local s = Music.pick(gen, id)
	if not s then return nil end
	local function own(n, d)
		n = n and n:gsub("^%d%d?$", function(x) return ("%03d"):format(x) end) -- GMod saves 066 as 66
		return n and gen.tracks[n] and n or d
	end
	return { id = s.id, name = s.name, field = own(field, s.field), battle = own(battle, s.battle) }
end

-- a boss's song (plan 3 Task 6; core/bossgen.lua BossGen.SONGS): the set that plays it for field and battle (KH2's
-- "Bgm n n": a fight changes nothing) | nil when this build lacks it
function Music.boss(gen, song)
	local tr = type(gen) == "table" and type(gen.tracks) == "table" and gen.tracks or nil
	if not (song and tr and tr[song]) then return nil end
	return { id = "boss", name = Music.title(song), field = song, battle = song }
end

function Music.pick(gen, id)
	local sets = type(gen) == "table" and type(gen.sets) == "table" and gen.sets or {}
	local s = sets[1]
	for _, r in ipairs(sets) do if r.id == id then s = r end end
	local tr = type(gen) == "table" and gen.tracks
	return s and type(tr) == "table" and tr[s.field] and tr[s.battle] and s or nil
end

function Music.world(gen, id)
	local s = Music.pick(gen, id)
	return s and s.id == id and s or nil
end

Music.TOWN = "tt" -- the town's own pair
-- set = what Music.mode named, has(id) -> it can be played -> the pair to play: that one, else the town's | nil
function Music.town(set, has)
	if not set or has(set) then return set end
	return set ~= Music.TOWN and has(Music.TOWN) and Music.TOWN or nil
end
function Music.mode(setting, in_town, town_music, own)
	if setting == 0 then return "off" end
	if setting > 0 then return "all" end
	if in_town and town_music then return "all", own or Music.TOWN end
	return "boss"
end

return Music
