-- KH2 dims the map while a Limit runs. Pure. Under GMod: include("kh2sora/core/limitdim.lua").
-- DATA P_EX100_KH1F `limi` script (L1354, L1518, L1436, L1278 -> L4909: trap_light_set_color(trap_limit_light(limit), r, g, b, 16)): the map's own
-- colour is multiplied by this, 0x80 = as it is; the characters' is not (EXE the node, EXE to the colour, EXE the
-- product of all nodes, EXE back at the Limit's end). FOOTAGE (Sonic Blade): the floor 235 -> 180 of 255.
--   Dim.new() -> d ; Dim.step(d, idx, gfr)   idx = the running Limit (core/limit.lua CMDS) | Dim.DRIVE | Dim.TRINITY | nil
--   Dim.colour(d) -> r, g, b (of 128) | nil = nothing to draw
local Dim = {}
Dim.COLOUR = { { 64, 64, 80 }, { 80, 64, 64 }, { 80, 64, 80 }, { 64, 80, 64 } } -- Sonic Blade, Ars Arcanum, Strike Raid, Ragnarok
-- The Drive into a form dims it too (EXE): 0x30 of 0x80 in 12 GFR, back in 15 after it
Dim.DRIVE = 5
Dim.COLOUR[Dim.DRIVE] = { 48, 48, 48 }
-- Trinity Limit alone (core/trinity.lua): there in 30 GFR, back in 30 as every Limit (DATA limit/fm/trinity_zz.bar script: trap_light_set_color(.., 128, 96, 96, 30))
Dim.TRINITY = 6
Dim.COLOUR[Dim.TRINITY] = { 128, 96, 96 }
Dim.IN, Dim.OUT = 16, 30 -- GFR (DATA; EXE)
local IN, OUT = { [Dim.DRIVE] = 12, [Dim.TRINITY] = 30 }, { [Dim.DRIVE] = 15 }
local FULL = 128

function Dim.new() return { w = 0, idx = nil } end
function Dim.step(d, idx, gfr)
	if idx and Dim.COLOUR[idx] then
		if d.idx ~= idx then d.idx, d.w = idx, 0 end
		d.w = math.min(1, d.w + gfr / (IN[idx] or Dim.IN))
	elseif d.w > 0 then
		d.w = math.max(0, d.w - gfr / (OUT[d.idx] or Dim.OUT))
		if d.w < 1e-9 then d.w, d.idx = 0, nil end
	end
end
function Dim.colour(d)
	local c = d.w > 0 and Dim.COLOUR[d.idx]
	if not c then return nil end
	return FULL + (c[1] - FULL) * d.w, FULL + (c[2] - FULL) * d.w, FULL + (c[3] - FULL) * d.w
end

return Dim
