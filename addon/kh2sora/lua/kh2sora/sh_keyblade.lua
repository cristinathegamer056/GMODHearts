-- Keyblade choice, shared + server glue (keyblades task 7). Rules: core/keyblades.lua; research: docs/research/
-- our notes. kh2sora_feature_keyblades 0 (default) = exactly main: HeldKeyblade is "00" without an NW2
-- read and no gen/keyblades.lua is read.
--   KH2Sora.KbOn() -> bool                     the feature
--   KH2Sora.HeldKeyblade(ply) -> set           "00" .. "r0" (NW2String kh2sora_kb, written by the server only)
--   KH2Sora.HeldAttack(ply) -> Attack          of all the Keyblades he holds now, a form's second one too
--   KH2Sora.HeldRow(ply) -> row                this realm's build's row { set, item, name, str, mag, abil_item, bank }; a build
--     without it = the Kingdom Key's row
--   KH2Sora.HeldMagic(ply [, form]) -> n       the Magic of his Keyblades for a spell: the held one's, in Master and Final the form slot's on
--       top (EXE, as the Strength: Forms.attack); formmagic
--   KH2Sora.HeldSlot(ply [, form]) -> set | nil, clash  the form-slot Keyblade in a two-Keyblade form (its row's kbCvar, through
--     Forms.form_slot); nil in the base form / a one-Keyblade form
--   KH2Sora.HeldAbility(ply [, set]) -> Abil.DEFS name | nil   the Keyblade's built-in ability (nil: GMod has no system for it);
--     read from the hash-checked table: both realms predict with it (KH2Sora.AbilSet)
--   KH2Sora.KbAbilCopies(ply, set_tbl) -> set_tbl'   one more copy for the held Keyblade, one for the slot's while in that
--     form (KH2: on while equipped, no AP; EXE)
--   KH2Sora.HeldWallReach(ply, set) -> KH cm | nil (set nil = the held one; HeldWallReaches(ply) -> { r, l } for a form's two hands)  how far his Keyblade's line reaches at a wall (gen/kbtrail.lua, hash-checked: both
--     realms predict the rebound with it); nil = the Kingdom Key's, as with the feature off
--   The HUD ability screen's contract (keyblades task 9; HUD plan H4 draws it):
--   KH2Sora.KbAbilityRow(ply) -> { set, blade = the Keyblade's name, name = ability key | nil, item = its item id, label = its KH2
--     name (KH2Sora.AbilText(item), which H4 sets from the HUD bake) else the item id as text, fixed = true (never toggled),
--     effect = bool (GMod has a system for it), ap = 0 } | nil with the feature off
--   KH2Sora.KbPickList() -> { { set, name, str, mag, label } } x 24 in KH2's order (label as above); rows this build lacks:
--     Forms.KEYBLADES' name and Attack, the Kingdom Key's Magic. A row is picked with kh2sora_keyblade_pick <set>
--     (kh2sora_keyblade_lock 1: the list is shown greyed, the server refuses)
--   KH2Sora.KbFallback(why, set)               one "KB fallback" line per (why, set)
--   Server: KH2Sora.KbRequest(ply, want, src) -> ok, why   a player's pick (command kh2sora_keyblade_pick <set>, "" = the
--     server's again). why: "ok" | "default" | "off" | "nosora" | "rate" | "lock" | "unknown"; a refusal changes nothing.
--     KH2Sora.KbApply(ply, src)                the held set from ConVars + his pick (become, lock, server set, feature on)
-- A player's pick: kh2sora_keyblade_pick, or his client's archived kh2sora_my_keyblade (userinfo) when it differs from the
-- last one seen; kept on the player entity for the map. A running swing keeps its reach, Attack and wall line (sv_combat.lua and
-- sh_move.lua read them at its start); model, trail and sounds change at once (our notes D-KB-1).
-- Logs: "KB pick ply=%d set=%s src=%s ok=%d why=%s" (set = what he holds after it; refusals at most one a second and player),
--   "KB lock %d set=%s n=%d" (n = Soras whose Keyblade changed), "KB server set=%s n=%d", "KB fallback why=%s set=%s".
KH2Sora = KH2Sora or {}

local Keyblades = include("kh2sora/core/keyblades.lua")
local Forms = include("kh2sora/core/forms.lua")
local Abil = include("kh2sora/core/abil.lua")
assert(Keyblades and Forms and Abil, "kh2sora: sh_keyblade.lua deps failed to load")

local REL = "kh2sora/gen/keyblades.lua"
local NW = "kh2sora_kb"
local cvFeature = GetConVar("kh2sora_feature_keyblades")

local function on() return cvFeature ~= nil and cvFeature:GetBool() end
KH2Sora.KbOn = on

local said = {}
function KH2Sora.KbFallback(why, set)
	local k = why .. "/" .. tostring(set)
	if said[k] then return end
	said[k] = true
	KH2Sora.Log("KB fallback why=%s set=%s", why, tostring(set))
end

-- shared = hash-checked (what both realms predict with), else this PC's own build (names, sound bank)
local tables = {}
local NONE = Keyblades.index(nil)
local function bySet(shared)
	local k = shared and "shared" or "drawn"
	if tables[k] then return tables[k] end
	local t, why = KH2Sora.GenLoad:read(REL, { shared = shared or nil, ownfirst = not shared or nil })
	if why == "pending" then return NONE end
	if type(t) ~= "table" then KH2Sora.KbFallback("nogen", shared and "shared" or "all") end
	tables[k] = Keyblades.index(t)
	return tables[k]
end

function KH2Sora.HeldKeyblade(ply)
	if not on() then return "00" end
	local s = ply:GetNW2String(NW, "00")
	return s ~= "" and s or "00"
end

function KH2Sora.HeldRow(ply)
	if not on() then return Keyblades.KK end
	return Keyblades.row(bySet(false), KH2Sora.HeldKeyblade(ply))
end

-- the Attack in his Strength as he stands there: the main Keyblade's, and the form's own one's (Forms.attack; as sv_combat.lua's swings)
function KH2Sora.HeldAttack(ply)
	return Forms.attack(ply.GetKS_form and ply:GetKS_form() or 0, on() and KH2Sora.HeldSlot(ply) or nil, KH2Sora.HeldRow(ply).str, true)
