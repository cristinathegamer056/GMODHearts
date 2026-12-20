-- A slope steeper than Sora can stand on, through the real Move hook (final.live F9): to KH2 the BG sphere is pushed out of it as out of
-- a wall and the floor ray keeps him on the floor before it (KH2 notes 16.4 / 16.5): he runs on the spot. No landing and falling again.
local check = require("lib.check")
local Stub = require("lib.move_stub")
local fixture = require("fixtures.combat_ref")
local V = Stub.V

local root = { roll = { z = {} } }
for g = 0, 52 do root.roll.z[g] = 8 * g end
local function world(deg)
	local fc, a = fixture.valor, math.rad(deg)
	local W = Stub.new({ server = true, cv = { kh2sora_debug_move = 1 }, gen = {
		["kh2sora/gen/valor_combat.lua"] = { atkp = {}, ptya = fc.ptya, motion = fc.motion }, ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion },
		["kh2sora/gen/blade.lua"] = {}, ["kh2sora/gen/rootmotion.lua"] = root, ["kh2sora/gen/forms.lua"] = { valor = { seq = { entry = { frames = 6 },
			jump = { frames = 48, loop = 24 }, fall = { frames = 36, loop = 20 }, land = { frames = 32, loop = 32 } } } } } })
	local n = V(-math.sin(a), 0, math.cos(a))
	W.slopes = { { n = n, c = n.x * 200 } } -- rises from x = 200 on
	return W
end
-- runs into it for `ticks`, jumping at tick `jump`; -> his player, the number of walk-offs after tick 350 (landed by then), highest z then
local function run(deg, form, jump, ticks)
	local W = world(deg)
	local p = W.player({ id = 1 })
	W.tick({ [p] = {} })
	if form then
		p:SetDriveReq(form); p:SetDriveSeq(p:GetDriveSeq() + 1)
		for _ = 1, 80 do W.tick({ [p] = {} }) end
		check.eq(p:GetKS_form(), form, "in the form")
	end
	local top, n0 = -1, 0
	for i = 1, ticks or 650 do
		W.tick({ [p] = { x = 0, y = 1, yaw = 0, down = jump and i >= jump and i < jump + 30 and { [IN_JUMP] = true } or {} } })
		if i == 350 then n0 = W.count("ev=[%w_,]*walkoff") end
		if i > 350 then top = math.max(top, p.pos.z) end
	end
	return p, W.count("ev=[%w_,]*walkoff") - n0, top
end
for _, c in ipairs({ { "base", nil }, { "valor", 1 } }) do
	for _, deg in ipairs({ 47, 54, 70, 89 }) do
		for _, jump in ipairs({ false, 40 }) do
			check.run("steep_" .. c[1] .. "_" .. deg .. (jump and "_jump" or ""), function()
				local p, n, top = run(deg, c[2], jump)
				check.eq(n, 0, "walk-offs")
				check.eq(top < 2, true, "stays on the floor: z " .. top)
				check.eq(p.pos.x > 150 and p.pos.x < 200, true, "stands before it: x " .. p.pos.x)
			end)
		end
	end
end
check.run("walkable_slope_still_climbed", function()
	local p = run(40, nil, false)
	check.eq(p.pos.z > 100, true, "z " .. p.pos.z)
end)
-- player report s10: a jump that comes down on a slope he can stand on, the stick held up the slope: every falling step is lifted by the
-- floor (got > 0), so he never landed and kept the falling motion until he turned round
for _, form in ipairs({ { "base", nil }, { "valor", 1 } }) do
	for _, deg in ipairs({ 10, 20, 28, 35, 44 }) do
		for _, yaw in ipairs({ 0, 45, 180 }) do -- up, across and up, down
			check.run(("lands_on_slope_%s_%d_yaw_%d"):format(form[1], deg, yaw), function()
				local W = world(deg)
				local p = W.player({ id = 1, pos = V(700, 0, 500 * math.tan(math.rad(deg)) + 12) })
				for _ = 1, 60 do W.tick({ [p] = {} }) end
				if form[2] then
					p:SetDriveReq(form[2]); p:SetDriveSeq(p:GetDriveSeq() + 1)
					for _ = 1, 80 do W.tick({ [p] = {} }) end
				end
				local n0 = W.count("ev=[%w_,]*landed")
				for i = 1, 130 do W.tick({ [p] = { x = 0, y = 1, yaw = yaw, down = i < 12 and { [IN_JUMP] = true } or {} } }) end
				check.eq(W.count("ev=[%w_,]*landed") - n0, 1, "lands once")
			end)
		end
	end
