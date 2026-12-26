-- core/bosshp.lua (boss fix wave A1, D-BOSS-13): Sora's max HP in a boss fight from his level (gen/soralevel.lua hpl,
-- KH2's plrp HP + the bonus levels earned), applied to every fighter at the fight's start and put back on every way
-- out (dead / left / model / ring, won / lost / error / switch off). Made-up numbers, fake players (no GMod).
local check = require("lib.check")
local BossHp = require("kh2sora.core.bosshp")
local Damage = require("kh2sora.core.damage")

local function mk(max, hp)
	local p = { m = max, h = hp }
	p.a = { max = function() return p.m end, hp = function() return p.h end, set = function(m, h) p.m, p.h = m, h end }
	return p
end

check.run("target: the level's KH2 HP through the host's kh2sora_hp_max and kh2sora_hp_scale, as Sora's normal HP", function()
	check.eq(BossHp.target(105, 100, 5), Damage.sora_max(105, 100, 5))
	check.eq(BossHp.target(105, 100, 5), 525)
	check.eq(BossHp.target(105, 200, 1), 210)
end)

check.run("4 fighters: each gets the level's max, keeps his share of health (no free heal), is put back once", function()
	local led = BossHp.new()
	local f = { mk(100, 100), mk(100, 50), mk(100, 100), mk(100, 1) }
	for i, p in ipairs(f) do check.eq(BossHp.apply(led, i, p.a, 525, true), true) end
	check.eq(f[1].m, 525); check.eq(f[1].h, 525)
	check.eq(f[2].m, 525); check.eq(f[2].h, 263, "half stays half")
	check.eq(f[4].h, 5)
	check.eq(BossHp.apply(led, 1, f[1].a, 999, true), false, "a second apply for one fighter is ignored")
	check.eq(f[1].m, 525)
	check.eq(#BossHp.ids(led), 4)
	-- each way out, one fighter each
	f[2].h = 0 -- dead
	check.eq(BossHp.restore(led, 2, f[2].a, true, 100), 100)
	check.eq(f[2].m, 100); check.eq(f[2].h, 0, "dead stays dead")
	check.eq(BossHp.restore(led, 2, f[2].a, true, 100), nil, "only once")
	check.eq(BossHp.restore(led, 3, nil, false, 100), nil, "left (no player): the record is dropped") -- left
	check.eq(#BossHp.ids(led), 2)
	f[4].h = 525
	check.eq(BossHp.restore(led, 4, f[4].a, false, 100), 100, "model: no longer Sora = sandbox's 100") -- model
	check.eq(f[4].h, 100)
	f[1].h = 262 -- won / lost / error / switch off: the rest at once
	local n = BossHp.restore_all(led, function(id) return f[id] and f[id].a end, function() return true end, 100)
	check.eq(n, 1); check.eq(f[1].m, 100); check.eq(f[1].h, 50)
	check.eq(#BossHp.ids(led), 0)
end)

check.run("back: Sora now = his normal max now (a host change during the fight counts); was not Sora = his own old max", function()
	check.eq(BossHp.back({ max = 100, sora = true }, true, 250), 250)
	check.eq(BossHp.back({ max = 100, sora = true }, false, 250), BossHp.SANDBOX)
	check.eq(BossHp.back({ max = 100, sora = true }, false, 250, 200), 200, "the server's own, kept when he became Sora")
	local led, p = BossHp.new(), mk(100, 50)
	BossHp.apply(led, 1, p.a, 300, true); check.eq(BossHp.restore(led, 1, p.a, false, 100, 200), 200); check.eq(p.m, 200); check.eq(p.h, 100)
	check.eq(BossHp.back({ max = 140, sora = false }, false, 250), 140)
	check.eq(BossHp.back({ max = 140, sora = false }, true, 250), 250)
end)

check.run("a health over the max after the put-back is cut, under 1 never from the put-back", function()
	local led = BossHp.new()
	local p = mk(100, 100)
	BossHp.apply(led, 7, p.a, 50, true)
	check.eq(p.h, 50)
	p.h = 1
	BossHp.restore(led, 7, p.a, true, 1000)
	check.eq(p.m, 1000); check.eq(p.h, 20)
end)