end

local slotCv = {}
function KH2Sora.HeldSlot(ply, form)
	form = form or ply.GetKS_form and ply:GetKS_form() or 0
	local d = form ~= 0 and Forms.DEFS[form] or nil
	if not d or not d.kbCvar then return nil, false end
	if slotCv[form] == nil then slotCv[form] = GetConVar(d.kbCvar) or false end
	local slot = slotCv[form] and string.lower(slotCv[form]:GetString() or "") or ""
	if not Forms.kb_ok(slot, true) then return nil, false end
	return Forms.form_slot(KH2Sora.HeldKeyblade(ply), slot)
end

function KH2Sora.HeldMagic(ply, form)
	local n, slot = KH2Sora.HeldRow(ply).mag, KH2Sora.HeldSlot(ply, form or 0)
	if not slot or not Forms.kb_ok(slot, on()) then return n end
	return (n or Keyblades.KK.mag) + (Keyblades.row(bySet(false), slot).mag or 0)
end

function KH2Sora.HeldAbility(ply, set)
	if not on() then return nil end
	return Keyblades.ability(Keyblades.row(bySet(true), set or KH2Sora.HeldKeyblade(ply)), Abil.DEFS)
end

local walls -- gen/kbtrail.lua hash-checked | false
function KH2Sora.HeldWallReach(ply, set)
	if not on() then return nil end
	set = set or KH2Sora.HeldKeyblade(ply)
	if set == "00" then return nil end
	if walls == nil then
		local t, why = KH2Sora.GenLoad:read("kh2sora/gen/kbtrail.lua", { shared = true })
		if why == "pending" then return nil end
		walls = type(t) == "table" and t or false
	end
	return walls and walls[set] and Keyblades.wall_reach(walls, set) or nil
end

