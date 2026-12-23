local check = require("lib.check")
local SndEvent = require("kh2sora.core.sndevent")

-- gen/combat.lua atkp rows (DATA 00battle atkp +0x1c): "sound" = bank * 1000 + index, -1 = none
check.run("a Keyblade hit: atkp sound 500000 + n gives se500 index n", function()
	check.eq(SndEvent.hit_index({ sound = 500000 }, true), 0)
	check.eq(SndEvent.hit_index({ sound = 500003 }, true), 3)
	check.eq(SndEvent.hit_index({ sound = 500009 }, true), 9)
end)

check.run("atkp sound -1: no hit sound (the row has none)", function()
	local n, why = SndEvent.hit_index({ sound = -1 }, true)
	check.eq(n, nil)
	check.eq(why, "none")
end)

check.run("another bank (587000, 590000): not se500, no hit sound", function()
	local n, why = SndEvent.hit_index({ sound = 587002 }, true)
	check.eq(n, nil)
	check.eq(why, "bank")
	check.eq((SndEvent.hit_index({ sound = 590000 }, true)), nil)
	check.eq((SndEvent.hit_index({ sound = 501000 }, true)), nil)
	check.eq((SndEvent.hit_index({ sound = 499999 }, true)), nil)
end)

check.run("no atkp row or no sound field (no gen/combat.lua): se500 #0 (Kairi's fallback)", function()
	check.eq(SndEvent.hit_index(nil, true), 0)
	check.eq(SndEvent.hit_index({ power = 25 }, true), 0)
	check.eq(SndEvent.hit_index({ sound = "x" }, true), 0)
end)

check.run("a GMod melee weapon's hit: no KH2 hit sound (se500 is the Keyblade's bank; the weapon has its own)", function()
	local n, why = SndEvent.hit_index({ sound = 500003 }, false)
	check.eq(n, nil)
	check.eq(why, "weapon")
end)

check.run("a fractional sound id is not a sound", function()
	check.eq((SndEvent.hit_index({ sound = 500003.5 }, true)), nil)
end)

check.run("anti_hit_bank", function()
	check.eq(SndEvent.hit_index({ sound = 503014 }, true), 3014); check.eq(SndEvent.hit_index({ sound = 503000 }, true), 3000)
	check.eq(SndEvent.hit_send({ sound = 503015 }, true, true, true), 3015)
	check.eq((SndEvent.hit_index({ sound = 504000 }, true)), nil); check.eq((SndEvent.hit_index({ sound = 503000.5 }, true)), nil)
	check.eq(SndEvent.hit_key({ hit = { [3014] = "se/se503.win32.scd#14" } }, 3014), "se/se503.win32.scd#14")
end)

check.run("hit_key: the gen hit table entry, nil when absent", function()
	local data = { hit = { [0] = "se/se500.win32.scd#0", [3] = "se/se500.win32.scd#3" } }
	check.eq(SndEvent.hit_key(data, 3), "se/se500.win32.scd#3")
	check.eq(SndEvent.hit_key(data, 0), "se/se500.win32.scd#0")
	check.eq(SndEvent.hit_key(data, 4), nil)
	check.eq(SndEvent.hit_key({}, 0), nil)
	check.eq(SndEvent.hit_key(nil, 0), nil)
	check.eq(SndEvent.hit_key(data, nil), nil)
end)

check.run("message kinds and widths: hit 1, KO 2, hit without spark 4 fit UInt(kind, 3); an index fits UInt(n, 16)", function()
	check.eq(SndEvent.KIND_HIT, 1)
	check.eq(SndEvent.KIND_KO, 2)
	check.eq(SndEvent.KIND_HIT_SE, 4, "3 = KIND_VOICE, kept free for the voices")
	check.eq(SndEvent.KIND_BITS, 3)
	check.eq(SndEvent.N_BITS, 16)
	check.eq(SndEvent.KO_ROW, 2)
	check.eq(SndEvent.valid_kind(1), true)
	check.eq(SndEvent.valid_kind(2), true)
	check.eq(SndEvent.valid_kind(0), false)
	check.eq(SndEvent.valid_kind(3), true, "voice_kind: a spell's voice (magic task 8)")
	check.eq(SndEvent.KIND_VOICE, 3)
	check.eq(SndEvent.valid_kind(4), true); check.eq(SndEvent.KIND_HIT_BOSS, 5); check.eq(SndEvent.valid_kind(5), true); check.eq(SndEvent.valid_kind(6), false)
	for k, v in pairs(SndEvent) do
		if k:find("^KIND_") and k ~= "KIND_BITS" then check.eq(v < 2 ^ SndEvent.KIND_BITS, true, k .. " fits") end
	end
	check.eq(SndEvent.hit_index({ sound = 500000 + 65535 }, true), nil) -- past bank 500 anyway
end)

