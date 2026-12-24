-- Calling a boss from a menu: which fights there are, what is sent, and why it cannot be done now. Shared by the spawn menu's buttons
-- (cl_menu.lua) and the page "Boss battles" of the GMODHearts settings (core/setmenu.lua). Pure: no GMod globals (tests/test_bosspage.lua).
-- A new boss needs nothing here: the server's list says who there is (sv_boss.lua).
--   BossPage.fights(list, dev) -> { { name, mode, label } .. }   list = Global2 "kh2sora_boss_list" ("name=Label;..."); a Data fight per boss,
--       with dev (kh2sora_debug_tools 1) his Story one too, where he has it (core/bossgen.lua MODES)
--   BossPage.command(name, mode) -> { command, arg .. }          the server decides (core/bossspawn.lua) and answers in the chat
--   BossPage.refused(who, admin) -> nil | text                   who = Global2 "kh2sora_boss_who" ("admins" | "all")
--   BossPage.why(e) -> nil | text                                e = { who, admin, fight (Global2 "kh2sora_boss_on"), sora, down, duel }; the bosses'
--       own switch: core/hostset.lua. In the server's order; what a client cannot know (no room for the ring) is the chat line's
local BossGen, BossSpawn
if include then
	BossGen, BossSpawn = include("kh2sora/core/bossgen.lua"), include("kh2sora/core/bossspawn.lua")
else
	BossGen, BossSpawn = require("kh2sora.core.bossgen"), require("kh2sora.core.bossspawn")
end

local BossPage = {}

BossPage.NONE = "No boss is in the server's build yet."
BossPage.NOBODY = "Become Sora or Roxas first."
BossPage.DOWN = "Not while you are down."
BossPage.HELP = "The boss appears where you are looking. You fight, and so does every other Sora or Roxas inside the ring when it forms. One fight at a time on a server."

local function add(out, name, mode, word, label)
	local has = BossGen.MODES[name]
	if not has or has[mode] then out[#out + 1] = { name = name, mode = mode, label = word .. " " .. label } end
end
function BossPage.fights(list, dev)
	local out = {}
	for name, label in list:gmatch("([%w_]+)=([^;]+)") do
		add(out, name, "data", "Data", label)
		if dev then add(out, name, "story", "Story", label) end
	end
	return out
end

function BossPage.command(name, mode) return { "kh2sora_boss_spawn", name, mode } end

function BossPage.refused(who, admin) return who == "admins" and not admin and BossSpawn.refuse_line("admins") or nil end

function BossPage.why(e)
	return BossPage.refused(e.who, e.admin) or e.fight and BossSpawn.refuse_line("fight") or not e.sora and BossPage.NOBODY
		or e.down and BossPage.DOWN or e.duel and BossSpawn.refuse_line("duel") or nil
end

return BossPage
