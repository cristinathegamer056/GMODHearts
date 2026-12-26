-- The usable ladders (func_useableladder) for sh_engmove.lua: KH2Sora.Ladders = { { x0, y0, z0, x1, y1, z1 }, ... }, their two ends as places of a player's feet.
-- The map's own say them as the map is made (EntityKeyValue); one made later (an addon, a tool, a loaded saved game) is asked itself, a tick after it is there. Only the
-- server knows them: it tells the clients for their prediction, each one as he comes and all of them when something has changed.
KH2Sora = KH2Sora or {}
local NetEnd = include("kh2sora/core/netend.lua")
assert(NetEnd, "kh2sora: core/netend.lua did not load")
local ladders = KH2Sora.Ladders or {}
KH2Sora.Ladders = ladders
local CLASS = "func_useableladder"
if CLIENT then
	hook.Add("InitPostEntity", "kh2sora_ladders", function()
		net.Start("kh2sora_ladders")
		NetEnd.server()
	end)
	net.Receive("kh2sora_ladders", function()
		for i = #ladders, 1, -1 do ladders[i] = nil end
		for i = 1, net.ReadUInt(8) do
			local l = {}
			for k = 1, 6 do l[k] = net.ReadFloat() end
			ladders[i] = l
		end
	end)
	return
end

util.AddNetworkString("kh2sora_ladders")
local told, said = setmetatable({}, { __mode = "k" }), "" -- who has asked; what they were told last
local function tell(who)
	local n = math.min(#ladders, 255)
	net.Start("kh2sora_ladders")
	net.WriteUInt(n, 8)
	for i = 1, n do for k = 1, 6 do net.WriteFloat(ladders[i][k]) end end
	NetEnd.to(who)
end
local function word()
	local t = {}
	for i, l in ipairs(ladders) do t[i] = table.concat(l, " ") end
	table.sort(t) -- (a map cleaned up makes them again in any order)
	return table.concat(t, "|")
end
local function changed() -- once for all that changes in a moment
	timer.Create("kh2sora_ladders", 0.1, 1, function()
		local now = word()
		if now == said then return end
		said = now
		local who = {}
		for p in pairs(told) do if IsValid(p) then who[#who + 1] = p end end
		if who[1] then tell(who) end
	end)
end
net.Receive("kh2sora_ladders", function(_, ply)
	if not IsValid(ply) or told[ply] then return end
	told[ply] = true
	tell(ply)
end)

local function drop(ent)
	for i = #ladders, 1, -1 do if not IsValid(ladders[i].ent) or ladders[i].ent == ent then table.remove(ladders, i) end end
end
local function put(ent, a, b)
	drop(ent)
	ladders[#ladders + 1] = { a[1], a[2], a[3], b[1], b[2], b[3], ent = ent }
	changed()
end
local words = setmetatable({}, { __mode = "k" }) -- ladder -> { point0, point1 } as the map says them: places in the world
hook.Add("EntityKeyValue", "kh2sora_ladders", function(ent, key, value)
	if ent:GetClass() ~= CLASS then return end
	key = string.lower(key)
	if key ~= "point0" and key ~= "point1" then return end
	local x, y, z = string.match(value, "^%s*(%S+)%s+(%S+)%s+(%S+)")
	local e = words[ent] or {}
	words[ent] = e
	e[key] = { tonumber(x), tonumber(y), tonumber(z) }
	local a, b = e.point0, e.point1
	if a and b and #a == 3 and #b == 3 then put(ent, a, b) end
end)
-- The engine's own two points (Source's func_ladder.cpp, the names are in GMod's server.dll). Whether it keeps them as places in the world or from the ladder's own
-- place was not seen: they are never far from it, so the nearer of the two ways is right
local function ask(ent)
	if not IsValid(ent) or words[ent] then return end
	local a, b, o = ent:GetInternalVariable("m_vecPlayerMountPositionTop"), ent:GetInternalVariable("m_vecPlayerMountPositionBottom"), ent:GetPos()
	if not (isvector(a) and isvector(b)) or a.z == b.z then return end
	if a:Length() + b:Length() < (a - o):Length() + (b - o):Length() then a, b = a + o, b + o end
	put(ent, { a.x, a.y, a.z }, { b.x, b.y, b.z })
end
hook.Add("OnEntityCreated", "kh2sora_ladders", function(ent)
	if not IsValid(ent) or ent:GetClass() ~= CLASS then return end
	timer.Simple(0, function() ask(ent) end)
	timer.Simple(1, function() ask(ent) end) -- (one that got its points or its place a little later)
end)
hook.Add("EntityRemoved", "kh2sora_ladders", function(ent)
	if ent:GetClass() ~= CLASS then return end
	words[ent] = nil
	drop(ent)
	changed()
end)
hook.Add("InitPostEntity", "kh2sora_ladders", function()
	for _, ent in ipairs(ents.FindByClass(CLASS)) do ask(ent) end
end)
