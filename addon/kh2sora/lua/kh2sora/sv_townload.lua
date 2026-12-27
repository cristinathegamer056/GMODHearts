-- Twilight Town of many areas, server (doors draft 2026-12-24; rules: core/townload.lua). Switch kh2sora_feature_townareas (1). Off, or with no other row in
-- Town.AREAS whose ground this build has: nothing in here runs, the Sandlot stands alone as before.
-- The ground of every area stands all the time, for everybody. A player whose PC has not an area's ground (his word, sh_town.lua) stays out of it and reads one line.
-- KH2's way out: whoever comes into its box is stopped, his screen goes dark, he is put on the entry beside the way back, and it stays dark until his PC says that the
-- picture is there (Load.MOST at most). Bots do not wait. Not in a fight (one that begins before he is moved ends it), not in a vehicle. Props and NPCs stay.
--   KH2Sora.TownAreas(home, tools)     sv_town.lua, when the Sandlot stands: puts the others up. tools = its own functions
--   KH2Sora.TownMore                   nil, or while they stand: of(ply) -> area (as sv_town.lua's `up`), tick(), player(ply) -> true (nothing else to do with him now), restore(),
--                                      world() (the Sandlot has another day), grounds() -> { { t, at }, .. } for the NextBots, down()
--   KH2Sora.TownPassing(ply) -> bool   he is on his way through a door: nothing hurts him (sv_hurt.lua HurtTake too)
--   KH2Sora.TownFade(ply, door) -> bool      the same way through the dark for others (sv_townarena.lua, sv_bossleave.lua), also while only the Sandlot stands, and on every other map (to = Load.HERE). door = { to = the area's number for his PC,
--                                      put(ply) -> false | nil: moves him, false = he stays, stop(ply) -> true: he stays (in place of "he is in a fight"), wait(ply) -> true: dark a while longer,
--                                      any = true: also out of a vehicle, noclip, over(ply, "done" | "stays" | "lost" | "anew": another fade takes its place) }. The caller asks for each of its players, every tick:
--   KH2Sora.TownFadeStep(ply[, gone]) (gone: he leaves the server | "stop": light again where he is) ; KH2Sora.TownFaded(ply) -> bool    he is there, in the dark, and his PC has said that it is ready (or was asked long enough)
--   KH2Sora.TownLink(w, link)          sh_town.lua: the passages one can walk through (core/townpass.lua), called when the areas are known; link = Load.link
-- A passage is open for all while both its areas stand; not while a boss is fought within FIGHT of it (then its closing walls stand, and whoever is in it, or gets into it, is put out).
-- Its pieces are everybody's, so whose PC lacks the ground behind it is put back just before a line STOP u before the middle (no room there: on the nearest free place of his area): up
-- to there and beyond he has ground of his own.
-- Doors of ours (Town.DOORS): the player's command kh2sora_town_door (cl_towndoor.lua) opens the one he stands before; from there on it is a way as KH2's.
--   kh2sora_dbg_town_go <id> (host, kh2sora_debug_tools 1)     onto the first way into that area: by its id, its name or KH2's number (core/town.lua Town.find)
-- To the clients: Global2 "kh2sora_town_box_<n>" = the box of each area that stands ("" = it does not) ; net "kh2sora_town_go": stage (2 bits: 0 over, 1 darker, 2 he is there:
-- say when it is ready, 3 back), area (8 bits). From a client the same message, the area alone: its picture is ready. It counts only for one who waits in the dark for that area.
-- Area 0 = the Sandlot's day (sv_town.lua), to all: stage 1 and the day (8 bits): its ground comes in Load.LEAD s ; stage 3: it does not come
-- Log: "TOWN areas n= pieces= ms= ticks= worst=", "TOWN area <key> stays closed: <why>", "TOWN pass <key>-<key> open|shut", "TOWN stop ply= pass=", "TOWN go ply= from= to= wait= late=", "TOWN out ply= area="
if not SERVER then return end
local NetEnd = include("kh2sora/core/netend.lua")
assert(NetEnd, "kh2sora: core/netend.lua did not load")
local Town, Load, Pass = KH2Sora.Town, KH2Sora.TownLoad, KH2Sora.TownPass
local SWITCH, NET, BOX, HOOK = "kh2sora_feature_townareas", "kh2sora_town_go", "kh2sora_town_box_", "kh2sora_townload"
local PASS, FIGHT, LOOK = "kh2sora_town_pass", 1000, 0.25 -- u, s (ours)
local STOP = 48 -- u before a passage's middle: who may not go on is put back there (ours: more than anybody runs in a tick)
local BODY = 24 -- u beyond a passage's ends: whoever's middle is nearer to a closing wall may have it in his body (ours: half a player's width across, and a little)
local OVER = { 1, 5, 9, 14, 19 } -- u over KH2's place of arrival: as high as he climbs, no higher (ours)
local LINE = "Your PC does not have this part of Twilight Town yet. Run Setup to see the rest of the town."
local FULL, WAIT = "There is no room at the other side of this door just now. Wait a moment.", 0.5 -- s
util.AddNetworkString(NET)

local function weak() return setmetatable({}, { __mode = "k" }) end
local T, home = nil, nil -- sv_town.lua's functions, its `up`
local K = nil -- those functions, also while the Sandlot stands alone (the fade)
local areas, order = {}, {} -- [n] = area ; the others, in the table's order
local W = nil -- Load.world
local was, open, ready, goes, told, says, full = weak(), weak(), weak(), {}, weak(), weak(), weak() -- full = no room at the other side: look again then
local turn = 0

local function numbers(area) -- KH2's of all its days
	local out = {}
	for i, key in ipairs(area.days) do out[i] = tonumber(key:match("%d+$")) end
	return out
end

local M = {}
local word, shut, lookAt = "", {}, 0 -- of the passages

-- the boss fight of those near it. One who stands in it himself when it begins: no wall comes down on him ; closed = it is shut already, and stays so
local function fought(p, closed)
	if GetGlobal2String("kh2sora_boss_on", "") ~= "1" or not KH2Sora.InBossFight then return false end
	local near = false
	for _, ply in ipairs(player.GetAll()) do
		if KH2Sora.InBossFight(ply) then
			local at = ply:GetPos()
			if not closed and Pass.inside(p.door, at.x, at.y, at.z, BODY) then return false end
			near = near or Pass.far(p.door, at.x, at.y, at.z) <= FIGHT
		end
	end
	return near
end
local function put(ply, n) -- the nearest place of that area
	local at, yaw = T.place(ply, true, areas[n])
	if at then K.bring(ply, at, yaw) end
	was[ply] = n
end
local function passes(quiet) -- quiet: the pieces are not there yet
	local now, turned = {}, {}
	for _, u in pairs(areas) do u.open = nil end
	for _, p in ipairs(W.passes or {}) do
		local id = p.ka .. "-" .. p.kb
		local no = fought(p, shut[id])
		if shut[id] ~= no then
			turned[#turned + 1], shut[id] = p, no
			KH2Sora.Log("TOWN pass %s %s", id, no and "shut" or "open")
		end
		p.open = not no and p.ib ~= nil
		if p.open then
			for _, s in ipairs({ { p.a, p.ka, p.ia }, { p.b, p.kb, p.ib } }) do
				local u = areas[s[1]]
				u.open = u.open or {}
				u.open[s[3]] = true
				now[#now + 1] = s[2] .. ":" .. s[3]
			end
		end
	end
	now = table.concat(now, " ")
	if now ~= word then
		word = now
		SetGlobal2String(PASS, word)
	end
	if quiet then return end
	-- every time, not only when it shuts: the walls come some ticks later, and there are other ways in (the pieces themselves: the next ticks' restore)
	for _, p in ipairs(W.passes) do
		if shut[p.ka .. "-" .. p.kb] then
			for _, ply in ipairs(player.GetAll()) do
				local at = ply:GetPos()
				-- (at its ends only who is stuck: one may stand close to the closed wall outside)
				if T.walks(ply) and (Pass.inside(p.door, at.x, at.y, at.z) or Pass.inside(p.door, at.x, at.y, at.z, BODY) and not T.free(ply, at, true)) then put(ply, Pass.along(p.door, at.x, at.y) > 0 and p.b or p.a) end
			end
		end
	end
end

function M.world(quiet)
	local rows = {}
	for i, u in ipairs({ home, unpack(order) }) do
		local at = { u.base.x, u.base.y, u.base.z }
		local lo, hi = Load.box(Load.words(at, u.lo, u.hi))
		rows[i] = { n = u.area, key = u.key, nums = numbers(Town.AREAS[u.area]), part = Town.AREAS[u.area].part, at = at, lo = lo, hi = hi, t = KH2Sora.TownTable(u.key) }
		SetGlobal2String(BOX .. u.area, Load.words(at, u.lo, u.hi))
	end
	W = Load.world(rows, Town.DOORS)
	KH2Sora.TownWorld = W
	KH2Sora.TownLink(W, Load.link)
	passes(quiet)
end

local function whereIs(ply)
	local p = ply:GetPos()
	local n = Load.where(W, p.x, p.y, p.z, was[ply])
	was[ply] = n
	return n
end
function M.of(ply) return areas[whereIs(ply)] or home end
function M.area(n) return areas[n] end
function M.restore() for _, u in ipairs(order) do T.restore(u) end end
function M.grounds()
	if W.grounds then return W.grounds end
	local out, group = {}, {}
	for _, u in ipairs(order) do group[u.area] = { u } end
	for _, p in ipairs(W.passes) do -- (what one can walk between is one ground. A fight's closed door stays a way for them: the wall itself stops them)
		local a, b = group[p.a], group[p.b]
		if p.ib and a and b and a ~= b then
			for _, u in ipairs(b) do a[#a + 1], group[u.area] = u, a end
		end
	end
	for _, u in ipairs(order) do
		local g = group[u.area]
		if g[1] == u then
			local list = {}
			for i, v in ipairs(g) do
				local open = {}
				for _, p in ipairs(W.passes) do
					if p.ib and p.a == v.area then open[p.ia] = true elseif p.ib and p.b == v.area then open[p.ib] = true end
				end
				list[i] = { t = KH2Sora.TownTable(v.key), at = { v.base.x, v.base.y, v.base.z }, open = open }
			end
			out[#out + 1] = { t = g[2] and Pass.one(list) or list[1].t, at = list[1].at }
		end
	end
	W.grounds = out
	return out
end

-- has his PC that area's ground. (Asked every tick: worked out only when his word is new)
local function may(ply, n)
	if KH2Sora.TownPlain(ply) then return false end
	if n == home.area then return true end
	if ply:IsBot() then return true end
	local his, s = ply:GetInfo("kh2sora_town_has"), says[ply]
	if not s or s.his ~= his then
		s = { his = his }
		says[ply] = s
	end
	if s[n] == nil then s[n] = KH2Sora.TownHas(ply, areas[n].key, areas[n].hash) end
	return s[n]
end
local function tell(ply)
	if told[ply] or ply:IsBot() then return end
	told[ply] = true
	KH2Sora.Say(ply, LINE)
end

-- ---------------------------------------------------------------- through a door
local function send(ply, stage, n)
	if ply:IsBot() then return end
	net.Start(NET)
	net.WriteUInt(stage, 2)
	net.WriteUInt(n, 8)
	NetEnd.to(ply)
end
function KH2Sora.TownPassing(ply) return goes[ply] ~= nil end
local function safe(ent) if goes[ent] then return true end end -- (he cannot do anything: nothing hurts him)
local function free(ply, g)
	if g.froze then
		g.froze = nil
		ply:Freeze(false)
	end
end
local function over(ply)
	goes[ply] = nil
	if next(goes) == nil then hook.Remove("EntityTakeDamage", HOOK) end
end
-- where he comes in -> place, yaw | nil: nobody is put into another. KH2's own place first; somebody on it: the nearest free one of ours
local function arrival(ply, d)
	local at, yaw, room = T.place(ply, d.at and Vector(d.at[1], d.at[2], d.at[3]) or true, areas[d.to])
	if d.at and not (at and room and (at.x - d.at[1]) ^ 2 + (at.y - d.at[2]) ^ 2 <= 1) then -- (it is none of ours: a stair, a steep piece. He comes in there if his body has room, from its ground up)
		for _, up in ipairs(OVER) do
			local own = Vector(d.at[1], d.at[2], d.at[3] + up)
			if T.free(ply, own) then return own, d.yaw or yaw end
		end
	end
	if at and room then return at, d.yaw or yaw end
end
local function quit(ply, g, why) -- light again where he is
	free(ply, g)
	send(ply, 0, 0)
	over(ply)
	if g.door.over then g.door.over(ply, why) end
end
local function changes(ply) local g = ply.kh2sora_drive return g ~= nil and g.pending == true end -- he is changing into a Drive Form: the door waits, or he would have paid for nothing
local function hold(ply, g) -- he stands still ; not in the change itself: GMod runs no step of one it holds, so the form would never come (seen live, 2026-12-25). Nobody can move in it anyway
	if g.at == "out" and changes(ply) then return free(ply, g) end
	if g.froze or ply:IsFrozen() then return end
	g.froze = true
	ply:Freeze(true)
end
local function drive(ply, g)
	local d = g.door
	if not (d.any and g.at == "out" and ply:Alive()) and (not K.walks(ply) or ply:InVehicle()) then return quit(ply, g, "lost") end -- (dead, or somebody lets him fly)
	if g.at == "out" and (d.stop or K.fighter)(ply) then -- (a duel or a boss fight has begun for him: he stays here)
		open[ply] = true -- (as for one who comes here in a fight: after it the door takes him)
		return quit(ply, g, "stays")
	end
	if g.at == "out" then hold(ply, g) end
	if g.at == "out" and changes(ply) and CurTime() - g.t < Load.OUT + Load.MOST then return end -- (he has asked for a form on the way into the dark: it stays dark until he has it)
	if g.at == "dark" and d.wait and d.wait(ply) then return end
	local what = Load.step(g, CurTime(), ply:IsBot() or ready[ply] == true)
	if what == "move" and d.put then
		if d.put(ply) == false then return quit(ply, g, "stays") end
		was[ply], open[ply] = nil, nil
		send(ply, 2, d.to)
	elseif what == "move" then
		local at, yaw = arrival(ply, d)
		if not at then -- (it has become full while his screen went dark)
			open[ply], full[ply] = true, CurTime() + WAIT
			return quit(ply, g, "stays")
		end
		K.bring(ply, at, yaw)
		was[ply] = d.to
		send(ply, 2, d.to)
	elseif what == "in" then
		free(ply, g)
		send(ply, 3, g.door.to)
		KH2Sora.Log("TOWN go ply=%d from=%d to=%d wait=%.2f late=%d", ply:EntIndex(), d.from or 0, d.to, g.wait, g.late and 1 or 0)
	elseif what == "end" then
		over(ply)
		if d.over then d.over(ply, "done") end
	end
end
local function begin(ply, door)
	local g, old = Load.go(door, CurTime()), goes[ply]
	if old and old.door.over then old.door.over(ply, "anew") end -- (whoever asked for that one hears that it is over)
	ready[ply] = nil
	if old then g.froze = old.froze end -- (out of a door's dark into this one)
	hold(ply, g)
	ply:SetLocalVelocity(Vector(0, 0, 0))
	if next(goes) == nil then hook.Add("EntityTakeDamage", HOOK, safe) end
	goes[ply] = g
	send(ply, 1, door.to)
end
function KH2Sora.TownFade(ply, door)
	door.own = true
	K = K or KH2Sora.TownTools -- (another map: the town has never stood)
	begin(ply, door)
end
function KH2Sora.TownFadeStep(ply, gone)
	local g = goes[ply]
	if not g or not g.door.own then return end
	if gone == "stop" then quit(ply, g, "lost") elseif IsValid(ply) and not gone then drive(ply, g) else over(ply) end
end
function KH2Sora.TownFaded(ply)
	local g = goes[ply]
	return g ~= nil and g.at == "dark" and (ply:IsBot() or ready[ply] == true or CurTime() - g.t >= Load.MOST)
end

function M.player(ply)
	local g = goes[ply]
	if g then
		if not g.door.own then drive(ply, g) end
		return g.at ~= "in" and g.at ~= "over"
	end
	if not T.walks(ply) then
		open[ply] = nil
		return false
	end
	local n = whereIs(ply)
	if #W.passes > 0 then
		local at = ply:GetPos()
		for _, p in ipairs(W.passes) do
			if p.open and Pass.inside(p.door, at.x, at.y, at.z) then
				local a, b, along = may(ply, p.a), may(ply, p.b), Pass.along(p.door, at.x, at.y)
				if a ~= b and (a and along or -along) > -STOP then
					local d, by = p.door, (a and -1 or 1) * (STOP + 2) - along
					local to, eye = Vector(at.x + d.nx * by, at.y + d.ny * by, at.z), ply:EyeAngles()
					if T.free(ply, to, true) then
						K.bring(ply, to, eye.y)
						ply:SetEyeAngles(eye)
						was[ply] = a and p.a or p.b
					else
						put(ply, a and p.a or p.b)
					end
					KH2Sora.Log("TOWN stop ply=%d pass=%s-%s", ply:EntIndex(), p.ka, p.kb)
					tell(ply)
					return true
				end
			end
		end
	end
	if n ~= home.area and not may(ply, n) then
		was[ply] = nil
		if T.home(ply) then
			KH2Sora.Log("TOWN out ply=%d area=%d", ply:EntIndex(), n)
			tell(ply)
		end
		return true
	end
	local p = ply:GetPos()
	local d = Load.door(W, n, p.x, p.y, p.z)
	if not d then
		full[ply] = nil
		open[ply] = true -- (whoever arrives inside a box has to come out of it first)
	elseif open[ply] and not ply:InVehicle() then
		if not may(ply, d.to) then
			open[ply] = nil
			tell(ply)
		elseif not T.fighter(ply) and not changes(ply) and CurTime() >= (full[ply] or 0) then
			if not arrival(ply, d) then
				if not full[ply] and not ply:IsBot() then KH2Sora.Say(ply, FULL) end
				full[ply] = CurTime() + WAIT
				return false
			end
			open[ply], full[ply] = nil, nil
			begin(ply, d)
			return true
		end
	end
	return false
end

-- a door of ours: he has pressed. All that shuts KH2's doors for him shuts this one
local pressed = weak() -- after a refusal: until then his presses count for nothing (`full` is emptied each tick he stands in no door of KH2's)
function M.press(ply)
	if goes[ply] or not ply:Alive() or not T.walks(ply) or ply:InVehicle() or T.fighter(ply) or changes(ply) then return end
	local p = ply:GetPos()
	local d = Load.door(W, whereIs(ply), p.x, p.y, p.z, true)
	if not d or CurTime() < (pressed[ply] or 0) then return end
	local no = not may(ply, d.to) and LINE or not arrival(ply, d) and FULL
	if no then
		pressed[ply] = CurTime() + WAIT
		return KH2Sora.Say(ply, no)
	end
	begin(ply, d)
end
concommand.Add("kh2sora_town_door", function(ply) if IsValid(ply) and W then M.press(ply) end end, nil, "Twilight Town: through the door you stand before, where one opens with a button")

net.Receive(NET, function(_, ply)
	local n, g = net.ReadUInt(8), goes[ply]
	if g and g.at == "dark" and g.door.to == n then ready[ply] = true end
end)

-- ---------------------------------------------------------------- the ground
-- an area with somebody in it is looked at each tick, of the others one
function M.tick()
	for ply in pairs(goes) do if not IsValid(ply) then over(ply) end end
	turn = turn % #order + 1
	T.restore(order[turn])
	for i, u in ipairs(order) do
		if u.busy and i ~= turn then T.restore(u) end
		u.busy = nil
	end
	for _, n in pairs(was) do if areas[n] then areas[n].busy = true end end
	if #W.passes > 0 and CurTime() >= lookAt then
		lookAt = CurTime() + LOOK
		passes()
	end
end

function M.down()
	for ply, g in pairs(goes) do
		if not g.door.own then
			if IsValid(ply) then
				free(ply, g)
				send(ply, 0, 0)
			end
			over(ply)
		end
	end
	for n in pairs(areas) do SetGlobal2String(BOX .. n, "") end
	if word ~= "" then SetGlobal2String(PASS, "") end
	word, shut, lookAt = "", {}, 0
	KH2Sora.TownWorld, KH2Sora.TownMore, W, home, T = nil, nil, nil, nil, nil
	areas, order, was, open, ready, says, full = {}, {}, weak(), weak(), weak(), weak(), weak()
end

-- All their grounds in one go hold the server for half a second and more. While a map begins nobody is there to notice; else (the switch, with players about) it is one bit a tick, an
-- area's table or its pieces. Nobody can be over there before the end: until M stands there is no door, and everybody is in the Sandlot
local function build(up, tools, rest)
	local pieces, from, list = 0, Town.AREAS[up.area].at, {}
	local byId = { [Town.AREAS[up.area].id] = up }
	for n, area in ipairs(Town.AREAS) do
		if n ~= up.area then
			rest()
			local u, why = tools.read(area, 0)
			local beside, at = area.by and byId[area.by], area.at
			if u and area.by then -- (its place: what both tables say)
				local r = beside and Pass.to(KH2Sora.TownTable(beside.key), u.key)
				local back = beside and Pass.to(KH2Sora.TownTable(u.key), beside.key)
				if r and back and Pass.fits(r, back) then at = r.at else u, why = nil, "no passage to the " .. area.by end
			end
			if u then
				u.area, u.ents, u.pieces = n, {}, KH2Sora.TownPieces(u.key)
				u.base = beside and beside.base + Vector(at[1], at[2], at[3]) or up.base + Vector(at[1] - from[1], at[2] - from[2], at[3] - from[3])
				byId[area.id] = u
				list[#list + 1], pieces = u, pieces + #u.pieces
			else
				KH2Sora.Log("TOWN area %s stays closed: %s", area.days[1], tostring(why))
			end
		end
	end
	for _, u in ipairs(list) do
		rest()
		tools.restore(u)
	end
	if #list == 0 then return end
	rest()
	home, T, areas, order, turn = up, tools, { [up.area] = up }, list, 0
	for _, u in ipairs(list) do areas[u.area] = u end
	KH2Sora.TownMore = M
	M.world(true)
	M.restore() -- (what "Clean up everything" has taken meanwhile)
	return pieces
end
local JOB = HOOK .. "_build"
function KH2Sora.TownAreas(up, tools) -- up = nil: give it up
	hook.Remove("Tick", JOB)
	K = tools or K
	if KH2Sora.MobTown then KH2Sora.MobTown(up) end -- (sv_mobtown.lua: KH2's enemies in the town. nil: it goes)
	local cv = GetConVar(SWITCH)
	if not up or not (cv and cv:GetBool()) or #Town.AREAS < 2 then return end
	local co, ms, worst, ticks = coroutine.create(build), 0, 0, 0
	local function go()
		local t0 = SysTime()
		local ok, pieces = coroutine.resume(co, up, tools, coroutine.yield)
		local t = (SysTime() - t0) * 1000
		ms, worst, ticks = ms + t, math.max(worst, t), ticks + 1
		if ok and coroutine.status(co) ~= "dead" then return end
		hook.Remove("Tick", JOB)
		if not ok then
			KH2Sora.Log("TOWN areas: error: %s: the Sandlot stands alone", tostring(pieces))
			if KH2Sora.TownMore then M.down() end
			if KH2Sora.TownTramDown then KH2Sora.TownTramDown() end -- (it may stand already; the Sandlot has none)
			for _, e in ipairs(ents.FindByClass("kh2sora_town")) do if e:GetArea() ~= up.area then e:Remove() end end
		elseif pieces then
			KH2Sora.Log("TOWN areas n=%d pieces=%d ms=%.1f ticks=%d worst=%.1f", #order + 1, pieces, ms, ticks, worst)
		end
		KH2Sora.TownOnly(tools.key()) -- (nobody needs the tables of those that stay closed)
		tools.nav()
	end
	if #player.GetAll() > 0 then return hook.Add("Tick", JOB, go) end
	repeat go() until coroutine.status(co) == "dead"
end

concommand.Add("kh2sora_dbg_town_go", function(ply, _, args)
	local cv = GetConVar("kh2sora_debug_tools")
	if not (cv and cv:GetBool()) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_town_go refused: kh2sora_debug_tools is 0") end
	if not IsValid(ply) or not (game.SinglePlayer() or ply:IsListenServerHost()) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_town_go refused: host only") end
	if not W then return KH2Sora.Log("debug: ERROR kh2sora_dbg_town_go: only one area stands (kh2sora_feature_townareas 1, and a build that has more)") end
	local n, ids = Town.find(table.concat(args, " ")), {}
	local u = areas[n or 0]
	if not u then
		for i, area in ipairs(Town.AREAS) do if areas[i] then ids[#ids + 1] = area.id end end
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_town_go %s%s", table.concat(ids, " "), n and " (" .. Town.AREAS[n].name .. " does not stand: not in this build, or closed)" or "")
	end
	local e = KH2Sora.TownTable(u.key).entries[1]
	local at, yaw = T.place(ply, u.base + Vector(e[2], e[3], e[4]), u)
	if not at then return KH2Sora.Log("debug: ERROR kh2sora_dbg_town_go: no place for him there") end
	T.put(ply, at, yaw, true)
	was[ply], open[ply] = n, nil
end)
