-- core/netvars.lua direct / move_access (mover speed): the same slots and values as GMod's own accessors, every one of them, both ways.
local check = require("lib.check")
local X = require("lib.move_world")
local NetVars = require("kh2sora.core.netvars")

local function value(ty, i, W)
	if ty == "Int" then return i * 3 - 50 elseif ty == "Float" then return X.f32(i / 7) elseif ty == "Bool" then return i % 2 == 0 elseif ty == "Vector" then return X.V(i, -i, i / 3) end
	return W.players[1]
end
check.run("each var: written by GMod's accessor, read directly, and the other way round", function()
	local W = X.new({ server = true })
	local a, b = W:player({ pos = { 0, 0, 0 } }), W:player({ pos = { 0, 0, 0 } })
	NetVars.direct(b, W.E)
	check.eq(rawget(a, "GetKS_y"), nil); check.eq(type(rawget(b, "GetKS_y")), "function")
	for i, v in ipairs(NetVars.list()) do
		local x = value(v[1], i, W)
		a["Set" .. v[3]](a, x); b["Set" .. v[3]](b, x)
	end
	for i, v in ipairs(NetVars.list()) do
		local x = value(v[1], i, W)
		check.eq(a["Get" .. v[3]](a) == x, true, v[3]); check.eq(b["Get" .. v[3]](b) == x, true, v[3] .. " direct")
		check.eq(b.dt[v[1]][v[2]] == a.dt[v[1]][v[2]], true, v[3] .. " the same slot")
	end
	local read, write = NetVars.move_access(W.E)
	local t = {}; read(a, t)
	local n = 0
	for _, f in ipairs(NetVars.MOVE_VARS) do n = n + 1; check.eq(t[f[1]], a["GetKS_" .. f[1]](a), f[1]); if f[2] == "Bool" then t[f[1]] = not t[f[1]] else t[f[1]] = t[f[1]] + 1 end end
	write(b, t); for _, f in ipairs(NetVars.MOVE_VARS) do check.eq(b["GetKS_" .. f[1]](b), f[2] == "Float" and X.f32(t[f[1]]) or t[f[1]], f[1]) end
	check.eq(n > 60, true)
end)
check.run("a world without GetDT (the older tests' stubs): nil, the hook goes by name", function()
	check.eq(NetVars.move_access(nil), nil); check.eq(NetVars.move_access({}), nil)
end)
