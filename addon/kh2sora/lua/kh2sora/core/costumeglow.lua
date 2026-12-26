-- Space Paranoids' glowing lines (builder/gmod/costumeglow.py says how they are made). Pure, no GMod globals (glue: cl_costumeglow.lua).
--   Glow.frame(yaw, pitch, yaws, pitches) -> the number of the picture for this view, from 0
--   Glow.tint(hdr, scale) -> $envmaptint      KH2's own colours in every light: with HDR the engine makes reflections 16 times as bright (MEASURED), and all
--     things by the eye's adaption (scale); it takes a tint as a colour, not as light, hence the root
local Glow = {}
local floor, max, min = math.floor, math.max, math.min

function Glow.frame(yaw, pitch, yaws, pitches)
	local n = #pitches
	pitch = (pitch + 180) % 360 - 180
	local step = (pitches[n] - pitches[1]) / (n - 1)
	local p = max(0, min(n - 1, floor((pitch - pitches[1]) / step + 0.5)))
	return p * yaws + floor(yaw % 360 / 360 * yaws + 0.5) % yaws
end

function Glow.tint(hdr, scale)
	return ((hdr and 1 / 16 or 1) / max(scale, 0.01)) ^ (1 / 2.2)
end

return Glow
