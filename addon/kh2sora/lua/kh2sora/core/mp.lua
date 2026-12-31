-- KH2's MP pool and MP Charge, shared by Magic and Limit (magic task 1 = limit task 6). Pure: no GMod globals; one pool
-- m = { mp, max, charge, total } per player, kept by sv_mp.lua. Times in GFR (KH2 frames, 60 a second), MP whole points.
--
-- Rules:
--   Max: a new game has Params.mpStart (DATA 00battle plrp Character 1 Id 0); here kh2sora_mp_max, MAX_LO..MAX_HI (user
--     decision 2). A lowered max clamps the MP; a raised one keeps it.
--   Usable: any MP, 0 included (EXE); never while MP Charge runs.
--   Spend (EXE, at a spell's cast frame EXE): mp - cost > 0: that;
--     = 0: 0 and no charge; < 0: 0 and MP Charge. Cost MP.ALL (the byte 255 of Cure, DATA 03system cmd 52 / 125 / 126):
--     always all the MP, always MP Charge, whatever the max is.
--   MP Charge: Params.mpChargeTime (DATA prty MpChargeTime) at Params.mpChargeRate a GFR (EXE; `rate` = the
--     MP Haste hook of a later stage); nothing comes back before the end, then the MP is full. Paused while a Limit runs
--     (EXE).
--   Refund (Limit's refused start, our queue, not a KH2 rule): what the last spend took comes back, once, and the charge it
--     started is dropped.
--   Fill: full MP (a Drive Form's entry, EXE via Kairi); it also ends a running charge (GUESS-light).
local MP = {}

local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end

MP.ALL = 255 -- DATA 03system cmd 52 / 125 / 126 Cost
MP.MAX_LO, MP.MAX_HI = 10, 999 -- the kh2sora_mp_max range (project decision 2, not a KH2 value)

local function clampMax(n)
	n = math.floor(tonumber(n) or Params.mpStart.value)
	return math.max(MP.MAX_LO, math.min(MP.MAX_HI, n))
end

function MP.new(max)
	max = clampMax(max)
	return { mp = max, max = max, charge = 0, total = 0, paid = 0 }
end

function MP.set_max(m, n)
	m.max = clampMax(n)
	m.mp = math.min(m.mp, m.max)
end

-- debug (kh2sora_dbg_mp n): the MP itself; ends a charge
function MP.set(m, n)
	m.mp = math.max(0, math.min(m.max, math.floor(n)))
	m.charge, m.total, m.paid = 0, 0, 0
end

function MP.fill(m) MP.set(m, m.max) end

-- MP from a hit he took (MP Rage, magic 2): -> what was added; nothing while MP Charge runs (EXE)
function MP.gain(m, n)
	if m.charge > 0 or n <= 0 then return 0 end
	local to = math.min(m.max, m.mp + n)
	local add = to - m.mp
	m.mp = to
	return add
end

function MP.charging(m) return m.charge > 0 end

-- -> true, or nil, "charge"
function MP.usable(m)
	if m.charge > 0 then return nil, "charge" end
	return true
end

-- less MP than the cost (KH2's orange command); Cure is never below. limit = a Limit's command: KH2 compares its 255 as a number too (EXE)
function MP.below(m, cost, limit)
	return (limit or cost ~= MP.ALL) and m.mp < cost
end

-- -> true when this spend started MP Charge
function MP.spend(m, cost)
	if m.charge > 0 then -- cannot happen past MP.usable: the charge runs on
		m.paid = 0
		return false
	end
	local left = cost == MP.ALL and -1 or m.mp - cost
	m.paid = math.min(m.mp, cost == MP.ALL and m.mp or cost)
	m.mp = math.max(0, left)
	if left >= 0 then return false end
	m.total = Params.mpChargeTime.value
	m.charge = m.total
	return true
end

function MP.refund(m, cost, started_charge)
	if started_charge then m.charge, m.total = 0, 0 end
	m.mp = math.min(m.max, m.mp + (cost == MP.ALL and m.paid or math.min(m.paid or 0, cost)))
	m.paid = 0
end

-- gfr elapsed -> true once, when the charge ends (mp = max)
function MP.tick(m, gfr, paused, rate)
	if m.charge <= 0 or paused then return false end
	m.charge = m.charge - gfr * (rate or Params.mpChargeRate.value)
	if m.charge > 1e-6 then return false end
	m.charge, m.total = 0, 0
	m.mp = m.max
	return true
end

-- what the gauge shows: -> fraction 0..1, charging
function MP.shown(m)
	if m.charge > 0 then return 1 - m.charge / m.total, true end
	return m.mp / m.max, false
end

-- the charge still to run as a fraction for the NW2 var: steps of 1/200 (15 GFR) so it is not sent every tick; 0 only
-- when nothing charges
function MP.net_charge(m)
	if m.charge <= 0 then return 0 end
	return math.max(1, math.ceil(m.charge / m.total * 200 - 1e-9)) / 200
end

return MP
