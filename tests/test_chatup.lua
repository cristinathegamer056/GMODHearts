-- cl_chatup.lua: GMod's own chat box stands over KH2's command menu while the KH2 HUD is shown (decided, 2026-12-22), and goes back after it.
local check = require("lib.check")
local hooks, logs, now, W, H = {}, {}, 0, 1920, 1080
local hud, sees, box, moves = false, true, nil, 0
local function panel(name, kids) return { name = name, kids = kids or {}, GetName = function(s) return s.name end, GetChildren = function(s) return s.kids end } end
local function load_()
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_chatup.lua"))()
end
local function world(o)
	o = o or {}
	box = panel(o.name or "HudChat"); box.x, box.y, box.w, box.h = o.x or 22, 619, 720, 270
	function box:SetPos(x, y) moves = moves + 1; self.x, self.y = x, y end
	function box:GetPos() return self.x, self.y end
	_G.vgui = { GetWorldPanel = function() return panel("World", { panel("CBaseViewport", { panel("Other"), box }) }) end }
	_G.GetHUDPanel = function() return panel("HudPanel") end
	_G.chat = { GetChatBoxPos = function() if o.deaf then return 22, 619 end return box.x, box.y end, GetChatBoxSize = function() return box.w, box.h end }
	hud, sees, moves, now, logs, W, H = false, true, 0, now + 100, {}, 1920, 1080
	hooks = {}
	_G.hook = { Add = function(ev, id, f) hooks[ev .. "/" .. id] = f end, Run = function(ev, n) if ev == "HUDShouldDraw" and n == "CHudChat" and not sees then return false end end }
	_G.IsValid = function(e) return e ~= nil and e ~= false and not e.gone end
	_G.RealTime = function() return now end
	_G.ScrW, _G.ScrH = function() return W end, function() return H end
	_G.CreateClientConVar = function() return { GetBool = function() return o.cv ~= false end } end
	_G.KH2Sora = { HudOn = function() return hud end, CMenuTop = function() return 550 * H / 1080, (o.left or 72), (o.left or 72) + 290 end, Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
	load_()
end
local function run(s) for _ = 1, math.max(1, math.floor(s * 20)) do now = now + 0.05; hooks["Think/kh2sora_chatup"]() end end

check.run("over the menu while the HUD is shown; back where it was some seconds after it", function()
	world(); run(1); check.eq(moves, 0, "no HUD: not touched")
	hud = true; run(1); check.eq(box.x, 22); check.eq(box.y + box.h <= 550, true, "its bottom over the menu: " .. box.y); check.eq(box.y > 200, true)
	check.eq(moves, 1, "once, not every frame")
	hud = false; run(1); check.eq(moves, 1, "dead, or another weapon for a moment: it stays"); hud = true; run(1); check.eq(moves, 1)
	hud = false; run(5); check.eq(box.y, 619); check.eq(moves, 2)
	hud = true; run(1); check.eq(box.y < 300, true); hooks["ShutDown/kh2sora_chatup"](); check.eq(box.y, 619, "the map ends")
end)

check.run("not while somebody types", function()
	world(); hooks["StartChat/kh2sora_chatup"](); hud = true; run(2); check.eq(moves, 0)
	hooks["FinishChat/kh2sora_chatup"](); run(1); check.eq(moves, 1)
	hooks["StartChat/kh2sora_chatup"](); hud = false; run(6); check.eq(moves, 1); hooks["FinishChat/kh2sora_chatup"](); run(4); check.eq(box.y, 619)
	check.eq(hooks["StartChat/kh2sora_chatup"](), nil, "nothing is suppressed")
end)

check.run("another addon's chat, or a box somebody else has moved: left alone", function()
	world(); sees = false; hud = true; run(3); check.eq(moves, 0, "the game's own chat is hidden")
	world(); hud = true; run(1); box.x, box.y = 5, 5; run(5); check.eq(moves, 1); hud = false; run(6); check.eq(box.y, 5, "not put back over their place")
	world(); box.y = 100; hud = true; run(3); check.eq(moves, 0, "it stands high enough already")
	world({ cv = false }); hud = true; run(3); check.eq(moves, 0, "switched off")
end)

check.run("no such panel, or one that does not follow: said once, everything as it was", function()
	world({ name = "Chat2" }); hud = true; run(3); check.eq(moves, 0); check.eq(#logs, 1, table.concat(logs, "|")); run(20); check.eq(#logs, 1)
	world({ deaf = true }); hud = true; run(3); check.eq(box.y, 619, "put back"); check.eq(#logs, 1); run(20); check.eq(moves, 2, "not tried again")
	world(); _G.chat.GetChatBoxPos = nil; hud = true; run(1); check.eq(moves, 0)
end)

check.run("another resolution: the engine has laid it out anew", function()
	world(); hud = true; run(1); local y = box.y
	W, H = 1280, 720; box.x, box.y, box.w, box.h = 15, 413, 480, 180; run(1)
	check.eq(box.y + box.h <= 550 * 720 / 1080, true); check.eq(box.y ~= y, true); hud = false; run(5); check.eq(box.y, 413); check.eq(box.x, 15)
end)

-- the reviewer's three
check.run("a box beside the menu (moved to the right, or an ultrawide screen) stays where it is", function()
	world({ x = 1180 }); hud = true; run(3); check.eq(moves, 0); check.eq(#logs, 0)
	world({ left = 1245 }); hud = true; run(3); check.eq(moves, 0, "5120 x 1440: the menu begins behind the box")
	world({ left = 700 }); hud = true; run(1); check.eq(moves, 1, "a little of the menu is under it")
end)
check.run("the game puts the box back in its own place: moved again; somewhere else: theirs, until another resolution", function()
	world(); hud = true; run(1); local up = box.y
	box.x, box.y = 22, 619; run(1); check.eq(box.y, up); check.eq(moves, 2); check.eq(#logs, 0)
	box.x, box.y = 5, 5; run(3); check.eq(moves, 2)
	W, H = 1280, 720; box.x, box.y, box.w, box.h = 15, 413, 480, 180; run(1); check.eq(moves, 3)
	world({ name = "Chat2" }); hud = true; run(1); check.eq(#logs, 1); W = 1280; run(1); check.eq(#logs, 2, "looked for again")
	world(); hud = true; run(1); for _ = 1, 50 do box.y = 619; run(0.5) end; check.eq(moves < 15, true, "no tug of war without end: " .. moves)
end)
check.run("a Lua refresh while it is up: it still goes back", function()
	world(); hud = true; run(1); local up = box.y; load_(); run(1); check.eq(box.y, up); check.eq(moves, 1)
	hud = false; run(5); check.eq(box.y, 619)
end)
