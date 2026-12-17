-- A file that loads the same core module twice under the same name at file level works offline (require gives one copy) but not
-- in GMod: include runs the file again, the second local is a new, empty module and hides the first one with its data. Merging
-- anti work after abilities_b work did that to core/bodyvol.lua in sv_combat.lua: no conflict, every suite green, no body hit
-- in the game. A source scan. Pure Lua, no GMod.
local check = require("lib.check")

local function doubles(src)
	local seen, out = {}, {}
	for line in (src:gsub("\r", "") .. "\n"):gmatch("([^\n]*)\n") do
		local name, how, path = line:match('^local ([%w_]+) = (%l+)%("([^"]+)"%)')
		if how == "need" or how == "include" then
			local key = name .. " = " .. path
			if seen[key] then out[#out + 1] = key end
			seen[key] = true
		end
	end
	return out
end

check.run("no_double_module_scan", function()
	local a = 'local B = need("x/b.lua")\nlocal C = need("x/c.lua")\n'
	check.eq(#doubles(a), 0)
	check.eq(doubles(a .. 'local B = need("x/b.lua") -- again\r\n')[1], "B = x/b.lua")
	check.eq(#doubles(a .. 'local B = include("x/b.lua")\n'), 1, "include counts too")
	check.eq(#doubles(a .. '\tlocal B = need("x/b.lua")\n'), 0, "only at file level")
end)

check.run("no_double_module_in_the_addon", function()
	local n = 0
	for _, dir in ipairs({ "", "core/" }) do
		local p = io.popen('dir /b "addon\\kh2sora\\lua\\kh2sora\\' .. dir:gsub("/", "\\") .. '*.lua"')
		for f in p:lines() do
			f = f:gsub("\r", "")
			local h = assert(io.open("addon/kh2sora/lua/kh2sora/" .. dir .. f, "rb"))
			local d = doubles(h:read("*a"))
			h:close()
			n = n + 1
			check.eq(table.concat(d, "; "), "", f .. " loads a module twice")
		end
		p:close()
	end
	check.eq(n > 50, true, "the scan found the addon's files")
end)
