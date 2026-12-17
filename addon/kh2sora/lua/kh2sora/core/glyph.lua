-- Which button glyph the HUD shows (HUD plan H2 task 9; spec G11). Pure: no GMod globals.
-- Under GMod: local Glyph = include("kh2sora/core/glyph.lua").
--   Glyph.device(src, name) -> "ps" | "xbox" | "kb": src = the last input used ("pad" | "live" | "keyboard" | nil), name =
--     the pad's SDL name (kh2pad.Name()): "xbox" / "xinput" in it = Xbox, any other pad = PlayStation (GUESS)
--   Glyph.cell(buttons, device, role, roles) -> icon sheet cell | nil: buttons = the bake's icons.buttons (DATA
--     fontimage.bar 'icon'), role "triangle" | "confirm" | "cancel", roles = core/buttons.lua roles(layout) (the face
--     button per layout; Xbox = the same position)
--   Glyph.slot_cell(buttons, device, i) -> cell | nil: the button of shortcut i (1 Triangle / Y, 2 Square / X, 3 Cross / A, 4 Circle / B)
--   Glyph.key_cell(key) -> icon sheet cell | nil: KH2 PC's own key cap of a letter key (DATA fontimage.bar 'icon', read
--     off the bake's sheet: cells 111.. = A-Z); other keys are drawn as text
--   Glyph.text_cells(buttons, device, code, roles) -> { cells }   the button KH2's texts name with 09 <code> (DATA: the ability
--     texts; e8 = the left stick and de = Square: "Use e8 and push de to sprint", "Guard by pressing de"; db = the jump button; e2 e3 = the two shoulder buttons before
--     "Switch", GUESS which is left), drawn for the device in use (keyboard: this mod's keys); unknown = none
local Glyph = {}

local KEY_A = 111
local FACE = { -- face button bit (cl_pad.lua) -> bake keys
	[0x1] = { ps = "ps_cross", xbox = "xb_a" },
	[0x2] = { ps = "ps_circle", xbox = "xb_b" },
	[0x4] = { ps = "ps_square", xbox = "xb_x" },
	[0x8] = { ps = "ps_triangle", xbox = "xb_y" },
}

function Glyph.device(src, name)
	if src ~= "pad" and src ~= "live" then return "kb" end
	local n = string.lower(tostring(name or ""))
	return (n:find("xbox", 1, true) or n:find("xinput", 1, true)) and "xbox" or "ps"
end

function Glyph.cell(buttons, device, role, roles)
	local f = FACE[role == "triangle" and 0x8 or (role == "confirm" or role == "cancel") and roles[role] or 0]
	return f and f[device] and buttons[f[device]] or nil
end

local SLOT = { 0x8, 0x4, 0x1, 0x2 } -- core/shortcut.lua's order
function Glyph.slot_cell(buttons, device, i)
	local f = FACE[SLOT[i] or 0]
	return f and f[device] and buttons[f[device]] or nil
end

function Glyph.key_cell(key)
	if type(key) ~= "string" or not key:match("^%a$") then return nil end
	return KEY_A + key:upper():byte() - 65
end

-- cells read off the bake's icon sheet (DATA fontimage.bar 'icon')
local TEXT = {
	[0xde] = { ps = { 69 }, xbox = { 36 }, kb = { 137 } }, -- Square / X / Shift
	[0xe8] = { ps = { 78 }, xbox = { 78 }, kb = { 133, 111, 129, 114 } }, -- left stick / W A S D
	[0xe2] = { ps = { 73 }, xbox = { 32 }, kb = { 127 } }, -- L1 / LB / Q
	[0xe3] = { ps = { 71 }, xbox = { 30 }, kb = { 115 } }, -- R1 / RB / E
}
function Glyph.text_cells(buttons, device, code, roles)
	if code == 0xdb then return { device == "kb" and 145 or Glyph.cell(buttons, device, "cancel", roles) } end -- jump: Space
	return TEXT[code] and TEXT[code][device] or {}
end

return Glyph
