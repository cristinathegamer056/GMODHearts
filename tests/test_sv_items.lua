-- sv_items.lua (items plan task 4): slots, refill, the item task, heals, the loadout net. The real files under stubs.
local check = require("lib.check")
local H = require("lib.items_harness")
local Items = H.Items

local function realm(o)
	o = o or {}
	o.server = true
	local r = H.realm(o)
	r.K = r.env.KH2Sora
	if o.list then r.ply.kh2sora_items_list = Items.decode(o.list) end
	r.hooks["PlayerSpawn/kh2sora_items"](r.ply)
	r.K.ItemsReset(r.ply, "spawn")
	r:run(4)
	return r
end
local function send(r, p, str, len) r.msg = str r.recv.kh2sora_items(len or (#str + 1) * 8 + 32, p) end -- (+ the spare bits: core/netend.lua)
local FRAMES = math.ceil(55 / (0.015 * 60)) -- commands of a whole item task

check.run("default slots and refill", function()
	local r = realm()
	check.eq(r.ply.nw2.kh2sora_items, "1:1,1:1,1:1,0:0,0:0,0:0,0:0,0:0")
	r = realm({ list = "2,7", cvars = { kh2sora_item_uses = 3 } })
	check.eq(r.ply.nw2.kh2sora_items:sub(1, 11), "2:3,7:3,0:0")
end)
check.run("use and heal", function()
	local r = realm({ hp = 10 })
	local st = r:use(1, 12); check.eq(H.find(st, "item_start"), 1)
	check.eq(r:logged("ITEM use"), 0, "GFR ~11: not yet")
	r:run(9); local n, l = r:logged("ITEM use"); check.eq(n, 1); check.eq(l, "ITEM use ply=1 item=1 slot=1 left=0")
	check.eq(r.ply.health, 10); check.eq(r.ply.nw2.kh2sora_items:sub(1, 7), "1:0,1:1")
	r:run(FRAMES); n, l = r:logged("ITEM heal"); check.eq(n, 1); check.eq(l, "ITEM heal ply=1 item=1 hp=10 max=100 add=40 boost=100")
	check.eq(r.ply.health, 50)
	check.eq(#r.sent, 2); check.eq(r.sent[1].name, "kh2sora_itemfx"); check.eq(r.sent[1][2], 0); check.eq(r.sent[2][2], 1)
	check.eq(r.sent[2].pvs ~= nil, true); check.eq(r.sent[2][1], r.ply)
end)
check.run("boost", function()
	local r = realm({ hp = 10 }); r.K.AbilSet = function() return { itemboost = 1 } end
	r:use(1, FRAMES); local _, l = r:logged("ITEM heal"); check.eq(l, "ITEM heal ply=1 item=1 hp=10 max=100 add=60 boost=150")
end)
check.run("uses up", function()
	local r = realm({ hp = 10, list = "1" })
	r:use(1, 70); local st = r:use(1, 70); check.eq(H.find(st, "item_start"), 0)
	local n, l = r:logged("ITEM refused"); check.eq(n, 1); check.eq(l, "ITEM refused ply=1 slot=1 why=empty"); check.eq(r.ply.health, 50)
end)
check.run("hit before 18 keeps the item, after it the heal comes", function()
	local r = realm({ hp = 10 }); r:use(1, 10)
	r.ply:SetMode(1); r:run(FRAMES)
	check.eq(r:logged("ITEM use"), 0); check.eq(r:logged("ITEM heal"), 0); check.eq(r.ply.kh2sora_items.left[1], 1)
	r = realm({ hp = 10 }); r:use(1, 25); check.eq(r:logged("ITEM use"), 1)
	r.ply:SetMode(1); r:run(FRAMES); check.eq(r:logged("ITEM heal"), 1)
end)
check.run("water before 18 cancels", function()
	local r = realm({ hp = 10 }); r:use(1, 10); r.ply.WaterLevel = function() return 3 end; r:run(FRAMES)
	check.eq(r:logged("ITEM use"), 0); check.eq(r.ply.health, 10)
end)
check.run("death in between: effect, no heal; a respawn drops it", function()
	local r = realm({ hp = 10 }); r:use(1, 25); r.ply.alive, r.ply.health = false, 0; r:run(FRAMES)
	check.eq(r:logged("ITEM heal"), 0); check.eq(r.ply.health, 0); check.eq(#r.sent, 2)
	r = realm({ hp = 10 }); r:use(1, 25); r.ply.alive = false; r.hooks["PlayerSpawn/kh2sora_items"](r.ply); r.ply.alive = true
	r.K.ItemsReset(r.ply, "spawn"); r:run(FRAMES)
	check.eq(r:logged("ITEM heal"), 0); check.eq(#r.sent, 1); check.eq(r.ply.kh2sora_items.left[1], 1, "refilled")
end)
check.run("become 0 / 1 is no refill", function()
	local r = realm({ hp = 10 }); r:use(1, FRAMES); check.eq(r.ply.kh2sora_items.left[1], 0)
	r.K.ItemsReset(r.ply, "off"); r.K.ItemsReset(r.ply, "on"); check.eq(r.ply.kh2sora_items.left[1], 0)
	r.K.ItemsReset(r.ply, "death"); check.eq(r.ply.kh2sora_items.left[1], 0)
end)
check.run("full HP: used up, nothing gained", function() -- EXE
	local r = realm({ hp = 100 }); r:use(1, FRAMES); check.eq(r.ply.kh2sora_items.left[1], 0); check.eq(r.ply.health, 100)
	local n, l = r:logged("ITEM heal"); check.eq(n, 1); check.eq(l, "ITEM heal ply=1 item=1 hp=100 max=100 add=40 boost=100")
end)
check.run("a lag spike: K commands in one server tick", function() -- review h4: 22 gave the motion, a cancel and no heal
	local WALK = { f = 10000, fwd = 10000, forward = 10000, sx = 0, sy = 1 } -- the stick: he leaves A110 at its free frame
	for _, before in ipairs({ 0, 1, 15 }) do
		for _, k in ipairs({ 0, 15, 20, 22, 25, 30, 60 }) do
			local r, what = realm({ hp = 10 }), "before " .. before .. " burst " .. k
			r:cmd({ imp = 231 })
			for _ = 1, before do r:frame(); r:cmd(WALK) end
			for _ = 1, k do r:cmd(WALK) end
			r:run(90, WALK)
			check.eq(r:logged("ITEM use"), 1, what); check.eq(r:logged("ITEM cancel"), 0, what); check.eq(r:logged("ITEM heal"), 1, what)
			check.eq(r.ply.health, 50, what)
		end
	end
end)
check.run("no commands at all: the item waits for the motion", function()
	local r = realm({ hp = 10 }); r:use(1, 8); for _ = 1, 100 do r:frame() end
	check.eq(r:logged("ITEM use"), 0); check.eq(r:logged("ITEM cancel"), 0); r:run(FRAMES); check.eq(r:logged("ITEM heal"), 1)
end)
check.run("a spent item's heal survives become 0 and the resets", function()
	for _, why in ipairs({ "off", "tp", "setpos", "live", "on" }) do
		local r = realm({ hp = 10 }); r:use(1, 25); check.eq(r:logged("ITEM use"), 1)
		r.K.ItemsReset(r.ply, why); if why == "off" then r.ply.sora = false end
		r:run(FRAMES); check.eq(r:logged("ITEM heal"), 1, why); check.eq(r.ply.health, 50, why)
		r = realm({ hp = 10 }); r:use(1, 10); r.K.ItemsReset(r.ply, why); if why == "off" then r.ply.sora = false end
		r:run(FRAMES); check.eq(r:logged("ITEM use"), 0, why); check.eq(r.ply.kh2sora_items.left[1], 1, why .. ": before the use, kept")
	end
	local r = realm({ hp = 10 }); r:use(1, 25); r:set("kh2sora_feature_items", 0); r:set("kh2sora_feature_items", 1); r:run(FRAMES)
	check.eq(r:logged("ITEM heal"), 0, "feature 0 = main at once")
end)
check.run("two items in a row after a spike", function() -- the honest client's clock: start at 0 and at GFR 40, the first 20 commands late
	local r = realm({ hp = 10 }); local st = {}
	r:cmd({ imp = 231 }); for _ = 1, 20 do r:cmd() end
	r:run(25); for _, s in ipairs(r:use(2, FRAMES + 5)) do st[#st + 1] = s end
	check.eq(H.find(st, "item_start"), 1); check.eq(r:logged("ITEM heal"), 2)
end)
check.run("two items in a row", function() -- the second may start at GFR 36, before the first one's heal at 48
	local r = realm({ hp = 10 }); r:use(1, 44); r:use(2, FRAMES + 5)
	check.eq(r:logged("ITEM use"), 2); check.eq(r:logged("ITEM heal"), 2); check.eq(r.ply.health, 90)
end)
check.run("a fast client gains nothing", function() -- 5 commands a tick: his motion is over early, the server's clock is not
	local r = realm({ hp = 10 })
	r:cmd({ imp = 231 }); for _ = 1, 45 do r:cmd() end -- no server tick in between
	r.time = 0.1; r.env.CurTime = function() return 0.1 end
	local st = {}
	for _ = 1, 4 do for _, s in ipairs(r:cmd({ imp = 232 })) do st[#st + 1] = s end end
	check.eq(H.find(st, "item_start"), 0, "too soon"); check.eq(r.ply.health, 10)
end)
check.run("loadout net", function()
	local r = realm()
	send(r, r.ply, "2,3,4"); check.eq(r.ply.nw2.kh2sora_items:sub(1, 11), "2:1,3:1,4:1", "the first list after joining, nothing used yet")
	send(r, r.ply, "7,7,7"); check.eq(r.ply.nw2.kh2sora_items:sub(1, 11), "2:1,3:1,4:1", "later ones wait")
	r.hooks["PlayerSpawn/kh2sora_items"](r.ply); r.K.ItemsReset(r.ply, "spawn")
	check.eq(r.ply.nw2.kh2sora_items:sub(1, 11), "7:1,7:1,7:1")
end)
check.run("the first list after a use waits", function()
	local r = realm({ hp = 10 }); r:use(1, FRAMES); send(r, r.ply, "2,2,2"); check.eq(r.ply.kh2sora_items.item[1], 1)
end)
check.run("loadout net: forged", function()
	local r = realm(); send(r, r.ply, "99,-1,x,1,1,1,1,1,1,1,1,1")
	check.eq(r.ply.nw2.kh2sora_items, "0:0,0:0,0:0,1:1,1:1,1:1,1:1,1:1")
	r = realm(); send(r, r.ply, string.rep("7,", 400)); check.eq(r.ply.kh2sora_items_list, nil, "too long")
	r = realm(); send(r, r.ply, string.rep("7,", 32)); check.eq(r.ply.kh2sora_items_list ~= nil, true, "64 bytes: just not too long (the message's spare bits do not count)")
	r = realm(); send(r, r.ply, string.rep("7,", 32) .. "7"); check.eq(r.ply.kh2sora_items_list, nil, "65")
	r = realm(); for i = 1, 5 do send(r, r.ply, i .. "") end; check.eq(r.ply.kh2sora_items_list[1], 2, "2 a second")
	r = realm(); r:set("kh2sora_feature_items", 0); r.ply.kh2sora_items_list = nil; send(r, r.ply, "2"); check.eq(r.ply.kh2sora_items_list, nil)
end)
check.run("mega", function()
	local r = realm({ hp = 10, list = "5" })
	local near, far = r:player("near"), r:player("far")
	near.health, far.health = 50, 50; near.maxhealth = 200
	far.pos = H.Vector(3000, 0, 0); near.sora = false
	local npc = H.ent({ index = 60 }); npc.health = 20; npc.Health = function(s) return s.health end
	npc.GetMaxHealth = function() return 40 end; npc.SetHealth = function(s, h) s.health = h end
	local bad = H.ent({ index = 61 }); bad.Health, bad.GetMaxHealth, bad.SetHealth = npc.Health, npc.GetMaxHealth, npc.SetHealth; bad.health = 20
	r.near[#r.near + 1], r.near[#r.near + 2] = npc, bad
	r.K.IsFriendly = function(_, e) return e == npc end
	r:use(1, FRAMES)
	check.eq(r.ply.health, 50); check.eq(near.health, 130, "40 percent of his own max"); check.eq(far.health, 90, "no distance (EXE)");
	check.eq(npc.health, 36); check.eq(bad.health, 20); check.eq(r:logged("ITEM heal"), 4)
	check.eq(#r.sent, 5, "use, and one effect each")
end)
-- user 2026-12-15: duels stay separate. The real sh_duel.lua: A (decided, r.ply) and B, C and D may be fighters, E only looks on
local function duels(o)
	o = o or {}
	local r = realm({ hp = 10, list = o.list or "5,5", cvars = { kh2sora_feature_duel = o.duel or 1, kh2sora_feature_combat = 1 } })
	r.env.include("kh2sora/sh_duel.lua")
	local p = { A = r.ply }
	for _, n in ipairs({ "B", "C", "D", "E" }) do p[n] = r:player(n); p[n].health = 10 end
	local st, D = r.K.DuelTable(), require("kh2sora.core.duel")
	local function start(a, b) assert(D.request(st, p[a], p[b], 0)); assert(D.accept(st, p[b], 1) == p[a]) end
	local function hp() return table.concat({ p.A.health, p.B.health, p.C.health, p.D.health, p.E.health }, " ") end
	return r, start, hp, function(a) D.finish(st, p[a], "surrender") end, p
end
check.run("duel: a fighter's Mega item is for himself alone", function()
	local r, start, hp = duels(); start("A", "B")
	local npc = H.ent({ index = 60 }); npc.health = 20; npc.Health = function(s) return s.health end
	npc.GetMaxHealth = function() return 40 end; npc.SetHealth = function(s, h) s.health = h end
	r.near[#r.near + 1] = npc; r.K.IsFriendly = function() return true end
	r:use(1, FRAMES); check.eq(hp(), "50 10 10 10 10", "not the opponent, nobody who looks on"); check.eq(npc.health, 20, "no friendly NPC")
	check.eq(r:logged("ITEM heal"), 1); check.eq(#r.sent, 2, "no effect on the others")
end)
check.run("duel: nobody outside heals the two fighters", function()
	local r, start, hp = duels(); start("B", "C")
	r:use(1, FRAMES); check.eq(hp(), "50 10 10 50 50")
	r, start, hp = duels(); start("B", "C"); start("E", "D")
	r:use(1, FRAMES); check.eq(hp(), "50 10 10 10 10", "two duels side by side")
end)
check.run("duel: two side by side, a fighter's item stays out of both", function()
	local r, start, hp = duels(); start("B", "A"); start("C", "D")
	r:use(1, FRAMES); check.eq(hp(), "50 10 10 10 10", "also as the one who was asked")
end)
check.run("duel: asked when the heal comes, as a hit is", function()
	local r, start, hp, stop = duels(); start("A", "B"); r:use(1, 25); check.eq(r:logged("ITEM use"), 1); check.eq(hp(), "10 10 10 10 10")
	stop("B"); r:run(FRAMES); check.eq(hp(), "50 50 50 50 50", "his duel ended between the use and the heal")
	r, start, hp, stop = duels(); start("B", "C"); r:use(1, 25); stop("C"); r:run(FRAMES); check.eq(hp(), "50 50 50 50 50", "the others' duel ended")
	r, start, hp = duels(); r:use(1, 25); start("A", "B"); r:run(FRAMES); check.eq(hp(), "50 10 10 10 10", "his duel began in between")
	r, start, hp = duels(); r:use(1, 25); start("B", "C"); r:run(FRAMES); check.eq(hp(), "50 10 10 50 50", "the others' began in between")
	local p; r, start, hp, stop, p = duels(); start("A", "B"); r:use(1, 25); p.B.alive, p.B.health = false, 0; stop("B"); r:run(FRAMES)
	check.eq(hp(), "50 0 50 50 50", "the beaten one stays dead")
end)
check.run("duel: an invite, a left player or duels off are no duel", function()
	local r, start, hp, _, p = duels(); require("kh2sora.core.duel").request(r.K.DuelTable(), p.A, p.B, 0)
	r:use(1, FRAMES); check.eq(hp(), "50 50 50 50 50", "only asked")
	r, start, hp = duels({ duel = 0 }); start("A", "B"); r:use(1, FRAMES); check.eq(hp(), "50 50 50 50 50", "kh2sora_feature_duel 0")
	r, start, hp, _, p = duels(); start("A", "B"); p.B.valid = false; table.remove(r.near, 2); r:use(1, FRAMES); check.eq(hp(), "50 10 50 50 50", "the opponent has left")
end)
check.run("duel: every Mega item, and a plain one as ever", function()
	local r, start, hp = duels({ list = "7,1" }); start("A", "B"); r:use(1, 70); check.eq(hp(), "100 10 10 10 10", "Megalixir")
	r, start, hp = duels({ list = "1" }); start("A", "B"); r:use(1, FRAMES); check.eq(hp(), "50 10 10 10 10", "Potion")
end)
check.run("mp", function()
	local r = realm({ hp = 10, list = "3,4" })
	local m = { mp = 20, max = 120, charge = 0 }
	r.K.MPOn = function() return true end; r.K.MPOf = function() return m end
	r.K.MPSet = function(_, n) m.mp = n m.charge = 0 end; r.K.MPFill = function() m.mp, m.charge = m.max, 0 end
	r:use(1, 70); check.eq(m.mp, 120); check.eq(r.ply.health, 10)
	local _, l = r:logged("ITEM mp"); check.eq(l, "ITEM mp ply=1 item=3 add=120 mp=120 charge=0")
	m.mp, m.charge = 0, 2000
	r:use(2, 70); check.near(m.charge, 2000 - 120 * 12, 1e-6, "Elixir: shortens MP Charge"); check.eq(r.ply.health, 100)
end)
check.run("feature off: no slots, no hook work", function()
	local r = realm({ cvars = { kh2sora_feature_items = 0 }, hp = 10 })
	check.eq(r.ply.nw2.kh2sora_items, nil); r:use(1, 60); check.eq(r.ply.health, 10); check.eq(r:logged("ITEM"), 0); check.eq(#r.sent, 0)
	r:set("kh2sora_feature_items", 1); check.eq(r.ply.kh2sora_items.left[1], 1, "switched on in a life: filled once")
	r:use(1, 70); check.eq(r.ply.health, 50)
	r:set("kh2sora_feature_items", 0); check.eq(r.ply.nw2.kh2sora_items, "")
	r:set("kh2sora_feature_items", 1); check.eq(r.ply.kh2sora_items.left[1], 0, "off and on is no refill")
	check.eq(r.ply.nw2.kh2sora_items:sub(1, 3), "1:0")
end)
check.run("refusals are logged once a second", function()
	local r = realm(); for _ = 1, 30 do r:cmd({ imp = 234 }) end
	local n, l = r:logged("ITEM refused"); check.eq(n, 1); check.eq(l, "ITEM refused ply=1 slot=4 why=empty")
end)
