-- Magnet's hold (magic 2 task 2): who is pulled, where a held target goes each GFR, and who holds whom. Pure: no entities. Under GMod:
-- local Magnet = include("kh2sora/core/magnet.lua"). The spell object (its attack, its times): core/spells.lua. The glue: sv_magnet.lua.
--   Magnet.pullable(t) -> "pull" | "hit" | nil    t = { kind = "npc" | "nextbot" | "player" | "sora" | "prop", friendly, walks (moves as a
--       walking NPC), held (by something else: physgun, a parent), size (u: the hull's longest side) }. "pull" = the hit and the hold, "hit" =
--       only the plain hit (players: project decision 3; NextBots: no safe way to pause one; big, flying, fixed ones), nil = nothing
--   Magnet.hold_new(seed, lo, hi) -> h            h = { hold }: the target's own hold radius in cm, rolled once in lo .. hi (the atkp
--       row's two knockback numbers: 40-120 / 70-170 / 100-220; EXE)
--   Magnet.pos(h, p, centre, lv) -> { x, y, z }   p one GFR later: along the line to the centre by (distance - hold) x 0.1, at most 20 cm
--       either way (inside its radius a target is pushed out), + the swirl of the level, level and to the right of the line: React.catch_vel,
--       the same KH2 function (EXE). Straight under the centre: no swirl. p = the body's middle (EXE: its body shape)
--   The book: who holds a target. An owner = one spell object, so two Magnets of one Sora are two owners.
--   Magnet.book_new() ; Magnet.catch(book, id, owner, state) -> first     state = the target's normal state, kept only the first time
--   Magnet.puller(book, id) -> owner | nil        the last one that caught it and still holds it
--   Magnet.release(book, id, owner) -> state | nil     the state when the last owner lets go
--   Magnet.release_owner(book, owner) -> { { id, state } }    all the targets that are free now
--   Magnet.forget(book, id) -> state | nil        whoever holds it (removed, dead, feature off)
local Params, React
if include then
	Params, React = include("kh2sora/core/params.lua"), include("kh2sora/core/react.lua")
else
	Params, React = require("kh2sora.core.params"), require("kh2sora.core.react")
end

local Magnet = {}

function Magnet.pullable(t)
	if t.friendly then return nil end
	if t.kind == "npc" and t.walks and not t.held and (t.size or 0) <= Params.magnetMaxHull.value then return "pull" end
	return "hit"
end

-- one step of a small generator (Park-Miller): the same roll for the same seed
local function roll(seed)
	local x = (math.floor(math.abs(seed)) * 7919 + 1) % 2147483647
	for _ = 1, 3 do x = x * 16807 % 2147483647 end
	return x / 2147483647
end

function Magnet.hold_new(seed, lo, hi)
	return { hold = lo + (hi - lo) * roll(seed) }
end

function Magnet.pos(h, p, centre, lv)
	local x, y, z = React.catch_vel(centre.x - p.x, centre.y - p.y, centre.z - p.z, h.hold, Params.magnetSwirl.value[lv])
	return { x = p.x + x, y = p.y + y, z = p.z + z }
end

function Magnet.book_new() return {} end

function Magnet.catch(book, id, owner, state)
	local e = book[id]
	local first = e == nil
	if first then
		e = { state = state, owners = {} }
		book[id] = e
	end
	for i, o in ipairs(e.owners) do
		if o == owner then table.remove(e.owners, i) break end
	end
	e.owners[#e.owners + 1] = owner
	return first
end

function Magnet.puller(book, id)
	local e = book[id]
	return e and e.owners[#e.owners] or nil
end

function Magnet.release(book, id, owner)
	local e = book[id]
	if not e then return nil end
	for i, o in ipairs(e.owners) do
		if o == owner then table.remove(e.owners, i) break end
	end
	if #e.owners > 0 then return nil end
	book[id] = nil
	return e.state
end

function Magnet.release_owner(book, owner)
	local ids, out = {}, {}
	for id in pairs(book) do ids[#ids + 1] = id end
	for _, id in ipairs(ids) do
		local st = Magnet.release(book, id, owner)
		if st ~= nil then out[#out + 1] = { id = id, state = st } end
	end
	return out
end

function Magnet.forget(book, id)
	local e = book[id]
	book[id] = nil
	return e and e.state or nil
end

return Magnet
