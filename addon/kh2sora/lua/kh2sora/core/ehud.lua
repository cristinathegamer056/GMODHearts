-- KH2's enemy HP bar for the locked target (HUD plan H3 task 19). Pure: no GMod globals (kind asks the entity's own
-- methods). Under GMod: local Ehud = include("kh2sora/core/ehud.lua"). 1 HUD unit = 1 health; ehudBarHp health = one bar
-- (EXE; user 2026-12-15: KH2 HP = GMod health here).
--   Ehud.kind(ent) -> "player" | "npc" | "nextbot" | "boss" | "other"
--   Ehud.shows(kind, pvp, duel_opp) -> bool      NPCs and NextBots always, players with kh2sora_pvp or as my duel opponent
--   Ehud.seen(rec, hp, max) -> max               the max the bar shows (server; rec = {} kept per entity): the reported one, or the
--                                                highest health seen if that is more (SetHealth without SetMaxHealth, NextBots that
--                                                report none). Forgotten when the reported max changes or the entity lives again.
--                                                0 = no health at all: no bar
--   Ehud.track(st, id, hp, max) -> ev | nil      the target's newest health. ev = "new" (another target: no ghost) | "hit" (the
--                                                HP before it = the ghost, restarted by every hit) | "heal" (ghost gone) | "max".
--                                                max <= 0 (NextBots that report none): the highest health seen so far
--   Ehud.view(st, out, fit) -> out = { bars, cur, top (0-based bar numbers), len, fill (units), second (the faint strip behind),
--                                 pips (bars behind the top one, at most ehudPipMax), pips_on (the first n are full),
--                                 pips_lost (pips pips_on + 1 .. n were lost by the last hit), ghost = units | nil }
--                                 fit (a boss, ours, D-HUD-71): more bars than there are pips for (each further fighter gives him
--                                 65 % more health) are drawn as the top bar and ehudPipMax pips, so every bar he loses is seen
--   Ehud.ghost_end(st)                           the ghost's animation is over (ag 41 / 46 carry its whole timing)
--   Ehud.reset(st)                               no target
--   Ehud.should_send(last, now, id, hp, max) -> bool   last = { id, hp, max, t }; id 0 = none. Another target: at once;
--                                                new health: at most ehudRate times a second
local Params
if include then Params = include("kh2sora/core/params.lua") else Params = require("kh2sora.core.params") end

local Ehud = {}
local BAR, FULL = Params.ehudBarHp.value, Params.ehudFull.value
local PIPS, RATE = Params.ehudPipMax.value, Params.ehudRate.value

function Ehud.kind(ent)
	if ent:IsPlayer() then return "player" end
	if ent:IsNPC() then return "npc" end
	if ent.IsNextBot and ent:IsNextBot() then return "nextbot" end
	if ent.kh2sora_mob then return "npc" end -- (Heartless, Nobodies: the enemy bar; sv_mob.lua keeps their Health)
	if ent.kh2sora_boss then return "boss" end -- (his bar is cl_bosshud.lua's, locked or not: Ehud.shows says no)
	return "other"
end

function Ehud.shows(kind, pvp, duel_opp)
	if kind == "player" then return (pvp or duel_opp) and true or false end
	return kind == "npc" or kind == "nextbot"
end

function Ehud.reset(st)
	st.id, st.hp, st.max, st.ghost = nil, nil, nil, nil
end

function Ehud.seen(rec, hp, max)
	if max ~= rec.max or (hp > 0 and rec.hp <= 0) then rec.high = 0 end
	rec.max, rec.hp, rec.high = max, hp, math.max(rec.high, hp, max, 0)
	return rec.high
end

function Ehud.track(st, id, hp, max)
	local new = id ~= st.id
	if max <= 0 then max = math.max(hp, 1, not new and st.max or 1) end
	hp = math.max(0, math.min(hp, max))
	local h0, m0 = st.hp, st.max
	st.id, st.hp, st.max = id, hp, max
	if new then
		st.ghost = nil
		return "new"
	end
	if hp < h0 then
		st.ghost = h0
		return "hit"
	end
	if hp > h0 then
		st.ghost = nil
		return "heal"
	end
	return max ~= m0 and "max" or nil
end

-- 0-based bar number of a health value, and what it fills of that bar (EXE: (HP - 1) / 200)
local function bar(hp)
	if hp <= 0 then return 0, 0 end
	local n = math.floor((hp - 1) / BAR)
	return n, hp - n * BAR
end

function Ehud.view(st, out, fit)
	local hp, max, was = st.hp, st.max, st.ghost
	local most = (PIPS + 1) * BAR
	if fit and max > most then
		local s = most / max
		hp, was, max = math.ceil(hp * s), was and math.ceil(was * s), most
	end
	local cur, fill = bar(hp)
	local top, rest = bar(max)
	out.bars, out.cur, out.top, out.fill = top + 1, cur, top, fill
	out.len = cur == top and rest or FULL
	out.second = cur == top and top > 0
	out.pips = math.min(top, PIPS)
	out.pips_on = math.min(cur, out.pips)
	out.pips_lost, out.ghost = out.pips_on, nil
	if was then
		local gb, gf = bar(was)
		out.ghost = gb == cur and gf or FULL
		out.pips_lost = math.max(out.pips_on, math.min(gb, out.pips))
	end
	return out
end

function Ehud.ghost_end(st) st.ghost = nil end

function Ehud.should_send(last, now, id, hp, max)
	if id ~= last.id then return true end
	if id == 0 or (hp == last.hp and max == last.max) then return false end
	return now - last.t >= 1 / RATE
end

return Ehud
