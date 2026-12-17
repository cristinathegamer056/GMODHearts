-- What the live file may do (Task 11 fix round 1, project decision), and the capped line splitter of its reader.
-- Pure: no GMod globals (tests/test_live_policy.lua). Under GMod: include("kh2sora/core/live_policy.lua").
-- Every check returns a value/true, or nil, "refused <why>" (sv_live logs "kh2sora: live: ERROR refused ...").
--   set_name(key)          kh2sora_<name> ConVars and feature.<name> (-> kh2sora_feature_<name>) only
--   set_value_ok(v)        no ; " or line breaks
--   console_ok(text)       kill, +/-forward +/-back +/-moveleft +/-moveright +/-jump +/-duck +/-attack +/-attack2 +/-walk
--                          +/-use +/-reload (duel plan task 4: the E / R reaction keys)
--                          (no arguments), kh2sora_<name> [args of letters, digits, _ . -]; never ; " or line breaks
--                          (drive task 7, spec decision 9: the dev-only Drive gauge fill / form gauge / remote request
--                          commands kh2sora_dbg_drive_fill, kh2sora_dbg_form_left, kh2sora_dbg_drive_as pass by this rule;
--                          they still need kh2sora_debug_tools 1 in sh_debug.lua: test_live_policy dbg_drive_allowed)
--                          (magic task 1: kh2sora_dbg_mp the same way: test_live_policy dbg_mp_allowed)
--   spawn_ok(class, model) npc_<name> (no model) or prop_physics [models/....mdl]
--   client_set_ok(name)    the client only sets kh2sora_ ConVars
--   split(data, skipping)  -> lines, bytesUsed, skipping, errors: whole lines of a chunk (at most MAX_READ bytes a
--                          tick, read by sv_live); a line longer than MAX_LINE is dropped with an ERROR (an
--                          unterminated one is consumed and the rest of it skipped up to its \n)
local P = {}

P.MAX_READ = 65536 -- bytes read from live.txt per server tick
P.MAX_LINE = 4096  -- longest line kept

local MOVES = { forward = true, back = true, moveleft = true, moveright = true, jump = true, duck = true,
	attack = true, attack2 = true, walk = true, use = true, reload = true }

local function refused(fmt, ...)
	return nil, "refused " .. string.format(fmt, ...)
end

local function unsafe(s)
	return s:find("[;\r\n\"]") ~= nil
end

function P.set_name(key)
	if unsafe(key) then return refused("set '%s': bad characters", key) end
	local f = key:match("^feature%.([%w_]+)$")
	if f then return "kh2sora_feature_" .. f end
	if key:match("^kh2sora_[%w_]+$") then return key end
	return refused("set '%s': only kh2sora_* ConVars and feature.* switches", key)
end

function P.set_value_ok(v)
	if unsafe(v) then return refused("set value '%s': no ; \" or line breaks", (v:gsub("[\r\n]", " "))) end
	return true
end

function P.console_ok(text)
	if unsafe(text) then return refused("console '%s': no ; \" or line breaks", (text:gsub("[\r\n]", " "))) end
	local w = {}
	for t in text:gmatch("%S+") do w[#w + 1] = t end
	local c = w[1]
	if c == "kill" and #w == 1 then return true end
	local mv = c and c:match("^[%+%-](%w+)$")
	if mv and MOVES[mv] and #w == 1 then return true end
	if c and c:match("^kh2sora_[%w_]+$") then
		for i = 2, #w do
			if not w[i]:match("^[%w_%.%-]+$") then return refused("console '%s': bad argument '%s'", text, w[i]) end
		end
		return true
	end
	return refused("console '%s': not on the allowlist (kill, +/-moves, kh2sora_*)", text)
end

function P.spawn_ok(class, model)
	if class == "prop_physics" then
		if model == nil then return true end
		if model:match("^models/[%w_/%-]+%.mdl$") and not model:find("..", 1, true) then return true end
		return refused("spawn prop_physics model '%s': must be models/....mdl", model)
	end
	if class:match("^npc_[%w_]+$") then
		if model ~= nil then return refused("spawn %s: a model only goes with prop_physics", class) end
		return true
	end
	return refused("spawn '%s': only npc_* and prop_physics", class)
end

function P.client_set_ok(name)
	if name:match("^kh2sora_[%w_]+$") then return true end
	return refused("client set '%s': only kh2sora_* ConVars", name)
end

function P.split(data, skipping)
	local lines, errs, pos = {}, {}, 1
	if skipping then
		local nl = data:find("\n", 1, true)
		if not nl then return lines, #data, true, errs end
		pos, skipping = nl + 1, false
	end
	while true do
		local nl = data:find("\n", pos, true)
		if not nl then break end
		local line = data:sub(pos, nl - 1)
		if #line > P.MAX_LINE then
			errs[#errs + 1] = string.format("ERROR line of %d bytes dropped (max %d)", #line, P.MAX_LINE)
		else
			lines[#lines + 1] = line
		end
		pos = nl + 1
	end
	local used = pos - 1
	if #data - used > P.MAX_LINE then
		errs[#errs + 1] = string.format("ERROR line over %d bytes dropped", P.MAX_LINE)
		used, skipping = #data, true
	end
	return lines, used, skipping, errs
end

return P
