-- Tests for core/menustyle.lua (menu looks task 4): the names of the command menu looks and where each look's file is.
local check = require("lib.check")
local MenuStyle = require("kh2sora.core.menustyle")

check.run("test_menustyle_defs", function()
	local keys, labels = {}, {}
	for _, d in ipairs(MenuStyle.DEFS) do
		check.eq(keys[d.key], nil, "one row per key " .. d.key); check.eq(labels[d.label], nil, "one row per name " .. d.label)
		check.eq(type(d.rc_dx), "number", d.key .. " rc_dx")
		keys[d.key], labels[d.label] = true, true
	end
	check.eq(#MenuStyle.DEFS, 28, "28 looks"); check.eq(MenuStyle.get(MenuStyle.DEFAULT).label, "Twilight Town", "default")
	check.eq(MenuStyle.DEFS[1].label, "Kingdom Hearts", "the KH1 style on top")
	check.eq(MenuStyle.get("foo"), nil, "unknown"); check.eq(MenuStyle.rel("tt0"), nil, "in gen/hud.lua")
	check.eq(MenuStyle.rel("../x"), nil, "only known keys make a path"); check.eq(MenuStyle.rel("zz0"), "kh2sora/gen/looks/zz0.lua", "path")
end)

check.run("test_menustyle_baked", function() -- the list and the builder's LOOKS name the same looks
	local f = assert(io.open("builder/hud/pieces.py", "rb")); local src = f:read("*a"); f:close()
	local body = " " .. assert(src:match('\nLOOKS = .-"(zz0 [%w ]+)"%)%.split')) .. " "
	local n = 0
	for _, d in ipairs(MenuStyle.DEFS) do
		local has = body:find(" " .. d.key .. " ", 1, true) ~= nil
		check.eq(has, d.key ~= "tt0", d.key .. " baked as a look"); n = n + (has and 1 or 0)
	end
	check.eq(n, 27, "27 + Twilight Town")
end)
