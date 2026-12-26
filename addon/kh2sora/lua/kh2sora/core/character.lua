-- Whom a player plays as (the Roxas skin; our notes). Only the look and the voice: moves, forms and rules are
-- Sora's. Pure: no GMod globals (glue: sh_character.lua).
--   Character.LIST = { { key, label } .. }
--   Character.clean(s) -> "sora" | "roxas"            anything else = "sora"
--   Character.shown(want, has) -> key                 has(path) = this PC's build has the file
--   Character.has(has) -> bool                       this PC's build has him (all his parts on Sora's own body)
--   Character.models(key, body, has) -> { { part, path } .. } | nil      body = "sora" | a form's key; nil = draw Sora's own
--   Character.moves(key, has) -> path | nil          his hair and clothes with KH2's own motion (base Sora's body; nil in an older build)
--   Character.air(seq, form) -> move, hair, at | nil   whose jacket he has in the air move `seq` (with its blend "_b<n>"); hair = true: its hair too, else that
--     swings; at = { mid, sway, last, every }: only frames mid +- sway of its 0 .. last, back and forth in `every` seconds; nil = it plays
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

-- KH2 never lets him hover or glide: his jacket would hang as he stands while he bends far over, and its hem came out through his back (decided, 2026-12-24).
-- So that of his battle run (ours, D-ROX-2): of his 38 motions one that leans as the hover does (11 degrees off; his fall 38: its front panel hung down as a
-- long tongue, user). Only its frames 17 to 23, where it lies back clean from every side, in a slow sway; the hair swings on its own.
-- a160, the Aerial Dodge: KH2 itself has his fall in that slot (DATA). A form has none of his motions: its fall is his, too
local BACK = { mid = 20, sway = 3, last = 32, every = 100 / 60 } -- frames; s: the hover's own loop (100 GFR)
local AIR = { hover = "brun", glide = "brun", glide_l = "brun", glide_r = "brun", a160 = "fall" }
function Character.air(seq, form)
	local base, blend = string.match(seq or "", "^(.-)(_b%d+)$")
	base, blend = base or seq, blend or ""
	local move = AIR[base] or form and base == "fall" and "fall" or nil
	if not move then return nil end
	return move .. blend, move == "fall", move == "brun" and BACK or nil
end

function Character.has(has) return Character.models("roxas", "sora", has) ~= nil end

function Character.shown(want, has, whole) -- whole() = Character.has(has), known already
	return Character.clean(want) == "roxas" and (whole or Character.has)(has) and "roxas" or "sora"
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
