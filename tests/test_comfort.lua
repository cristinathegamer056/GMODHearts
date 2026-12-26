-- cl_comfort.lua: the remembered Sora does not ask in a game mode that has none (sh_player_class.lua KH2Sora.CanBeSora)
local check = require("lib.check")

check.run("remembered: asked once in Sandbox; in another game mode never, and the memory stays", function()
	for _, can in ipairs({ true, false }) do
		local ran, written, tick = {}, 0, nil
		local env = setmetatable({ CLIENT = true }, { __index = _G })
		env.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
		env.hook, env.timer = { Add = function() end }, { Create = function(_, _, _, f) tick = f end }
		env.string = setmetatable({ Trim = function(s) return s end }, { __index = string })
		env.file = { Read = function() return "1" end, Write = function() written = written + 1 end, CreateDir = function() end }
		env.LocalPlayer = function() return { Alive = function() return true end } end
		env.IsValid, env.GetConVar, env.RealTime = function(e) return e ~= nil end, function() end, function() return #ran end
		env.RunConsoleCommand = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end
		env.KH2Sora = { Log = function() end, IsSora = function() return false end, CanBeSora = function() return can end }
		local f = assert(loadfile("addon/kh2sora/lua/kh2sora/cl_comfort.lua")); setfenv(f, env); f()
		for _ = 1, 20 do tick() end
		check.eq(table.concat(ran, "|"), can and "kh2sora_become 1" or ""); check.eq(written, 0)
	end
end)
