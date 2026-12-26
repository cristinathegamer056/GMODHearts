-- Sora's world costumes (our notes). Only a look: moves, hits and rules never ask here.
-- Pure: no GMod globals (glue: sh_costume.lua).
--   Costume.LIST = { { key, label } .. }     the first = none. Keys as KH2's files have them (P_EX100_NM ..: DATA)
--   Costume.BODIES, Costume.PARTS            every costume has each body in these four parts: 28 models
--   Costume.KB[key] -> whose Keyblade colours (DATA 03system went: Christmas Town has Halloween Town's)
--   Costume.GREY[key]                       what belongs to him is drawn without colour (KH2: that world's whole picture but the HUD)
--   Costume.clean(s) -> key                  anything we do not know = "none"
--   Costume.word(s) -> text                  what the server passes on: a short plain word, else "none". Not checked against LIST: a server older than a
--     player's costume must not take it from two newer players
--   Costume.models(key, body, has) -> { { part, path } x 4 } | nil     has(path) = this PC's build has the file; nil = draw Sora's own
--   Costume.has(key, has) -> bool            all 28: a costume that lacks one is not there at all, so that nobody loses it in the middle of a Drive
--   Costume.shown(want, char, built) -> key  what this PC draws; char = whom he plays as (core/character.lua): KH2 has no costumes of Roxas;
--     built(key) = Costume.has of this PC's build, asked last and only for a costume he wears
local Costume = {}
Costume.LIST = { { "none", "Normal" }, { "nm", "Halloween Town" }, { "xm", "Christmas Town" }, { "tr", "Space Paranoids" }, { "wi", "Timeless River" } }
Costume.BODIES = { "sora", "valor", "wisdom", "limit", "master", "final", "anti" }
Costume.PARTS = { "body", "fingers", "hair", "coat" }
Costume.KB = { nm = "nm", xm = "nm", tr = "tr", wi = "wi" }
Costume.GREY = { wi = true } -- its own effects have no colour (core/fxgrey.lua)
Costume.WORD = 8 -- letters at most (ours)
local DIR = "models/kh2sora/costume/"

local known, bodies = {}, {}
for i, r in ipairs(Costume.LIST) do if i > 1 then known[r[1]] = true end end
for _, b in ipairs(Costume.BODIES) do bodies[b] = true end

function Costume.clean(s)
	s = string.lower(tostring(s or ""))
	return known[s] and s or "none"
end

function Costume.word(s)
	s = string.lower(tostring(s or ""))
	return #s <= Costume.WORD and s:find("^[a-z0-9]+$") and s or "none"
end

function Costume.models(key, body, has)
	if not known[key] or not bodies[body] then return nil end
	local out = {}
	for i, part in ipairs(Costume.PARTS) do
		local p = DIR .. key .. "/" .. body .. "_" .. part .. ".mdl"
		if not has(p) then return nil end
		out[i] = { part, p }
	end
	return out
end

function Costume.has(key, has)
	for _, b in ipairs(Costume.BODIES) do
		local m = Costume.models(key, b, has)
		if not m then return false end
		-- a .mdl alone is a red ERROR sign: its corners must have come too (a copy broken off)
		for i = 1, #m do if not has((m[i][2]:gsub("%.mdl$", ".vvd"))) then return false end end
	end
	return true
end

function Costume.shown(want, char, built)
	local key = Costume.clean(want)
	return char == "sora" and key ~= "none" and built(key) and key or "none"
end

return Costume
