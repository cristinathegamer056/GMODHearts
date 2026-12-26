-- Effects without colour, for a Sora in Timeless River's clothes: KH2 greys the picture of that world with the weights below (EXE: two pixel shaders, file
-- EXE; FOOTAGE: trail, sparks, fire and stars grey, the HUD in colour). Ours greys what belongs to him, on any map. A corner's colour is
-- multiplied with the picture, and the grey of a product is not the product of two greys: so each picture has a grey copy and three weights of its own for the
-- corners (builder/gmod/fxgrey.py, gen/fxgrey.lua); near KH2's grey: equal for a picture of one
-- hue and for grey corners, but for the brightest corners (a corner's colour ends at 255, KH2's weights sum to 1.106): up to 10 % darker. Pure, no GMod globals (glue: cl_fx.lua).
--   Grey.PLAIN                      the weights of a batch without a picture
--   Grey.check(t) -> { [tex] = { r, g, b } } | nil          gen/fxgrey.lua, what is whole of it
--   Grey.colours(buf, n, k)         buf = n corners of core/fxplay.lua's (9 numbers each: colour 6 .. 8), k = weights; in place
local Grey = {}
Grey.PLAIN = { 0.299, 0.596, 0.211 } -- EXE
local floor, min = math.floor, math.min

function Grey.check(t)
	if type(t) ~= "table" or t.v ~= 1 or type(t.tex) ~= "table" then return nil end
	local out = {}
	for tex, k in pairs(t.tex) do
		if type(k) == "table" and type(k[1]) == "number" and type(k[2]) == "number" and type(k[3]) == "number" then out[tex] = k end
	end
	return out
end

function Grey.colours(buf, n, k)
	local r, g, b = k[1], k[2], k[3]
	for o = 0, n * 9 - 9, 9 do
		local v = min(255, floor(buf[o + 6] * r + buf[o + 7] * g + buf[o + 8] * b + 0.5))
		buf[o + 6], buf[o + 7], buf[o + 8] = v, v, v
	end
end

return Grey
