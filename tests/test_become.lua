-- Becoming Sora and stopping, in the middle of a life (sh_player_class.lua KH2Sora.Become, sv_combat.lua KH2Sora.ApplySoraHp)
package.path = "tests/?.lua;" .. package.path
local check = require("lib.check")
local Stub = require("lib.become_stub")

check.run("somebody who is Sora already types kh2sora_become 1 again (mistake hunt, in 1.3.0): nothing changes, however often", function()
	local G = Stub.new()
	local p = G.player()
	G.cmds.kh2sora_become(p, nil, { "1" })
	check.eq(p.cls, "player_kh2sora"); check.eq(p.model, "sora"); check.eq(p.hp, 100); check.eq(p.weapons.weapon_kh2_keyblade, true)
	p.hp, p.duel, p.weapons = 35, true, {}
	local resets, ran = p.resets, #G.ran
	for _ = 1, 3 do G.cmds.kh2sora_become(p, nil, { "1" }); G.tick() end
	check.eq(p.hp, 35); check.eq(p.max, 100); check.eq(p.duel, true); check.eq(p.resets, resets, "no reset of his moves"); check.eq(#G.ran, ran); check.eq(next(p.weapons), nil)
	p.kh2sora_bosshp, p.hp, p.max = true, 12, 300 -- in a boss fight, with the fight's own maximum
	G.cmds.kh2sora_become(p, nil, { "1" })
	check.eq(p.hp, 12); check.eq(p.max, 300)
	p.alive, p.hp = false, 0
	G.cmds.kh2sora_become(p, nil, { "1" })
	check.eq(p.hp, 0); check.eq(p.resets, resets)
end)

check.run("off and on again is no way to health either: he keeps his share, whatever the host's maximum", function()
	for _, max in ipairs({ 100, 500, 40 }) do
		local G = Stub.new()
		G.cvs.kh2sora_hp_max = max
		local p = G.player()
		G.K.Become(p, true); check.eq(p.hp, max); check.eq(p.max, max)
		p.hp = max * 0.35
		for _ = 1, 5 do
			G.K.Become(p, false); check.eq(p.hp, 35, "off, max " .. max); check.eq(p.max, 100)
			G.K.Become(p, true); check.near(p.hp, max * 0.35, 1e-9); check.eq(p.max, max)
		end
	end
	local G = Stub.new()
	local p = G.player()
	p.hp = 7; G.K.Become(p, true); check.eq(p.hp, 7, "hurt before he was ever Sora")
	p.hp = 150; G.K.Become(p, false); check.eq(p.hp, 100, "never more than the maximum")
end)

check.run("off and on again in one tick of a boss fight: his health and the fight's own maximum are left to the fight", function()
	local G = Stub.new()
	local p = G.player()
	G.K.Become(p, true)
	p.kh2sora_bosshp, p.hp, p.max = true, 150, 300
	G.K.Become(p, false); check.eq(p.hp, 150); check.eq(p.max, 300); check.eq(p.kh2sora_hp, nil, "the fight puts back a normal player's")
	G.K.Become(p, true); check.eq(p.hp, 150); check.eq(p.max, 300); check.eq(p.kh2sora_hp, true, "or Sora's")
end)

check.run("a new life begins with full health, as ever", function()
	local G = Stub.new()
	G.cvs.kh2sora_hp_max = 250
	local p = G.player()
	G.K.Become(p, true); p.hp, p.alive = 0, false
	G.spawn(p); check.eq(p.cls, "player_kh2sora"); check.eq(p.hp, 250); check.eq(p.max, 250)
	p = G.player(); p.hp, p.alive = 0, false
	G.K.Become(p, true); check.eq(p.hp, 0, "ticked while beaten"); G.spawn(p); check.eq(p.hp, 250)
end)

-- Trouble in Terrorist Town and the like: no player_sandbox, so our class cannot be made
check.run("a game mode not made from Sandbox (mistake hunt, in 1.3.0): one line, and nothing of him or of the game mode's is touched", function()
	local G = Stub.new({ sandbox = false })
	local p = G.player("player_default")
	p.hp, p.model = 7, "a terrorist"
	check.eq(G.K.CanBeSora(), false)
	G.cmds.kh2sora_become(p, nil, { "1" }); G.tick()
	check.eq(#p.said, 1); check.eq(p.said[1], "Sora works only in Sandbox and in game modes made from it.")
	check.eq(p.hp, 7); check.eq(p.max, 100); check.eq(p.cls, "player_default"); check.eq(p.model, "a terrorist"); check.eq(p.blood, 0)
	check.eq(next(p.weapons), nil); check.eq(p.kh2sora_want, nil); check.eq(#G.errors, 0); check.eq(#G.ran, 0)
	G.spawn(p, "player_default"); check.eq(p.model, "the game mode's", "its own model code runs at each spawn"); check.eq(#G.errors, 0); check.eq(p.hp, 100)
	G.cmds.kh2sora_become(p, nil, { "0" }); check.eq(p.cls, "player_default"); check.eq(#G.errors, 0)
	check.eq(Stub.new().K.CanBeSora(), true)
end)

-- a server of its own kind: its class, slower players, 200 health
local function server()
	local G = Stub.new()
	G.classes.job = Stub.new().class({ WalkSpeed = 160, RunSpeed = 240, JumpPower = 180, AvoidPlayers = false })
	return G
end
local function own(p) p.max, p.hp, p.RunSpeed = 200, 200, 250 end -- (an addon gives him more, after the class did)
local function same(p, G)
	check.eq(p.cls, "job"); check.eq(p.WalkSpeed, 160); check.eq(p.RunSpeed, 250); check.eq(p.JumpPower, 180); check.eq(p.AvoidPlayers, false); check.eq(p.max, 200)
	check.eq(G.ran[#G.ran], "job:Spawn"); check.eq(p.model, "the game mode's")
end

check.run("Sora off (mistake hunt, in 1.3.0): the class, speeds and maximum health the server had given him come back", function()
	local G = server()
	local p = G.player("job"); own(p)
	p.hp = 100
	G.K.Become(p, true); check.eq(p.WalkSpeed, 200, "Sora has his own"); check.eq(p.max, 100); check.eq(p.hp, 50, "his share")
	G.K.Become(p, false); same(p, G); check.eq(p.hp, 100)
	G.K.Become(p, true); G.K.Become(p, false); same(p, G)
end)

check.run("a new life as Sora: what the server gives in that spawn counts", function()
	local G = server()
	local p = G.player("job"); own(p)
	G.K.Become(p, true); p.alive = false
	G.classes.job.WalkSpeed = 120
	G.spawn(p, "job", function() p.max, p.hp, p.RunSpeed = 300, 300, 220 end)
	check.eq(p.cls, "player_kh2sora"); check.eq(p.max, 100); check.eq(p.hp, 100)
	G.K.Become(p, false); check.eq(p.cls, "job"); check.eq(p.WalkSpeed, 120); check.eq(p.RunSpeed, 220); check.eq(p.max, 300)
	G.spawn(p, "job"); check.eq(p.max, 100); check.eq(p.WalkSpeed, 120, "no Sora: nothing of ours")
	p.max = 150; G.K.Become(p, true); G.K.Become(p, false); check.eq(p.max, 150, "never an old one")
end)

check.run("a speed the server changed while he was Sora stays as it is", function()
	local G = server()
	local p = G.player("job"); own(p)
	G.K.Become(p, true); p.RunSpeed = 90
	G.K.Become(p, false); check.eq(p.RunSpeed, 90); check.eq(p.WalkSpeed, 160)
end)

check.run("plain Sandbox, and a class that is gone: as before", function()
	local G = server()
	local p = G.player()
	G.K.Become(p, true); G.K.Become(p, false); check.eq(p.cls, "player_sandbox"); check.eq(p.WalkSpeed, 200); check.eq(p.RunSpeed, 400); check.eq(p.max, 100)
	p = G.player("job"); G.K.Become(p, true); G.classes.job = nil
	G.K.Become(p, false); check.eq(p.cls, "player_sandbox"); check.eq(#G.errors, 0)
	p = G.player("job"); p.cls = nil -- no class at all
	G.K.Become(p, true); G.K.Become(p, false); check.eq(p.cls, "player_sandbox"); check.eq(#G.errors, 0)
end)

check.run("the health switch and the host's sliders in between: still the server's own maximum at the end", function()
	local G = server()
	local p = G.player("job"); own(p)
	G.K.Become(p, true); G.set("kh2sora_hp_max", 200); check.eq(p.max, 200); G.set("kh2sora_hp_scale", 2); check.eq(p.max, 400)
	G.set("kh2sora_feature_combat", 0); check.eq(p.max, 200); G.set("kh2sora_feature_combat", 1); check.eq(p.max, 400)
	G.K.Become(p, false); check.eq(p.max, 200); check.eq(p.hp, 200)
end)

check.run("in a boss fight: the fight's own maximum is never taken for the server's", function()
	local G = server()
	local p = G.player("job"); own(p)
	G.K.Become(p, true); p.kh2sora_bosshp, p.max, p.hp = true, 525, 525
	G.K.Become(p, false); G.K.Become(p, true); G.K.Become(p, false)
	check.eq(p.kh2sora_plainmax, 200, "what the fight puts back (sv_boss.lua hpBack)")
end)

-- review of the five fixes: the kept maximum was an old one, the fight's, or none
check.run("another addon changes his class while he is Sora: nothing old is given back later, with a new life or without", function()
	for _, life in ipairs({ true, false }) do
		local G = server()
		G.cvs.kh2sora_hp_max = 500
		local p = G.player("job"); own(p)
		G.K.Become(p, true); check.eq(p.max, 500); p.hp = 250
		G.other(p, "player_sandbox")
		check.eq(p.max, 200, "Sora's maximum goes with him"); check.eq(p.hp, 100); check.eq(p.kh2sora_hp, nil); check.eq(p.kh2sora_plainmax, nil); check.eq(p.kh2sora_own, nil)
		if life then p.alive = false; G.spawn(p, "player_sandbox", function() p.max, p.hp = 150, 150 end) else p.max, p.hp = 150, 150 end
		G.K.Become(p, true); check.eq(p.max, 500); G.K.Become(p, false)
		check.eq(p.max, 150); check.eq(p.hp, 150); check.eq(p.cls, "player_sandbox"); check.eq(p.WalkSpeed, 200)
	end
end)

check.run("kh2sora_feature_combat off and on in a boss fight: the fight's maximum stays the fight's, the server's comes back", function()
	local G = server()
	local p = G.player("job"); own(p)
	G.K.Become(p, true)
	local over = G.fight(p, 525); check.eq(p.max, 525); p.hp = 105
	G.set("kh2sora_feature_combat", 0); G.set("kh2sora_feature_combat", 1); check.eq(p.max, 525); check.eq(p.hp, 105, "no heal either")
	over(); check.eq(p.max, 100); check.eq(p.hp, 20)
	G.K.Become(p, false); check.eq(p.max, 200); check.eq(p.hp, 40)
end)

check.run("a fighter who gets Sora's health only in the fight: his own comes back, however he leaves", function()
	for _, how in ipairs({ "after", "in the fight" }) do
		local G = server()
		G.cvs.kh2sora_feature_combat = 0
		local p = G.player("job"); own(p)
		G.K.Become(p, true); check.eq(p.max, 200)
		local over = G.fight(p, 525); G.set("kh2sora_feature_combat", 1)
		if how == "after" then over(); check.eq(p.max, 100); G.K.Become(p, false) else G.K.Become(p, false); over() end
		check.eq(p.max, 200, how); check.eq(p.hp, 200); check.eq(p.cls, "job")
	end
	local G = server() -- none kept at all: 100, no error
	local p = G.player("job"); G.K.Become(p, true); p.kh2sora_plainmax = nil
	G.K.Become(p, false); check.eq(p.max, 100); check.eq(p.cls, "job")
end)

check.run("his class is changed in a boss fight: the server's maximum comes back after it", function()
	local G = server()
	local p = G.player("job"); own(p)
	G.K.Become(p, true); local over = G.fight(p, 525)
	G.other(p, "player_sandbox"); over(); check.eq(p.max, 200)
	p.max, p.hp = 150, 150; G.K.Become(p, true); G.K.Become(p, false); check.eq(p.max, 150)
end)

check.run("another addon had set Sora's class itself: off does not leave him Sora", function()
	local G = server()
	local p = G.player("player_kh2sora")
	G.K.Become(p, true); G.K.Become(p, false); check.eq(p.cls, "player_sandbox"); check.eq(p.max, 100)
end)
check.run("a command that did nothing: from a player one line a second, from the console each", function()
	local logs, now = {}, 10
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/sh_player_class.lua", "rb")) local src = f:read("*a"):gsub("\r", "") f:close()
	local body = assert(src:match("(function KH2Sora%.AskLog.-\nend)\n"))
	local env = { KH2Sora = { Log = function(l) logs[#logs + 1] = l end }, IsValid = function(p) return p ~= nil end, CurTime = function() return now end }
	setfenv(assert(loadstring(body)), env)()
	local a, b = {}, {}
	for _ = 1, 50 do env.KH2Sora.AskLog(a, "x") end check.eq(#logs, 1) env.KH2Sora.AskLog(b, "x") check.eq(#logs, 2, "each for himself")
	now = 11 env.KH2Sora.AskLog(a, "x") check.eq(#logs, 3) env.KH2Sora.AskLog(nil, "x") env.KH2Sora.AskLog(nil, "x") check.eq(#logs, 5)
end)
