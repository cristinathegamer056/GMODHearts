-- cl_drive.lua's picker in Limit Form (limit task 11) under small GMod stubs: what a pick sends, and that it stays shut during a Limit.
local check = require("lib.check")
local sent, logs, cmds, texts, hooks = {}, {}, {}, {}, {}
local cvars = { kh2sora_feature_drive = 1, kh2sora_feature_limit = 1 }
local function cv(n)
	return { GetBool = function() return (cvars[n] or 0) ~= 0 end, GetInt = function() return cvars[n] or 0 end }
end
_G.CLIENT, _G.GetConVar = true, cv
_G.IsValid = function(e) return e ~= nil end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, n, fn) hooks[ev .. "/" .. n] = fn end }
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.file = { Exists = function() return true end }
_G.Color = function(...) return { ... } end
_G.ScrW, _G.ScrH, _G.RealTime = function() return 1920 end, function() return 1080 end, function() return 0 end
_G.TEXT_ALIGN_LEFT, _G.TEXT_ALIGN_CENTER, _G.TEXT_ALIGN_RIGHT, _G.TEXT_ALIGN_TOP = 0, 1, 2, 3
_G.math.Clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
_G.surface = setmetatable({}, { __index = function() return function() end end })
_G.draw = { SimpleText = function(t) texts[#texts + 1] = t end }
_G.net = require("lib.netend_stub")({ Start = function(n) sent[#sent + 1] = n end, WriteUInt = function(v, b) sent[#sent] = sent[#sent] .. " " .. v .. "/" .. b end,
	SendToServer = function() end })
local me = { form = 3, mode = "idle", mp = 70, charge = 0 }
function me:Alive() return true end
function me:GetKS_form() return self.form end
function me:GetDrivePts() return 400 end
function me:GetFormLeft() return 1 end
function me:GetFormTotal() return 2 end
function me:GetMode() return self.mode end
function me:GetNW2Int() return self.mp end
function me:GetNW2Float() return self.charge end
_G.LocalPlayer = function() return me end
local ds = { grounded = true, free = true, cmd = true }
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function() return true end,
	AnimPick = { mode_name = function(m) return m end }, DriveState = function() return ds end, FormData = { [3] = true } }
dofile("addon/kh2sora/lua/kh2sora/cl_drive.lua")
local pick = cmds.kh2sora_drive_menu_pick

check.run("cl_drive_limit_pick", function()
	pick(nil, nil, { "ragnarok" }); check.eq(sent[1], "kh2sora_drive 3/2 4/4"); check.eq(logs[#logs], "DMENU pick ragnarok ok=1 why=-")
	pick(nil, nil, { "revert" }); check.eq(sent[2], "kh2sora_drive 2/2")
	me.charge = 0.5; pick(nil, nil, { "sonic_rave" }); check.eq(#sent, 2); check.eq(logs[#logs], "DMENU pick sonic_rave ok=0 why=charge"); me.charge = 0
	ds.free = false; pick(nil, nil, { "sonic_rave" }); check.eq(logs[#logs], "DMENU pick sonic_rave ok=0 why=busy"); ds.free = true
	me.form = 0; pick(nil, nil, { "sonic_rave" }); check.eq(logs[#logs], "DMENU pick sonic_rave ok=0 why=norow"); check.eq(#sent, 2)
	pick(nil, nil, { "limit" }); check.eq(sent[3], "kh2sora_drive 1/2 3/4", "the Drive itself"); me.form = 3
	pick(nil, nil, { "nothing" }); check.eq(logs[#logs]:find("^ERROR usage") ~= nil, true)
end)

check.run("cl_drive_limit_picker", function()
	KH2Sora.DriveMenuToggle("pad"); check.eq(KH2Sora.DriveMenuOpen(), true)
	texts = {}; hooks["HUDPaint/kh2sora_drive"]()
	local t = table.concat(texts, "|")
	for _, w in ipairs({ "Sonic Blade|MP 60", "Ars Arcanum|MP 75", "Strike Raid|MP 65", "Ragnarok|MP 80", "Revert" }) do check.eq(t:find(w, 1, true) ~= nil, true, w) end
	KH2Sora.DriveMenuMove(1); KH2Sora.DriveMenuConfirm(); check.eq(sent[#sent], "kh2sora_drive 3/2 2/4"); check.eq(KH2Sora.DriveMenuOpen(), false)
	me.mode = "airlimit"; KH2Sora.DriveMenuToggle("pad"); check.eq(KH2Sora.DriveMenuOpen(), false); check.eq(logs[#logs], "DMENU open refused src=pad why=limit")
end)

check.run("a dark entry of the reaction slot (a parked board beside him in a Form) takes no button: the picker opens and stays open; one that works shuts it out, as before", function()
	me.mode = "idle"
	local slot = { id = "board_rc", dim = true, keys = {} }
	KH2Sora.ReactionSlot = { top = function() return slot end }
	KH2Sora.DriveMenuToggle("pad") check.eq(KH2Sora.DriveMenuOpen(), true) for _, f in pairs(hooks) do f() end check.eq(KH2Sora.DriveMenuOpen(), true)
	KH2Sora.DriveMenuClose("test") slot = { id = "boss_rc", dim = true, action = "boss" } KH2Sora.DriveMenuToggle("pad") check.eq(KH2Sora.DriveMenuOpen(), false, "a boss's dark command takes the press all the same")
	slot = { id = "board_rc", dim = true, keys = {} } KH2Sora.DriveMenuToggle("pad") check.eq(KH2Sora.DriveMenuOpen(), true)
	slot = { id = "duel_prompt", action = "req", keys = { use = true } } for _, f in pairs(hooks) do f() end check.eq(KH2Sora.DriveMenuOpen(), false, "closed by one that works")
	KH2Sora.DriveMenuToggle("pad") check.eq(KH2Sora.DriveMenuOpen(), false) check.eq(logs[#logs], "DMENU open refused src=pad why=duel")
	KH2Sora.ReactionSlot = nil
end)

-- user, 2026-12-26: Anti Form in the list
check.run("cl_drive_anti: only the player's own wish and the host's switch bring the row; the pick asks for form 6; Revert in a fight by how he got in", function()
	local function rows() local o = {} for i, r in ipairs(KH2Sora.DriveRows()) do o[i] = r.id .. (r.grey and ":" .. r.why or "") end return table.concat(o, " ") end
	local nw = {}
	function me:GetNW2Bool(k, d) if nw[k] == nil then return d end return nw[k] end
	me.form, me.mode = 0, "idle"
	cvars.kh2sora_feature_anti = 1
	local was = rows(); check.eq(was, "valor limit")
	cvars.kh2sora_feature_antipick = 1; check.eq(rows(), was, "not wished"); check.eq(KH2Sora.AntiPick(), false)
	local n = #sent; pick(nil, nil, { "anti" }); check.eq(#sent, n, "nothing asked"); check.eq(logs[#logs], "DMENU pick anti ok=0 why=norow")
	cvars.kh2sora_anti_pick = 1; check.eq(rows(), "valor limit anti"); check.eq(KH2Sora.AntiPick(), true)
	pick(nil, nil, { "anti" }); check.eq(sent[#sent], "kh2sora_drive 1/2 6/4")
	cvars.kh2sora_feature_antipick = 0; check.eq(rows(), was, "the host forbids it"); cvars.kh2sora_feature_antipick = 1
	cvars.kh2sora_feature_anti = 0; check.eq(rows(), was, "no Anti Form on this server"); check.eq(KH2Sora.AntiPick(), false); cvars.kh2sora_feature_anti = 1
	me.form = 6; function me:GetKS_bmode() return 1 end
	check.eq(rows(), "revert:anti", "a surprise"); nw.kh2sora_antiself = true; check.eq(rows(), "revert", "his own choice")
	me.GetKS_bmode, me.form, cvars.kh2sora_anti_pick, cvars.kh2sora_feature_anti = nil, 3, nil, nil
end)
