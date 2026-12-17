-- Tests for core/shadowpull.lua: is an origin that differs from the mover's DrawPos the engine's physics shadow (put
-- back) or somebody's teleport (taken)? away = the rule since P2; pull = kh2sora_feature_pushpull (an origin the shadow
-- pulled back along his own last way, either side of the actor).
local check = require("lib.check")
local SP = require("kh2sora.core.shadowpull")

-- a lunge along +y, 10 u per command, his place now (draw) 0,0; the actor touched 0.03 s ago
local function ctx(t)
	local c = { mine = true, pre = { x = 0, y = 0, z = 0 }, touch = 0.03,
		pts = { { x = 0, y = -20 }, { x = 0, y = -10 }, { x = 0, y = 0 } } }
	for k, v in pairs(t or {}) do c[k] = v end
	return c
end
local D = { x = 0, y = 0, z = 0 }
local function o(x, y, z) return { x = x, y = y, z = z or 0 } end
-- an actor's box for SP.away: centre relative to the draw, half widths summed with his hull (16 + 16)
local function act(x, y, t) return { x = x, y = y, hw = 32, hd = 32, touch = t } end

check.run("away: pushed out of a box in front (the rule since P2)", function()
	check.eq(SP.away(D, o(0, -6), { act(0, 25) }), true)
end)

check.run("toward: the actor is behind him, the shadow pulls him back to it: away refuses, pull takes it", function()
	check.eq(SP.away(D, o(0, -8), { act(0, -15) }), false)
	check.eq(SP.pull(D, o(0, -8), ctx()), true)
	check.eq(SP.pull(D, o(0, -8, 0.8), ctx()), true, "a little height (measured up to 0.8 u)")
end)

check.run("pull: no contact, or contact too long ago = a teleport", function()
	local c = ctx(); c.touch = nil
	check.eq(SP.pull(D, o(0, -8), c), false)
	check.eq(SP.pull(D, o(0, -8), ctx({ touch = 0.11 })), false)
	check.eq(SP.away(D, o(0, -8), {}), false)
end)

check.run("a real teleport in contact, small and large", function()
	check.eq(SP.pull(D, o(8, 0), ctx()), false, "8 u to the side")
	check.eq(SP.pull(D, o(0, 8), ctx()), false, "8 u ahead: never on his way yet")
	check.eq(SP.pull(D, o(0, -30), ctx()), false, "past the start of his way")
	check.eq(SP.pull(D, o(0, -8, 10), ctx()), false, "with height")
	check.eq(SP.pull(D, o(300, 200), ctx()), false, "far")
	local long = ctx({ pts = { { x = 0, y = -60 }, { x = 0, y = 0 } } })
	check.eq(SP.pull(D, o(0, -50), long), false, "over 40 u, even along his way")
end)

check.run("a teleport made before the engine's physics step is never a pull, even onto his own way", function()
	check.eq(SP.pull(D, o(0, -8), ctx({ pre = { x = 0, y = -8, z = 0 } })), false, "seen right after his command")
	local c = ctx(); c.pre = nil
	check.eq(SP.pull(D, o(0, -8), c), false, "no sample this tick: not proven")
end)

check.run("two actors: one in front, one behind", function()
	check.eq(SP.away(D, o(0, -6), { act(0, -15), act(0, 25) }), true, "away from the one in front is enough")
	check.eq(SP.away(D, o(0, -6), { act(0, -15), act(300, 0) }), false)
	check.eq(SP.pull(D, o(0, -6), ctx()), true, "the last touch counts, whoever it was")
end)

check.run("away by a touch: the place the actor had then", function()
	check.eq(SP.away(D, o(0, -20), { { x = 0, y = 90, hw = 32, hd = 32, touch = { x = 0, y = 10, age = 0.05 } } }), true)
	check.eq(SP.away(D, o(0, -20), { { x = 0, y = 90, hw = 32, hd = 32, touch = { x = 0, y = 10, age = 0.2 } } }), false)
	check.eq(SP.away(D, o(0, -41), { { x = 0, y = 90, hw = 32, hd = 32, touch = { x = 0, y = 10, age = 0.05 } } }), false)
end)

check.run("a moving platform: standing still, or on a pusher = not a pull", function()
	local still = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
	check.eq(SP.pull(D, o(0, -1), ctx({ pts = still })), false, "he did not move: the platform did")
	check.eq(SP.pull(D, o(0, -3), ctx({ pts = still })), false)
	check.eq(SP.pull(D, o(0, -8), ctx({ pusher = true })), false, "walking on one")
end)

check.run("noclip, vehicle, ladder, water, dead: the engine moves him, nothing is put back", function()
	check.eq(SP.pull(D, o(0, -8), ctx({ mine = false })), false)
end)

