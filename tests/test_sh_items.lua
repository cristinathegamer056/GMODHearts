-- sh_items.lua + the Move hook (items plan task 3): the press's way into the Loco, in both realms.
local check = require("lib.check")
local H = require("lib.items_harness")
local ST = "1:1,3:1,1:0,0:0,4:1,5:1,0:0,2:1"

for _, side in ipairs({ "server", "client" }) do
	local server = side == "server"
	local function realm(o) o = o or {} o.server = server o.state = o.state or ST return H.realm(o) end

	check.run("item press " .. side, function()
		local r = realm(); r:run(5)
		local st = r:use(1, 8)
		local n, s = H.find(st, "item_start")
		check.eq(n, 1); check.eq(s.ev.item_start, 1); check.eq(r.ply:GetItemL1(), false, "the latch is used up")
		st = r:run(120); check.eq(H.find(st, "item_start"), 0); check.eq(r:cmd()[1] == nil or r.steps[1].mode, r.steps[1] and "idle" or true)
	end)
	check.run("press waits for a step " .. side, function() -- a tick with no step keeps it
		local r = realm({ tick = 0.005 }); r:run(20)
		while #r:cmd() > 0 do end
		local st = r:cmd({ imp = 238 }) -- slot 8
		if #st == 0 then check.eq(r.ply:GetItemL4(), true, "kept") end
		for _ = 1, 12 do for _, s in ipairs(r:cmd()) do st[#st + 1] = s end end
		local n, s = H.find(st, "item_start"); check.eq(n, 1); check.eq(s.ev.item_start, 8)
	end)
	check.run("refused " .. side, function()
		for _, c in ipairs({ { slot = 4, hp = 50 }, { slot = 3, hp = 50 }, { slot = 2, hp = 50 }, { slot = 1, hp = 50, cv = { kh2sora_feature_items = 0 } } }) do
			local r = realm({ hp = c.hp, cvars = c.cv }); r:run(5)
			local st = r:use(c.slot, 8)
			check.eq(H.find(st, "item_start"), 0, "slot " .. c.slot); check.eq(r.ply:GetItemL1() or r.ply:GetItemL2() or r.ply:GetItemL3(), false)
			for _, s in ipairs(st) do check.eq(s.input.item, nil) end
		end
	end)
	check.run("feature off leaves nothing " .. side, function()
		local r = realm({ cvars = { kh2sora_feature_items = 0 } }); r:run(5); r:use(1, 8)
		for i = 1, 4 do check.eq(r.ply.nv["ItemL" .. i], nil, "not written") end
		check.eq(r:logged("ITEM"), 0)
	end)
	check.run("busy: a second press in the motion " .. side, function()
		local r = realm(); r:run(5); r:use(1, 6)
		check.eq(H.find(r:use(8, 6), "item_start"), 0)
	end)
	check.run("water drops a waiting press " .. side, function()
		local r = realm(); r:run(5)
		r.env.KH2Sora.ItemLatch(r.ply, 5); r.ply.WaterLevel = function() return 3 end; r:cmd()
		check.eq(r.ply:GetItemL1(), false); check.eq(r.ply:GetItemL3(), false)
	end)
	check.run("full HP: usable, as KH2 " .. side, function()
		for _, slot in ipairs({ 1, 6 }) do
			local r = realm({ hp = 100 }); r:run(5); check.eq(H.find(r:use(slot, 6), "item_start"), 1, "slot " .. slot)
		end
	end)
	check.run("friends of a Mega item " .. side, function() -- EXE: the party slots, no distance
		local r = realm(); local b, c = r:player("b"), r:player("c"); b.pos = H.Vector(50000, 0, 0); c.alive = false
		local f = r.env.KH2Sora.ItemFriends(r.ply); check.eq(#f, 1); check.eq(f[1], b, "far, not the dead one, not himself")
		r = realm({ cvars = { kh2sora_pvp = 1 } }); r:player("b"); check.eq(#r.env.KH2Sora.ItemFriends(r.ply), 0, "pvp: no friend")
		local d = r:player("d"); r.env.KH2Sora.BossFriends = function(x, y) return x == r.ply and y == d end
		f = r.env.KH2Sora.ItemFriends(r.ply); check.eq(#f, 1, "pvp in a boss fight: the friends of it (D-BOSS-93)"); check.eq(f[1], d)
	end)
	check.run("a duel keeps its two fighters apart " .. side, function() -- the client knows it by NW2 kh2sora_duel_opp, the server by its table
		local r = realm({ cvars = { kh2sora_feature_duel = 1, kh2sora_feature_combat = 1 } }); local b, c = r:player("b"), r:player("c")
		r.env.NULL = nil; r.env.include("kh2sora/sh_duel.lua")
		local K, opp = r.env.KH2Sora, {}
		for _, p in ipairs(r.all) do p.GetNW2Entity = function(s) return opp[s] end end
		local function pair(x, y)
			opp = { [x] = y, [y] = x }
			local st = K.DuelTable(); if st then st.pair = { [x] = y, [y] = x } end
		end
		pair(b, c); check.eq(#K.ItemFriends(r.ply), 0, "he looks on")
		pair(r.ply, b); check.eq(#K.ItemFriends(r.ply), 0, "he fights"); local f = K.ItemFriends(c); check.eq(#f, 0, "c looks on")
		opp = {}; if K.DuelTable() then K.DuelTable().pair = {} end; check.eq(#K.ItemFriends(r.ply), 2, "over")
	end)
	check.run("magic's MP " .. side, function()
		local r = realm({ hp = 100 }); r:run(5)
		r.ply.nw2.kh2sora_mpmax, r.ply.nw2.kh2sora_mp = 100, 20
		r.env.KH2Sora.MPOn = function() return true end
		r.env.KH2Sora.MPOf = function() return { mp = 20, max = 100, charge = 0 } end
		check.eq(H.find(r:use(2, 6), "item_start"), 1, "Ether")
	end)
end
