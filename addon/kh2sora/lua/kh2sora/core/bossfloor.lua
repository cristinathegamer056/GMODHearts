-- The burning floor of a boss's fight (Data Axel plan Task 10; core/bossgen.lua FLOOR): is it lit, who loses how much. KH2's script burns "the player"; here
-- every fighter, each with a counter of his own (decided, 2026-12-23). Pure, server only. Under GMod: include("kh2sora/core/bossfloor.lua"); LuaJIT: require.
-- DATA his script (L12906 to L13624), one step a KH2 frame: while it is lit and nothing can hurt Sora, a counter goes up; over 1, its whole part comes off
-- his HP, never below 1 HP, and nothing comes off somebody who has 1. The counter is never reset: it goes on after a roll and with the next fire.
--   BossFloor.lit(run) -> bool      run = core/bossrun.lua's; call it after the script's threads have run in this frame. The record in work word FLOOR.word:
--       +64 = 1, +68 and +76 (the disc's effect) not 0, and the disc is not on its way out: he puts it out by fading it over 1 GFR, then waits for element 12's
--       end (DATA 30 GFR) with the three words as they were, and in that wait nobody loses HP
--   BossFloor.new() -> st           the counters, for one fight
--   BossFloor.step(st, ids, star, step) -> { [id] = n } | nil   one KH2 frame of fire for those ids; star(id) = nothing can hurt him now; step = the KH2 HP of
--       a frame (FLOOR.step); n = the KH2 HP due now. nil: nobody's
--   BossFloor.one(scale) -> the health that is KH2's 1 HP here: scale rounded down, at least 1
--   BossFloor.take(hp, n, scale, rest) -> hp, rest, lost        n KH2 HP off a player's health. scale = health for 1 KH2 HP (kh2sora_hp_scale); rest = what
--       he has lost beyond his whole number, 0 at first, keep it; lost = what this took, exactly (a part of 1 too). Ends at one(scale),
--       rounded down so that KH2's smallest hit still beats him there. Who has that or less stays as he is
local BdxVM
if include then BdxVM = include("kh2sora/core/bdxvm.lua") else BdxVM = require("kh2sora.core.bdxvm") end
local floor, ceil, max, peek = math.floor, math.ceil, math.max, BdxVM.peek

local BossFloor = {}
local EPS = 1e-6 -- (0.1 x 10 must read as 1)

function BossFloor.lit(run)
	local c, vm = run.floor_def, run.vm
	if not c or run.dead then return false end
	local rec = peek(vm, BdxVM.WORK + c.word)
	if rec == 0 or peek(vm, rec + 64) ~= 1 or peek(vm, rec + 68) == 0 then return false end
	local disc = run.boss.fx and run.boss.fx[peek(vm, rec + 76)] -- (his live effects by handle, core/bossfx.lua; 0 = none)
	return disc ~= nil and not disc.until_
end

function BossFloor.new() return {} end

function BossFloor.step(st, ids, star, step)
	assert(step, "kh2sora: BossFloor.step: how much?")
	local due
	for _, id in ipairs(ids) do
		if not star(id) then
			local c = (st[id] or 0) + step
			if c > 1 then
				local n = floor(c)
				c = c - n
				due = due or {}
				due[id] = n
			end
			st[id] = c
		end
	end
	return due
end

function BossFloor.one(scale) return floor(max(1, scale)) end

function BossFloor.take(hp, n, scale, rest)
	local low = BossFloor.one(scale)
	if hp <= low then return hp, 0, 0 end
	local was = hp - (rest or 0)
	local e = was - n * scale
	if e <= low then return low, 0, was - low end
	hp = ceil(e - EPS)
	return hp, max(0, hp - e), was - e
end

return BossFloor
