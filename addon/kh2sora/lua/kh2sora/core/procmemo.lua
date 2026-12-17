-- A value that counts until this server process ends, kept in a saved ConVar. Pure (tests/test_procmemo.lua).
-- Why: GMod sets every unsaved Lua ConVar back to its default at a map change (measured 2026-12-15, dedicated server);
-- a saved (FCVAR_ARCHIVE) one keeps its value, but also over a restart. So the value is saved with the time the process
-- started: now = os.time() - SysTime() (measured on Windows, dedicated server: the same within 1 s
-- on every map of one process. NOT proven on Linux: where SysTime() counts from something else the worst case is a console
-- line that comes once per map, or once per boot of the machine; nothing is sent because of it).
--   Memo.put(value, now) -> text for the ConVar      Memo.get(text, now) -> value, or nil when another process wrote it
local Memo = {}
local SLACK = 3 -- s

function Memo.put(value, now) return string.format("%d %s", math.floor(now), value) end

function Memo.get(text, now)
	local at, value = string.match(text or "", "^(%d+) (.*)$")
	if not at or math.abs(tonumber(at) - now) > SLACK then return nil end
	return value
end

return Memo
