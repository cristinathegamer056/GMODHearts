-- The host's switches on the GMODHearts page: which features a host can switch on, their words, and who may. Pure: no GMod
-- globals (glue: sv_hostset.lua = the server's check, cl_menu.lua = the page; tests/test_hostset.lua).
--   HostSet.ROWS                     one row per switch, in the page's order. A NEW FEATURE ADDS ITS ROW HERE:
--                                    { key = "x", switch = "kh2sora_feature_x", label = "...", help = "one plain sentence",
--                                      needs = "drive" | nil (the key of another row without which it does nothing),
--                                      note = HostSet.NOTE_* | nil (a change that does not work at once),
--                                      new = true | nil: made, not released (its ConVar starts at 0): no menu has this row while it is 0
--                                      (core/setmenu.lua). On the release `new` goes and the ConVar starts at 1 (tests/test_menu_org4.lua) }
--   HostSet.get(key) -> row | nil
--   HostSet.by_switch(ConVar name) -> row | nil
--   HostSet.parse(key, value) -> row, 0 | 1     only a key of ROWS and exactly "0" / "1"; else nil. The server sets nothing else
--   HostSet.SETTINGS                 the host's levels, numbers and Keyblades that are saved too: { cvar, lo, hi } or { cvar, keyblade =
--                                    true, form = true | nil }; the forms' rows come from Forms.DEFS. A new slider of a host adds its row
--   HostSet.setting(ConVar name) -> row | nil
--   HostSet.value(ConVar name, value) -> text | nil      a value inside that row's own limits, as it is saved
--   HostSet.allowed({ console, single, host, super }) -> bool     a plain admin is not enough
--   HostSet.keeps({ console, single, host, super, dedicated }) -> bool     is his choice saved? A superadmin's only on a dedicated
--                                    server: a guest's click on somebody's own game counts until the map ends
--   HostSet.encode(saved) -> text, HostSet.decode(text) -> saved = { [key] = 0 | 1, [ConVar name] = text }    the save file, "drive 1" or
--                                    "kh2sora_roll_level 2" per line; every line goes through parse or value, anything else (an unknown name, a damaged line) is left out
--   HostSet.off(key, is_on) -> nil | row        nil = it works; else the row that is off (itself, or the one it needs)
--   HostSet.why(key, is_on, may) -> nil | text  for a greyed setting; may = this player may switch it on himself
--   HostSet.help(row, is_on) -> text            the sentence under a switch, with what it still needs
local Forms
if include then Forms = include("kh2sora/core/forms.lua") else Forms = require("kh2sora.core.forms") end
local HostSet = {}

HostSet.NOTE_MAP = "Works from the next map on."
HostSet.NOTE_SORA = "Players must become Sora again."

