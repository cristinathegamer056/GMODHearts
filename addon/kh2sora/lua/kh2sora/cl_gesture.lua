-- The gestures on this player's screen, choosing one (plan 2026-12-29 gestures, lane E3; ours: their row has Party's place on the second page of KH2's menu). What they are and when they end:
-- core/gesture.lua, the server's glue. The rows: core/gesturemenu.lua ; the page: cl_cmenu.lua ; the settings' row: core/setmenu.lua.
--   KH2Sora.GestureRows(fresh) -> rows | nil     core/gesturemenu.lua's ; nil = kh2sora_feature_gestures 0. fresh (a press): his state is read now, else every AGE
--   KH2Sora.GestureWhy() -> nil | key of GestureMenu.WHY      why he cannot now ; the server's word counts
--   KH2Sora.GestureChoose(id, src) -> ok, why      asks the server ; refused here: the reason in our box
--   KH2Sora.GestureTell(why)                     that line
--   KH2Sora.GestureList() -> { LIST's entries this build has } | nil ; KH2Sora.GestureLast() -> the id used last in this game | nil
-- From sh_gesture.lua: KH2Sora.GestureState(ply) -> what core/gesture.lua can asks for ; KH2Sora.GestureAsk(id) sends the wish (the one he is in: it ends).
-- Commands: kh2sora_gestures (opens / closes the page), kh2sora_gesture <name>. No key by itself.
-- Logs: "GESTURE pick <id> ok=0|1 why=.. src=.." ; once: "GESTURES not in this build: <ids>"
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Gesture = include("kh2sora/core/gesture.lua")
local GestureMenu = include("kh2sora/core/gesturemenu.lua")
assert(Gesture and GestureMenu, "kh2sora: a gesture core file did not load")

local REL = "kh2sora/gen/gestures.lua"
local AGE = 0.1 -- s, ours (as cl_cmenu.lua ROWS_AGE)
local cvOn = GetConVar("kh2sora_feature_gestures")
local view, built, last = GestureMenu.new(), nil, nil
local rows, rowsAt = nil, -1

local function on() return cvOn ~= nil and cvOn:GetBool() end

local function have() -- this PC's own build: a player whose build lacks one cannot choose it
	if not built then
		built = Gesture.check(KH2Sora.GenLoad:read(REL, { mine = true, once = true })) -- (what the rules take too: sh_gesture.lua)
		local no = GestureMenu.lacks(Gesture.LIST, built)
		if no then KH2Sora.Log("GESTURES not in this build: %s", no) end
	end
	return built
end

function KH2Sora.GestureWhy()
	if not on() then return "off" end
	local ply = LocalPlayer()
	if not IsValid(ply) or not KH2Sora.IsSora(ply) then return "sora" end
	if KH2Sora.GestureHostLacks and KH2Sora.GestureHostLacks() then return "hostbuild" end
	local s = KH2Sora.GestureState and KH2Sora.GestureState(ply)
	if not s then return "busy" end
	local ok, why = Gesture.can(s)
	return not ok and (why or "busy") or nil
end

function KH2Sora.GestureRows(fresh)
	if not on() then return nil end
	local t = RealTime()
	if fresh or not rows or t - rowsAt >= AGE or t < rowsAt then
		rows, rowsAt = GestureMenu.fill(view, Gesture.LIST, have(), KH2Sora.GestureWhy(), last), t
	end
	return rows
end

function KH2Sora.GestureList()
	if not on() then return nil end
	local o = {}
	for _, e in ipairs(Gesture.LIST) do if have()[e.id] then o[#o + 1] = e end end
	return #o > 0 and o or nil
end
function KH2Sora.GestureLast() return last end

function KH2Sora.GestureTell(why)
	if KH2Sora.OwnLine then KH2Sora.OwnLine(GestureMenu.line(why), "gesture") end
end

function KH2Sora.GestureChoose(id, src)
	local why = not on() and "off" or not have()[id] and "nobuild" or KH2Sora.GestureWhy() or not KH2Sora.GestureAsk and "busy" or nil
	KH2Sora.Log("GESTURE pick %s ok=%d why=%s src=%s", id, why and 0 or 1, why or "-", src)
	if why then
		KH2Sora.GestureTell(why)
		return false, why
	end
	last = id
	KH2Sora.GestureAsk(id)
	return true
end

concommand.Add("kh2sora_gestures", function()
	if not on() then return KH2Sora.GestureTell("off") end
	if KH2Sora.CMenuGestures and KH2Sora.CMenuGestures("cmd") then return end
	if KH2Sora.OwnLine then KH2Sora.OwnLine("The gestures are in the GMODHearts settings too, on the page Sora.", "gesture") end -- (KH2's screen is off, or he holds another weapon)
end, nil, "GMODHearts gestures: open / close their page in KH2's command menu (kh2sora_feature_gestures 1; bind it to a key)")

local names = {}
for i, e in ipairs(Gesture.LIST) do names[i] = e.id end
names = table.concat(names, "|")
concommand.Add("kh2sora_gesture", function(_, _, args)
	local id = string.lower(args and args[1] or "")
	for _, e in ipairs(Gesture.LIST) do
		if e.id == id then return KH2Sora.GestureChoose(id, "cmd") end
	end
	KH2Sora.Log("ERROR usage: kh2sora_gesture %s", names)
end, nil, "GMODHearts gestures: play one (" .. names .. "); the same again ends it")
