-- Tests for core/spikestun.lua: Spike's Stun Club on Sora -> the KH2 club hit (side job c, s8).
local check = require("lib.check")
local SS = require("kh2sora.core.spikestun")
local Hurt = require("kh2sora.core.hurt")

check.run("test_spikestun_is_new", function()
	check.eq(SS.is_new(0, 10, 11.6, 10.1), true)       -- a fresh stun
	check.eq(SS.is_new(10, 10, 11.6, 10.1), false)     -- already answered
	check.eq(SS.is_new(10, 15, 16.6, 15.0), true)      -- the next stun
	check.eq(SS.is_new(0, 10, 11.6, 12.0), false)      -- over before we saw it
	check.eq(SS.is_new(0, 0, 0, 1), false)             -- Spike not loaded: NW floats 0
	check.eq(SS.is_new(nil, nil, nil, 1), false)
end)

check.run("test_spikestun_hit_is_club_flinch", function()
	local h = SS.hit()
	check.eq(h.react, 3)          -- react 3: flinch + push (Ref 8.1 class 3), as any GMod club hit
	check.eq(h.ks1, 32767); check.eq(h.ks2, 32767)
	check.eq(Hurt.class(h.react), 3)
end)

check.run("test_spikestun_pick_source", function()
	local sora = { x = 0, y = 0 }
	check.eq(SS.pick_source(sora, {}), nil)
	check.eq(SS.pick_source(sora, { { x = 50, y = 0, swing = "" } }), nil)            -- not swinging
	check.eq(SS.pick_source(sora, { { x = 50, y = 0, swing = "net" } }), nil)         -- the net never stuns
	check.eq(SS.pick_source(sora, { { x = 300, y = 0, swing = "club" } }), nil)       -- out of SOURCE_R
	check.eq(SS.pick_source(sora, { { x = 200, y = 0, swing = "club" }, { x = 0, y = 60, swing = "club" },
		{ x = 10, y = 0, swing = "net" } }), 2)                                          -- nearest club swinger
end)

check.run("test_spikestun_should_unfreeze", function()
	check.eq(SS.should_unfreeze(true, "queued"), true)
	check.eq(SS.should_unfreeze(true, "blocked"), true)
	check.eq(SS.should_unfreeze(true, "none"), false)    -- hurt off: Spike's freeze stays
	check.eq(SS.should_unfreeze(false, "queued"), false) -- an admin's freeze stays
	check.eq(SS.should_unfreeze(nil, "queued"), false)
end)