-- both hands' lines for one swing: r = the held Keyblade, l = the form slot's (no slot: nil = the Kingdom Key's)
function KH2Sora.HeldWallReaches(ply)
	local slot = KH2Sora.HeldSlot(ply)
	return { r = KH2Sora.HeldWallReach(ply), l = slot and KH2Sora.HeldWallReach(ply, slot) or nil }
end

-- the abilities of the Keyblade he holds and of his form's own one -> name | nil, name | nil
function KH2Sora.KbAbilNames(ply)
	local a = KH2Sora.HeldAbility(ply)
	local slot = KH2Sora.HeldSlot(ply)
	return a, slot and KH2Sora.HeldAbility(ply, slot) or nil
end

function KH2Sora.KbAbilCopies(ply, set_tbl)
	if not on() then return set_tbl end
	local a, b = KH2Sora.KbAbilNames(ply)
	if a then set_tbl = Keyblades.add_copy(set_tbl, a) end
	if b then set_tbl = Keyblades.add_copy(set_tbl, b) end
	return set_tbl
end

local function abilText(item)
	return item and (KH2Sora.AbilText and KH2Sora.AbilText(item) or tostring(item)) or ""
end

function KH2Sora.KbAbilityRow(ply)
	if not on() then return nil end
	local r = KH2Sora.HeldRow(ply)
	local name = Keyblades.ability(r, Abil.DEFS)
	local cv = GetConVar("kh2sora_feature_abilities_a") -- Combo Plus (Sleeping Lion) is one of Abil.STAGE_A: off with it
	local sup = GetConVar("kh2sora_feature_support") -- Damage Control (Kingdom Key), ... are Abil.SUPPORT_A: off with it
	local set = name and Abil.gate_support(Abil.gate_a({ [name] = 1 }, cv and cv:GetBool() or false), sup and sup:GetBool() or false) or {}
	return { set = r.set, blade = r.name, name = name, item = r.abil_item, label = abilText(r.abil_item), fixed = true,
		effect = Abil.has(set, name), ap = 0 }
end

function KH2Sora.KbPickList()
	local by, out = on() and bySet(false) or NONE, {}
	for i, f in ipairs(Forms.KEYBLADES) do
		local r = by[f.set]
		out[i] = { set = f.set, name = r and r.name or f.name, str = f.str, mag = r and r.mag or Keyblades.KK.mag,
			label = r and abilText(r.abil_item) or "" }
	end
	return out
end

if not SERVER then return end

local cvSet = GetConVar("kh2sora_keyblade")
local cvLock = GetConVar("kh2sora_keyblade_lock")
local RATE_MAX = 4 -- picks a second per player (ours, as sv_drive.lua)

local function lower(s) return string.lower(tostring(s or "")) end
local function locked() return cvLock ~= nil and cvLock:GetBool() end
local function serverSet() return cvSet and lower(cvSet:GetString()) or "00" end

-- his pick; a kh2sora_my_keyblade not seen before replaces it (a pick sent later wins again)
local function wantOf(ply)
	local info = ply.GetInfo and lower(ply:GetInfo("kh2sora_my_keyblade")) or ""
	if info ~= ply.kh2sora_kb_info then
		local first = ply.kh2sora_kb_info == nil
		ply.kh2sora_kb_info = info
		if info ~= "" or not first then ply.kh2sora_kb_want = info end
	end
	return ply.kh2sora_kb_want
end

-- -> changed, why
function KH2Sora.KbApply(ply, src)
	if not on() or not IsValid(ply) then return false, "off" end
	local set, why = Keyblades.pick(bySet(true), true, locked(), serverSet(), wantOf(ply))
	local changed = ply:GetNW2String(NW, "00") ~= set
	if changed then ply:SetNW2String(NW, set) end
	if src then KH2Sora.Log("KB pick ply=%d set=%s src=%s ok=1 why=%s", ply:EntIndex(), set, src, why) end
	return changed, why
end

local function applyAll()
	local n = 0
	for _, p in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(p) and KH2Sora.KbApply(p) then n = n + 1 end
	end
	return n
end

local function limited(ply)
	local now, r = RealTime(), ply.kh2sora_kb_rate
	if not r or now - r.t >= 1 or now < r.t then
		r = { t = now, n = 0 }
		ply.kh2sora_kb_rate = r
	end
	r.n = r.n + 1
	return r.n > RATE_MAX
end

local function refuse(ply, want, src, why)
	local now = RealTime()
	local t = ply.kh2sora_kb_said
	if not t or now - t >= 1 or now < t then
		ply.kh2sora_kb_said = now
		KH2Sora.Log("KB pick ply=%d set=%s src=%s ok=0 why=%s want=%s", ply:EntIndex(), KH2Sora.HeldKeyblade(ply), src, why,
			(string.gsub(string.sub(want, 1, 8), "[^%w_]", "?")))
	end
	return false, why
end

function KH2Sora.KbRequest(ply, want, src)
	if not IsValid(ply) then return false, "nosora" end
	want, src = lower(want), src or "cmd"
	if limited(ply) then return refuse(ply, want, src, "rate") end
	if not on() then return refuse(ply, want, src, "off") end
	if not KH2Sora.IsSora(ply) then return refuse(ply, want, src, "nosora") end
	if locked() then return refuse(ply, want, src, "lock") end
	if want ~= "" and not Keyblades.valid(bySet(true), want) then return refuse(ply, want, src, "unknown") end
	wantOf(ply) -- his client's value is taken note of first: it must not replace this newer pick later
	ply.kh2sora_kb_want = want
	local _, why = KH2Sora.KbApply(ply, src)
	return true, why
end

concommand.Add("kh2sora_keyblade_pick", function(ply, _, args)
	if not IsValid(ply) then return KH2Sora.Log("ERROR kh2sora_keyblade_pick: a player's command (server: kh2sora_set_keyblade)") end
	KH2Sora.KbRequest(ply, args[1] or "", "cmd")
end, nil, "Hold this KH2 Keyblade: set code 00, 10, 20, 30 .. r0 (no argument = the server's)")

cvars.AddChangeCallback("kh2sora_keyblade_lock", function(_, _, new)
	if on() then KH2Sora.Log("KB lock %d set=%s n=%d", tonumber(new) == 1 and 1 or 0, serverSet(), applyAll()) end
end, "kh2sora_keyblade")
cvars.AddChangeCallback("kh2sora_keyblade", function()
	if on() then KH2Sora.Log("KB server set=%s n=%d", serverSet(), applyAll()) end
end, "kh2sora_keyblade")
cvars.AddChangeCallback("kh2sora_feature_keyblades", function(_, _, new)
	if tonumber(new) == 1 then applyAll() end
end, "kh2sora_keyblade")
