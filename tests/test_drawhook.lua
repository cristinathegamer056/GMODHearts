-- core/drawhook.lua + cl_drawhook.lua with GMod's own hook rules (lua/includes/modules/hook.lua: any answer but nil ends the chain, an error too):
-- another addon's PrePlayerDraw / PostPlayerDraw hook that answers false or breaks no longer keeps ours from drawing (a player, 2026-12-24:
-- every Drive Form looked like normal Sora until his other addons were off); one that answers true still hides the player.
local check = require("lib.check")
local DrawHook = require("kh2sora.core.drawhook")

local tab, order, logs, chat, halts, now, fn = {}, {}, {}, {}, {}, 0, 0
local gone = {} -- hook objects that are not valid any more
_G.IsValid = function(e) return type(e) == "table" and not gone[e] end
local adds = 0
local function add(ev, name, f)
	adds = adds + 1
	if type(name) ~= "string" and not IsValid(name) then return end -- GMod's hook.Add refuses it
	tab[ev], order[ev] = tab[ev] or {}, order[ev] or {}
	if not tab[ev][name] then table.insert(order[ev], name) end
	tab[ev][name] = f
end
local function run(ev, ...) -- in the order of `order`: GMod's own is the table's, so any
	for _, name in ipairs(order[ev] or {}) do
		local f = tab[ev][name]
		if f and (type(name) == "string" or IsValid(name)) then
			local ok, a
			if type(name) == "string" then ok, a = pcall(f, ...) else ok, a = pcall(f, name, ...) end
			if not ok then return nil, "error" end
			if a ~= nil then return a end
		end
	end
end
local call = run
local function player(sora)
	local p = { third = true, sora = sora ~= false, seenAt = true }
	function p:ShouldDrawLocalPlayer() return self.third end
	function p:Alive() return true end
	function p:GetNoDraw() return false end
	function p:WorldSpaceCenter() return { ToScreen = function() return { visible = p.seenAt } end } end
	return p
