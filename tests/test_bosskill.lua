-- D-BOSS-60: which attacks may take a boss's last HP: the atkp row's Flags bit 0x20 (EXE), read off the row the hit path hands
-- on (sv_combat.lua, sv_magic.lua, sv_shots.lua, sv_limit.lua -> sv_boss.lua takeHit).
-- Opt-in, a real build's tables: KH2SORA_GENDIR = its lua/kh2sora/gen (never git).
local check = require("lib.check")
local BossHits = require("kh2sora.core.bosshits")

check.run("kills: Flags bit 0x20 whatever else is set; a row without Flags is not KH2's: nil", function()
	for f, want in pairs({ [0] = false, [1] = false, [16] = false, [31] = false, [64] = false, [32] = true, [33] = true, [48] = true, [255] = true }) do
		check.eq(BossHits.kills({ flags = f }), want, "flags " .. f)
	end
	check.eq(BossHits.kills({ power = 100 }), nil)
	check.eq(BossHits.kills(setmetatable({ str_add = 2 }, { __index = { flags = 32 } })), true, "Berserk Charge's view of a row")
end)

local dir = os.getenv("KH2SORA_GENDIR")
if dir then
	local function gen(n) return dofile(dir .. "/" .. n .. ".lua") end
	-- the rows of an id: "yes" all may, "no" none, "some"
	local function of(rows)
		local y, n = 0, 0
		for _, r in pairs(rows) do
			local k = BossHits.kills(r)
			check.eq(k ~= nil, true, "the build carries Flags")
			if k then y = y + 1 else n = n + 1 end
		end
		return y == 0 and "no" or n == 0 and "yes" or "some"
	end
	local function all(what, t, want, ids)
		for _, id in ipairs(ids) do check.eq(of(t[id].subs or t[id]), want, what .. " atkp " .. id) end
	end
	check.run("real tables: Sora's finishers, spells and Limits may, his plain swings may not", function()
		for _, f in ipairs({ "combat", "valor_combat", "wisdom_combat", "limit_combat", "master_combat", "final_combat", "anti_combat" }) do
			local t = gen(f).atkp
			all("plain swing", t, "no", { 126, 127, 128, 147, 131, 132, 890, 968, 909, 1131, 963, 1882, 1007, 1898, 1899, 1581, 1582, 1583, 1896, 1897, 1869 })
			all("finisher", t, "yes", { 129, 130, 133, 134, 170, 876, 911, 912, 854, 967, 915, 916, 917, 927, 1901, 1903 })
			all("Limit's plain part", t, "no", { 1839, 125 })
			all("Limit", t, "yes", { 1857, 1858, 1859, 1860, 1861, 1862, 1866, 1867, 1870, 1871, 1872, 1877, 1878, 1879, 1883, 1889, 1890, 1895 })
			all("Anti", t, "no", { 456, 457, 458, 474, 477, 542, 549, 553, 555 }); all("Anti", t, "yes", { 478, 538, 554, 556 })
		end
		local shot = gen("wisdom_combat").shot
		check.eq(BossHits.kills(shot[0]), false, "a bullet"); check.eq(BossHits.kills(shot[768]), true); check.eq(BossHits.kills(shot[1280]), true)
		local m = gen("magic").atkp
		all("Fire, Blizzard, Thunder, Reflect's burst", m, "yes", { 502, 248, 249, 250, 251, 574, 576, 578, 667, 668, 669 }); all("Magnet", m, "no", { 658, 976 })
	end)
	check.run("real tables: Roxas' own rows and The End's strike (1839)", function()
		local t = gen("boss_roxas").atkp
		check.eq(of(t[1839].subs), "no", "The End does not end him")
	end)
end