check.run("mute: GMod's own sound is muted only for a Sora while the feature is on", function()
	check.eq(SndEvent.mute(true, true), true)
	check.eq(SndEvent.mute(false, true), false)
	check.eq(SndEvent.mute(true, false), false)
	check.eq(SndEvent.mute(false, false), false)
end)

-- fx plan task 5: the hit message goes out when sound OR fx is on; with fx on it also carries a Keyblade hit whose
-- row has no se500 sound (n = N_NONE: the spark plays, no sound)
check.run("hit_send: sound only, fx only, both, neither", function()
	local row = { sound = 500003 }
	check.eq(SndEvent.hit_send(row, true, true, false), 3, "sound on")
	check.eq(SndEvent.hit_send(row, true, false, true), 3, "fx on: n still sent (the client's sound side decides)")
	check.eq(SndEvent.hit_send(row, true, true, true), 3, "both")
	local n, why = SndEvent.hit_send(row, true, false, false)
	check.eq(n, nil, "neither")
	check.eq(why, "off")
end)

check.run("hit_send: no se500 sound: nothing with sound only, N_NONE with fx on", function()
	local n, why = SndEvent.hit_send({ sound = -1 }, true, true, false)
	check.eq(n, nil)
	check.eq(why, "none")
	check.eq(SndEvent.hit_send({ sound = -1 }, true, false, true), SndEvent.N_NONE)
	check.eq(SndEvent.hit_send({ sound = 587002 }, true, true, true), SndEvent.N_NONE)
	check.eq(SndEvent.N_NONE, 2 ^ SndEvent.N_BITS - 1, "fits the field")
	check.eq(SndEvent.hit_key({ hit = { [SndEvent.N_NONE] = "x" } }, SndEvent.N_NONE), nil, "never a sound key")
end)

check.run("hit_send: a GMod melee weapon sends nothing (its own hit sound; the spark is the Keyblade's set)", function()
	local n, why = SndEvent.hit_send({ sound = 500003 }, false, true, true)
	check.eq(n, nil)
	check.eq(why, "weapon")
end)

-- finalair: the server says whose spark a hit makes and which; 0 = not said (a server of an older version)
check.run("a hit's spark: kind, owner, form in one word", function()
	check.eq(SndEvent.spark_in(0), nil); check.eq(SndEvent.spark_in(nil), nil)
	check.eq(SndEvent.spark_out(nil, true, 5), 0, "no row: nothing is said")
	for eoh = 0, 7 do
		for _, body in ipairs({ false, true }) do
			for form = 0, 6 do
				local v = SndEvent.spark_out(eoh, body, form)
				check.eq(v > 0 and v < 2 ^ SndEvent.SPARK_BITS, true)
				local e, b, f = SndEvent.spark_in(v)
				check.eq(e, eoh); check.eq(b, body); check.eq(f, form)
			end
		end
	end
	check.eq(SndEvent.spark_out(9, false, 0), 0, "a number that does not fit"); check.eq(select(3, SndEvent.spark_in(SndEvent.spark_out(1, false, nil))), 0)
end)

check.run("a hit's spark turn: 9 bits, 0 = none (finalfx)", function()
	check.eq(SndEvent.yaw_out(nil), 0); check.eq(SndEvent.yaw_in(0), nil)
	for _, y in ipairs({ 0, 90, -90, 179.9, -180, 360, 33 }) do
		local v = SndEvent.yaw_out(y)
		check.eq(v >= 1 and v <= 256, true)
		check.near((SndEvent.yaw_in(v) - y + 540) % 360, 180, 0.71)
	end
end)
