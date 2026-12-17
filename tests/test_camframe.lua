-- Tests for the field camera's KH2 <-> GMod frame (project decision): cl_camera.lua maps the camera with core/movemath.lua
-- (the move glue's frame) and takes the mouse / stick through MM.cam_mouse / MM.cam_stick. These pin, in GMod terms:
-- the camera starts behind the player's GMod yaw, mouse right and stick right turn the view RIGHT (GMod yaw goes
-- down), and the view's own frame agrees with Loco's move frame (stick forward moves where the camera looks).
local check = require("lib.check")
local FieldCam = require("kh2sora.core.fieldcam")
local M = require("kh2sora.core.movemath")
local Stick = require("kh2sora.core.stick")

local function wrapdeg(d)
	while d > 180 do d = d - 360 end
	while d <= -180 do d = d + 360 end
	return d
end

-- a camera started behind a player at the origin facing GMod yaw gdeg (as cl_camera.begin / sampleInput do)
local function cam_for(gdeg)
	local c = FieldCam.new()
	local r = FieldCam.step(c, { target = FieldCam.v3(0, 0, 0), face_yaw = M.cam_yaw(gdeg) })
	return c, r
end

-- the shown view's GMod yaw after `frames` steps with input s (face kept)
local function view_after(c, gdeg, s, frames)
	local r
	for i = 1, frames or 1 do
		local si = { target = FieldCam.v3(0, 0, 0), face_yaw = M.cam_yaw(gdeg) }
		for k, v in pairs(s) do si[k] = v end
		if i > 1 then si.mouse_dx, si.mouse_dy = 0, 0 end
		r = FieldCam.step(c, si)
	end
	return M.view_gmod_yaw(r.pos, r.look)
end

check.run("the camera starts behind the player's GMod yaw (frame = movemath's)", function()
	-- (0.05 deg: the first step already runs one orbit / spring frame)
	for _, g in ipairs({ 0, 90, -90, 30, 170 }) do
		local _, r = cam_for(g)
		check.near(wrapdeg(M.view_gmod_yaw(r.pos, r.look) - g), 0, 0.05, "view yaw for face " .. g)
		-- the eye sits behind: eye - look points along GMod yaw g + 180
		local ex, ey = M.to_gmod({ x = r.pos.x - r.look.x, y = 0, z = r.pos.z - r.look.z })
		check.near(wrapdeg(math.deg(math.atan2(ey, ex)) - (g + 180)), 0, 0.05, "eye behind for face " .. g)
	end
end)

check.run("to_gmod / from_gmod round trip (the camera's toG / toKH)", function()
	local k = M.from_gmod(M.to_gmod({ x = 12.5, y = -3, z = 400 }))
	check.near(k.x, 12.5, 1e-9)
	check.near(k.y, -3, 1e-9)
	check.near(k.z, 400, 1e-9)
end)

check.run("mouse right (x > 0) turns the view right: GMod yaw goes down", function()
	local mdx, mdy = M.cam_mouse(10, 0, 0.022, 0.022, 3)
	check.eq(mdx > 0, true, "mdx sign")
	check.eq(mdy, 0)
	check.near(mdx, math.rad(10 * 0.022 * 3), 1e-12)
	local c = cam_for(0)
	local v = view_after(c, 0, { mouse_dx = mdx }, 120) -- settle the follow spring
	check.eq(wrapdeg(v) < -0.1, true, "view yaw " .. v)
	-- and mouse left the other way
	c = cam_for(0)
	v = view_after(c, 0, { mouse_dx = -mdx }, 120)
	check.eq(wrapdeg(v) > 0.1, true, "view yaw " .. v)
end)

check.run("mouse down = farther (y > 0 -> mdy > 0)", function()
	local _, mdy = M.cam_mouse(0, 5, 0.022, 0.022, 1)
	check.eq(mdy > 0, true)
end)

check.run("stick right turns the view right: GMod yaw goes down (the corrected frame)", function()
	local yin, pin = M.cam_stick(1, 0)
	check.eq(yin, 1)
	check.eq(pin, 0)
	local c = cam_for(0)
	local v = view_after(c, 0, { yaw_in = yin, pitch_in = pin }, 10)
	check.eq(wrapdeg(v) < -1, true, "view yaw " .. v)
	c = cam_for(0)
	v = view_after(c, 0, { yaw_in = M.cam_stick(-1, 0) }, 10)
	check.eq(wrapdeg(v) > 1, true, "view yaw " .. v)
end)

check.run("stick forward moves where the camera looks (camera frame = Loco's move frame)", function()
	for _, g in ipairs({ 0, 45, -120 }) do
		local _, r = cam_for(g)
		local view = M.view_gmod_yaw(r.pos, r.look)
		-- Loco: world yaw = cam_yaw(view) + stick dir; forward stick
		local s = Stick.read(0, 1)
		local yaw = M.cam_yaw(view) + s.dir
		local gx, gy = M.to_gmod({ x = math.sin(yaw), y = 0, z = math.cos(yaw) })
		check.near(wrapdeg(math.deg(math.atan2(gy, gx)) - g), 0, 1e-6, "face " .. g)
		-- stick right moves to the view's right (GMod yaw - 90)
		s = Stick.read(1, 0)
		yaw = M.cam_yaw(view) + s.dir
		gx, gy = M.to_gmod({ x = math.sin(yaw), y = 0, z = math.cos(yaw) })
		check.near(wrapdeg(math.deg(math.atan2(gy, gx)) - (g - 90)), 0, 1e-6, "right of face " .. g)
	end
end)
