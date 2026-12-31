-- Trinity Limit as the one row of the command menu's Limit list, and why not now (Trinity plan T5). Pure, no GMod globals.
-- Under GMod: local TrinMenu = include("kh2sora/core/trinmenu.lua"). The rules: core/trinity.lua Trinity.can ; glue: cl_trinmenu.lua ; the page: core/cmenu.lua (st.trin_rows).
--   TrinMenu.new() -> v                          the tables, kept and filled again
--   TrinMenu.fill(v, why, below) -> rows, why    why = a word of Trinity.can | "sora" | nil: he can ; below = less MP than it costs (KH2's orange: usable)
--     nil = off or not in this build: no Limit row
--     {} = KH2's list is empty then, so its Limit row is grey: the ability is not on (EXE), or a Limit runs (EXE)
--     { { id = "trinity", label, state = 0 | 2 | 5, why } }
--   TrinMenu.WHY[key], TrinMenu.line(key) -> the line for the player ; a key nobody knows: "Not right now."
local TrinMenu = {}

TrinMenu.TEXT = "Trinity" -- DATA 03system cmd 620 MessageId 48481
TrinMenu.WHY = {
	off = "The host has switched Trinity Limit off.",
	nodata = "Trinity Limit is not in your build. Run Setup again.",
	sora = "Become Sora first.",
	ability = "Switch on the ability Trinity Limit first.",
	limit = "A Limit is running.",
	over = "The fight is over.",
	duel = "No Trinity Limit in a duel.",
	form = "No Trinity Limit in a Drive Form.",
	battle = "Trinity Limit works only in battle.",
	charge = "Wait until your MP is back.",
	queue = "Not right now.",
	busy = "Not right now.",
}
function TrinMenu.line(why) return TrinMenu.WHY[why] or TrinMenu.WHY.busy end

local GONE, EMPTY = { off = true, nodata = true }, { ability = true, limit = true }
function TrinMenu.new() return { rows = {}, row = { id = "trinity", label = TrinMenu.TEXT } } end
function TrinMenu.fill(v, why, below)
	if GONE[why] then return nil end
	v.rows[1] = not EMPTY[why] and v.row or nil
	v.row.state, v.row.why = why and 5 or below and 2 or 0, why
	return v.rows, why
end

return TrinMenu
