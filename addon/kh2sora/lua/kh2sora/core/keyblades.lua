-- KH2 Keyblade choice as pure logic (keyblades task 6): which of the 24 Keyblades a Sora holds and what it changes. Units KH cm.
-- Under GMod: local Keyblades = include("kh2sora/core/keyblades.lua"). Tables come from the user's own build (gen/keyblades.lua,
-- gen/kbtrail.lua, gen/kbreach.lua, gen/kbsounds.lua, read by KH2Sora.GenLoad); a missing table or row = the Kingdom Key's value.
--   Keyblades.KK = the Kingdom Key's row { set, item, name, str, mag, abil_item, bank } (the fallback)
--   Keyblades.index(rows) -> by_set (always has "00"); Keyblades.valid(by_set, set) -> bool; Keyblades.row(by_set, set) -> row
--   Keyblades.pick(by_set, feature_on, lock, server_set, want) -> set, why
--     why: "off" (feature 0: "00"), "lock" (the server's for everyone), "ok" (want), "default" (no want: the server's),
--     "unknown" (want is no Keyblade of this build: the server's). An invalid server set = "00".
--   Keyblades.attack(row) -> Attack (Damage.sora_str's argument); two Keyblades: the sum (Forms.attack, EXE).
--     One source for Attack: Forms.KEYBLADES str; index() puts it over the gen rows' (a builder test compares the two)
--   Keyblades.trail(kbtrail, set) -> { inner, outer, samples }   Keyblades.wall_reach(kbtrail, set) -> cm (the trail's outer edge)
--   Keyblades.wall_tip(grip, tip, reach) -> tip'   the blade line's end at reach cm from the grip (the wall test's line)
--   Keyblades.latch(L, swing, started, read, ...) -> L', value   what read(...) gave at the swing's start, for the whole swing
--     (L keeps this swing and the one before: a re-prediction may run both). A start seen again reads again: the snapshot
--     that replays it holds what the server had then. No latch (joined mid-swing): the live value.
--   Keyblades.reach(kbreach, set) -> its attack spheres | nil (nil: Params' Kingdom Key spheres)
--   Keyblades.ability(row, defs) -> Abil.DEFS name | nil (nil: no GMod system for it)
--   Keyblades.add_copy(set_tbl, name) -> new ability table with one more copy (KH2: on while held, no AP, adds to equipped
--     copies; EXE)
--   Keyblades.form_slot(main, slot) -> slot, clash   a form's own Keyblade; the same blade twice -> the Kingdom Key (GUESS)
--   Keyblades.snd_key(key, bank, kbsounds) -> entry { file, vol, dur, variants } | nil   the row of gen/kbsounds.lua, same shape
--     as gen/sounds.lua files (SndVariant.pick takes it); nil = play the Kingdom Key's clip
--   Keyblades.mesh(set, body, hand, has) -> model path | nil   body "sora" or a form key, hand "r" | "l"; has(path) -> bool
--     (this client's build: the blade and the animation model it $includemodel-s); nil = draw the Kingdom Key as with the
--     feature off
local Params, FxPick, Forms
if include then
	Forms = include("kh2sora/core/forms.lua")
	Params = include("kh2sora/core/params.lua")
	FxPick = include("kh2sora/core/fxpick.lua")
	assert(Params and FxPick and Forms, "kh2sora: keyblades.lua deps failed to load")
else
	Forms = require("kh2sora.core.forms")
	Params = require("kh2sora.core.params")
	FxPick = require("kh2sora.core.fxpick")
end

local Keyblades = {}

-- DATA 03system item 41 -> stat 80 (keyAttack), Magic 1, ability item 542 Damage Control; DATA W_EX010.a.us bank 500
Keyblades.KK = { set = "00", item = 41, name = "Kingdom Key", str = Params.keyAttack.value, mag = 1, abil_item = 542, bank = 500 }

function Keyblades.index(rows)
	local out = { ["00"] = Keyblades.KK }
	for _, r in ipairs(type(rows) == "table" and rows or {}) do
		if type(r.set) == "string" then
			local c, f = {}, Forms.kb_row(r.set)
			for k, v in pairs(r) do c[k] = v end
			c.str = f and f.str or r.str
			out[r.set] = c
		end
	end
	return out
end

function Keyblades.valid(by_set, set)
	return type(set) == "string" and by_set ~= nil and by_set[set] ~= nil
end

function Keyblades.row(by_set, set)
	return Keyblades.valid(by_set, set) and by_set[set] or Keyblades.KK
end

function Keyblades.pick(by_set, feature_on, lock, server_set, want)
	if not feature_on then return "00", "off" end
	local server = Keyblades.valid(by_set, server_set) and server_set or "00"
	if lock then return server, "lock" end
	if want == nil or want == "" then return server, "default" end
	if Keyblades.valid(by_set, want) then return want, "ok" end
	return server, "unknown"
end

function Keyblades.attack(row)
	return row.str
end

function Keyblades.trail(kbtrail, set)
	local r = kbtrail and kbtrail[set]
	if r then return { inner = r.inner, outer = r.outer, samples = r.samples } end
	return { inner = Params.trailInner.value, outer = Params.trailOuter.value, samples = Params.trailSamples.value }
end

function Keyblades.wall_reach(kbtrail, set)
	local r = kbtrail and kbtrail[set]
	return r and math.floor(r.outer + 0.5) or FxPick.WALL_REACH -- rounded as WALL_REACH is (78.1 -> 78)
end

function Keyblades.wall_tip(grip, tip, reach)
	local x, y, z = tip.x - grip.x, tip.y - grip.y, tip.z - grip.z
	local l = math.sqrt(x * x + y * y + z * z)
	if not reach or l < 1e-4 then return tip end
	local k = reach / l
	return { x = grip.x + x * k, y = grip.y + y * k, z = grip.z + z * k }
end

-- reaches = { r = KH cm | nil, l = KH cm | nil } (KH2Sora.HeldWallReaches); hand = a form hand's data key ("<form>_r" /
-- "<form>_l"), nil = base Sora's one blade (right)
function Keyblades.hand_reach(reaches, hand)
	if not reaches then return nil end
	if type(hand) == "string" and hand:sub(-2) == "_l" then return reaches.l end
	return reaches.r
end

function Keyblades.reach(kbreach, set)
	return kbreach and kbreach[set] or nil
end

function Keyblades.ability(row, defs)
	for name, d in pairs(defs) do
		if d.item and d.item == row.abil_item then return name end
	end
	return nil
end

function Keyblades.add_copy(set_tbl, name)
	local out = {}
	for k, v in pairs(set_tbl or {}) do out[k] = v end
	if name then out[name] = (out[name] or 0) + 1 end
	return out
end

Keyblades.form_slot = Forms.form_slot

function Keyblades.latch(L, swing, started, read, ...)
	L = L or {}
	if started then
		if L.swing ~= swing then L.prev, L.prevValue = L.swing, L.value end
		L.swing, L.value = swing, read(...)
	end
	if swing ~= nil then
		if L.swing == swing then return L, L.value end
		if L.prev == swing then return L, L.prevValue end
	end
	return L, read(...)
end

function Keyblades.snd_key(key, bank, kbsounds)
	local n = type(key) == "string" and tonumber(key:match("^se/se500%.win32%.scd#(%d+)$"))
	local b = n and kbsounds and kbsounds[tostring(bank)]
	return b and b[n] or nil
end

Keyblades.mesh = Forms.kb_mesh

return Keyblades
