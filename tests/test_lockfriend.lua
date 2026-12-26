-- Lock-on never picks a friendly: NPC dispositions, players (pvp / duel), bot Soras, through sh_target's TargetCands.
local check = require("lib.check")
local Friend = require("kh2sora.core.friend")

check.run("test_lockfriend_disposition: neutral is hittable but not lockable", function()
	check.eq(Friend.is_friend(3), true, "D_LI friendly")
	check.eq(Friend.is_friend(4), false, "D_NU is not friendly: the Keyblade still hits it")
	check.eq(Friend.is_lock_target(4), false, "D_NU not lockable")
	check.eq(Friend.is_lock_target(3), false, "D_LI not lockable")
	check.eq(Friend.is_lock_target(1), true, "D_HT lockable")
	check.eq(Friend.is_lock_target(2), true, "D_FR lockable")
	check.eq(Friend.is_lock_target(nil), true, "unknown lockable")
	check.eq(Friend.nkey(3), "kh2sora_nu3")
end)

-- stubs for sh_target.lua (the file reads GMod globals only inside functions, plus these at load)
local function load_target(pvp, duel)
	local saved = {}
	local G = { "KH2Sora", "include", "GetConVar", "ents", "SERVER", "CLIENT", "IsValid", "Vector", "hook" }
	for _, k in ipairs(G) do saved[k] = _G[k] end
	_G.KH2Sora = { DuelCanHit = function(a, b) return duel[b] == true end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.GetConVar = function() return { GetBool = function() return pvp end, GetInt = function() return 12 end } end
	_G.SERVER, _G.CLIENT = true, false
	_G.IsValid = function(e) return e ~= nil and e.valid ~= false end
	_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
	_G.ents = { list = {}, FindInSphere = function(self_or_pos) return _G.ents.list end }
	_G.hook = { Add = function() end }
	local f = assert(loadfile("addon/kh2sora/lua/kh2sora/sh_target.lua"))
	f()
	local T = _G.KH2Sora
	-- (whom the engine is asked for at all: tests/test_target_bodies.lua; here always everybody)
	T.MayTarget = function(_, pos, r) return ents.FindInSphere(pos, r) end
	T.NobodyFor = function() return false end
	return T, function() for _, k in ipairs(G) do _G[k] = saved[k] end end
end

local idn = 0
local function ent(kind, disp)
	idn = idn + 1
	local e = { id = idn, valid = true }
	local pos = { x = 100 * idn, y = 0, z = 0 }
	function e:EntIndex() return self.id end
	function e:IsPlayer() return kind == "player" end
	function e:IsNPC() return kind == "npc" end
	function e:IsNextBot() return kind == "nextbot" end
	function e:Disposition() return disp end
	function e:Alive() return true end
	function e:Health() return 50 end
	function e:GetMaxHealth() return 50 end
	function e:OBBCenter() return pos end
	function e:LocalToWorld(v) return v end
	function e:OBBMins() return { x = -16, y = -16, z = 0 } end
	function e:OBBMaxs() return { x = 16, y = 16, z = 72 } end
	return e
end

local function picked(pvp, duel, list)
	local K, restore = load_target(pvp, duel)
	_G.ents.list = list
	local me = ent("player")
	local cands = K.TargetCands(me, { x = 0, y = 0, z = 0 })
	restore()
	local ids = {}
	for _, c in ipairs(cands) do ids[c.id] = true end
	return ids
end

check.run("test_lockfriend_npcs", function()
	local fr, nu, ht, fe = ent("npc", 3), ent("npc", 4), ent("npc", 1), ent("npc", 2)
	local ids = picked(false, {}, { fr, nu, ht, fe })
	check.eq(ids[fr.id], nil, "friendly citizen")
	check.eq(ids[nu.id], nil, "neutral NPC not a lock candidate")
	-- hittable: sv_combat's never-hit check is KH2Sora.IsFriendly
	local K, restore = load_target(false, {})
	check.eq(K.IsFriendly(ent("player"), nu), false, "neutral NPC is not friendly: still hit")
	check.eq(K.IsFriendly(ent("player"), fr), true, "friendly NPC is never hit")
	restore()
	check.eq(ids[ht.id], true, "hostile zombie")
	check.eq(ids[fe.id], true, "afraid enemy")
end)

check.run("test_lockfriend_players", function()
	local p, bot = ent("player"), ent("player")
	local ids = picked(false, {}, { p, bot })
	check.eq(ids[p.id], nil, "other player, duel/pvp off")
	check.eq(ids[bot.id], nil, "bot Sora, duel/pvp off")
	ids = picked(false, { [p] = true }, { p, bot })
	check.eq(ids[p.id], true, "duel opponent")
	check.eq(ids[bot.id], nil, "non-opponent while duelling")
	ids = picked(true, {}, { p, bot })
	check.eq(ids[p.id], true, "pvp on")
end)

check.run("pvp 1 in a boss fight: the lock never takes a friend of the same fight, nor keeps one it had; outsiders as ever (D-BOSS-93)", function()
	local K, restore = load_target(true, {})
	local me, mate, out, npc, on = ent("player"), ent("player"), ent("player"), ent("npc", 1), true
	K.BossFriends = function(a, b) return on and a == me and b == mate end
	_G.ents.list = { mate, out, npc }
	local function ids(keep) local r = {}; for _, c in ipairs((K.TargetCands(me, { x = 0, y = 0, z = 0 }, keep))) do r[c.id] = true end return r end
	local r = ids(mate)
	check.eq(r[mate.id], nil); check.eq(r[out.id], true); check.eq(r[npc.id], true); check.eq(K.TargetRow(me, mate), nil)
	on = false
	check.eq(ids()[mate.id], true, "after the fight")
	restore()
end)
