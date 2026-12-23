-- KH2's items on the server (items plan task 4; rules: core/items.lua; the press's way here: sh_items.lua). This file owns every
-- player's slots and counts, KH2's item task, the heals and the kept loadout; a client only sends an impulse and a list of ids.
-- kh2sora_feature_items 0 = nothing written, handled or logged (= exactly main).
--   ply.kh2sora_items = st (core/items.lua), published as NW2String kh2sora_items "id:left,.." ("" = none). Filled once a life:
--     at the spawn as Sora, else the first time he becomes Sora (or the feature comes on) in that life; become 0 / 1 and the
--     feature off / on are no refill.
--   ply.kh2sora_items_list = his loadout (net kh2sora_items, client -> server: one String of at most LIST_MAX bytes, RATE_MAX a second), used at
--     the next fill (project decision). Only his FIRST list after joining fills at once, while nothing is used: it may come after he
--     became Sora, and is what he saved last time.
--   A use: Loco's ev.item_start -> a task. Its "use" comes from the Loco steps (ItemStep: A110 reached trigger 6), so a lag spike's many
--     commands in one tick use it as his own screen did; "heal" comes itemDelay GFR later on the server's clock (the Tick hook), whatever he
--     does then: hit, become 0 or a debug reset (death: "fx"; a respawn or the feature off ends it). Out of the motion before the use (a
--     hit, water, a reset ..): no use, the item is kept.
--     Each use takes Items.free_from GFR of server time; late commands may be SLACK s ahead of it (KH2Sora.ItemTooSoon): a client that
--     sends its commands faster gains nothing but that.
--   net kh2sora_itemfx (server -> PVS): Entity, UInt(3) element (0 = the use, 1..4 = the heal: cl_fx.lua, cl_sound.lua)
--   KH2Sora.ItemsReset(ply, reason) (KH2Sora.Reset) / ItemStep(ply, s) (the Move hook) / ItemRefused(ply, slot, why) / ItemTooSoon(ply)
-- Logs (kh2sora_debug_items 1; ply = EntIndex, also of a healed friend, NPCs too):
--   kh2sora: ITEM use ply=%d item=%d slot=%d left=%d     kh2sora: ITEM heal ply=%d item=%d hp=%d max=%d add=%d boost=%d   (hp before, add = KH2's amount)
--   kh2sora: ITEM mp ply=%d item=%d add=%d mp=%d charge=%d (after it) | ITEM cancel ply=%d slot=%d | ITEM fill ply=%d why=%s slots=%s | ITEM list ply=%d slots=%s now=%d
--   kh2sora: ITEM refused ply=%d slot=%d why=%s (at most one a second and player)
if not SERVER then return end
KH2Sora = KH2Sora or {}

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local Items = include("kh2sora/core/items.lua")
local Forms = include("kh2sora/core/forms.lua")
local Params = include("kh2sora/core/params.lua")
assert(Items and Forms and Params, "kh2sora: a core file of sv_items.lua did not load")

util.AddNetworkString("kh2sora_items")
util.AddNetworkString("kh2sora_itemfx")

local LIST_MAX = 64 -- bytes (ours)
local RATE_MAX = 2  -- lists a second (ours)
local SLACK = 0.4   -- s (ours): a lag spike's commands come in one tick, 24 of them at most = 0.36 s (sv_maxusrcmdprocessticks, default "24": GMod's win64 server.dll rva 0x441E1)

local cvUses, cvDebug = GetConVar("kh2sora_item_uses"), GetConVar("kh2sora_debug_items")

