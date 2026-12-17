-- The item slot editor as pure state (items plan task 5). No GMod globals; cl_items.lua draws it and reads the devices.
-- Ours, not KH2's camp page (that page's art comes with the ability screen of HUD H4); the order none, Potion .. Megalixir is
-- core/items.lua's.
--   IM.new(list [, sets, held]) -> e { cur = 1..8, list = 8 ids (a copy), changed = false, tab = "items" | "kb", kb = the row of sets, top =
--     the first row shown }     sets = the Keyblades' set codes in order, held = the one in his hand (the cursor starts there)
--   IM.tabs(e, items, kb)            which of the two tabs there are now (a switched off feature has none)
--   IM.route(e, ev) -> sound | nil, close, set     ev = fresh presses: up down left right confirm cancel l1 r1. Items: confirm = right.
--     Keyblades: left / right = a page, confirm -> set = the one to hold. l1 / r1 = the other tab
--   IM.fresh(L, held, press) -> the new presses: L.last = the buttons seen last, press = one-shot live presses
local Items
if include then
	Items = include("kh2sora/core/items.lua")
else
	Items = require("kh2sora.core.items")
end
local bit = bit or require("bit") -- luacheck: ignore

local IM = {}

local function wrap(i, n) return (i - 1) % n + 1 end
local function show(e) -- the cursor's row is in sight
	e.top = math.max(math.min(e.top, e.kb), e.kb - Items.SLOTS + 1)
end

function IM.new(list, sets, held)
	local e = { cur = 1, list = {}, changed = false, tab = "items", items = true, sets = sets or {}, kb = 1, top = 1 }
	for i, s in ipairs(e.sets) do
		if s == held then e.kb = i end
	end
	show(e)
	for i = 1, Items.SLOTS do e.list[i] = list and list[i] or 0 end
	return e
end

function IM.tabs(e, items, kb)
	e.items, e.kbs = items, kb and #e.sets > 0
	if e.tab == "items" and not items and e.kbs then e.tab = "kb" end
	if e.tab == "kb" and not e.kbs then e.tab = "items" end
end

function IM.route(e, ev)
	if ev.cancel then return "cancel", true end
	if ev.l1 or ev.r1 then
		if not (e.items and e.kbs) then return nil end
		e.tab = e.tab == "items" and "kb" or "items"
		return "page"
	end
	local d = (ev.down and 1 or 0) - (ev.up and 1 or 0)
	if e.tab == "kb" then
		local n, page = #e.sets, (ev.right and 1 or 0) - (ev.left and 1 or 0)
		if ev.confirm then return nil, nil, e.sets[e.kb] end
		if d == 0 and page == 0 then return nil end
		e.kb = d ~= 0 and wrap(e.kb + d, n) or math.max(1, math.min(n, e.kb + page * Items.SLOTS))
		show(e)
		return "cursor"
	end
	if d ~= 0 then
		e.cur = wrap(e.cur + d, Items.SLOTS)
		return "cursor"
	end
	local s = ((ev.right or ev.confirm) and 1 or 0) - (ev.left and 1 or 0)
	if s == 0 then return nil end
	e.list[e.cur] = (e.list[e.cur] + s) % (#Items.ROWS + 1)
	e.changed = true
	return "decide"
end

function IM.fresh(L, held, press)
	local new = bit.bor(bit.band(held, bit.bnot(L.last or 0xFFFF)), press or 0)
	L.last = held
	return new
end

return IM
