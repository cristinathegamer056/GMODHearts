-- KH2's items, shared part (items plan task 3; rules: core/items.lua; server: sv_items.lua; client: cl_items.lua).
-- With kh2sora_feature_items 0 nothing here does anything: no latch, no input.item, no log (= exactly main).
--
-- A use = press 231..238 (slot 1..8) in the command's impulse, sent in some commands and counted once (core/presshold.lua,
-- sh_move.lua magicInput: press = 0 for the repeats). sh_move.lua's Move hook calls KH2Sora.ItemInput in both realms
-- before its Loco steps: the press waits in four Bool NetworkVars (ItemL1..4, the slot in binary) for the tick that runs a
-- step, then goes through Items.gate. Let through = input.item, Loco starts A110. Refused = nothing starts. The SERVER's answer counts (its own
-- counts); the client asks the same question of the networked values to predict the motion. So a forged
-- or repeated impulse starts no motion and takes nothing.
--   KH2Sora.ItemsOn() -> bool
--   KH2Sora.ItemSlots(ply) -> core/items.lua's st | nil (server: his own; client: NW2 kh2sora_items)
--   KH2Sora.ItemCtx(ply, grounded, busy, form) -> Items.gate's ctx
--   KH2Sora.ItemMP(ply) -> on, mp, max, charging   (magic1 work's pool when that is there and on; else off)
--   KH2Sora.ItemFriends(ply) -> { ent, .. }: who a Mega item heals besides himself: living players he may not hit (no kh2sora_pvp)
--     and NPCs that like him; in a duel nobody, and nobody in one (user 2026-12-15: duels stay separate; asked when the heal
--     comes), at any distance (EXE: the 4 party slots, no distance test; who counts as the
--     party is ours). KH2 also stands knocked out friends up (EXE); here the dead respawn, so they are left out
--   KH2Sora.ItemInput(ply, s, press, n) -> slot for the tick's first step | nil
KH2Sora = KH2Sora or {}

local Items = include("kh2sora/core/items.lua")
local Forms = include("kh2sora/core/forms.lua")
assert(Items and Forms, "kh2sora: a core file of sh_items.lua did not load")

local CV = { On = GetConVar("kh2sora_feature_items"), Pvp = GetConVar("kh2sora_pvp") }

function KH2Sora.ItemsOn()
	return CV.On ~= nil and CV.On:GetBool()
end

local cache = setmetatable({}, { __mode = "k" }) -- client: ply -> { str, st }
function KH2Sora.ItemSlots(ply)
	if SERVER then return ply.kh2sora_items end
	local str = ply:GetNW2String("kh2sora_items", "")
	local c = cache[ply]
	if not c or c[1] ~= str then
		c = { str, Items.decode_state(str) }
		cache[ply] = c
	end
	return c[2]
end

function KH2Sora.ItemMP(ply)
	if SERVER then
		local m = KH2Sora.MPOn and KH2Sora.MPOn() and KH2Sora.MPOf(ply) or nil
		if not m then return false, 0, 0, false end
		return true, m.mp, m.max, m.charge > 0
	end
	local max = ply:GetNW2Int("kh2sora_mpmax", 0)
	return max > 0, ply:GetNW2Int("kh2sora_mp", 0), max, ply:GetNW2Float("kh2sora_mpcharge", 0) > 0
end

-- in a duel = there is one he may hit by sh_duel.lua's own question (a hit asks the same)
local function fights(ply)
	return KH2Sora.DuelOpp ~= nil and KH2Sora.DuelCanHit(ply, KH2Sora.DuelOpp(ply))
end

local function friendly(ply, e)
	if e == ply or not IsValid(e) then return false end
	if e:IsPlayer() then
		local foe = CV.Pvp and CV.Pvp:GetBool() and not (KH2Sora.BossFriends and KH2Sora.BossFriends(ply, e)) -- (D-BOSS-93)
		return e:Alive() and not foe and not fights(e)
	end
	return e:IsNPC() and e:Health() > 0 and KH2Sora.IsFriendly(ply, e)
end

function KH2Sora.ItemFriends(ply)
	local out = {}
	if fights(ply) then return out end
	for _, e in ipairs(ents.GetAll()) do
		if friendly(ply, e) then out[#out + 1] = e end
	end
	return out
end

local ctx = {}
function KH2Sora.ItemCtx(ply, grounded, busy, form)
	ctx.on, ctx.alive, ctx.grounded = KH2Sora.ItemsOn(), ply:Alive(), grounded
	ctx.busy = busy or (KH2Sora.ItemTooSoon ~= nil and KH2Sora.ItemTooSoon(ply)) -- (sv_items.lua: the server's own clock)
	ctx.anti = Forms.name(form or 0) == "anti"
	ctx.mp_on = KH2Sora.ItemMP(ply)
	return ctx
end

local function latched(ply)
	return Items.unlatch(ply:GetItemL1(), ply:GetItemL2(), ply:GetItemL3(), ply:GetItemL4())
end

-- (the server's kh2sora_dbg_item_as too)
function KH2Sora.ItemLatch(ply, slot)
	local a, b, c, d = Items.latch(slot)
	ply:SetItemL1(a) ply:SetItemL2(b) ply:SetItemL3(c) ply:SetItemL4(d)
end

-- the engine moves him (noclip, water, a vehicle, dead): a waiting press is dropped, not kept for later
function KH2Sora.ItemDrop(ply)
	if latched(ply) ~= 0 then KH2Sora.ItemLatch(ply, 0) end
end

function KH2Sora.ItemInput(ply, s, press, n)
	local old = latched(ply)
	local slot = KH2Sora.ItemsOn() and (Items.slot_of(press) or old) or 0
	local keep = n > 0 and 0 or slot
	if keep ~= old then KH2Sora.ItemLatch(ply, keep) end
	if slot == 0 or n <= 0 then return nil end
	local st = KH2Sora.ItemSlots(ply)
	local grounded, busy = KH2Sora.ItemState(s)
	local item, why = Items.gate(st, slot, KH2Sora.ItemCtx(ply, grounded, busy, s.form))
	if item then return slot end
	if SERVER and KH2Sora.ItemRefused then KH2Sora.ItemRefused(ply, slot, why) end
	return nil
end
