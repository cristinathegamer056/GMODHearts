-- KH2Sora.FaceYaw (sh_move.lua): where Sora's own mover has him face, for the camera behind him (cl_camera.lua). The real Move hook, tests/lib/move_stub.lua
local check = require("lib.check")
local Stub = require("lib.move_stub")
local fixture = require("fixtures.combat_ref")

-- a Dodge Roll as KH2's (DATA A180): forward to GFR 24, then a little back
local root = { roll = { z = {} } }
for g = 0, 52 do root.roll.z[g] = g <= 24 and 438.4 * g / 24 or 438.4 - 0.1 * (g - 24) end
local function world()
	return Stub.new({ server = true, cv = {}, gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion },
		["kh2sora/gen/blade.lua"] = {}, ["kh2sora/gen/rootmotion.lua"] = root } })
end

check.run("a roll's end goes back a little and he still faces forward", function()
	local W = world()
	local p = W.player({ id = 1 })
	local rolled, back = false, false
	for i = 1, 90 do
		W.tick({ [p] = { y = 1, yaw = 0, down = { [IN_SPEED] = i > 20 and i < 24 or nil } } })
		if i > 20 then
			local v = p:GetVel()
			local gx = v.z -- KH z = GMod x (core/movemath.lua)
			rolled = rolled or p:GetMode() == 7
			back = back or gx < -0.01
			check.near(KH2Sora.FaceYaw(p), 0, 0.01, "tick " .. i)
		end
	end
	check.eq(rolled, true, "he rolled")
	check.eq(back, true, "and went back")
end)

check.run("a gun in his hand: the body's way, not the aim; and none while Garry's Mod moves him", function()
	local W = world()
	local p = W.player({ id = 1 })
	p.weapon = "gun"
	for _ = 1, 40 do W.tick({ [p] = { x = 1, yaw = 0 } }) end
	check.near(KH2Sora.FaceYaw(p), -90, 0.01, "he runs to the right")
	p:SetMode(0)
	check.eq(KH2Sora.FaceYaw(p), nil)
end)