end
-- the user: small slopes most of all. Where the last falling step meets the floor decides it, so many jump lengths and places (the old rule:
-- 56 of 512 such jumps never landed, on 5 deg already)
for _, form in ipairs({ { "base", nil }, { "valor", 1 } }) do
	for _, deg in ipairs({ 5, 8, 10, 15, 25 }) do
		check.run(("lands_from_every_jump_%s_%d"):format(form[1], deg), function()
			for hold = 2, 30, 4 do
				for off = 0, 9, 3 do
					local W = world(deg)
					local p = W.player({ id = 1, pos = V(700 + off, 0, (500 + off) * math.tan(math.rad(deg)) + 12) })
					for _ = 1, 60 do W.tick({ [p] = {} }) end
					if form[2] then
						p:SetDriveReq(form[2]); p:SetDriveSeq(p:GetDriveSeq() + 1)
						for _ = 1, 80 do W.tick({ [p] = {} }) end
					end
					local n0 = W.count("ev=[%w_,]*landed")
					for i = 1, 150 do W.tick({ [p] = { x = 0, y = 1, yaw = 0, down = i <= hold and { [IN_JUMP] = true } or {} } }) end
					check.eq(W.count("ev=[%w_,]*landed") - n0, 1, ("hold %d off %d"):format(hold, off))
				end
			end
		end)
	end
end
check.run("steep_slope_slides_along", function()
	local W = world(54)
	local p = W.player({ id = 1 })
	for _ = 1, 200 do W.tick({ [p] = { x = 1, y = 1, yaw = 0 } }) end
	local y, x = p.pos.y, p.pos.x
	for _ = 1, 100 do W.tick({ [p] = { x = 1, y = 1, yaw = 0 } }) end
	check.eq(math.abs(p.pos.y - y) > 100, true, "goes on along it: " .. (p.pos.y - y))
	check.eq(math.abs(p.pos.x - x) < 1 and p.pos.z < 2, true, "on the floor before it")
	check.eq(W.count("walkoff"), 0)
end)
check.run("off_a_steep_slope_to_the_floor", function() -- from high on it: slides down, lands once
	local W = world(54)
	local p = W.player({ id = 1, pos = V(300, 0, 200) })
	for _ = 1, 400 do W.tick({ [p] = {} }) end
	check.eq(p.pos.z < 2, true, "z " .. p.pos.z)
	check.eq(W.count("ev=[%w_,]*landed"), 1)
end)
-- on a ramp (down = it falls toward +x) beside a steep bank, the stick held into the bank: he goes on along the line where the two meet. Walls
-- of a level normal stopped him dead there; the hull on the ramp's edge needs his middle's height above the ramp in the floor test.
for _, ramp in ipairs({ 10, 20, 35, -10, -20, -35 }) do
	for _, bank in ipairs({ 54, 70 }) do
		for _, x in ipairs({ 0.3, 1 }) do
			check.run(("ramp_%d_bank_%d_stick_%s"):format(ramp, bank, x), function()
				local W = world(54)
				local a, b = math.rad(ramp), math.rad(bank)
				W.holeX = -1e9 -- no flat floor
				W.slopes = { { n = V(math.sin(a), 0, math.cos(a)), c = 0 }, { n = V(0, math.sin(b), math.cos(b)), c = -40 * math.sin(b) } }
				local p = W.player({ id = 1, pos = V(0, 0, 16 * math.tan(math.abs(a)) + 2) })
				for _ = 1, 30 do W.tick({ [p] = {} }) end
				local n0, last, still = W.count("ev=[%w_,]*walkoff"), p.pos.x, 0
				for i = 1, 400 do
					W.tick({ [p] = { x = x, y = 1, yaw = 0 } })
					if i % 10 == 0 then
						if p.pos.x - last < 1 then still = still + 1 end
						last = p.pos.x
					end
				end
				check.eq(W.count("ev=[%w_,]*walkoff") - n0, 0, "walk-offs")
				check.eq(still, 0, "goes on: x " .. p.pos.x)
				check.eq(p.pos.x > 350, true, "x " .. p.pos.x)
				local gap = p.pos.z - (16 * math.tan(math.abs(a)) - p.pos.x * math.tan(a))
				check.eq(math.abs(gap) < 0.5, true, "on the ramp: " .. gap)
			end)
		end
	end
end
