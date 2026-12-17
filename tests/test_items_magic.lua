-- Items and magic together on the real server files (sh_move, sh_items, sv_items, sv_mp): the MP items on the real MP pool, and the two
-- kinds of impulse (231..238 an item, 241..248 a spell) in the same Move hook.
local check = require("lib.check")
local H = require("lib.items_harness")

local function realm(list, hp)
	local r = H.realm({ server = true, hp = hp or 10, cvars = { kh2sora_feature_magic = 1, kh2sora_mp_max = 120, kh2sora_magic_level = 1, kh2sora_feature_combat = 1 } })
	r.K = r.env.KH2Sora
	r.env.include("kh2sora/sv_mp.lua")
	r.ply.kh2sora_items_list = H.Items.decode(list)
	r.hooks["PlayerSpawn/kh2sora_items"](r.ply); r.K.ItemsReset(r.ply, "spawn"); r:run(4)
	return r
end

check.run("items_magic: Ether fills the real pool", function()
	local r = realm("3"); r.K.MPSet(r.ply, 20); check.eq(r.ply.nw2.kh2sora_mp, 20)
	r:use(1, 70); check.eq(r.K.MPOf(r.ply).mp, 120); check.eq(r.ply.nw2.kh2sora_mp, 120, "the HUD's value too"); check.eq(r.ply.health, 10)
end)
check.run("items_magic: Elixir in MP Charge", function()
	local r = realm("4"); r.K.MPSet(r.ply, 20); check.eq(r.K.MPSpend(r.ply, 255, "test"), true, "MP Charge begins")
	local c0 = r.K.MPOf(r.ply).charge; r:use(1, 70); local m = r.K.MPOf(r.ply)
	check.eq(r.ply.health, 100); check.eq(m.charge < c0 - 120 * 12, true, "120 x 12 GFR shorter, and the time gone by")
	check.eq(r.ply.nw2.kh2sora_mpcharge > 0, m.charge > 0, "published"); check.eq(r:logged("ITEM mp"), 1)
end)
check.run("items_magic: a spell's repeated impulse uses no item, an item's no spell", function()
	local r = realm("1,1"); for _ = 1, 12 do r:cmd({ imp = 241 }) r:frame() end
	check.eq(r.ply.kh2sora_items.left[1], 1); check.eq(r.ply.kh2sora_items_tasks, nil)
	r:run(90); r:use(1, 70); check.eq(r.ply.kh2sora_items.left[1], 0); check.eq(r.ply.kh2sora_items.left[2], 1); check.eq(r.K.MPOf(r.ply).mp, 120, "no MP spent")
end)
-- an item press goes out in 12 commands (core/presshold.lua): 231..238 with phase 0, 211..218 with phase 1
check.run("items_magic: an item's 12 commands use it once, also when the first ones are lost, and refuse nothing", function()
	for _, first in ipairs({ 231, 211 }) do
		for lost = 0, 11 do
			local r = realm("1,1")
			for i = 1, 12 do if i > lost then r:cmd({ imp = first }) r:frame() end end
			r:run(70); local left = r.ply.kh2sora_items.left
			check.eq(left[1], 0, "lost " .. lost); check.eq(left[2], 1); check.eq(r:logged("refused"), 0)
		end
	end
end)
check.run("items_magic: with magic off too, and a fresh state in the middle of the 12 commands is no second press", function()
	local r = realm("1,1"); r.cv.kh2sora_feature_magic = 0
	local st = {}
	for i = 1, 12 do if i == 4 then r.ply:SetMode(0) end for _, s in ipairs(r:cmd({ imp = 231 })) do st[#st + 1] = s end r:frame() end
	r:run(70); check.eq((H.find(st, "item_start")), 1); check.eq(r:logged("ITEM refused"), 0)
	check.eq(r.ply:GetKS_cast_latch(), 0, "a command without a press ends it")
end)
check.run("items_magic: a spell's 12 commands, then an item's with none between: the item once (casts: test_sh_move_cast.lua)", function()
	local r = realm("1,1"); local st = {}
	for i = 1, 24 do for _, s in ipairs(r:cmd({ imp = i <= 12 and 241 or 211 })) do st[#st + 1] = s end r:frame() end
	check.eq((H.find(st, "item_start")), 1); check.eq(r:logged("ITEM refused"), 0)
end)
