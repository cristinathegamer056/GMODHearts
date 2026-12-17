-- KH2 Anti Form: the roll and Anti's own rules as pure logic (anti task 3; our notes 1 / 4).
-- SERVER ONLY (sv_anti.lua): not sent to clients. The client never rolls; it reads the form the server queued (DriveReq).
-- Under GMod: local Anti = include("kh2sora/core/anti.lua").
--   Anti.rng(seed) -> { seed }                    KH2's generator; seed cut to 32 bits, 0 -> 1 (0 stays 0 for ever: GUESS)
--   Anti.rand100(rng) -> 0..99                    seed = seed x 0x10DCD (32 bits), seed / 0x28F5C29 (EXE)
--   Anti.chance(pts) -> percent                   25 from 10 points, 10 from 5, else 0 (DATA 00battle fmlv form 6)
--   Anti.roll(st, chosen, battle, rng, opt) -> form, log   KH2's form choice (EXE), once per accepted Drive.
--     st = { pts } is changed. By the chosen form's row (Forms.DEFS[chosen].anti; a form that is not built has no row):
--       { sub = n } (Final)           points - n, not under 0; no roll
--       { add = n } (forms 1..4)      chance from the points BEFORE this Drive; one roll; points + n; Anti when the roll is
--                                     under the chance AND battle is true, then points - 6 (sstm AntiFormSubCount), not under 0
--       none                          nothing; log = nil
--     opt.has_anti = true: this server can draw and move Anti. Anything else: a hit keeps the chosen form and only the
--       + n counts (log.nodata).
--     opt.force: chance 100, battle still needed. KH2 does this with the ability Light & Darkness (541; not built). Here
--       only the dev command kh2sora_dbg_antiforce sets it.
--     KH2 also multiplies the chance by the mission's byte (EXE; no mission = x1: always, in GMod) and needs
--       both friends in the party (EXE): here they count as always there (project decision; our notes).
--     log = { chosen, pts0, chance, r (-1 = no roll), battle, form, pts1, nodata }
--   Anti.damage(d, unit) -> damage taken in Anti  x1.5, cut to a whole number (EXE). unit = GMod HP per KH2
--     point for a Keyblade hit (kh2sora_hp_scale): KH2 cuts in its own points. Other damage: whole GMod HP, but under 1 HP
--     only x1.5 (GMod adds fractions up; cutting them would make burn damage nothing: GUESS).
--   Anti.heal_clamp(base, hp) -> base, back | nil  no healing in Anti: hp above the lowest seen -> back = what to set it to
--     (PUBLIC khwiki; every rise: project decision)
--   Anti.weapon_back(saved, owns) -> class | nil   the weapon put away on entering, only while he still has it
local Params, Forms
if include then
	Params = include("kh2sora/core/params.lua")
	Forms = include("kh2sora/core/forms.lua")
else
	Params = require("kh2sora.core.params")
	Forms = require("kh2sora.core.forms")
end

local Anti = {}

local TWO32 = 2 ^ 32

local function P(k)
	return Params[k].value
end

function Anti.rng(seed)
	seed = math.floor(tonumber(seed) or 1) % TWO32
	return { seed = seed == 0 and 1 or seed }
end

function Anti.rand100(rng)
	rng.seed = (rng.seed * P("antiLcgMul")) % TWO32 -- below 2^53: exact in a double
	return math.floor(rng.seed / P("antiLcgDiv"))
end

function Anti.chance(pts)
	for _, row in ipairs(P("antiChance")) do
		if pts >= row.pts then return row.pct end
	end
	return 0
end

function Anti.roll(st, chosen, battle, rng, opt)
	local d = Forms.DEFS[chosen]
	local rule = d and d.anti
	if not rule or rule.is then return chosen, nil end
	local log = { chosen = chosen, pts0 = st.pts, chance = 0, r = -1, battle = battle == true, form = chosen, nodata = false }
	if rule.sub then
		st.pts = math.max(0, st.pts - rule.sub)
	elseif rule.add then
		log.chance = opt and opt.force and 100 or Anti.chance(st.pts)
		log.r = Anti.rand100(rng)
		st.pts = st.pts + rule.add
		if log.r < log.chance and log.battle then
			if opt and opt.has_anti == true then
				log.form = Forms.ID.anti
				st.pts = math.max(0, st.pts - P("antiFormSubCount"))
			else
				log.nodata = true
			end
		end
	end
	log.pts1 = st.pts
	return log.form, log
end

function Anti.damage(d, unit)
	if d <= 0 then return d end
	local rate = P("antiFormDamageRate")
	if unit and unit > 0 then
		return math.floor(d / unit * rate + 1e-6) * unit -- 1e-6: d / unit is a whole number but for float noise
	end
	if d < 1 then return d * rate end
	return math.floor(d * rate)
end

function Anti.heal_clamp(base, hp)
	if base and hp > base then return base, base end
	return hp, nil
end

function Anti.weapon_back(saved, owns)
	if saved and owns(saved) then return saved end
	return nil
end

return Anti
