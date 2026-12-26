-- core/nametag.lua: who gets a name tag, how it looks from afar, his health, his name, tags that overlap, and the shapes the looks are drawn with
local check = require("lib.check")
local N = require("kh2sora.core.nametag")

local function e(o) local t = { alive = true }; for k, v in pairs(o or {}) do t[k] = v end; return t end
check.run("looks: the user's four, the plate from the start, anything unknown = the plate", function()
	check.eq(#N.LOOKS, 4); check.eq(N.DEFAULT, "plate"); check.eq(N.look("GLASS"), "glass"); check.eq(N.look(nil), "plate"); check.eq(N.look("x;y"), "plate")
end)
check.run("who gets one", function()
	check.eq(N.kind(e()), "other"); check.eq(N.kind(e({ duel = true })), "duel")
	for _, k in ipairs({ "me", "single", "dormant", "spectating", "unseen", "hidden", "scene" }) do check.eq(N.kind(e({ [k] = true })), nil, k) end
	check.eq(N.kind({}), nil, "dead"); check.eq(N.kind({ down = true }), nil, "beaten in a fight that is not mine")
end)
check.run("1, 4 and 8 players; in my own boss fight only those who fight with me, also beaten; who watches sees the usual tags", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local mine, watch = 0, 0
		for i = 1, n do -- 1 = me; the even ones fight too
			local me, inIt = i == 1, i % 2 == 0
			if N.kind(e({ me = me, i_fight = true, together = inIt })) == "fight" then mine = mine + 1 end
			if N.kind(e({ me = me })) == "other" then watch = watch + 1 end
		end
		check.eq(mine, math.floor(n / 2), n); check.eq(watch, n - 1, n)
	end
	check.eq(N.kind(e({ i_fight = true })), nil); check.eq(N.kind({ i_fight = true, together = true, down = true, spectating = true }), "fight", "beaten: his tag stays")
	check.eq(N.kind({ i_fight = true, together = true }), nil); check.eq(N.kind(e({ i_fight = true, together = true, hidden = true })), nil)
	check.eq(N.kind(e({ i_fight = true, together = true, scene = true })), nil, "the end scene")
end)
check.run("size and distance", function()
	local function at(k, m) local s, a = N.show(k, m); return tostring(s) .. " " .. a end
	check.eq(at("other", 0), "full 1"); check.eq(at("duel", 15), "full 1"); check.eq(at("other", 15.1), "small 1"); check.eq(at("other", 35), "small 1")
	check.eq(at("other", 42.5), "small 0.5"); check.eq(at("other", 50), "nil 0"); check.eq(at("fight", 2), "small 1"); check.eq(at("fight", 400), "small 1"); check.eq(at(nil, 1), "nil 0")
end)
check.run("health", function()
	local function h(...) local s, t = N.health(...); return tostring(s) .. " " .. tostring(t) end
	check.eq(h(100, 100), "1 green"); check.eq(h(50, 100), "0.5 green"); check.eq(h(49, 100), "0.49 yellow"); check.eq(h(25, 100), "0.25 yellow"); check.eq(h(24, 100), "0.24 red")
	check.eq(h(300, 100), "1 green", "more than the maximum"); check.eq(h(-5, 100), "0 red"); check.eq(h(nil, 100), "0 red", "joining")
	check.eq(h(5, 0), "nil nil", "no maximum: no bar"); check.eq(h(5, nil), "nil nil"); check.eq(h(5, -1), "nil nil"); check.eq(h(80, 100, true), "0 red", "beaten"); check.eq(h(1, 0, true), "0 red")
end)
check.run("names", function()
	local function px(s) local n = 0; for i = 1, #s do local b = s:byte(i); if b < 128 or b >= 192 then n = n + 10 end end; return n end
	check.eq(N.name("Mirelo", px, 200), "Mirelo"); check.eq(N.name("", px, 200), "?"); check.eq(N.name(nil, px, 200), "?"); check.eq(N.name("  \n\t ", px, 200), "?")
	check.eq(N.name("A\nB\0C", px, 200), "ABC"); check.eq(N.name("\226\128\174olleh\226\129\169", px, 200), "olleh", "nothing turns the writing round")
	check.eq(N.name("abcdefghijkl", px, 80), "abcde..."); check.eq(N.name("ab cdefghijk", px, 60), "ab...")
	local jp = "\227\130\189\227\131\169\227\130\189\227\131\169" -- four letters of three bytes
	check.eq(N.name(jp, px, 40), jp); check.eq(N.name(jp .. jp, px, 50), jp:sub(1, 6) .. "...", "whole letters")
	check.eq(N.name("abc", px, 5), "...", "no room at all"); check.eq(N.name(("\255"):rep(40), px, 60), ("\255"):rep(3) .. "...", "broken letters: no error")
	check.eq(#N.name(("x"):rep(5000), px, 100), 10)
end)
check.run("the edge at 15 m: who stands on it keeps his size", function()
	check.eq((N.show("other", 15.5, "full")), "full"); check.eq((N.show("other", 15.5, "small")), "small"); check.eq((N.show("other", 15.5)), "small")
	check.eq((N.show("other", 16.1, "full")), "small"); check.eq((N.show("other", 14.9, "small")), "full"); check.eq((N.show("fight", 2, "full")), "small")
end)
check.run("names of nothing but invisible letters", function()
	local px = function(s) return #s end
	for _, s in ipairs({ "\226\128\139", "\226\128\140\226\128\141", " \226\128\142 \226\128\143", "\226\129\160", "\239\187\191", "\194\160", "\227\133\164" }) do check.eq(N.name(s, px, 200), "?") end
	check.eq(N.name("a\226\128\141b", px, 200), "a\226\128\141b", "between letters they have a meaning")
end)
check.run("overlap ends at any place, also between whole pixels", function()
	local seed = 5
	local function rnd(n) seed = (seed * 16807) % 2147483647; return seed / 2147483647 * n end
	local function limit() error("no end", 0) end
	for round = 1, 20000 do
		local l = {}
		for i = 1, 2 + round % 7 do l[i] = { id = i, far = rnd(50), x = rnd(300), y = rnd(200), w = 60 + rnd(90), h = 20 + rnd(60) } end
		jit.off(); debug.sethook(limit, "", 200000)
		local ok, err = pcall(N.apart, l)
		debug.sethook(); jit.on()
		check.eq(ok, true, "round " .. round .. ": " .. tostring(err))
		for i = 1, #l do for k = 1, i - 1 do local p, q = l[i], l[k]
			check.eq(p.x < q.x + q.w and q.x < p.x + p.w and p.y < q.y + q.h and q.y < p.y + p.h, false, "round " .. round)
		end end
	end
end)
check.run("three in one place: three heights, the nearest stays; no new tables", function()
	local function box(id, far, x) return { id = id, far = far, x = x or 100, y = 200, w = 80, h = 30 } end
	local a, b, c, d = box(1, 9), box(2, 3), box(3, 5), box(4, 20, 400)
	local l = { a, b, c, d }
	N.apart(l, 4)
	check.eq(b.y, 200); check.eq(c.y, 167); check.eq(a.y, 134); check.eq(d.y, 200, "beside them")
	local n = {}; for i = 1, 32 do n[i] = box(i, i % 5, 100 + i * 7) end
	N.apart(n)
	for i = 1, 32 do for k = 1, i - 1 do local p, q = n[i], n[k]
		check.eq(p.x < q.x + q.w and q.x < p.x + p.w and p.y < q.y + q.h and q.y < p.y + p.h, false, i .. "/" .. k)
	end end
	local g = require("lib.garbage")(function() for i = 1, 32 do n[i].y = 200 end; N.apart(n, 32) end)
	check.near(g, 0, 0.05, "KB a picture")
end)

local function area(p, from) from = from or 1; local s, n = 0, (#p - from + 1) / 2
	for i = 0, n - 1 do local k = (i + 1) % n; s = s + p[from + i * 2] * p[from + k * 2 + 1] - p[from + k * 2] * p[from + i * 2 + 1] end
	return s / 2 end
local function convex(p, from) from = from or 1; local n = (#p - from + 1) / 2 -- clockwise on the screen, as surface.DrawPoly wants it
	for i = 0, n - 1 do
		local a, b, c = from + i * 2, from + (i + 1) % n * 2, from + (i + 2) % n * 2
		if (p[b] - p[a]) * (p[c + 1] - p[a + 1]) - (p[b + 1] - p[a + 1]) * (p[c] - p[a]) < -1e-6 then return false end
	end
	return n >= 3 and area(p, from) > 0 end
check.run("shapes: any outline, either way round, becomes convex clockwise pieces that cover just it", function()
	local L = { 0, 0, 4, 0, 4, 1, 1, 1, 1, 4, 0, 4 }
	local back = {}; for i = #L - 1, 1, -2 do back[#back + 1] = L[i]; back[#back + 1] = L[i + 1] end
	for _, p in ipairs({ L, back }) do
		local s, t = 0, N.pieces(p)
		check.eq(#t, 2); for _, q in ipairs(t) do check.eq(convex(q), true); s = s + area(q) end
		check.near(s, 7, 1e-9)
	end
end)
check.run("a sign for every form there is, in few pieces", function()
	local want = { none = 2.2, final = 1.1 }
	for _, d in pairs(require("kh2sora.core.forms").DEFS) do check.eq(N.SIGNS[d.key] ~= nil, true, d.key) end
	for k, t in pairs(N.SIGNS) do
		local s = 0
		for _, p in ipairs(t) do check.eq(convex(p), true, k); s = s + area(p); for _, v in ipairs(p) do check.eq(v >= -1.1 and v <= 1.1, true, k) end end
		check.eq(#t <= 10, true, k .. " " .. #t); check.eq(s > 0.3 and s < 2.6, true, k .. " " .. s)
		if want[k] then check.near(s, want[k], 0.35, k) end
	end
end)
check.run("the glass look: a frame pointed at both ends; its panes are convex, stay inside, never overlap, and are always the same", function()
	local f = N.lens(20); check.eq(#f, 80); check.eq(convex(f), true); check.near(f[1], -.5, 0); check.near(f[41], .5, 1e-9); check.near(f[2], 0, 0)
	local p, s = N.panes(256, 64), 0
	for i, q in ipairs(p) do
		check.eq(convex(q, 2), true, i); s = s + area(q, 2)
		for k = 2, #q do check.eq(q[k] >= -1e-6 and q[k] <= (k % 2 == 0 and 256 or 64) + 1e-6, true) end
	end
	check.eq(#p > 20 and #p < 90, true, #p); check.eq(s > 256 * 64 * .6 and s < 256 * 64, true, "lead between them: " .. s)
	local q = N.panes(256, 64); check.eq(#q, #p); check.eq(q[9][3], p[9][3])
end)
