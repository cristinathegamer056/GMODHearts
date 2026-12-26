-- The jump onto the tram through the real Move glue (tests/lib/move_stub.lua): the press in the command, server and client the same, for one player and not the other. The tram's
-- own half is stubbed here (tests/test_town_tram.lua has it).
local check = require("lib.check")
local fixture = require("fixtures.combat_ref")
local Stub = require("lib.move_stub")
local Pack = require("kh2sora.core.loco_pack")
_G.IN_GRENADE1, _G.IN_GRENADE2 = 8388608, 16777216
local function mode(p) return Pack.mode_name(p:GetMode()) end
local file = dofile
function dofile(p) -- a tree without sv_shots.lua
	local f = io.open(p, "r")
	if not f then return nil end
	f:close()
	return file(p)
end

local function go(server, o)
	local W = Stub.new({ server = server, gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } } })
	local p, q = W.player({ id = 1, pos = Stub.V(0, 0, 0) }), W.player({ id = 2, pos = Stub.V(0, 400, 0) })
	local asked = 0
	KH2Sora.TownTram = { ents = o.none and {} or { [{}] = true } }
	KH2Sora.TownTramLeap = function(ply, pos)
		check.eq(ply, p, "only who presses") check.eq(pos ~= nil, true)
		asked = asked + 1
		return not o.far and { kind = pos.z < 5 and 1 or 2, x = 0, z = 1, speed = 10 } or nil
	end
	local z, m, x, other = {}, {}, {}, 0
	for _ = 1, 6 do W.tick({ [p] = {}, [q] = {} }) end
	for i = 1, 200 do
		local down = {}
		if i >= 2 and i <= 13 then down[IN_GRENADE1] = true end -- (one press is 12 commands long)
		if i >= 24 and i <= 35 then down[IN_GRENADE2] = true end
		W.tick({ [p] = { down = down }, [q] = {} })
		z[i], m[i], x[i] = p.pos.z, mode(p), p.pos.x
		other = math.max(other, q.pos.z)
	end
	return z, m, x, asked, other
end

check.run("Jump, Jump on and down again; what the client foresees is what the server does", function()
	local zs, ms, xs, asked, other = go(true, {})
	local zc, mc = go(false, {})
	local order, last = {}, nil
	for i = 1, #zs do
		check.near(zs[i], zc[i], 1e-6, "tick " .. i) check.eq(ms[i], mc[i])
		if ms[i] ~= last then order[#order + 1] = ms[i] last = ms[i] end
	end
	check.eq(table.concat(order, " "), "idle leap leapon fall land idle") check.eq(asked, 2, "each press once")
	local top = 0 for _, v in ipairs(zs) do top = math.max(top, v) end
	check.eq(top > 300 / 2.54 and top < 520 / 2.54, true) check.near(other, 0, 0.5) check.eq(xs[#xs] > 60, true)
end)

check.run("nothing offered, or no tram: the button does nothing", function()
	for _, o in ipairs({ { far = true }, { none = true } }) do
		local zs, ms, _, asked = go(true, o)
		for i = 1, #zs do check.eq(ms[i], "idle") end
		check.eq(asked, o.none and 0 or 2)
	end
end)

check.run("a press in a tick between two of his steps counts too: whenever it comes, once, on both sides", function()
	local steps, none = 0, 0
	for _, server in ipairs({ true, false }) do
		for at = 1, 12 do
			local W = Stub.new({ server = server, gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } } })
			local p, asked, at_, when = W.player({ id = 1, pos = Stub.V(0, 0, 0) }), 0, nil, 0
			KH2Sora.TownTram = { ents = { [{}] = true } }
			KH2Sora.TownTramLeap = function() asked, at_ = asked + 1, when return { kind = 1, x = 0, z = 1, speed = 10 } end
			for _ = 1, 8 do W.tick({ [p] = {} }) end
			for i = 1, 40 do
				when = i
				W.tick({ [p] = { down = i == at and { [IN_GRENADE1] = true } or {} } })
			end
			check.eq(asked, 1, (server and "server" or "client") .. " press in tick " .. at)
			if at_ == at then steps = steps + 1 else none = none + 1 end
		end
	end
	check.eq(steps > 0 and none > 0, true, "both kinds of ticks were tried: " .. steps .. " " .. none)
end)
