-- Sora's world costumes (our notes). Only a look: moves, hits and rules never ask here.
-- Pure: no GMod globals (glue: sh_costume.lua).
-- And the clothes of a Drive Form in the normal state (decided, 2026-12-26: looks only, no form's powers, moves, gauge or glow; KH2 has no such thing, D-COS-10).
--   They are words of the same setting: a world costume or an outfit. In a real form he is that form, as always.
--   Costume.OUTFITS = { { form key, label } .. }
--   Costume.outfit(s) -> form key | nil
--   KH2's form bodies have normal Sora's very mesh, only other pictures (DATA, PC and PS2; builder/tests/test_gmod_forms.py SameMesh): so Sora wears them as his
--   own four models in the form's pictures, all of them in every build that has the form. Roxas has skins (core/character.lua)
--   Costume.dress(key, body, has) -> as Costume.models: Sora's own four, for body "sora" alone
--   Costume.picture(key, material) -> the form's material in the place of this one of Sora's | nil: it stays
--   Costume.has_outfit(key, has) -> bool     Sora's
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
Costume.OUTFITS = {}
for i, k in ipairs({ "valor", "wisdom", "limit", "master", "final", "anti" }) do Costume.OUTFITS[i] = { k, k:sub(1, 1):upper() .. k:sub(2) .. " Form's clothes" } end
local DIR, SORA = "models/kh2sora/costume/", "models/kh2sora/sora_"

local known, bodies, outfits = {}, {}, {}
for _, r in ipairs(Costume.OUTFITS) do outfits[r[1]] = true end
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

local PICTURES = { t0 = true, t0_a = true, t1 = true, t2_a = true } -- all that his body wears (DATA): cloth, its cut-out pieces, skin and hair, the crown
local FILES = { "t0.vmt", "t0_a.vmt", "t1.vmt", "t2_a.vmt", "t0.vtf", "t1.vtf", "t2.vtf" }
local function four(stem, has)
	local out = {}
	for i, part in ipairs(Costume.PARTS) do
		local p = stem .. part .. ".mdl"
		if not has(p) then return nil end
		out[i] = { part, p }
	end
	return out
end

function Costume.models(key, body, has)
	if not known[key] or not bodies[body] then return nil end
	return four(DIR .. key .. "/" .. body .. "_", has)
end

function Costume.outfit(s)
	s = string.lower(tostring(s or ""))
	return outfits[s] and s or nil
end

function Costume.dress(key, body, has)
	return outfits[key] and body == "sora" and four(SORA, has) or nil
end

function Costume.picture(key, material)
	local pic = outfits[key] and string.match(material, "^models/kh2sora/sora_(.+)$")
	return pic and PICTURES[pic] and "models/kh2sora/" .. key .. "_" .. pic or nil
end

function Costume.has_outfit(key, has)
	if not Costume.dress(key, "sora", has) then return false end
	for _, f in ipairs(FILES) do if not has("materials/models/kh2sora/" .. key .. "_" .. f) then return false end end
	return true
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
