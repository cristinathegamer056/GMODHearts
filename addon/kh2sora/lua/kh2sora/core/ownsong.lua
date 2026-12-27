-- A player's own song in a boss's fight, from a file on his own PC (decided, 2026-12-26; D-OWN-1). We ship none, name none and link none.
-- Pure: no GMod globals (glue: cl_ownsong.lua files and test play, cl_music.lua the fight, core/setmenu.lua the rows; tests/test_ownsong.lua).
--   OwnSong.SHOWN = { { boss, name } .. }     the bosses with a row and a ConVar of their own. Another boss = one line here
--   OwnSong.cvar(boss) -> its ConVar's name ("" = KH2's own song, else a file name in the folder)
--   OwnSong.key(file) -> what cl_music.lua calls the song; OwnSong.file(key) -> the file | nil: a song of KH2's
--   OwnSong.is_song(file) -> true (mp3, ogg, wav)
--   OwnSong.bad_name(file) -> nil | why it cannot be used under that name (GMod cannot play names with letters outside ASCII: PUBLIC, garrysmod issue 2304)
--   OwnSong.too_big(bytes), OwnSong.bad_length(seconds) -> nil | why
--   OwnSong.options(names, chosen) -> { { value, label, grey = why } .. }      for the list; names = { { file, why } .. }
--   OwnSong.loop(text, seconds) -> { from, to } | nil, why    the small text file beside the song (OwnSong.README)
--   OwnSong.track(a, b | nil, loop | nil, gain, name) -> t    as core/music.lua's track (the same calls, so the director fades, pauses and ends it like
--       KH2's): b nil = one channel that already repeats the whole file; else two channels on the same file, which take turns: while one plays up to
--       `to`, the other runs silently in front of `from`, is brought onto it with a small playback rate and takes over in a 50 ms crossfade
--       t:restart(at) = silent, at `at` seconds (0). gain = what the volume is multiplied with
local abs, min, max = math.abs, math.min, math.max
local OwnSong = {}

OwnSong.SHOWN = { { "sephiroth", "Sephiroth" } }
OwnSong.DIR = "kh2sora/music" -- below garrysmod/data: Setup and updates never touch it
OwnSong.WHERE = "Open your Garry's Mod folder (Steam: right-click Garry's Mod > Manage > Browse local files), then garrysmod > data > kh2sora > music."
OwnSong.MAX_BYTES, OwnSong.MAX_S, OwnSong.MIN_S = 100 * 1024 * 1024, 30 * 60, 5 -- (ours)
-- s: the latest start point of a loop (ours). GMod reads its way there and stands still meanwhile, at the fight's start and once a round (measured 2026-12-26, two
-- such ways: to about 1 minute .wav 43, .mp3 97, .ogg 168 ms; to 8 minutes 90, 719, 1088 ms). Without a loop file there is no such way; a file plays from the disk
OwnSong.MAX_FROM = 180

function OwnSong.cvar(boss) return "kh2sora_song_" .. boss end
function OwnSong.key(f) return "own:" .. f end
function OwnSong.file(key) return key and key:match("^own:(.+)$") or nil end
function OwnSong.is_song(f)
	local e = f:lower():match("%.(%w+)$")
	return e == "mp3" or e == "ogg" or e == "wav"
end
function OwnSong.bad_name(f)
	if not OwnSong.is_song(f) then return "it is not an .mp3, .ogg or .wav file" end
	if f:find("[^ -~]") or f:find('["\\/|:*?<>;%%]') or f:find("^[%. ]") or #f > 120 then return "rename it with plain letters and numbers" end
end
function OwnSong.too_big(n) if n > OwnSong.MAX_BYTES then return ("it is bigger than %d MB"):format(OwnSong.MAX_BYTES / 1048576) end end
function OwnSong.bad_length(s)
	if not s or s ~= s or s <= 0 then return "Garry's Mod cannot play it" end
	if s > OwnSong.MAX_S then return ("it is longer than %d minutes"):format(OwnSong.MAX_S / 60) end
	if s < OwnSong.MIN_S then return ("it is shorter than %d seconds"):format(OwnSong.MIN_S) end
