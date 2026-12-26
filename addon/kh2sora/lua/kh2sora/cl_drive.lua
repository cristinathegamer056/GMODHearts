-- KH2 Drive Forms stage 1, client (drive task 10): the Drive picker and the Drive gauge piece. Placeholders: the HUD plan
-- (our notes / -h2.md) replaces both later (spec decisions 1 / 6).
-- Nothing here runs unless kh2sora_feature_drive 1 and the local player is Sora: feature 0 = no picker, no gauge, no
-- log, D-pad Up / Triangle / E / the mouse wheel exactly as main.
--
-- Picker (core/drivemenu.lua holds the rows: base -> one row per form (Forms.ORDER with a DEFS row and its feature on,
--   labelled DEFS.label, e.g. "Valor Form"; master task 1), in a form -> "Revert"; greyed rows say why):
--   open / close: `kh2sora_drive_menu` (client command, unbound by default: bind a key to it; src=key when the bound
--     key is down, else src=cmd), the pad's D-pad Up fresh press (cl_input.lua -> KH2Sora.DriveMenuToggle("pad"); GUESS
--     until it is tried: our pad map used only D-pad Down so far, research R8).
--   while open (cl_input.lua): the layout's confirm button (jp Circle / west Cross) confirms, Triangle closes (back;
--     Cross is jump in jp so cannot be back here, GUESS), D-pad Down moves; those buttons are taken out of the command
--     (no attack / no duel reaction). Keyboard: the mouse wheel (binds invprev / invnext) moves, E (IN_USE) confirms;
--     both consumed only while open.
--   In Limit Form (limit task 11): the four Limit commands with their MP cost, then Revert; a pick sends op 3 + UInt(4) index
--     (sv_limit.lua). It does not open while a Limit runs (why=limit: Triangle and E are the follow-up's).
--   R16: the picker never opens while an entry of the reaction slot shows that takes the button (a dark one without an action, as Hop On in a Drive Form, does not) (cl_reaction.lua KH2Sora.ReactionSlot.top(): E and
--     Triangle are its keys), and closes when one appears (src=duel), so one press never answers both.
--   confirm = `kh2sora_drive_menu_pick <form key>|revert` (the exact path; also with the picker closed, for live tests): the
--     row's grey check, then net "kh2sora_drive" (sv_drive.lua: UInt(2) op 1 Drive + UInt(4) form, 2 Revert, 3 Limit + UInt(4) index); the
--     server checks everything again. An ok pick closes the picker (src=pick).
-- HUD H2: while KH2's command menu is on (KH2Sora.CMenuActive, cl_cmenu.lua) its Drive page replaces this picker: it does
--   not open (and closes, src=hud). The page uses KH2Sora.DriveRows() (the rows now) and KH2Sora.DriveMenuPick(id) ->
--   ok, why (the confirm path below); `kh2sora_drive_menu` opens / closes that page (KH2Sora.CMenuDrive).
-- Gauge piece (HUDPaint; not drawn while KH2Sora.HudOn(): HUD H1's KH2 Drive plate replaces it): bottom right (KH2's spot; R15: GMod's HP box is bottom left; GMod's ammo box is under it, so
--   the piece sits above that), position / size / colours GUESS. Base: kh2sora_drive_max segments, each filled by its
--   part of DrivePts (100 a bar), the whole-bar count, "MAX" when full. In a form: the form's name and the form gauge
--   FormLeft / FormTotal in the same frame.
-- Logs: "kh2sora: DMENU open|close src=pad|key|cmd|pick|duel|off|hud", "kh2sora: DMENU open refused src=%s why=duel|limit",
--   "kh2sora: DMENU move row=%s", "kh2sora: DMENU pick %s ok=%d why=%s" (why "-" when ok), and once a second with
--   kh2sora_debug_move 1 "kh2sora: DHUD pts=%d bars=%d form=%s left=%.0f".
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local DM = include("kh2sora/core/drivemenu.lua")
local Forms = include("kh2sora/core/forms.lua")
local Params = include("kh2sora/core/params.lua")
local Limit = include("kh2sora/core/limit.lua")
assert(Limit and DM and Forms and Params, "kh2sora: core/drivemenu.lua / forms.lua / params.lua did not load")

local cvDrive = GetConVar("kh2sora_feature_drive")
local cvMax = GetConVar("kh2sora_drive_max")
local cvDebug = GetConVar("kh2sora_debug_move")
local BAR = Params.driveBarPoints.value -- 100 points a bar
local OP_DRIVE, OP_REVERT, OP_LIMIT = 1, 2, 3
local LABEL = { revert = "Revert" } -- master task 1: the form rows from Forms.DEFS label
for _, d in pairs(Forms.DEFS) do LABEL[d.key] = d.label or d.key end
for _, c in ipairs(Limit.CMDS) do LABEL[c.key] = c.label end -- limit task 11

local function on() return cvDrive ~= nil and cvDrive:GetBool() end

local function active(ply)
	return on() and IsValid(ply) and KH2Sora.IsSora(ply) and ply.GetDrivePts ~= nil
end

local builtMap -- key -> this client has the form's body model (cl_parts.lua draws models/kh2sora/<form>_body.mdl)
local function built()
	-- the same test as cl_parts.lua hasModel (client util.IsValidModel is false for a model not yet precached)
	if builtMap == nil then
		builtMap = {}
		for _, d in pairs(Forms.DEFS) do
			builtMap[d.key] = file.Exists("models/kh2sora/" .. d.key .. "_body.mdl", "GAME")
		end
	end
	return builtMap
end

local function cvBool(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end
-- master task 1: key -> the row's own feature ConVar is on (Forms.enabled)
local function enabled()
	local e = {}
	for id, d in pairs(Forms.DEFS) do e[d.key] = Forms.enabled(id, cvBool) end
	return e
end

local ANTI = Forms.ID.anti
-- Anti Form in this player's list (D-AF-17): his own wish, the host's two switches
function KH2Sora.AntiPick()
	return Forms.enabled(ANTI, cvBool) and Forms.picks(ANTI, cvBool, cvBool("kh2sora_anti_pick"))
end

local function state(ply)
	local ds = KH2Sora.DriveState and KH2Sora.DriveState(ply) or nil
	return {
		form = ply.GetKS_form and ply:GetKS_form() or 0,
		bars = math.floor(ply:GetDrivePts() / BAR),
		built = built(),
		enabled = enabled(),
		air = ds ~= nil and not ds.grounded,
		battle = ply.GetKS_bmode ~= nil and ply:GetKS_bmode() == 1, -- anti task 6: no Revert out of Anti Form in a fight
		anti = KH2Sora.AntiPick(),
		chosen = ply.GetNW2Bool ~= nil and ply:GetNW2Bool("kh2sora_antiself", false), -- the server's word (sv_drive.lua): he chose Anti himself
		over = KH2Sora.FightOver ~= nil and KH2Sora.FightOver(ply),
		busy = ds ~= nil and ds.cmd == false, -- no Revert in a move's first GFR (D-DF-17)
		-- limit task 11: the Limit rows (core/drivemenu.lua reads them in Limit Form only)
		unfree = ds ~= nil and not ds.free,
		limit_runs = KH2Sora.LimitShotsOut ~= nil and KH2Sora.LimitShotsOut(ply),
		nodata = not (KH2Sora.FormData and KH2Sora.FormData[Limit.FORM]),
		mp = { mp = ply:GetNW2Int("kh2sora_mp", 0), charging = ply:GetNW2Float("kh2sora_mpcharge", 0) > 0 },
	}
end

local menu -- nil = closed, else core/drivemenu.lua state

local function duelSlot()
	local e = KH2Sora.ReactionSlot ~= nil and KH2Sora.ReactionSlot.top() or nil
	return e ~= nil and not (e.dim and not e.action) -- (a dark one without an action takes no button ; a boss's dark command has one: the press is its own)
end

function KH2Sora.DriveMenuOpen() return menu ~= nil end

function KH2Sora.DriveMenuClose(src)
	if not menu then return end
	menu = nil
	KH2Sora.Log("DMENU close src=%s", src)
end

local function open(src)
	local ply = LocalPlayer()
	if not active(ply) or menu then return end
	if KH2Sora.CMenuActive and KH2Sora.CMenuActive() then return end -- HUD H2: KH2's Drive page instead
	if duelSlot() then
		KH2Sora.Log("DMENU open refused src=%s why=duel", src)
		return
	end
	local AP = KH2Sora.AnimPick
	if AP and ply.GetMode and Limit.takes_react(AP.mode_name(ply:GetMode())) then -- limit task 11: a Limit runs, the buttons are its own
		KH2Sora.Log("DMENU open refused src=%s why=limit", src)
		return
	end
	menu = DM.new(state(ply))
	KH2Sora.Log("DMENU open src=%s", src)
end

function KH2Sora.DriveMenuToggle(src)
	if menu then KH2Sora.DriveMenuClose(src) else open(src) end
end

function KH2Sora.DriveMenuMove(d)
	if not menu then return end
	DM.refresh(menu, state(LocalPlayer()))
	DM.move(menu, d)
	local r = menu.rows[menu.sel]
	KH2Sora.Log("DMENU move row=%s", r and r.id or "none")
end

-- pick row `want` (an id) or the selected row: the grey check, then the request. -> ok, why
local function pick(want)
	local ply = LocalPlayer()
	if not active(ply) then return false, "off" end
	local m = DM.new(state(ply))
	if want then
		local found = false
		for i, r in ipairs(m.rows) do
			if r.id == want then m.sel, found = i, true end
		end
		if not found then
			KH2Sora.Log("DMENU pick %s ok=0 why=norow", want)
			return false, "norow"
		end
	elseif menu then
		m.sel = math.min(menu.sel, #m.rows)
	end
	local id, why = DM.pick(m)
	local name = want or (m.rows[m.sel] and m.rows[m.sel].id) or "none"
	KH2Sora.Log("DMENU pick %s ok=%d why=%s", name, id and 1 or 0, id and "-" or tostring(why))
	if not id then return false, why end
	net.Start("kh2sora_drive")
	if id == "revert" then
		net.WriteUInt(OP_REVERT, 2)
	elseif Limit.id_of(id) then
		net.WriteUInt(OP_LIMIT, 2)
		net.WriteUInt(Limit.id_of(id), 4)
	else
		net.WriteUInt(OP_DRIVE, 2)
		net.WriteUInt(Forms.id_of(id), 4)
	end
	NetEnd.server()
	KH2Sora.DriveMenuClose("pick")
	return true
end

-- HUD H2 (cl_cmenu.lua): the Drive page's rows now (core/drivemenu.lua rows) and its confirm
function KH2Sora.DriveRows()
	local ply = LocalPlayer()
	return active(ply) and DM.rows(state(ply)) or {}
end
KH2Sora.DriveMenuPick = pick

function KH2Sora.DriveMenuConfirm()
	if menu then pick(nil) end
end

concommand.Add("kh2sora_drive_menu", function()
	if not on() then return end
	local src = "cmd"
	local key = input.LookupBinding("kh2sora_drive_menu")
	local code = key and input.GetKeyCode(key)
	if code and code > 0 and input.IsKeyDown(code) then src = "key" end
	if KH2Sora.CMenuDrive and KH2Sora.CMenuDrive(src) then return end -- HUD H2: KH2's Drive page
	KH2Sora.DriveMenuToggle(src)
end, nil, "KH2 Drive picker: open / close (feature kh2sora_feature_drive 1, Sora only; unbound by default)")

concommand.Add("kh2sora_drive_menu_pick", function(_, _, args)
	if not on() then return end
	local id = string.lower(args[1] or "")
	if id ~= "revert" and not Forms.id_of(id) and not Limit.id_of(id) then
		KH2Sora.Log("ERROR usage: kh2sora_drive_menu_pick <form key: %s>|revert (in Limit Form also sonic_rave|ars_arcanum|strike_raid|ragnarok)",
			table.concat(Forms.ORDER, "|"))
		return
	end
	pick(id)
end, nil, "KH2 Drive picker: pick a row (the confirm path; a form key (valor, master ..) | revert)")

-- keyboard: the mouse wheel moves while open (the weapon wheel binds are consumed only then)
hook.Add("PlayerBindPress", "kh2sora_drive", function(_, bind, pressed, code)
	if KH2Sora.PadBind and KH2Sora.PadBind(code) then return true end -- a pad button through Garry's Mod: cl_pad.lua reads it
	if not menu or not pressed then return end
	if bind == "invprev" then
		KH2Sora.DriveMenuMove(-1)
		return true
	elseif bind == "invnext" then
		KH2Sora.DriveMenuMove(1)
		return true
	end
end)

-- close when it no longer applies; the DHUD line
local nextHud = 0
hook.Add("Think", "kh2sora_drive", function()
	local ply = LocalPlayer()
	if menu then
		if not active(ply) then
			KH2Sora.DriveMenuClose("off")
		elseif not ply:Alive() then
			KH2Sora.DriveMenuClose("off")
		elseif KH2Sora.CMenuActive and KH2Sora.CMenuActive() then
			KH2Sora.DriveMenuClose("hud")
		elseif duelSlot() then
			KH2Sora.DriveMenuClose("duel")
		else
			DM.refresh(menu, state(ply))
		end
	end
	if not active(ply) or not (cvDebug and cvDebug:GetBool()) or RealTime() < nextHud then return end
	nextHud = RealTime() + 1
	local form = ply.GetKS_form and ply:GetKS_form() or 0
	KH2Sora.Log("DHUD pts=%d bars=%d form=%s left=%.0f", ply:GetDrivePts(), math.floor(ply:GetDrivePts() / BAR),
		Forms.name(form) or tostring(form), ply:GetFormLeft())
end)

-- ---------------------------------------------------------------- drawing (placeholders, GUESS)
local fontScale = -1
local function fonts()
	local s = math.max(0.7, ScrH() / 1080)
	if s == fontScale then return s end
	fontScale = s
	surface.CreateFont("kh2sora_drive", { font = "Verdana", size = math.max(16, math.floor(24 * s)), weight = 800 })
	surface.CreateFont("kh2sora_drive_big", { font = "Verdana", size = math.max(22, math.floor(40 * s)), weight = 900,
		italic = true })
	surface.CreateFont("kh2sora_drive_small", { font = "Verdana", size = math.max(12, math.floor(16 * s)), weight = 700 })
	return s
end

local COL_BOX = Color(10, 20, 50, 200)
local COL_EDGE = Color(140, 190, 255, 255)
local COL_SEG_BG = Color(40, 40, 60, 220)
local COL_SEG = Color(255, 196, 40, 255) -- KH2's Drive gauge yellow (GUESS)
local COL_FORM = Color(230, 60, 50, 255) -- Valor red (GUESS); later forms add their own colour
local COL_TEXT = Color(255, 255, 255, 255)
local COL_GREY = Color(120, 125, 140, 255)
local COL_BELOW = Color(255, 167, 0, 255)
local COL_SEL = Color(60, 110, 200, 230)
local COL_MAX = Color(255, 230, 120, 255)

local function gauge(ply, s)
	-- HUD H1 task 7: KH2's own Drive plate (cl_hud.lua) replaces this piece while the KH2 HUD draws
	if KH2Sora.HudOn and KH2Sora.HudOn() then return end
	local pts = ply:GetDrivePts()
	local max = math.Clamp(cvMax and cvMax:GetInt() or 9, 3, 9)
	local form = ply.GetKS_form and ply:GetKS_form() or 0
	local segW, segH, gap = math.floor(26 * s), math.floor(14 * s), math.max(1, math.floor(3 * s))
	local pad = math.floor(10 * s)
	local numW = math.floor(64 * s)
	local w = pad * 2 + numW + 9 * (segW + gap) -- the frame is always 9 wide: a smaller gauge leaves room (KH2 grows it)
	local h = math.floor(58 * s)
	local x = ScrW() - w - math.floor(ScrW() * 0.02)
	local y = math.floor(ScrH() * 0.80) - h -- above GMod's ammo box (bottom right)
	surface.SetDrawColor(COL_BOX)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(COL_EDGE)
	surface.DrawOutlinedRect(x, y, w, h, math.max(1, math.floor(2 * s)))
	local sx = x + pad + numW
	local sy = y + h - pad - segH
	if form ~= 0 then
		local total = ply:GetFormTotal()
		local frac = total > 0 and math.Clamp(ply:GetFormLeft() / total, 0, 1) or 0
		local bw = 9 * (segW + gap) - gap
		surface.SetDrawColor(COL_SEG_BG)
		surface.DrawRect(sx, sy, bw, segH)
		surface.SetDrawColor(COL_FORM)
		surface.DrawRect(sx, sy, math.floor(bw * frac), segH)
		local key = Forms.name(form) or "form"
		draw.SimpleText(string.upper(key), "kh2sora_drive", x + pad, y + pad, COL_FORM, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(string.format("%d%%", math.floor(frac * 100 + 0.5)), "kh2sora_drive_small", sx + bw, y + pad,
			COL_TEXT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		return
	end
	local bars = math.floor(pts / BAR)
	local full = pts >= max * BAR
	for i = 1, max do
		local px = sx + (i - 1) * (segW + gap)
		surface.SetDrawColor(COL_SEG_BG)
		surface.DrawRect(px, sy, segW, segH)
		local f = math.Clamp((pts - (i - 1) * BAR) / BAR, 0, 1)
		if f > 0 then
			surface.SetDrawColor(COL_SEG)
			surface.DrawRect(px, sy, math.floor(segW * f), segH)
		end
	end
	draw.SimpleText(tostring(bars), "kh2sora_drive_big", x + pad + numW * 0.45, y + h * 0.5, full and COL_MAX or COL_TEXT,
		TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("DRIVE", "kh2sora_drive_small", sx, y + pad, COL_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	if full then
		draw.SimpleText("MAX", "kh2sora_drive", sx + 9 * (segW + gap) - gap, y + pad * 0.6, COL_MAX, TEXT_ALIGN_RIGHT,
			TEXT_ALIGN_TOP)
	end
end

local function picker(s)
	local rowH = math.floor(34 * s)
	local w = math.floor((menu.rows[1] and menu.rows[1].mp and 310 or 240) * s)
	local head = math.floor(30 * s)
	local h = head + rowH * #menu.rows + math.floor(8 * s)
	local x = math.floor(ScrW() * 0.03)
	local y = math.floor(ScrH() * 0.765) -- the reaction slot's spot: the two show together only when that one is dark (R16)
	surface.SetDrawColor(COL_BOX)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(COL_EDGE)
	surface.DrawOutlinedRect(x, y, w, h, math.max(1, math.floor(2 * s)))
	draw.SimpleText("DRIVE", "kh2sora_drive_small", x + math.floor(12 * s), y + head * 0.5, COL_EDGE, TEXT_ALIGN_LEFT,
		TEXT_ALIGN_CENTER)
	for i, r in ipairs(menu.rows) do
		local ry = y + head + (i - 1) * rowH
		if i == menu.sel then
			surface.SetDrawColor(COL_SEL)
			surface.DrawRect(x + math.floor(4 * s), ry, w - math.floor(8 * s), rowH)
		end
		draw.SimpleText(LABEL[r.id] or r.id, "kh2sora_drive", x + math.floor(16 * s), ry + rowH * 0.5,
			r.grey and COL_GREY or COL_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if r.mp then -- limit task 11: the cost, in orange when he has less (KH2's "below cost" colour, as cl_cmenu.lua's)
			draw.SimpleText("MP " .. r.mp, "kh2sora_drive_small", x + w - math.floor(12 * s), ry + rowH * 0.5,
				r.grey and COL_GREY or r.below and COL_BELOW or COL_TEXT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end
end

hook.Add("HUDPaint", "kh2sora_drive", function()
	local ply = LocalPlayer()
	if not active(ply) or not ply:Alive() then return end
	local s = fonts()
	gauge(ply, s)
	if menu then picker(s) end
end)
