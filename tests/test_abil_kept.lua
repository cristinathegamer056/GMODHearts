-- sh_abil.lua AbilKept: his ability set and its limits are kept between ticks (mover speed). Whatever they are made of may change at any moment: what is kept
-- must be what working it out anew gives, and nobody may write into it.
local check = require("lib.check")
local X = require("lib.move_world")
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end
local KB = { ["kh2sora/gen/keyblades.lua"] = { ["10"] = { ability = 0xA2 }, n0 = { ability = 0x189 } } }

local function deep(a, b, l)
	if type(a) ~= "table" then return check.eq(b, a, l) end
	check.eq(type(b), "table", l)
	for k, v in pairs(a) do deep(v, b[k], l .. "." .. tostring(k)) end
	for k in pairs(b) do check.eq(a[k] ~= nil, true, l .. " has " .. tostring(k) .. " too many") end
end

check.run("kept = worked out anew, whatever changes in between, on both sides", function()
	for _, server in ipairs({ true, false }) do
		local c = {} for k, v in pairs(cv) do c[k] = v end
		local W = X.new({ server = server, cv = c, gen = KB })
		local K, env = W.K, W.env
		local Abil, Forms, Menu = env.include("kh2sora/core/abil.lua"), env.include("kh2sora/core/forms.lua"), env.include("kh2sora/core/abilmenu.lua")
		local all = {}
		for n, d in pairs(Abil.DEFS) do if d.cat or d.growth then all[n] = d.max or 1 end end
		local SETS = { "", Menu.encode(Menu.new_loadout(all)), Menu.encode(Menu.new_loadout({ comboplus = 1, highjump = 0 })), "nonsense", "" }
		local p = { W:player({ pos = { 0, 0, 0 } }), W:player({ pos = { 500, 0, 0 } }) }
		local CH = { "kh2sora_feature_hud", "kh2sora_feature_abilities_a", "kh2sora_feature_abilities_b", "kh2sora_feature_abilities_c", "kh2sora_feature_support", "kh2sora_feature_mpabil", "kh2sora_feature_keyblades",
			"kh2sora_ability_comboplus", "kh2sora_ability_slapshot", "kh2sora_ability_mprage", "kh2sora_ability_finishingplus", "kh2sora_ability_explosion" }
		local seed, news, last = 5, 0, {}
		local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n end
		for step = 1, 600 do
			local q, w = p[rnd(2) + 1], rnd(6)
			if w == 0 then q.nw2.kh2sora_abil = SETS[rnd(#SETS) + 1]
			elseif w == 1 then local n = CH[rnd(#CH) + 1] W.cv[n] = rnd(3)
			elseif w == 2 then q.nw2.kh2sora_kb = ({ "00", "10", "n0" })[rnd(3) + 1]
			elseif w == 3 then q:SetKS_form(rnd(8)) end
			W:cmd(q, { keys = rnd(2) * X.IN.ATTACK, fwd = 10000 * rnd(2) })
			for i, x in ipairs(p) do
				local k, set = K.AbilKept(x), K.AbilSet(x)
				deep(set, k.set, "set " .. step); deep(Abil.limits(set), k.limits, "limits " .. step)
				for id in pairs(Forms.DEFS) do deep(Forms.limits(id, set), k.forms[id], "form " .. id .. " " .. step) end
				check.eq(k.forms[99], nil)
				if last[i] ~= k then news = news + 1 end
				last[i] = k
				check.eq(K.AbilKept(x), k, "nothing changed: the same table")
			end
			W:tick()
		end
		check.eq(news > 100 and news < 700, true, "made anew " .. news .. " times of 1200")
	end
end)
