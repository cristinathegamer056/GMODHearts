-- Heartless and Nobodies: the enemies' part of the spawn menu's page (cl_menu.lua) and what the server answers to a call (sv_mobcall.lua). Pure: no GMod globals
-- (tests/test_mobpage.lua). Plan 2026-12-26 heartless-nobodies, T7. A new kind needs nothing here: the server's list says who there is (sv_mob.lua).
-- Under GMod: include("kh2sora/core/mobpage.lua"); LuaJIT: require.
--   MobPage.groups(list) -> { { label, kinds = { { name, label, model } .. } } .. }     list = Global2 "kh2sora_enemy_list" ("name=Label;.."); Heartless, Nobodies, then
--       what this PC's own core/mobrows.lua does not know (another version of the mod); a group without kinds is not there. model = the player's own (his build may lack it)
--   MobPage.command(name) -> { command, arg }     MobPage.CLEAR = { command }     the server decides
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
MobPage.HELP = "One click calls one, where you are looking. They attack every player."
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

function MobPage.command(name) return { "kh2sora_enemy", name } end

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
