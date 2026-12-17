-- What the game sees of the controller while a full-screen page has it (HUD H4 task 17, the ability screen). Pure: no GMod
-- globals. Under GMod: KH2Sora.PadGate (one state, cl_pad.lua); cl_pad.lua's Pad.Read and cl_live.lua go through it, so the
-- camera, the Reaction slot, the command menu and the moves all see an idle pad.
--   g = Gate.new()      Gate.open(g)      Gate.close(g, held) held = the buttons down at that moment: out until released
--   Gate.pad(g, pad) -> pad | an idle / masked copy (never opened: the same table)
--   Gate.release(g, held)  every frame with what is really held (the screen's Think): the only thing that lets a button go
--     (a read of another source, an idle real pad beside live input, must not)
--   Gate.held(g, buttons) -> buttons the game may see      Gate.press(g, presses) -> the same for one-shot presses
local bit = bit or require("bit") -- luacheck: ignore
local band, bnot = bit.band, bit.bnot

local Gate = {}

function Gate.new() return { on = false, latch = 0 } end
function Gate.open(g) g.on = true end
function Gate.close(g, held) g.on, g.latch = false, held or 0 end

function Gate.held(g, buttons)
	if g.on then return 0 end
	return g.latch == 0 and buttons or band(buttons, bnot(g.latch))
end

function Gate.release(g, held) g.latch = band(g.latch, held) end

function Gate.press(g, presses)
	if g.on then return 0 end
	return g.latch == 0 and presses or band(presses, bnot(g.latch))
end

function Gate.pad(g, pad)
	if not pad or not g.on and g.latch == 0 then return pad end
	if g.on then return { lx = 0, ly = 0, rx = 0, ry = 0, l2 = 0, r2 = 0, buttons = 0 } end
	local b = Gate.held(g, pad.buttons or 0)
	if b == pad.buttons then return pad end
	return { lx = pad.lx, ly = pad.ly, rx = pad.rx, ry = pad.ry, l2 = pad.l2, r2 = pad.r2, buttons = b }
end

return Gate
