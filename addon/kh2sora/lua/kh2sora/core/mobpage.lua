-- Heartless and Nobodies: the enemies' part of the spawn menu's page (cl_menu.lua) and what the server answers to a call (sv_mobcall.lua). Pure: no GMod globals
-- (tests/test_mobpage.lua). Plan 2026-12-26 heartless-nobodies, T7. A new kind needs only its line in ABOUT: the server's list says who there is (sv_mob.lua).
-- Under GMod: include("kh2sora/core/mobpage.lua"); LuaJIT: require.
--   MobPage.groups(list) -> { { label, kinds = { { name, label, model } .. } } .. }     list = Global2 "kh2sora_enemy_list" ("name=Label;.."); Heartless, Nobodies, then
--       what this PC's own core/mobrows.lua does not know (another version of the mod); a group without kinds is not there. model = the player's own (his build may lack it)
--   MobPage.about(name) -> text | nil             what this kind does and how to beat it, its commands by their names (MobRows' cmds; the test holds the two together). nil = not known here
--   MobPage.help(name) -> text                    the same for the settings screen, with HELP behind it: 235 letters at most
--   MobPage.most(name, limit) -> n                so many of this kind alone does the limit let in (1 at least, MobCap.HEADS at most)
--   MobPage.many(arg) -> n                        how many a request asks for: 1 .. MobCap.HEADS, 1 for anything that is no number
--   MobPage.seats(r) -> { { x, y } .. }           where several called at once stand, u from the place he looks at: that place, then rings around it; r = the kind's body, u
--   MobPage.command(name[, n]) -> { command, arg[, n] }     MobPage.CLEAR = { command }     the server decides
--   MobPage.refused(who, admin) -> nil | text     who = Global2 "kh2sora_enemy_who" ("admins" | "all")
--   MobPage.line(why, e) -> text                  a refusal's sentence. why = KH2Sora.MobSpawn's, or "sky", "admins", "down"; e = { limit, n = how many stand there } for "full"
--   MobPage.ask(last, id, now) -> bool            may this player's request count: one every GAP s; last = the caller's table
--   MobPage.stands(nz) -> bool                    can one stand on ground whose normal has this z
--   MobPage.lift(nx, ny, nz) -> u                 how much higher than the point its box must be on that ground, so that no corner is in it
local MobRows, MobCap
if include then
	MobRows, MobCap = include("kh2sora/core/mobrows.lua"), include("kh2sora/core/mobcap.lua")
else
	MobRows, MobCap = require("kh2sora.core.mobrows"), require("kh2sora.core.mobcap")
end

local MobPage = {}

MobPage.TITLE = "Heartless and Nobodies"
MobPage.HELP = "They come where you are looking, and attack every player."
MobPage.PICK = "Left and right: how many."
MobPage.CLEAR = { "kh2sora_enemy_clear" }
MobPage.KH2 = 50 -- KH2's most common room (DATA, plan "Numbers of the four"; core/mobcap.lua)
MobPage.GAP = 0.15 -- s between two requests of one player (GUESS, ours): as fast as one clicks
MobPage.HALF = 16 -- u: half its box (entities/kh2sora_boss.lua HULL_MIN)
MobPage.FLOOR = 0.7 -- the steepest ground a player stands on in Source (PUBLIC)

local SIDES = { { "heartless", "Heartless" }, { "nobody", "Nobodies" }, { "other", "Others" } }
function MobPage.groups(list)
	local by, out = {}, {}
	for name, label in list:gmatch("([%w_]+)=([^;]+)") do
		local row = MobRows.ROWS[name]
		local side = row and row.side or "other"
		by[side] = by[side] or {}
		table.insert(by[side], { name = name, label = label, model = "models/kh2sora/boss/" .. name .. ".mdl" })
	end
	for _, s in ipairs(SIDES) do
		if by[s[1]] then out[#out + 1] = { label = s[2], kinds = by[s[1]] } end
	end
	return out
end

-- in the order of MobRows.LIST. What they do: DATA their .bdx scripts (studies of 2026-12-28); the long words: docs/PLAYER_GUIDE.md
local ABOUT = {
	shadow = "Small and quick. While it lies flat on the floor nothing hurts it: wait until it comes up.",
	dusk = "Slips around you and can jump over a wall. Its command is Reversal: you swing around it.",
	soldier = "Jumps about and kicks. Its command is Cyclone, which hits everything around you.",
	neoshadow = "Leaps at you with its claws, often with others. Its command is Wind Dance.",
	largebody = "Its belly stops swings and guns: hit it from behind, or use magic. Commands: Guard when it slides at you, then Kickback, then Full Swing.",
	hookbat = "Flies, and dives at you when you hit it. With Bat Cry you whirl it around you and hit the others.",
	knocker = "Flies and boxes. Keep away while it winds up, then jump and hit it. It has no command.",
	thruster = "A fast flyer that comes in groups. Speed Trap, then Aero Blade, hits all that are near.",
	knight = "They circle you and strike together. Press Rising Sun again and again to fly from one to the next.",
	creeper = "Turns into a sword or a spear. Step aside, then strike. It has no command.",
	samurai = "Meet its blow with your guard and it kneels: press Duel Stance, then choose The End in the menu the moment it shows.",
	dancer = "Runs at you, grabs you and throws you. Hit her or guard before she is there: once she holds you there is no way out. She has no command.",
}
function MobPage.about(name) return ABOUT[name] end
function MobPage.help(name) return ABOUT[name] and ABOUT[name] .. " " .. MobPage.PICK .. " " .. MobPage.HELP or MobPage.PICK .. " " .. MobPage.HELP end

function MobPage.command(name, n)
	if (n or 1) > 1 then return { "kh2sora_enemy", name, tostring(n) } end
	return { "kh2sora_enemy", name }
end
function MobPage.most(name, limit)
	local row = MobRows.ROWS[name]
	return math.max(1, math.min(MobCap.HEADS, math.floor((limit or MobPage.KH2) / (row and row.cost or 1))))
end
function MobPage.many(arg)
	local n = tonumber(arg)
	if not n or n ~= n then return 1 end
	return math.floor(math.max(1, math.min(MobCap.HEADS, n)))
end
MobPage.RINGS = 6 -- 127 seats, twice as many as can ever be there: some are in a wall
function MobPage.seats(r)
	local out, wide = { { 0, 0 } }, math.max(2.5 * r, 3 * MobPage.HALF)
	for k = 1, MobPage.RINGS do
		for i = 0, 6 * k - 1 do
			local a = 2 * math.pi * (i + k % 2 / 2) / (6 * k)
			out[#out + 1] = { k * wide * math.cos(a), k * wide * math.sin(a) }
		end
	end
	return out
end
function MobPage.atmost(n) return ("%d at once: no more of this kind fit into the limit. The host can raise it: page Gameplay, How many at once."):format(n) end

local WHY = {
	off = "Heartless and Nobodies are switched off on this server.",
	nobuild = "This enemy is not in the server's build.",
	ring = "A boss fight is on there. Look at a place outside the ring.",
	place = "There is no room for it there. Look at free ground.",
	sky = "There is no ground there. Look at the place where it should stand.",
	admins = "Only admins can call Heartless and Nobodies on this server.",
	down = "Not while you are down.",
}
function MobPage.line(why, e)
	if why == "full" then
		if (e and e.n or 0) >= MobCap.HEADS then return ("There are %d of them already. More can never be there at once."):format(MobCap.HEADS) end
		return (e and e.limit == MobPage.KH2 and "Kingdom Hearts II's own limit is reached." or "The host's limit is reached.")
			.. " The host can raise it: GMODHearts settings, page Gameplay, How many at once."
	end
	return WHY[why] or "It cannot come now (" .. tostring(why) .. ")."
end
function MobPage.refused(who, admin) return who == "admins" and not admin and WHY.admins or nil end

function MobPage.ask(last, id, now)
	local t = last[id]
	if t and now >= t and now - t < MobPage.GAP then return false end
	last[id] = now
	return true
end

function MobPage.stands(nz) return nz >= MobPage.FLOOR end
function MobPage.lift(nx, ny, nz) return MobPage.HALF * (math.abs(nx) + math.abs(ny)) / nz end

return MobPage