HostSet.ROWS = {
	{ key = "hud", switch = "kh2sora_feature_hud", label = "Kingdom Hearts II's screen",
		help = "Health and Drive gauges, your target's health bar, the command menu, and the ability screen." },
	{ key = "drive", switch = "kh2sora_feature_drive", label = "Drive Forms",
		help = "Fill the Drive gauge by hitting enemies, then change into Valor Form." },
	{ key = "master", switch = "kh2sora_feature_master", label = "Master Form", needs = "drive",
		help = "One more form: two Keyblades and long air combos." },
	{ key = "wisdom", switch = "kh2sora_feature_wisdom", label = "Wisdom Form", needs = "drive",
		help = "One more form: magic shots instead of swings, and it slides. At level 3 or higher normal Sora gets Quick Run." },
	{ key = "limit", switch = "kh2sora_feature_limit", label = "Limit Form", needs = "drive",
		help = "One more form: Sonic Blade, Ars Arcanum, Strike Raid and Ragnarok, for Magic Points." },
	{ key = "final", switch = "kh2sora_feature_final", label = "Final Form", needs = "drive",
		help = "One more form: two floating Keyblades, and it glides. At level 3 or higher normal Sora can glide too." },
	{ key = "anti", switch = "kh2sora_feature_anti", label = "Anti Form", needs = "drive",
		help = "In a fight, a Drive sometimes turns into Anti Form: fast claws, no healing, and no way back until the fight or the gauge is over." },
	{ key = "antipick", switch = "kh2sora_feature_antipick", label = "Choosing Anti Form", needs = "anti",
		help = "Players may put Anti Form in their own Drive list (page Abilities, items and magic). Chosen like that it costs 3 bars, and they can go back at any time. Off: it only comes by surprise." },
	{ key = "formroot", switch = "kh2sora_feature_formroot", label = "Forms move by their own data", needs = "drive",
		help = "Valor and Master Form step, turn and rise in their attacks exactly as in Kingdom Hearts II, and changing into a form hits what stands close." },
	{ key = "aerialdodge", switch = "kh2sora_feature_aerialdodge", label = "Aerial Dodge without a form",
		help = "Normal Sora can jump again in the air. Needs Master Form at level 3 or higher (page Drive Forms). The form itself can stay off. With \"Kingdom Hearts II's screen\" on, each player switches it on the ability screen." },
	{ key = "ledge", switch = "kh2sora_feature_ledge", label = "Grab ledges",
		help = "Falling past an edge, Sora catches it. Forward climbs up, jump lets go." },
	{ key = "guardface", switch = "kh2sora_feature_guardface", label = "Guard turns to the target",
		help = "Sora faces the locked enemy when he blocks, or the one right by him, as in Kingdom Hearts II." },
	{ key = "easyguard", switch = "kh2sora_feature_easyguard", label = "Easier guard",
		help = "Blocking works until the guard move is over. Off: as in Kingdom Hearts II, the end of the move no longer blocks." },
	{ key = "board", switch = "kh2sora_feature_board", label = "Skateboard",
		help = "Players can ride Kingdom Hearts II's skateboard on any map, from their settings (page Sora). No fighting on it, only tricks." },
	{ key = "gestures", switch = "kh2sora_feature_gestures", label = "Gestures",
		help = "Players can wave, cheer, sit down and more, with Kingdom Hearts II's own motions. A step or a hit ends it. Needs a build made with this version of Setup." },
	{ key = "trinity", switch = "kh2sora_feature_trinity", label = "Trinity Limit",
		help = "D-pad Left, then Limit: Sora is at the enemy, hits ten times and cannot be hurt, for all his Magic Points. Only in battle, not in a Drive Form or a duel. Needs a build made with this version of Setup." },
	{ key = "keyblades", switch = "kh2sora_feature_keyblades", label = "Choose a Keyblade",
		help = "Every player picks one of Kingdom Hearts II's 24 Keyblades." },
	{ key = "abilities_a", switch = "kh2sora_feature_abilities_a", label = "Ground abilities",
		help = "Slapshot, Dodge Slash, Slide Dash, Guard Break, Flash Step and Combo Plus. Players switch them on at the ability screen, which needs \"Kingdom Hearts II's screen\"." },
	{ key = "abilities_b", switch = "kh2sora_feature_abilities_b", label = "More ground abilities",
		help = "Explosion and Vicinity Break. Players switch them on at the ability screen, which needs \"Kingdom Hearts II's screen\"." },
	{ key = "abilities_c", switch = "kh2sora_feature_abilities_c", label = "Counter and follow-up abilities",
		help = "Upper Slash, Finishing Leap, Horizontal Slash, Counterguard, Retaliating Slash and Magnet Burst. Players switch them on at the ability screen, which needs \"Kingdom Hearts II's screen\"." },
	{ key = "support", switch = "kh2sora_feature_support", label = "Support abilities",
		help = "Second Chance, Once More, Damage Control, Combo Boost, Air Combo Boost and Defender. Players switch them on at the ability screen, which needs \"Kingdom Hearts II's screen\"." },
	{ key = "magic", switch = "kh2sora_feature_magic", label = "Magic",
		help = "Fire, Blizzard, Thunder and Cure, for Magic Points. From the command menu or with four shortcut buttons." },
	{ key = "curefriends", switch = "kh2sora_feature_curefriends", label = "Cure heals friends too", needs = "magic",
		help = "Cure, Cura and Curaga heal everyone near who is on your side: other players and friendly characters. Never the other one in a duel. Off: only whoever casts it." },
	{ key = "magic2", switch = "kh2sora_feature_magic2", label = "Magnet and Reflect", needs = "magic",
		help = "Two more spells." },
	{ key = "reflectrepel", switch = "kh2sora_feature_reflectrepel", label = "Reflect throws attackers back", needs = "magic2",
		help = "Whoever hits the barrier from close by staggers, as with a block." },
	{ key = "mpabil", switch = "kh2sora_feature_mpabil", label = "Magic abilities", needs = "magic",
		help = "MP Rage, MP Haste, Leaf Bracer, Berserk Charge, Fire Boost and others. Players switch them on at the ability screen, which needs \"Kingdom Hearts II's screen\"." },
	{ key = "formmagic", switch = "kh2sora_feature_formmagic", label = "Magic in Drive Forms", needs = "magic",
		help = "Wisdom, Master and Final Form cast their own versions of the spells. Needs \"Drive Forms\" too." },
	{ key = "items", switch = "kh2sora_feature_items", label = "Items", needs = "hud",
		help = "Potions, Ethers and more, from the command menu. Used slots fill up again when you respawn." },
	{ key = "music", switch = "kh2sora_feature_music", label = "Kingdom Hearts II's music",
		help = "Players can hear its songs: in a boss fight the boss's own, and field and battle music for whoever sets KH2 music to Always under Music and sound." },
	{ key = "town", switch = "kh2sora_feature_town", label = "Twilight Town map",
		help = "Kingdom Hearts II's Twilight Town on its own map, built from each player's own game. Off: only a plain floor there. Other maps never change." },
	{ key = "duel", switch = "kh2sora_feature_duel", label = "Duels",
		help = "Two Soras can agree to fight each other." },
	{ key = "pvp", switch = "kh2sora_pvp", label = "Soras can always hit other players",
		help = "Also without a duel. Never while they fight a boss together." },
	{ key = "costumes", switch = "kh2sora_feature_costumes", label = "Costumes",
		help = "Players can choose one of Sora's costumes, or wear a Drive Form's clothes as a look. Off: everybody sees his normal clothes." },
	{ key = "formclothes", switch = "kh2sora_feature_formclothes", label = "Roxas's Drive Form clothes",
		help = "Roxas has clothes of his own in each Drive Form. Off: everybody sees his normal clothes." },
	{ key = "nametags", switch = "kh2sora_feature_nametags", label = "Names over players",
		help = "Players see each other's name and health. Off: nobody does, for example for hide and seek." },
	{ key = "weapons", switch = "kh2sora_feature_weapons", label = "Garry's Mod weapons",
		help = "Sora can hold and use them. Still being tested." },
	-- plan 2 Task 7 (Organization XIII bosses, shared base; spec 2026-12-20-org13-bosses-design.md)
	{ key = "bosses", switch = "kh2sora_feature_bosses", label = "Boss fights",
		help = "Players call a boss on the page Boss battles or in the spawn menu and fight him in a ring, alone or with friends. On a dedicated server only admins can call one. The page Gameplay changes that." },
	{ key = "axel", switch = "kh2sora_feature_axel", label = "Data Axel", needs = "bosses",
		help = "Players can call him too: a fight in a room of fire, with bright, flickering light. Off: nobody can call him." },
	{ key = "sephiroth", switch = "kh2sora_feature_sephiroth", label = "Sephiroth", needs = "bosses",
		help = "Players can call him too: Kingdom Hearts II's Sephiroth, with bright, flashing white light. Off: nobody can call him." },
	{ key = "saix", switch = "kh2sora_feature_saix", label = "Data Saix", needs = "bosses",
		help = "Players can call him too: he goes berserk under the moon, and you turn his own claymore against him. With bright, flashing light. Off: nobody can call him." },
	{ key = "xaldin", switch = "kh2sora_feature_xaldin", label = "Data Xaldin", needs = "bosses",
		help = "Players can call him too: six lances and a wall of wind, on a castle's bridge. With bright, flashing light. Off: nobody can call him." },
	{ key = "xigbar", switch = "kh2sora_feature_xigbar", label = "Data Xigbar", needs = "bosses",
		help = "Players can call him too: he shoots from the air, and his room changes its shape. With bright, flashing light. Off: nobody can call him." },
	{ key = "larxene", switch = "kh2sora_feature_larxene", label = "Data Larxene", needs = "bosses",
		help = "Players can call her too: she is fast, and soon there are two of her. With lightning and bright, flashing light. Off: nobody can call her." },
	{ key = "bossvisit", switch = "kh2sora_boss_visit", label = "Sephiroth visits who hides", needs = "sephiroth",
		help = "With two or more fighters: whoever stays more than 12 metres away from him for 10 seconds gets a visit. Our own idea, Kingdom Hearts II does not have it." },
	-- plan 2026-12-26 heartless-nobodies (T7)
	{ key = "enemies", switch = "kh2sora_feature_enemies", label = "Heartless and Nobodies",
		help = "Players call enemies from Kingdom Hearts II in the spawn menu or on the page Boss battles, and they attack every player. On a dedicated server only admins can call them. The page Gameplay has more." },
	{ key = "town_enemies", switch = "kh2sora_town_enemies", label = "Enemies in Twilight Town", needs = "enemies",
		help = "On the Twilight Town map, Kingdom Hearts II's own groups of Heartless and Nobodies stand where they are in the game." },
	{ key = "fastcode", switch = "kh2sora_fast_code_server", label = "More room for fast code on the server",
		help = "Boss fights cost the server less. It counts for all the server's addons. Switch it off if another addon has trouble." },
}

