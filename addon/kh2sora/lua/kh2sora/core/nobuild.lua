-- A missing, half or different GMODHearts build: which files count, and the words (project decision 2026-12-15: a server
-- without a build is unsupported and says so; a player is told about his own build). Pure: no GMod globals (glue:
-- sv_nobuild.lua, cl_buildtell.lua; tests/test_nobuild.lua).
--   NoBuild.FEATURES                        one row per switch that needs more tables. A NEW FEATURE ADDS ITS ROW HERE:
--                                           { switch = "kh2sora_feature_x", files = { "x" } } (= kh2sora/gen/x.lua);
--                                           server_only = true: a table only the server reads, that a complete build may
--                                           lack; not in needs(), only NoBuild.server_only_line for the owner
--   NoBuild.needs(form_defs, is_on)         { file, ... }: the body model, the base tables, the tables of every switch that
--                                           is on; a Drive form's own two with Drive on and the form's `feature` on
--   NoBuild.switches(form_defs)             { ConVar name, ... } that change needs()
--   NoBuild.state(needs, has)               "ok" | "none" | "half", { missing file, ... }
--   NoBuild.news(told, state, missing)      new text to remember when this is not told yet, else nil
--   NoBuild.console(state, missing, dedicated) -> { line, ... }    NoBuild.chat(state, "dedicated"|"host"|"guest") -> line | nil
--   NoBuild.server_only(is_on)              { file, ... } of the server_only rows whose switch is on
--   NoBuild.server_only_line(file, dedicated) -> line      gen/hud.lua: builds from the PC game and from the PS2 disc have it; an older one may not
--   NoBuild.mine(needs, known, has_model)   a player's own build against the server's: nil = fine (or the server lacks a
--                                           table and says so itself) | "missing" | "nomodel" | "half" | "differ"; known = GenLoad:known()
--   NoBuild.mine_chat(mine) -> line
--   NoBuild.TOWN, NoBuild.town_chat(why) -> line     his own build has no Twilight Town, or another one than the server ("differ"): on the sign, in the chat (cl_town.lua)
--   NoBuild.boss_label(list, name)          the boss's name for players, from the server's list ("roxas=Roxas;axel=Axel"); not in it: name
--   NoBuild.boss_chat(label) -> line        a fighter whose own build lacks this boss (cl_buildtell.lua)
--   NoBuild.mob_chat() -> line              he sees Heartless or Nobodies that his own build lacks
local NoBuild = {}

NoBuild.MODEL = "models/kh2sora/sora_body.mdl"
local GEN = "kh2sora/gen/"
local DRIVE = "kh2sora_feature_drive"
NoBuild.FEATURES = {
	{ switch = DRIVE, files = { "forms", "kbreach" } },
	{ switch = "kh2sora_feature_keyblades", files = { "keyblades", "kbtrail", "kbreach" } },
	{ switch = "kh2sora_feature_magic", files = { "magic" } },
	{ switch = "kh2sora_feature_hud", files = { "hud" }, server_only = true }, -- the ability screen's AP costs (sv_abil.lua)
}