end
local me = player()
_G.hook = { Add = add, GetTable = function() return tab end }
_G.LocalPlayer = function() return me end
_G.RealTime = function() return now end
_G.FrameNumber = function() return fn end
_G.render = { GetRenderTarget = function() end }
_G.ErrorNoHalt = function(s) halts[#halts + 1] = s end
_G.timer = { Create = function() end }
local guardOn, changed = true, nil
_G.CreateClientConVar = function() return { GetBool = function() return guardOn end } end
_G.cvars = { AddChangeCallback = function(_, f) changed = f end }
_G.CLIENT = true
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end

local inside = false
local drawn, form, scene -- what the engine shows: "body" | "form" | nil
local oursBreak, standin = nil, false
local function setup(before)
	tab, order, logs, chat, halts, scene, oursBreak, standin, gone, adds = {}, {}, {}, {}, {}, false, nil, false, {}, 0
	me = player(); guardOn = true
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, IsSora = function(p) return p.sora end, BossIntroHolds = function() return scene end,
		TellOnce = function(k, s) if not chat[k] then chat[k] = s; chat[#chat + 1] = s end end }
	for _, b in ipairs(before or {}) do add(b[1], b[2], b[3]) end
	for _, n in ipairs(DrawHook.OURS) do
		add("PrePlayerDraw", n, function(p)
			if n == oursBreak then error("ours: a mistake") end
			if n == "kh2sora_standin" and standin and p.sora then drawn = "standin"; return true end
			if n == "kh2sora_parts" and form and p.sora and not inside then drawn = "form"; return true end
		end)
	end
	add("PostPlayerDraw", "kh2sora_parts", function(p)
		if inside or not p.sora then return end
		inside = true -- the parts hang on the player: GMod calls both hooks again for each (seen on g3)
		for _ = 1, 4 do if call("PrePlayerDraw", p, 0) ~= true then call("PostPlayerDraw", p, 0) end end
		inside = false
		drawn = drawn .. "+parts"
	end)
	dofile("addon/kh2sora/lua/kh2sora/cl_drawhook.lua")
end
local every = nil -- another addon's Think
local function one(p)
	drawn = nil
	if call("PrePlayerDraw", p, 1) == true then return drawn end
	drawn = "body"
	call("PostPlayerDraw", p, 1)
	return drawn
end
local function frame(...) -- a picture: Think, then the engine's draw of the players
	fn, now = fn + 1, now + 0.02
	if every then every() end
	run("PreRender")
	local out = {}
	for i, p in ipairs({ ... }) do out[i] = one(p) end
	if #out == 0 and me.third then out[1] = one(me) end
	run("PostDrawTranslucentRenderables", false, false, false)
	return unpack(out)
end
local function frames(n) local r for _ = 1, n do r = frame() end return r end
local function has(s) local n = 0 for _, l in ipairs(logs) do if l:find(s, 1, true) then n = n + 1 end end return n end
local no = function() return false end

check.run("addons that stop nobody are not touched", function()
	local quiet = function() end
	setup({ { "PrePlayerDraw", "quiet", quiet }, { "PostPlayerDraw", "quiet", quiet } }); form = true
	check.eq(frames(200), "form"); form = false
	check.eq(frames(200), "body+parts")
	check.eq(#logs, 0, "no line"); check.eq(#chat, 0)
	check.eq(tab.PrePlayerDraw.quiet, quiet); check.eq(tab.PostPlayerDraw.quiet, quiet)
end)

for _, case in ipairs({ { "false", no }, { "an error", function() error("broken") end }, { "0", function() return 0 end } }) do
	check.run("another addon's hook before ours: " .. case[1], function()
		setup({ { "PrePlayerDraw", "stranger", case[2] } }); form = true
		check.eq(frame(), "body+parts", "the player's report, for one picture")
		for _ = 1, 3 do check.eq(frame(), "form", "from the next one on") end
		check.eq(has("stranger"), 1, "named in the log, once"); check.eq(#chat, 0, "it works: nothing to tell")
		frames(100)
		check.eq(has("stranger"), 1); check.eq(#logs <= 2, true, "few lines"); check.eq(#halts, case[1] == "an error" and 1 or 0, "its error is still shown, once")
	end)
end

check.run("first an answer, later errors: each new error is shown once", function()
	local what = nil
	setup({ { "PrePlayerDraw", "s", function() if what then error(what, 0) end return false end } }); form = true
	frames(3); check.eq(#halts, 0)
	what = "first"; frames(5); check.eq(#halts, 1); check.eq(halts[1]:find("first", 1, true) ~= nil, true)
	what = "second"; frames(5); check.eq(#halts, 2)
	what = "first"; frames(5); check.eq(#halts, 2, "known already")
	for i = 1, 50 do what = "n" .. i; frame() end
	check.eq(#halts <= DrawHook.ERRORS, true, "a text that changes each time does not flood")
end)

check.run("a hook that hides the player still hides him, before and after the guard", function()
	local hide = true
	setup({ { "PrePlayerDraw", "cloak", function() if hide then return true end return false end } }); form = true
	check.eq(frame(), nil, "hidden"); hide = false
	frame(); check.eq(frame(), "form", "shown again"); hide = true
	check.eq(frame(), nil, "hidden again")
	frames(400); check.eq(#chat, 0)
end)

check.run("hidden on purpose for long: looked into quietly, and everything put back", function()
	local cloak = function() return true end
	setup({ { "PrePlayerDraw", "cloak", cloak } }); form = true
	check.eq(frames(1000), nil, "never shown"); frames(80)
	check.eq(#logs, 0, "no line"); check.eq(#chat, 0); check.eq(tab.PrePlayerDraw.cloak, cloak, "his own hook again")
end)

for _, v in ipairs({ false, true }) do
	check.run("PostPlayerDraw answered " .. tostring(v) .. " by another addon: hair, coat and Keyblade come back", function()
		setup({ { "PostPlayerDraw", "stranger", function() return v end } }); form = false
		check.eq(frame(), "body")
		check.eq(frames(150), "body+parts"); check.eq(has("stranger"), 1)
	end)
end

check.run("a Sora drawn as the stand-in (no build of his own): fine, other hooks are never touched", function()
	local quiet, n = function() end, 0
	setup({ { "PrePlayerDraw", "quiet", quiet }, { "PostPlayerDraw", "quiet", quiet } }); form = true; standin = true
	for _ = 1, 3000 do
		check.eq(frame(), "standin")
		if tab.PrePlayerDraw.quiet ~= quiet or tab.PostPlayerDraw.quiet ~= quiet then n = n + 1 end
	end
	check.eq(n, 0, "held in so many of 3000 pictures"); check.eq(#logs, 0); check.eq(#chat, 0)
end)

check.run("both stopped: found only while he should be on the screen", function()
	setup({ { "PrePlayerDraw", "s", no }, { "PostPlayerDraw", "s", no } }); form = true
	me.third = false; frames(300); check.eq(tab.PrePlayerDraw.s, no, "first person")
	me.third, me.seenAt = true, false; frames(300); check.eq(tab.PrePlayerDraw.s, no, "out of the picture")
	me.seenAt, scene = true, true; frames(300); check.eq(tab.PrePlayerDraw.s, no, "a scene's camera")
	scene = false; check.eq(frames(50), "body", "not at once"); check.eq(frames(100), "form")
end)

check.run("a hook added again later is guarded again", function()
	setup({ { "PrePlayerDraw", "s", no } }); form = true
	frame(); check.eq(frame(), "form"); add("PrePlayerDraw", "s", no)
	check.eq(frame(), "form", "looked at before the picture"); check.eq(has(" s "), 1)
end)

check.run("a hook added anew each picture is held, with one line", function()
	setup({ { "PrePlayerDraw", "s", no } }); form = true
	every = function() add("PrePlayerDraw", "s", function() return false end) end
	frame()
	for _ = 1, 200 do check.eq(frame(), "form") end
	every = nil
	check.eq(has(" s "), 1, "one line"); check.eq(#logs <= 2, true); check.eq(#chat, 0)
end)

check.run("one we cannot get before the picture: one line, one chat line", function()
	setup({ { "PrePlayerDraw", "s", no } }); form = true
	tab.PreRender, order.PreRender = {}, {} -- somebody stops that one too
	every = function() add("PrePlayerDraw", "s", function() return false end) end
	frames(200); every = nil
	check.eq(has(" s "), 1); check.eq(#logs <= 2, true, #logs .. " lines"); check.eq(#chat, 1); check.eq(chat[1], DrawHook.CHAT.stopped)
end)

check.run("a hook on an object that is gone is left alone", function()
	setup({ { "PrePlayerDraw", "s", no } }); form = true
	local panel = {}
	tab.PrePlayerDraw[panel] = no; gone[panel] = true
	frames(3); local n = adds; frames(50)
	check.eq(adds, n, "not tried again each picture"); check.eq(tab.PrePlayerDraw[panel], no)
end)

check.run("a hook on a living object: held, and it gets its object", function()
	local panel, got = {}, nil
	setup(); form = true
	table.insert(order.PrePlayerDraw, 1, panel); tab.PrePlayerDraw[panel] = function(self) got = self; return false end
	frame(); check.eq(frame(), "form"); check.eq(got, panel)
end)

check.run("only for players who are Sora", function()
	setup({ { "PrePlayerDraw", "s", no } }); me.third = false; form = true
	local kleiner = player(false)
	for _ = 1, 200 do frame(kleiner) end
	check.eq(tab.PrePlayerDraw.s, no, "not touched"); check.eq(#logs, 0); check.eq(#chat, 0)
end)

check.run("counted by player: one who is drawn right does not hide another's fault", function()
	setup(); me.third = false; form = true
	local a, b = player(), player()
	local was = call
	call = function(ev, p, ...) if ev == "PrePlayerDraw" and p == b then return nil end return was(ev, p, ...) end
	for _ = 1, DrawHook.GIVE_UP + 2 do frame(a, b, a) end
	call = was
	check.eq(#chat, 1, "b is never drawn right"); check.eq(chat[1], DrawHook.CHAT.unknown, "no addon found: none is blamed")
end)

check.run("one of our own hooks breaks: the others still run, nobody else is blamed", function()
	local quiet = function() end
	for _, n in ipairs(DrawHook.OURS) do
		if n ~= "kh2sora_parts" then
			setup({ { "PrePlayerDraw", "quiet", quiet } }); form = false; oursBreak = n -- (a form ends the list at kh2sora_parts)
			check.eq(frames(200), "body+parts", n)
			check.eq(#halts, 1, n .. ": our mistake is shown once"); check.eq(#chat, 0); check.eq(#logs, 0); check.eq(tab.PrePlayerDraw.quiet, quiet)
		end
	end
end)

check.run("the player's setting: off puts everything back, on again works", function()
	setup({ { "PrePlayerDraw", "s", no } }); form = true
	frame(); check.eq(frame(), "form")
	guardOn = false; changed(); check.eq(tab.PrePlayerDraw.s, no, "the addon's own hook again")
	check.eq(frames(200), "body+parts"); check.eq(#chat, 0)
	guardOn = true; changed(); frame(); check.eq(frame(), "form")
end)

check.run("both stopped, setting off and on again: held again though all was said before (an answer)", function()
	local bad = no
	setup({ { "PrePlayerDraw", "s", bad }, { "PostPlayerDraw", "s", bad } }); form = true
	check.eq(frames(150), "form"); guardOn = false; changed(); check.eq(frames(10), "body")
	guardOn = true; changed()
	check.eq(frames(150), "form"); check.eq(frames(500), "form", "and it stays")
end)

check.run("both stopped, setting off and on again: held again though all was said before (an error)", function()
	local bad = function() error("broken", 0) end
	setup({ { "PrePlayerDraw", "s", bad }, { "PostPlayerDraw", "s", bad } }); form = true
	check.eq(frames(150), "form"); guardOn = false; changed(); check.eq(frames(10), "body")
	guardOn = true; changed()
	check.eq(frames(150), "form"); check.eq(frames(500), "form", "and it stays")
end)

check.run("ULib: the hook keeps its place in line", function()
	setup({ { "PrePlayerDraw", "s", no } }); form = true
	local got; local was = hook.Add
	hook.GetULibTable = function() return { PrePlayerDraw = { [-1] = { s = {} } } } end
	hook.Add = function(ev, n, f, p) if n == "s" then got = p end was(ev, n, f) end
	frame(); hook.Add, hook.GetULibTable = was, nil
	check.eq(got, -1); check.eq(frame(), "form")
end)