local byKey = {}
for _, r in ipairs(HostSet.ROWS) do byKey[r.key] = r end

function HostSet.get(key) return byKey[key] end
function HostSet.by_switch(name)
	for _, r in ipairs(HostSet.ROWS) do
		if r.switch == name then return r end
	end
	return nil
end

function HostSet.parse(key, value)
	local r = type(key) == "string" and byKey[key] or nil
	if not r or value ~= "0" and value ~= "1" then return nil end
	return r, tonumber(value)
end

HostSet.SETTINGS = {
	{ cvar = "kh2sora_roll_level", lo = 0, hi = 4 },
	{ cvar = "kh2sora_keyblade", keyblade = true },
	{ cvar = "kh2sora_keyblade_lock", lo = 0, hi = 1 },
	{ cvar = "kh2sora_hp_max", lo = 10, hi = 999 },
	{ cvar = "kh2sora_ap_max", lo = 0, hi = 999 },
	{ cvar = "kh2sora_item_uses", lo = 1, hi = 9 },
	{ cvar = "kh2sora_mp_max", lo = 10, hi = 999 },
	{ cvar = "kh2sora_magic_level", lo = 1, hi = 3 },
	{ cvar = "kh2sora_curaga_full", lo = 0, hi = 1 },
	{ cvar = "kh2sora_drive_max", lo = 3, hi = 9 },
	{ cvar = "kh2sora_drive_always", lo = 0, hi = 1 },
	{ cvar = "kh2sora_stance_range", lo = 3, hi = 50 }, -- metres (core/bstance.lua RANGE_LO / RANGE_HI)
	-- plan 2 Task 7: the bosses (sv_boss.lua). Levels 1..99 (KH2's), the ring in GMod units (sv_ring.lua), fighters per ring
	{ cvar = "kh2sora_boss_admins", lo = -1, hi = 1 },
	{ cvar = "kh2sora_boss_difficulty", lo = 0, hi = 3 }, -- (core/difficulty.lua)
	{ cvar = "kh2sora_boss_level", lo = 1, hi = 99 },
	{ cvar = "kh2sora_sora_level", lo = 1, hi = 99 },
	{ cvar = "kh2sora_sora_level_data", lo = 1, hi = 99 },
	{ cvar = "kh2sora_power_boosts", lo = 0, hi = 100 },
	{ cvar = "kh2sora_boss_ring", lo = 200, hi = 3000 },
	{ cvar = "kh2sora_boss_max", lo = 1, hi = 8 },
	-- plan 2026-12-26 heartless-nobodies: T7 (sv_mobcall.lua sets them), difficulty T21 (core/difficulty.lua)
	{ cvar = "kh2sora_enemy_level", lo = 1, hi = 99 },
	{ cvar = "kh2sora_enemy_difficulty", lo = 0, hi = 3 },
	{ cvar = "kh2sora_enemy_limit", lo = 1, hi = 500 }, -- KH2's costs, not heads (core/mobcap.lua)
	{ cvar = "kh2sora_enemy_admins", lo = -1, hi = 1 },
	{ cvar = "kh2sora_town_day", lo = 0, hi = 1 }, -- Twilight Town: which day of the Sandlot stands (sv_town.lua)
}
for _, key in ipairs(Forms.ORDER) do
	local id = Forms.id_of(key)
	local d = id and Forms.DEFS[id]
	if d and d.lvCvar then HostSet.SETTINGS[#HostSet.SETTINGS + 1] = { cvar = d.lvCvar, lo = 1, hi = 7 } end
	if d and d.kbCvar then HostSet.SETTINGS[#HostSet.SETTINGS + 1] = { cvar = d.kbCvar, keyblade = true, form = true } end
end
local byCvar = {}
for _, r in ipairs(HostSet.SETTINGS) do byCvar[r.cvar] = r end
function HostSet.setting(cvar) return byCvar[cvar] end

function HostSet.value(cvar, value)
	local r, v = byCvar[cvar], tostring(value)
	if not r then return nil end
	if r.keyblade then return Forms.kb_ok(v, true) and v or nil end
	local n = v:match("^%-?%d+$") and tonumber(v)
	return n and n >= r.lo and n <= r.hi and ("%d"):format(n) or nil
end

function HostSet.allowed(who)
	return who.console == true or who.single == true or who.host == true or who.super == true
end

function HostSet.keeps(who)
	return who.console == true or who.single == true or who.host == true or who.super == true and who.dedicated == true
end

function HostSet.encode(saved)
	local out = {}
	for _, r in ipairs(HostSet.ROWS) do
		if saved[r.key] then out[#out + 1] = r.key .. " " .. saved[r.key] .. "\n" end
	end
	for _, r in ipairs(HostSet.SETTINGS) do
		if saved[r.cvar] then out[#out + 1] = r.cvar .. " " .. saved[r.cvar] .. "\n" end
	end
	return table.concat(out)
end

local TEXT_MAX = 8192 -- our file is a few lines
function HostSet.decode(text)
	local out = {}
	if type(text) ~= "string" or #text > TEXT_MAX then return out end
	for line in text:gmatch("[^\r\n]+") do
		local name, value = line:match("^(%S+) (%S+)$")
		local r, v = HostSet.parse(name, value)
		if r then
			out[r.key] = v
		elseif name then
			out[name] = HostSet.value(name, value)
		end
	end
	return out
end

function HostSet.off(key, is_on)
	local r = byKey[key]
	while r do
		if not is_on(r.switch) then return r end
		r = r.needs and byKey[r.needs] or nil
	end
	return nil
end

function HostSet.why(key, is_on, may)
	local r = HostSet.off(key, is_on)
	if not r then return nil end
	if may then return "\"" .. r.label .. "\" is off (Features on / off)." end
	return "The host has switched this off (" .. r.label .. ")."
end

function HostSet.help(row, is_on)
	local t = row.help
	local off = row.needs and HostSet.off(row.needs, is_on)
	if off then t = t .. " Needs \"" .. off.label .. "\" as well." end
	if row.note then t = t .. " " .. row.note end
	return t
end

return HostSet
