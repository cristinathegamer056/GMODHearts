-- The feeling extras of a boss's fight (Sephiroth plan Task 19; the user's wishes, 2026-12-26; D-BOSS-310 to 312). Ours, not KH2's: each is off until the player chooses it. Pure: no GMod globals.
-- Glue: cl_bossmood.lua. Which boss has them: core/bossgen.lua FEELING. Under GMod: include("kh2sora/core/bossmood.lua"); LuaJIT: require("kh2sora.core.bossmood").
--   Mood.level(hp, max) -> 0..1        how near his end is: 0 down to FROM of his HP, 1 from FULL on
--   Mood.new() -> st; Mood.step(st, key, goal, now) -> level        the level shown: it takes SLOW s from 0 to 1; another key (= another boss) begins at 0
--   Mood.song(level) -> x              what the song's volume is multiplied with: 1 at the end, less before. So it does get louder, and is never louder than the player has set it
--   Mood.room(level) -> x              what the map's colour is multiplied with, on top of KH2's own lights
--   Mood.choice(value) -> song, room   kh2sora_boss_mood: 0 neither, 1 both, 2 the song, 3 the room
--   Mood.feathers(mem, t, intro, scene) -> t0 | nil      the feathers' effect starts now, as one that began at t0. mem = {} per boss; intro = when this fighter's start scene began
--       (0: none), scene = when his end scene began | nil (core/bossfxplay.lua q.scene; a table: he has won). Each once, and not more than LATE s after it
--   Mood.entrance(f, p) -> eye, look   f = 0..1 of the scene; p = { hilt, tip, face = places, front = the way he looks, flat, 1 long } (GMod units, { x, y, z })
local Units
if include then Units = include("kh2sora/core/units.lua") else Units = require("kh2sora.core.units") end

local Mood = {}

Mood.FROM, Mood.FULL = 0.15, 0.05 -- of his HP (GUESS, tried live)
Mood.LOUD, Mood.DARK = 0.15, 0.15 -- GUESS
Mood.SLOW = 2 -- s (ours): a blow does not make the room jump
Mood.AHEAD = 36 -- GFR: his end scene stands still for its first 104, so its feathers are already that old at the blow: they hang round him. DATA his element 1 (64 GFR): by then its blue ball is out and only the feathers are left
Mood.LATE = 1 -- s
Mood.REST = 0.85 -- of the scene: from there on the camera rests on his face (ours, as all of the entrance)
Mood.FACE = 95 -- cm before his face at the end

function Mood.level(hp, max)
	if not (hp and max and max > 0) then return 0 end
	return math.max(0, math.min(1, (Mood.FROM - hp / max) / (Mood.FROM - Mood.FULL)))
end

function Mood.new() return { level = 0 } end
function Mood.step(st, key, goal, now)
	if st.key ~= key then st.key, st.level, st.at = key, 0, now end
	local most = math.max(0, now - st.at) / Mood.SLOW
	st.at = now
	st.level = st.level + math.max(-most, math.min(most, goal - st.level))
	return st.level
end

function Mood.song(level) return (1 + Mood.LOUD * level) / (1 + Mood.LOUD) end
function Mood.room(level) return 1 - Mood.DARK * level end

function Mood.choice(value)
	local v = tonumber(value)
	return v == 1 or v == 2, v == 1 or v == 3
end

function Mood.feathers(mem, t, intro, scene)
	if type(scene) == "number" then
		if mem.scene == scene or t < scene or t > scene + Mood.LATE then return nil end
		mem.scene = scene
		return scene - Mood.AHEAD / 60
	end
	if scene or not intro or intro <= 0 or mem.intro == intro or t < intro or t > intro + Mood.LATE then return nil end
	mem.intro = intro
	return intro
end

local function at(p, front, ahead, up)
	return { x = p.x + front.x * Units.khcm_to_u(ahead), y = p.y + front.y * Units.khcm_to_u(ahead), z = p.z + Units.khcm_to_u(up) }
end
function Mood.entrance(f, p)
	local s = math.max(0, math.min(1, f / Mood.REST))
	s = s * s * (3 - 2 * s)
	-- a curve from over the sword's point past the hilt to before his face
	local a, b, c = at(p.tip, p.front, 25, 20), at(p.hilt, p.front, 70, 0), at(p.face, p.front, Mood.FACE, 0)
	local i, j, k = (1 - s) ^ 2, 2 * s * (1 - s), s * s
	local eye, look = {}, {}
	for _, n in ipairs({ "x", "y", "z" }) do
		eye[n] = a[n] * i + b[n] * j + c[n] * k
		look[n] = p.hilt[n] + (p.face[n] - p.hilt[n]) * s
	end
	return eye, look
end

return Mood
