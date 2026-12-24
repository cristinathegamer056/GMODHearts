-- Tests for core/menustyle.lua (menu looks task 4): the names of the command menu looks and where each look's file is.
local check = require("lib.check")
local MenuStyle = require("kh2sora.core.menustyle")

check.run("test_menustyle_defs", function()
	local keys, labels = {}, {}
	for _, d in ipairs(MenuStyle.DEFS) do
		check.eq(keys[d.key], nil, "one row per key " .. d.key); check.eq(labels[d.label], nil, "one row per name " .. d.label)
		check.eq(type(d.rc_dx), "number", d.key .. " rc_dx")
		keys[d.key], labels[d.label] = true, true
	end
	check.eq(#MenuStyle.DEFS, 28, "28 looks"); check.eq(MenuStyle.get(MenuStyle.DEFAULT).label, "Twilight Town", "default")
	check.eq(MenuStyle.DEFS[1].label, "Kingdom Hearts", "the KH1 style on top")
	check.eq(MenuStyle.get("foo"), nil, "unknown"); check.eq(MenuStyle.rel("tt0"), nil, "in gen/hud.lua")
	check.eq(MenuStyle.rel("../x"), nil, "only known keys make a path"); check.eq(MenuStyle.rel("zz0"), "kh2sora/gen/looks/zz0.lua", "path")
end)

check.run("test_menustyle_baked", function() -- the list and the builder's LOOKS name the same looks
	local f = assert(io.open("builder/hud/pieces.py", "rb")); local src = f:read("*a"); f:close()
	local body = " " .. assert(src:match('\nLOOKS = .-"(zz0 [%w ]+)"%)%.split')) .. " "
	local n = 0
	for _, d in ipairs(MenuStyle.DEFS) do
		local has = body:find(" " .. d.key .. " ", 1, true) ~= nil
		check.eq(has, d.key ~= "tt0", d.key .. " baked as a look"); n = n + (has and 1 or 0)
	end
	check.eq(n, 27, "27 + Twilight Town")
end)

-- Every fixed name of ours in the Reaction slot, as wide as each build's own font makes it (HUD units, cmenuFont's height; measured on a real PC and a
-- real PS2-disc build). KH2 draws them unsqueezed on PC (FOOTAGE: Burst Frontier, Data Axel 54.3 s); ours are squeezed only where a slot is too short
local NAMES = {
	{ "Burst Frontier", 114.7, 124.3 }, { "Overtaker", 77.9, 83.2 }, { "Clear Light", 86.7, 98 }, { "Reversal", 67.4, 74.4 }, { "?", 10.5, 13.2 }, { "Duel!", 37.7, 45.5 },
	{ "Rave", 35.9, 39.4 }, { "Finish", 45.5, 49.9 }, { "Bash", 35.9, 39.4 }, { "The End", 59.5, 66.5 }, { "Raid", 32.4, 35.9 }, { "Judgment", 73.5, 74.4 }, { "Shoot", 43.8, 48.2 },
	{ "Impact", 52.5, 52.5 }, { "Giga Impact", 90.2, 93.7 }, { "E  Giga Impact", 110.3, 117.3 }, { "Y  Giga Impact", 109.4, 117.3 },
}
check.run("test_menustyle_rc_names", function()
	for _, d in ipairs(MenuStyle.DEFS) do
		for build, scale in ipairs({ 2, 1 }) do
			local room = MenuStyle.rcWidth(d.key, scale)
			for _, n in ipairs(NAMES) do
				check.eq(room / n[1 + build] >= 0.65, true, string.format("%s, build %d: %s in %d without a cut (0.6)", d.key, build, n[1], room))
			end
		end
	end
	check.eq(MenuStyle.rcWidth("tt0", 2) >= NAMES[1][2], true, "PC, the default look: Burst Frontier is not squeezed, as in KH2")
	check.eq(MenuStyle.rcWidth("tt3", 2) >= NAMES[1][2], true, "nor in the look of the footage")
	check.eq(MenuStyle.rcWidth("tt0", 1) < 100, true, "the disc's slot is shorter"); check.eq(MenuStyle.rcWidth("tt0"), MenuStyle.rcWidth("tt0", 1), "no scale = the disc's")
end)

-- KH2SORA_HUD_GEN=<gen/hud.lua>: the widths above and the slots, on a real build
local GEN = os.getenv("KH2SORA_HUD_GEN")
if GEN then check.run("test_menustyle_rc_real", function()
	local KH2Text, HudSeq = require("kh2sora.core.kh2text"), require("kh2sora.core.hudseq")
	local HudData, H = require("kh2sora.core.huddata"), require("kh2sora.core.params").cmenuFont.value
	local base = dofile(GEN); local R, scale = base.pieces.rcslot, base.sheets.command.scale
	for _, n in ipairs(NAMES) do
		check.near(KH2Text.layout(base.font, n[1]).w * H / base.font.cell[2], n[scale > 1 and 2 or 3], 0.1, n[1])
	end
	for _, d in ipairs(MenuStyle.DEFS) do
		local t = d.key == "tt0" and base or dofile((GEN:gsub("hud%.lua$", "looks/" .. d.key .. ".lua")))
		local start = (HudData.agroup(t, "command", R.ag_offered)[11] or 0) ~= 0 and -25 or 10
		for _, ag in ipairs({ R.ag_offered, R.ag_flag }) do
			local quads, an = HudSeq.quads(t, "command", ag, HudSeq.length(t, "command", ag) - 1)
			local right = -1e9
			for _, c in ipairs(quads) do if c.blend == 0 then for i = 1, 4 do right = math.max(right, c.x[i]) end end end
			local over = right - (an and an.x or 0) - start - MenuStyle.rcWidth(d.key, t.sheets.command.scale)
			check.eq(over >= 5 and over <= 45, true, string.format("%s ag %d: the slot ends %.0f after the text's room", d.key, ag, over))
		end
	end
end) end
