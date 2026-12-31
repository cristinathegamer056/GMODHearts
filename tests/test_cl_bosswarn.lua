-- cl_bosswarn.lua under small GMod stubs: the one line about bright, flashing light at a player's first fight against a boss who has it (Sephiroth plan Task 14).
local check = require("lib.check")
local PATH = "addon/kh2sora/lua/kh2sora/cl_bosswarn.lua"

local names = { "CLIENT", "hook", "IsValid", "LocalPlayer", "NULL", "KH2Sora", "CurTime", "cookie" }
-- one player's own game; kept = what is saved on his PC (goes on over a restart)
local function game(kept, S)
	S = S or {}
	S.now, S.said, S.kept, S.boss = 100, {}, kept or {}, nil
	local g = {
		CLIENT = true, NULL = {}, IsValid = function(o) return type(o) == "table" and o.ok == true end, CurTime = function() return S.now end,
		hook = { Add = function(_, _, f) S.think = f end },
		cookie = { GetString = function(k, d) return S.kept[k] or d end, Set = function(k, v) S.kept[k] = v end },
		LocalPlayer = function() return not S.nobody and { ok = true, GetNW2Entity = function(_, k, d) return k == "kh2sora_boss" and S.boss or d end } or nil end,
		KH2Sora = { OwnLine = function(t, _, mark) S.said[#S.said + 1] = t; S.mark = mark end,
			BossFxTable = function(n) return not S.nobuild and { el = {}, name = n } or nil end },
	}
	local function with(fn)
		local old = {}
		for _, n in ipairs(names) do old[n] = rawget(_G, n); _G[n] = g[n] end
		local ok, err = pcall(fn)
		for _, n in ipairs(names) do _G[n] = old[n] end
		assert(ok, err)
	end
	with(function() dofile(PATH) end)
	function S.run(s) with(function() for _ = 1, math.floor(s * 20 + 0.5) do S.now = S.now + 0.05; S.think() end end) end
	return S
end
local function boss(name) return { ok = true, GetBossName = function() return name end } end

check.run("his first fight against Sephiroth: one line, within the scene at the start and long before the first white", function()
	local S = game()
	S.run(5); check.eq(#S.said, 0, "no fight")
	S.boss = boss("sephiroth"); S.run(1)
	check.eq(#S.said, 1); check.eq(S.mark, 2, "not kept behind the scene: to be acted on now")
	S.run(60); check.eq(#S.said, 1, "once")
end)

check.run("once a player: not in the next fight, not after a restart of the game", function()
	local S = game()
	S.boss = boss("sephiroth"); S.run(2); S.boss = nil; S.run(2); S.boss = boss("sephiroth"); S.run(2); check.eq(#S.said, 1)
	local again = game(S.kept); again.boss = boss("sephiroth"); again.run(3); check.eq(#again.said, 0)
end)

check.run("a stand-in shows none of the light: the line comes in that fight, and again once this PC has him", function()
	local S = game(); S.nobuild = true
	S.boss = boss("sephiroth"); S.run(9); check.eq(#S.said, 1)
	local built = game(S.kept); built.boss = boss("sephiroth"); built.run(3); check.eq(#built.said, 1)
end)

check.run("Data Axel's fire: a line of his own, once; who has seen Sephiroth's reads it too", function()
	local S = game({ kh2sora_light_sephiroth = "1" })
	S.boss = boss("axel"); S.run(1); check.eq(#S.said, 1); check.eq(S.mark, 2)
	check.eq(S.said[1]:find("fire", 1, true) ~= nil, true, S.said[1])
	S.boss = nil; S.run(1); S.boss = boss("axel"); S.run(9); check.eq(#S.said, 1); check.eq(S.kept.kh2sora_light_axel, "1")
end)

check.run("nothing for Roxas, for a watcher, nor while his name is not here yet", function()
	do
		local S = game(); S.boss = boss("roxas"); S.run(5); check.eq(#S.said, 0); check.eq(next(S.kept), nil)
	end
	local S = game(); S.nobody = true; S.run(1); S.nobody = nil; S.run(1); check.eq(#S.said, 0)
	local name = ""; S.boss = { ok = true, GetBossName = function() return name end }
	S.run(3); check.eq(#S.said, 0); name = "sephiroth"; S.run(1); check.eq(#S.said, 1)
end)

for _, who in ipairs({ "sephiroth", "axel", "saix", "xaldin", "xigbar", "larxene" }) do check.run(who .. ": the line names the way out and the brightness by the menu's own words, short enough to be read", function()
	local S = game(); S.boss = boss(who); S.run(1)
	local l = S.said[1] or ""
	local SetMenu, BossPage = require("kh2sora.core.setmenu"), require("kh2sora.core.bosspage")
	check.eq(l:find(BossPage.ways({ fight = true, fights = true })[1].label, 1, true) ~= nil, true, l)
	local pages = {}; for _, c in ipairs(SetMenu.CATS) do pages[c.key] = c.label end
	check.eq(l:find(pages.bosses, 1, true) ~= nil, true, l); check.eq(l:find(pages.screen, 1, true) ~= nil, true, l)
	local bright; for _, r in ipairs(SetMenu.rows()) do if r.id == "fxbright" then bright = r.label end end
	check.eq(bright ~= nil and l:find(bright, 1, true) ~= nil, true, l)
	check.eq(#l <= 300, true, #l)
end) end

check.run("it is sent to players and loaded after the fight's own files", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:find('AddCSLuaFile("kh2sora/cl_bosswarn.lua")', 1, true) ~= nil, true)
	local at, after = init:find('\tinclude("kh2sora/cl_bosswarn.lua")', 1, true), init:find('\tinclude("kh2sora/cl_boss.lua")', 1, true)
	check.eq(at ~= nil and at > after, true)
end)

check.run("Xigbar's white and his shots: a line of his own, once", function()
	local S = game(); S.boss = boss("xigbar"); S.run(1); check.eq(#S.said, 1); check.eq(S.said[1]:find("flashing light", 1, true) ~= nil, true, S.said[1]); check.eq(#S.said[1] <= 300, true, #S.said[1])
	check.eq((require("kh2sora.core.bosspage").warn("xigbar", "Data Xigbar")), "Data Xigbar: bright, flashing light. If that can harm you, leave this fight out.")
end)
