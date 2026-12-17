-- The Aerial Dodge's row in the ability screen, through the real Move hook in both realms (samples of the adodgerow
-- review, 2026-12-15): jump, jump again; "level/refusal" of the second press. kh2sora_abil = the player's loadout
-- (item 102 = the Aerial Dodge's first level).
local check = require("lib.check")
local H = require("lib.move_harness")

-- o = { row = loadout string, feat, lv = Master's level, hud, form = form id | nil }
local function dodge(server, o)
	local drive = o.form and 1 or 0
	local r = H.realm({ server = server, cvars = { kh2sora_feature_aerialdodge = o.feat or 1, kh2sora_master_level = o.lv or 3,
		kh2sora_feature_hud = o.hud or 1, kh2sora_feature_drive = drive, kh2sora_feature_master = drive } })
	local K = r.env.KH2Sora
	local roll = K.RollLevel -- the harness's own
	r.env.include("kh2sora/sh_abil.lua")
	K.RollLevel = roll
	r.ply.GetNW2String = function(s, k, d) return s.nw2[k] or d end
	r.ply.nw2.kh2sora_abil = o.row
	if o.form then
		for _ = 1, 5 do r:cmd({}) end
		r.ply:SetKS_form(o.form)
	end
	local got, ref
	local function run(n, keys)
		for _ = 1, n do
			for _, s in ipairs(r:cmd({ keys = keys })) do got, ref = got or s.ev.adodge, ref or s.ev.adodge_refused end
		end
	end
	run(10, 0); run(25, H.IN.JUMP); run(3, 0); run(3, H.IN.JUMP)
	if o.form then check.eq(r.ply:GetKS_form(), o.form, "still in the form") end
	return tostring(got) .. "/" .. tostring(ref)
end

for _, server in ipairs({ true, false }) do
	local realm = server and "server" or "client"
	check.run("test_adodge_row_base_" .. realm, function()
		local function is(o, want, what) check.eq(dodge(server, o), want, what) end
		is({ row = "102=1" }, "1/nil", "row on: LV1 at Master LV3")
		is({ row = "102=1", lv = 7 }, "3/nil", "LV3 at Master LV7")
		is({ row = "102=0" }, "nil/off", "row off")
		is({ row = "539=1" }, "1/nil", "a loadout saved before the row existed: on")
		is({ row = "102=1", lv = 1 }, "nil/level", "Master LV1: not learned")
		is({ row = "102=0", feat = 0, lv = 7 }, "nil/nil", "feature off: nothing, not even a refusal")
		is({ row = "102=0", hud = 0 }, "1/nil", "no ability screen: the row does not count")
	end)
	check.run("test_adodge_row_master_" .. realm, function() -- EXE: in a form only the form's own growth items count
		local function is(o, want, what) o.form = 4; check.eq(dodge(server, o), want, what) end
		is({ row = "102=1" }, "2/nil", "Master LV3's own level")
		is({ row = "102=0" }, "2/nil", "row off: Master keeps it")
		is({ row = "102=0", feat = 0 }, "2/nil", "feature off too")
	end)
end
