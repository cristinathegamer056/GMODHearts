-- One question for the whole addon: who is an actor (core/actor.lua). A place that asks GMod's three (IsNPC, IsNextBot, IsPlayer) itself
-- does not know a boss, a scripted entity: that is how nobody could touch Roxas or lock on to him (our notes, 2026-12-21). This test
-- reads every Lua file: a file that asks IsNextBot is on the list with its reason, and whoever aims at a target's middle asks
-- Actor.point. So a new system, and the next boss, are right by themselves.
local check = require("lib.check")
local ROOT = "addon/kh2sora/lua/"

-- the files that may ask IsNextBot, with how many lines and why a boss needs nothing there
local MAY = {
	["kh2sora/core/actor.lua"] = { 1, "the question itself" },
	["kh2sora/cl_arena.lua"] = { 1, "who else stands on the glass: the fighters and the boss are drawn by their own lines before it" },
	["kh2sora/core/ehud.lua"] = { 1, "names the kind; a boss has his own" },
	["kh2sora/sh_target.lua"] = { 2, "IsHostile (a disposition: a boss has none), kindOf (a boss has his own line)" },
	["kh2sora/sv_combat.lua"] = { 2, "the kind of a hit: is_boss is its own; lag compensation: a boss has his own test" },
	["kh2sora/sv_drive.lua"] = { 1, "GMod's kill hooks (a boss is not killed by GMod)" },
	["kh2sora/sv_friend.lua"] = { 1, "copies dispositions: a boss has none" },
	["kh2sora/sv_hurt.lua"] = { 2, "a blocked NPC is pushed back: a boss reacts by his script (BossRun.report_block)" },
	["kh2sora/sv_live.lua"] = { 1, "a test tool's clean-up" },
	["kh2sora/sv_react.lua"] = { 2, "who is moved by hand (physgun, a stuck NextBot): never a boss" },
	["kh2sora/sh_debug.lua"] = { 9, "test tools" },
}
-- a target's middle: only these ask the entity itself
local MIDDLE = { ["kh2sora/sh_target.lua"] = 1, --[[ MayTarget: the box itself is meant, against the engine's sphere ]]
	["kh2sora/core/actor.lua"] = 2, -- Actor.point_now, point_drawn
	["kh2sora/sv_react.lua"] = 99, ["kh2sora/sv_magnet.lua"] = 99, -- the bodies they move: never a boss
	["kh2sora/sv_combat.lua"] = 1, -- the way of a push over the ground: the same for both
	["kh2sora/sv_sound.lua"] = 99, ["kh2sora/sv_drive.lua"] = 99, ["kh2sora/sv_items.lua"] = 99, ["kh2sora/cl_items.lua"] = 99, -- sounds, orbs, players
	["kh2sora/sv_boss.lua"] = 99, ["entities/kh2sora_driveorb.lua"] = 99, ["kh2sora/sh_debug.lua"] = 99, -- players
	["kh2sora/sv_magic.lua"] = 1, -- who can see a friend whom Cure healed: a boss is nobody's friend
	["kh2sora/cl_drawhook.lua"] = 1, -- the local Sora himself: is he in the picture
}

local files = {}
local p = io.popen(package.config:sub(1, 1) == "\\" and ('dir /b /s "' .. ROOT:gsub("/", "\\") .. '*.lua"') or ("find " .. ROOT .. " -name '*.lua'"))
for l in p:lines() do
	local rel = l:gsub("\\", "/"):match("addon/kh2sora/lua/(.+)$")
	if rel and not rel:find("/gen/", 1, true) then files[#files + 1] = rel end
end
p:close()

local function count(rel, pat)
	local n = 0
	for l in io.lines(ROOT .. rel) do
		if l:gsub("%-%-.*$", ""):find(pat) then n = n + 1 end
	end
	return n
end

check.run("no file asks GMod's three questions beside core/actor.lua, or its reason is on the list", function()
	check.eq(#files > 150, true, #files .. " files")
	for _, f in ipairs(files) do
		local n = count(f, "[:.]IsNextBot%(")
		check.eq(n <= (MAY[f] and MAY[f][1] or 0), true, f .. " asks IsNextBot in " .. n .. " line(s): use Actor.is (core/actor.lua)")
	end
end)

check.run("who aims at a target asks Actor.point", function()
	for _, f in ipairs(files) do
		local n = count(f, "WorldSpaceCenter%(")
		check.eq(n <= (MIDDLE[f] or 0), true, f .. ": " .. n)
	end
end)

check.run("nor by the other names: a line that asks IsNPC and IsPlayer together, a box's middle", function()
	local BOTH = { -- the lines that may: file -> how many, why
		["kh2sora/core/actor.lua"] = 1, ["kh2sora/core/shots.lua"] = 1, -- Shots.stops: SOLID_VPHYSICS bodies only, a boss is SOLID_BBOX
		["kh2sora/sv_magnet.lua"] = 1, -- MagnetSpares: a thrown prop's damage to people; a boss takes no GMod damage
		["kh2sora/sh_debug.lua"] = 99,
	}
	local OBB = { ["kh2sora/sh_target.lua"] = 1, ["kh2sora/sh_move.lua"] = 1, --[[ pushNear: how far the box is off the place ]] ["kh2sora/cl_lockmark.lua"] = 1, ["kh2sora/cl_camera.lua"] = 1, ["kh2sora/sh_debug.lua"] = 99 } -- (after the boss was asked)
	for _, f in ipairs(files) do
		local n = 0
		for l in io.lines(ROOT .. f) do
			local c = l:gsub("%-%-.*$", "")
			if c:find("IsNPC%(") and c:find("IsPlayer%(") then n = n + 1 end
		end
		check.eq(n <= (BOTH[f] or 0), true, f .. " asks IsNPC and IsPlayer in " .. n .. " line(s): use Actor.is")
		local o = count(f, "OBBCenter%(")
		check.eq(o <= (OBB[f] or 0), true, f .. ": OBBCenter in " .. o .. " line(s): use Actor.point_now / point_drawn")
	end
end)

check.run("the two places are not mixed up: which file may use which (core/actor.lua)", function()
	local NOW = { ["kh2sora/core/actor.lua"] = true, ["kh2sora/sh_move.lua"] = true, ["kh2sora/sh_target.lua"] = true, ["kh2sora/sv_magic.lua"] = true, ["kh2sora/sv_shots.lua"] = true }
	local DRAWN = { ["kh2sora/core/actor.lua"] = true, ["kh2sora/cl_gunpose.lua"] = true, ["kh2sora/cl_shots.lua"] = true, ["kh2sora/cl_magic.lua"] = true,
		["kh2sora/sh_shoulderaim.lua"] = true, ["kh2sora/sh_limit.lua"] = true, ["kh2sora/cl_boss.lua"] = true } -- (cl_boss: where the watch camera looks)
	for _, f in ipairs(files) do
		check.eq(count(f, "[%.]p[lo][ai][cn][et]_now%(") == 0 or NOW[f] == true, true, f .. ": place_now / point_now is for what the move works out")
		check.eq(count(f, "[%.]point_drawn%(") == 0 or DRAWN[f] == true, true, f .. ": point_drawn is for what is seen")
	end
	check.eq(count("kh2sora/sh_move.lua", "Actor.place_now%("), 3, "pushBody, nearestEnemy, and CV.way: the way of one who runs into him (D-BOSS-494)"); check.eq(count("kh2sora/sh_target.lua", "Actor.point_now%("), 1, "bossRow")
end)

check.run("the enemy HP bar's kind: a boss is one, and has his own bar", function()
	local Ehud = require("kh2sora.core.ehud")
	local b = require("lib.boss_stub").new(function(x, y, z) return { x = x, y = y, z = z } end)
	check.eq(Ehud.kind(b), "boss"); check.eq(Ehud.shows("boss", true, true), false, "cl_bosshud.lua draws it, locked or not")
end)