check.run("held: a run of pulls is put back for RUN_T, then taken until there is a gap (a NextBot dragging him)", function()
	local r, t, put, taken = {}, 100, 0, 0
	for i = 0, 66 do
		if SP.held(r, t + i * 0.015) then put = put + 1 else taken = taken + 1 end
	end
	check.eq(put, 17, "0 .. 0.24 s"); check.eq(taken, 50)
	check.eq(SP.held(r, t + 66 * 0.015 + 0.09), false, "a short gap is the same run")
	check.eq(SP.held(r, t + 66 * 0.015 + 0.2), true, "a new contact")
	local m = {} -- the longest measured run: main p2 cmds 7543 .. 7555, 2 commands a tick
	for _, cmd in ipairs({ 7543, 7547, 7549, 7551, 7555 }) do check.eq(SP.held(m, cmd * 0.0075), true, "cmd " .. cmd) end
end)

check.run("many commands in one tick (choke): the kept way is too short = the rule before, never a wrong put-back", function()
	local pts = {}
	for i = -20, 0 do SP.note(pts, 0, i * 0.5) end
	check.eq(SP.pull(D, o(0, -8), ctx({ pts = pts })), false)
	check.eq(SP.pull(D, o(0, -3), ctx({ pts = pts })), true)
end)

check.run("not told apart (known): 12 u straight back along his way after the sample; before it, or sideways = taken", function()
	check.eq(SP.pull(D, o(0, -12), ctx()), true, "a Think's SetPos looks like a pull: SP.held bounds it")
	check.eq(SP.pull(D, o(0, -12), ctx({ pre = { x = 0, y = -12, z = 0 } })), false, "a command's")
end)