end

function OwnSong.options(names, chosen)
	local o, there = { { "", "Kingdom Hearts II's own" } }, chosen == ""
	for _, n in ipairs(names) do
		o[#o + 1] = { n[1], n[1], grey = n[2] }
		there = there or n[1] == chosen
	end
	if not there then o[#o + 1] = { chosen, chosen, grey = "not in the folder" } end
	return o
end

local function seconds(v) -- 83.5 | 83,5 | 1:23.5
	v = v:gsub(",", ".")
	local m, s = v:match("^(%d+):(%d+%.?%d*)$")
	if m then return tonumber(m) * 60 + tonumber(s) end
	return v:match("^%d+%.?%d*$") and tonumber(v) or nil
end
function OwnSong.loop(text, len)
	local at = {}
	for line in (text:gsub("^\239\187\191", "") .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
		local k, v = line:lower():match("^%s*(%a+)%s*[=:]?%s*([%d:.,]+)%s*s?%s*$")
		if k == "start" or k == "end" then at[k] = seconds(v) end
	end
	local a, b = at.start, at["end"]
	if not a or not b then return nil, "it needs two lines, for example: start 12.5 and end 95.25" end
	if b > len and b < len + 0.5 then b = len end -- (a player's rounding)
	if b > len then return nil, ("its end is after the end of the song (%.1f seconds)"):format(len) end
	if a > OwnSong.MAX_FROM then return nil, ("its start must be in the first %d minutes"):format(OwnSong.MAX_FROM / 60) end
	if b - a < OwnSong.MIN_S then return nil, ("its end must be at least %d seconds after its start"):format(OwnSong.MIN_S) end
	return { from = a, to = b }
end

function OwnSong.failed(f, why, kh2) -- the one message; kh2: his own build has KH2's song for this fight
	return ('Your song "%s" cannot be used: %s. %s'):format(f, why, kh2 and "You hear Kingdom Hearts II's song." or "This fight has no music.")
end
function OwnSong.test_failed(f, why) return ('Your song "%s" cannot be used: %s.'):format(f, why) end
function OwnSong.loop_failed(f, why) return ('%s: %s. The whole song repeats.'):format(OwnSong.loop_file(f), why) end
function OwnSong.loop_file(f) return (f:gsub("%.%w+$", ".txt")) end

OwnSong.README = table.concat({
	"YOUR OWN SONG IN A BOSS FIGHT",
	"",
	"Put an .mp3, .ogg or .wav file into this folder. Then, in the game: the GMODHearts settings,",
	"page Boss battles, \"Song in Sephiroth's fight\", and pick it.",
	"",
	"- Use music you own. Please don't share the files with the mod.",
	"- Only you hear it. Nothing is sent to other players.",
	"- Streams and videos: a song can be claimed, and the video muted or blocked.",
	"- The file name: plain letters and numbers. On Linux best small letters only.",
	"- At most " .. OwnSong.MAX_S / 60 .. " minutes long and " .. OwnSong.MAX_BYTES / 1048576 .. " MB big. Setup and updates leave this folder alone.",
	"",
	"THE LOOP",
	"The whole file repeats from its start. If only a part of it should repeat, make a text file with the",
	"same name beside it (mysong.ogg: mysong.txt) with these two lines, in seconds:",
	"",
	"start 12.5",
	"end 95.25",
	"",
	"The song then plays from its beginning to \"end\", goes back to \"start\", and so on.",
	"An .ogg or .wav file hits these places best; an .mp3 can be a little off. \"start\" must be in the",
	"first 3 minutes. The later it is, the more the game can stutter for a moment each time the song",
	"goes back (a .wav file the least).",
	"",
}, "\r\n")

-- ---------------------------------------------------------------- the track
local PRE, XLEN = 3, 0.05                     -- s the other channel runs along silently; the crossfade
local NEAR, FAR, GAIN, NUDGE = 0.00003, 0.1, 6, 0.1 -- as core/music.lua's EXACT, FAR, GAIN, NUDGE
local LATE = 0.05                             -- s until a started / moved channel sounds (40-58 ms measured, music research 7)
local STOPPED = 0                             -- GMOD_CHANNEL_STOPPED

local Track = {}
Track.__index = Track
function OwnSong.track(a, b, loop, gain, name)
	return setmetatable({ a = a, b = b, loop = b and loop or nil, gain = gain or 1, name = name or "?", on = false, st = "own", ends = 0,
		lead = b and min(PRE, loop.from) or nil }, Track)
end
function Track:wait() -- b stands ready in front of the start point
	self.b:Pause()
	self.b:SetVolume(0)
	self:setRate(1)
	self.b:SetTime(self.loop.from - self.lead + (self.lead > LATE and LATE or 0))
	self.st, self.xfrom, self.moved = "own", nil, nil
end
function Track:setRate(r)
	if r ~= self.rate then
		self.rate = r
		self.b:SetPlaybackRate(r)
	end
end
function Track:restart(at)
	self.on, self.ends = false, 0
	self.a:Pause()
	self.a:SetVolume(0)
	self.a:SetTime(at or 0)
	if self.b then self:wait() end
end
function Track:resume()
	self.on = true
	self.a:Play()
	if self.st ~= "own" then self.b:Play() end
end
function Track:pause()
	self.on = false
	self.a:Pause()
	if self.b then self.b:Pause() end
end
function Track:over() -- it ended by itself: from the start again; a file that keeps ending is broken
	self.ends = self.ends + 1
	if self.ends > 3 then self.dead = true end
	return self.dead
end

-- -> the gap at the join in s, on the frame the other channel has taken over
function Track:tick(vol)
	if not self.on then return end
	vol = vol * self.gain
	local ended = self.a:GetState() == STOPPED
	if not ended and self.ends > 0 and self.a:GetTime() > (self.loop and self.loop.from or 0) + 1 then self.ends = 0 end
	if ended and self:over() then return end
	if not self.loop then
		if ended then
			self.a:SetTime(0)
			self.a:Play()
		end
		self.a:SetVolume(vol)
		return
	end
	local to, len = self.loop.to, self.loop.to - self.loop.from
	local now, w = ended and to or self.a:GetTime(), 0
	local first = to - min(XLEN, self.lead) -- where the crossfade begins
	if self.st == "own" and now >= to - max(self.lead, LATE) then
		self.st = "align"
		self.b:Play()
	end
	if self.st == "align" then
		local d = now - len - self.b:GetTime() -- s the other one is behind
		local jump = ended and d > FAR or not ended and abs(d) > FAR and now - len > 0 -- (over: it goes on where the other one is, if that is far enough)
		if jump then -- a hitch
			self:setRate(1)
			self.b:SetTime(max(0, ended and now - len or now - len + LATE))
			self.moved, d = now, 0
		end
		self.off = d
		if ended or now >= first then
			self:setRate(1)
			self.st, self.xfrom = "cross", max(first, (self.moved or 0) + LATE, now)
		elseif not jump then
			self:setRate((abs(d) < NEAR or now - len <= 0) and 1 or 1 + max(-NUDGE, min(NUDGE, d * GAIN)))
		end
	end
	local joined
	if self.st == "cross" then w = ended and 1 or max(0, min(1, (now - self.xfrom) / XLEN)) end
	self.a:SetVolume(vol * (1 - w))
	self.b:SetVolume(vol * w)
	if w >= 1 then
		joined = self.off
		self.a, self.b = self.b, self.a
		self:wait()
	end
	return joined
end

function Track:valid() return not self.dead and self.a:IsValid() and (not self.b or self.b:IsValid()) end
function Track:stop()
	self.on = false
	if self.a:IsValid() then self.a:Stop() end
	if self.b and self.b:IsValid() then self.b:Stop() end
end

return OwnSong
