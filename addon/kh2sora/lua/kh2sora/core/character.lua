-- Whom a player plays as (the Roxas skin; our notes). Only the look and the voice: moves, forms and rules are
-- Sora's. Pure: no GMod globals (glue: sh_character.lua).
--   Character.LIST = { { key, label } .. }
--   Character.clean(s) -> "sora" | "roxas"            anything else = "sora"
--   Character.shown(want, has) -> key                 has(path) = this PC's build has the file
--   Character.has(has) -> bool                       this PC's build has him (all his parts on Sora's own body)
--   Character.models(key, body, has) -> { { part, path } .. } | nil      body = "sora" | a form's key; nil = draw Sora's own
--   Character.moves(key, has) -> path | nil          his hair and clothes with KH2's own motion (base Sora's body; nil in an older build)
--   Character.voice_row(n, sora, his) -> row number | nil   the row of `his` (his own voice rows) for Sora's row n (sora = that row of the playing
--     table): his own; where he has none his row 7 (the shout at a spell; the user was told), never Sora's clip; nil where Sora is silent too
local Character = {}
Character.LIST = { { "sora", "Sora" }, { "roxas", "Roxas" } }
local DIR = "models/kh2sora/roxas/"

function Character.clean(s)
	return string.lower(tostring(s or "")) == "roxas" and "roxas" or "sora"
end

function Character.models(key, body, has)
	if key ~= "roxas" then return nil end
	local out = {}
	for i, part in ipairs({ "body", "fingers", "own" }) do -- own = hair and jacket
		local p = DIR .. body .. "_" .. part .. ".mdl"
		if not has(p) then return nil end -- never half of him
		out[i] = { part, p }
	end
	return out
end

function Character.moves(key, has)
	local p = DIR .. "sora_moves.mdl"
	return key == "roxas" and has(p) and p or nil
end

function Character.has(has) return Character.models("roxas", "sora", has) ~= nil end

function Character.shown(want, has)
	return Character.clean(want) == "roxas" and Character.has(has) and "roxas" or "sora"
end

local CAST = 7
function Character.voice_row(n, sora, his)
	if type(sora) ~= "table" or type(his) ~= "table" then return nil end
	if his[n] then return n end
	for _, c in ipairs(sora.choices or {}) do
		if c.key then return his[CAST] and CAST or nil end
	end
	return nil
end

return Character
