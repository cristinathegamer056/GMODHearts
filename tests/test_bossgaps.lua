-- Which parts of a boss's motion data the runtime does not run (core/bossobj.lua BossObj.gaps; anim audit 2026-12-21): a
-- range / frame trigger type nobody handles is named, once per type, instead of being dropped in silence. Made-up motions.
-- Opt-in, a real build's table: KH2SORA_GEN = gen/boss_roxas.lua (never git): every type in it is handled or on the list
-- below with its reason (our notes D-BOSS-33).
local check = require("lib.check")
local BossObj = require("kh2sora.core.bossobj")

local function def()
	return {
		motions = { [1] = { len = 10, rg = { { 4, 0, -1, { 3 } }, { 45, 0, -1, {} } }, ft = { { 8, 1, { 1, 2 } }, { 99, 1, {} } } },
			[2] = { len = 10, rg = { { 45, 3, 5, {} } } } },
		motion_sets = { [161] = { [1] = { len = 10, same = true, rg = { { 77, 0, -1, {} } } }, [3] = { len = 10, rg = { { 78, 0, -1, {} } } } } },
		captures = { [252] = { len = 10, rg = { { 45, 0, -1, {} } } } },
	}
end

check.run("gaps names each unhandled type once, with how many motions have it and the first; a `same` slot counts once", function()
	local g = BossObj.gaps(def())
	local s = {}
	for _, e in ipairs(g) do s[#s + 1] = e.kind .. e.type .. "x" .. e.n .. "@" .. e.first end
	check.eq(table.concat(s, " "), "range45x3@1 range78x1@161:3 trigger99x1@1")
end)

check.run("a def without motions has no gaps", function()
	check.eq(#BossObj.gaps({}), 0)
end)

check.run("with debug on the fight's start says each ignored type once; with debug off nothing", function()
	local BdxCall = require("kh2sora.core.bdxcall")
	require("kh2sora.core.bdxcall.math"); require("kh2sora.core.bdxcall.obj")
	require("kh2sora.core.bdxcall.battle"); require("kh2sora.core.bdxcall.world")
	local BossRun = require("kh2sora.core.bossrun")
	local function lines(debug)
		local d, out = require("kh2sora.core.bosstest").def(), {}
		local g = def()
		d.motions, d.motion_sets, d.captures = g.motions, g.motion_sets, g.captures
		BossRun.new({ bytes = d.bdx, def = d, mode = "story", level = 49, fighters = { 1, 2, 3 }, rng = 7, debug = debug,
			pos = function(id) return 100 * id, 0, 0 end, registry = BdxCall,
			log = function(l) if l:find("BOSS motion", 1, true) then out[#out + 1] = l end end })
		return out
	end
	local on = lines(true)
	check.eq(#on, 3); check.eq(#lines(false), 0)
	check.eq(on[1], "kh2sora: BOSS motion range 45 not run (3 motions, first 1)")
end)

check.run("the script's triggers nobody starts: one line at the fight's start, debug or not", function()
	local A, BossRun, BdxCall = require("lib.bdxasm"), require("kh2sora.core.bossrun"), require("kh2sora.core.bdxcall")
	local function said(triggers)
		local out = {}
		BossRun.new({ bytes = A.asm({ "init", { "pop.wp", 4 }, { "ret" }, "main", { "halt" }, { "b", "main" } }, { triggers = triggers, work = 64 }), def = {}, mode = "story", level = 49,
			fighters = { 1 }, rng = 7, pos = function() return 0, 0, 0 end, registry = BdxCall, log = function(l) if l:find("triggers", 1, true) then out[#out + 1] = l end end })
		return table.concat(out, "|")
	end
	check.eq(said({ [0] = "init", [1] = "main", [6] = "main", [11] = "main", [13] = "main", [14] = "main", [15] = "main", [16] = "main" }), "")
	check.eq(said({ [0] = "init", [1] = "main", [19] = "main", [7] = "main" }), "kh2sora: BOSS script triggers not run: 7, 19")
end)

local path = os.getenv("KH2SORA_GEN")
if path then
	check.run("his real table: nothing is ignored that is not on the list", function()
		local known = { range2 = 1, range23 = 1, trigger31 = 1 }
		for _, e in ipairs(BossObj.gaps(dofile(path))) do
			check.eq(known[e.kind .. e.type] ~= nil, true, e.kind .. " " .. e.type .. " is ignored and not on the list") -- (31: the pad's vibration, the mod has none)
		end
	end)
end
