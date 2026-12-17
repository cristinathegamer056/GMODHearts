-- Which keys of a gen/sounds.lua table this client can play (sound plan fix wave, final review I1). Pure: no GMod
-- globals. Under GMod: local SndCheck = include("kh2sora/core/sndcheck.lua"). Under LuaJIT tests:
-- require("kh2sora.core.sndcheck").
--   Each client checks its own sound/kh2sora clips key by key: a key whose clips are all missing is dropped (it plays
--   nothing, the rest still plays), a missing PS2 take (_v<k>) is dropped from that key's variants, and SEs are on when
--   any se/ key is left. So a -NoPS2Sfx client keeps its voices, a PC client given a PS2 table keeps every key whose
--   take 0 it has, and a client with no clips at all is off. The server only sends keys / indexes (core/sndevent.lua),
--   never file paths.
--   SndCheck.strip(path) -> the file name without Source's prefix characters (")" spatial stereo, "^", "<" ...)
--   SndCheck.filter(tbl, exists) -> files, info
--     tbl = the gen/sounds.lua table; exists(name) -> bool for a "kh2sora/..." name under sound/.
--     files = a new files table (tbl.files is not changed); info = { keys = kept, dropped = keys dropped,
--     takes = variant takes dropped, se = any se/ key kept }
--   SndCheck.motion_se(tbl, name) -> { key, ... }  the play_sound SE keys (kind "se") of motion `name`'s trigger rows,
--     in row order; steps and voices are not counted; no table / no motion -> {} (guard task 5: guard / reflect check)
--   SndCheck.form_table(base, forms, form, key) -> tbl | nil, src   drive task 9 fix 1: the trigger table of a Sora drawn
--     in form `form` (forms[form] = the loaded gen/<key>_sounds.lua, same shape, or false): base form (nil / 0) -> base,
--     "base"; a usable form table -> it, key; else nil, "nodata" (the caller plays no motion sound: R18, never the base
--     rows at the form's other frames)
local SndCheck = {}

function SndCheck.form_table(base, forms, form, key)
	if not form or form == 0 then return base, "base" end
	local t = type(forms) == "table" and forms[form] or nil
	if type(t) == "table" and type(t.files) == "table" and type(t.motions) == "table" then return t, key or tostring(form) end
	return nil, "nodata"
end

function SndCheck.motion_se(tbl, name)
	local out = {}
	local m = type(tbl) == "table" and type(tbl.motions) == "table" and tbl.motions[name] or nil
	if type(m) ~= "table" or type(m.trig) ~= "table" then return out end
	for _, t in ipairs(m.trig) do
		if type(t) == "table" and t.kind == "se" and type(t.key) == "string" then out[#out + 1] = t.key end
	end
	return out
end

function SndCheck.strip(p)
	return (string.gsub(p, "^[%)%(%^<>%*%?!#@]+", ""))
end

function SndCheck.filter(tbl, exists)
	local files, info = {}, { keys = 0, dropped = 0, takes = 0, se = false }
	local src = type(tbl) == "table" and type(tbl.files) == "table" and tbl.files or {}
	for key, f in pairs(src) do
		local takes = {}
		if type(f) == "table" then
			takes[1] = f.file
			for _, v in ipairs(type(f.variants) == "table" and f.variants or {}) do takes[#takes + 1] = v end
		end
		local have = {}
		for _, p in ipairs(takes) do
			if type(p) == "string" and exists(SndCheck.strip(p)) then have[#have + 1] = p end
		end
		if #have == 0 then
			info.dropped = info.dropped + 1
		else
			info.takes = info.takes + (#takes - #have)
			local e = {}
			for k, v in pairs(f) do e[k] = v end
			e.file = have[1]
			if #have > 1 then
				e.variants = {}
				for i = 2, #have do e.variants[i - 1] = have[i] end
			else
				e.variants = nil
			end
			files[key] = e
			info.keys = info.keys + 1
			if type(key) == "string" and string.sub(key, 1, 3) == "se/" then info.se = true end
		end
	end
	return files, info
end

return SndCheck
