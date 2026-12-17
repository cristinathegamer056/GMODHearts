-- Tests for core/buttons.lua: KH2's two face-button roles (confirm `da`, cancel / jump `db`) per layout.
-- KH2_CONTROLLER_REFERENCE.md section 0 / H: Western Cross = confirm, Circle = cancel + jump; Japanese swaps them.
local check = require("lib.check")
local Btn = require("kh2sora.core.buttons")

check.run("japanese layout: Circle confirms, Cross jumps / cancels", function()
	local r = Btn.roles("jp")
	check.eq(r.confirm, 0x0002); check.eq(r.jump, 0x0001); check.eq(r.cancel, 0x0001)
end)

check.run("western layout: Cross confirms, Circle jumps / cancels", function()
	local r = Btn.roles("west")
	check.eq(r.confirm, 0x0001); check.eq(r.jump, 0x0002); check.eq(r.cancel, 0x0002)
end)

check.run("default and unknown names give the Japanese layout", function()
	check.eq(Btn.DEFAULT, "jp")
	check.eq(Btn.roles(nil).jump, 0x0001)
	check.eq(Btn.roles("banana").jump, 0x0001)
	check.eq(Btn.roles("WEST").jump, 0x0002) -- case ignored
end)


check.run("test_buttons_square", function()
	check.eq(Btn.roles("jp").roll, 0x0004)
	check.eq(Btn.roles("west").roll, 0x0004)
	check.eq(Btn.roles(nil).roll, 0x0004)
end)

-- phase 3 task 8: Attack = the confirm role `da` (KH2_CONTROLLER_REFERENCE 0 / H, B "Cross on Attack (`da`)")
check.run("test_buttons_attack", function()
	check.eq(Btn.roles("jp").attack, 0x0002)   -- Japanese: Circle attacks
	check.eq(Btn.roles("west").attack, 0x0001) -- Western: Cross attacks
	check.eq(Btn.roles(nil).attack, 0x0002)
	check.eq(Btn.roles("jp").attack, Btn.roles("jp").confirm)
	check.eq(Btn.R1, 0x0020) -- lock-on toggle (cl_pad.lua bit)
end)

-- right-stick flick (switch the lock target): fires once past flickOn, re-arms under flickOff
check.run("test_buttons_flick", function()
	local st = {}
	check.eq(Btn.flick(st, 0.0, 0.6, 0.3), 0)
	check.eq(Btn.flick(st, 0.5, 0.6, 0.3), 0)
	check.eq(Btn.flick(st, 0.7, 0.6, 0.3), 1)
	check.eq(Btn.flick(st, 0.9, 0.6, 0.3), 0)  -- held: once
	check.eq(Btn.flick(st, 0.4, 0.6, 0.3), 0)  -- not yet re-armed
	check.eq(Btn.flick(st, -0.7, 0.6, 0.3), 0) -- straight through: still not re-armed
	check.eq(Btn.flick(st, 0.1, 0.6, 0.3), 0)  -- re-armed
	check.eq(Btn.flick(st, -0.65, 0.6, 0.3), -1)
	local st2 = {}
	check.eq(Btn.flick(st2, 0.8, 0.6, 0.3), 0) -- a stick already out when watching starts does not fire
end)

-- mouse 2: press locks at once when nothing is locked; with a lock, a release with no sweep unlocks, a sweep while
-- held switches (and the release then keeps the lock)
check.run("test_buttons_mouse_lock", function()
	local st = {}
	check.eq(Btn.mouse_lock(st, false, 0, false, 30, 5), nil)
	check.eq(Btn.mouse_lock(st, true, 0, false, 30, 5), "toggle") -- press, no lock: lock now
	check.eq(Btn.mouse_lock(st, true, 0, true, 30, 5), nil)
	check.eq(Btn.mouse_lock(st, false, 0, true, 30, 5), nil)       -- release: the lock made on this press stays
	check.eq(Btn.mouse_lock(st, true, 0, true, 30, 5), nil)        -- press with a lock: wait
	check.eq(Btn.mouse_lock(st, false, 0, true, 30, 5), "toggle")  -- release, no sweep: unlock
	check.eq(Btn.mouse_lock(st, true, 0, true, 30, 5), nil)
	check.eq(Btn.mouse_lock(st, true, 40, true, 30, 5), 1)         -- sweep right
	check.eq(Btn.mouse_lock(st, true, 35, true, 30, 5), nil)       -- still sweeping: once
	check.eq(Btn.mouse_lock(st, true, 2, true, 30, 5), nil)        -- re-armed
	check.eq(Btn.mouse_lock(st, true, -31, true, 30, 5), -1)       -- sweep left
	check.eq(Btn.mouse_lock(st, false, 0, true, 30, 5), nil)       -- release after a sweep: keep the lock
	check.eq(Btn.mouse_lock(st, true, 50, false, 30, 5), "toggle") -- press + sweep in one frame, no lock: lock
	check.eq(Btn.mouse_lock(st, true, 50, true, 30, 5), nil)       -- the same sweep goes on: not a switch
end)