check.run("the way kept: the last PTS places, cleared by a taken teleport", function()
	local pts = {}
	for i = 1, 9 do SP.note(pts, i, 0) end
	check.eq(#pts, SP.PTS)
	check.eq(pts[#pts].x, 9); check.eq(pts[1].x, 10 - SP.PTS)
	SP.clear(pts)
	check.eq(#pts, 0)
	check.eq(SP.pull(D, o(0, -8), ctx({ pts = pts })), false)
end)

-- Measured: the 32 shadow pulls the server took as teleports in mid a302 (prederr_plain_mp, main + abila, host g7 with
-- 3 clients, 60 a302 swings against a NextBot): { who + cmd, his last 5 DrawPos x, y, the origin the engine left x, y,
-- height, StepPos y (GMod u; he swings along +y) }. Each reset the lunge to that origin: lost = StepPos - origin.
local PULLS = {
	{ "main p2 6496", { 300.0, -463.3, 300.0, -462.8, 300.0, -462.4, 300.0, -464.5, 300.0, -466.6 }, 300.0, -461.8, 0.8, -467.0 },
	{ "main p2 6522", { 300.0, -448.6, 300.0, -443.9, 300.0, -440.7, 300.0, -434.3, 300.0, -421.4 }, 300.0, -428.9, 0.6, -409.9 },
	{ "main p2 7543", { 300.0, -444.7, 300.0, -437.9, 300.0, -432.4, 300.0, -429.2, 300.0, -425.0 }, 300.0, -429.4, 0.0, -397.7 },
	{ "main p2 7547", { 300.0, -425.0, 300.0, -429.4, 300.0, -429.4, 300.0, -421.8, 300.0, -413.3 }, 300.0, -426.4, 0.0, -410.4 },
	{ "main p2 7549", { 300.0, -429.4, 300.0, -421.8, 300.0, -413.3, 300.0, -421.2, 300.0, -413.4 }, 300.0, -421.2, 0.1, -409.1 },
	{ "main p2 7551", { 300.0, -413.3, 300.0, -421.2, 300.0, -413.4, 300.0, -419.1, 300.0, -414.4 }, 300.0, -420.7, 1.0, -410.8 },
	{ "main p2 7555", { 300.0, -414.4, 300.0, -420.1, 300.0, -417.4, 300.0, -414.7, 300.0, -413.4 }, 300.0, -417.8, 1.1, -411.8 },
	{ "main p2 9601", { 300.0, -429.3, 300.0, -432.5, 300.0, -434.9, 300.0, -436.4, 300.0, -437.6 }, 301.3, -433.7, 0.4, -439.0 },
	{ "main p2 10099", { 300.0, -448.6, 300.0, -441.8, 300.0, -437.9, 300.0, -434.7, 300.0, -426.1 }, 300.0, -436.7, 0.0, -404.6 },
	{ "main p2 10611", { 300.1, -454.3, 300.1, -448.4, 300.1, -444.1, 300.2, -440.2, 300.2, -436.8 }, 300.2, -441.1, 0.0, -434.2 },
	{ "main p3 10156", { 300.0, -440.6, 300.0, -434.2, 300.0, -431.0, 300.0, -427.9, 300.0, -416.0 }, 300.0, -424.9, 0.0, -398.8 },
	{ "main p3 10159", { 300.0, -427.9, 300.0, -416.0, 300.0, -424.9, 300.0, -418.5, 300.0, -409.0 }, 300.0, -422.2, 0.0, -403.7 },
	{ "main p3 10161", { 300.0, -424.9, 300.0, -418.5, 300.0, -409.0, 300.0, -418.3, 300.0, -409.4 }, 300.0, -419.3, 0.5, -402.5 },
	{ "main p3 11184", { 300.0, -428.8, 300.0, -430.5, 300.0, -432.4, 300.0, -435.1, 300.0, -437.7 }, 300.8, -433.6, 0.3, -437.7 },
	{ "main p3 12196", { 300.0, -459.2, 300.0, -452.8, 300.0, -449.6, 300.0, -446.5, 300.0, -434.6 }, 300.0, -446.6, 0.0, -417.3 },
	{ "main p3 12717", { 300.0, -429.0, 300.0, -431.3, 300.0, -433.6, 300.0, -436.4, 300.0, -439.3 }, 300.7, -435.3, 1.4, -440.2 },
	{ "main p3 14240", { 300.1, -448.5, 300.1, -441.7, 300.2, -437.3, 300.2, -434.2, 300.2, -426.7 }, 300.2, -431.2, 0.0, -403.7 },
	{ "main p3 14749", { 299.9, -473.9, 300.0, -469.3, 300.0, -462.9, 300.0, -456.2, 300.1, -451.4 }, 300.0, -459.9, 0.6, -446.1 },
	{ "main p4 14736", { 300.0, -448.4, 300.0, -440.6, 300.0, -429.0, 300.0, -419.3, 300.0, -413.4 }, 300.0, -420.2, 1.2, -408.2 },
	{ "main p4 14738", { 300.0, -429.0, 300.0, -419.3, 300.0, -413.4, 300.0, -419.6, 300.0, -414.4 }, 300.0, -418.9, 1.3, -408.6 },
	{ "main p4 16764", { 300.0, -436.1, 300.0, -430.4, 300.0, -425.1, 300.0, -420.5, 300.0, -415.5 }, 300.0, -420.3, 1.0, -395.5 },
	{ "main p4 17796", { 300.0, -431.2, 300.0, -432.2, 300.0, -435.9, 300.0, -439.7, 300.0, -441.5 }, 300.9, -433.7, 0.4, -443.6 },
	{ "branch p2 5810", { 300.0, -430.8, 300.0, -431.9, 300.0, -434.1, 300.0, -436.4, 300.0, -439.2 }, 300.6, -435.4, 1.4, -443.1 },
	{ "branch p2 7848", { 300.0, -443.9, 300.0, -438.4, 300.0, -435.2, 300.0, -431.0, 300.0, -418.1 }, 300.0, -423.4, 0.0, -403.7 },
	{ "branch p3 9777", { 300.0, -431.1, 300.0, -432.1, 300.0, -434.4, 300.0, -436.7, 300.0, -439.5 }, 300.5, -435.5, 1.4, -443.4 },
	{ "branch p3 14377", { 300.2, -428.8, 300.2, -429.4, 300.2, -433.2, 300.2, -437.0, 300.1, -438.9 }, 301.7, -434.0, 0.3, -441.3 },
	{ "branch p4 14674", { 300.0, -433.5, 300.0, -427.9, 300.0, -423.1, 300.0, -418.5, 300.0, -411.3 }, 300.0, -420.9, 0.2, -395.5 },
	{ "branch p4 15186", { 300.0, -442.5, 300.0, -438.8, 300.0, -435.5, 300.0, -429.7, 300.0, -420.8 }, 300.0, -428.1, 0.6, -413.8 },
	{ "branch p4 15697", { 300.2, -441.1, 300.2, -436.1, 300.2, -431.5, 300.3, -425.4, 300.4, -415.9 }, 300.3, -421.0, 0.0, -407.5 },
	{ "branch p4 15700", { 300.3, -425.4, 300.4, -415.9, 300.4, -420.1, 300.4, -412.5, 300.5, -404.9 }, 300.5, -420.5, 0.8, -404.0 },
	{ "branch p4 15701", { 300.4, -415.9, 300.4, -420.1, 300.4, -412.5, 300.5, -404.9, 300.6, -413.8 }, 300.6, -419.1, 0.3, -403.8 },
	{ "branch p4 16217", { 300.3, -431.2, 300.2, -433.4, 300.2, -437.2, 300.2, -440.3, 300.2, -442.1 }, 301.6, -434.4, 0.4, -443.6 },
}
check.run("measured a302 pulls: before = 32 taken as teleports, after = 0", function()
	local lost, worst, took = 0, 0, 0
	for _, p in ipairs(PULLS) do
		local pts = {}
		for i = 1, 10, 2 do SP.note(pts, p[2][i], p[2][i + 1]) end
		local d = { x = pts[5].x, y = pts[5].y, z = 0 }
		local dl = math.abs(p[6] - p[4])
		lost, worst = lost + dl, math.max(worst, dl)
		if not SP.pull(d, { x = p[3], y = p[4], z = p[5] }, { mine = true, touch = 0.03, pre = d, pts = pts }) then
			took = took + 1
			print("  still a teleport: " .. p[1])
		end
	end
	check.eq(#PULLS, 32)
	check.eq(took, 0)
	print(string.format("  a302 lunge moved by shadow pulls: before %.1f u in 32 pulls (mean %.1f, worst %.1f u = %.0f cm); after 0",
		lost, lost / 32, worst, worst * 2.54))
	check.near(worst, 32.1, 0.2)
end)
