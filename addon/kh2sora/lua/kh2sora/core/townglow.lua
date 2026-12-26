-- KH2's glow in Twilight Town (dk::Glow, EXE; D-TOWN-13): its numbers. Pure: no GMod globals (tests/test_townglow.lua). Drawn by cl_townglow.lua.
-- What is marked (the sky, the lamps) goes into a picture a quarter as wide and high, black elsewhere; twelve steps make it soft; it is added to the screen at full strength.
-- A step: half the picture as it is, half the picture moved, or drawn wider from one side. KH2's distances are pixels of ITS small picture, 128 x 104 (the PS2's screen is 512 x 416):
-- here they are shares of the width and the height, so the glow is as wide on every screen.
local Glow = {}

Glow.PART = 4
Glow.WIDE, Glow.HIGH = 512 / 4, 416 / 4
Glow.LEAST = 16 -- pixels: a smaller screen has no glow

-- EXE to EXE, in the order of the loop: each across, then down
local MOVES = { { by = 1 }, { by = -1 }, { by = 2 }, { by = -2 }, { from = 0, to = -3 }, { from = 3, to = 0 } }

-- the small picture's size for a screen | nil
function Glow.size(w, h)
	w, h = math.floor(w / Glow.PART), math.floor(h / Glow.PART)
	if w < Glow.LEAST or h < Glow.LEAST then return nil end
	return w, h
end

-- what a step's second half shows: place on the picture = scale x place on the screen + shift, across and down (0 .. 1)
Glow.STEPS = {}
for _, m in ipairs(MOVES) do
	for down = 0, 1 do
		local long = down == 1 and Glow.HIGH or Glow.WIDE
		local scale, shift
		if m.by then scale, shift = 1, -m.by / long else scale, shift = 1 + (m.to - m.from) / long, m.from / long end
		Glow.STEPS[#Glow.STEPS + 1] = down == 1 and { 1, 0, scale, shift } or { scale, shift, 1, 0 }
	end
end

-- a table's word: does KH2's room have the glow? (03system.bin arif, flag 16: builder/town/arif.py). An older build has no word: its areas are the Sandlot's two, which have it
function Glow.has(t) return not (type(t) == "table" and type(t.glow) == "table" and t.glow.on == false) end

return Glow
