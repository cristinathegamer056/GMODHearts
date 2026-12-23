-- p1 hit-frame hitch guard: no KH2Sora.Anim call in a net message handler. KH2Sora.Anim caches its pick per frame; a call
-- made while a net message is handled runs at the packet's tick time and fixes that frame's pose at the wrong time (live
-- s7: 12 of 12 hits with fx on). A source scan of the two hit-path pieces: cl_fx.lua's Pub.on_hit and cl_sound.lua's
-- net.Receive("kh2sora_snd") body. Pure Lua, no GMod.
local check = require("lib.check")

local function slurp(path)
	local f = assert(io.open(path, "rb"), "cannot open " .. path)
	local s = f:read("*a"):gsub("\r", "") -- CRLF or LF checkout: the same text
	f:close()
	return s
end

-- the text from `start_pat` to the first line that is just "end" (a function at column 0 / one tab in)
local function block(src, start_pat, closer)
	local a = assert(src:find(start_pat, 1, true), "no " .. start_pat)
	local b = assert(src:find(closer, a, true), "no end after " .. start_pat)
	return src:sub(a, b)
end

local function strip_comments(s)
	return (s:gsub("%-%-[^\n]*", ""))
end

check.run("no_net_anim_cl_fx_on_hit", function()
	local src = slurp("addon/kh2sora/lua/kh2sora/cl_fx.lua")
	local body = strip_comments(block(src, "function Pub.on_hit(atk, pos, n, yaw, left, eoh, body, form)", "\nend\n"))
	check.eq(body:find("KH2Sora%.Anim%f[^%w_]"), nil, "on_hit must not call KH2Sora.Anim (KH2Sora.AnimPick is fine)")
	check.eq(body:find("%.Anim%s*%("), nil, "on_hit must not call any :Anim(")
	-- fx hookup task 3: the pieces it calls for a body spark
	for _, fn in ipairs({ "local function hitTables(", "local function driveSpawn(", "local function drivePlace(", "local function driveIndex(" }) do
		check.eq(strip_comments(block(src, fn, "\nend\n")):find("%.Anim%s*%("), nil, fn)
	end
	check.eq(body:find("GetModeGFR", 1, true) ~= nil, true, "on_hit reads the netvars")
end)

check.run("no_net_anim_cl_sound_receiver", function()
	local src = slurp("addon/kh2sora/lua/kh2sora/cl_sound.lua")
	local body = strip_comments(block(src, 'net.Receive("kh2sora_snd"', "\nend)\n"))
	check.eq(body:find("KH2Sora%.Anim%f[^%w_]"), nil, "the kh2sora_snd receiver must not call KH2Sora.Anim")
end)
