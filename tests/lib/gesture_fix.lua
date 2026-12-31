-- A made-up gen/gestures.lua in the plan's frozen form (none of KH2's numbers): once through, two parts, held at its end, a loop with a way in, in + loop + out, a whole loop
local T = {}
function T.gen()
	return {
		wave = { parts = { { seq = "gs_wave", len = 60, loop = false } }, blend_in = 8, blend_out = 8 },
		cheer = { parts = { { seq = "gs_cheer", len = 100, loop = 40 } }, blend_in = 16, blend_out = 16 },
		think = { parts = { { seq = "gs_think_in", len = 30, loop = false }, { seq = "gs_think_loop", len = 50, loop = false } }, blend_in = 8, blend_out = 16 },
		look = { parts = { { seq = "gs_look", len = 40, loop = 40 } }, blend_in = 8, blend_out = 8 },
		crouch = { parts = { { seq = "gs_crouch_in", len = 20, loop = false }, { seq = "gs_crouch_loop", len = 30, loop = 0 }, { seq = "gs_crouch_out", len = 24, loop = false } }, blend_in = 8, blend_out = 8 },
		sit = { parts = { { seq = "gs_sit", len = 90, loop = 0 } }, blend_in = 16, blend_out = 16 },
	}
end
return T
