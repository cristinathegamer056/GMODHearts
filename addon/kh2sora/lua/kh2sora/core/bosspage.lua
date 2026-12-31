-- Calling a boss from a menu: which fights there are, what is sent, and why it cannot be done now. Shared by the spawn menu's buttons
-- (cl_menu.lua) and the page "Boss battles" of the GMODHearts settings (core/setmenu.lua). Pure: no GMod globals (tests/test_bosspage.lua).
-- A new boss needs nothing here: the server's list says who there is (sv_boss.lua).
--   BossPage.fights(list, dev) -> { { name, mode, label } .. }   list = Global2 "kh2sora_boss_list" ("name=Label;..."); a Data fight per boss,
--       with dev (kh2sora_debug_tools 1) his Story one too, where he has it (core/bossgen.lua MODES); the one fight of a boss KH2 has only once always (ONLY)
--   BossPage.command(name, mode) -> { command, arg .. }          the server decides (core/bossspawn.lua) and answers in the chat
--   BossPage.help(name) -> text                                  what the settings say about calling him
--   BossPage.warn(name, label) -> text | nil                     the spawn menu's line over his button: his light flashes
--   BossPage.tip(name) -> text | nil                             how to beat what is his alone (BossGen.TIP), under his button and in help
--   BossPage.refused(who, admin) -> nil | text                   who = Global2 "kh2sora_boss_who" ("admins" | "all")
--   BossPage.why(e) -> nil | text                                e = { who, admin, fight (Global2 "kh2sora_boss_on"), sora, down, duel }; the bosses'
--       own switch: core/hostset.lua. In the server's order; what a client cannot know (no room for the ring) is the chat line's
--   BossPage.ways(e) -> { { id, label, button, help, words, command = { .. } } .. }      out of a fight, while one is on: e = { fight, fights (I am in it), others (somebody else is),
--       admin }. The host's row is not there when it would do the same as his own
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
-- bright, flashing light: said before he is called (Sephiroth plan Task 14; in his fight: cl_bosswarn.lua). Shorter then: both have to fit into the line at the bottom
local OUT = "f that can harm you, leave this fight out." -- (after an "i" or an "I")
local HOW = " He appears where you are looking. Every Sora or Roxas inside the ring fights when it forms."
local FLASH = "bright, flashing light"
local LIGHT = { sephiroth = FLASH, axel = "bright, flickering fire", saix = FLASH, xaldin = FLASH, xigbar = FLASH, larxene = FLASH }
function BossPage.tip(name) return BossGen.TIP and BossGen.TIP[name] or nil end
function BossPage.help(name)
	local tip = BossPage.tip(name)
	local light = LIGHT[name] and LIGHT[name]:gsub("^b", "B") .. ": i" .. OUT
	if tip then return (light and light .. " " or "") .. tip end -- (the line has room for three lines: the tip stands in HOW's place, which the page's other rows say)
	return light and light .. HOW or BossPage.HELP
end
function BossPage.warn(name, label) return LIGHT[name] and label .. ": " .. LIGHT[name] .. ". I" .. OUT or nil end

local function add(out, name, mode, label)
	local has = BossGen.MODES[name]
	if not has or has[mode] then out[#out + 1] = { name = name, mode = mode, label = BossGen.fight_label(name, mode, label) } end
end
function BossPage.fights(list, dev)
	local out = {}
	for name, label in list:gmatch("([%w_]+)=([^;]+)") do
		add(out, name, "data", label)
		if dev or BossGen.ONLY[name] == "story" then add(out, name, "story", label) end
	end
	return out
end

function BossPage.command(name, mode) return { "kh2sora_boss_spawn", name, mode } end

local WORDS = "quit stop exit give up end surrender abort leave boss" -- (what one may type in the search)
local LEAVE = { id = "boss_leave", label = "Leave the fight", button = "Leave", words = WORDS, command = { "kh2sora_boss_leave" },
	help = "You go out of the fight without winning or losing. Friends who are still in it fight on, and you can join the next fight." }
local END = { id = "boss_end", label = "End the fight for everyone", button = "End", words = WORDS, command = { "kh2sora_boss_leave", "all" },
	help = "The boss goes away for all players. Nobody wins or loses. Only the host and admins can do this." }
function BossPage.ways(e)
	local out = {}
	if not e.fight then return out end
	if e.fights then out[1] = LEAVE end
	if e.admin and (e.others or not e.fights) then out[#out + 1] = END end
	return out
end

function BossPage.refused(who, admin) return who == "admins" and not admin and BossSpawn.refuse_line("admins") or nil end

function BossPage.why(e)
	return BossPage.refused(e.who, e.admin) or e.fight and BossSpawn.refuse_line("fight") or not e.sora and BossPage.NOBODY
		or e.down and BossPage.DOWN or e.duel and BossSpawn.refuse_line("duel") or nil
end

return BossPage