local function formRows(defs)
	local rows = {}
	for id, d in pairs(defs or {}) do rows[#rows + 1] = { id = id, d = d } end
	table.sort(rows, function(a, b) return a.d.key < b.d.key end)
	return rows
end

function NoBuild.needs(defs, is_on)
	local out = { NoBuild.MODEL, GEN .. "blade.lua", GEN .. "combat.lua", GEN .. "rootmotion.lua" }
	local seen = {}
	for _, f in ipairs(NoBuild.FEATURES) do
		if is_on(f.switch) and not f.server_only then
			for _, n in ipairs(f.files) do
				if not seen[n] then seen[n] = true; out[#out + 1] = GEN .. n .. ".lua" end
			end
		end
	end
	if is_on(DRIVE) then
		for _, r in ipairs(formRows(defs)) do
			if not r.d.feature or is_on(r.d.feature) then
				out[#out + 1] = GEN .. r.d.key .. "_combat.lua"
				out[#out + 1] = GEN .. r.d.key .. "_blade.lua"
			end
		end
	end
	return out
end

function NoBuild.switches(defs)
	local out, seen = {}, {}
	local function add(n) if n and not seen[n] then seen[n] = true; out[#out + 1] = n end end
	for _, f in ipairs(NoBuild.FEATURES) do add(f.switch) end
	for _, r in ipairs(formRows(defs)) do add(r.d.feature) end
	table.sort(out)
	return out
end

function NoBuild.state(needs, has)
	local missing = {}
	for _, f in ipairs(needs) do
		if not has(f) then missing[#missing + 1] = f end
	end
	if #missing == 0 then return "ok", missing end
	return #missing == #needs and "none" or "half", missing
end

-- told: "" | "none" | the missing files already named, with spaces. A switch that server.cfg sets on every map is no news.
function NoBuild.news(told, state, missing)
	if state == "ok" then return nil end
	if state == "none" then return told ~= "none" and "none" or nil end
	if told == "none" then told = "" end
	local new = told
	for _, f in ipairs(missing) do
		if not (" " .. told .. " "):find(" " .. f .. " ", 1, true) then new = new .. (new == "" and "" or " ") .. f end
	end
	return new ~= told and new or nil
end

local FIX_SERVER = "To fix it, run Setup on this server. Or run Setup on your own PC with Kingdom Hearts II and copy your "
	.. "finished addons/kh2sora folder to this server. Then restart the server."
local FIX_PC = "To fix it: Run Setup on this PC, then restart Garry's Mod."

function NoBuild.console(state, missing, dedicated)
	if state ~= "none" and state ~= "half" then return {} end
	local where, fix = dedicated and "on this server" or "on this PC", dedicated and FIX_SERVER or FIX_PC
	if state == "none" then
		return { "GMODHearts is not built " .. where .. " yet, so nobody can play as Sora here.", fix }
	end
	return { "The GMODHearts build " .. where .. " is incomplete, so Sora does not work properly here. Missing: "
		.. table.concat(missing, ", "), fix }
end

local CHAT = {
	none = {
		dedicated = "This server has no GMODHearts build, so Sora does not work here. The server's owner must run Setup.",
		host = "GMODHearts is not built yet, so Sora does not work. Run Setup on this PC, then restart Garry's Mod.",
		guest = "The host has no GMODHearts build, so Sora does not work here. The host must run Setup.",
	},
	half = {
		dedicated = "This server's GMODHearts build is incomplete: Sora won't work properly. The server's owner must run Setup.",
		host = "Your GMODHearts build is incomplete: Sora won't work properly. Run Setup on this PC, then restart Garry's Mod.",
		guest = "The host's GMODHearts build is incomplete: Sora won't work properly here. The host must run Setup.",
	},
}
function NoBuild.chat(state, who) return CHAT[state] and CHAT[state][who] end

function NoBuild.server_only(is_on)
	local out = {}
	for _, r in ipairs(NoBuild.FEATURES) do
		if r.server_only and is_on(r.switch) then
			for _, n in ipairs(r.files) do out[#out + 1] = GEN .. n .. ".lua" end
		end
	end
	return out
end

function NoBuild.server_only_line(file, dedicated)
	return "The build on this " .. (dedicated and "server" or "PC") .. " has no " .. file .. ", so KH2's ability screen does not work "
		.. "here. The build is from an older version, or was not finished: run Setup again. Everything else works."
end

function NoBuild.mine(needs, known, has_model)
	local missing, differ = 0, 0
	local tables = 0
	for _, f in ipairs(needs) do
		local k = f ~= NoBuild.MODEL and known[f] or nil
		if k and (k.why == "missing" or k.why == "server_none") and not k.server then return nil end
		if k and k.server then tables = tables + 1 end
		if k and k.why == "missing" then missing = missing + 1 elseif k and k.why == "differ" then differ = differ + 1 end
	end
	if missing > 0 and missing == tables and not has_model then return "missing" end
	if tables > 0 and not has_model then return "nomodel" end
	if missing > 0 then return "half" end
	return differ > 0 and "differ" or nil
end

local MINE = {
	missing = "Your PC has no GMODHearts build. You see other characters instead of Sora, and your swings show a little "
		.. "late. To fix it, run Setup on your PC and restart Garry's Mod.",
	nomodel = "Your GMODHearts build has no Sora model, so you see other characters instead of Sora. To fix it, run Setup "
		.. "again and restart Garry's Mod.",
	half = "Your GMODHearts build is incomplete, so your swings can show a little late. To fix it, run Setup again and "
		.. "restart Garry's Mod.",
	differ = "Your GMODHearts build is not the same as this server's, so your swings show a little late. "
		.. "To fix it, ask the server's owner which version he uses, then run Setup again with that one.",
}
function NoBuild.mine_chat(mine) return MINE[mine] end

NoBuild.TOWN = "Run Setup to see Twilight Town"
function NoBuild.town_chat(why)
	if why == "differ" then
		return NoBuild.TOWN .. ". Yours is not the same as this server's, so you stand on a plain floor here. Ask the server's owner which version he uses, run Setup "
			.. "again with that one and restart Garry's Mod."
	end
	return NoBuild.TOWN .. ". Your GMODHearts build does not have it, so you stand on a plain floor here. Run Setup on your PC, then restart Garry's Mod."
end

function NoBuild.boss_label(list, name)
	for n, label in tostring(list or ""):gmatch("([^;=]+)=([^;]*)") do
		if n == name and label ~= "" then return label end
	end
	return name
end

-- "the newest": the new Lua comes from the host by itself, but an old version's Setup cannot build a boss it does not know
function NoBuild.boss_chat(label)
	return "Your GMODHearts build has no " .. label .. ", so you see a stand-in, and you can't see or hear the attacks that hurt you. "
		.. "To fix it, get the newest GMODHearts, run Setup on your PC and restart Garry's Mod."
end

function NoBuild.mob_chat()
	return "Your GMODHearts build has no Heartless and Nobodies, or not all of them, so you see a stand-in, and you can't see or hear its attacks. "
		.. "To fix it, get the newest GMODHearts, run Setup on your PC and restart Garry's Mod."
end

return NoBuild
