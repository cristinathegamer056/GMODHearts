-- core/fxstore.lua's glue (D-FX-27): what the smoothing of KH2's effects has worked out is kept on this PC, garrysmod/data/kh2sora/smooth/<element>_<its key>.dat (some
-- 9 MB for a build), so that from the second time on it is read instead of worked out. Written one by one, never in a boss fight of this player's.
--   KH2Sora.FxStore.job(e, pause) -> st | false, why | nil    what cl_fx.lua's flowTick runs for an element with a name (e.store): read, else worked out and
--       put down for writing
-- The key (core/fxstore.lua) is in the name: a PC and a PS2-disc build on one PC have effects of the same names and would overwrite each other's. The newest KEEP of
-- an effect stay, so an older build's go when the next ones are written.
-- kh2sora_fx_store 0 = nothing read or written. kh2sora_test_fxstore 1 (TEST ONLY) = each one read is worked out as well and compared: "FX store same|DIFFERENT <name>"
-- kh2sora_debug_fx 1: "FX store read|wrote|left out <name> .."
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Store, FxFlow, FxDrive = include("kh2sora/core/fxstore.lua"), include("kh2sora/core/fxflow.lua"), include("kh2sora/core/fxdrive.lua")
local cvOn = CreateClientConVar("kh2sora_fx_store", "1", true, false, "1 = what \"Smoother KH2 effects\" has worked out is kept in garrysmod/data/kh2sora/smooth (about 9 MB) and read the next time", 0, 1)
local cvTest = CreateClientConVar("kh2sora_test_fxstore", "0", false, false, "TEST ONLY: 1 = what is read of the kept smoothing is worked out as well and compared")
local cvDebug = GetConVar("kh2sora_debug_fx")
local DIR = "kh2sora/smooth"
local KEEP = 2 -- files of one effect
local EVERY, SHARE = 0.25, 0.5 -- s from one file to the next; ms a frame to make its text (ours)
local S = { queue = {}, at = 0, stats = { read = 0, made = 0, wrote = 0, bad = 0 } }
KH2Sora.FxStore = S

local function dbg(f, ...) if cvDebug and cvDebug:GetBool() then KH2Sora.Log(f, ...) end end
local function plain(name) return (name:lower():gsub("[^%w_]", "-")) end
local function path(name, key) return ("%s/%s_%08x.dat"):format(DIR, plain(name), key) end
-- the others of this effect: only the newest stay, and none of the first version (without a key; never released)
local function tidy(name, mine)
	local n, old = plain(name), {}
	for _, f in ipairs(file.Find(DIR .. "/" .. n .. "_*.dat", "DATA") or {}) do
		local p = DIR .. "/" .. f
		if p ~= mine and #f == #n + 13 and f:sub(1, #n) == n and f:sub(#n + 1):match("^_%x+%.dat$") then old[#old + 1] = { p, file.Time(p, "DATA") or 0 } end
	end
	table.sort(old, function(a, b) return a[2] > b[2] end)
	for i = KEEP, #old do file.Delete(old[i][1]) end
	local first = DIR .. "/" .. n .. ".dat"
	if file.Exists(first, "DATA") then file.Delete(first) end
end
local function crc(s) return util.CRC(s) end

function S.job(e, pause)
	if not (cvOn:GetBool() and e.store) then return FxFlow.build(e, pause) end
	local key = Store.key(e, crc, pause)
	local p = path(e.store, key)
	local s = file.Read(p, "DATA")
	pause()
	if s then
		local ok, why = Store.read(e, s, key, crc, pause)
		if ok then
			S.stats.read = S.stats.read + 1
			dbg("FX store read %s KB=%.0f", e.store, #s / 1024)
			if cvTest:GetBool() then
				local fresh = Store.bare(e)
				FxFlow.build(fresh, pause)
				if e.count and #e.frames ~= e.count then return { paired = 0, tris = 0, blended = 0, moved = 0 } end -- (its late frames went meanwhile: core/bossfxload.lua; nothing to compare)
				local same, where = Store.same(fresh, e)
				if not same then S.stats.bad = S.stats.bad + 1 end
				KH2Sora.Log("FX store %s %s%s", same and "same" or "DIFFERENT", e.store, same and "" or " " .. where)
			end
			return { paired = 0, tris = 0, blended = 0, moved = 0 }
		end
		if why == "cut" then return false, why end
		dbg("FX store left out %s: %s", e.store, why)
	end
	local st, err = FxFlow.build(e, pause)
	if st then
		S.stats.made = S.stats.made + 1
		S.queue[#S.queue + 1] = { e = e, key = key }
	end
	return st, err
end

hook.Add("Think", "kh2sora_fxstore", function()
	if not S.queue[1] then return end
	if not cvOn:GetBool() then S.queue = {} return end
	local now = RealTime()
	if now < S.at and now > S.at - 5 or KH2Sora.FxReady and KH2Sora.FxReady.fight() then return end
	local w = S.queue[1]
	local done, s, why = FxDrive.slice(w, function(pause) return Store.write(w.e, w.key, crc, pause) end, function() return SysTime() * 1000 end, SHARE)
	if not done then return end
	table.remove(S.queue, 1)
	S.at = now + EVERY
	if not s then return dbg("FX store left out %s: %s", w.e.store, tostring(why)) end
	file.CreateDir(DIR)
	local p = path(w.e.store, w.key)
	file.Write(p, s) -- (written half, or not at all: its length or checksum says so, and it is worked out again)
	tidy(w.e.store, p)
	S.stats.wrote = S.stats.wrote + 1
	dbg("FX store wrote %s KB=%.0f", w.e.store, #s / 1024)
end)
