-- sv_magic.lua with the real mover: spells in the Drive Forms (formmagic): one payment per cast, the shots, the form's rows and Magic, the
-- switch, a Revert. Data: tests/lib/formmagic_fix.lua (made up).
local check = require("lib.check")
local H = require("lib.move_harness")
local Spells = require("kh2sora.core.spells")
local V = H.Vector
local ref, F, root = require("fixtures.combat_ref"), require("lib.formmagic_fix"), require("fixtures.root_ref")
local MASTER, FINAL = 4, 5

local motion = {}
for k, v in pairs(ref.motion) do motion[k] = v end
for k, v in pairs(F.combat) do motion[k] = v end
for _, n in ipairs({ "m068", "m070" }) do motion[n] = { frames = 50, rc = { { 30, 50 } } } end
local function formGen(f)
	local m = {}
	for k, v in pairs(ref.motion) do m[k] = v end
	for n, x in pairs(F.forms[f].motions) do m[n] = { frames = x.len, rc = { { 30, x.len } } } end
	return { ptya = ref.ptya, motion = m, atkp = {} }
end

local function world(o)
	local cv = { kh2sora_feature_magic = 1, kh2sora_feature_magic2 = 1, kh2sora_feature_formmagic = 1, kh2sora_feature_drive = 1, kh2sora_feature_master = 1,
		kh2sora_feature_final = 1, kh2sora_magic_level = 1, kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1, kh2sora_mp_max = 100, kh2sora_hp_scale = 1,
		kh2sora_debug_move = 1, kh2sora_magic_shortcuts = "fire,blizzard,thunder,cure" }
	for k, v in pairs(o or {}) do cv[k] = v end
	local r = H.realm({ server = true, cvars = cv, gen = { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = motion, atkp = {} },
		["kh2sora/gen/master_combat.lua"] = formGen(MASTER), ["kh2sora/gen/final_combat.lua"] = formGen(FINAL),
		["kh2sora/gen/magic.lua"] = F, ["kh2sora/gen/rootmotion.lua"] = root } })
	local K = r.env.KH2Sora
	K.ReactStart = function() return "push" end
	K.DuelCanHit = function() return false end
	K.DuelHitBegin, K.DuelHitEnd = function() end, function() end
	K.IsFriendly = function() return false end
	K.MagnetHeld, K.MagnetEnd = function() return false end, function() end
	K.SoundSrv = { hit = function() end, voice = function() end }
	K.GrowthOn = function() return true end
	K.HeldMagic = function(_, form) return form and 5 or 1 end
	r.env.include("kh2sora/sv_mp.lua"); r.env.include("kh2sora/sv_magic.lua"); r.env.include("kh2sora/sv_combat.lua")
	local p = H.player(r.env, "p1")
	p.index, p.pos, p.info.kh2sora_magic_shortcuts = 1, V(0, 0, 0), "fire,blizzard,thunder,cure"
	r.p, r.K, r.near = p, K, { p }
	return r
end
local function tick(r, n)
	for _ = 1, n or 1 do
		r.ply = r.p
		r:cmd({ n = r.n + 1 })
		r:frame()
	end
