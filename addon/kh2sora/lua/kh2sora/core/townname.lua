-- Twilight Town: the name of the place one has come into (decided, 2026-12-25; D-TOWN-23). Pure: tests/test_town_name.lua; the glue is cl_townname.lua.
-- KH2 does it itself, when an area begins (EXE): with a picture of the name (BAR types 24 and 25: on the disc in the area's file, on the PC in
-- map/<language>/<area>.bar) it plays that; an area without one shows the text of msg/<language>/place.bin for 120 frames of 1/60 s. No sound. Not when the area is the one he was in last
-- (EXE), nor when a scene begins there (EXE); one that starts meanwhile takes it away (EXE).
--   TownName.TEXT[key] -> KH2's English name (DATA msg/us/place.bin + tt.bar / sys.bar)
--   TownName.looks(setting) -> { "own", .. }      which pictures to look for, the first that is there; none: the text. setting = 1 KH2's own | 2 "jp", our own Japanese and English | 3 text
--   TownName.alpha(age, plate) -> 0 .. 1 | nil: over      age in 1/60 s since it got light. plate = nil: the text, there and gone; else a row of gen/town_names.lua (its times, most)
--   TownName.new() -> st ;  TownName.step(st, o, dt) -> run { n, age, fresh = true in its first picture } | nil     once a picture. o = { n = the area he sees | nil,
--       dark = 0 .. 1 of the fade, within = he is in a passage without one, off = a fight, a scene, a duel, dead, hold = a menu lies over it, long = 1/60 s it takes }
-- Ours, for what KH2 has not: a passage one walks through says the name at its other end, not in its middle, and none that was said in the last QUIET s; behind a menu it waits
-- (HOLD s at most), for the dead until they live again.
local TownName = {}

TownName.SHOW = 120 -- 1/60 s: EXE
TownName.QUIET, TownName.HOLD = 15, 10 -- s (ours)
local STALL = 0.1 -- s: a longer picture counts as this
-- in KH2's frame of 512 x 416: EXE: the middle of the line, its foot, a letter's cell
TownName.X, TownName.FOOT, TownName.TALL = 256, 192, 24

TownName.TEXT = {
	tt01 = "Roxas's Room",
	tt02 = "The Usual Spot", tt03 = "Back Alley", tt04 = "Sandlot", tt05 = "Sandlot", tt06 = "Market Street: Station Heights", tt07 = "Market Street: Tram Common",
	tt08 = "Station Plaza", tt09 = "Central Station", tt10 = "Sunset Terrace", tt11 = "Sunset Station", tt12 = "Sunset Hill", tt13 = "The Woods", tt14 = "The Old Mansion",
	tt15 = "Mansion: Foyer", tt16 = "Mansion: Dining Room", tt17 = "Mansion: Library", tt18 = "Mansion: The White Room", tt19 = "Mansion: Basement Hall",
	tt21 = "Mansion: Computer Room", tt22 = "Mansion: Basement Corridor", tt23 = "Mansion: Pod Room", tt25 = "The Tower", tt26 = "Tower: Entryway",
	tt27 = "Tower: Sorcerer's Loft", tt28 = "Tower: Wardrobe", tt29 = "Tower: Star Chamber", tt30 = "Tower: Moon Chamber", tt31 = "Tower: Wayward Stairs",
	tt36 = "Tunnelway", tt37 = "Underground Concourse", tt38 = "Tower: Wayward Stairs", tt39 = "Tower: Wayward Stairs",
}

local LOOKS, NONE = { [1] = { "own" }, [2] = { "jp", "own" } }, {}
function TownName.looks(setting) return LOOKS[setting] or NONE end

function TownName.alpha(age, plate)
	if not plate then return age < TownName.SHOW and 1 or nil end
	local t = plate.times
	if age >= t[4] then return nil end
	return plate.most * math.max(0, math.min(1, (age - t[1]) / (t[2] - t[1]), (t[4] - age) / (t[4] - t[3])))
end

function TownName.new() return { t = 0, at = {} } end

function TownName.step(st, o, dt)
	dt = math.max(0, math.min(dt, STALL))
	st.t = st.t + dt
	local dark = o.dark >= 0.99
	if dark then st.faded = true elseif o.n and o.n == st.last then st.faded = false end -- (it got light where he was: another day)
	if st.run and (st.run.n ~= o.n or o.off or o.dead or dark) then st.run = nil end
	if o.n and o.n ~= st.last then
		if o.dead or dark or o.within then return nil end -- (not there yet)
		local said, faded = st.at[o.n], st.faded
		st.last, st.faded = o.n, false
		if o.off or not faded and said and st.t - said < TownName.QUIET then return nil end
		st.run, st.at[o.n] = { n = o.n, age = 0, held = 0, fresh = true }, st.t
	end
	local r = st.run
	if not r then return nil end
	if o.hold then
		r.held = r.held + dt
		if r.held > TownName.HOLD then st.run = nil end
		return nil
	end
	if not r.fresh or r.shown then r.age, r.fresh = r.age + dt * 60, false end
	r.shown = true
	if r.age >= (o.long or TownName.SHOW) then st.run = nil return nil end
	return r
end

return TownName
