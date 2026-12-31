-- Trinity Limit's hits through the real sv_combat.lua (the scaffold of tests/test_combat_abilc.lua): the ten windows of the motion are the Keyblade's own way of hitting and nothing else hurts ;
-- one enemy ten times a pass, a Break's pass (its own swing number) ten more. Window times made up ; KH2SORA_GENDIR=<a real local build's gen folder>: on its a870 too
local check = require("lib.check")
local src = assert(io.open("tests/test_combat_abilc.lua", "rb")):read("*a"):gsub("\r\n", "\n")
src = src:sub(1, assert(src:find('check.run("abilc_magnet_burst"', 1, true)) - 1)
src = src:gsub('%["00"%] = {', '["00"] = { [7] = { { -42, 130 } },', 1) -- DATA W_EX010 type-6 rows, group 7 (gen/kbreach.lua has it for every Keyblade)
local win, dir = {}, os.getenv("KH2SORA_GENDIR")
for n = 1, 10 do win[n] = { 5 + n * 18, 12 + n * 18, n == 10 and 503 or n == 9 and 502 or 501, 7, n == 10 and 300 or n == 9 and 50 or 25, n - 1 > 0 and n - 1 or nil } end
TRIN = { win = win, atkp = { [501] = { power = 25, react = 4, ks1 = 3, ks2 = 8 }, [502] = { power = 50, react = 4, ks1 = 3, ks2 = 8 }, [503] = { power = 300, react = 4, ks1 = 3, ks2 = 8 } } }
if dir then
	TRIN = { win = dofile(dir .. "/blade.lua").a870.win, atkp = {} }
	local C = dofile(dir .. "/combat.lua").atkp
	for _, w in ipairs(TRIN.win) do TRIN.atkp[w[3]] = C[w[3]] end
end
local load = 'dofile("addon/kh2sora/lua/kh2sora/sv_combat.lua")\n'
src = src:gsub(load:gsub("%p", "%%%0"), function() return [[
local sg = {} for g = 0, 222 do sg[g] = seg[0] end
GEN["kh2sora/gen/blade.lua"].a870 = { win = TRIN.win, seg = sg }
for id, r in pairs(TRIN.atkp) do atkp[id] = r end
]] .. load end, 1)
src = src .. [[
return { play = play, hits = function() return hits() end, npc = npc, near = function(t) near = t end, cv = cv, kb = function(v) on = v end, ply = ply }
]]
local T = assert(loadstring(src, "abilc scaffold"))()
local function count() local n = 0 for _ in T.hits():gmatch("%S+") do n = n + 1 end return n end

check.run("ten hits on one enemy, ten more after a Break, whatever the repeat hits' switch and the Keyblades' switch ; the last one is the strongest", function()
	for _, af in ipairs({ "1", "0" }) do
		for _, kb in ipairs({ true, false }) do
			T.cv.kh2sora_feature_airfinish = af T.kb(kb)
			local e = T.npc(50) T.near({ e })
			T.play("a870", 222) check.eq(count(), 10, af .. tostring(kb) .. " " .. T.hits()) check.eq(#e.dmg, 10) check.eq(e.dmg[10] > e.dmg[9] and e.dmg[9] > e.dmg[1], true)
			T.play("a870", 222) check.eq(#e.dmg, 20, "the next pass")
		end
	end
	T.cv.kh2sora_feature_airfinish = nil T.kb(true)
end)
check.run("several enemies each get their own ten ; one far away none", function()
	local a, b, far = T.npc(50), T.npc(90), T.npc(700) T.near({ a, b, far }) T.play("a870", 222) check.eq(#a.dmg, 10) check.eq(#b.dmg, 10) check.eq(#far.dmg, 0)
end)
check.run("a player with a ping: his target counts where it stands now too, not only where he saw it: he pushes it along ; the others only where he saw them", function()
	local a, b = T.npc(50), T.npc(52) T.near({ a, b })
	local back, was = false, { a = a.WorldSpaceAABB, b = b.WorldSpaceAABB }
	for k, e in pairs({ a = a, b = b }) do e.WorldSpaceAABB = function(o) local mn, mx = was[k](o) local d = Vector(back and 2000 or 0, 0, 0) return mn + d, mx + d end end
	_G.Entity = function(id) return id == a:EntIndex() and a or nil end
	T.ply.LagCompensation = function(_, on) back = on end T.ply.GetKS_cmd_lock = function() return a:EntIndex() end
	for i, af in ipairs({ "1", "0" }) do T.cv.kh2sora_feature_airfinish = af T.play("a870", 222) check.eq(#a.dmg, i * 10, af) check.eq(#b.dmg, 0) end
	T.ply.GetKS_cmd_lock = function() return 0 end T.play("a870", 222) check.eq(#a.dmg, 20, "he has none")
	T.cv.kh2sora_feature_airfinish = nil T.ply.LagCompensation, T.ply.GetKS_cmd_lock = function() end, nil
end)
check.run("Trinity.hits, the rules' own list, hurts nobody: nothing of the addon asks for it", function()
	local p, bad = io.popen('dir /b /s "addon\\*.lua"'), {}
	for f in p:lines() do f = f:gsub("\r", "") if not f:find("core\\trinity.lua", 1, true) then local s = io.open(f, "rb"):read("*a") if s:find("Trinity.hits", 1, true) or s:find("Trinity.set_data", 1, true) then bad[#bad + 1] = f end end end
	p:close() check.eq(table.concat(bad, " "), "")
end)
check.run("the thrust's window stays open while he is in it (a catch, a guard ask it): sv_combat.lua's list of swings has the Limit", function()
	local Pack = require("kh2sora.core.loco_pack")
	KH2Sora.AnimPick = { mode_name = Pack.mode_name }
	local now = { swing = 7, gfr = 20, t = 0 }
	local p = { valid = true, kh2sora_atknow = now, Alive = function() return true end, GetKS_swing = function() return 7 end, GetMode = function() return Pack.mode_id("trinity") end }
	check.eq(KH2Sora.AttackLive(p, 7, 40), true) check.eq(KH2Sora.AttackLive(p, 8, 40), false) check.eq(KH2Sora.AttackLive(p, 7, 20), false)
	p.GetMode = function() return Pack.mode_id("idle") end check.eq(KH2Sora.AttackLive(p, 7, 40), false)
end)
