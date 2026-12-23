-- D-DF-4: Drive in the air through the real Move glue (tests/lib/move_stub.lua), server and client: he hangs where he was for the drive-in and
-- the entry (46 GFR), then falls from there; what the client predicts is what the server does. Another player is not touched.
local check = require("lib.check")
local fixture = require("fixtures.combat_ref")
local file = dofile
function dofile(p) -- a tree without sv_shots.lua
	local f = io.open(p, "r")
	if not f then return nil end
	f:close()
	return file(p)
end
local Stub = require("lib.move_stub")
local Pack = require("kh2sora.core.loco_pack")
local function gen()
	return { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion },
		["kh2sora/gen/forms.lua"] = { valor = { seq = { entry = { 6, 0 } } } },
		["kh2sora/gen/valor_combat.lua"] = { atkp = {}, ptya = fixture.valor.ptya, motion = fixture.valor.motion, root = {} } }
end
local function mode(p) return Pack.mode_name(p:GetMode()) end
local function ask(p, form) p:SetDriveReq(form); p:SetDriveSeq(p:GetDriveSeq() + 1) end

-- fly(server, z0) -> { z per tick from the request on }, modes, the player, the world
local function fly(server, z0, n)
	local W = Stub.new({ server = server, gen = gen() })
	local p, o = W.player({ id = 1, pos = Stub.V(0, 0, z0) }), W.player({ id = 2, pos = Stub.V(0, 400, z0) })
	local cmd = { [p] = {}, [o] = {} }
	for _ = 1, 6 do W.tick(cmd) end
	check.eq(mode(p), "fall")
	ask(p, 1)
	local z, m, oz = {}, {}, {}
	for i = 1, n do W.tick({ [p] = { y = 1, down = { [IN_JUMP] = i % 7 == 0 } }, [o] = {} }); z[i], m[i], oz[i] = p.pos.z, mode(p), o.pos.z end
	return z, m, p, oz
end

check.run("he hangs, falls from there and lands in the form; the same on the client", function()
	local zs, ms, p, oz = fly(true, 400, 260)
	local zc, mc = fly(false, 400, 260)
	local first, last
	for i, m in ipairs(ms) do
		if m == "drive" or m == "entry" then first, last = first or i, i end
		check.near(zs[i], zc[i], 1e-6, "tick " .. i); check.eq(m, mc[i])
	end
	check.eq(first ~= nil and first <= 3, true)
	-- (the origin is drawn between the last two steps: one step late)
	local step = math.ceil(2 / 60 / engine.TickInterval())
	for i = first + step, last do check.near(zs[i], zs[first + step], 1e-6, "hangs at tick " .. i) end
	check.near((last - first + 1) * engine.TickInterval() * 60, 46, 3)
	check.eq(ms[last + 1], "fall"); check.eq(zs[last + 12] < zs[last] - 1, true, "falls")
	local low = 1e9
	for i = last, #zs do low = math.min(low, zs[i]) end -- (he jumps again later: the key)
	check.near(low, 0, 0.5, "down"); check.eq(p:GetKS_form(), 1)
	check.eq(oz[last] < zs[last] - 20, true, "the other one fell on meanwhile")
end)

check.run("over a floor within 24 cm he goes down to it; higher he hangs (KH2's floor test)", function()
	for _, c in ipairs({ { 9, true }, { 30, false } }) do
		local zs, ms = fly(true, c[1], 20)
		local down
		for i, m in ipairs(ms) do if m == "drive" then down = zs[i] < 0.5 end end
		check.eq(down, c[2], "from " .. c[1])
	end
end)
