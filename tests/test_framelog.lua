-- cl_framelog.lua, kh2sora_debug_frame 3: one line per LONG frame, with what tells a collection of Lua's garbage from other work
local check = require("lib.check")
local hooks, logs, mode, t, ct, kb = {}, {}, 3, 10, 100, 200 * 1024
_G.CreateClientConVar = function() return { GetInt = function() return mode end } end
_G.hook = { Add = function(ev, n, f) hooks[ev .. "/" .. n] = f end }
_G.SysTime, _G.CurTime = function() return t end, function() return ct end
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
local real = collectgarbage
_G.collectgarbage = function(w, ...) if w == "count" then return kb end return real(w, ...) end
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_framelog.lua"))()
local function frame(ms, dkb) t, ct, kb = t + ms / 1000, ct + ms / 1000, kb + dkb; hooks["PostRender/kh2sora_debug_frame"]() end

check.run("only frames over 30 ms are told: how long, the server time, the heap and what it did in that frame", function()
	for _ = 1, 50 do frame(5, 300) end
	check.eq(#logs, 0)
	frame(110, -90 * 1024)
	check.eq(#logs, 1); check.eq(logs[1], "FRAME long=110.0 t=100.360 heap=124.6 MB dheap=-92160 KB")
	frame(5, 300); frame(29, 300); check.eq(#logs, 1)
	mode = 0; frame(5, 0); mode = 3; frame(500, 0); check.eq(#logs, 1, "switched on: not since when it was off")
end)
_G.collectgarbage = real
