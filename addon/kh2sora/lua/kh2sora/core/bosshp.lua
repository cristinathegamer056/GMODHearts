-- Sora's max HP in a boss fight from his level (boss fix wave A1, user 2026-12-21 "Bonus HP up to that point";
-- our notes D-BOSS-13). The level's KH2 HP (core/soralevel.lua stats().hp = gen hpl[L]: plrp HP + the bonus levels
-- earned by then) becomes each fighter's GMod max health the way Sora's own is made (core/damage.lua Damage.sora_max:
-- x kh2sora_hp_scale x the host's kh2sora_hp_max / 100, as sv_combat.lua's ApplySoraHp), at the fight's start; every way
-- out puts it back once (sv_boss.lua: out dead / left / model / ring, then won / lost / left / error / switch off).
-- Health keeps its share of the max both ways (Damage.keep_share: no free heal, never killed by it; dead stays dead).
-- Pure: no GMod globals; a player is an adapter { max = fn() -> n, hp = fn() -> n, set = fn(max, hp) }.
-- Under GMod: include("kh2sora/core/bosshp.lua"); LuaJIT: require("kh2sora.core.bosshp").
--
--   BossHp.new() -> ledger                    one per fight
--   BossHp.target(kh2hp, hp_max, scale) -> GMod max (Damage.sora_max)
--   BossHp.apply(led, id, p, max, sora) -> bool   saves p's max (and whether he had Sora's HP, sora) once per id
--   BossHp.back(saved, sora_now, sora_max_now[, plain]) -> the max to put back: Sora's HP now = his normal max now (a host change
--       during the fight counts); he lost Sora's HP during it (a model change) = plain, the server's own before he was Sora (what
--       ApplySoraHp(false) gives; none kept: BossHp.SANDBOX); never had it = his own saved max
--   BossHp.restore(led, id, p|nil, sora_now, sora_max_now[, plain]) -> the max put back | nil (no record; p nil = he left: dropped)
--   BossHp.restore_all(led, getp(id), sora_now(id), sora_max_now) -> how many were put back
--   BossHp.ids(led) -> the ids still held
local Damage
if include then Damage = include("kh2sora/core/damage.lua") else Damage = require("kh2sora.core.damage") end

local BossHp = {}

BossHp.SANDBOX = 100 -- GMod's own player class max health

function BossHp.new() return {} end

function BossHp.target(kh2hp, hp_max, scale) return Damage.sora_max(kh2hp, hp_max, scale) end

function BossHp.apply(led, id, p, max, sora)
	if led[id] or not p then return false end
	local old = p.max()
	led[id] = { max = old, sora = sora and true or false }
	local hp = p.hp()
	p.set(max, hp > 0 and math.min(max, Damage.keep_share(hp, old, max)) or hp)
	return true
end

function BossHp.back(saved, sora_now, sora_max_now, plain)
	if sora_now then return sora_max_now end
	if saved.sora then return plain or BossHp.SANDBOX end
	return saved.max
end

function BossHp.restore(led, id, p, sora_now, sora_max_now, plain)
	local saved = led[id]
	if not saved then return nil end
	led[id] = nil
	if not p then return nil end
	local back = BossHp.back(saved, sora_now, sora_max_now, plain)
	local hp, cur = p.hp(), p.max()
	p.set(back, hp > 0 and math.min(back, Damage.keep_share(hp, cur, back)) or hp)
	return back
end

function BossHp.restore_all(led, getp, sora_now, sora_max_now)
	local n = 0
	for _, id in ipairs(BossHp.ids(led)) do
		if BossHp.restore(led, id, getp(id), sora_now(id), sora_max_now) then n = n + 1 end
	end
	return n
end

function BossHp.ids(led)
	local out = {}
	for id in pairs(led) do out[#out + 1] = id end
	table.sort(out)
	return out
end

return BossHp