end
local function logs(r, pat)
	local out = {}
	for _, l in ipairs(r.logs) do if l:find(pat) then out[#out + 1] = l end end
	return out
end
local function form(r, f) tick(r, 2) r.p:SetKS_form(f) tick(r, 1) end
local function cast(r, id, n) r.p:SetKS_cast_latch(id) tick(r, n) end

check.run("sv: a spell in Master, paid once, his row", function()
	local r = world()
	form(r, MASTER); cast(r, 1, 30)
	check.eq(#logs(r, "MAGIC cast ply=1 spell=fire lv=1 form=4 shot=1"), 1); check.eq(#logs(r, "MAGIC pay"), 1)
	local o = Spells.unpack((r.p.nw2.kh2sora_spell1 or ""))
	check.eq(o.form, MASTER)
end)

check.run("sv: switch 0 refuses as before; base Sora's string is the old one", function()
	local r = world({ kh2sora_feature_formmagic = 0 })
	form(r, MASTER); cast(r, 1, 30)
	check.eq(#logs(r, "CAST refused ply=1 why=form"), 1); check.eq(#logs(r, "MAGIC"), 0)
	r = world(); tick(r, 2); cast(r, 1, 30)
	check.eq(#logs(r, "MAGIC cast ply=1 spell=fire lv=1$"), 1); check.eq((r.p.nw2.kh2sora_spell1 or ""):find(" f%d"), nil)
end)

check.run("sv: Final's finisher: five shots for one payment, MP Charge or not", function()
	local r = world({ kh2sora_mp_max = 15 })
	form(r, FINAL)
	r.p:SetKS_cast_latch(2); tick(r, 1)
	local at = 0
	for _ = 1, 200 do
		if r.p:GetKS_atk() ~= 0 and at == 0 then r.p:SetKS_atk(60); at = 1 end -- (the finisher's motion, without the two swings before it)
		tick(r, 1)
	end
	check.eq(#logs(r, "MAGIC pay"), 1); check.eq(#logs(r, "MAGIC cast"), 5)
	check.eq(#logs(r, "form=5 shot=5"), 1); check.eq(#logs(r, "MAGIC lost"), 0)
end)

check.run("sv: Master's shards hurt with both Keyblades' Magic", function()
	local r = world()
	form(r, MASTER)
	local e = H.ent({ class = "npc_x", npc = true, pos = V(60, 0, 0) })
	r.near[#r.near + 1] = e
	local seen = {}
	local hit = r.K.SpellHit
	r.K.SpellHit = function(p, h) seen[#seen + 1] = h return hit(p, h) end
	cast(r, 2, 40)
	check.eq(#seen >= 1, true, "hits"); check.eq(seen[1].mag, 5); check.eq(seen[1].row.sub, 20 * 256)
end)

local function hitsOf(r)
	local seen, hit = {}, r.K.SpellHit
	r.K.SpellHit = function(p, h) seen[#seen + 1] = h return hit(p, h) end
	return seen
end

check.run("sv: a Magnet row with Power 0 is no hit", function()
	local r = world({ kh2sora_magic_level = 1 })
	r.K.MagnetCatch, r.K.MagnetPull, r.K.MagnetHeld = function() return "pull" end, function() end, function() return true end
	r.p.info.kh2sora_magic_shortcuts = "magnet,blizzard,thunder,cure"
	form(r, MASTER)
	r.near[#r.near + 1] = H.ent({ class = "npc_x", npc = true, pos = V(60, 0, 0) })
	local seen = hitsOf(r)
	cast(r, 1, 120)
	local n = { [658] = 0, [976] = 0 }
	for _, h in ipairs(seen) do n[h.atkp] = n[h.atkp] + 1 end
	check.eq(n[658] >= 1, true, "held"); check.eq(n[976], 0, "Power 0")
	r.p:SetKS_form(0)
end)

check.run("sv: a side shard pushes along its own flight, a later bolt out from its own point", function()
	local r = world()
	form(r, MASTER)
	local e = H.ent({ class = "npc_x", npc = true, pos = V(60, 0, 0) })
	r.near[#r.near + 1] = e
	local seen = hitsOf(r)
	cast(r, 2, 60)
	local dirs, n = {}, 0
	for _, h in ipairs(seen) do
		local k = string.format("%.2f", math.atan2(h.dir.y, h.dir.x))
		if not dirs[k] then dirs[k], n = true, n + 1 end
	end
	check.eq(n, 3, "ahead, 45 deg to each side")
	r = world()
	form(r, MASTER)
	local M = require("kh2sora.core.movemath")
	seen = hitsOf(r)
	r.p:SetKS_cast_latch(3)
	for _ = 1, 40 do
		tick(r, 1)
		if (r.p.nw2.kh2sora_spell1 or "") ~= "" then break end
	end
	local pt = Spells.unpack(r.p.nw2.kh2sora_spell1).points[3]
	local x, y = M.to_gmod(pt.pos)
	r.near[#r.near + 1] = H.ent({ class = "npc_x", npc = true, pos = V(x - 20, y, 0) }) -- on Sora's side of it, so not "ahead"
	tick(r, 60)
	check.eq(#seen, 1, "the third bolt"); check.eq(seen[1].vol.part, 3)
	check.near(seen[1].dir.x, -1, 0.02); check.near(seen[1].dir.y, 0, 0.02)
end)

check.run("sv: a later shot without its paid cast does nothing", function()
	local r = world()
	form(r, FINAL)
	r.p:SetKS_cast_latch(2); tick(r, 1)
	local at = 0
	for _ = 1, 200 do
		if r.p:GetKS_atk() ~= 0 and at == 0 then r.p:SetKS_atk(60); at = 1 end
		tick(r, 1)
		if #logs(r, "MAGIC cast") == 1 then r.p.kh2sora_cast = nil end
	end
	check.eq(#logs(r, "MAGIC cast"), 1); check.eq(#logs(r, "MAGIC pay"), 1); check.eq(#logs(r, "MAGIC lost"), 0)
end)
