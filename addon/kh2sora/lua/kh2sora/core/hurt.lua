-- KH2 base Sora's damage response, pure maths (Ref 8.1-8.9): reaction class, flinch push, blow (sent flying).
-- Under GMod: local Hurt = include("kh2sora/core/hurt.lua"). The state machine part is Loco's hurt modes.
--
-- Port of Dusklight Hearts core\kh2hurt.cpp (read-only): flinch_power / blow_speeds / push_* / blow_*. Its Twilight
-- Princess hit mapping is dropped (the GMod glue maps a hit to react / ks1 / ks2). Every number is a Params row.
--   Hurt.class(react) -> 0..6       the reaction class of an atkp EnemyReaction id (Ref 8.1 table)
--   Hurt.flinch_power(ks1, react) -> P     KS1 or HitBackSmall when 32767; x 0.5 for react 0x0C / 0x0D (Ref 8.2)
--   Hurt.blow_speeds(ks1, ks2) -> up, out  cm/GFR; 32767 = default; both 0 = defaults (Ref 8.4)
--   Hurt.push_start(P) -> push { v, total, frames };  Hurt.push_step(push) -> cm   one 2-GFR step: per GFR move v,
--       v *= 0.9, stop below 1 (P 200: 38 cm in the first step)
--   Hurt.blow_start(up, out) -> blow { vxz, vy, minxz, x, y, frames }
--   Hurt.blow_step(blow, G, fallMax) -> dxz, dy   one 2-GFR step, order Ref 8.8: brake (xz floor, up x0.8 while rising),
--       + G once, FallMax, move v x 2
--   Hurt.from_front(fx, fz, dx, dz) -> bool       dot(facing, hit dir) < 0 (EXE)
--   Hurt.anim(mode, front, low) -> motion name for a hurt mode
local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end

local Hurt = {}

local function P(k)
	return Params[k].value
end

-- Ref 8.1 table (EXE). Anything else = 0 (damage only).
local CLASS = {
	[1] = 1, [0x0C] = 1,
	[2] = 2,
	[3] = 3, [6] = 3, [8] = 3, [10] = 3, [0x0D] = 3, [0x10] = 3, [0x12] = 3,
	[4] = 4, [7] = 4, [9] = 4, [0x0B] = 4, [0x0F] = 4, [0x11] = 4,
	[5] = 5,
	[0x0E] = 6, -- own class (Ref 8.1: motions 23 / 24 + push); Sora has no such slots, Loco treats it as 3
}

-- repel work: not a KH2 EnemyReaction but a code of ours in the hit queue: the owner of a blocked swing rebounds (Loco.wall, EXE)
Hurt.REBOUND = 0x100

function Hurt.class(react)
	return CLASS[react] or 0
end

function Hurt.flinch_power(ks1, react)
	local p = (ks1 == nil or ks1 >= P("ksDefault")) and P("hitBackSmall") or ks1
	if react == 0x0C or react == 0x0D then
		p = p * P("hitPushHalf")
	end
	return p
end

function Hurt.blow_speeds(ks1, ks2)
	local d = P("ksDefault")
	ks1, ks2 = ks1 or d, ks2 or d
	local zero = ks1 == 0 and ks2 == 0
	local up = (zero or ks1 >= d) and P("blowUp") or ks1
	local out = (zero or ks2 >= d) and P("blowSpeed") or ks2
	return up, out
end

function Hurt.push_start(power)
	return { v = power * P("pushFactor"), total = 0, frames = 0 }
end

function Hurt.push_step(p)
	local d = 0
	for _ = 1, P("physStep") do
		if math.abs(p.v) < P("pushStop") then
			p.v = 0
			break
		end
		d = d + p.v
		p.v = p.v * P("pushDecay")
		p.frames = p.frames + 1
	end
	p.total = p.total + d
	return d
end

function Hurt.blow_start(up, out)
	return { vxz = out, vy = up, minxz = math.abs(out) * P("blowMinXZ"), x = 0, y = 0, frames = 0 }
end

function Hurt.blow_step(b, G, fallMax)
	local k = P("blowBrakeXZ")
	if b.vxz >= 0 then
		b.vxz = math.max(b.vxz * k, b.minxz)
	else
		b.vxz = math.min(b.vxz * k, -b.minxz)
	end
	if b.vy > 0 then
		b.vy = b.vy * P("blowBrakeUp")
	end
	b.vy = b.vy - G
	if b.vy < -fallMax then
		b.vy = -fallMax
	end
	local step = P("physStep")
	local dxz, dy = b.vxz * step, b.vy * step
	b.x, b.y, b.frames = b.x + dxz, b.y + dy, b.frames + step
	return dxz, dy
end

function Hurt.from_front(fx, fz, dx, dz)
	return fx * dx + fz * dz < 0
end

local ANIM = {
	flinch = { [true] = { [false] = "flinch_f", [true] = "flinch_f_low" },
		[false] = { [false] = "flinch_b", [true] = "flinch_b_low" } },
	airflinch = { [true] = { [false] = "airflinch_f", [true] = "airflinch_f" },
		[false] = { [false] = "airflinch_b", [true] = "airflinch_b" } },
	blow = { [true] = { [false] = "blow_f", [true] = "blow_f" }, [false] = { [false] = "blow_b", [true] = "blow_b" } },
	airwall = { [true] = { [false] = "airwall", [true] = "airwall" }, [false] = { [false] = "airwall", [true] = "airwall" } },
	blowland = { [true] = { [false] = "blow_f_land", [true] = "blow_f_land" },
		[false] = { [false] = "blow_b_land", [true] = "blow_b_land" } },
}

function Hurt.anim(mode, front, low)
	local t = ANIM[mode]
	return t and t[front and true or false][low and true or false] or nil
end

return Hurt