local function log(...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(...) end
end

local function publish(ply)
	local st = ply.kh2sora_items
	local str = st and KH2Sora.ItemsOn() and Items.encode_state(st) or ""
	if ply:GetNW2String("kh2sora_items", "") ~= str then ply:SetNW2String("kh2sora_items", str) end
end

local function fill(ply, why)
	ply.kh2sora_items = Items.fill(ply.kh2sora_items_list or Items.decode(Items.DEFAULT), cvUses and cvUses:GetInt() or 1)
	ply.kh2sora_items_used, ply.kh2sora_items_tasks = nil, nil
	publish(ply)
	log("ITEM fill ply=%d why=%s slots=%s", ply:EntIndex(), why, Items.encode_state(ply.kh2sora_items))
end

hook.Add("PlayerSpawn", "kh2sora_items", function(ply) -- a new life (before the gamemode makes him Sora again)
	ply.kh2sora_items, ply.kh2sora_items_tasks, ply.kh2sora_items_used = nil, nil, nil
	if KH2Sora.ItemsOn() then publish(ply) end
end)

-- he left A110 without another Loco step: what is not spent yet is kept in its slot, what is spent still heals
local function dropUnspent(ply)
	local tasks = ply.kh2sora_items_tasks
	for i = tasks and #tasks or 0, 1, -1 do
		if not tasks[i].used then
			log("ITEM cancel ply=%d slot=%d", ply:EntIndex(), tasks[i].slot)
			table.remove(tasks, i)
		end
	end
end

function KH2Sora.ItemsReset(ply, reason)
	if not KH2Sora.ItemsOn() then return end
	if reason == "death" then return end -- a spent item's effect still comes (Items.task_wait "fx")
	dropUnspent(ply)
	if (reason == "on" or reason == "spawn") and not ply.kh2sora_items and ply:Alive() then fill(ply, reason) end
end

cvars.AddChangeCallback("kh2sora_feature_items", function()
	for _, ply in ipairs(player.GetAll()) do
		ply.kh2sora_items_tasks = nil
		if KH2Sora.ItemsOn() and not ply.kh2sora_items and KH2Sora.IsSora(ply) and ply:Alive() then fill(ply, "feature") end
		publish(ply)
	end
end, "kh2sora_items")

net.Receive("kh2sora_items", function(len, ply)
	if not IsValid(ply) or not KH2Sora.ItemsOn() or len > (LIST_MAX + 1) * 8 + NetEnd.BITS then return end
	local now, r = CurTime(), ply.kh2sora_items_rate
	if not r or now - r.t0 >= 1 then
		r = { t0 = now, n = 0 }
		ply.kh2sora_items_rate = r
	end
	r.n = r.n + 1
	if r.n > RATE_MAX then return end
	local first = ply.kh2sora_items_list == nil
	ply.kh2sora_items_list = Items.decode(net.ReadString())
	local at_once = first and ply.kh2sora_items ~= nil and not ply.kh2sora_items_used and not ply.kh2sora_items_tasks
	log("ITEM list ply=%d slots=%s now=%d", ply:EntIndex(), Items.encode(ply.kh2sora_items_list), at_once and 1 or 0)
	if at_once then fill(ply, "list") end
end)

function KH2Sora.ItemRefused(ply, slot, why)
	local now = CurTime()
	if ply.kh2sora_items_rt and now - ply.kh2sora_items_rt < 1 then return end
	ply.kh2sora_items_rt = now
	log("ITEM refused ply=%d slot=%d why=%s", ply:EntIndex(), slot, why)
end

function KH2Sora.ItemTooSoon(ply)
	return CurTime() + SLACK < (ply.kh2sora_items_next or 0)
end

local function fx(ent, el)
	net.Start("kh2sora_itemfx")
	net.WriteEntity(ent)
	net.WriteUInt(el, 3)
	NetEnd.pvs(ent:WorldSpaceCenter())
end

-- one target of an item: hp / mp by his own max, the user's Item Boost
local function heal(ent, item, copies)
	local r = Items.ROWS[item]
	if r.hp then
		local hp, max = ent:Health(), ent:GetMaxHealth()
		local add = Items.amount(max, r.value, copies)
		ent:SetHealth(Items.heal(hp, max, add))
		log("ITEM heal ply=%d item=%d hp=%d max=%d add=%d boost=%d", ent:EntIndex(), item, hp, max, add,
			100 + Params.itemUp.value * math.max(0, math.min(Items.BOOST_MAX, copies)))
	end
	local m = r.mp and ent:IsPlayer() and KH2Sora.MPOn and KH2Sora.MPOn() and KH2Sora.MPOf(ent) or nil
	if m then
		local add = Items.amount(m.max, r.value, copies)
		local what, n = Items.mp(m.mp, m.max, m.charge, add)
		if what == "charge" then
			m.charge = n -- sv_mp.lua's next tick publishes it
		elseif what == "fill" then
			KH2Sora.MPFill(ent, "item")
		else
			KH2Sora.MPSet(ent, n)
		end
		log("ITEM mp ply=%d item=%d add=%d mp=%d charge=%d", ent:EntIndex(), item, add, m.mp, math.floor(m.charge))
	end
	fx(ent, r.el)
end

local function spend(ply, t)
	local st = ply.kh2sora_items
	if not st or (st.left[t.slot] or 0) <= 0 then -- two tasks on one last use: the second one is void
		t.done = true
		return
	end
	st.left[t.slot] = st.left[t.slot] - 1
	ply.kh2sora_items_used = true
	publish(ply)
	log("ITEM use ply=%d item=%d slot=%d left=%d", ply:EntIndex(), t.item, t.slot, st.left[t.slot])
	fx(ply, 0)
end

function KH2Sora.ItemStep(ply, s)
	local why = s.ev.item_refused
	if why then KH2Sora.ItemRefused(ply, 0, why) end
	local tasks = ply.kh2sora_items_tasks
	for i = 1, tasks and #tasks or 0 do
		local t = tasks[i]
		local what = Items.task_motion(t, s.mode == "item" and s.mseq == t.mseq, s.gfr)
		if what == "use" then
			spend(ply, t)
		elseif what == "cancel" then
			log("ITEM cancel ply=%d slot=%d", ply:EntIndex(), t.slot)
		end
	end
	local slot, st = s.ev.item_start, ply.kh2sora_items
	if not slot or not st then return end
	local t = Items.task_new(slot, st.item[slot], Forms.name(s.form or 0))
	t.mseq = s.mseq
	ply.kh2sora_items_next = math.max(ply.kh2sora_items_next or 0, CurTime()) + Items.free_from(Forms.name(s.form or 0)) / 60
	ply.kh2sora_items_tasks = tasks or {}
	table.insert(ply.kh2sora_items_tasks, t)
end

local function wait(ply, t, gfr)
	local what = Items.task_wait(t, gfr, not ply:Alive())
	if what == "heal" then
		local set = KH2Sora.AbilSet(ply)
		local copies = set and set.itemboost or 0
		local friends = Items.ROWS[t.item].mega and KH2Sora.ItemFriends(ply) or {}
		heal(ply, t.item, copies)
		for _, e in ipairs(friends) do heal(e, t.item, copies) end
	elseif what == "fx" then
		fx(ply, Items.ROWS[t.item].el)
	elseif what == "cancel" then
		log("ITEM cancel ply=%d slot=%d", ply:EntIndex(), t.slot)
	end
end

hook.Add("Tick", "kh2sora_items", function()
	if not KH2Sora.ItemsOn() then return end
	local gfr = engine.TickInterval() * 60 -- KH2 runs 60 GFR a second (core/clock.lua)
	for _, ply in ipairs(player.GetAll()) do
		local tasks = ply.kh2sora_items_tasks
		if tasks then
			if ply:Alive() and (not KH2Sora.IsSora(ply) or KH2Sora.EngineMoves(ply)) then dropUnspent(ply) end
			for i = #tasks, 1, -1 do
				wait(ply, tasks[i], gfr)
				if tasks[i].done then table.remove(tasks, i) end
			end
			if #tasks == 0 then ply.kh2sora_items_tasks = nil end
		end
	end
end)
