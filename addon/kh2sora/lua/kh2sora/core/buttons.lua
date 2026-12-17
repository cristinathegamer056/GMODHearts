-- KH2's face-button roles per layout. Pure: no GMod globals.
-- Under GMod: local Btn = include("kh2sora/core/buttons.lua").
--
-- KH2 names two roles, not buttons (KH2_CONTROLLER_REFERENCE.md section 0 / H; GD text glyphs):
--   `da` = confirm / run the selected command (Attack on the top row),
--   `db` = cancel / back AND jump (the same glyph; "Release grip" on a ledge).
-- Western: da = Cross, db = Circle. Japanese: da = Circle, db = Cross (DATA: FPS-mode summon face tables
-- EXE per language; our choice for this mod, s2 2026-12-08: Japanese is the default).
-- Bits are cl_pad.lua's: CROSS 0x1, CIRCLE 0x2, SQUARE 0x4.
-- Dodge Roll = Square in both layouts (project decision; KH2's Square role is the Guard / reaction slot, GUESS).
-- Phase 3 task 8: Attack = the confirm role `da` (section B "Cross on Attack (`da`)"; jp Circle, west Cross); lock-on =
-- R1 toggle (`e1`, section B); switch the lock = R2 held + a right-stick flick (section B, EXE); a plain flick
-- while locked does NOT switch (project decision: KH2 needs R2; Kairi's plain-flick switch was dropped). Keyboard / mouse (project decision, GUESS): attack =
-- +attack (mouse 1), lock = +attack2 (mouse 2), switch = a quick mouse sweep while mouse 2 is held.
--   M.flick(st, x, on, off) -> -1 | 0 | +1    one call per frame with the stick's x; fires once when |x| reaches `on`
--     from an armed state, re-arms when |x| < off (Params flickOn / flickOff, GUESS). st = {} kept by the caller; a
--     stick already out when watching starts does not fire.
--   M.mouse_lock(st, down, dx, locked, on, off) -> nil | "toggle" | -1 | +1   one call per frame: down = mouse 2 held,
--     dx = the frame's mouse x counts, locked = a lock is held now. Press with no lock = "toggle" (lock at once). Press with
--     a lock: the release unlocks ("toggle") unless a sweep happened while held. While held with a lock, |dx| >= on fires
--     sign(dx) once (switch), re-armed when |dx| < off. The frame of a press never sweeps.
local M = {}

local CROSS, CIRCLE, SQUARE = 0x0001, 0x0002, 0x0004
M.R1 = 0x0020 -- cl_pad.lua Pad.BTN.R1

M.DEFAULT = "jp"

local LAYOUTS = {
	jp = { confirm = CIRCLE, cancel = CROSS, jump = CROSS, roll = SQUARE, attack = CIRCLE },
	west = { confirm = CROSS, cancel = CIRCLE, jump = CIRCLE, roll = SQUARE, attack = CROSS },
}

-- layout name ("jp" / "west", case ignored; anything else = DEFAULT) -> { confirm, cancel, jump, roll, attack } masks
function M.roles(name)
	return LAYOUTS[string.lower(tostring(name or ""))] or LAYOUTS[M.DEFAULT]
end

local function sign(x)
	return x > 0 and 1 or -1
end

function M.flick(st, x, on, off)
	local a = math.abs(x or 0)
	if st.armed == nil then st.armed = a < off end
	if a < off then
		st.armed = true
	elseif st.armed and a >= on then
		st.armed = false
		return sign(x)
	end
	return 0
end

function M.mouse_lock(st, down, dx, locked, on, off)
	local was = st.down
	st.down = down and true or false
	if down and not was then -- press
		st.swept, st.armed = false, math.abs(dx or 0) < off -- a sweep already going at the press is not a switch
		st.had_lock = locked and true or false
		if not locked then return "toggle" end
		return nil
	end
	if not down then
		if was and st.had_lock and not st.swept then return "toggle" end
		return nil
	end
	local a = math.abs(dx or 0)
	if a < off then
		st.armed = true
	elseif st.armed and a >= on and locked then
		st.armed, st.swept = false, true
		return sign(dx)
	end
	return nil
end

return M
