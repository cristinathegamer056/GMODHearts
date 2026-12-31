-- The gestures as rows of the command menu's page and of the settings (plan 2026-12-29 gestures, lane E3). Ours, not KH2's. Pure, no GMod globals.
-- Under GMod: local GestureMenu = include("kh2sora/core/gesturemenu.lua"). Glue: cl_gesture.lua ; the page: core/cmenu.lua (st.gest_rows), core/cmenuinput.lua.
--   GestureMenu.new() -> v                                  the tables, kept and filled again
--   GestureMenu.fill(v, list, built, why, last) -> rows     list = core/gesture.lua LIST ; built = { [id] = true | a table } (gen/gestures.lua) ;
--     why = he cannot now (a key of WHY) | nil ; last = the id used last | nil: on top
--     rows = { { id, label, state = 0 | 5, why } a gesture | { id = label = the group, state = 0 | 1 (dim, it opens), rows = its gestures } }
--     What the build lacks is no row, and a group without a gesture neither
--   GestureMenu.lacks(list, built) -> "id, id" | nil        what is not in the build, for the log
--   GestureMenu.WHY[key], GestureMenu.line(key) -> the line for the player ; a key nobody knows: "Not right now."
local GestureMenu = {}

GestureMenu.WHY = { -- the plan's rules, each a whole line for the player
	off = "The host has switched the gestures off.",
	nobuild = "Not in your build. Run Setup again.",
	hostbuild = "Not in the host's build. The host runs Setup again.",
	sora = "Become Sora first.",
	dead = "Not while Sora is down.",
	form = "No gestures in a Drive Form.",
	fight = "No gestures in a boss fight.",
	duel = "No gestures in a duel.",
	seat = "Not from a seat.",
	board = "Get off the skateboard first.",
	tram = "Get off the tram first.",
	ladder = "Not on a ladder.",
	fly = "Not while you fly.",
	water = "Not in water.",
	air = "Stand on the ground first.",
	held = "Not while an enemy holds you.",
	hit = "Not right after a hit.",
	move = "Stand still first.",
	busy = "Not right now.",
}
function GestureMenu.line(why) return GestureMenu.WHY[why] or GestureMenu.WHY.busy end

function GestureMenu.new() return { rows = {}, last = {}, groups = {}, pool = {} } end

local function put(row, e, why)
	row.id, row.label, row.state, row.why = e.id, e.name, why and 5 or 0, why
	return row
end
local function cut(t, n) for i = #t, n + 1, -1 do t[i] = nil end end

function GestureMenu.fill(v, list, built, why, last)
	local n, rows = 0, v.rows
	for _, g in pairs(v.groups) do g.n = 0 end
	for _, e in ipairs(list) do
		if last ~= nil and e.id == last and built[e.id] then
			n = 1
			rows[1] = put(v.last, e, why)
		end
	end
	for _, e in ipairs(list) do
		if built[e.id] then
			local g = v.groups[e.group]
			if not g then
				g = { id = e.group, label = e.group, rows = {}, n = 0 }
				v.groups[e.group] = g
			end
			if g.n == 0 then
				n = n + 1
				rows[n], g.state, g.why = g, why and 1 or 0, why
			end
			g.n = g.n + 1
			local row = v.pool[e.id]
			if not row then row = {}; v.pool[e.id] = row end
			g.rows[g.n] = put(row, e, why)
		end
	end
	for _, g in pairs(v.groups) do cut(g.rows, g.n) end
	cut(rows, n)
	return rows
end

function GestureMenu.lacks(list, built)
	local o = {}
	for _, e in ipairs(list) do if not built[e.id] then o[#o + 1] = e.id end end
	return #o > 0 and table.concat(o, ", ") or nil
end

return GestureMenu
