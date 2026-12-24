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
	check.eq(said({ [0] = "init", [1] = "main", [6] = "main", [11] = "main", [13] = "main", [14] = "main", [15] = "main", [16] = "main", [17] = "main" }), "")
	check.eq(said({ [0] = "init", [1] = "main", [19] = "main", [7] = "main" }), "kh2sora: BOSS script triggers not run: 7, 19")
end)

-- a real table of each boss: what may stay ignored, and why
local KNOWN = {
	range2 = "Sora may walk again (obj+0x18C bit 4): captures only; here he is free when the capture ends (D-BOSS-33)",
	range12 = "obj+0x18C bit 11: found only in the update of an object that belongs to another one (EXE)",
	range23 = "a picture script of the model (EXE): his face, Data Axel plan Task 18; Roxas: in Sora's captures only (D-BOSS-33)",
	trigger31 = "the pad's vibration (EXE); the mod has none",
}
for _, env in ipairs({ "KH2SORA_GEN", "KH2SORA_AXEL_GEN" }) do
	local path = os.getenv(env)
	if path then
		check.run(env .. ": his real table: nothing is ignored that is not on the list", function()
			for _, e in ipairs(BossObj.gaps(dofile(path))) do
				check.eq(KNOWN[e.kind .. e.type] ~= nil, true, e.kind .. " " .. e.type .. " is ignored and not on the list")
			end
		end)
	end
end
-- REAL (Data Axel plan Task 7): his script's calls nobody answers. None
if os.getenv("KH2SORA_AXEL_GEN") then
	check.run("KH2SORA_AXEL_GEN: the calls and triggers of his script that nobody answers", function()
		local BdxCall, BdxVM = require("kh2sora.core.bdxcall"), require("kh2sora.core.bdxvm")
		for _, m in ipairs({ "math", "obj", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m) end
		local prog = BdxVM.load(dofile(os.getenv("KH2SORA_AXEL_GEN")).ai)
		check.eq(table.concat(BdxCall.missing(prog), "; "), "")
		check.eq(table.concat(BossObj.script_gaps(prog.triggers), ","), "")
	end)
end
