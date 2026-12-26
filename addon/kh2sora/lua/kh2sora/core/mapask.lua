-- Two answers to one question about the map: GMod's own map and our own ground (Twilight Town, sh_mapask.lua). Pure Lua.
--   MapAsk.nearer(a, b) -> a | b   a = the map's trace result, b = our ground's: one that starts inside something before all, then the smaller
--       Fraction; the same = the map's
local MapAsk = {}

function MapAsk.nearer(a, b)
	if a.StartSolid then return a end
	if b.StartSolid or b.Fraction < a.Fraction then return b end
	return a
end

return MapAsk
