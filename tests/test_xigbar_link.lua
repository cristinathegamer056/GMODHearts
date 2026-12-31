-- core/xigbar_link.lua and the first form of Xigbar's two later server halves (four members plan, stage 3): one state a fight, the shape's number, the scope's eye, what each fighter is told
local check = require("lib.check")
local X = require("lib.xigbar_fix")
local Link = require("kh2sora.core.xigbar_link")
local function read(p) return Link.read(p.nw2.kh2sora_xigview) end

check.run("one state for all his bodies; the shape changes only when another one is shown", function()
	local whole = {}
	local st = Link.state({ whole = whole })
	check.eq(Link.state(whole), st); check.eq(st.shape, 0); check.eq(st.scope, nil)
	check.eq(Link.show(st, 2), nil, "it is there"); check.eq(Link.show(st, 8), nil); check.eq(Link.show(st, 5), nil)
	for bg, n in pairs({ [4] = 1, [7] = 2, [3] = 3, [6] = 4 }) do check.eq(Link.show(st, bg), n); check.eq(st.shape, n); check.eq(Link.show(st, bg), nil); check.eq(Link.show(st, 2), 0) end
end)

check.run("the scope's eye: zoom 0 at his gun, 1 so near as closeup says, on the line between", function()
	local x, y, z = Link.eye(0, -1000, 2000, 0, 0, 0, 0, 150); check.eq(x, 0); check.eq(y, -1000); check.eq(z, 2000)
	x, y, z = Link.eye(0, -1000, 2000, 0, 0, 0, 1, 150); check.near(math.sqrt(y * y + z * z), 150, 1e-6); check.near(y / z, -0.5, 1e-9)
	x, y, z = Link.eye(300, -400, 0, 0, 0, 0, 0.25, 100); check.near(x, 240, 1e-9); check.near(y, -320, 1e-9); check.near(z, 0, 1e-9)
	x, y, z = Link.eye(5, 5, 5, 5, 5, 5, 0.5, 150); check.eq(x == x and y == y and z == z, true)
end)

check.run("the camera's softness: about a twelfth of the way in each frame, never past it, at rest when it is there", function()
	local c, d = { 1000, 0, 0 }, { 0, 0, 0 }
	local n = Link.soft(c, d, d); check.near(n[1], 1000 - 0.035 * 2.5 * 999, 1e-6); check.eq(n[2], 0)
	for _ = 1, 200 do n = Link.soft(n, d, d); check.eq(n[1] >= 0, true) end
	check.near(n[1], 1, 0.01, "KH2's rule rests 1 cm before it"); n = Link.soft(d, d, d); check.eq(n[1], 0)
	check.eq(Link.soft(c, d, { 100, 0, 0 })[1] > Link.soft(c, d, d)[1], true, "it goes on where the aim came from")
end)

check.run("where a point lies in the scope's picture: the middle is 0, 0; right and down count up; the edges are 256 and 208 at KH2's angle; behind the eye: far outside", function()
	local w = math.tan(0.75)
	for _, a in ipairs({ 0, 1, 2.5, -2 }) do -- (the view turned: the same picture. Boss space: y down)
		local s, c = math.sin(a), math.cos(a)
		local function at(right, down, ahead) return right * c + ahead * s + 10, down - 20, -right * s + ahead * c + 30 end
		local function pic(r, d, f) local lx, ly, lz = at(0, 0, 500); return Link.picture(10, -20, 30, lx, ly, lz, at(r, d, f)) end
		local x, y = pic(0, 0, 800); check.near(x, 0, 1e-6); check.near(y, 0, 1e-6)
		x, y = pic(w * 1000, 0, 1000); check.near(x, 256, 1e-6, "right"); check.near(y, 0, 1e-6)
		x, y = pic(0, 0.75 * w * 400, 400); check.near(y, 208, 1e-6, "down"); check.near(x, 0, 1e-6)
		x, y = pic(5, 5, -300); check.eq(math.abs(x) > 256 and math.abs(y) > 208, true)
	end
	local x, y = Link.picture(0, 0, 0, 0, 0, 0, 1, 1, 1); check.eq(x == x and y == y, true)
end)

check.run("the text comes back as it went; nothing, or half a text: nil", function()
	local v = { scope = true, t0 = 12.345, height = 200, closeup = 150, seq = 2, t = 13.5, x = -4, y = 7 }
	local r = Link.read(Link.text(v))
	for k, w in pairs(v) do check.eq(r[k], w, k) end
	check.eq(Link.text(nil), ""); check.eq(Link.read(""), nil); check.eq(Link.read(nil), nil); check.eq(Link.read("1 2 3"), nil)
end)

check.run("the scope is his target's alone, a picture for all is everybody's; told once a change; out or over: nothing (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local f, st = X.fight(n)
		local h = X.hooks("sv_xigbar_scope", f)
		X.frame(h, f); check.eq(f.ply[1].nw2.kh2sora_xigview, nil)
		for g = 0, 170 do X.scope(st, n, g); X.frame(h, f) end
		local v = read(f.ply[n])
		check.eq(v.scope, true); check.eq(v.seq, 0); check.eq(v.height, 200); check.near(v.t0, 100 + 2 / 60, 1e-3)
		check.eq(f.ply[n].nw2.kh2sora_xigaim ~= nil, true); check.near(f.ply[n].nw2.kh2sora_xigzoom, 0.4, 1e-6)
		check.eq(f.ply[n].sent, 3, "begun, and two places of the picture: not in every frame")
		for i = 1, n - 1 do check.eq(read(f.ply[i]), nil); check.eq(f.ply[i].nw2.kh2sora_xigaim, nil) end
		st.pics[9] = { seq = 4, t = 171, x = 0, y = 0 }
		X.frame(h, f)
		for i = 1, n do check.eq(read(f.ply[i]).seq, i == n and 0 or 4); check.eq(read(f.ply[i]).scope, i == n) end
		st.pics[9] = nil; f.run.fight.out[n] = true; X.frame(h, f)
		for i = 1, n do check.eq(read(f.ply[i]), nil) end
		check.eq(st.scope, nil, "it does not come back with him"); f.run.fight.out[n] = nil; X.scope(st, n, 175); X.frame(h, f); check.eq(read(f.ply[n]).scope, true); f.ply[n].gone = n > 1 or nil
		X.with(function() h.over(f, "left") end)
		check.eq(read(f.ply[n]) == nil, n == 1, "one who has left the server is not asked")
	end
end)

check.run("the made-up room has walls that core/ring.lua takes, and Sora's place is the first of its eight", function() -- (the rooms' half itself: test_sv_xigbar_room.lua, under the whole server)
	for _, s in ipairs(X.room().xigbar.shapes) do check.eq(table.concat(s.party[1], " "), table.concat(s.sora, " ")) end
	local p = require("kh2sora.core.ring").plans(X.room().xigbar)
	check.eq(p[0] ~= nil and p[1] ~= nil, true); check.eq(#p[1].holes, 1); check.eq(p[2], nil)
end)
