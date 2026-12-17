-- How KH2 ties an effect to its owner (s9, user: Reflect's burst went with Sora). Pure: no GMod globals.
-- DATA: the PAX element's flags (+0x10) in P_EX100*.a.us and magic/*_n.mag (the same at levels 1..3 but for FULL): bit 0 = tied to his bone, bit 1 = only at
-- its start (it stays there, turned as he was), bit 2 = his place but not his turn. The names of the bits: OpenKH (Bind, BindOnlyStart, BindOnlyPos).
-- builder/tests/test_fxbind.py checks these lists against the player's own files.
--   FxBind.mode(elem) -> "start" | "pos" | nil     elem = "sora.48", "reflect_2.4", "fire_1.0~22"; nil = all of him (bit 0 alone), or not tied
--   FxBind.follows(elem, bound) -> follows, turns  bound = the pack's flag (bit 0 set, bit 2 clear)
local FxBind = {}

local START = {
	sora = "1 30 34 40 48 49 50 52 53 54 55 56",
	valor = "15",
	wisdom = "25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41 42 43",
	limit = "21 22 33 38 39 45 56",
	final = "21 22 23 24 30 31 32 33 34 36 37 38 39 40 43 52 53 54 55 56 57",
	anti = "20 100",
	blizzard = "1 7", thunder = "1", cure = "1", magnet = "1",
	reflect = "4 5 6 8 9 10 14 15 16",
}
local POS = {
	sora = "15 33 41",
	valor = "17",
	wisdom = "100",
	limit = "41 42 43 55 100",
	master = "20 21 101",
	final = "25 26 28 44 45 46 47 58 59",
	anti = "17 18 19 24 25",
	fire = "2 6 7 8 9 10 11 12", cure = "0 3 4",
}
local FULL = { ["fire_2.2"] = true, ["fire_2.10"] = true } -- Fira's rings turn with him, Fire's and Firaga's do not
local modes = {}
for mode, t in pairs({ start = START, pos = POS }) do
	for set, ids in pairs(t) do
		for id in string.gmatch(ids, "%d+") do modes[set .. "." .. id] = mode end
	end
end

local known = {} -- elem -> mode | false (no string is made in a frame)
function FxBind.mode(elem)
	local m = known[elem]
	if m == nil then
		local set, id = string.match(elem or "", "^(%a+)_?%d*%.(%d+)")
		m = set and not FULL[elem] and modes[set .. "." .. id] or false
		if elem then known[elem] = m end
	end
	return m or nil
end

function FxBind.follows(elem, bound)
	local m = FxBind.mode(elem)
	if m == "start" then return false, false end
	if m == "pos" then return true, false end
	return bound and true or false, bound and true or false
end

return FxBind
