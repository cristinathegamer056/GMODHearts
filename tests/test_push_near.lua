-- sh_move.lua CV.pushNear (mover speed): the engine is asked who is round him only when somebody could touch him. The same push and the same touch record as
-- with everybody asked for (kh2sora_dbg_pushlag 1 always asks; here the lag compensation moves nobody).
local check = require("lib.check")
local X = require("lib.move_world")
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end

local function world(server, always)
	local c = {} for k, v in pairs(cv) do c[k] = v end
	c.kh2sora_dbg_pushlag = always and 1 or 0
	local W = X.new({ server = server, cv = c })
	local p = {}
	for i = 1, 3 do p[i] = W:player({ pos = { 0, i * 400, 0 } }) end
	p[3].class = "player_sandbox"
	return W, p, { W:npc({ pos = { 0, -900, 0 } }), W:npc({ pos = { 0, -900, 0 }, mins = { -90, -30, 0 }, maxs = { 60, 80, 150 } }), W:npc({ pos = { 0, -900, 0 }, kind = "nextbot" }), W:boss({ pos = { 0, -900, 0 }, name = "axel" }),
		W:prop({ pos = { 0, -900, 0 } }) }
end
check.run("the same with and without the look first, everybody at every distance", function()
	for _, server in ipairs({ true, false }) do
		local A, B = { world(server, false) }, { world(server, true) }
		local touched, asked = 0, { 0, 0 }
		for step = 1, 900 do
			local who, dist, a = step % 7, step % 131 * 2, step * 2.399
			for n, w in ipairs({ A, B }) do
				local W, p, e = w[1], w[2], w[3]
				for _, x in ipairs({ p[2], p[3], e[1], e[2], e[3], e[4], e[5] }) do x.pos = X.V(3000, 3000, 0) end
				local x = ({ [0] = p[2], p[3], e[1], e[2], e[3], e[4], e[5] })[who]
				x.pos = X.V(p[1].pos.x + math.cos(a) * dist, p[1].pos.y + math.sin(a) * dist, step % 5 * 45)
				W.calls = {}
				W:cmd(p[1], { fwd = step % 60 < 30 and 10000 or 0, yaw = step })
				asked[n] = asked[n] + (W.calls.FindInSphere or 0)
				W:tick()
			end
			check.eq(A[1]:state(A[2][1]), B[1]:state(B[2][1]), (server and "server" or "client") .. " step " .. step)
			local ta, tb = A[2][1].kh2soraPushTouch or {}, B[2][1].kh2soraPushTouch or {}
			local function list(t, w) local o = {} for ent, c in pairs(t) do o[#o + 1] = ("%d %.17g %.17g %.17g"):format(ent.index, c.t, c.x, c.y) end table.sort(o) return table.concat(o, ";") end
			check.eq(list(ta), list(tb), "touch " .. step)
			if next(ta) then touched = touched + 1 end
		end
		check.eq(touched > 100, true); check.eq(asked[1] < asked[2], true, asked[1] .. " times asked, not " .. asked[2])
	end
end)

check.run("CV.BOSS_R is wider than any boss's push body (core/actor.lua ROWS)", function()
	local src = io.open("addon/kh2sora/lua/kh2sora/core/actor.lua", "rb"):read("*a")
	local rows, n = src:match("local ROWS = (%b{})"), 0
	local r = tonumber(io.open("addon/kh2sora/lua/kh2sora/sh_move.lua", "rb"):read("*a"):match("CV%.BOSS_R = Units%.khcm_to_u%((%d+)%)"))
	for v in rows:gmatch("ph = %d+, r = (%d+)") do n = n + 1; check.eq(tonumber(v) < r, true, "r " .. v) end
	local names = 0; for _ in rows:gmatch("target = ") do names = names + 1 end
	check.eq(n, names, "every row read"); check.eq(n >= 2, true)
end)

-- D-BOSS-494. EXE: a new speed every 2 frames, but the move and the bodies' push (EXE) in EVERY frame. One solve a step of 2 is too few for one
-- who runs 75 cm a frame (Saix's rush): bodies that reach 95 cm, he was past Sora before they met, and pushed him back the way he came
check.run("whoever runs into Sora faster than their bodies are wide pushes him on before him, as in KH2, not back behind him; the older three as they were", function()
	local U = 1 / 2.54
	local function dash(name, server, d0, side, jump)
		local c = {} for k, v in pairs(cv) do c[k] = v end
		local W = X.new({ server = server, cv = c })
		local p, b = W:player({ pos = { d0 * U, side * U, 0 } }), W:boss({ pos = { 0, 0, 0 }, name = name })
		p.nw2.kh2sora_boss = b
		for _ = 1, 10 do W:cmd(p, { yaw = 180 }); W:tick() end
		for i = 1, 16 do -- 1000 cm in 15 ticks
			b.pos = X.V((jump and i < 15 and 0 or i / 16 * 1000) * U, 0, 0); W:cmd(p, { yaw = 180 }); W:tick()
		end
		for _ = 1, 4 do W:cmd(p, { yaw = 180 }); W:tick() end
		return (p:GetStepPos().x - b.pos.x) / U, p:GetStepPos().y / U
	end
	for _, server in ipairs({ true, false }) do
		for _, name in ipairs({ "saix", "xaldin", "xigbar" }) do -- (Larxene weighs half of him, DATA: she is pushed the more)
			for _, d0 in ipairs({ 100, 130, 170, 210 }) do
				local x = dash(name, server, d0, 0); check.eq(x > 0 and x < 130, true, name .. " from " .. d0 .. ": " .. x)
			end
			local _, y = dash(name, server, 150, 60); check.eq(y > 60, true, "beside his way: aside, " .. y)
			local x, y2 = dash(name, server, 300, 0, true); check.eq(x < 0 and y2 == 0, true, "he was put there (a warp): whoever stands between is left alone")
		end
		check.eq(dash("axel", server, 150, 0) < 0, true, "Axel: as it was")
	end
end)

check.run("KH2Sora.PushedAt: for whoever runs into him Sora is before him, wherever Sora is drawn; only for one who runs", function()
	local U = 1 / 2.54
	for _, name in ipairs({ "saix", "axel" }) do
		local W = X.new({ server = true, cv = cv })
		local p, b = W:player({ pos = { 130 * U, 0, 0 } }), W:boss({ pos = { 0, 0, 0 }, name = name })
		p.nw2.kh2sora_boss = b
		for _ = 1, 10 do W:cmd(p, { yaw = 180 }); W:tick() end
		check.eq(W.K.PushedAt(p, b, b.pos), nil, "he stands")
		check.eq(W.K.PushedAt(p, b, X.V(20 * U, 0, 0)), nil, "he walks")
		local x = 0
		for i = 1, 15 do
			for part = 0.25, 1, 0.25 do -- his places between the ticks, as his frames fall
				local at = X.V((x + part * 65) * U, 0, 0)
				local q = W.K.PushedAt(p, b, at)
				if name == "axel" then check.eq(q, nil)
				elseif i > 3 then check.eq(q ~= nil and q.x > at.x and q.x - at.x < 130 * U, true, i .. " " .. tostring(q and (q.x - at.x) / U)) end
			end
			x = x + 65; b.pos = X.V(x * U, 0, 0)
			W:cmd(p, { yaw = 180 }); W:tick()
		end
		for _ = 1, 8 do W:cmd(p, { yaw = 180 }); W:tick() end
		check.eq(W.K.PushedAt(p, b, b.pos), nil, "he stands again")
	end
end)
