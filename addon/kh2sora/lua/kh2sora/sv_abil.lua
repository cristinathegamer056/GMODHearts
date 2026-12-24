-- HUD H4 task 16: every Sora player's own ability loadout (server). Rules: core/abilmenu.lua; costs: the HUD bake's
-- 03system rows (this server's gen/hud.lua; without it "ABIL fallback: nobake" and the ConVars stay the equipped set).
-- Off (nothing taken, published or logged) unless kh2sora_feature_hud 1. sh_abil.lua reads the result in both realms.
--   loadout: made when a player is first seen as Sora, from the kh2sora_ability_* ConVars (the starting set, what fits: AbilMenu.start; growth on), then
--     kept for this map (also across become 0 / 1 and feature 0 / 1: GUESS). Published as NW2String "kh2sora_abil"
--     (AbilMenu.encode). The host's own picks also write the ConVars (spec Q1), nobody else's.
--   net "kh2sora_abil" client -> server: UInt(2) op 1 = one row: UInt(16) item id, Bool on; op 2 = the player's saved list:
--     String (AbilMenu.encode). At most RATE_MAX a second per player.
--   KH2Sora.AbilRequest(ply, { name, on }, src) -> ok, why    the same path for kh2sora_dbg_abil_as
--     why: "feature" | "rate" | "notsora" | "nobake" | AbilMenu.request's
--   Every POLL s: kh2sora_ap_max, the growth levels or an ability feature changed -> what no longer fits is taken out,
--   a row that only now counts (level or feature 0 before) first.
-- Logs (feature on; ply = EntIndex):
--   kh2sora: ABIL start ply=%d set=%s          kh2sora: ABIL start ply=%d no room=%s used=%d max=%d
--   kh2sora: ABIL load ply=%d n=%d kept=%d
--   kh2sora: ABIL req ply=%d name=%s on=%d ok=%d why=%s used=%d max=%d src=net|dbg
--   kh2sora: ABIL trim ply=%d name=%s why=apmax|level    kh2sora: ABIL ap max=%d
--   kh2sora: ABIL rate ply=%d    kh2sora: ABIL fallback: nobake
if not SERVER then return end
KH2Sora = KH2Sora or {}

local Abil = include("kh2sora/core/abil.lua")
local AbilMenu = include("kh2sora/core/abilmenu.lua")
local HudData = include("kh2sora/core/huddata.lua")
assert(Abil and AbilMenu and HudData, "kh2sora: core/abilmenu.lua did not load")

util.AddNetworkString("kh2sora_abil")

local RATE_MAX = 8 -- requests a second per player (GUESS: a quick hand on the page; as sv_drive.lua)
local POLL = 0.25  -- s (ours)
local OP_SET, OP_LOAD = 1, 2

local cvMax = GetConVar("kh2sora_ap_max")
local costs -- nil = not read yet, false = no bake

local function bakeCosts()
	if costs == nil then
		local t = KH2Sora.GenLoad:read("kh2sora/gen/hud.lua", { once = true })
		costs = t and HudData.abil_costs(t) or false
		if not costs or next(costs) == nil then
			costs = false
			KH2Sora.Log("ABIL fallback: nobake")
		end
	end
	return costs
end

local function apMax() return cvMax and cvMax:GetInt() or 0 end

local function ctx()
	return { ap_max = apMax(), level = KH2Sora.AbilLevel, cost = function(name)
		local r = costs and costs[Abil.item(name, KH2Sora.AbilLevel(name))]
		return r and r.ap
	end }
end

local function publish(ply, lo)
	local s = AbilMenu.encode(lo)
	if ply:GetNW2String("kh2sora_abil", "") ~= s then ply:SetNW2String("kh2sora_abil", s) end
end

local function trim(ply, lo, why, fresh)
	for _, name in ipairs(AbilMenu.trim(lo, ctx(), fresh)) do KH2Sora.Log("ABIL trim ply=%d name=%s why=%s", ply:EntIndex(), name, why) end
	publish(ply, lo)
end

-- his loadout, made on first use
local function loadout(ply)
	local lo = ply.kh2sora_abil_lo
	if not lo then
		local want, c = KH2Sora.AbilConvars(), ctx()
		lo = AbilMenu.start(want, c)
		ply.kh2sora_abil_lo = lo
		KH2Sora.Log("ABIL start ply=%d set=%s", ply:EntIndex(), AbilMenu.names(lo))
		local out = AbilMenu.lost(AbilMenu.new_loadout(want).set, lo.set, KH2Sora.AbilLevel)
		if #out > 0 then KH2Sora.Log("ABIL start ply=%d no room=%s used=%d max=%d", ply:EntIndex(), table.concat(out, ","), AbilMenu.used(lo, c), c.ap_max) end
		publish(ply, lo)
	end
	return lo
end

-- true = drop it (one line a second says so)
local function limited(ply)
	local now = RealTime()
	local r = ply.kh2sora_abil_rate
	if not r or now - r.t0 >= 1 then
		r = { t0 = now, n = 0 }
		ply.kh2sora_abil_rate = r
	end
	r.n = r.n + 1
	if r.n == RATE_MAX + 1 then KH2Sora.Log("ABIL rate ply=%d", ply:EntIndex()) end
	return r.n > RATE_MAX
end

local function refusal(ply)
	if not KH2Sora.AbilOn() then return "feature" end
	if limited(ply) then return "rate" end -- first: the refusals below are logged
	if not KH2Sora.IsSora(ply) then return "notsora" end
	if not bakeCosts() then return "nobake" end
	return nil
end

-- the host's own picks (never his saved list) are also the starting set of everyone who joins later (spec Q1)
local function hostWrites(ply, lo, name)
	if not (ply:IsListenServerHost() or game.SinglePlayer()) then return end
	local cv = not Abil.DEFS[name].growth and GetConVar("kh2sora_ability_" .. name)
	local n = lo.set[name] or 0
	if cv and cv:GetInt() ~= n then RunConsoleCommand("kh2sora_ability_" .. name, tostring(n)) end
end

function KH2Sora.AbilRequest(ply, req, src)
	local why = refusal(ply)
	if why then
		if why == "notsora" or why == "nobake" then
			KH2Sora.Log("ABIL req ply=%d name=%s on=%d ok=0 why=%s used=0 max=%d src=%s", ply:EntIndex(), tostring(req.name),
				req.on and 1 or 0, why, apMax(), src)
		end
		return false, why
	end
	local lo, c = loadout(ply), ctx()
	local ok, w = AbilMenu.request(lo, req, c)
	if ok then
		publish(ply, lo)
		hostWrites(ply, lo, req.name)
	end
	KH2Sora.Log("ABIL req ply=%d name=%s on=%d ok=%d why=%s used=%d max=%d src=%s", ply:EntIndex(), tostring(req.name),
		req.on and 1 or 0, ok and 1 or 0, w or "-", AbilMenu.used(lo, c), c.ap_max, src)
	return ok, w
end

net.Receive("kh2sora_abil", function(_, ply)
	if not IsValid(ply) or not KH2Sora.AbilOn() then return end
	local op = net.ReadUInt(2)
	if op == OP_SET then
		local item = net.ReadUInt(16)
		local on = net.ReadBool()
		KH2Sora.AbilRequest(ply, { name = Abil.by_item(item), on = on }, "net")
	elseif op == OP_LOAD then
		local s = net.ReadString()
		if refusal(ply) then return end
		local _, list = AbilMenu.decode(s)
		if not list then return end
		local lo = loadout(ply)
		local kept = AbilMenu.load(lo, list, ctx())
		publish(ply, lo)
		local n = 0
		for _, e in ipairs(list) do n = n + e[2] end
		KH2Sora.Log("ABIL load ply=%d n=%d kept=%d", ply:EntIndex(), n, kept)
	end
end)

-- live tests: back to the starting set, whatever his saved file asked for
function KH2Sora.AbilReset(ply)
	ply.kh2sora_abil_lo = nil
	if KH2Sora.AbilOn() and KH2Sora.IsSora(ply) and bakeCosts() then loadout(ply) end
end

function KH2Sora.AbilShow(ply)
	local lo, c = ply.kh2sora_abil_lo, ctx()
	return lo and AbilMenu.names(lo) or "-", lo and AbilMenu.used(lo, c) or 0, c.ap_max
end

local lastMax, lastKey
local lastLevel = {}
timer.Create("kh2sora_abil", POLL, 0, function()
	if not KH2Sora.AbilOn() or not bakeCosts() then return end
	local key, fresh = {}, {}
	for i, name in ipairs(Abil.menu_names()) do
		key[i] = KH2Sora.AbilLevel(name)
		if lastLevel[name] == 0 and key[i] > 0 then fresh[name] = true end
		lastLevel[name] = key[i]
	end
	key = table.concat(key, ",")
	local max = apMax()
	local why = lastMax ~= max and "apmax" or lastKey ~= key and "level" or nil
	if lastMax and lastMax ~= max then KH2Sora.Log("ABIL ap max=%d", max) end
	lastMax, lastKey = max, key
	for _, ply in ipairs(player.GetAll()) do
		if why and ply.kh2sora_abil_lo then trim(ply, ply.kh2sora_abil_lo, why, fresh) end
		if KH2Sora.IsSora(ply) then loadout(ply) end
	end
end)
