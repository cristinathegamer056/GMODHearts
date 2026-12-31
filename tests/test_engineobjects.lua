-- Every Vector, Angle and matrix that dies makes the one step of Lua's collector longer that cannot be cut (core/gcstep.lua: 0.2 us each): what is drawn corner by corner
-- must not make one for each. The engine copies a corner's place at once (mesh.Position), so one Vector does for all
local check = require("lib.check")
local DIR = "addon/kh2sora/lua/kh2sora/"
check.run("no corner of a mesh has a Vector of its own", function()
	local init = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local names, bad = {}, {}
	for n in init:read("*a"):gmatch('"kh2sora/(cl_[%w_]+)%.lua"') do names[n] = true end
	init:close()
	check.eq(names.cl_arena and names.cl_hud and true, true)
	for n in pairs(names) do
		local f = io.open(DIR .. n .. ".lua", "rb")
		for l in (f and f:read("*a") or ""):gmatch("[^\n]+") do if l:find("mesh%.Position%(%s*Vector%(") then bad[#bad + 1] = n end end
		if f then f:close() end
	end
	table.sort(bad)
	check.eq(table.concat(bad, " "), "")
end)
