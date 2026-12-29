-- Who casts Sora's shadow on a normal map (cl_bodyshadow.lua; D-FX-60). Pure: no GMod globals.
--   BodyShadow.who(c) -> "ours" | "none" | nil: GMod's own, that of the player's model
--     c = { on = the setting, alive, dormant, nodraw, first = it is me and I do not see myself, standin, look = his parts are there, arena, town, foreign = somebody else
--     took his shadow away, form = the key of the form he is drawn in | nil }
--   BodyShadow.grow(mn, mx, x, y, z): a box grows to a point (Vectors or tables of three)
--   BodyShadow.steps(mn, mx, by): the box out to whole steps
--   BodyShadow.key(look) -> a word that is another one whenever other models are needed. look = { body = path, parts = { path .. } }
local BodyShadow = {}
BodyShadow.NONE = { anti = true } -- DATA 00objentry P_EX100_HTLF ShadowSize 0 (as core/arenashadow.lua)

function BodyShadow.who(c)
	if not c.on or not c.look or not c.alive or c.standin or c.arena or c.town or c.foreign then return nil end
	if c.dormant or c.nodraw or c.first then return nil end -- (he is not drawn: GMod gives him none either)
	return BodyShadow.NONE[c.form or ""] and "none" or "ours"
end

function BodyShadow.key(look)
	return look.body .. "|" .. table.concat(look.parts, "|")
end

-- the smallest box round a box and points: mn, mx = its two corners (changed), then 3 numbers a point
function BodyShadow.grow(mn, mx, x, y, z)
	if x < mn[1] then mn[1] = x end
	if y < mn[2] then mn[2] = y end
	if z < mn[3] then mn[3] = z end
	if x > mx[1] then mx[1] = x end
	if y > mx[2] then mx[2] = y end
	if z > mx[3] then mx[3] = z end
end

-- out to whole steps, so that it is not another one in every picture
function BodyShadow.steps(mn, mx, by)
	for i = 1, 3 do mn[i], mx[i] = math.floor(mn[i] / by) * by, math.ceil(mx[i] / by) * by end
end

return BodyShadow
